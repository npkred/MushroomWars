extends RefCounted
## v0.7 G2 Waves: tonight's plan scales, waves spawn + clear (events, coins),
## raiders (KO kind, gunner bullets hurt you and can be dodged, bomber blast
## hurts buildings, a KO'd bomber's bomb hurts the blue side, shields block
## bullets from the front and break), the neighbor's gun from night 2 (v0.8, NORMAL; was 3), dawn.
## Deterministic: waves only run with enabled_override = 1 and a tiny
## timing_scale; the neighbor stands still unless a check needs him.

const ARENA := Vector2(250, 560)


func run(t) -> void:
	await t.new_game()
	var gs: Node = t.root.get_node("GameState")
	var tm: Node = t.root.get_node("TimeManager")
	var events: Node = t.root.get_node("Events")
	var waves = t.current_scene.get_node("Waves")
	var ysort = t.current_scene.get_node("Overworld/YSort")
	var player = t.get_first_node_in_group("player")
	var neighbor = t.get_first_node_in_group("enemy")
	var seen := {"started": [], "cleared": [], "all": [], "kinds": [], "cues": [], "guns": [], "explosions": [], "dodged": 0}
	events.wave_started.connect(func(w: int, total: int, count: int) -> void: seen.started.append([w, total, count]))
	events.wave_cleared.connect(func(w: int, _total: int) -> void: seen.cleared.append(w))
	events.all_waves_cleared.connect(func(n: int, bonus: int) -> void: seen.all.append([n, bonus]))
	events.enemy_knocked_out.connect(func(_e: Node, _p: Vector2, kind: StringName) -> void: seen.kinds.append(kind))
	events.sfx_cue.connect(func(kind: StringName, _p: Vector2) -> void: seen.cues.append(kind))
	events.gun_fired.connect(func(id: StringName, _p: Vector2, team: int) -> void: seen.guns.append([id, team]))
	events.explosion.connect(func(_p: Vector2, _r: float, team: int) -> void: seen.explosions.append(team))
	events.player_dodged.connect(func() -> void: seen.dodged += 1)

	# --- Tonight's plan ----------------------------------------------------------
	t.check(gs.get_wave_count(1) == GameConfig.WAVES_BASE, "night 1 has the base wave count")
	t.check(gs.get_wave_count(9) > gs.get_wave_count(1) and gs.get_wave_count(99) == GameConfig.WAVES_MAX, "more waves on later nights (capped)")
	t.check(gs.get_wave_size(1, 2) > gs.get_wave_size(1, 1), "later waves of a night are bigger")
	t.check(gs.get_wave_size(4, 1) > gs.get_wave_size(1, 1), "waves grow night by night")
	t.check(gs.get_wave_size(3, 1, 3) > gs.get_wave_size(3, 1, 1), "a bigger blue village sends more")
	t.check(gs.get_wave_size(5, 1) > gs.get_wave_size(4, 1) + 1, "blood moon waves are bigger")
	t.check(gs.get_wave_size(99, 9, 9) == GameConfig.WAVE_RAIDERS_MAX, "wave size is capped")
	var plan1: Array = waves.make_plan(1)
	t.check(plan1.size() == 2 and plan1[0].size() == gs.get_wave_size(1, 1), "night 1 plan: 2 waves")
	t.check(plan1.all(func(w: Array) -> bool: return w.all(func(k: StringName) -> bool: return k == &"grunt")), "night 1: only grunts")
	t.check((waves.make_plan(2)[0] as Array).has(&"gunner"), "gunners join on night 2")
	t.check((waves.make_plan(3)[0] as Array).has(&"bomber"), "bombers join on night 3")
	t.check((waves.make_plan(4)[0] as Array).has(&"shield"), "shield raiders join on night 4")
	t.check(str(waves.make_plan(6, 2)) == str(waves.make_plan(6, 2)), "plans are deterministic")
	var capped := true
	for night in range(1, 12):
		for wave in waves.make_plan(night, 3):
			for kind in GameConfig.RAIDER_MAX_PER_WAVE:
				if wave.count(kind) > int(GameConfig.RAIDER_MAX_PER_WAVE[kind]):
					capped = false
	t.check(capped, "per-wave kind limits hold")
	t.check(not waves.is_enabled(), "waves are off in tests unless switched on")

	# --- Waves spawn, get cleared, pay out ---------------------------------------
	neighbor.set_physics_process(false)
	neighbor.global_position = Vector2(1300, 880)
	player.global_position = ARENA
	waves.enabled_override = 1
	waves.timing_scale = 0.02
	tm.advance_phase()
	await t.wait_frames(2)
	t.check(waves.is_active() and waves.get_total_waves() == 2, "night 1 starts the waves")
	var coins_before: int = gs.coins
	var spawned := {}
	var in_groups := true
	for i in 400:
		await t.physics_frame
		for raider in waves.get_alive():
			if is_instance_valid(raider) and not raider.is_knocked_out():
				spawned[raider] = true
				in_groups = in_groups and raider.is_in_group("enemy") and raider.is_in_group("raider")
				raider.take_damage(9999, player)
		if not seen.all.is_empty():
			break
	t.check(seen.started.size() == 2 and seen.started[0] == [1, 2, gs.get_wave_size(1, 1)], "wave_started(wave, total, count)")
	t.check(spawned.size() == gs.get_wave_size(1, 1) + gs.get_wave_size(1, 2), "every planned raider ran in (%d)" % spawned.size())
	t.check(in_groups, "raiders are in the enemy + raider groups")
	t.check(seen.cleared == [1, 2], "wave_cleared for both waves")
	t.check(seen.all.size() == 1 and seen.all[0] == [1, gs.get_all_waves_bonus(1)], "all_waves_cleared(night, bonus)")
	t.check(not seen.kinds.is_empty() and seen.kinds.all(func(k: StringName) -> bool: return k == &"raider"), "raider KOs use kind &\"raider\"")
	var min_coins: int = coins_before + 2 * gs.get_wave_clear_coins(1) + gs.get_all_waves_bonus(1) + spawned.size() * gs.get_raider_ko_reward(&"grunt")
	t.check(gs.coins == min_coins, "KO + wave + night bonus coins (%d vs %d)" % [gs.coins, min_coins])
	t.check(seen.cues.has(&"wave_horn") and seen.cues.has(&"raider_spawn"), "war horn + spawn cues")
	t.check(not waves.is_active(), "no more waves tonight")
	waves.enabled_override = 0

	# --- Gunner: aims, shoots a slow blue bullet that hurts you -------------------
	var gunner = waves.spawn_raider(&"gunner", 0, ARENA + Vector2(220, 0))
	var you_before: int = player.health.current_health
	var aimed := false
	for i in 240:
		await t.physics_frame
		aimed = aimed or gunner.is_aiming()
		if player.health.current_health < you_before:
			break
	t.check(aimed, "the gunner shows an aim tell first")
	t.check(seen.guns.has([&"raider_gun", GameConfig.Team.BLUE]), "raider guns emit gun_fired(raider_gun, BLUE)")
	t.check(player.health.current_health == you_before - gs.get_raider_damage(&"gunner"), "a gunner bullet hurts you")
	# ...and a dodge roll gets you out of the next one.
	await t.wait_sec(0.4)
	player.global_position = ARENA
	gunner._cooldown = 0.0
	you_before = player.health.current_health
	var rolled := false
	for i in 240:
		await t.physics_frame
		if not rolled:
			for bullet in ysort.get_children():
				if bullet.get("team") == GameConfig.Team.BLUE and bullet.get("shooter") == gunner \
						and bullet.global_position.distance_to(player.global_position) < 80.0:
					player.aim = Vector2.UP
					player.dodge()
					rolled = true
		elif ysort.get_children().all(func(n: Node) -> bool: return n.get("shooter") != gunner):
			break
	t.check(rolled and player.health.current_health == you_before, "a dodge roll beats the gunner's bullet")
	gunner.take_damage(9999, player)

	# --- Bomber: runs at a building and blows it up -------------------------------
	gs.coins = 100000
	gs.wood = 10000
	var site = t.get_first_node_in_group("build_site")
	t.check(gs.build(site.site_id, &"farmhand_hut"), "build a hut for the bomber")
	await t.wait_frames(2)
	var hut_hp: int = site.hp
	var you_hp: int = player.health.current_health
	var bomber = waves.spawn_raider(&"bomber", 0, site.global_position + Vector2(140, 30))
	var lit := false
	for i in 300:
		await t.physics_frame
		if is_instance_valid(bomber):
			lit = lit or bomber.is_fuse_lit()
		else:
			break
	t.check(lit and seen.cues.has(&"bomber_fuse"), "the bomber lights its fuse (cue)")
	t.check(not is_instance_valid(bomber) and seen.explosions.has(GameConfig.Team.BLUE), "the bomber explodes (Events.explosion, BLUE)")
	t.check(site.hp < hut_hp, "the blast hurts the building (%d -> %d)" % [hut_hp, site.hp])
	t.check(player.health.current_health == you_hp, "far away = safe")

	# --- A knocked-out bomber drops its bomb on the blue side -----------------------
	var kos: int = seen.kinds.size()
	var bomber2 = waves.spawn_raider(&"bomber", 0, Vector2(1000, 620))
	var grunt = waves.spawn_raider(&"grunt", 0, Vector2(1040, 620))
	await t.physics_frame
	grunt.set_physics_process(false)
	bomber2.take_damage(9999, player)
	t.check(seen.kinds.size() == kos + 1, "a KO'd bomber counts as a KO")
	t.check(ysort.get_node_or_null("DroppedBomb") != null, "it drops its bomb")
	var grunt_hp: int = grunt.health.current_health
	await t.wait_sec(GameConfig.DROPPED_BOMB_FUSE_SEC + 0.3)
	t.check(seen.explosions.has(GameConfig.Team.RED), "the dropped bomb explodes for your side (RED)")
	t.check(grunt.is_knocked_out() or grunt.health.current_health < grunt_hp, "...and hurts the raiders next to it")
	if not grunt.is_knocked_out():
		grunt.take_damage(9999, player)

	# --- Shield raider: blocks bullets from the front, then breaks -----------------
	player.global_position = ARENA
	var shield = waves.spawn_raider(&"shield", 0, ARENA + Vector2(170, 0))
	await t.physics_frame
	shield.set_physics_process(false)
	shield._face(player.global_position)
	var shield_hp: int = shield.health.current_health
	var hits: int = gs.get_raider_shield_hits()
	t.check(shield.has_shield() and hits >= 1, "shield raiders carry a shield")
	for i in hits:
		Bullet.spawn(ysort, player, player.global_position, Vector2.RIGHT, 10, GameConfig.Team.RED, {"speed": 2000.0, "range": 400.0})
		await t.wait_sec(0.12)
	t.check(shield.health.current_health == shield_hp, "bullets from the front hit the shield, not him")
	t.check(not shield.has_shield() and shield.look.get_character() == &"raider_shield_broken", "the shield breaks after enough hits")
	Bullet.spawn(ysort, player, player.global_position, Vector2.RIGHT, 10, GameConfig.Team.RED, {"speed": 2000.0, "range": 400.0})
	await t.wait_sec(0.12)
	t.check(shield.health.current_health < shield_hp, "without it, bullets hurt")
	shield.take_damage(9999, player)

	# --- The neighbor's gun (night 2 on, NORMAL) -------------------------------------
	t.check(not neighbor.has_gun(), "no gun on night 1")
	gs.day_number = 2
	t.check(neighbor.has_gun(), "the neighbor has a gun from night 2")
	player.global_position = ARENA
	neighbor.global_position = ARENA + Vector2(260, 0)
	neighbor.state = 1  # MARCH
	neighbor._gun_cooldown = 0.0
	neighbor.set_physics_process(true)
	var neighbor_aimed := false
	for i in 150:
		await t.physics_frame
		neighbor_aimed = neighbor_aimed or neighbor.is_aiming_gun()
		if seen.guns.count([&"neighbor_gun", GameConfig.Team.BLUE]) >= GameConfig.NEIGHBOR_GUN_BURST:
			break
	t.check(neighbor_aimed, "he aims before shooting (tell)")
	t.check(seen.guns.count([&"neighbor_gun", GameConfig.Team.BLUE]) == GameConfig.NEIGHBOR_GUN_BURST, "he fires a burst (gun_fired neighbor_gun)")
	neighbor.set_physics_process(false)
	gs.day_number = 1

	# --- Dawn: leftover raiders run home -------------------------------------------
	var stray = waves.spawn_raider(&"grunt", 0, Vector2(1500, 700))
	var cleared_before: int = seen.cleared.size()
	tm.advance_phase()
	await t.wait_frames(2)
	t.check(tm.is_day() and stray.state == 2, "at dawn raiders run home")  # FLEE
	Engine.time_scale = 6.0
	for i in 200:
		await t.physics_frame
		if not is_instance_valid(stray):
			break
	Engine.time_scale = 1.0
	t.check(not is_instance_valid(stray), "...and vanish")
	t.check(seen.cleared.size() == cleared_before, "fleeing raiders don't clear waves")
	neighbor.set_physics_process(true)
	waves.enabled_override = -1
	waves.timing_scale = 1.0
