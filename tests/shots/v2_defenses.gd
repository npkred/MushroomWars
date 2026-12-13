extends SceneTree
## Stream V2 screenshots: the tower defenses (Spore Turret, Puffball Mortar,
## Spike Barricade, Tesla Shroom) by day, at night in action, their levels,
## wrecked, and the range ring.
## Needs a real display (xvfb is fine):
##   godot --rendering-driver opengl3 --path . -s res://tests/shots/v2_defenses.gd -- <out_dir>
## Same autoload caveat as smoke_test.gd: no class names that use autoloads.

const SITE_SCENE := "res://scenes/village/build_site/build_site.tscn"
const HELPER_SCENE := "res://scenes/characters/helper/helper.tscn"

var out_dir := "user://screenshots/v2"
var cam: Camera2D
var main: Node
var ysort: Node
var gs: Node
var tm: Node
var minions: Array = []


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		out_dir = args[0]
	DirAccess.make_dir_recursive_absolute(out_dir)
	_run.call_deferred()


func shot(shot_name: String, frames: int = 3) -> void:
	for i in frames:
		await process_frame
	var img := root.get_texture().get_image()
	img.save_png(out_dir.path_join(shot_name + ".png"))
	print("saved ", shot_name)


func wait(sec: float) -> void:
	await create_timer(sec).timeout


## Waits (up to `limit` game seconds) until check() is true.
func until(check: Callable, limit: float = 4.0) -> bool:
	# (limit is game time: slow motion stretches it)
	var end := Time.get_ticks_msec() + int(limit * 1000.0 / Engine.time_scale)
	var frames := 0
	while Time.get_ticks_msec() < end:
		if check.call():
			return true
		await process_frame
		frames += 1
	print("  (gave up waiting after %d frames, time scale %.2f)" % [frames, Engine.time_scale])
	return false


func look(at: Vector2, zoom: float = 2.0) -> void:
	cam.global_position = at
	cam.zoom = Vector2(zoom, zoom)
	cam.make_current()
	await wait(0.25)


func hud(on: bool) -> void:
	for c in main.get_children():
		if c is CanvasLayer and c.layer >= 2:
			c.visible = on


func site(site_name: String):
	return ysort.get_node_or_null(site_name)


## Extra test-only defense lot (the game has two for now).
func add_lot(site_name: String, at: Vector2):
	var lot = (load(SITE_SCENE) as PackedScene).instantiate()
	lot.name = site_name
	lot.lot_kind = &"defense"
	lot.position = at
	ysort.add_child(lot)
	return lot


func set_level(site_id: String, level: int) -> void:
	while gs.get_building_level(site_id) < level:
		if not gs.upgrade_building(site_id):
			break


## A blue minion standing still (or walking toward `walk_to`), hard to knock out.
func minion(at: Vector2, frozen: bool = true):
	var m = (load(HELPER_SCENE) as PackedScene).instantiate()
	m.setup(GameConfig.Team.BLUE, GameConfig.HelperJob.MINION, at, minions.size())
	ysort.add_child(m)
	m.health.setup(99999)
	if frozen:
		m.set_physics_process(false)
	minions.append(m)
	return m


func clear_minions() -> void:
	for m in minions:
		if is_instance_valid(m):
			m.queue_free()
	minions.clear()


func _run() -> void:
	gs = root.get_node("GameState")
	tm = root.get_node("TimeManager")
	root.size = Vector2i(1920, 1080)
	gs.reset()
	tm.reset()
	root.get_node("SaveManager").clear_pending()
	root.get_node("Progress").paused = true
	root.get_node("Arcade").paused = true
	change_scene_to_file("res://scenes/main/main.tscn")
	await wait(0.6)
	main = current_scene
	var world: Node = main.get_node("Overworld")
	ysort = world.get_node("YSort")
	var player = get_first_node_in_group("player")
	var neighbor = get_first_node_in_group("enemy")
	neighbor.process_mode = Node.PROCESS_MODE_DISABLED
	neighbor.global_position = Vector2(1500, 300)
	player.global_position = Vector2(300, 760)
	cam = Camera2D.new()
	world.add_child(cam)
	hud(false)
	gs.add_coins(100000)
	gs.add_wood(10000)
	for i in 3:
		gs.upgrade_village()

	add_lot("DefenseSite3", Vector2(470, 540))
	add_lot("DefenseSite4", Vector2(880, 565))
	await wait(0.3)

	# --- Day: the lots, then turret + mortar ------------------------------------------
	await look(Vector2(700, 690), 1.0)
	await shot("v2_00_lots_empty_day")
	# Build menu helper: the range a mortar would have on lot 2.
	var previews = load("res://scenes/village/defenses/range_preview.gd")
	previews.show_on(site("DefenseSite2"), &"mortar", 1)
	await look(Vector2(790, 690), 1.4)
	await wait(0.4)
	await shot("v2_00b_range_preview_empty_lot")
	previews.clear(site("DefenseSite2"))
	gs.build("DefenseSite1", &"spore_turret")
	gs.build("DefenseSite2", &"mortar")
	await wait(0.8)
	await look(Vector2(700, 660), 2.0)
	await shot("v2_01_turret_mortar_day")
	await look(Vector2(610, 660), 4.0)
	await shot("v2_01b_turret_close_day")

	# --- Night: raiders come, the turret fires, the mortar lobs a shell ------------------
	tm.advance_phase()
	await wait(1.5)
	var turret = site("DefenseSite1").building_scene
	var mortar = site("DefenseSite2").building_scene
	minion(Vector2(835, 640))
	minion(Vector2(870, 668))
	minion(Vector2(1050, 640))
	minion(Vector2(1085, 670))
	await look(Vector2(720, 650), 2.6)
	slowmo(true)
	await until(func() -> bool: return turret.flash.visible and turret.shots_fired > 2)
	await shot("v2_02_night_turret_firing", 1)
	await look(Vector2(900, 600), 2.0)
	await until(_shell_mid, 6.0)
	await shot("v2_03_night_mortar_shell", 1)
	var booms := [0]
	root.get_node("Events").explosion.connect(func(_at: Vector2, _r: float, _team: int) -> void: booms[0] += 1)
	await until(func() -> bool: return booms[0] > 0, 3.0)
	await shot("v2_04_night_mortar_boom", 2)
	slowmo(false)
	await look(Vector2(610, 650), 3.0)
	player.global_position = Vector2(600, 770)
	await wait(0.6)
	slowmo(true)
	await until(func() -> bool: return turret.flash.visible)
	await shot("v2_05_turret_close_ring_night", 1)
	slowmo(false)
	player.global_position = Vector2(300, 760)
	clear_minions()

	# --- Barricade + Tesla Shroom (lots 3 and 4) ------------------------------------------
	tm.advance_phase()
	await wait(0.6)
	gs.build("DefenseSite3", &"barricade")
	gs.build("DefenseSite4", &"tesla_shroom")
	await wait(0.8)
	await look(Vector2(700, 620), 1.6)
	await shot("v2_06_all_four_day")
	await look(Vector2(470, 515), 4.0)
	await shot("v2_06b_barricade_close_day")
	await look(Vector2(880, 500), 4.0)
	await shot("v2_06c_tesla_close_day")

	# Levels 2 and 3, by day.
	for id in ["DefenseSite1", "DefenseSite2", "DefenseSite3", "DefenseSite4"]:
		set_level(id, 2)
	await wait(0.8)
	await look(Vector2(700, 620), 1.6)
	await shot("v2_07_all_four_l2_day")
	for id in ["DefenseSite1", "DefenseSite2", "DefenseSite3", "DefenseSite4"]:
		set_level(id, 3)
	await wait(0.8)
	await shot("v2_08_all_four_l3_day")
	await look(Vector2(700, 640), 3.0)
	await shot("v2_08b_turret_mortar_l3_close_day")
	await look(Vector2(470, 515), 4.0)
	await shot("v2_08c_barricade_l3_close_day")
	await look(Vector2(880, 490), 4.0)
	await shot("v2_08d_tesla_l3_close_day")

	# --- Night, Lv 3: everything at once -----------------------------------------------
	tm.advance_phase()
	await wait(1.5)
	var tesla = site("DefenseSite4").building_scene
	for p in [Vector2(1010, 580), Vector2(1050, 625), Vector2(1095, 600), Vector2(985, 530), Vector2(1120, 670),
			Vector2(840, 640), Vector2(455, 553), Vector2(492, 556), Vector2(1180, 640)]:
		minion(p)
	turret = site("DefenseSite1").building_scene
	await look(Vector2(790, 590), 1.6)
	slowmo(true)
	var zaps: int = tesla.zaps
	await until(func() -> bool: return tesla.zaps > zaps and turret.flash.visible, 8.0)
	await shot("v2_10_night_all_firing", 1)
	zaps = tesla.zaps
	await look(Vector2(960, 560), 2.6)
	await until(func() -> bool: return tesla.zaps > zaps, 8.0)
	await shot("v2_11_tesla_chain_zap", 1)
	await look(Vector2(740, 610), 2.6)
	await until(_cannon_ball, 10.0)
	await shot("v2_12_turret_l3_cannon", 1)
	var before: int = booms[0]
	await until(func() -> bool: return booms[0] > before, 3.0)
	await shot("v2_12b_turret_l3_cannon_hit", 2)
	slowmo(false)
	await look(Vector2(480, 520), 3.0)
	await wait(0.6)
	await shot("v2_13_barricade_spikes_night")

	# --- Wrecked: silent, dark, smoking -------------------------------------------------
	for id in ["DefenseSite1", "DefenseSite2", "DefenseSite3", "DefenseSite4"]:
		site(id).take_damage(999999)
	await wait(1.0)
	await look(Vector2(700, 620), 1.6)
	await shot("v2_14_wrecked_night")
	clear_minions()
	slowmo(false)
	gs.reset()
	# Let effects, shells and their timers run out before quitting (no leaks).
	await wait(2.0)
	quit(0)


## Slow motion for action shots (llvmpipe renders few frames: flashes would be missed).
func slowmo(on: bool) -> void:
	Engine.time_scale = 0.15 if on else 1.0


func _shells() -> Array:
	return ysort.get_children().filter(func(n: Node) -> bool: return n.has_method("progress") and n.has_method("_land"))


func _shell_mid() -> bool:
	for shell in _shells():
		if shell.progress() > 0.4 and shell.progress() < 0.7:
			return true
	return false


func _no_shells() -> bool:
	return _shells().is_empty()


## A spore cannon ball (DefenseShot with a blast) is flying.
func _cannon_ball() -> bool:
	for n in ysort.get_children():
		if "lift_start" in n and float(n.get("explosion_radius")) > 0.0:
			return true
	return false
