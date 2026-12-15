extends RefCounted
## v0.10 RAID: field thieves (steal, carry home, drop a pickup when knocked out, one
## warning a night), stompers, field raiders in a wave, his huts and the Spore Sentry
## as targets (health, wreck loot, rebuild after RAID_REBUILD_DAWNS dawns, a wrecked
## hut makes the next raid smaller), the sentry's tell + shots, the saved state.
## Deterministic: the Raid director only runs with enabled_override = 1; the neighbor
## and his minions stand still.

const BLOOMING := 5
const GROWING := 3
const EMPTY := 0
const JOB_HOME := 2  # ThiefJob.State.HOME


func run(t) -> void:
	await t.new_game()
	var gs: Node = t.root.get_node("GameState")
	var tm: Node = t.root.get_node("TimeManager")
	var events: Node = t.root.get_node("Events")
	var medals: Node = t.root.get_node("Medals")
	var raid = t.current_scene.get_node("Raid")
	var waves = t.current_scene.get_node("Waves")
	var player = t.get_first_node_in_group("player")
	var neighbor = t.get_first_node_in_group("enemy")
	var plot = t.current_scene.get_node("Overworld/Ground/RedFarmPlot")
	var seen := {"warned": [], "messages": [], "stopped": [], "lost": [], "recovered": [], "progress": [],
		"wrecked": [], "rebuilt": [], "nav": 0, "guns": [], "cues": []}
	events.field_raid_warned.connect(func(n: int, count: int) -> void: seen.warned.append([n, count]))
	events.show_message.connect(func(text: String) -> void: seen.messages.append(text))
	events.field_thief_stopped.connect(func(_p: Vector2, flowers: int) -> void: seen.stopped.append(flowers))
	events.field_loot_lost.connect(func(amount: int) -> void: seen.lost.append(amount))
	events.field_loot_recovered.connect(func(amount: int, _p: Vector2) -> void: seen.recovered.append(amount))
	events.progress_made.connect(func(kind: StringName, _n: int) -> void: seen.progress.append(kind))
	events.blue_building_wrecked.connect(func(id: String, kind: StringName, _p: Vector2) -> void: seen.wrecked.append([id, kind]))
	events.blue_building_rebuilt.connect(func(id: String, _kind: StringName) -> void: seen.rebuilt.append(id))
	events.nav_changed.connect(func() -> void: seen.nav += 1)
	events.gun_fired.connect(func(id: StringName, _p: Vector2, team: int) -> void: seen.guns.append([id, team]))
	events.sfx_cue.connect(func(kind: StringName, _p: Vector2) -> void: seen.cues.append(kind))
	neighbor.set_physics_process(false)
	neighbor.global_position = Vector2(1300, 880)
	player.global_position = Vector2(-900, 700)  # out of the way

	# --- Numbers -------------------------------------------------------------------
	t.check(gs.get_field_thief_count(1) == 0 and gs.get_field_thief_count(GameConfig.RAID_THIEVES_FROM_NIGHT) == GameConfig.RAID_THIEVES_BASE,
		"no thieves on night 1, the first ones on night %d" % GameConfig.RAID_THIEVES_FROM_NIGHT)
	t.check(gs.get_field_thief_count(11) > gs.get_field_thief_count(2) and gs.get_field_thief_count(99) == GameConfig.RAID_THIEVES_MAX,
		"more thieves on later nights (capped)")
	var normal: int = gs.difficulty
	gs.difficulty = 0
	var easy_count: int = gs.get_field_thief_count(8)
	gs.difficulty = 3
	var brutal_count: int = gs.get_field_thief_count(8)
	gs.difficulty = normal
	t.check(easy_count < gs.get_field_thief_count(8) and brutal_count > gs.get_field_thief_count(8), "thief numbers follow the difficulty")
	t.check(gs.get_field_raider_count(2, 6) == 0 and gs.get_field_raider_count(3, 1) == 0 and gs.get_field_raider_count(3, 3) == 1
		and gs.get_field_raider_count(3, 10) == GameConfig.RAID_FIELD_RAIDERS_MAX_PER_WAVE, "a share of a wave goes for the fields from night 3")
	t.check(gs.get_field_thief_max_hp() < gs.get_minion_max_hp(), "thieves are weaker than fighting minions")

	# --- Field thieves ---------------------------------------------------------------
	gs.day_number = 2
	for spot in plot.spots:
		spot.stage = BLOOMING
	tm.advance_phase()
	await t.wait_frames(3)
	t.check(tm.is_night() and not raid.is_enabled() and not raid.is_active() and t.get_nodes_in_group("field_thief").is_empty(),
		"the raid director is off in tests unless switched on")
	raid.enabled_override = 1
	raid.timing_scale = 0.01
	raid.start_night(2)
	for i in 120:
		await t.physics_frame
		if raid.sent >= 1:
			break
	var thieves: Array = raid.get_thieves()
	t.check(raid.planned == 1 and raid.sent == 1 and thieves.size() == 1, "a thief leaves his house at night")
	var thief = thieves[0] if thieves.size() == 1 else raid.spawn_thief(false)
	t.check(thief.global_position.distance_to(GameConfig.RAID_THIEF_HOME) < 60.0 and thief.is_in_group("enemy")
		and thief.is_in_group("field_thief") and thief.summoned, "he starts at his door and counts as an enemy")
	t.check(thief.health.max_health == gs.get_field_thief_max_hp(), "with a thief's HP")
	t.check(seen.warned == [[2, 1]] and seen.messages.any(func(m: String) -> bool: return m.contains("Thieves")),
		"one warning for the night")
	var job = thief.night_job
	thief.global_position = plot.global_position + Vector2(0, 70)
	Engine.time_scale = 4.0
	for i in 900:
		await t.physics_frame
		if job.state == JOB_HOME:
			break
	Engine.time_scale = 1.0
	var emptied := 0
	for spot in plot.spots:
		if spot.stage == EMPTY:
			emptied += 1
	t.check(emptied == GameConfig.RAID_THIEF_BLOOMS and job.carried == GameConfig.RAID_THIEF_BLOOMS * GameConfig.FLOWERS_PER_SPOT
		and job.state == JOB_HOME, "he picks %d blooms and heads home with them" % GameConfig.RAID_THIEF_BLOOMS)
	var stat_before: int = medals.get_stat("thieves_stopped")
	var carried: int = job.carried
	thief.take_damage(9999, player)
	await t.wait_frames(2)
	var bundles: Array = t.get_nodes_in_group("flower_bundle")
	t.check(bundles.size() == 1 and bundles[0].amount == carried, "knocked out: he drops the flowers as a pickup")
	t.check(raid.stopped == 1 and seen.stopped == [carried] and seen.progress.has(&"defend_field")
		and medals.get_stat("thieves_stopped") == stat_before + 1, "stopping a thief counts (medal stat, goal, signal)")
	var flowers_before: int = gs.flowers
	if bundles.size() == 1:
		bundles[0].collect_now()
	t.check(gs.flowers == flowers_before + carried and raid.flowers_recovered == carried and seen.recovered == [carried],
		"picking the bundle up gives the flowers back")

	# A second thief the same night: no second warning; he gets home with the loot.
	for spot in plot.spots:
		spot.stage = BLOOMING
	var thief2 = raid.spawn_thief(false, plot.global_position + Vector2(0, 70))
	var job2 = thief2.night_job
	Engine.time_scale = 4.0
	for i in 900:
		await t.physics_frame
		if job2.carried > 0:
			break
	var loot: int = job2.carried
	job2.state = JOB_HOME
	thief2.global_position = GameConfig.RAID_THIEF_HOME + Vector2(60, -4)
	for i in 300:
		await t.physics_frame
		if raid.flowers_lost > 0:
			break
	Engine.time_scale = 1.0
	await t.wait_frames(2)
	t.check(loot > 0 and raid.flowers_lost == loot and seen.lost == [loot] and not is_instance_valid(thief2),
		"a thief who reaches his door is gone with your flowers")
	t.check(seen.warned.size() == 1, "still one warning")

	# A stomper tramples growing plants.
	for spot in plot.spots:
		spot.stage = GROWING
	var stomper = raid.spawn_thief(true, plot.global_position + Vector2(0, 70))
	var job3 = stomper.night_job
	Engine.time_scale = 4.0
	for i in 900:
		await t.physics_frame
		if job3.done >= 1:
			break
	Engine.time_scale = 1.0
	emptied = 0
	for spot in plot.spots:
		if spot.stage == EMPTY:
			emptied += 1
	t.check(job3.done >= 1 and emptied >= 1 and raid.plants_stomped >= 1 and job3.carried == 0, "a stomper tramples growing plants")
	# Dawn: thieves still out are gone, and what they carry with them.
	for spot in plot.spots:
		spot.stage = BLOOMING
	var thief4 = raid.spawn_thief(false, plot.global_position + Vector2(0, 70))
	Engine.time_scale = 4.0
	for i in 900:
		await t.physics_frame
		if thief4.night_job.carried > 0:
			break
	Engine.time_scale = 1.0
	var lost_before: int = raid.flowers_lost
	var out_loot: int = thief4.night_job.carried
	tm.advance_phase()
	await t.wait_frames(3)
	t.check(tm.is_day() and raid.flowers_lost == lost_before + out_loot and out_loot > 0 and raid.get_thieves().is_empty()
		and t.get_nodes_in_group("field_thief").is_empty() and not raid.is_active(), "at dawn the thieves are gone (with their loot)")

	# --- Field raiders -------------------------------------------------------------------
	t.check(gs.day_number == 3, "(day 3)")
	raid.timing_scale = 1000.0  # no thieves in this part
	tm.advance_phase()
	await t.wait_frames(2)
	t.check(raid.is_active() and raid.night == 3, "(the director starts with the night when it is on)")
	for spot in plot.spots:
		spot.stage = GROWING
	waves.night = 3
	waves.plan = waves.make_plan(3, 1)
	var wave_size: int = (waves.plan[0] as Array).size()
	var near: Vector2 = plot.global_position + Vector2(40, 80)
	var raiders: Array = []
	for i in wave_size:
		raiders.append(waves.spawn_raider(&"grunt", 1, near + Vector2(30 * i, 0)))
	var with_job: Array = raiders.filter(func(r) -> bool: return r.field_job != null)
	t.check(with_job.size() == gs.get_field_raider_count(3, wave_size) and with_job.size() == 1,
		"%d of a wave of %d goes for the fields first" % [with_job.size(), wave_size])
	t.check(waves.spawn_raider(&"gunner", 2, near).field_job == null, "only the brawlers do")
	for r in t.get_nodes_in_group("raider"):
		if not with_job.has(r):
			r.vanish()
	t.check(seen.warned.size() == 2 and seen.warned[1][0] == 3, "the night's warning comes with the first field raider")
	var field_raider = with_job[0]
	var fjob = field_raider.field_job
	Engine.time_scale = 4.0
	for i in 900:
		await t.physics_frame
		if fjob.stomps >= 1:
			break
	Engine.time_scale = 1.0
	emptied = 0
	for spot in plot.spots:
		if spot.stage == EMPTY:
			emptied += 1
	t.check(fjob.stomps >= 1 and emptied >= 1 and field_raider.is_in_group("raider") and field_raider.wave == 1,
		"he stomps plants and stays a raider of his wave")
	field_raider.take_damage(1, player)
	await t.physics_frame
	await t.physics_frame
	t.check(not fjob.active and field_raider.field_job == null, "hurt: he forgets the plants and fights")
	field_raider.vanish()
	# Knocked out on the job = stopped (the goal counts; the thief medal is for minions).
	for spot in plot.spots:
		spot.stage = GROWING
	var stopped_before: int = raid.stopped
	stat_before = medals.get_stat("thieves_stopped")
	var raider2 = waves.spawn_raider(&"grunt", 2, near)
	t.check(raider2.field_job != null, "(a field raider of wave 2)")
	raider2.take_damage(9999, player)
	await t.wait_frames(2)
	t.check(raid.stopped == stopped_before + 1 and medals.get_stat("thieves_stopped") == stat_before, "a field raider knocked out on the job is stopped")
	raid.enabled_override = 0
	t.check(waves.spawn_raider(&"grunt", 2, near).field_job == null, "none while the director is off")
	for r in t.get_nodes_in_group("raider"):
		r.vanish()

	# --- His village as a target -------------------------------------------------------------
	await t.new_game()
	gs = t.root.get_node("GameState")
	raid = t.current_scene.get_node("Raid")
	waves = t.current_scene.get_node("Waves")
	player = t.get_first_node_in_group("player")
	neighbor = t.get_first_node_in_group("enemy")
	neighbor.set_physics_process(false)
	neighbor.global_position = Vector2(1100, 600)
	var camp = t.current_scene.get_node("Overworld/YSort/BlueCamp")
	var hut1 = camp.get_node("Hut1")
	var hut2 = camp.get_node("Hut2")
	var sentry = camp.get_node("Lv2Sentry")
	t.check(not hut1.is_standing() and not sentry.visible and not hut1.is_in_group("blue_building"), "day 1: no huts, no sentry yet")
	gs.day_number = 4
	camp.hire_up_to_target(false)
	camp._sync_level(false)
	for m in camp.minions:
		m.set_physics_process(false)
	t.check(camp.level == 2 and hut1.is_standing() and hut2.is_standing() and hut1.is_in_group("blue_building")
		and hut1.body.collision_layer == 8, "blue village Lv 2: his huts stand and are solid")
	t.check(_tex(hut1.sprite).ends_with("/hd/hut_blue_lv2.png") and sentry.visible and sentry.is_working()
		and _tex(sentry.sprite).ends_with("/hd/blue_sentry.png"), "Lv 2 art for the huts, and a Spore Sentry")
	var max_hp: int = hut1.get_max_hp()
	t.check(hut1.hp == max_hp and max_hp == gs.get_blue_building_max_hp(&"hut", 2)
		and max_hp > gs.get_blue_building_max_hp(&"hut", 1), "hut HP grows with his village level")
	player.global_position = hut1.global_position + Vector2(-60, 10)
	t.check(not Combat.try_hit(hut1.body, 10, player, false, Vector2.INF, -1.0, true) and hut1.hp == max_hp, "his huts can't be hurt by day")
	tm.advance_phase()
	await t.wait_frames(2)
	t.check(tm.is_night() and Combat.try_hit(hut1.body, 10, player, false, Vector2.INF, -1.0, true) and hut1.hp == max_hp - 10,
		"at night your hits hurt them")
	Bullet.spawn(player.get_parent(), player, hut1.global_position + Vector2(-120, -6), Vector2.RIGHT, 7, GameConfig.Team.RED, {"speed": 1500.0, "range": 400.0})
	for i in 20:
		await t.physics_frame
	t.check(hut1.hp == max_hp - 17 and hut1.hp_bar.visible and int(gs.get_blue_building_damage().get("Hut1", 0)) == max_hp - 17,
		"your bullets too (the damage is kept in the save extras)")
	hut2.take_damage(int(max_hp * 0.8), player)
	t.check(hut2.get_damage_look() >= 1.0, "a badly hurt hut burns")
	# Wreck it: loot, signals, no longer solid.
	var coins: int = gs.coins
	var wood: int = gs.wood
	var wreck_coins: int = gs.get_blue_wreck_coins(&"hut")
	var wrecked_stat: int = medals.get_stat("blue_buildings_wrecked")
	seen.nav = 0
	seen.progress.clear()
	hut1.take_damage(99999, player)
	t.check(hut1.is_wrecked() and hut1.hp == 0 and _tex(hut1.sprite).ends_with("/hd/hut_blue_ruin.png")
		and hut1.body.collision_layer == 0 and not hut1.is_in_group("blue_building"), "0 HP: a ruin you can walk over")
	t.check(gs.coins == coins + wreck_coins and gs.wood == wood + gs.get_blue_wreck_wood(&"hut") and wreck_coins > 0,
		"wrecking pays coins and wood")
	t.check(seen.wrecked == [["Hut1", &"hut"]] and seen.nav >= 1 and seen.progress.has(&"wreck_blue")
		and medals.get_stat("blue_buildings_wrecked") == wrecked_stat + 1, "signals: wrecked, nav_changed, goal, medal stat")
	t.check(gs.is_blue_building_down("Hut1") and not gs.is_blue_building_down("Hut1", true)
		and gs.get_raid_wave_cut(4) == 0 and gs.get_raid_wave_cut(5) == GameConfig.RAID_WRECK_WAVE_CUT,
		"a wrecked hut weakens tomorrow's raid, not tonight's")
	coins = gs.coins
	hut1.take_damage(50, player)
	t.check(gs.coins == coins and seen.wrecked.size() == 1, "a ruin can't be wrecked twice")
	# The saved state survives a JSON round trip (numbers come back as floats).
	var hut2_hp: int = hut2.hp
	gs.from_save_dict(JSON.parse_string(JSON.stringify(gs.to_save_dict())))
	hut2.hp = 1
	events.game_loaded.emit()
	await t.wait_frames(2)
	t.check(hut1.is_wrecked() and hut2.hp == hut2_hp and gs.is_blue_building_down("Hut1"), "wrecks and dents come back from a save")

	# --- The Spore Sentry shoots back ---------------------------------------------------
	seen.guns.clear()
	seen.cues.clear()
	var in_range: Vector2 = sentry.global_position + Vector2(110, 30)
	player.global_position = in_range
	for i in 200:
		await t.physics_frame
	t.check(not sentry.is_armed() and seen.guns.is_empty(), "the sentry is asleep while the director is off (tests)")
	raid.enabled_override = 1
	var hp_before: int = player.health.current_health
	var aimed := false
	for i in 400:
		await t.physics_frame
		aimed = aimed or sentry.is_aiming()
		if not seen.guns.is_empty():
			break
	t.check(aimed and seen.cues.has(&"blue_sentry_aim") and seen.guns.has([&"blue_spore_sentry", GameConfig.Team.BLUE]),
		"at night it aims (the laser tell), then shoots blue bullets")
	for i in 90:
		await t.physics_frame
		if player.health.current_health < hp_before:
			break
	t.check(player.health.current_health < hp_before, "its bullets hurt you")
	player.global_position = Vector2(GameConfig.RAID_SENTRY_ZONE_MIN_X - 40.0, sentry.global_position.y)
	for i in 90:
		await t.physics_frame
	seen.guns.clear()
	for i in 240:
		await t.physics_frame
	t.check(seen.guns.is_empty() and player.global_position.distance_to(sentry.global_position) < sentry.get_range(),
		"outside his village (his farm plot) it leaves you alone")
	player.global_position = in_range
	for i in 400:
		await t.physics_frame
		if sentry.is_aiming():
			break
	coins = gs.coins
	sentry.take_damage(99999, player)
	await t.physics_frame
	t.check(sentry.is_wrecked() and not sentry.is_aiming() and not sentry.is_armed() and gs.coins > coins
		and _tex(sentry.sprite).ends_with("/hd/blue_sentry_ruin.png") and seen.wrecked.has(["Lv2Sentry", &"sentry"]),
		"the sentry can be wrecked too (and stops shooting)")
	t.check(gs.get_raid_wave_cut(5) == GameConfig.RAID_WRECK_WAVE_CUT, "only wrecked huts make the raid smaller")
	raid.enabled_override = -1
	player.global_position = Vector2(-900, 700)

	# --- Dawn: dents repaired; the ruin stays; the next raid is smaller; then rebuilt -------
	tm.advance_phase()
	await t.wait_frames(3)
	t.check(tm.is_day() and gs.day_number == 5 and hut1.is_wrecked() and hut2.hp == hut2.get_max_hp()
		and not gs.get_blue_building_damage().has("Hut2") and hut2.get_damage_look() == 0.0, "dawn repairs dents, the ruin stays a ruin")
	tm.advance_phase()
	await t.wait_frames(2)
	var full := 0
	for wave in waves.make_plan(5, camp.level):
		full += (wave as Array).size()
	waves.start_night(5)
	var weakened := 0
	for wave in waves.plan:
		weakened += (wave as Array).size()
	waves._stop()
	t.check(hut1.is_wrecked() and weakened == full - GameConfig.RAID_WRECK_WAVE_CUT and waves.plan.size() == waves.make_plan(5, camp.level).size(),
		"the next night's waves are %d raider smaller (same wave count)" % GameConfig.RAID_WRECK_WAVE_CUT)
	seen.nav = 0
	tm.advance_phase()
	await t.wait_frames(3)
	t.check(gs.day_number == 6 and not hut1.is_wrecked() and hut1.hp == hut1.get_max_hp() and hut1.body.collision_layer == 8
		and hut1.is_in_group("blue_building") and seen.rebuilt.has("Hut1") and seen.rebuilt.has("Lv2Sentry") and seen.nav >= 1,
		"two dawns later his hut stands again (nav_changed)")
	t.check(_tex(hut1.sprite).ends_with("/hd/hut_blue_lv2.png") and not gs.is_blue_building_down("Hut1")
		and gs.get_raid_wave_cut(6) == 0, "with its art back, and the raid at full size")
	# Bigger, meaner art up to his village level 5.
	gs.day_number = 13
	camp._sync_level(false)
	t.check(camp.level == 5 and _tex(hut1.sprite).ends_with("/hd/hut_blue_lv5.png")
		and hut1.get_max_hp() == gs.get_blue_building_max_hp(&"hut", 5), "Lv 5: the biggest huts")
	Engine.time_scale = 1.0


func _tex(sprite) -> String:
	return sprite.texture.resource_path if sprite and sprite.texture else ""
