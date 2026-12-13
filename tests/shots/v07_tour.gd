extends SceneTree
## v0.7 tour: the README screenshots of the combined game. A grown village by day
## (Town Hall Lv 5, homes, armory, turrets, villagers), a night raid against the
## defenses with the minigun, a rocket going off in a crowd, the gun shop and the
## town menu. Needs a real display (xvfb):
##   xvfb-run -a -s "-screen 0 1920x1080x24" godot --rendering-driver opengl3 --fixed-fps 30 \
##       --path . -s res://tests/shots/v07_tour.gd -- <output_folder>
## Same autoload caveat as smoke_test.gd: no class names that use autoloads.

var out_dir := "user://screenshots_v07"
var gs: Node
var tm: Node
var events: Node
var main: Node
var player
var neighbor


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
	img.save_png(out_dir.path_join(shot_name + ".png"))
	print("saved ", shot_name)


func wait(sec: float) -> void:
	await create_timer(sec, true, false, true).timeout


func place(pos: Vector2, aim: Vector2 = Vector2.RIGHT) -> void:
	player.global_position = pos
	player._knockback = Vector2.ZERO
	player.aim = aim.normalized()
	player.sprite.flip_h = aim.x < 0.0
	player.health.setup(5000)
	player.camera.reset_smoothing()


func equip(id: StringName) -> void:
	gs.equip_weapon(id)
	player._swap_left = 0.0
	player.refill_ammo()
	await wait(0.15)


func build(site_id: String, building: StringName, level: int = 1) -> void:
	if not gs.build(site_id, building):
		print("  could not build ", building, " on ", site_id, ": ", gs.get_build_problem(site_id, building))
		return
	while gs.get_building_level(site_id) < level:
		if not gs.upgrade_building(site_id):
			break


func _run() -> void:
	gs = root.get_node("GameState")
	tm = root.get_node("TimeManager")
	events = root.get_node("Events")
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
	neighbor = get_first_node_in_group("enemy")
	main.get_node("Fun").auto_events = false
	main.get_node("Mayhem").drop_chance_override = 0.0
	var waves = main.get_node("Waves")
	waves.enabled_override = 0
	gs.add_coins(60000)
	gs.add_wood(6000)
	for i in 4:
		gs.upgrade_village()
	for id in [&"pistol", &"shotgun", &"smg", &"rifle", &"rocket", &"minigun"]:
		gs.buy_weapon(id)
	build("VillageSite1", &"mushroom_home", 3)
	build("VillageSite2", &"armory", 3)
	build("VillageSite3", &"guard_hut", 3)
	build("VillageSite4", &"market_stall", 2)
	build("VillageSite5", &"farmhand_hut", 2)
	build("VillageSite6", &"woodcutter_hut", 2)
	build("VillageSite7", &"mushroom_home", 2)
	build("VillageSite8", &"target_range", 1)
	build("DefenseSite1", &"spore_turret", 3)
	build("DefenseSite2", &"mortar", 2)
	build("DefenseSite3", &"tesla_shroom", 1)
	build("DefenseSite4", &"barricade", 2)
	gs.coins = 4280
	gs.wood = 160
	await wait(2.5)  # villagers walk out of their homes

	# 1) The village by day, with the SMG.
	await equip(&"smg")
	place(Vector2(-900, 760), Vector2.LEFT)
	await wait(1.2)
	await shot("v07_01_village_day")

	# 2) The Town Hall and its defenses by day.
	await equip(&"rifle")
	place(Vector2(700, 800), Vector2.RIGHT)
	await wait(1.0)
	await shot("v07_02_town_hall_defenses")

	# 3) Night raid: waves on, the minigun against them.
	neighbor.global_position = Vector2(1500, 360)
	tm.advance_phase()  # dusk -> night (twilight)
	await wait(0.2)
	if tm.is_day():
		tm.advance_phase()
	tm.time_left = 45.0
	await wait(0.5)
	await equip(&"minigun")
	place(Vector2(760, 800), Vector2.RIGHT)
	waves.enabled_override = 1
	waves.timing_scale = 0.15
	waves.start_night(4)
	var t := 0.0
	while waves.get_alive().size() < 5 and t < 8.0:
		await wait(0.2)
		t += 0.2
	await wait(2.5)
	Input.action_press(&"attack")
	var target := Vector2(1300, 760)
	for i in 30:
		var alive: Array = waves.get_alive()
		if not alive.is_empty():
			target = alive[0].global_position + Vector2(0, -20)
		place(player.global_position, target - player.global_position)
		await wait(0.05)
	await shot("v07_03_night_raid_minigun")
	Input.action_release(&"attack")

	# 4) A rocket into the crowd.
	await equip(&"rocket")
	var crowd := Vector2(1700, 740)
	for k in [&"grunt", &"grunt", &"shield", &"gunner"]:
		var r = waves.spawn_raider(k, 0, crowd + Vector2(randf_range(-50, 50), randf_range(-40, 40)))
		if r:
			r.set_physics_process(false)
	await wait(0.3)
	place(Vector2(1420, 760), crowd - Vector2(1420, 760))
	player._attack_cooldown = 0.0
	player.attack()
	await events.explosion
	await wait(0.12)
	await shot("v07_04_rocket")
	waves.enabled_override = 0
	waves._stop()

	# 5) The gun shop and the town menu.
	await wait(0.5)
	events.open_shop_requested.emit()
	await wait(0.6)
	await shot("v07_05_shop_guns")
	main.get_node("ShopMenu").close()
	await wait(0.4)
	events.open_town_menu_requested.emit()
	await wait(0.6)
	await shot("v07_06_town_menu")
	main.get_node("TownMenu").close()
	await wait(0.3)
	quit()
