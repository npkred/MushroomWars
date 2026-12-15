extends SceneTree
## v0.12 RANCH screenshots: the sign before the pen, the menu (for sale / the ranch), the pen
## with animals by day (products waiting), fence level 2 + shed + watch beetle, and the
## night (asleep, a rustler at the gate).
##   xvfb-run -a -s "-screen 0 1920x1080x24" godot --rendering-driver opengl3 --fixed-fps 30 \
##       --path . -s res://tests/shots/v11_ranch.gd -- <out dir>

var out_dir := "user://screenshots_v11_ranch"
var player
var cam: Camera2D


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		out_dir = args[0]
	DirAccess.make_dir_recursive_absolute(out_dir)
	_run.call_deferred()


func shot(name: String) -> void:
	await process_frame
	await process_frame
	root.get_texture().get_image().save_png(out_dir.path_join(name + ".png"))
	print("saved ", name)


func wait(sec: float) -> void:
	await create_timer(sec).timeout


func look_at(pos: Vector2, zoom: float = 2.0) -> void:
	player.global_position = pos
	cam.zoom = Vector2(zoom, zoom)
	cam.reset_smoothing()
	await wait(0.3)


func _run() -> void:
	var gs: Node = root.get_node("GameState")
	var tm: Node = root.get_node("TimeManager")
	root.size = Vector2i(1920, 1080)
	gs.reset()
	tm.reset()
	root.get_node("SaveManager").clear_pending()
	root.get_node("Progress").paused = true
	root.get_node("Arcade").paused = true
	change_scene_to_file("res://scenes/main/main.tscn")
	await wait(0.6)
	player = get_first_node_in_group("player")
	cam = player.get_node("Camera2D")
	var area = get_first_node_in_group("ranch_area")
	var c: Vector2 = GameConfig.RANCH_PEN_CENTER
	gs.coins = 900
	gs.wood = 60
	gs.flowers = 20

	# 1. The sign before the pen, and the "for sale" menu.
	await look_at(area.sign_post.global_position + Vector2(-30, 22))
	await shot("v11_ranch_sign")
	area.open_menu()
	await wait(0.6)
	await shot("v11_ranch_menu_sale")
	area.menu.close()

	# 2. The pen with animals, products waiting.
	gs.build_ranch_pen()
	for kind in [&"snail", &"bee", &"beetle"]:
		gs.buy_ranch_animal(kind)
	gs.get_extra(&"ranch")["feed"] = 5
	var list: Array = gs.get_ranch_animals()
	list[0]["ready"] = 2
	list[1]["ready"] = 1
	list[2]["mood"] = 22
	root.get_node("Events").ranch_changed.emit()
	await look_at(c + Vector2(40, 96))
	await wait(1.5)
	await shot("v11_ranch_pen")
	await look_at(c + Vector2(0, 40), 3.0)
	await shot("v11_ranch_pen_close")
	area.open_menu()
	await wait(0.6)
	await shot("v11_ranch_menu")
	area.menu.close()

	# 3. Everything bought: bigger pen (shed), fence level 2, the watch beetle, a baby.
	gs.upgrade_levels[&"ranch_pen"] = 2
	gs.upgrade_levels[&"ranch_fence"] = 2
	gs.buy_ranch_watch()
	gs.buy_ranch_animal(&"ladybug")
	gs.add_ranch_animal(&"beetle", true)
	root.get_node("Events").upgrade_purchased.emit(&"ranch_fence", 2)
	await look_at(c + Vector2(-20, 96))
	await wait(2.0)
	await shot("v11_ranch_full")

	# 4. Night: asleep, and a rustler at the gate of an unguarded pen.
	gs.upgrade_levels.erase(&"ranch_fence")
	gs.get_extra(&"ranch").erase("watch")
	root.get_node("Events").upgrade_purchased.emit(&"ranch_fence", 0)
	gs.day_number = 2
	tm.advance_phase()
	await wait(1.0)
	area.spawn_rustler(area.get_gate_position() + Vector2(-90, 10))
	await wait(1.6)
	await shot("v11_ranch_night")
	tm.advance_phase()
	await wait(1.5)
	quit()
