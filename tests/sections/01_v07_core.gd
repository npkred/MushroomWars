extends RefCounted
## v0.7 core contracts: village level (Town Hall), building levels, gun unlocks,
## guns + bullets (both teams), any-time targets, save v7.


func run(t) -> void:
	await t.new_game()
	var gs: Node = t.root.get_node("GameState")
	var tm: Node = t.root.get_node("TimeManager")
	var sm: Node = t.root.get_node("SaveManager")
	var player = t.get_first_node_in_group("player")

	# Village level.
	t.check(gs.village_level == 1, "village starts at level 1")
	t.check(gs.get_weapon_lock_problem(&"shotgun") != "", "shotgun locked at village Lv 1")
	t.check(not gs.buy_weapon(&"shotgun"), "can't buy a locked gun")
	var hall_hp: int = gs.get_red_house_max_hp()
	gs.coins = 100000
	gs.wood = 10000
	t.check(gs.upgrade_village() and gs.village_level == 2, "Town Hall upgrade raises the village level")
	t.check(gs.get_red_house_max_hp() == hall_hp + GameConfig.TOWN_HALL_HP_PER_LEVEL, "Town Hall HP grows")
	t.check(gs.buy_weapon(&"shotgun") and gs.equipped_weapon == &"shotgun", "Lv 2 unlocks the shotgun")

	# Building levels (a test building with 3 levels on a real site).
	var site = t.get_first_node_in_group("build_site")
	t.check(gs.build(site.site_id, &"guard_hut"), "build a hut")
	var hut: BuildingData = BuildingCatalog.get_by_id(&"guard_hut")
	var old_max: int = hut.max_level
	var old_costs: Array[int] = hut.level_coin_costs
	hut.max_level = 3
	hut.level_coin_costs = [10, 20] as Array[int]
	t.check(gs.get_building_level(site.site_id) == 1, "new building is level 1")
	t.check(gs.upgrade_building(site.site_id) and gs.get_building_level(site.site_id) == 2, "building upgrade")
	t.check(gs.get_building_upgrade_problem(site.site_id).begins_with("Needs Town Hall"), "buildings can't outgrow the Town Hall")
	t.check(site.get_max_hp() == hut.max_hp + hut.hp_per_level, "building HP grows with its level")
	t.check(site.is_in_group("red_building"), "built sites are red buildings")

	# Save v7 round trip.
	t.check(sm.save_game(), "save v7")
	var saved: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(GameConfig.SAVE_PATH))
	t.check(int(saved.version) == GameConfig.SAVE_VERSION and int(saved.game_state.village_level) == 2, "save has the village level")
	gs.reset()
	t.check(sm.load_game() and gs.village_level == 2 and gs.get_building_level(site.site_id) == 2, "village + building levels load")
	hut.max_level = old_max
	hut.level_coin_costs = old_costs
	sm.delete_save()

	# Guns at night: a pistol bullet hurts the neighbor.
	await t.new_game()
	gs = t.root.get_node("GameState")
	player = t.get_first_node_in_group("player")
	var neighbor = t.get_first_node_in_group("enemy")
	gs.coins = 1000
	t.check(gs.buy_weapon(&"pistol"), "buy the pistol")
	tm.advance_phase()
	await t.wait_frames(2)
	neighbor.set_physics_process(false)
	neighbor.global_position = player.global_position + Vector2(220, 0)
	player.aim = Vector2.RIGHT
	var hp_before: int = neighbor.health.current_health
	var fired := [0]
	var on_fire := func(_id: StringName, _pos: Vector2, _team: int) -> void: fired[0] += 1
	t.root.get_node("Events").gun_fired.connect(on_fire)
	await t.swing(player)
	await t.wait_sec(0.4)
	t.root.get_node("Events").gun_fired.disconnect(on_fire)
	t.check(fired[0] == 1, "firing emits gun_fired")
	t.check(neighbor.health.current_health < hp_before, "a bullet hurts the neighbor at night")

	# Enemy (BLUE) bullets hurt you.
	var you_before: int = player.health.current_health
	Bullet.spawn(player.get_parent(), neighbor, player.global_position + Vector2(-150, 0), Vector2.RIGHT, 7, GameConfig.Team.BLUE, {"speed": 1500.0, "range": 400.0})
	await t.wait_sec(0.4)
	t.check(player.health.current_health == you_before - 7, "a blue bullet hurts the player")
	neighbor.set_physics_process(true)

	# Any-time targets can be hit by day.
	tm.advance_phase()
	await t.wait_frames(2)
	var dummy := _Dummy.new()
	dummy.add_to_group(Combat.ANY_TIME_GROUP)
	t.root.add_child(dummy)
	t.check(Combat.try_hit(dummy, 5, player, false, Vector2.INF, 0.0, true) and dummy.taken == 5, "any-time targets can be hit by day")
	t.check(not Combat.try_hit(neighbor, 5, player, false, Vector2.INF, -1.0, true), "the neighbor can't be hit by day")
	dummy.queue_free()


class _Dummy extends Node2D:
	var taken := 0
	func take_damage(amount: int, _attacker: Node = null) -> void:
		taken += amount
