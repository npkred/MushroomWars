extends RefCounted
## v0.7 F1 fun: supply drops (fall, land, open with E or a bullet, every loot
## kind, vanish at dawn), the loot goblin (hit by day pays coins, KO jackpot,
## escapes), the Target Range (real bullets fly over the counter, bulls, lanes,
## streaks, the friendly cut-out, paid once a day + practice limit, record saved,
## closed at night), the new daily goals and medals.
## No class names that use autoloads here (see smoke_test.gd).


func run(t) -> void:
	await t.new_game()
	var gs: Node = t.root.get_node("GameState")
	var tm: Node = t.root.get_node("TimeManager")
	var events: Node = t.root.get_node("Events")
	var progress: Node = t.root.get_node("Progress")
	var medals: Node = t.root.get_node("Medals")
	var arcade: Node = t.root.get_node("Arcade")
	var fun = t.current_scene.get_node("Fun")
	var player = t.get_first_node_in_group("player")
	var any_time: StringName = Combat.ANY_TIME_GROUP
	var red: int = GameConfig.Team.RED

	var started: Array = []
	var ended: Array = []
	var cues: Array = []
	var kos: Array = []
	var bursts := [0]
	var on_start := func(kind: StringName, _pos: Vector2) -> void: started.append(kind)
	var on_end := func(kind: StringName, success: bool) -> void: ended.append([kind, success])
	var on_cue := func(kind: StringName, _pos: Vector2) -> void: cues.append(kind)
	var on_ko := func(_e: Node, _p: Vector2, kind: StringName) -> void: kos.append(kind)
	var on_burst := func(_p: Vector2, _amount: int) -> void: bursts[0] += 1
	events.fun_event_started.connect(on_start)
	events.fun_event_ended.connect(on_end)
	events.sfx_cue.connect(on_cue)
	events.enemy_knocked_out.connect(on_ko)
	events.coin_burst.connect(on_burst)

	print("  plan")
	t.check(fun.is_in_group("fun_director") and fun.is_in_group("saveable"), "Main/Fun is the fun director (saved)")
	t.check(not fun._auto_on(), "no surprise events in scripted runs (Arcade paused)")
	t.check(fun.get_drop_count(1) == GameConfig.SUPPLY_DROPS_PER_DAY.x and not fun.is_goblin_day(1), "day 1: one supply drop, no goblin")
	t.check(fun.is_goblin_day(GameConfig.GOBLIN_FROM_DAY), "the first goblin day is guaranteed")
	t.check(fun.get_plan(7) == fun.get_plan(7) and fun.get_drop_count(7) >= 1, "the daily plan is deterministic")

	print("  supply drop")
	var crate = fun.spawn_supply_drop(player.global_position + Vector2(170, 30))
	await t.wait_frames(2)
	t.check(started.has(&"supply_drop") and cues.has(&"plane_flyby"), "a drop starts with the plane fly-by")
	t.check(fun.get_node_or_null("PlaneShadow") != null, "the plane's shadow sweeps over")
	t.check(not crate.is_in_group(any_time) and not Combat.try_hit(crate, 10, player, false, Vector2.INF, 0.0, true), "a falling crate can't be hit")
	crate.land_now()
	t.check(crate.is_landed() and crate.is_in_group(any_time) and cues.has(&"crate_land"), "it lands and becomes an any-time target")
	fun.loot_override = &"coins"
	var coins0: int = gs.coins
	var crate_reports := [0]
	var on_progress := func(kind: StringName, _amount: int) -> void:
		if kind == &"crate":
			crate_reports[0] += 1
	events.progress_made.connect(on_progress)
	crate.interact(player)
	t.check(crate.loot == &"coins" and gs.coins == coins0 + gs.get_crate_coins() and bursts[0] >= 1, "E opens it: coins (with a coin burst)")
	t.check(cues.has(&"crate_open") and crate_reports[0] == 1 and ended.has([&"supply_drop", true]), "opening reports crate + fun_event_ended")
	t.check(crate.get_interact_prompt() == "" and not crate.is_in_group(any_time), "an open crate is done")

	fun.loot_override = &"wood"
	var crate2 = fun.spawn_supply_drop(player.global_position + Vector2(-180, 40))
	crate2.land_now()
	await t.wait_frames(2)
	var wood0: int = gs.wood
	Bullet.spawn(player.get_parent(), player, crate2.global_position + Vector2(-70, 0), Vector2.RIGHT, 10, red, {"speed": 1500.0, "range": 200.0})
	await t.wait_sec(0.25)
	t.check(crate2.loot == &"wood" and gs.wood == wood0 + gs.get_crate_wood(), "a bullet opens a crate by day: wood")

	fun.loot_override = &"gun"
	var crate3 = fun.spawn_supply_drop(player.global_position + Vector2(140, -40))
	crate3.land_now()
	coins0 = gs.coins
	crate3.open(player)
	t.check(gs.owns_weapon(&"pistol") and gs.equipped_weapon == &"pistol" and gs.coins == coins0, "rare loot: a free gun (no coins change hands)")
	var crate4 = fun.spawn_supply_drop(player.global_position + Vector2(140, -40))
	crate4.land_now()
	coins0 = gs.coins
	crate4.open(player)
	t.check(crate4.loot == &"coins" and gs.coins == coins0 + 2 * gs.get_crate_coins(), "no gun left to give: a double coin jackpot")

	fun.loot_override = &"ammo"
	var crate5 = fun.spawn_supply_drop(player.global_position + Vector2(140, -40))
	crate5.land_now()
	crate5.open(player)
	t.check(arcade.has_buff(fun.AMMO_BUFF), "ammo crate: a magazine/reload buff")
	fun.loot_override = &"powerup"
	var powerups0: int = t.get_nodes_in_group("powerup").size()
	var crate6 = fun.spawn_supply_drop(player.global_position + Vector2(140, -40))
	crate6.land_now()
	crate6.open(player)
	await t.wait_frames(1)
	t.check(t.get_nodes_in_group("powerup").size() == powerups0 + 1, "power-up crate drops a Mayhem power-up")

	var crate7 = fun.spawn_supply_drop(player.global_position + Vector2(140, -40))
	crate7.land_now()
	fun._on_day_started(gs.day_number)
	t.check(crate7.state == 3 and ended.has([&"supply_drop", false]), "unopened crates vanish at dawn")
	fun.loot_override = &""

	print("  loot goblin")
	t.check(tm.is_day(), "(it's day)")
	var gob = fun.spawn_goblin(player.global_position + Vector2(320, 0))
	await t.wait_frames(2)
	t.check(started.has(&"loot_goblin") and gob.is_in_group(any_time) and not gob.is_in_group("enemy"), "the goblin is an any-time target, not an enemy")
	t.check(gob.get_node("CharacterLook").get_frame_count() == 11, "he has his own 11-frame sheet")
	gob.set_physics_process(false)
	gob.dodge_chance_override = 0.0
	coins0 = gs.coins
	var bursts0: int = bursts[0]
	t.check(Combat.try_hit(gob, 5, player, false, Vector2.INF, 0.0, true), "he can be hit by day")
	t.check(gs.coins == coins0 + gs.get_goblin_hit_coins() and bursts[0] == bursts0 + 1 and cues.has(&"goblin_coin"), "every hit pays coins")
	coins0 = gs.coins
	Combat.try_hit(gob, 9999, player, false, Vector2.INF, 0.0, true)
	t.check(kos.has(&"goblin") and gs.coins == coins0 + gs.get_goblin_hit_coins() + gs.get_goblin_jackpot(), "caught: KO kind goblin + jackpot")
	t.check(ended.has([&"loot_goblin", true]), "fun_event_ended(loot_goblin, true)")
	await t.wait_sec(0.2)  # he leaves after 0.05 s (frames can be quicker than that)
	t.check(not is_instance_valid(gob), "the caught goblin is gone (his ragdoll flies)")
	var gob2 = fun.spawn_goblin(player.global_position + Vector2(-320, 0))
	gob2.time_left = 0.0
	await t.wait_sec(1.3)
	t.check(not is_instance_valid(gob2) and ended.has([&"loot_goblin", false]) and cues.has(&"goblin_laugh"), "time's up: he laughs and escapes")

	print("  target range")
	gs.coins = 10000
	gs.wood = 1000
	gs.upgrade_village()
	var site = null
	for s in t.get_nodes_in_group("build_site"):
		if s.lot_kind == &"village" and s.unlock_level <= gs.village_level and s.get_building() == null:
			site = s
			break
	t.check(site != null and gs.build(site.site_id, &"target_range"), "build the Target Range on a village lot (Town Hall Lv 2)")
	await t.wait_frames(2)
	var range_node = site.building_scene if site else null
	t.check(range_node != null and range_node.has_method("start_round"), "its scene sits on the lot")
	t.check(site != null and site.body.collision_layer == 1, "the booth blocks walking, not bullets")
	range_node.auto_spawn = false
	range_node.rng.seed = 7
	gs.equip_weapon(&"fists")
	coins0 = gs.coins
	t.check(range_node.get_interact_prompt().begins_with("[E]"), "prompt: play a round")
	t.check(range_node.start_round(false) and range_node.is_playing() and cues.has(&"range_start"), "a round starts by day")
	t.check(gs.get_equipped_weapon().kind == 2, "it hands you your best gun")
	var target = range_node.spawn_target(&"front", &"bullseye", 0.0)
	target.pop_now()
	await t.wait_frames(2)
	t.check(cues.has(&"target_pop"), "targets pop up")
	var muzzle: Vector2 = site.global_position + Vector2(0, 26)
	Bullet.spawn(player.get_parent(), player, muzzle, Vector2.UP, 10, red, {"speed": 1500.0, "range": 300.0})
	await t.wait_sec(0.25)
	t.check(range_node.score == GameConfig.RANGE_POINTS[&"bullseye"].y and range_node.hits == 1 and cues.has(&"target_hit"), "a bullet flies over the counter: BULLSEYE")
	var front = range_node.spawn_target(&"front", &"bullseye", -40.0)
	var back = range_node.spawn_target(&"back", &"blue", -40.0)
	front.pop_now()
	back.pop_now()
	front.speed = 0.0
	back.speed = 0.0
	await t.wait_frames(2)
	var score0: int = range_node.score
	Bullet.spawn(player.get_parent(), player, muzzle + Vector2(-48, 0), Vector2.UP, 10, red, {"speed": 1500.0, "range": 300.0})
	await t.wait_sec(0.25)
	t.check(range_node.score == score0 + GameConfig.RANGE_POINTS[&"bullseye"].x and back.is_up(), "the front lane covers the back lane")
	Bullet.spawn(player.get_parent(), player, muzzle + Vector2(-48, 0), Vector2.UP, 10, red, {"speed": 1500.0, "range": 300.0})
	await t.wait_sec(0.25)
	t.check(range_node.score == score0 + GameConfig.RANGE_POINTS[&"bullseye"].x + GameConfig.RANGE_POINTS[&"blue"].x, "then the back lane")
	for i in GameConfig.RANGE_STREAK_STEP:
		var tt = range_node.spawn_target(&"front", &"bullseye", 0.0)
		tt.pop_now()
		tt.register_hit(false)
	t.check(range_node.get_multiplier() == 2, "a hit streak doubles the points")
	var friend = range_node.spawn_target(&"front", &"friend", 0.0)
	friend.pop_now()
	score0 = range_node.score
	friend.register_hit(false)
	t.check(range_node.score == maxi(0, score0 + GameConfig.RANGE_POINTS[&"friend"].x) and range_node.streak == 0, "the friendly cut-out costs points and the streak")
	var final_score: int = range_node.score
	range_node.end_round()
	t.check(gs.coins == coins0 + gs.get_range_coins(final_score) and cues.has(&"range_end"), "the first round of the day pays coins")
	t.check(fun.range_best == final_score and ended.has([&"target_range", true]), "best score kept (new record)")
	t.check(range_node.get_targets().all(func(x) -> bool: return not x.is_up()), "targets go down at the end")
	Engine.time_scale = 8.0
	await t.wait_sec(3.3)
	Engine.time_scale = 1.0
	t.check(range_node.state == 0, "back to idle after the result")
	coins0 = gs.coins
	for i in GameConfig.RANGE_PRACTICE_ROUNDS:
		t.check(range_node.start_round(false) and range_node.round_kind == &"practice", "practice round %d" % (i + 1))
		var pt = range_node.spawn_target(&"front", &"gold", 0.0)
		pt.pop_now()
		pt.register_hit(false)
		range_node.end_round()
		range_node.state = 0
	t.check(gs.coins == coins0, "practice rounds pay nothing")
	t.check(not range_node.start_round(false) and fun.get_range_round_kind() == &"none", "then it's closed until tomorrow")
	var saved: Dictionary = fun.save_data()
	fun.load_data({"range_best": 77, "range_day": 0, "range_rounds_today": 0})
	t.check(fun.range_best == 77 and fun.get_range_round_kind() == &"paid", "range record + rounds load")
	fun.load_data(saved)

	print("  goals")
	var kinds: Array = []
	for g in GoalCatalog.DAY_GOALS + GoalCatalog.NIGHT_GOALS:
		kinds.append(g.kind)
	t.check(["crate", "goblin", "range_score", "build", "village_up", "gun_hit", "gun_ko", "wave", "all_waves"].all(func(k) -> bool: return kinds.has(k)), "new goal kinds in the catalog")
	var by_kind := {}
	for g in GoalCatalog.DAY_GOALS + GoalCatalog.NIGHT_GOALS:
		by_kind[g.kind] = g
	t.check(progress._is_available(by_kind["range_score"], 3) and progress._is_available(by_kind["gun_hit"], 3), "range / gun goals once you have them")
	t.check(not progress._is_available(by_kind["goblin"], 1) and progress._is_available(by_kind["goblin"], GameConfig.GOBLIN_FROM_DAY), "goblin goal only on goblin days")
	progress.paused = false
	progress.goals.clear()
	for k in ["crate", "build", "village_up", "gun_hit", "gun_ko"]:
		progress.goals.append(GoalCatalog.make_goal(by_kind[k], 1, k.begins_with("gun")))
	events.progress_made.emit(&"crate", 1)
	events.building_upgraded.emit("NoSuchSite", 2)
	events.village_level_changed.emit(gs.village_level, true)
	var neighbor = t.get_first_node_in_group("enemy")
	gs.equip_weapon(&"pistol")
	events.gun_fired.emit(&"pistol", player.global_position, red)
	events.player_hit_landed.emit(neighbor, 10, false)
	events.enemy_knocked_out.emit(neighbor, neighbor.global_position, &"neighbor")
	var done := {}
	for g in progress.goals:
		done[g.kind] = g.count
	t.check(progress.goals[0].done and progress.goals[1].done and progress.goals[2].done, "crate / build / Town Hall goals complete")
	t.check(int(done["gun_hit"]) == 1 and int(done["gun_ko"]) == 1, "gun hits and gun KOs are counted")
	progress.paused = true

	print("  medals")
	medals.reset_all()
	events.weapon_purchased.emit(&"pistol")
	t.check(medals.is_unlocked(&"first_gun"), "first gun -> Lock and Load")
	for i in 10:
		events.progress_made.emit(&"crate", 1)
	events.progress_made.emit(&"goblin", 1)
	events.progress_made.emit(&"range_score", 320)
	events.progress_made.emit(&"range_oops", 1)
	events.progress_made.emit(&"gun_ko", 1)
	t.check(medals.is_unlocked(&"crates_10") and medals.is_unlocked(&"goblin_1"), "crates + goblin medals")
	t.check(medals.is_unlocked(&"range_300") and not medals.is_unlocked(&"range_600") and medals.is_unlocked(&"friendly_fire"), "range medals")
	t.check(medals.get_stat("gun_kos") == 1, "gun KOs counted")
	events.wave_cleared.emit(1, 3)
	events.all_waves_cleared.emit(2, 50)
	events.village_level_changed.emit(5, true)
	t.check(medals.is_unlocked(&"all_waves") and medals.get_stat("waves") == 1, "wave medals")
	t.check(medals.is_unlocked(&"village_3") and medals.is_unlocked(&"village_5"), "village level medals")
	for i in 3:
		events.fun_event_ended.emit(&"loot_goblin", false)
	t.check(medals.is_unlocked(&"goblin_escapes"), "secret: Slippery Customers")
	medals._last_player_attack_msec = -100000  # (your gun shot in the goals part above)
	events.gun_fired.emit(&"turret_mg", player.global_position + Vector2(400, 0), red)
	events.enemy_knocked_out.emit(neighbor, neighbor.global_position, &"raider")
	var defense: int = medals.get_stat("defense_kos")
	events.gun_fired.emit(&"pistol", player.global_position, red)
	events.enemy_knocked_out.emit(neighbor, neighbor.global_position, &"raider")
	t.check(defense == 1 and medals.get_stat("defense_kos") == 1, "turret KOs count as defense KOs, yours don't")
	var guns := 0
	for w in WeaponCatalog.all():
		if w.kind == 2:
			guns += 1
	t.check(MedalCatalog.get_target(MedalCatalog.get_medal(&"all_guns")) == guns, "Walking Armory needs every gun")
	medals.reset_all()

	print("  night")
	var gob3 = fun.spawn_goblin(player.global_position + Vector2(320, 0))
	tm.advance_phase()
	await t.wait_frames(2)
	t.check(gob3.is_escaping(), "the goblin leaves at dusk")
	t.check(not range_node.start_round(false) and range_node.get_interact_prompt().contains("dawn"), "the range is closed at night")
	await t.wait_sec(1.2)

	events.fun_event_started.disconnect(on_start)
	events.fun_event_ended.disconnect(on_end)
	events.sfx_cue.disconnect(on_cue)
	events.enemy_knocked_out.disconnect(on_ko)
	events.coin_burst.disconnect(on_burst)
	events.progress_made.disconnect(on_progress)
