extends SceneTree
## v0.12 SEASON screenshots: the four seasons at the farm, each weather (rain, storm with a
## lightning tell, heat, snow + frozen pond, fog) and the HUD chip.
##   xvfb-run -a -s "-screen 0 1920x1080x24" godot --rendering-driver opengl3 --fixed-fps 30 \
##       --path . -s res://tests/shots/v11_season.gd -- <out dir>

var out_dir := "user://screenshots_v11_season"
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


func _run() -> void:
	var gs: Node = root.get_node("GameState")
	var tm: Node = root.get_node("TimeManager")
	root.size = Vector2i(1920, 1080)
	gs.reset()
	tm.reset()
	root.get_node("SaveManager").clear_pending()
	gs.golden_chance_override = 0.0
	root.get_node("Progress").paused = true
	root.get_node("Arcade").paused = true
	change_scene_to_file("res://scenes/main/main.tscn")
	await wait(0.6)
	player = get_first_node_in_group("player")
	cam = player.get_node("Camera2D")
	var main: Node = root.get_node("Main")
	var season = main.get_node("Season")
	var plot = main.get_node("Overworld/Ground/RedFarmPlot")
	gs.season_enabled_override = 1
	gs.weather_override = &"clear"
	season.lightning_enabled = false
	for i in plot.spots.size():
		var spot = plot.spots[i]
		spot.plant(&"daisy")
		spot.stage = mini(i + 1, 5)
		spot.water = spot.get_water_sec()
		spot._refresh_visual(false)
	player.global_position = plot.global_position + Vector2(-160, 60)
	cam.reset_smoothing()

	for row in [[1, "spring"], [5, "summer"], [8, "autumn"], [11, "winter"]]:
		gs.day_number = row[0]
		await wait(2.5)
		await shot("v11_season_%s" % row[1])
	gs.day_number = 5
	for kind in [&"rain", &"heat", &"fog"]:
		gs.weather_override = kind
		await wait(2.5)
		await shot("v11_weather_%s" % kind)
	gs.weather_override = &"storm"
	await wait(2.0)
	season.strike_at(player.global_position + Vector2(90, 20), 1.2)
	await wait(0.8)
	await shot("v11_weather_storm_tell")
	await wait(0.5)
	await shot("v11_weather_storm_bolt")
	# Snow in winter, at the pond (frozen), then a foggy night.
	gs.day_number = 11
	gs.weather_override = &"snow"
	var pond = get_first_node_in_group("pond")
	if pond != null:
		player.global_position = pond.global_position + Vector2(-150, 90)
		cam.reset_smoothing()
	await wait(5.0)
	await shot("v11_weather_snow")
	gs.weather_override = &"fog"
	player.global_position = plot.global_position + Vector2(-160, 60)
	cam.reset_smoothing()
	tm.advance_phase()
	await wait(2.5)
	await shot("v11_weather_fog_night")
	gs.season_enabled_override = -1
	gs.weather_override = &""
	await wait(1.5)
	quit()
