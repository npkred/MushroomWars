extends SceneTree
## v0.10 [ARMS] screenshots: build mode with a green and a red ghost (and the bar), the
## pieces in the world, a spike trap snapping, a bomb-shroom going off, the guard snail
## biting, and the bow's quiver on the weapon card (arrows left, making arrows).
##
## Run: xvfb-run -a -s "-screen 0 1920x1080x24" godot --rendering-driver opengl3 --fixed-fps 30 \
##        --path . -s res://tests/shots/v10_arms.gd -- <output_folder>
## Same autoload caveat as smoke_test.gd: no class names that use autoloads.

const HELPER_SCENE := "res://scenes/characters/helper/helper.tscn"

var out_dir := "user://screenshots_v10_arms"


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		out_dir = args[0]
	DirAccess.make_dir_recursive_absolute(out_dir)
	_run.call_deferred()


func shot(shot_name: String) -> void:
	await process_frame
	await process_frame
	var img := root.get_texture().get_image()
	img.save_png(out_dir.path_join("v10arms_%s.png" % shot_name))
	print("saved ", shot_name)
	await process_frame


func wait(sec: float) -> void:
	await create_timer(sec, true, false, true).timeout


func _run() -> void:
	var gs: Node = root.get_node("GameState")
	var tm: Node = root.get_node("TimeManager")
	root.size = Vector2i(1920, 1080)
	root.get_node("Medals").persist = false
	root.get_node("Progress").paused = true
	root.get_node("Arcade").paused = true
	gs.reset()
	tm.reset()
	root.get_node("SaveManager").clear_pending()
	root.get_node("Arcade").reset()
	root.get_node("Progress").reset()
	change_scene_to_file("res://scenes/main/main.tscn")
	await wait(0.8)
	var field = get_first_node_in_group("arms_field")
	var player = get_first_node_in_group("player")
	for enemy in get_nodes_in_group("enemy"):
		enemy.set_physics_process(false)
		enemy.global_position = Vector2(1850, 260)
	gs.coins = 500
	gs.wood = 80
	gs.upgrade_village()
	var base := Vector2(770, 850)
	player.global_position = base
	player.aim = Vector2.RIGHT
	await wait(3.0)  # the DAY 1 banner fades

	# The pieces, placed like a player would: a row of walls, a turned one, a trap, a mine.
	var used: Array = [base]
	var w1 = field.place(&"wall", _near(field, &"wall", base + Vector2(70, -44), used))
	var w2 = field.place(&"wall", _near(field, &"wall", base + Vector2(-150, 24), used))
	var w3 = field.place(&"wall", _near(field, &"wall", base + Vector2(36, 36), used, true), true)
	var trap = field.place(&"spike_trap", _near(field, &"spike_trap", base + Vector2(100, 14), used))
	var mine = field.place(&"mine", _near(field, &"mine", base + Vector2(-90, -30), used))
	print("placed: ", [w1 != null, w2 != null, w3 != null, trap != null, mine != null])
	await wait(0.5)

	# Build mode: a green ghost, then a red one (on top of the trap).
	var bm = field.build_mode
	bm.enter()
	bm.ghost_override = _near(field, &"wall", base + Vector2(-30, -70), used)
	await wait(0.4)
	await shot("01_build_green")
	bm.select(2)
	bm.ghost_override = trap.global_position + Vector2(8, 0)
	await wait(0.4)
	await shot("02_build_red")
	bm.select(1)
	bm.ghost_override = _near(field, &"spike_trap", base + Vector2(-60, 30), used)
	await wait(0.4)
	await shot("03_build_trap_ghost")
	bm.leave()
	bm.ghost_override = Vector2.INF
	w1.take_damage(45, null)
	await wait(0.4)
	await shot("04_pieces_day")

	# Night: a raider steps on the spike trap, another one wakes the bomb-shroom.
	tm.advance_phase()
	await wait(1.6)
	var a = _minion(field, trap.get_center() + Vector2(2, 0))
	await wait(0.22)
	await shot("05_trap_snap")
	var b = _minion(field, mine.get_center() + Vector2(14, 2))
	await wait(0.3)
	await shot("06_mine_fuse")
	await wait(0.22)
	await shot("07_mine_boom")
	await wait(0.8)
	for m in [a, b]:
		if is_instance_valid(m):
			m.global_position = Vector2(1850, 300)

	# The guard snail: at its post, then biting.
	gs.coins = 500
	gs.buy_upgrade(&"arms_guard_snail")
	await wait(0.3)
	var snail = get_first_node_in_group("guard_snail")
	player.global_position = snail.global_position + Vector2(-70, -30)
	player.aim = Vector2.RIGHT
	await wait(0.8)
	await shot("08_snail")
	var c = _minion(field, snail.global_position + Vector2(30, -4))
	await wait(0.25)
	await shot("09_snail_bite")
	snail.take_damage(99999, null)
	await wait(0.5)
	await shot("10_snail_shell")
	if is_instance_valid(c):
		c.global_position = Vector2(1850, 300)

	# The quiver on the weapon card.
	if not gs.owns_weapon(&"bow"):
		gs.owned_weapons.append(&"bow")
	gs.equip_weapon(&"bow")
	player.global_position = base
	gs.set_arrows(7)
	field.quiver.announce()
	await wait(0.5)
	await shot("11_quiver")
	gs.set_arrows(2)
	gs.wood = 5
	player.reload()
	await wait(0.45)
	await shot("12_quiver_crafting")
	await wait(1.0)
	gs.set_arrows(0)
	gs.wood = 0
	field.quiver.announce()
	await wait(0.5)
	await shot("13_quiver_empty")
	quit(0)


## The free spot for `kind` nearest to `want` (and not on top of the spots in `used`).
func _near(field, kind: StringName, want: Vector2, used: Array, turned: bool = false) -> Vector2:
	var best := Vector2.INF
	var best_d := INF
	for dy in range(-120, 121, 8):
		for dx in range(-120, 121, 8):
			var p := (want + Vector2(dx, dy)).snapped(Vector2(8, 8))
			var d := p.distance_to(want)
			if d >= best_d:
				continue
			var far := true
			for u: Vector2 in used:
				if p.distance_to(u) < 40.0:
					far = false
					break
			if far and field.get_spot_problem(kind, p, turned) == "":
				best = p
				best_d = d
	if best != Vector2.INF:
		used.append(best)
	return best


func _minion(field, at: Vector2):
	var minion = (load(HELPER_SCENE) as PackedScene).instantiate()
	minion.setup(GameConfig.Team.BLUE, GameConfig.HelperJob.MINION, at, 0)
	field.get_parent().add_child(minion)
	minion.set_physics_process(false)
	return minion
