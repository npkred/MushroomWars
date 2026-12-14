extends SceneTree
## v0.9 SHIP trailer footage: stages the game's best moments one after another while
## Godot's Movie Maker records every frame, and writes marks.json (beat name -> first /
## last movie frame) so tools/trailer_cut.py can cut, reorder and caption them.
## Run it through tools/make_trailer.sh (it sets 1080p, the movie file, xvfb, opengl3):
##   tools/make_trailer.sh                 # record + cut -> marketing/trailer/
## By hand:
##   xvfb-run -a -s "-screen 0 1920x1080x24" godot --rendering-driver opengl3 --fixed-fps 30 \
##       --write-movie <out>/raw.avi --path . -s res://tests/shots/v09_trailer.gd -- <out>
## Without --write-movie it still runs (good for checking the staging) and saves one
## PNG per beat into <out>. Beats (recording order): title_card, day_village, day_farm,
## day_build, day_shop, dusk, night_minigun, night_rocket, duel_bomb, ko_launch, raid,
## mega_blue, victory, end_card. The edit (order, in/out, captions, music) lives in
## tools/trailer_cut.py. In-game music is muted (the cut lays the soundtrack on top);
## sound effects stay. Same autoload caveat as smoke_test.gd: no class names that use
## autoloads.

const TITLE_LOGO := "res://scenes/ui/title_screen/title_logo.gd"
const CHASE := 3
const MARCH := 1
const KNOCKED_OUT := 5

var out_dir := "user://trailer"
var gs: Node
var tm: Node
var events: Node
var main: Node
var player
var neighbor
var waves
var village
var beats: Array = []
var _beat: Dictionary = {}
var _card_layer: CanvasLayer
var _save_backup := PackedByteArray()
var _had_save := false


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		out_dir = args[0]
	DirAccess.make_dir_recursive_absolute(out_dir)
	_run.call_deferred()


# --- Helpers ------------------------------------------------------------------------

func wait(sec: float) -> void:
	await create_timer(sec, true, false, true).timeout


func wait_until(cond: Callable, max_sec: float) -> bool:
	var t := 0.0
	while t < max_sec:
		if cond.call():
			return true
		await wait(0.1)
		t += 0.1
	return cond.call()


## Starts a beat: its first movie frame is the next one drawn.
func beat(beat_name: String, hud: String = "clean") -> void:
	set_hud(hud)
	await process_frame
	_beat = {"name": beat_name, "start": Engine.get_frames_drawn()}
	print("beat ", beat_name, " @", _beat.start)


func end_beat() -> void:
	_beat["end"] = Engine.get_frames_drawn()
	beats.append(_beat)
	# A still per beat (checks the staging without a movie).
	var img := root.get_texture().get_image()
	img.save_png(out_dir.path_join("beat_%02d_%s.png" % [beats.size(), _beat.name]))
	_beat = {}


## "full" = the whole HUD; "clean" = no HUD panels, but callouts / score pops; "none".
func set_hud(mode: String) -> void:
	var hud := main.get_node_or_null("HUD") as CanvasLayer
	if hud:
		hud.visible = mode == "full"
	var arcade := main.get_node_or_null("ArcadeOverlay") as CanvasLayer
	if arcade:
		arcade.visible = mode != "none"
		for n in ["Root/ScorePanel", "Root/XpBar"]:
			var c := arcade.get_node_or_null(n) as CanvasItem
			if c:
				c.visible = mode == "full"
	# The run badge ("NIGHT 4 / 12") is HUD: it goes with it.
	var run_layer := main.get_node_or_null("Run/RunLayer") as CanvasLayer
	if run_layer:
		run_layer.visible = mode == "full"
	# Medal toasts / other streams' hint bubbles never belong in a trailer.
	for n in ["MetaOverlay", "Tutorial"]:
		var node := main.get_node_or_null(n)
		if node == null:
			continue
		if node is CanvasLayer:
			node.visible = false
		for c in node.get_children():
			if c is CanvasLayer:
				c.visible = false


func place(pos: Vector2, aim: Vector2 = Vector2.RIGHT, zoom: float = 2.0) -> void:
	player.global_position = pos
	player._knockback = Vector2.ZERO
	player.velocity = Vector2.ZERO
	player.aim = aim.normalized()
	player.sprite.flip_h = aim.x < 0.0
	player.health.setup(5000)
	player.camera.zoom = Vector2.ONE * zoom
	player.camera.reset_smoothing()


func equip(id: StringName) -> void:
	gs.equip_weapon(id)
	player._swap_left = 0.0
	player.refill_ammo()
	await wait(0.1)


func fire_at(target: Vector2) -> void:
	player.aim = (target - player.global_position).normalized()
	player.sprite.flip_h = player.aim.x < 0.0
	player._attack_cooldown = 0.0
	player.attack()


func build(site_id: String, building: StringName, level: int = 1) -> void:
	if not gs.build(site_id, building):
		print("  could not build ", building, " on ", site_id)
		return
	while gs.get_building_level(site_id) < level:
		if not gs.upgrade_building(site_id):
			break


func calm_neighbor(pos: Vector2, state: int = 0) -> void:
	# Knocked out earlier (turrets, militia, a beat)? Wait until he's back on his feet.
	if neighbor.state == KNOCKED_OUT or not neighbor.visible:
		await wait_until(func() -> bool: return neighbor.visible and neighbor.state != KNOCKED_OUT,
			GameConfig.NEIGHBOR_RESPAWN_SEC + 2.0)
	neighbor.global_position = pos
	neighbor._knockback = Vector2.ZERO
	neighbor.state = state
	neighbor._attack_cooldown = 99.0
	neighbor._gun_cooldown = 99.0
	var duel = neighbor.get_node_or_null("Duel")
	if duel:
		duel.reset()
		duel._lunge_cooldown = 99.0
		duel._bomb_cooldown = 99.0


## Night at `night` with `left` seconds on the clock (from day or night).
func go_night(night: int, left: float) -> void:
	if tm.is_night():
		tm.advance_phase()
		await wait(0.1)
	gs.day_number = night
	tm.advance_phase()
	await wait(0.1)
	tm.time_left = left


func raiders_near(center: Vector2, kinds: Array, spread: Vector2, frozen: bool) -> Array:
	var out := []
	for k in kinds:
		var r = waves.spawn_raider(k, 0, center + Vector2(randf_range(-spread.x, spread.x), randf_range(-spread.y, spread.y)))
		if r:
			if frozen:
				r.set_physics_process(false)
			out.append(r)
	return out


func clear_raiders() -> void:
	for r in get_nodes_in_group("raider"):
		if r.has_method("vanish"):
			r.vanish()


## A full-screen card over the live game: the code-drawn logo (GameConfig title), the
## tagline and an optional call to action. Returns the layer (free it when done).
func card(tagline: String, cta: String, dim: float) -> CanvasLayer:
	var layer := CanvasLayer.new()
	layer.layer = 25
	layer.process_mode = Node.PROCESS_MODE_ALWAYS
	main.add_child(layer)
	var shade := ColorRect.new()
	shade.color = Color(0.02, 0.01, 0.04, dim)
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	layer.add_child(shade)
	var logo: Control = load(TITLE_LOGO).new()
	logo.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	logo.offset_top = 250.0 if cta != "" else 300.0
	logo.offset_bottom = logo.offset_top + 330.0
	layer.add_child(logo)
	var font: Font = load("res://assets/fonts/LilitaOne-Regular.woff2")
	var lines := [[tagline, 58, Color(1, 0.96, 0.86), logo.offset_bottom + 10.0]]
	if cta != "":
		lines.append([cta, 76, Color(1, 0.84, 0.3), logo.offset_bottom + 120.0])
	for line in lines:
		var l := Label.new()
		l.text = line[0]
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		l.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
		l.offset_top = line[3]
		l.offset_bottom = line[3] + 100.0
		l.add_theme_font_override("font", font)
		l.add_theme_font_size_override("font_size", line[1])
		l.add_theme_color_override("font_color", line[2])
		l.add_theme_color_override("font_outline_color", Color(0.07, 0.04, 0.03))
		l.add_theme_constant_override("outline_size", 18)
		l.pivot_offset = Vector2(960, 50)
		layer.add_child(l)
		l.scale = Vector2(0.6, 0.6)
		l.modulate.a = 0.0
		var tw := l.create_tween()
		tw.tween_interval(0.5 if line[1] == 58 else 0.9)
		tw.tween_property(l, "modulate:a", 1.0, 0.15)
		tw.parallel().tween_property(l, "scale", Vector2.ONE, 0.35).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	return layer


# --- The shoot ----------------------------------------------------------------------

func _run() -> void:
	await setup_world()
	await _title_card()
	await _day_village()
	await _day_farm()
	await _day_build()
	await _day_shop()
	await _dusk()
	await _night_minigun()
	await _night_rocket()
	await _duel_bomb()
	await _ko_launch()
	await _raid()
	await _mega_blue()
	await _victory()
	await _end_card()

	var f := FileAccess.open(out_dir.path_join("marks.json"), FileAccess.WRITE)
	f.store_string(JSON.stringify({"fps": 30, "title": GameConfig.GAME_TITLE, "title_top": GameConfig.GAME_TITLE_TOP,
		"title_bottom": GameConfig.GAME_TITLE_BOTTOM, "tagline": GameConfig.GAME_TAGLINE,
		"beats": beats}, "\t"))
	f.close()
	print("marks: ", beats.size(), " beats")
	finish()


## Loads the game and grows a late-game village by day 4 (also used by v09_store_shots.gd).
func setup_world() -> void:
	gs = root.get_node("GameState")
	tm = root.get_node("TimeManager")
	events = root.get_node("Events")
	root.size = Vector2i(1920, 1080)
	root.get_node("Medals").persist = false
	# The shoot autosaves at dawn: keep the player's real save and put it back at the end.
	_had_save = FileAccess.file_exists(GameConfig.SAVE_PATH)
	if _had_save:
		_save_backup = FileAccess.get_file_as_bytes(GameConfig.SAVE_PATH)
	root.get_node("SaveManager").clear_pending()
	gs.reset()
	tm.reset()
	root.get_node("Progress").paused = true
	# The cut lays its own soundtrack; keep the game's sound effects.
	var music_bus := AudioServer.get_bus_index("Music")
	if music_bus >= 0:
		AudioServer.set_bus_mute(music_bus, true)
	seed(9)
	change_scene_to_file("res://scenes/main/main.tscn")
	await wait(0.6)
	main = current_scene
	player = get_first_node_in_group("player")
	neighbor = get_first_node_in_group("enemy")
	waves = main.get_node("Waves")
	village = main.get_node("Overworld/YSort/RedVillage")
	main.get_node("Fun").auto_events = false
	main.get_node("Mayhem").drop_chance_override = 0.0
	waves.enabled_override = 0
	gs.neighbor_dodge_chance_override = 0.0
	set_hud("clean")

	# A grown village: Town Hall Lv 5, homes, armory, turrets... (DefenseSite4 stays
	# empty for the build beat).
	gs.add_coins(60000)
	gs.add_wood(6000)
	for i in 4:
		gs.upgrade_village()
	for id in [&"sword", &"pistol", &"shotgun", &"smg", &"rifle", &"rocket", &"minigun"]:
		gs.buy_weapon(id)
	build("VillageSite1", &"mushroom_home", 3)
	build("VillageSite2", &"armory", 3)
	build("VillageSite3", &"guard_hut", 2)
	build("VillageSite4", &"market_stall", 2)
	build("VillageSite5", &"farmhand_hut", 2)
	build("VillageSite6", &"woodcutter_hut", 2)
	build("VillageSite7", &"mushroom_home", 2)
	build("VillageSite8", &"target_range", 1)
	build("DefenseSite1", &"spore_turret", 3)
	build("DefenseSite2", &"mortar", 2)
	build("DefenseSite3", &"barricade", 2)
	gs.coins = 2480
	gs.wood = 140
	village.jobs_enabled_override = 1
	var pop: int = gs.get_population()
	gs.set_villager_job_count(&"wood", 0)
	gs.set_villager_job_count(&"farm", ceili(pop * 0.5))
	gs.set_villager_job_count(&"wood", maxi(0, pop - gs.get_villager_job_count(&"farm") - 2))
	gs.day_number = 4
	events.run_changed.emit()  # the run badge reads the day
	tm.time_left = 60.0
	await equip(&"pistol")
	await wait(2.0)  # villagers walk out to work


## Deletes the shoot's save, puts the player's real one back and quits.
func finish() -> void:
	root.get_node("SaveManager").delete_save()
	if _had_save:
		var back := FileAccess.open(GameConfig.SAVE_PATH, FileAccess.WRITE)
		back.store_buffer(_save_backup)
		back.close()
	quit()


# --- Beats --------------------------------------------------------------------------

## The two rivals glare at each other in front of their houses; the logo drops in.
func _title_card() -> void:
	place(Vector2(640, 830), Vector2.RIGHT, 1.6)
	await calm_neighbor(Vector2(820, 836))
	neighbor.set_physics_process(false)
	neighbor.sprite.flip_h = true
	await wait(0.3)
	await beat("title_card", "none")
	_card_layer = card(GameConfig.GAME_TAGLINE, "", 0.35)
	await wait(4.0)
	end_beat()
	_card_layer.queue_free()
	neighbor.set_physics_process(true)


## A wide walk through the village while the villagers farm and chop.
func _day_village() -> void:
	await equip(&"fists")
	place(Vector2(-1380, 760), Vector2.RIGHT, 1.35)
	await wait(0.4)
	await beat("day_village")
	Input.action_press(&"move_right")
	await wait(5.0)
	Input.action_release(&"move_right")
	end_beat()


## Plant, water, harvest a golden flower on the field next to the shop.
func _day_farm() -> void:
	var plot = null
	for p in get_nodes_in_group("red_plot"):
		if p.is_unlocked() and (plot == null or p.global_position.distance_to(Vector2(331, 825)) < 10.0):
			plot = p
	var spots: Array = plot.spots
	for i in spots.size():
		var s = spots[i]
		s.stage = [5, 5, 3, 2, 0, 0, 4, 5][i]
		s.water = GameConfig.WATER_LASTS_SEC
		s._refresh_visual(false)
	spots[1]._set_golden(true)
	place(plot.global_position + Vector2(-150, 40), Vector2.RIGHT, 2.0)
	await wait(0.5)
	await beat("day_farm")
	await wait(0.4)
	for i in [4, 5]:
		player.global_position = spots[i].global_position + Vector2(-40, 10)
		spots[i].interact(player)  # plant
		await wait(0.45)
		spots[i].interact(player)  # water
		await wait(0.55)
	for i in [0, 1, 7]:
		player.global_position = spots[i].global_position + Vector2(-40, 10)
		spots[i].interact(player)  # harvest (the golden one pays extra)
		await wait(0.55)
	await wait(0.4)
	end_beat()


## The build menu on an empty defense lot, then the new defense pops up.
func _day_build() -> void:
	place(Vector2(200, 720), Vector2.RIGHT, 2.0)
	await wait(0.3)
	await beat("day_build")
	events.open_build_menu_requested.emit("DefenseSite4")
	await wait(1.6)
	var menu = main.get_node("BuildMenu")
	build("DefenseSite4", &"tesla_shroom", 1)
	await wait(0.4)
	menu.close()
	await wait(1.4)
	end_beat()


## The gun shop (GUNS tab).
func _day_shop() -> void:
	await beat("day_shop")
	events.open_shop_requested.emit()
	await wait(2.6)
	main.get_node("ShopMenu").close()
	end_beat()


## Sunset into night: the sky darkens, NIGHT banner, the war horn, wave 1.
func _dusk() -> void:
	await equip(&"rifle")
	place(Vector2(700, 810), Vector2.RIGHT, 1.6)
	await calm_neighbor(Vector2(1500, 380), MARCH)
	tm.time_left = GameConfig.TWILIGHT_SEC + 0.6
	await wait(0.2)
	await beat("dusk", "full")
	await wait_until(func() -> bool: return tm.is_night(), 10.0)
	tm.time_left = 48.0
	waves.enabled_override = 1
	waves.timing_scale = 0.12
	waves.start_night(gs.day_number)
	await wait(2.6)
	end_beat()


## The minigun shreds a raid wave next to the turrets.
func _night_minigun() -> void:
	await equip(&"minigun")
	place(Vector2(760, 800), Vector2.RIGHT, 2.0)
	var t := 0.0
	while waves.get_alive().size() < 5 and t < 8.0:
		await wait(0.2)
		t += 0.2
	await wait(1.2)
	await beat("night_minigun")
	Input.action_press(&"attack")
	for i in 110:
		var alive: Array = waves.get_alive()
		var target := Vector2(1300, 780)
		if not alive.is_empty():
			alive.sort_custom(func(a, b) -> bool: return a.global_position.distance_to(player.global_position) < b.global_position.distance_to(player.global_position))
			target = alive[0].global_position + Vector2(0, -20)
		player.aim = (target - player.global_position).normalized()
		player.sprite.flip_h = player.aim.x < 0.0
		await wait(0.05)
	Input.action_release(&"attack")
	end_beat()
	waves.enabled_override = 0
	waves._stop()
	clear_raiders()
	await wait(0.6)


## A rocket into a crowd: fireball, raiders launched (the trailer's cold open).
func _night_rocket() -> void:
	await equip(&"rocket")
	var crowd := Vector2(1640, 760)
	raiders_near(crowd, [&"grunt", &"grunt", &"shield", &"gunner", &"grunt"], Vector2(55, 40), true)
	place(Vector2(1330, 770), Vector2.RIGHT, 2.0)
	await wait(0.5)
	await beat("night_rocket")
	await wait(0.5)
	fire_at(crowd)
	await wait(2.4)
	end_beat()
	clear_raiders()


## His spore bomb: the ring fills, you roll out, it blows.
func _duel_bomb() -> void:
	await equip(&"shotgun")
	# The open meadow east of his house: nothing tall to hide behind.
	place(Vector2(1360, 800), Vector2.RIGHT, 2.0)
	await calm_neighbor(Vector2(1660, 770), MARCH)
	neighbor.health.setup(4000)  # survives the turrets and the two answers below
	var duel = neighbor.get_node_or_null("Duel")
	var thrown := [false]
	var on_tactic := func(kind: StringName, _p: Vector2) -> void:
		if kind == &"bomb_throw":
			thrown[0] = true
	events.neighbor_tactic.connect(on_tactic)
	await wait(0.2)
	await beat("duel_bomb")
	if duel:
		duel._bomb_cooldown = 0.0
	await wait_until(func() -> bool: return thrown[0], 2.5)
	neighbor._attack_cooldown = 99.0
	await wait(0.7)
	Input.action_press(&"move_up")
	Input.action_press(&"dodge")
	await wait(0.15)
	Input.action_release(&"dodge")
	await wait(0.4)
	Input.action_release(&"move_up")
	await wait(1.6)
	# Answer with the boomstick.
	for i in 2:
		fire_at(neighbor.global_position + Vector2(0, -10))
		await wait(0.45)
	end_beat()
	events.neighbor_tactic.disconnect(on_tactic)


## A critical sword hit sends him flying (slow-mo, flash, coins).
func _ko_launch() -> void:
	await equip(&"sword")
	place(Vector2(1380, 790), Vector2.RIGHT, 2.0)
	await calm_neighbor(Vector2(1440, 790), CHASE)
	await wait(0.4)
	await beat("ko_launch")
	await wait(0.4)
	neighbor.health.current_health = 3
	gs.crit_chance_override = 1.0
	player._attack_cooldown = 0.0
	player.attack()
	await wait(2.2)
	gs.crit_chance_override = -1.0
	end_beat()


## While he's out: smash his house with the boomstick.
func _raid() -> void:
	await equip(&"shotgun")
	var house = get_first_node_in_group("blue_house")
	place(house.global_position + Vector2(-190, 40), Vector2.RIGHT, 2.0)
	house.health.current_health = mini(house.health.current_health, 60)
	await wait(0.3)
	await beat("raid")
	for i in 6:
		player._attack_cooldown = 0.0
		fire_at(house.global_position + Vector2(0, -30))
		await wait(0.42)
		if house.is_destroyed():
			break
	await wait(1.6)
	end_beat()


## Blood moon: MEGA BLUE slams, you roll through the shockwave, his charge lane.
func _mega_blue() -> void:
	clear_raiders()
	await go_night(5, 70.0)
	neighbor = get_first_node_in_group("enemy")
	if not await wait_until(func() -> bool: return neighbor.boss != null, 15.0):
		print("  MEGA BLUE never showed up")
		return
	var brain = neighbor.boss
	await equip(&"smg")
	# West of his (grown) village, so MEGA BLUE stays on screen.
	neighbor.global_position = Vector2(1400, 760)
	neighbor._knockback = Vector2.ZERO
	place(Vector2(1140, 800), Vector2.RIGHT, 1.8)
	await wait(1.6)
	await beat("mega_blue")
	await wait(0.6)
	await wait_until(func() -> bool: return brain.get_move_name() == "FIGHT", 3.0)
	brain.force_move(&"slam")
	await wait_until(func() -> bool: return brain.get_move_name() == "SLAM_WINDUP", 3.0)
	Input.action_press(&"attack")
	await wait(0.9)
	Input.action_release(&"attack")
	await wait_until(func() -> bool: return brain.get_move_name() != "SLAM_WINDUP", 3.0)
	await wait(0.15)
	Input.action_press(&"move_right")
	Input.action_press(&"dodge")
	await wait(0.15)
	Input.action_release(&"dodge")
	await wait(0.35)
	Input.action_release(&"move_right")
	await wait(1.2)
	await wait_until(func() -> bool: return brain.get_move_name() == "FIGHT", 4.0)
	place(Vector2(1120, 790), Vector2.RIGHT, 1.8)
	neighbor.global_position = Vector2(1440, 730)
	brain.force_move(&"charge")
	await wait_until(func() -> bool: return brain.get_move_name() == "CHARGE", 4.0)
	await wait(1.2)
	end_beat()


## The finale. RUN's victory screen when the run director offers one for trailers
## (`trailer_victory()`), else the MEGA BLUE knock-out (flash, slow-mo, coins, drops).
func _victory() -> void:
	var run = main.get_node_or_null("Run")
	if run and run.has_method("trailer_victory"):
		await beat("victory", "full")
		# A good run's numbers on the results (the shoot skips the nights it does not film).
		var arcade := root.get_node("Arcade")
		var progress := root.get_node("Progress")
		progress.records.nights_survived = gs.run_nights
		progress.records.best_combo = maxi(int(progress.records.best_combo), 27)
		arcade.kos = maxi(arcade.kos, 86)
		arcade.level = maxi(arcade.level, 11)
		for id in [&"thicc_stem", &"angry_spores", &"zoomies", &"eagle_eye", &"quick_hands", &"roll_model"]:
			arcade.add_perk(id)
		run.trailer_victory()  # pauses the tree; wait() below keeps running (process_always)
		# The results live on MetaOverlay (hidden in every other beat); its medal toasts stay off.
		var meta := main.get_node_or_null("MetaOverlay") as CanvasLayer
		if meta:
			meta.visible = true
			for c in meta.get_children():
				if c is CanvasLayer:
					c.visible = true
			if meta.get("_toast_root") is CanvasItem:
				meta._toast_root.visible = false
		await wait(6.5)  # the whole tally (the cut uses the first seconds)
		end_beat()
		# The end card runs over the live village: results away, game unpaused.
		if meta:
			meta.visible = false
		paused = false
		return
	if neighbor.boss == null:
		return
	main.get_node("Mayhem").drop_chance_override = 1.0
	await equip(&"sword")
	# Open ground by his field (his grown village would hide the launch further east).
	neighbor.global_position = Vector2(1210, 770)
	neighbor._knockback = Vector2.ZERO
	place(Vector2(1140, 780), Vector2.RIGHT, 1.8)
	await wait(0.2)
	await beat("victory")
	await wait(0.3)
	neighbor.health.current_health = 3
	gs.crit_chance_override = 1.0
	player._attack_cooldown = 0.0
	player.attack()
	await wait(0.15)
	if not neighbor.is_knocked_out():
		neighbor.note_hit(Vector2.RIGHT, 1.0)
		neighbor.take_damage(99999, player)
	await wait(3.4)
	gs.crit_chance_override = -1.0
	end_beat()


## The end card over the night village: logo, tagline, call to action.
func _end_card() -> void:
	var house = get_first_node_in_group("red_house")
	place(house.global_position + Vector2(160, -20), Vector2.LEFT, 1.4)
	await wait(0.5)
	await beat("end_card", "none")
	var mayhem := main.get_node_or_null("Mayhem")
	if mayhem and mayhem.get("boss_bar") is CanvasItem:
		mayhem.boss_bar.visible = false  # MEGA BLUE's bar would sit on the logo
	_card_layer = card(GameConfig.GAME_TAGLINE, "WISHLIST NOW", 0.5)
	await wait(5.0)
	end_beat()
