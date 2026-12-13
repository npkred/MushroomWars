extends SceneTree
## Screenshots of the v0.7 Waves stream (G2): a raid wave hitting the Town Hall
## at night, gunners aiming + firing glowing bullets, a bomber blast at a hut,
## a KO'd bomber's dropped bomb, a shield raider blocking pistol shots, the
## neighbor's gun, raiders running in under a wave callout. Needs a display:
##   xvfb-run -a -s "-screen 0 1920x1080x24" godot --rendering-driver opengl3 --path . \
##       -s res://tests/shots/g2_waves.gd -- <output_folder>
## Same autoload caveat as smoke_test.gd: no class names that use autoloads.

var out_dir := "user://screenshots_g2"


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


## Waits `sec` of GAME time (physics frames): under xvfb rendering is slow
## and the physics falls behind real time.
func wait(sec: float) -> void:
	for i in maxi(1, roundi(sec * Engine.physics_ticks_per_second)):
		await physics_frame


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
		await wait(0.02)
		t += 0.02
	return cond.call()


func clear_raiders() -> void:
	for raider in get_nodes_in_group("raider"):
		raider.vanish()


func _run() -> void:
	var gs: Node = root.get_node("GameState")
	var tm: Node = root.get_node("TimeManager")
	var sm: Node = root.get_node("SaveManager")
	root.size = Vector2i(1920, 1080)
	sm.clear_pending()
	gs.reset()
	tm.reset()
	root.get_node("Progress").paused = true
	change_scene_to_file("res://scenes/main/main.tscn")
	await wait(0.5)
	var waves = current_scene.get_node("Waves")
	var mayhem = current_scene.get_node("Mayhem")
	var ysort = current_scene.get_node("Overworld/YSort")
	var player = get_first_node_in_group("player")
	var neighbor = get_first_node_in_group("enemy")
	mayhem.drop_chance_override = 0.0
	waves.enabled_override = 0
	gs.coins = 100000
	gs.wood = 10000
	gs.buy_weapon(&"pistol")
	gs.equip_weapon(&"pistol")
	# A little village to defend.
	for site_id in ["VillageSite1", "VillageSite2", "VillageSite4"]:
		gs.build(site_id, &"farmhand_hut")
	gs.build("VillageSite5", &"guard_hut")
	gs.day_number = 4
	tm.advance_phase()
	await wait(0.2)
	neighbor.set_physics_process(false)
	neighbor.global_position = Vector2(1250, 885)
	place(player, Vector2(650, 800))
	await wait(4.0)  # the NIGHT banner fades
	tm.time_left = 48.0

	# 1) A raid wave hitting the Town Hall: grunts line up and bonk it, a bomber
	#    runs at it with a lit fuse, a grunt and a gunner come for you.
	place(player, Vector2(240, 884))
	player.aim = Vector2.RIGHT
	var spawns := [
		[&"grunt", Vector2(596, 806)], [&"grunt", Vector2(612, 846)], [&"grunt", Vector2(560, 870)],
		[&"grunt", Vector2(400, 886)], [&"gunner", Vector2(560, 700)], [&"bomber", Vector2(820, 760)],
	]
	var cast := []
	for s in spawns:
		cast.append(waves.spawn_raider(s[0], 0, s[1]))
	cast[4]._cooldown = 0.6
	await wait(1.6)
	player._attack_cooldown = 0.0
	player.attack()
	await wait(0.12)
	await shot("g2_01_wave_attack")
	clear_raiders()
	await wait(0.3)

	# 2) Gunners: one locked on (red laser), one tracking (cyan), bullets in flight.
	place(player, Vector2(1300, 700))
	var g1 = waves.spawn_raider(&"gunner", 0, Vector2(1590, 630))
	var g2 = waves.spawn_raider(&"gunner", 0, Vector2(1640, 735))
	var g3 = waves.spawn_raider(&"gunner", 0, Vector2(1560, 810))
	g1._cooldown = 0.0
	g2._cooldown = 0.4
	g3._cooldown = 0.75
	await wait(1.2)
	await shot("g2_02_gunners_firing")
	# Rolling through a bullet.
	await wait_until(func() -> bool:
		for b in ysort.get_children():
			if b.get("team") == GameConfig.Team.BLUE and b.global_position.distance_to(player.global_position) < 70.0:
				return true
		return false, 4.0)
	player.aim = Vector2.UP
	player.dodge()
	await wait(0.08)
	await shot("g2_03_dodge_roll")
	clear_raiders()
	await wait(0.4)

	# 3) Bomber: lit fuse next to a hut, then the blast.
	var site = ysort.get_node("VillageSite4")
	place(player, site.global_position + Vector2(-150, -40))
	var bomber = waves.spawn_raider(&"bomber", 0, site.global_position + Vector2(220, 20))
	var bomber_id: int = bomber.get_instance_id()
	await wait_until(func() -> bool: return is_instance_id_valid(bomber_id) and bomber.is_fuse_lit(), 4.0)
	await wait(0.6)
	await shot("g2_04_bomber_fuse")
	await wait_until(func() -> bool: return not is_instance_id_valid(bomber_id), 2.0)
	await wait(0.1)
	await shot("g2_05_bomber_blast")
	await wait(0.45)
	await shot("g2_06_bomb_smoke")
	await wait(1.5)

	# 4) Knock a bomber out: its bomb drops among his buddies and blows THEM up.
	place(player, Vector2(1300, 700))
	var b2 = waves.spawn_raider(&"bomber", 0, Vector2(1440, 700))
	var mates := [waves.spawn_raider(&"grunt", 0, Vector2(1490, 676)), waves.spawn_raider(&"shield", 0, Vector2(1505, 736)),
		waves.spawn_raider(&"gunner", 0, Vector2(1535, 700))]
	await wait(0.05)
	for m in mates:
		m.set_physics_process(false)
		m._face(player.global_position)
	b2.set_physics_process(false)
	b2._face(player.global_position)
	await wait(0.3)
	b2.take_damage(9999, player)
	await wait(0.5)
	await shot("g2_07_dropped_bomb")
	await wait(0.32)
	await shot("g2_08_dropped_bomb_blast")
	clear_raiders()
	await wait(1.5)

	# 5) Shield raider blocking your pistol from the front.
	place(player, Vector2(1300, 700))
	player.aim = Vector2.RIGHT
	var shield = waves.spawn_raider(&"shield", 0, Vector2(1450, 700))
	await wait(0.1)
	shield.set_physics_process(false)
	shield._face(player.global_position)
	for i in 3:
		player._attack_cooldown = 0.0
		player.attack()
		await wait(0.15)
	await shot("g2_09_shield_block")
	for i in 6:
		player._attack_cooldown = 0.0
		player.attack()
		await wait(0.15)
	await shot("g2_10_shield_broken")
	clear_raiders()
	await wait(0.6)

	# 6) The neighbor's gun (night 3+): aiming, then the burst.
	place(player, Vector2(1300, 700))
	neighbor.global_position = Vector2(1570, 690)
	neighbor.state = 1  # MARCH
	neighbor._gun_cooldown = 0.0
	neighbor.set_physics_process(true)
	await wait(0.5)
	await shot("g2_11_neighbor_aims")
	await wait_until(func() -> bool: return neighbor._gun_burst_left > 0 and neighbor._gun_burst_index >= 2, 2.0)
	await wait(0.05)
	await shot("g2_12_neighbor_burst")
	neighbor.set_physics_process(false)
	neighbor.global_position = Vector2(1250, 885)
	await wait(0.8)

	# 7) A wave running in from the east edge under its callout.
	place(player, Vector2(1560, 700))
	waves.enabled_override = 1
	waves.timing_scale = 0.15
	waves.start_night(4)
	await wait_until(func() -> bool: return waves.get_alive().size() >= 3, 6.0)
	await wait(1.0)
	await shot("g2_13_wave_incoming")
	waves.enabled_override = 0
	waves._stop()
	clear_raiders()

	sm.delete_save()
	await wait(2.0)  # raiders that vanish() stay 1.6 s for their bullets
	quit(0)
