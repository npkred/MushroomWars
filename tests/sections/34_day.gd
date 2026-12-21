extends RefCounted
## v0.10 DAY: the fishing pond (solid water with a dock, the cast / bite / timing-bar
## mini-game, payouts, medals stats, night, walking away), forage spots (placed on free
## grass, picked, saved for the day, a new set next dawn, none in the tutorial), the
## derived stats with their perks and upgrades, the new perk effects, and the catalogs:
## a perk for every v0.10 Arcade.modify name, a medal for every v0.10 Medals.bump stat,
## a daily goal for every v0.10 progress kind.
## No class names that use autoloads here (see smoke_test.gd).

## The names of the v0.10 brief's table (docs/swarm/BRIEF_v10.md).
const PERK_STATS: Array[StringName] = [&"can_capacity", &"sprinkler_speed", &"fish_bite_time", &"forage_reward",
	&"chest_capacity", &"trap_damage", &"arrow_capacity", &"quest_reward"]
const MEDAL_STATS: Array[String] = ["rare_flowers", "well_refills", "sprinkler_waters", "fish_caught", "big_fish",
	"forage_found", "furniture_bought", "chest_flowers_stored", "thieves_stopped", "blue_buildings_wrecked",
	"ambushes_won", "new_bosses_beaten", "traps_sprung", "walls_placed", "snail_kos", "arrows_crafted",
	"quests_done", "town_purchases"]
const GOAL_KINDS: Array[String] = ["fish", "forage", "quest", "trap", "defend_field", "wreck_blue"]


func run(t) -> void:
	await t.new_game()
	var gs: Node = t.root.get_node("GameState")
	var tm: Node = t.root.get_node("TimeManager")
	var events: Node = t.root.get_node("Events")
	var medals: Node = t.root.get_node("Medals")
	var arcade: Node = t.root.get_node("Arcade")
	var player = t.get_first_node_in_group("player")
	var day = t.get_first_node_in_group("day_activities")
	var pond = t.get_first_node_in_group("pond")
	var spot = t.get_first_node_in_group("fishing_spot")
	var space: PhysicsDirectSpaceState2D = player.get_world_2d().direct_space_state

	var caught: Array = []
	var phases: Array = []
	var progress_kinds: Array = []
	var bursts := [0]
	var on_caught := func(kind: StringName, coins: int, big: bool, _pos: Vector2) -> void: caught.append([kind, coins, big])
	var on_phase := func(phase: StringName) -> void: phases.append(phase)
	var on_progress := func(kind: StringName, _amount: int) -> void: progress_kinds.append(kind)
	var on_burst := func(_p: Vector2, _amount: int) -> void: bursts[0] += 1
	events.fish_caught.connect(on_caught)
	events.fishing_changed.connect(on_phase)
	events.progress_made.connect(on_progress)
	events.coin_burst.connect(on_burst)

	print("  the pond")
	t.check(day != null and pond != null and spot != null, "the DAY slot holds the pond and its fishing spot")
	t.check(pond.get_parent() == day and day.get_parent().name == "YSort", "the pond lives in Overworld/YSort/DayActivities")
	var center: Vector2 = pond.get_center()
	t.check(GameConfig.WALK_AREA.has_point(center + Vector2(0, 90)) and center.x > 700 and center.x < 1050,
		"the pond sits at (%d, %d), with room to walk south of it" % [center.x, center.y])
	t.check(pond.body.collision_layer == 8 and pond.shape.polygon.size() > 12, "the water has a solid footprint on physics layer 4")
	await t.physics_frame
	t.check(_solid_at(space, center) and _solid_at(space, center + Vector2(-80, 10)) and _solid_at(space, center + Vector2(70, -20)),
		"you can't walk into the water")
	t.check(not _solid_at(space, spot.global_position) and not _solid_at(space, center + Vector2(20, 58)),
		"but the dock is open: you can walk out on it")
	t.check(not _solid_at(space, center + Vector2(0, 80)) and not _solid_at(space, center + Vector2(-150, 30)) and not _solid_at(space, center + Vector2(150, 30)),
		"the pond does not block the way around it")
	var nav := [0]
	var on_nav := func() -> void: nav[0] += 1
	events.nav_changed.connect(on_nav)
	var extra_pond: Node2D = load("res://scenes/day/pond/pond.tscn").instantiate()
	extra_pond.position = Vector2(-5000, -5000)
	day.add_child(extra_pond)
	await t.wait_frames(3)
	t.check(nav[0] >= 1, "a pond tells Nav about its solid water (Events.nav_changed)")
	events.nav_changed.disconnect(on_nav)
	extra_pond.queue_free()
	var wet_props := 0
	for prop in day.get_parent().get_node("Props").get_children():
		if prop is Node2D and prop.visible and ((prop.global_position - center) / pond.CLEAR).length_squared() < 1.0 \
				and prop.find_children("*", "StaticBody2D", true, false).is_empty():
			wet_props += 1
	t.check(wet_props == 0, "no decor props stand in the water")

	print("  fishing")
	var stand: Vector2 = spot.global_position + Vector2(0, 10)
	player.global_position = stand
	for i in 4:
		await t.physics_frame
	t.check(player.global_position.distance_to(stand) < 3.0, "you can stand on the dock")
	t.check(player._current_interactable == spot and spot.get_interact_prompt() == "[E] Cast your line", "on the dock the prompt says: cast your line")
	t.check(spot.can_repeat_interact(), "holding E keeps casting")
	spot.kind_override = &"carp"
	spot.wait_override = 0.5
	spot.zone_start_override = 0.4
	var coins0: int = gs.coins
	var fish0: int = medals.get_stat("fish_caught")
	var big0: int = medals.get_stat("big_fish")
	spot.interact(player)
	t.check(spot.phase == 1 and spot.is_fishing() and phases.has(&"cast") and player.is_busy(), "E casts the line")
	t.check(not spot.can_repeat_interact() and spot.get_interact_priority() < 0, "a line that is out keeps E for itself (no repeat)")
	await t.wait_sec(GameConfig.FISH_CAST_SEC + 0.1)
	t.check(spot.phase == 2 and spot.bobber.visible and spot.get_interact_prompt() == "Wait for a bite...", "the bobber floats: wait for a bite")
	spot.interact(player)
	t.check(spot.phase == 2, "E while waiting does nothing")
	await t.wait_sec(0.6)
	t.check(spot.phase == 3 and spot.kind == &"carp" and phases.has(&"bite"), "a fish bites")
	t.check(spot._meter.visible and spot._meter.get_parent().layer == 3, "the timing bar shows on its own HUD layer (3)")
	t.check(GameConfig.FISH_KINDS.size() >= 5 and is_equal_approx(spot.zone_width, gs.get_fish_zone(&"carp")) and is_equal_approx(spot.zone_start, 0.4),
		"the catch zone is as wide as the fish says")
	var m0: float = spot.marker
	await t.wait_frames(4)
	t.check(spot.marker != m0 and spot.get_interact_prompt() == "[E] Strike!", "the marker sweeps the bar")
	spot.marker = spot.zone_start + spot.zone_width * 0.06
	spot.interact(player)
	var pay: int = gs.get_fish_coins(&"carp")
	t.check(caught.size() == 1 and caught[0] == [&"carp", pay, false] and gs.coins == coins0 + pay, "a strike in the zone lands the fish: +%d coins on the spot" % pay)
	t.check(bursts[0] >= 1 and medals.get_stat("fish_caught") == fish0 + 1 and medals.get_stat("big_fish") == big0, "coin burst, fish_caught counted, not a BIG one")
	t.check(progress_kinds.count(&"fish") == 1 and phases.has(&"catch") and not spot._meter.visible, "the catch counts for the fish goal; the bar is gone")
	t.check(medals.is_unlocked(&"first_fish"), "medal: Gone Fishin'")
	await t.wait_sec(GameConfig.FISH_REEL_SEC + 0.1)
	t.check(spot.phase == 0 and not spot.bobber.visible, "after reeling in you can cast again")
	spot.wait_override = 0.15

	await _hook(t, spot, player)
	spot.marker = spot.zone_start + spot.zone_width * 0.5
	coins0 = gs.coins
	spot.interact(player)
	var big_pay: int = gs.get_fish_coins(&"carp", true)
	t.check(caught.size() == 2 and caught[1] == [&"carp", big_pay, true] and big_pay > pay and gs.coins == coins0 + big_pay,
		"a strike in the gold zone lands a BIG one: +%d coins" % big_pay)
	t.check(medals.get_stat("big_fish") == big0 + 1, "big_fish counted")
	await t.wait_sec(GameConfig.FISH_REEL_SEC + 0.1)

	await _hook(t, spot, player)
	spot.marker = minf(1.0, spot.zone_start + spot.zone_width + 0.1)
	coins0 = gs.coins
	spot.interact(player)
	t.check(caught.size() == 2 and gs.coins == coins0 and phases.has(&"miss") and spot.phase == 4, "a strike outside the zone: it got away")
	await t.wait_sec(GameConfig.FISH_REEL_SEC + 0.1)

	await _hook(t, spot, player)
	spot._t = GameConfig.FISH_METER_SEC - 0.05
	await t.wait_sec(0.2)
	t.check(caught.size() == 2 and spot.phase != 3, "too slow: the fish is gone when the bar runs out")
	await t.wait_sec(GameConfig.FISH_REEL_SEC + 0.1)

	spot.kind_override = &"boot"
	var boots0: int = medals.get_stat("boots_caught")
	await _hook(t, spot, player)
	spot.marker = spot.zone_start + spot.zone_width * 0.5
	spot.interact(player)
	t.check(caught.size() == 3 and caught[2][0] == &"boot" and not caught[2][2] and medals.get_stat("boots_caught") == boots0 + 1
		and medals.get_stat("fish_caught") == fish0 + 2 and progress_kinds.count(&"fish") == 2, "an old boot pays a coin but is no fish")
	t.check(int(gs.get_extra(&"day").get("fish_log", {}).get("carp", 0)) == 2 and medals.get_stat("fish_kinds") >= 1, "the catch log is kept with the save")
	await t.wait_sec(GameConfig.FISH_REEL_SEC + 0.1)
	spot.kind_override = &""
	var kinds := {}
	spot.rng.seed = 11
	for i in 600:
		kinds[spot.roll_kind()] = true
	t.check(kinds.size() == GameConfig.FISH_KINDS.size(), "every kind in the table can bite (%d)" % kinds.size())
	spot.kind_override = &"carp"

	spot.interact(player)
	await t.wait_sec(0.2)
	player.global_position = stand + Vector2(0, GameConfig.FISH_LEASH + 20.0)
	await t.wait_frames(3)
	t.check(spot.phase == 0 and not spot.bobber.visible, "walking away brings the line in")
	player.global_position = spot.global_position + Vector2(0, GameConfig.FISH_REACH + 30.0)
	for i in 3:
		await t.physics_frame
	spot.interact(player)
	t.check(spot.get_interact_prompt() == "" and spot.phase == 0, "you have to stand on the dock to fish")

	print("  numbers")
	t.check(is_equal_approx(gs.get_fish_bite_wait(0.0), GameConfig.FISH_BITE_WAIT_SEC.x) and is_equal_approx(gs.get_fish_bite_wait(1.0), GameConfig.FISH_BITE_WAIT_SEC.y),
		"a bite takes %.1f to %.1f s" % [GameConfig.FISH_BITE_WAIT_SEC.x, GameConfig.FISH_BITE_WAIT_SEC.y])
	var longest: float = GameConfig.FISH_CAST_SEC + GameConfig.FISH_BITE_WAIT_SEC.y + GameConfig.FISH_METER_SEC + GameConfig.FISH_REEL_SEC
	t.check(longest <= 14.0 and GameConfig.FISH_CAST_SEC + GameConfig.FISH_BITE_WAIT_SEC.x + GameConfig.FISH_REEL_SEC >= 4.0, "one catch takes at most %.1f s" % longest)
	t.check(gs.get_fish_coins(&"koi") > gs.get_fish_coins(&"pike") and gs.get_fish_coins(&"pike") > gs.get_fish_coins(&"minnow")
		and gs.get_fish_coins(&"carp", false, 10) > pay, "rarer fish pay more, and catches pay more on later days")
	arcade.add_perk(&"smelly_bait")
	t.check(is_equal_approx(gs.get_fish_bite_wait(1.0), GameConfig.FISH_BITE_WAIT_SEC.y * 0.75), "perk Smelly Bait: bites come 25% sooner (fish_bite_time)")
	var zone0: float = GameConfig.FISH_KINDS[&"carp"].zone
	arcade.add_perk(&"steady_hands")
	t.check(is_equal_approx(gs.get_fish_zone(&"carp"), zone0 * 1.35), "perk Steady Hands: a wider catch zone (fish_zone)")
	var berries0: int = gs.get_forage_reward(&"berries").coins
	arcade.add_perk(&"truffle_nose")
	t.check(gs.get_forage_reward(&"berries").coins > berries0 and gs.get_forage_reward(&"acorns").wood == roundi(GameConfig.FORAGE_KINDS[&"acorns"].wood * 1.3),
		"perk Truffle Nose: forage spots give more (forage_reward)")
	arcade.perks.clear()
	arcade._rebuild_mods()
	gs.upgrade_levels[&"day_fishing_rod"] = 2
	gs.upgrade_levels[&"day_basket"] = 2
	t.check(gs.get_fish_coins(&"koi") == roundi(GameConfig.FISH_KINDS[&"koi"].coins * 1.2) and is_equal_approx(gs.get_fish_bite_wait(0.0), GameConfig.FISH_BITE_WAIT_SEC.x * 0.8),
		"upgrade Lucky Rod: sooner bites, better pay")
	t.check(gs.get_forage_reward(&"herbs").heal == roundi(GameConfig.FORAGE_KINDS[&"herbs"].heal * 1.5), "upgrade Forage Basket: bigger picks")
	gs.upgrade_levels.erase(&"day_fishing_rod")
	gs.upgrade_levels.erase(&"day_basket")

	print("  foraging")
	t.check(day.get_forage_spots().is_empty() and not day.forage_on(), "no forage spots in scripted runs (Arcade paused)")
	day.forage_enabled_override = 1
	day.forage_seed_override = 5
	var rolled := [0]
	var on_rolled := func(count: int) -> void: rolled[0] = count
	events.forage_rolled.connect(on_rolled)
	var n: int = await day.roll_forage()
	var spots: Array = day.get_forage_spots()
	t.check(n >= GameConfig.FORAGE_SPOTS_PER_DAY.x and n <= GameConfig.FORAGE_SPOTS_PER_DAY.y and spots.size() == n and rolled[0] == n,
		"at dawn %d forage spots appear" % n)
	var terrain = load("res://scenes/world/atmosphere/terrain.gd")
	var places_ok := true
	var truffles := 0
	var positions: Array = []
	for s in spots:
		var p: Vector2 = s.global_position
		positions.append(p)
		if not GameConfig.FORAGE_AREA.has_point(p) or not terrain.is_open_grass(p) or _solid_at(space, p) \
				or not GameConfig.FORAGE_KINDS.has(s.kind) or s.sprite.texture == null:
			places_ok = false
		if s.kind == &"truffle":
			truffles += 1
		for other in spots:
			if other != s and other.global_position.distance_to(p) < GameConfig.FORAGE_MIN_SPACING:
				places_ok = false
	t.check(places_ok and truffles <= GameConfig.FORAGE_MAX_TRUFFLES, "on free open grass, apart from each other, never in the pond")
	var saved: Dictionary = gs.get_extra(&"day")
	t.check(int(saved.get("forage_day", -1)) == gs.day_number and saved.forage.size() == n, "today's spots are saved (extras: day)")
	await day.roll_forage()
	var same := true
	for s in day.get_forage_spots():
		if not positions.has(s.global_position):
			same = false
	t.check(same and day.get_forage_spots().size() == n, "the same seed places the same spots")

	var pick = day.get_forage_spots()[0]
	var pick_kind: StringName = pick.kind
	var pick_index: int = pick.get_meta(&"forage_index")
	var reward: Dictionary = gs.get_forage_reward(pick_kind)
	coins0 = gs.coins
	var wood0: int = gs.wood
	var found0: int = medals.get_stat("forage_found")
	var forage_events: Array = []
	var on_forage := func(kind: StringName, _pos: Vector2, by: Node) -> void: forage_events.append([kind, by])
	events.forage_picked.connect(on_forage)
	player.global_position = pick.global_position + Vector2(0, 14)
	for i in 4:
		await t.physics_frame
	t.check(player._current_interactable == pick and pick.get_interact_prompt().begins_with("[E] "), "next to a spot the prompt offers to pick it")
	pick.interact(player)
	t.check(gs.coins == coins0 + int(reward.coins) and gs.wood == wood0 + int(reward.wood), "E picks it: +%d coins, +%d wood" % [reward.coins, reward.wood])
	t.check(medals.get_stat("forage_found") == found0 + 1 and progress_kinds.has(&"forage") and forage_events == [[pick_kind, player]],
		"forage_found counted, the forage goal and Events.forage_picked report it")
	await t.wait_frames(2)
	t.check(day.get_forage_spots().size() == n - 1 and not is_instance_valid(pick) and saved.forage[pick_index][3] == true,
		"the picked spot is gone (and marked picked in the save)")
	var herbs = day.FORAGE_SPOT.new()
	herbs.setup(&"herbs")
	herbs.position = day.to_local(player.global_position + Vector2(30, 0))
	day.add_child(herbs)
	player.health.take_damage(40)
	var hp0: int = player.health.current_health
	herbs.interact(player)
	t.check(player.health.current_health == hp0 + int(gs.get_forage_reward(&"herbs").heal), "herbs heal a little")
	var truffle = day.FORAGE_SPOT.new()
	truffle.setup(&"truffle")
	day.add_child(truffle)
	var tr0: int = medals.get_stat("truffles_found")
	coins0 = gs.coins
	truffle.interact(player)
	t.check(gs.coins - coins0 == int(gs.get_forage_reward(&"truffle").coins) and gs.coins - coins0 >= 20 and medals.get_stat("truffles_found") == tr0 + 1,
		"the rare truffle pays big")
	player.health.heal_full()
	await t.wait_frames(2)

	# A loaded game: the list comes back from JSON (floats), picked spots stay gone.
	gs.extras["day"] = JSON.parse_string(JSON.stringify(gs.extras["day"]))
	await day.sync_forage()
	t.check(day.get_forage_spots().size() == n - 1, "loading the save brings back today's unpicked spots")
	gs.day_number += 1
	day.forage_seed_override = 6
	await day.sync_forage()
	t.check(int(gs.get_extra(&"day").forage_day) == gs.day_number and day.get_forage_spots().size() >= GameConfig.FORAGE_SPOTS_PER_DAY.x,
		"the next dawn brings a new set")
	gs.day_number -= 1

	print("  tutorial and night")
	var tutorial = t.current_scene.get_node("Tutorial")
	tutorial.force_step(&"free")  # the guided first day is on (emits hud_reveal_started)
	await t.wait_frames(2)
	player.global_position = stand
	for i in 3:
		await t.physics_frame
	spot.interact(player)
	t.check(day.get_forage_spots().is_empty() and not day.forage_on() and spot.get_interact_prompt() == "" and spot.phase == 0,
		"while the tutorial runs: no forage spots, no fishing")
	tutorial._stop(false)  # emits tutorial_finished
	for i in 3:
		await t.physics_frame
	await t.wait_frames(1)
	t.check(not day.get_forage_spots().is_empty() and spot.get_interact_prompt() == "[E] Cast your line", "they come when the tutorial ends")
	spot.interact(player)
	await t.wait_sec(0.2)
	tm.advance_phase()
	await t.wait_frames(3)
	t.check(spot.phase == 0, "nightfall brings the line in")
	spot.interact(player)
	t.check(spot.phase == 0 and spot.get_interact_prompt() == "The fish don't bite at night" and not spot.can_repeat_interact(), "at night the fish don't bite")
	t.check(not day.get_forage_spots().is_empty(), "forage spots stay through the night")

	print("  perk effects")
	arcade.paused = false
	player.health.take_damage(50)
	hp0 = player.health.current_health
	arcade.add_perk(&"fish_fry")
	events.fish_caught.emit(&"carp", 9, false, player.global_position)
	t.check(player.health.current_health == hp0 + GameConfig.FISH_FRY_HEAL, "Fish Fry: a fish heals you")
	events.fish_caught.emit(&"boot", 1, false, player.global_position)
	t.check(player.health.current_health == hp0 + GameConfig.FISH_FRY_HEAL, "Fish Fry: a boot does not")
	arcade.add_perk(&"golden_hook")
	coins0 = gs.coins
	events.fish_caught.emit(&"carp", 10, true, player.global_position)
	events.fish_caught.emit(&"carp", 10, false, player.global_position)
	t.check(gs.coins == coins0 + roundi(10 * GameConfig.GOLDEN_HOOK_BONUS), "Golden Hook: BIG catches pay more")
	arcade.add_perk(&"pack_rat")
	wood0 = gs.wood
	events.forage_picked.emit(&"berries", player.global_position, player)
	t.check(gs.wood == wood0 + GameConfig.PACK_RAT_WOOD, "Pack Rat: forage spots also give wood")
	arcade.paused = true
	arcade.perks.clear()
	arcade._rebuild_mods()
	player.health.heal_full()

	print("  catalogs")
	var perk_catalog = load("res://data/perks/perk_catalog.gd")
	var perk_stats := {}
	for perk in perk_catalog.all():
		for stat in perk.get("mods", {}):
			perk_stats[stat] = true
	var missing: Array = PERK_STATS.filter(func(s: StringName) -> bool: return not perk_stats.has(s))
	t.check(missing.is_empty(), "a perk for every v0.10 Arcade.modify name %s" % [missing])
	var medal_stats := {}
	for medal in MedalCatalog.all():
		medal_stats[String(medal.get("stat", ""))] = true
	var no_medal: Array = MEDAL_STATS.filter(func(s: String) -> bool: return not medal_stats.has(s))
	t.check(no_medal.is_empty(), "a medal for every v0.10 Medals.bump stat %s" % [no_medal])
	t.check(MedalCatalog.get_target(MedalCatalog.get_medal(&"fish_kinds")) == 5, "Pond Professor wants every kind of fish (5)")
	var goal_kinds := {}
	var goals_ok := true
	for g in GoalCatalog.DAY_GOALS + GoalCatalog.NIGHT_GOALS:
		goal_kinds[String(g.kind)] = true
		if GOAL_KINDS.has(String(g.kind)):
			var made: Dictionary = GoalCatalog.make_goal(g, 4)
			if int(made.target) < 1 or int(made.reward) < 1 or String(made.text).contains("%"):
				goals_ok = false
	var no_goal: Array = GOAL_KINDS.filter(func(k: String) -> bool: return not goal_kinds.has(k))
	t.check(no_goal.is_empty() and goals_ok, "a daily goal for every v0.10 progress kind %s" % [no_goal])
	var progress: Node = t.root.get_node("Progress")
	progress.paused = false
	progress.goals.clear()
	for g in GoalCatalog.DAY_GOALS + GoalCatalog.NIGHT_GOALS:
		if GOAL_KINDS.has(String(g.kind)):
			progress.goals.append(GoalCatalog.make_goal(g, 9))
	for k in GOAL_KINDS:
		events.progress_made.emit(StringName(k), 1)
	t.check(progress.goals.size() == GOAL_KINDS.size() and progress.goals.all(func(g: Dictionary) -> bool: return int(g.count) >= 1),
		"Progress counts every one of them")
	progress.goals.clear()
	progress.paused = true
	t.check(UpgradeCatalog.get_by_id(&"day_fishing_rod") != null and UpgradeCatalog.get_by_id(&"day_basket") != null, "the rod and the basket are in the shop's catalog")

	events.fish_caught.disconnect(on_caught)
	events.fishing_changed.disconnect(on_phase)
	events.progress_made.disconnect(on_progress)
	events.coin_burst.disconnect(on_burst)
	events.forage_rolled.disconnect(on_rolled)
	events.forage_picked.disconnect(on_forage)
	day.forage_enabled_override = -1
	day.forage_seed_override = -1
	# This section ends a few frames after nightfall, when NightGlow.canvas_tint() has just
	# looked up the night tint; it does not look again for 30 frames, also not in a new
	# scene. Let that pass, or the next section (40_vs: split screen tint) starts with WHITE.
	await t.wait_frames(40)


## Casts and waits until the fish (the pinned kind) is on the line.
func _hook(t, spot, player) -> void:
	spot.interact(player)
	await t.wait_sec(GameConfig.FISH_CAST_SEC + spot.wait_override + 0.2)


func _solid_at(space: PhysicsDirectSpaceState2D, pos: Vector2) -> bool:
	var query := PhysicsPointQueryParameters2D.new()
	query.position = pos
	query.collision_mask = 8
	return not space.intersect_point(query, 1).is_empty()
