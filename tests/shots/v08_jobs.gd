extends SceneTree
## v0.8 JOBS look check: villagers farming your field (watering cans) and chopping
## a tree (axes) around you, and the Town Hall menu's DAY JOBS panel. Needs a real
## display (xvfb):
##   xvfb-run -a -s "-screen 0 1920x1080x24" godot --rendering-driver opengl3 --fixed-fps 30 \
##       --path . -s res://tests/shots/v08_jobs.gd -- <output_folder>
## Same autoload caveat as smoke_test.gd: no class names that use autoloads.

var out_dir := "user://screenshots_v08_jobs"
var gs: Node
var tm: Node
var main: Node
var player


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
	player.camera.reset_smoothing()


func _run() -> void:
	gs = root.get_node("GameState")
	tm = root.get_node("TimeManager")
	root.size = Vector2i(1920, 1080)
	root.get_node("Medals").persist = false
	root.get_node("SaveManager").clear_pending()
	gs.reset()
	tm.reset()
	root.get_node("Progress").paused = true
	Fx.hit_stop_enabled = false
	change_scene_to_file("res://scenes/main/main.tscn")
	await wait(0.8)
	main = current_scene
	player = get_first_node_in_group("player")
	main.get_node("Fun").auto_events = false
	gs.coins = 5000
	gs.wood = 2000
	gs.upgrade_village()
	gs.upgrade_village()
	gs.build("VillageSite1", &"mushroom_home")
	gs.upgrade_building("VillageSite1")
	await wait(0.5)
	var village = main.get_node("Overworld/YSort/RedVillage")
	village.jobs_enabled_override = 1
	var pop: int = gs.get_population()
	gs.set_villager_job_count(&"wood", 0)
	gs.set_villager_job_count(&"farm", ceili(pop * 0.6))
	gs.set_villager_job_count(&"wood", pop - gs.get_villager_job_count(&"farm"))
	print("population ", pop, " farm ", gs.get_villager_job_count(&"farm"), " wood ", gs.get_villager_job_count(&"wood"))

	# 1. Farmers on your field, with you.
	var plot = null
	for p in get_nodes_in_group("red_plot"):
		if p.is_unlocked():
			plot = p
			break
	place(plot.global_position + Vector2(-140, 120))
	var i := 0
	for v in village.get_workers(&"farm"):
		v.global_position = plot.global_position + Vector2(-120 + 60 * i, 90 + 10 * (i % 2))
		v._start_idle()
		v._job_think = 0.05 * i
		i += 1
	await wait(3.2)
	await shot("01_farmers_help")

	# 2. Woodcutters at the trees.
	var trees: Array = []
	for t in get_nodes_in_group("tree"):
		if t.is_standing():
			trees.append(t)
	trees.sort_custom(func(a, b) -> bool: return a.global_position.x < b.global_position.x)
	var tree = trees[0]
	place(tree.global_position + Vector2(60, 110))
	i = 0
	for v in village.get_workers(&"wood"):
		v.global_position = tree.global_position + Vector2(-80 + 70 * i, 80)
		v._start_idle()
		v._job_think = 0.05 * i
		i += 1
	await wait(3.0)
	await shot("02_woodcutters")

	# 3. Town Hall menu with the DAY JOBS panel.
	root.get_node("Events").open_town_menu_requested.emit()
	await wait(0.6)
	await shot("03_town_jobs")
	quit()
