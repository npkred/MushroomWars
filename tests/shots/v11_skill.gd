extends SceneTree
## v0.12 SKILL screenshots: the HUD with the "new technique" chip, the skills screen with a
## choice waiting (one card armed), and the screen later in a run (mixed levels and picks).
##   xvfb-run -a -s "-screen 0 1920x1080x24" godot --rendering-driver opengl3 --fixed-fps 30 \
##       --path . -s res://tests/shots/v11_skill.gd -- <out dir>

var out_dir := "user://screenshots_v11_skill"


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
	root.size = Vector2i(1920, 1080)
	gs.reset()
	root.get_node("TimeManager").reset()
	root.get_node("SaveManager").clear_pending()
	root.get_node("Progress").paused = true
	root.get_node("Arcade").paused = true
	change_scene_to_file("res://scenes/main/main.tscn")
	await wait(0.8)
	var catalog = load("res://data/skills/skill_catalog.gd")
	var director = root.get_node("Main/Skills")
	director.enabled_override = true
	# 1. A level-up with a technique waiting: callout, message and the chip.
	director.add_xp(&"farming", catalog.xp_for_level(3))
	await wait(0.5)
	await shot("01_chip")
	# 2. The screen with the choice (one card armed).
	director.screen.open_menu()
	await wait(0.6)
	director.screen._on_card(&"bulk_sower")
	await wait(0.3)
	await shot("02_choice")
	director.screen._on_card(&"bulk_sower")
	director.screen.close()
	# 3. Later in the run.
	var xp := {&"farming": 520, &"combat": 700, &"woodcraft": 200, &"fishing": 60, &"mining": 330, &"cooking": 20, &"charm": 1100}
	for skill in xp:
		director.add_xp(skill, xp[skill])
	for id in [&"morning_dew", &"thick_cap", &"heavy_hands", &"lumberjack", &"haggler", &"regift", &"folk_hero"]:
		director.choose(id)
	await wait(0.3)
	director.screen.selected = &"combat"
	director.screen.open_menu()
	director.screen._select(&"combat")
	await wait(0.6)
	await shot("03_later")
	director.screen._select(&"charm")
	await wait(0.3)
	await shot("04_charm")
	director.screen.close()
	quit()
