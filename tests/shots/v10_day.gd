extends SceneTree
## Screenshots of the v0.10 DAY stream: the fishing pond by day (dock, prompt), the line
## out, the timing bar, a BIG catch, forage spots (a real dawn roll + the four kinds side
## by side) and the pond at night. Needs a real display (xvfb):
##   xvfb-run -a -s "-screen 0 1920x1080x24" godot --rendering-driver opengl3 --fixed-fps 30 \
##       --path . -s res://tests/shots/v10_day.gd -- <output_folder>
## Same autoload caveat as smoke_test.gd: no class names that use autoloads.
## Medals stay in memory (persist off).

var out_dir := "user://screenshots_v10_day"


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		out_dir = args[0]
	DirAccess.make_dir_recursive_absolute(out_dir)
	_run.call_deferred()


func shot(name: String) -> void:
	await process_frame
	await process_frame
	var img := root.get_texture().get_image()
	img.save_png(out_dir.path_join(name + ".png"))
	print("saved ", name)


func wait(sec: float) -> void:
	await create_timer(sec).timeout


func place(player, pos: Vector2) -> void:
	player.global_position = pos
	player.health.heal_full()
	player.camera.reset_smoothing()


func _run() -> void:
	var gs: Node = root.get_node("GameState")
	var tm: Node = root.get_node("TimeManager")
	var sm: Node = root.get_node("SaveManager")
	var medals: Node = root.get_node("Medals")
	var arcade: Node = root.get_node("Arcade")
	root.size = Vector2i(1920, 1080)
	medals.persist = false
	sm.clear_pending()
	gs.reset()
	tm.reset()
	root.get_node("Progress").paused = true
	arcade.reset()
	arcade.paused = true  # no waves, drops or goblins in these pictures
	change_scene_to_file("res://scenes/main/main.tscn")
	await wait(0.5)
	var player = get_first_node_in_group("player")
	var day = get_first_node_in_group("day_activities")
	var spot = get_first_node_in_group("fishing_spot")
	var dock: Vector2 = spot.global_position + Vector2(0, 10)

	# The pond by day, standing on the dock.
	place(player, dock)
	await wait(0.6)
	await shot("day_01_pond")

	# The line is out.
	spot.kind_override = &"pike"
	spot.wait_override = 1.0
	spot.zone_start_override = 0.45
	spot.interact(player)
	await wait(GameConfig.FISH_CAST_SEC + 0.5)
	await shot("day_02_waiting")

	# A bite: the timing bar.
	await wait(0.9)
	await shot("day_03_timing_bar")

	# A strike in the gold middle: a BIG one.
	spot.marker = spot.zone_start + spot.zone_width * 0.5
	spot.interact(player)
	await wait(0.3)
	await shot("day_04_big_catch")
	await wait(1.2)

	# Forage spots: the four kinds side by side next to the pond.
	var c: Vector2 = get_first_node_in_group("pond").get_center()
	day.forage_enabled_override = 1
	day._show([["berries", c.x - 170, c.y + 96, false], ["herbs", c.x - 110, c.y + 104, false],
		["acorns", c.x - 50, c.y + 96, false], ["truffle", c.x + 10, c.y + 104, false]])
	place(player, c + Vector2(-110, 122))
	await wait(0.5)
	await shot("day_05_forage_kinds")

	# A real dawn roll, seen from one of its spots.
	day.forage_seed_override = 5
	await day.roll_forage()
	var spots: Array = day.get_forage_spots()
	if not spots.is_empty():
		var best = spots[0]
		for s in spots:  # the one with the most neighbours in view
			if _neighbours(s, spots) > _neighbours(best, spots):
				best = s
		place(player, best.global_position + Vector2(-20, 16))
		await wait(0.5)
		await shot("day_06_forage_roll")
		best.interact(player)
		await wait(0.25)
		await shot("day_07_forage_pick")

	# The pond at night: no fishing.
	place(player, dock)
	tm.advance_phase()
	await wait(2.5)
	place(player, dock)
	spot.interact(player)
	await wait(0.3)
	await shot("day_08_pond_night")
	quit()


func _neighbours(spot, spots: Array) -> int:
	var n := 0
	for other in spots:
		var d: Vector2 = other.global_position - spot.global_position
		if other != spot and absf(d.x) < 440.0 and absf(d.y) < 230.0:
			n += 1
	return n
