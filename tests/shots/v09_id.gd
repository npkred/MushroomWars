extends SceneTree
## v0.9 [ID] look check: the new face style in the real game. Title screen (logo +
## the two rivals), the village by day (villagers, hero, neighbor, co-op buddy), a
## night fight close-up (neighbor winding up, raiders, MEGA BLUE), every face of
## every sheet side by side, and the faces in medal / power-up / UI art.
## Needs a real display (xvfb):
##   xvfb-run -a -s "-screen 0 1920x1080x24" godot --rendering-driver opengl3 --fixed-fps 30 \
##       --path . -s res://tests/shots/v09_id.gd -- <output_folder>
## Same autoload caveat as smoke_test.gd: no class names that use autoloads.

const SHEET_DIR := "res://assets/sprites/characters/hd/"
## Sheets shown in the lineup (missing ones are skipped).
const LINEUP: Array[StringName] = [&"player", &"buddy", &"neighbor", &"helper_red", &"helper_blue",
	&"shopkeeper", &"villager_red_1", &"villager_red_2", &"villager_red_3", &"villager_red_4",
	&"villager_red_5", &"villager_red_6", &"villager_blue_1", &"villager_blue_2", &"villager_blue_3",
	&"raider_grunt", &"raider_gunner", &"raider_bomber", &"raider_shield", &"goblin"]
## Frames shown per sheet: idle, eyebrow waggle, windup (rage), hurt (pain), KO, roll.
const LINEUP_FRAMES: Array[int] = [0, 1, 6, 8, 9, 10]

var out_dir := "user://screenshots_v09_id"
var gs: Node
var tm: Node
var main: Node
var player
var neighbor


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		out_dir = args[0]
	DirAccess.make_dir_recursive_absolute(out_dir)
	_run.call_deferred()


func shot(shot_name: String) -> void:
	await process_frame
	await process_frame
	root.get_texture().get_image().save_png(out_dir.path_join(shot_name + ".png"))
	print("saved ", shot_name)


func wait(sec: float) -> void:
	await create_timer(sec, true, false, true).timeout


func place(pos: Vector2) -> void:
	player.global_position = pos
	player._knockback = Vector2.ZERO
	player.velocity = Vector2.ZERO
	player.camera.reset_smoothing()


## A static sprite showing one sheet frame (feet at `pos`), like CharacterLook does.
func puppet(parent: Node, id: StringName, frame: int, pos: Vector2, flip := false, size := 1.0) -> Sprite2D:
	var path := SHEET_DIR + String(id) + ".png"
	if not ResourceLoader.exists(path):
		return null
	var sheet: Texture2D = load(path)
	var boss := id == &"boss_mega_blue"
	var fsize := Vector2(352, 320) if boss else Vector2(160, 144)
	var count := int(sheet.get_width() / fsize.x)
	if frame >= count:
		return null
	var atlas := AtlasTexture.new()
	atlas.atlas = sheet
	atlas.region = Rect2(Vector2(frame * fsize.x, 0.0), fsize)
	var s := Sprite2D.new()
	s.texture = atlas
	s.centered = false
	s.offset = -(Vector2(176, 314) if boss else Vector2(80, 140))
	s.scale = Vector2.ONE * 0.5 * size
	s.flip_h = flip
	s.position = pos
	parent.add_child(s)
	return s


## One page of the face lineup on its own canvas layer: each sheet's LINEUP_FRAMES
## side by side at 1:1, its name above. The last page also gets MEGA BLUE.
func face_page(ids: Array, with_boss: bool) -> CanvasLayer:
	var layer := CanvasLayer.new()
	layer.layer = 30
	root.add_child(layer)
	var bg := ColorRect.new()
	bg.color = Color(0.42, 0.62, 0.34)
	bg.size = Vector2(1920, 1080)
	layer.add_child(bg)
	var k := 0
	for id in ids:
		var origin := Vector2(960 * (k % 2), 144 * int(k / 2.0) + 8)
		var col := 0
		for f in LINEUP_FRAMES:
			var tex := frame_texture(id, f)
			if tex == null:
				continue
			var r := TextureRect.new()
			r.texture = tex
			r.position = origin + Vector2(col * 160, 0)
			layer.add_child(r)
			col += 1
		var label := Label.new()
		label.text = String(id)
		label.position = origin + Vector2(6, -4)
		label.add_theme_font_size_override("font_size", 16)
		layer.add_child(label)
		k += 1
	if with_boss:
		var y := 144 * int(ceil(ids.size() / 2.0)) + 8
		var col := 0
		for f in [0, 6, 8, 9]:
			var tex := frame_texture(&"boss_mega_blue", f)
			if tex == null or y + 320 > 1080:
				continue
			var r := TextureRect.new()
			r.texture = tex
			r.position = Vector2(col * 352, y)
			layer.add_child(r)
			col += 1
	return layer


## Hides (or shows again) every UI canvas layer (HUD, arcade, meta, menus) for close-ups.
func hide_ui(hidden: bool) -> void:
	for n in root.find_children("*", "CanvasLayer", true, false):
		var cl := n as CanvasLayer
		if cl.layer >= 3 and cl.layer < 30:
			cl.visible = not hidden


func frame_texture(id: StringName, frame: int) -> Texture2D:
	var path := SHEET_DIR + String(id) + ".png"
	if not ResourceLoader.exists(path):
		return null
	var sheet: Texture2D = load(path)
	var fsize := Vector2(352, 320) if id == &"boss_mega_blue" else Vector2(160, 144)
	if (frame + 1) * fsize.x > sheet.get_width():
		return null
	var atlas := AtlasTexture.new()
	atlas.atlas = sheet
	atlas.region = Rect2(Vector2(frame * fsize.x, 0.0), fsize)
	return atlas


func _run() -> void:
	gs = root.get_node("GameState")
	tm = root.get_node("TimeManager")
	root.size = Vector2i(1920, 1080)
	root.get_node("Medals").persist = false
	root.get_node("SaveManager").clear_pending()
	gs.reset()
	tm.reset()
	root.get_node("Progress").paused = true
	root.get_node("Arcade").paused = true
	Fx.hit_stop_enabled = false

	# 1. Title screen: the logo has dropped in, the rivals glare at each other.
	change_scene_to_file("res://scenes/ui/title_screen/title_screen.tscn")
	await wait(3.2)
	await shot("01_title")

	# 2. The village by day.
	change_scene_to_file("res://scenes/main/main.tscn")
	await wait(0.8)
	main = current_scene
	player = get_first_node_in_group("player")
	neighbor = get_first_node_in_group("enemy")
	main.get_node("Fun").auto_events = false
	main.get_node("Waves").enabled_override = 0
	main.get_node("Mayhem").drop_chance_override = 0.0
	gs.coins = 5000
	gs.wood = 2000
	gs.upgrade_village()
	gs.upgrade_village()
	gs.build("VillageSite1", &"mushroom_home")
	gs.upgrade_building("VillageSite1")
	gs.build("VillageSite2", &"mushroom_home")
	await wait(0.6)
	tm.time_left = 999.0
	var ysort: Node = player.get_parent()
	var village = main.get_node_or_null("Overworld/YSort/RedVillage")
	var hall: Node2D = null
	for h in get_nodes_in_group("red_house"):
		hall = h
	var center := Vector2(560, 900) if hall == null else hall.global_position + Vector2(40, 90)
	place(center)
	neighbor.set_physics_process(false)
	neighbor.global_position = center + Vector2(150, 8)
	neighbor.get_node("Sprite2D").flip_h = true
	var buddy := puppet(ysort, &"buddy", 0, center + Vector2(-60, 14))
	var i := 0
	if village:
		for v in get_nodes_in_group("red_villager"):
			if i >= 6:
				break
			v.set_physics_process(false)
			v.global_position = center + Vector2(-210 + 52 * i, 46 + 12 * (i % 2))
			i += 1
	await wait(1.2)
	await shot("02_day_village")
	hide_ui(true)
	player.camera.zoom = Vector2(4, 4)
	player.camera.reset_smoothing()
	await wait(0.4)
	await shot("03_day_closeup")
	if buddy:
		buddy.queue_free()

	# 3. Every face of every sheet at game scale (sheet pixels 1:1 on screen, the same
	# size as in game under the 2x camera): 2 sheets per row, 7 rows per page.
	hide_ui(false)
	var pages: Array = [[]]
	for id in LINEUP:
		if not ResourceLoader.exists(SHEET_DIR + String(id) + ".png"):
			continue
		if pages[-1].size() >= 14:
			pages.append([])
		pages[-1].append(id)
	var page_no := 0
	for page in pages:
		var page_layer := face_page(page, page_no == pages.size() - 1)
		await wait(0.3)
		await shot("%02d_faces_%s" % [4 + page_no, "abc"[page_no]])
		page_layer.queue_free()
		page_no += 1

	# 4. Night fight close-up: the neighbor winds up, raiders close in, MEGA BLUE looms.
	tm.advance_phase()
	tm.time_left = 999.0
	await wait(0.4)
	player.visible = true
	var spot := Vector2(1150, 820)
	player.camera.zoom = Vector2(2, 2)
	place(spot)
	player.aim = Vector2.RIGHT
	player.health.setup(5000)
	neighbor.global_position = spot + Vector2(95, -6)
	neighbor.get_node("Sprite2D").flip_h = true
	var look = neighbor.get_node("CharacterLook")
	var waves = main.get_node("Waves")
	var cast := []
	for s in [[&"grunt", Vector2(-110, 30)], [&"gunner", Vector2(170, 40)], [&"bomber", Vector2(-170, -30)]]:
		var r = waves.spawn_raider(s[0], 0, spot + s[1])
		if r:
			r.set_physics_process(false)
			cast.append(r)
	var night_grid := Node2D.new()
	ysort.add_child(night_grid)
	puppet(night_grid, &"boss_mega_blue", 6, spot + Vector2(260, -40), true)
	puppet(night_grid, &"goblin", 6, spot + Vector2(-260, 20))
	await wait(4.0)  # the NIGHT banner fades
	look.force_pose(2, 3.0)  # WINDUP: rage face
	await wait(0.2)
	await shot("07_night_fight")
	hide_ui(true)
	player.camera.zoom = Vector2(3.5, 3.5)
	place(spot + Vector2(40, 0))
	look.force_pose(2, 3.0)
	await wait(0.3)
	await shot("08_night_closeup")
	night_grid.queue_free()

	# 5. Faces in the other art: power-ups, medal badges, UI icons.
	var layer := CanvasLayer.new()
	layer.layer = 30
	main.add_child(layer)
	var bg := ColorRect.new()
	bg.color = Color(0.34, 0.5, 0.3)
	bg.size = Vector2(1920, 1080)
	layer.add_child(bg)
	var pics := ["res://assets/sprites/mayhem/powerup_rage.png", "res://assets/sprites/mayhem/powerup_heal.png",
		"res://assets/sprites/mayhem/powerup_speedy.png", "res://assets/sprites/mayhem/powerup_spore_bomb.png",
		"res://assets/sprites/ui/medals/bronze_troll.png", "res://assets/sprites/ui/medals/silver_rage.png",
		"res://assets/sprites/ui/medals/bronze_goblin.png", "res://assets/sprites/ui/medals/gold_goblin.png",
		"res://assets/sprites/ui/hd/villager.png", "res://assets/sprites/ui/hd/tab_hero.png",
		"res://assets/sprites/fun/hd/target_blue.png", "res://assets/sprites/fun/hd/target_friend.png",
		"res://assets/branding/icon_256.png"]
	var x := 40.0
	var y := 60.0
	for p in pics:
		if not ResourceLoader.exists(p):
			continue
		var tex: Texture2D = load(p)
		var r := TextureRect.new()
		r.texture = tex
		r.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		r.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		r.size = Vector2(260, 260)
		r.position = Vector2(x, y)
		layer.add_child(r)
		x += 290.0
		if x > 1700.0:
			x = 40.0
			y += 320.0
	await wait(0.3)
	await shot("09_art_faces")
	quit()
