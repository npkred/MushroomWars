extends SceneTree
## Screenshots of the v0.6 Mayhem stream (B3): KO launch, coin flight, power-ups,
## Rage aura, Spore Bomb, MEGA BLUE + HP bar, slam telegraph + shockwave, charge
## lane, boss KO. Needs a real display (xvfb):
##   xvfb-run -a -s "-screen 0 1920x1080x24" godot --rendering-driver opengl3 --path . \
##       -s res://tests/shots/b3_mayhem.gd -- <output_folder>
## Same autoload caveat as smoke_test.gd: no class names that use autoloads.

var out_dir := "user://screenshots_b3"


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
	await create_timer(sec, true, false, true).timeout


## Teleports the player (healed up: the boss hits hard) and snaps the camera onto it.
func place(player, pos: Vector2) -> void:
	player.global_position = pos
	player.health.heal_full()
	player.camera.reset_smoothing()


## Waits (up to max_sec) until cond() is true.
func wait_until(cond: Callable, max_sec: float) -> bool:
	var t := 0.0
	while t < max_sec:
		if cond.call():
			return true
		await wait(0.1)
		t += 0.1
	return cond.call()


func _find(parent: Node, method: String) -> Array:
	return parent.get_children().filter(func(n: Node) -> bool: return n.has_method(method))


func _run() -> void:
	var gs: Node = root.get_node("GameState")
	var tm: Node = root.get_node("TimeManager")
	var sm: Node = root.get_node("SaveManager")
	var events: Node = root.get_node("Events")
	var arcade: Node = root.get_node("Arcade")
	root.size = Vector2i(1920, 1080)
	sm.clear_pending()
	gs.reset()
	tm.reset()
	root.get_node("Progress").paused = true
	change_scene_to_file("res://scenes/main/main.tscn")
	await wait(0.5)
	var mayhem = current_scene.get_node("Mayhem")
	var ysort = current_scene.get_node("Overworld/YSort")
	var player = get_first_node_in_group("player")
	var neighbor = get_first_node_in_group("enemy")
	mayhem.drop_chance_override = 0.0
	gs.add_coins(300)
	gs.buy_weapon(&"sword")
	gs.equip_weapon(&"sword")

	# Night 3 with his minions around.
	gs.day_number = 3
	tm.advance_phase()
	tm.time_left = 60.0
	await wait(0.4)

	# 1) KO launch, mid-flight (crit sword hit).
	place(player, Vector2(820, 760))
	neighbor.global_position = Vector2(880, 760)
	neighbor._knockback = Vector2.ZERO
	player.aim = Vector2.RIGHT
	await wait(0.6)
	neighbor.health.current_health = 3
	gs.crit_chance_override = 1.0
	player._attack_cooldown = 0.0
	player.attack()
	await wait(0.32)
	await shot("b3_01_ko_launch")
	gs.crit_chance_override = 0.0

	# 2) Coin flight into the HUD counter.
	await wait(0.5)
	events.coin_burst.emit(player.global_position + Vector2(60, -30), 40)
	await wait(0.62)
	await shot("b3_02_coin_flight")
	await wait(1.4)

	# 3) Power-ups lying around (outside the magnet radius).
	place(player, Vector2(560, 800))
	var spots := [Vector2(700, 740), Vector2(790, 800), Vector2(690, 860), Vector2(800, 700)]
	var ids := [&"rage", &"spore_bomb", &"speedy", &"heal"]
	var drops := []
	for i in 4:
		drops.append(mayhem.drop(ids[i], spots[i], Vector2.ZERO))
	await wait(1.2)
	await shot("b3_03_powerups")
	for d in drops:
		if is_instance_valid(d):
			d.queue_free()

	# 4) Rage aura (and swinging).
	mayhem.apply_powerup(&"rage", player)
	place(player, Vector2(620, 780))
	await wait(0.6)
	player.aim = Vector2.RIGHT
	player._attack_cooldown = 0.0
	player.attack()
	await wait(0.12)
	await shot("b3_04_rage_aura")
	arcade.clear_buffs()

	# 5) Speedy Spores trail while running (scripted run via input).
	mayhem.apply_powerup(&"speedy", player)
	place(player, Vector2(300, 820))
	await wait(0.3)
	Input.action_press("move_right")
	await wait(0.45)
	await shot("b3_05_speedy_trail")
	Input.action_release("move_right")
	arcade.clear_buffs()

	# 6) Spore Bomb blast among his minions + him.
	await wait(0.5)
	var camp = ysort.get_node("BlueCamp")
	camp.hire_up_to_target(false)
	await wait_until(func() -> bool: return not neighbor.is_knocked_out(), 12.0)
	place(player, Vector2(700, 770))
	neighbor.global_position = Vector2(790, 750)
	neighbor._knockback = Vector2.ZERO
	var k := 0
	for m in get_nodes_in_group("minion"):
		m.global_position = Vector2(620 + 160 * k, 820 - 40 * (k % 2))
		k += 1
	await wait(0.2)
	mayhem.apply_powerup(&"spore_bomb", player)
	await wait(0.3)
	await shot("b3_06_spore_bomb")
	await wait(1.6)

	# 7) Blood moon: MEGA BLUE + boss bar.
	tm.advance_phase()  # day 4
	await wait(0.3)
	gs.day_number = 5
	tm.advance_phase()  # blood moon night 5
	tm.time_left = 70.0
	neighbor = get_first_node_in_group("enemy")
	if not await wait_until(func() -> bool: return neighbor.boss != null, 15.0):
		push_error("MEGA BLUE never showed up")
		quit(1)
		return
	# The open meadow east of his house: room for rings and lanes.
	neighbor.global_position = Vector2(1620, 760)
	neighbor._knockback = Vector2.ZERO
	place(player, Vector2(1400, 800))
	player.aim = Vector2.RIGHT
	await wait(1.9)
	var brain = neighbor.boss
	neighbor.take_damage(90, player)
	await wait(0.5)
	await shot("b3_07_mega_blue")

	# 8) Slam telegraph, then the shockwave.
	await wait_until(func() -> bool: return brain.get_move_name() == "FIGHT", 4.0)
	neighbor.global_position = Vector2(1600, 740)
	neighbor._knockback = Vector2.ZERO
	place(player, Vector2(1400, 800))
	brain.force_move(&"slam")
	await wait_until(func() -> bool: return brain.get_move_name() == "SLAM_WINDUP", 3.0)
	await wait(0.6)
	await shot("b3_08_slam_telegraph")
	var waves := func() -> Array: return _find(ysort, "has_hit")
	await wait_until(func() -> bool: return not waves.call().is_empty(), 3.0)
	await wait(0.22)
	await shot("b3_09_shockwave")

	# 9) Charge lane.
	await wait_until(func() -> bool: return brain.get_move_name() == "FIGHT", 5.0)
	place(player, Vector2(1300, 790))
	neighbor.global_position = Vector2(1660, 720)
	neighbor._knockback = Vector2.ZERO
	brain.force_move(&"charge")
	await wait_until(func() -> bool: return brain.get_move_name() == "CHARGE_WINDUP", 3.0)
	await wait(0.5)
	await shot("b3_10_charge_telegraph")
	await wait_until(func() -> bool: return brain.get_move_name() == "CHARGE", 3.0)
	await wait(0.1)
	await shot("b3_11_charge")

	# 10) Enraged (and his summoned minions).
	await wait_until(func() -> bool: return brain.get_move_name() == "FIGHT", 5.0)
	place(player, Vector2(1400, 800))
	neighbor.global_position = Vector2(1620, 760)
	neighbor._knockback = Vector2.ZERO
	neighbor.take_damage(int(neighbor.health.max_health * 0.58), player)
	await wait(1.4)
	await shot("b3_12_enraged_summon")

	# 11) Boss KO: huge launch, flash, slow-mo, coins, drops.
	mayhem.drop_chance_override = 1.0
	place(player, neighbor.global_position + Vector2(-60, 10))
	player.aim = Vector2.RIGHT
	neighbor._knockback = Vector2.ZERO
	await wait(0.2)
	neighbor.health.current_health = 3
	gs.crit_chance_override = 1.0
	player._attack_cooldown = 0.0
	player.attack()
	await wait(0.12)
	if not neighbor.is_knocked_out():  # he may have stomped off: finish him anyway
		neighbor.note_hit(Vector2.RIGHT, 1.0)
		neighbor.take_damage(99999, player)
	await wait(0.13)
	await shot("b3_13_boss_ko")
	await wait(0.6)
	await shot("b3_14_boss_ko_late")
	await wait(2.5)
	await shot("b3_15_boss_drops")

	sm.delete_save()
	quit(0)
