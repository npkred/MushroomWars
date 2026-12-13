extends SceneTree
## Screenshots of the v0.7 F1 Fun stream: supply drop (plane shadow + crate on
## its parachute, landed, opened), the loot goblin chase, a Target Range round
## mid-game + its result, and a fun medal toast. Needs a real display (xvfb):
##   xvfb-run -a -s "-screen 0 1920x1080x24" godot --rendering-driver opengl3 --path . \
##       -s res://tests/shots/f1_fun.gd -- <output_folder>
## Same autoload caveat as smoke_test.gd: no class names that use autoloads.
## Medals stay in memory (persist off).

var out_dir := "user://screenshots_f1"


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
	# game time: under xvfb a frame can take longer than the max frame step
	await create_timer(sec).timeout


func place(player, pos: Vector2) -> void:
	player.global_position = pos
	player.health.heal_full()
	player.camera.reset_smoothing()


## Aims at `pos` and pulls the trigger (attacks happen on the next physics frame).
func fire_at(player, pos: Vector2) -> void:
	player.aim = (pos - player.global_position).normalized()
	player.sprite.flip_h = player.aim.x < 0.0
	player._attack_cooldown = 0.0
	player.attack()
	await physics_frame
	await physics_frame


## A back-lane target with a front-lane one right in front of it (the shot would hit that one).
func _covered(range_node, target) -> bool:
	if target.lane != &"back":
		return false
	for other in range_node.get_targets():
		if other.lane == &"front" and other.is_up() and absf(other.global_position.x - target.global_position.x) < 30.0:
			return true
	return false


func _run() -> void:
	var gs: Node = root.get_node("GameState")
	var tm: Node = root.get_node("TimeManager")
	var sm: Node = root.get_node("SaveManager")
	var medals: Node = root.get_node("Medals")
	root.size = Vector2i(1920, 1080)
	medals.persist = false
	sm.clear_pending()
	gs.reset()
	tm.reset()
	root.get_node("Progress").paused = true
	change_scene_to_file("res://scenes/main/main.tscn")
	await wait(0.5)
	var fun = current_scene.get_node("Fun")
	var mayhem = current_scene.get_node("Mayhem")
	var player = get_first_node_in_group("player")
	fun.auto_events = false
	mayhem.drop_chance_override = 0.0
	gs.add_coins(2000)
	gs.wood = 400
	gs.buy_weapon(&"pistol")
	gs.equip_weapon(&"pistol")
	await wait(2.4)  # the DAY 1 banner fades

	# 1) Supply drop: the plane's shadow sweeps over, the crate on its parachute.
	place(player, Vector2(650, 760))
	player.aim = Vector2.RIGHT
	tm.time_left = 50.0
	await wait(0.3)
	fun.loot_override = &"coins"
	var crate = fun.spawn_supply_drop(Vector2(810, 830))
	var fall_at: float = crate.delay
	await wait(maxf(0.0, fall_at - 0.3))
	await shot("f1_01_supply_plane")  # the plane's shadow right over the drop zone
	await wait(4.0)
	await shot("f1_01b_supply_drop_falling")

	# 2) Landed (the player walks up, E prompt).
	crate.land_now()
	await wait(1.2)
	place(player, crate.global_position + Vector2(-46, 18))
	await wait(0.5)
	await shot("f1_02_supply_drop_landed")

	# 3) Opened: lid flies, coins burst out.
	crate.interact(player)
	await wait(0.28)
	await shot("f1_03_crate_open")
	await wait(2.5)

	# 4) Loot goblin (day 2): chasing him with the pistol, coins flying.
	gs.day_number = 2
	place(player, Vector2(1220, 690))
	await wait(0.6)
	var gob = fun.spawn_goblin(player.global_position + Vector2(170, 20))
	gob.dodge_chance_override = 0.0
	await wait(1.4)
	for i in 3:
		if not is_instance_valid(gob) or gob.is_escaping():
			break
		if i == 2:
			gob.set_physics_process(false)  # hold still for the picture
		# keep up with him (the camera follows the player)
		place(player, gob.global_position + Vector2(-160, -24))
		await wait(0.05)
		await fire_at(player, gob.global_position + Vector2(0, -6))
		await wait(0.35 if i < 2 else 0.2)
	await shot("f1_04_goblin_chase")
	if is_instance_valid(gob):
		gob.queue_free()
	await wait(1.0)

	# 5) Target Range round, mid-game (built on a village lot, Town Hall Lv 2).
	gs.day_number = 3
	gs.upgrade_village()
	var site = current_scene.get_node("Overworld/YSort/VillageSite1")
	gs.build(site.site_id, &"target_range")
	await wait(1.2)
	var range_node = site.building_scene
	place(player, site.global_position + Vector2(-40, 36))
	player.aim = Vector2.UP
	await wait(0.6)
	range_node.rng.seed = 11
	range_node.start_round(true)
	await wait(1.0)
	await shot("f1_05a_range_countdown")
	await wait(2.2)
	await wait(2.6)  # let a few targets pop up
	for i in 12:
		var best = null
		for target in range_node.get_targets():
			if not target.is_up() or target.kind == &"friend" or _covered(range_node, target):
				continue
			if best == null or absf(target.global_position.x - player.global_position.x) < absf(best.global_position.x - player.global_position.x):
				best = target
		if best:
			await fire_at(player, best.global_position + Vector2(0, -2))
		if i == 3:
			# a full booth for the picture: bullseyes, a blue cut-out, the gold star, a friend
			for spec in [[&"front", &"bullseye", -58.0], [&"front", &"friend", 44.0], [&"back", &"blue", 10.0], [&"back", &"gold", -30.0]]:
				var tgt = range_node.spawn_target(spec[0], spec[1], spec[2])
				tgt.pop_now()
			await wait(0.4)
			await fire_at(player, range_node.get_targets().filter(func(x) -> bool: return x.kind == &"bullseye" and x.is_up()).back().global_position)
			await wait(0.08)
			await shot("f1_05_range_round")
		await wait(0.35)
	range_node.time_left = 0.05
	await wait(1.7)  # after the NEW RECORD callout
	await shot("f1_06_range_result")
	await wait(3.0)

	# 6) Medal toasts.
	medals.unlock(&"goblin_1")
	medals.unlock(&"crates_10")
	await wait(1.25)
	await shot("f1_07_medal_toast")

	sm.clear_pending()
	# let the toasts / tweens / node timers finish (nothing pending at exit)
	await wait(4.0)
	quit(0)
