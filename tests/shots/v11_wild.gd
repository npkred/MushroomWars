extends SceneTree
## v0.12 WILD screenshots: the east meadow (rocks, veins, reeds, creatures), the mine
## entrance, the ruins with dig spots, a mine floor and the guardian's floor.
##   xvfb-run -a -s "-screen 0 1920x1080x24" godot --rendering-driver opengl3 --fixed-fps 30 \
##       --path . -s res://tests/shots/v11_wild.gd -- <out dir>

var out_dir := "user://screenshots_v11_wild"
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
	gs.golden_chance_override = 0.0
	root.get_node("Progress").paused = true
	root.get_node("Arcade").paused = true
	change_scene_to_file("res://scenes/main/main.tscn")
	await wait(0.6)
	player = get_first_node_in_group("player")
	cam = player.get_node("Camera2D")
	var wild = get_first_node_in_group("wild_area")
	gs.day_number = 5

	# The meadow from far up (the whole east half).
	await look_at(Vector2(1100, 1230), 1.0)
	await shot("01_meadow_overview")
	await look_at(Vector2(700, 1230), 1.4)
	await shot("02_meadow_west_part")
	await look_at(Vector2(1500, 1260), 1.4)
	await shot("03_meadow_east_part")

	# The entrance, with creatures about.
	wild.spawn_creature(&"puff", Vector2(1420, 1250))
	wild.spawn_creature(&"beetle", Vector2(1690, 1262))
	wild.spawn_creature(&"slug", Vector2(1480, 1290))
	await look_at(GameConfig.WILD_MINE_OUTSIDE_POS + Vector2(0, 6))
	await shot("04_mine_entrance")
	wild.clear_creatures()

	# The ruins: one spot dug.
	var ruins = wild.ruins
	ruins.spots[0].set_dug(true)
	await look_at(GameConfig.WILD_RUINS_POS + Vector2(20, 24))
	await shot("05_ruins")

	# A mined rock next to a whole one, a prompt.
	var rock = wild.get_node_of_kind(&"ore")
	await look_at(rock.global_position + Vector2(0, 30))
	rock.swing(player)
	await shot("06_ore_vein")

	# Night: a stalker.
	tm.advance_phase()
	await wait(0.5)
	var stalker = wild.spawn_creature(&"stalker", Vector2(1150, 1210))
	stalker.set_physics_process(false)
	await look_at(Vector2(1100, 1230))
	await shot("07_night_stalker")
	stalker.vanish(true)
	tm.advance_phase()
	await wait(0.4)

	# The mine.
	var mine = wild.mine
	mine.go_to_floor(3)
	player.enter_area(mine, mine.get_entry_position())
	for c in mine.creatures:
		c.set_physics_process(false)
	await wait(0.5)
	await shot("08_mine_floor3")
	mine.stairs.set_active(true)
	mine.go_to_floor(1)
	for c in mine.creatures:
		c.set_physics_process(false)
	mine.stairs.set_active(true)
	await wait(0.4)
	await shot("09_mine_floor1_cart_stairs")
	mine.go_to_floor(5)
	for c in mine.creatures:
		c.set_physics_process(false)
	player.global_position = mine.global_position + Vector2(420, 400)
	await wait(0.4)
	await shot("10_mine_guardian")
	quit()
