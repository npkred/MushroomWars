extends SceneTree
## Stream A4 (world) screenshots: terrain, road, sky, grass and colour grading
## across the whole overworld at different times of day.
##
## Run (needs a display, e.g. xvfb):
##   xvfb-run -a -s "-screen 0 1920x1080x24" godot --rendering-driver opengl3 \
##       --path . -s res://tests/shots/a4_world.gd -- <out_dir> [filter]
## The optional filter only takes shots whose name contains it (faster).
## Same autoload caveat as smoke_test.gd: no class names that use autoloads.

var out_dir := "user://shots_a4"
var filter := ""
var _cam: Camera2D
var _player
var _gs: Node
var _tm: Node


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		out_dir = args[0]
	if args.size() > 1:
		filter = args[1]
	DirAccess.make_dir_recursive_absolute(out_dir)
	_run.call_deferred()


func wait(sec: float) -> void:
	await create_timer(sec).timeout


## Freeze the clock at `time_left` seconds before the end of the phase.
func set_time(night: bool, time_left: float, day_number: int = 2) -> void:
	_gs.day_number = day_number
	if _tm.is_night() != night:
		_tm.advance_phase()
		_gs.day_number = day_number
	_tm.time_left = time_left
	_tm.running = false


## Free camera (not following the player) at `center` with `zoom`.
func look(center: Vector2, zoom: float) -> void:
	if _cam == null:
		_cam = Camera2D.new()
		current_scene.add_child(_cam)
	_cam.global_position = center
	_cam.zoom = Vector2.ONE * zoom
	_cam.make_current()


## The player's own camera (2x, limited to the world) with the player at `pos`.
func follow(pos: Vector2) -> void:
	_player.global_position = pos
	var cam: Camera2D = _player.get_node("Camera2D")
	cam.make_current()
	cam.reset_smoothing()


## One shot: set the time, place the camera, wait, save.
## where: Vector3(x, y, zoom); zoom 0 = the player's camera with the player at x, y.
func shot(name: String, night: bool, time_left: float, where: Vector3, day_number: int = 2) -> void:
	if filter != "" and not name.contains(filter):
		return
	set_time(night, time_left, day_number)
	if where.z > 0.0:
		look(Vector2(where.x, where.y), where.z)
	else:
		follow(Vector2(where.x, where.y))
	await wait(0.45)
	await process_frame
	await process_frame
	root.get_texture().get_image().save_png(out_dir.path_join(name + ".png"))
	print("saved ", name)


func _run() -> void:
	_gs = root.get_node("GameState")
	_tm = root.get_node("TimeManager")
	var sm: Node = root.get_node("SaveManager")
	root.size = Vector2i(1920, 1080)
	_gs.reset()
	_tm.reset()
	sm.clear_pending()
	root.get_node("Arcade").paused = true
	root.get_node("Progress").paused = true
	change_scene_to_file("res://scenes/main/main.tscn")
	await wait(0.6)
	_player = get_first_node_in_group("player")
	_player.frozen = true
	get_first_node_in_group("enemy").process_mode = Node.PROCESS_MODE_DISABLED
	for n in ["HUD", "ArcadeOverlay", "MetaOverlay"]:
		var layer = current_scene.get_node_or_null(n)
		if layer:
			layer.visible = false
	var plot = get_first_node_in_group("red_plot")
	for i in plot.spots.size():
		plot.spots[i].stage = [5, 4, 3, 2, 5, 3, 5, 4][i]
		plot.spots[i]._refresh_visual(false)

	const DAY := false
	const NIGHT := true
	# Midday: the whole world in two 1:1 halves, then the in-game 2x camera.
	await shot("a4_01_wide_east_day", DAY, 70.0, Vector3(960, 540, 1))
	await shot("a4_02_wide_west_day", DAY, 70.0, Vector3(-480, 540, 1))
	await shot("a4_03_sky_day_center", DAY, 70.0, Vector3(330, 520, 0))
	await shot("a4_04_sky_day_east", DAY, 100.0, Vector3(1500, 520, 0))
	await shot("a4_05_road_farm", DAY, 70.0, Vector3(400, 860, 0))
	await shot("a4_06_road_east", DAY, 70.0, Vector3(1500, 900, 0))
	await shot("a4_07_homestead", DAY, 70.0, Vector3(-560, 720, 0))
	await shot("a4_08_homestead_far_west", DAY, 70.0, Vector3(-1150, 560, 0))
	await shot("a4_09_houses", DAY, 70.0, Vector3(820, 700, 0))
	# Dusk: golden light and rays, then late dusk.
	await shot("a4_10_dusk", DAY, 5.0, Vector3(900, 540, 0))
	await shot("a4_11_dusk_ground", DAY, 2.5, Vector3(500, 760, 0))
	await shot("a4_12_wide_dusk", DAY, 4.5, Vector3(960, 540, 1))
	# Night (moonlit), wide and on the ground near the lamps.
	await shot("a4_13_night_sky", NIGHT, 40.0, Vector3(640, 540, 0))
	await shot("a4_14_night_ground", NIGHT, 40.0, Vector3(600, 820, 0))
	await shot("a4_15_wide_night", NIGHT, 40.0, Vector3(960, 540, 1))
	# Dawn (end of the night: the sun comes up on the left).
	await shot("a4_16_dawn", NIGHT, 4.0, Vector3(1200, 540, 0))
	# Blood moon (every 5th night).
	await shot("a4_17_blood_moon_sky", NIGHT, 40.0, Vector3(900, 540, 0), 5)
	await shot("a4_18_blood_moon_ground", NIGHT, 40.0, Vector3(500, 830, 0), 5)
	await shot("a4_19_wide_blood_moon", NIGHT, 40.0, Vector3(960, 540, 1), 5)
	await shot("a4_20_wide_west_night", NIGHT, 30.0, Vector3(-480, 540, 1))
	# v0.11: the south meadow.
	await shot("a4_21_south_meadow", DAY, 70.0, Vector3(400, 1250, 0))
	await shot("a4_22_south_wide", DAY, 70.0, Vector3(480, 1080, 1))
	await shot("a4_23_south_night", NIGHT, 40.0, Vector3(-600, 1300, 0))

	# How it looks in play, with the HUD.
	current_scene.get_node("HUD").visible = true
	await shot("a4_21_day_hud", DAY, 90.0, Vector3(330, 870, 0))
	# Indoors: the sky and terrain must not show.
	if filter == "" or "a4_22_interior".contains(filter):
		var shop_room = root.find_child("ShopInterior", true, false)
		_player.enter_area(shop_room, shop_room.get_entry_position() + Vector2(0, -60))
		var pos: Vector2 = _player.global_position
		await shot("a4_22_interior", DAY, 90.0, Vector3(pos.x, pos.y, 0))

	sm.delete_save()
	quit(0)
