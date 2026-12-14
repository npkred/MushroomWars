extends "res://tests/shots/v09_trailer.gd"
## v0.9 SHIP store screenshots: 10 curated 1920x1080 stills for the Steam page (at least 5
## needed), staged like the trailer (it reuses v09_trailer.gd's world setup and helpers)
## and grabbed at the peak of the action (the explosion, the launch, the slam wind-up).
##   xvfb-run -a -s "-screen 0 1920x1080x24" godot --rendering-driver opengl3 --fixed-fps 30 \
##       --path . -s res://tests/shots/v09_store_shots.gd [-- <out dir>]
## Default output: marketing/screenshots/ (01_village_day.jpg ... 10_mega_blue.jpg), JPG at
## quality 95: Steam takes JPG or PNG, and PNG would add ~33 MB to the repo per re-render.
## Re-run after art changes; pick the order on the store page (STORE_PAGE.md suggests one).

var shot_count := 0
var _peak := [false]


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	out_dir = args[0] if args.size() > 0 else ProjectSettings.globalize_path("res://marketing/screenshots")
	DirAccess.make_dir_recursive_absolute(out_dir)
	_run.call_deferred()


func snap(shot_name: String) -> void:
	await process_frame
	var img := root.get_texture().get_image()
	if img.get_size() != Vector2i(1920, 1080):
		img.resize(1920, 1080, Image.INTERPOLATE_LANCZOS)
	shot_count += 1
	var path := out_dir.path_join("%02d_%s.jpg" % [shot_count, shot_name])
	img.save_jpg(path, 0.95)
	print("shot ", path)


func _mark_peak(_a = null, _b = null, _c = null) -> void:
	_peak[0] = true


var _blast_near := Vector2.INF


func _mark_blast(pos: Vector2, _radius: float, _team: int) -> void:
	if pos.distance_to(_blast_near) < 260.0:
		_peak[0] = true


## Waits for `sig` (any arguments), then `after` seconds more.
func wait_signal(sig: Signal, max_sec: float, after: float) -> void:
	_peak[0] = false
	sig.connect(_mark_peak)
	await wait_until(func() -> bool: return _peak[0], max_sec)
	sig.disconnect(_mark_peak)
	await wait(after)


func _run() -> void:
	await setup_world()
	# Fewer farmers on the plot so the crops read; the rest chop wood.
	gs.set_villager_job_count(&"farm", 2)
	gs.set_villager_job_count(&"wood", maxi(0, gs.get_population() - 4))
	await wait(1.5)
	await _shot_village()
	await _shot_farm()
	await _shot_build_menu()
	await _shot_shop()
	await _shot_wave()
	await _shot_rocket()
	await _shot_spore_bomb()
	await _shot_ko()
	await _shot_raid()
	await _shot_mega_blue()
	print("store shots: ", shot_count)
	finish()


func _shot_village() -> void:
	await equip(&"fists")
	set_hud("clean")
	place(Vector2(-930, 745), Vector2.RIGHT, 1.3)
	await wait(1.2)
	await snap("village_day")


func _shot_farm() -> void:
	var plot = null
	for p in get_nodes_in_group("red_plot"):
		if p.is_unlocked() and (plot == null or p.global_position.distance_to(Vector2(331, 825)) < 10.0):
			plot = p
	var spots: Array = plot.spots
	for i in spots.size():
		spots[i].stage = [5, 5, 4, 3, 2, 1, 5, 4][i]
		spots[i].water = GameConfig.WATER_LASTS_SEC
		spots[i]._refresh_visual(false)
	spots[1]._set_golden(true)
	await equip(&"pistol")
	set_hud("full")
	place(spots[5].global_position + Vector2(-40, 10), Vector2.RIGHT, 2.0)
	spots[5].stage = 0
	spots[5].water = 0.0
	spots[5]._refresh_visual(false)
	spots[5].interact(player)  # plant
	await wait(0.5)
	spots[5].interact(player)  # water: the can tips
	await wait(0.25)
	await snap("farm_golden")
	await wait(1.0)


func _shot_build_menu() -> void:
	set_hud("clean")
	place(Vector2(200, 720), Vector2.RIGHT, 2.0)
	await wait(0.3)
	events.open_build_menu_requested.emit("DefenseSite4")
	await wait(1.2)
	await snap("build_menu")
	main.get_node("BuildMenu").close()
	build("DefenseSite4", &"tesla_shroom", 2)
	await wait(0.6)


func _shot_shop() -> void:
	events.open_shop_requested.emit()
	await wait(1.4)
	await snap("gun_shop")
	main.get_node("ShopMenu").close()
	await wait(0.4)


func _shot_wave() -> void:
	await equip(&"minigun")
	place(Vector2(760, 800), Vector2.RIGHT, 1.8)
	await calm_neighbor(Vector2(1500, 380), MARCH)
	tm.time_left = 0.5
	await wait_until(func() -> bool: return tm.is_night(), 12.0)
	tm.time_left = 48.0
	# A raid party right in front of the turrets (no wave banners over the shot).
	await wait(2.5)
	set_hud("full")
	var party := raiders_near(Vector2(1180, 760), [&"grunt", &"grunt", &"gunner", &"shield", &"grunt", &"bomber", &"grunt"],
		Vector2(90, 70), false)
	await wait(0.8)
	Input.action_press(&"attack")
	for i in 24:
		var alive: Array = party.filter(func(r) -> bool: return is_instance_valid(r))
		if not alive.is_empty():
			alive.sort_custom(func(a, b) -> bool: return a.global_position.distance_to(player.global_position) < b.global_position.distance_to(player.global_position))
			player.aim = (alive[0].global_position + Vector2(0, -20) - player.global_position).normalized()
			player.sprite.flip_h = player.aim.x < 0.0
		await wait(0.05)
	await snap("night_wave")
	Input.action_release(&"attack")
	clear_raiders()
	await wait(0.6)


func _shot_rocket() -> void:
	set_hud("clean")
	await equip(&"rocket")
	var crowd := Vector2(1640, 760)
	raiders_near(crowd, [&"grunt", &"grunt", &"shield", &"gunner", &"grunt", &"bomber"], Vector2(60, 45), true)
	place(Vector2(1300, 775), Vector2.RIGHT, 2.0)
	await wait(0.5)
	# Only this rocket's blast counts (turrets and mortars boom elsewhere).
	_blast_near = crowd
	_peak[0] = false
	events.explosion.connect(_mark_blast)
	fire_at(crowd)
	await wait_until(func() -> bool: return _peak[0], 3.0)
	events.explosion.disconnect(_mark_blast)
	await wait(0.1)
	await snap("rocket_blast")
	await wait(1.5)
	clear_raiders()


func _shot_spore_bomb() -> void:
	await equip(&"shotgun")
	place(Vector2(1360, 800), Vector2.RIGHT, 2.0)
	await calm_neighbor(Vector2(1640, 770), MARCH)
	neighbor.health.setup(4000)
	await wait(0.2)
	var duel = neighbor.get_node_or_null("Duel")
	if duel:
		duel._bomb_cooldown = 0.0
	await wait_signal(events.neighbor_tactic, 3.0, 0.55)
	neighbor._attack_cooldown = 99.0
	await snap("spore_bomb")
	Input.action_press(&"move_up")
	Input.action_press(&"dodge")
	await wait(0.15)
	Input.action_release(&"dodge")
	await wait(0.4)
	Input.action_release(&"move_up")
	await wait(1.6)


func _shot_ko() -> void:
	await equip(&"sword")
	place(Vector2(1380, 790), Vector2.RIGHT, 2.0)
	await calm_neighbor(Vector2(1440, 790), CHASE)
	await wait(0.4)
	neighbor.health.current_health = 3
	gs.crit_chance_override = 1.0
	player._attack_cooldown = 0.0
	player.attack()
	await wait_signal(events.enemy_knocked_out, 2.0, 0.3)
	await snap("ko_launch")
	gs.crit_chance_override = -1.0
	await wait(2.0)


func _shot_raid() -> void:
	await equip(&"shotgun")
	var house = get_first_node_in_group("blue_house")
	place(house.global_position + Vector2(-200, 50), Vector2.RIGHT, 2.0)
	house.health.current_health = int(house.health.max_health * 0.45)
	await wait(0.3)
	for i in 2:
		player._attack_cooldown = 0.0
		fire_at(house.global_position + Vector2(0, -30))
		await wait(0.42)
	await wait(0.05)
	await snap("raid_house")
	await wait(1.0)


func _shot_mega_blue() -> void:
	clear_raiders()
	await go_night(5, 70.0)
	neighbor = get_first_node_in_group("enemy")
	if not await wait_until(func() -> bool: return neighbor.boss != null, 15.0):
		print("  MEGA BLUE never showed up")
		return
	var brain = neighbor.boss
	set_hud("full")
	await equip(&"smg")
	neighbor.global_position = Vector2(1400, 760)
	neighbor._knockback = Vector2.ZERO
	place(Vector2(1140, 800), Vector2.RIGHT, 1.8)
	await wait(1.6)
	await wait_until(func() -> bool: return brain.get_move_name() == "FIGHT", 3.0)
	brain.force_move(&"slam")
	await wait_until(func() -> bool: return brain.get_move_name() == "SLAM_WINDUP", 3.0)
	Input.action_press(&"attack")
	await wait(0.45)
	await snap("mega_blue")
	Input.action_release(&"attack")
	await wait(1.0)
