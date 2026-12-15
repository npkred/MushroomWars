extends RefCounted
## v0.12 WILD: the east meadow's rocks / veins / reeds (hold E, loot in the bag, the pickaxe,
## respawn after days, solid until mined), the items, the creatures (hittable by day, the
## puffmoth flees, the beetle charges after a tell, the slug eats a plant, the stalker bites,
## KO drops + signals + medals), the mine (entrance, floors, stairs by clearing or by the
## hidden rock, the cart, the guardian's hoard, the day's state), the ruins (dig spots, the
## three relics over a run) and the save round trip. Creatures stay off in scripted runs.
## No class names that use autoloads here (see smoke_test.gd).

const ITEM_IDS: Array[StringName] = [&"stone", &"ore", &"crystal", &"fiber", &"bug_shell"]


func run(t) -> void:
	print("v0.12 wild: mining, creatures, the mine, the ruins")
	await t.new_game()
	var gs: Node = t.root.get_node("GameState")
	var tm: Node = t.root.get_node("TimeManager")
	var events: Node = t.root.get_node("Events")
	var medals: Node = t.root.get_node("Medals")
	var nav: Node = t.root.get_node("Nav")
	var player = t.get_first_node_in_group("player")
	var wild = t.get_first_node_in_group("wild_area")
	var space: PhysicsDirectSpaceState2D = player.get_world_2d().direct_space_state
	var node_script: Script = load("res://scenes/wild/wild_node.gd")
	var creature_script: Script = load("res://scenes/wild/wild_creature.gd")
	var item_catalog: Script = load("res://data/items/item_catalog.gd")

	var progress: Dictionary = {}
	var on_progress := func(kind: StringName, n: int) -> void: progress[kind] = int(progress.get(kind, 0)) + n
	events.progress_made.connect(on_progress)
	var kos: Array = []
	var on_ko := func(_e: Node, _p: Vector2, kind: StringName) -> void: kos.append(kind)
	events.enemy_knocked_out.connect(on_ko)
	var relics: Array = []
	var on_relic := func(id: StringName, _p: Vector2) -> void: relics.append(id)
	events.relic_found.connect(on_relic)
	var floors: Array = []
	var on_floor := func(n: int, deepest: bool) -> void: floors.append([n, deepest])
	events.mine_floor_entered.connect(on_floor)

	print("  the slot, the items")
	t.check(wild != null and wild.get_parent().name == "YSort" and wild.name == "Wild", "the WILD slot runs its script")
	t.check(not gs.extras.has("wild") and gs.peek_wild().is_empty() and gs.get_mine_deepest() == 0,
		"a new game has no wild state (reading does not create it)")
	for id in ITEM_IDS:
		var item: Dictionary = item_catalog.get_item(id)
		t.check(item.get("kind") == &"material" and int(item.get("price", 0)) > 0 and ResourceLoader.exists(String(item.get("icon", ""))),
			"item %s is a material with a price and an icon" % id)
	for id in [&"relic_idol", &"relic_tablet", &"relic_mask", &"relic_crown"]:
		t.check(item_catalog.has_item(id) and ResourceLoader.exists(String(item_catalog.get_item(id).get("icon", ""))), "relic %s is an item" % id)
	t.check(wild.count_creatures(&"puff") == 0 and wild.creatures.is_empty() and not wild.is_live(),
		"no creatures roam in a scripted run")

	print("  rocks, veins, reeds")
	t.check(wild.nodes.size() == GameConfig.WILD_MEADOW_NODES.size() and wild.nodes.size() >= 14, "the meadow has %d things to mine or cut" % wild.nodes.size())
	var east := Rect2(300, 960, 1600, 530)
	var all_east: bool = true
	for node in wild.nodes:
		all_east = all_east and east.has_point(node.global_position) and GameConfig.WALK_AREA.has_point(node.global_position)
	t.check(all_east, "all of them stand in the east meadow, inside the walk area")
	var rock = wild.get_node_of_kind(&"stone")
	var vein = wild.get_node_of_kind(&"ore")
	var reeds = wild.get_node_of_kind(&"fiber")
	var crystal = wild.get_node_of_kind(&"crystal")
	t.check(rock != null and vein != null and reeds != null and crystal != null, "rock, ore vein, crystal and reeds are there")
	await t.wait_frames(3)
	await t.physics_frame
	await t.physics_frame
	await t.physics_frame
	t.check(_solid_at(space, rock.global_position + Vector2(0, -4)) and not nav.is_walkable(rock.global_position + Vector2(0, -4)),
		"a rock is solid and off the nav grid")
	t.check(not _solid_at(space, reeds.global_position), "reeds are not solid")
	t.check(nav.is_walkable(rock.global_position + Vector2(0, 40)), "you can stand in front of the rock")
	node_script.set("roll_override", 0.99)
	t.check(gs.get_mine_swings(&"stone") == 4 and gs.get_mine_swings(&"ore") == 6 and gs.get_mine_swings(&"fiber") == 2,
		"swings by kind with bare hands (4 / 6 / 2)")
	t.check(tm.is_day() and rock.get_interact_prompt().contains("0/4") and rock.can_repeat_interact(), "by day the prompt counts the swings; hold E repeats")
	player.global_position = rock.global_position + Vector2(0, 30)
	var rocks_before: int = medals.get_stat("rocks_mined")
	for i in 3:
		rock.interact(player)
	t.check(not rock.mined and rock.swings == 3 and gs.get_item_count(&"stone") == 0 and player.is_busy(), "three swings: not yet (the player is busy swinging)")
	rock.interact(player)
	t.check(rock.mined and gs.get_item_count(&"stone") == 3 and gs.get_item_count(&"ore") == 0,
		"the fourth swing breaks it: 3 stone in the bag (top of the range, no lucky ore at roll 0.99)")
	t.check(medals.get_stat("rocks_mined") == rocks_before + 1 and int(progress.get(&"mine", 0)) == 1, "Medals rocks_mined and progress `mine`")
	t.check(rock.get_interact_prompt() == "" and not rock.sprite.visible and rock.rubble.visible, "a mined rock is rubble with no prompt")
	t.check(int(gs.peek_wild().get("nodes", {}).get(String(rock.name), -1)) == gs.day_number, "its day is saved under its node name")
	await t.physics_frame
	await t.physics_frame
	await t.physics_frame
	await t.physics_frame
	t.check(not _solid_at(space, rock.global_position + Vector2(0, -4)) and nav.is_walkable(rock.global_position + Vector2(0, -4)),
		"the rubble is not solid: the nav grid opened")
	node_script.set("roll_override", 0.0)
	for i in 6:
		vein.swing(player)
	t.check(vein.mined and gs.get_item_count(&"ore") == 1 and gs.get_item_count(&"stone") == 4 and gs.get_item_count(&"crystal") == 1,
		"an ore vein at roll 0: 1 ore, the sure stone and the lucky crystal")
	reeds.swing(player)
	reeds.swing(player)
	t.check(reeds.mined and gs.get_item_count(&"fiber") == 2 and medals.get_stat("rocks_mined") == rocks_before + 2,
		"two cuts: fiber (reeds are no rock for the medal)")
	gs.upgrade_levels[&"wild_pickaxe"] = 3
	t.check(gs.get_mine_swings(&"stone") == 2 and gs.get_mine_swings(&"crystal") == 4 and gs.get_mine_yield(&"stone", 0.0) == 3
		and gs.get_mine_yield(&"fiber", 0.0) == 2, "the pickaxe at level 3: half the swings, +1 from rocks (not reeds)")
	var pick = UpgradeCatalog.get_by_id(&"wild_pickaxe")
	t.check(pick != null and pick.max_level == 3 and pick.icon != null, "the Pickaxe is in the shop's catalog")
	gs.upgrade_levels.erase(&"wild_pickaxe")

	print("  respawn and save")
	var saved: Dictionary = JSON.parse_string(JSON.stringify(gs.to_save_dict()))
	gs.reset()
	wild.sync_nodes()
	t.check(not rock.mined and not vein.mined and not gs.extras.has("wild"), "a new game: everything stands again")
	gs.from_save_dict(saved)
	events.game_loaded.emit()
	t.check(rock.mined and vein.mined and reeds.mined and not crystal.mined and gs.get_item_count(&"ore") == 1,
		"mined nodes and the bag survive a save (through JSON)")
	gs.day_number += 1
	events.day_started.emit(gs.day_number)
	t.check(not reeds.mined and rock.mined and vein.mined, "next dawn: the reeds are back, the rock (2 days) and the vein (3) are not")
	gs.day_number += 1
	events.day_started.emit(gs.day_number)
	t.check(not rock.mined and vein.mined, "the rock is back after two days")
	gs.day_number += 1
	events.day_started.emit(gs.day_number)
	t.check(not vein.mined and gs.peek_wild().get("nodes", {}).is_empty(), "the vein after three; nothing is left in the saved list")
	gs.day_number = 1

	print("  creatures")
	var spot := Vector2(1000, 1300)
	player.global_position = spot + Vector2(-400, 0)
	var puff = wild.spawn_creature(&"puff", spot)
	t.check(puff.is_in_group("wild_creature") and puff.is_in_group("any_time_target") and puff.health.max_health == gs.get_creature_hp(&"puff"),
		"a puffmoth: groups wild_creature + any_time_target, hit points from GameState")
	t.check(Combat.can_hit(puff, player) and Combat.can_hit_now(puff, player) and tm.is_day(), "creatures can be hit by day")
	player.global_position = spot + Vector2(-60, 0)
	for i in 20:
		await t.physics_frame
	t.check(puff.global_position.x > spot.x + 20.0, "the puffmoth runs away from you")
	var beaten_before: int = medals.get_stat("creatures_beaten")
	var coins_before: int = gs.coins
	var fiber_before: int = gs.get_item_count(&"fiber")
	var gone := [0]
	puff.gone.connect(func(_c: Node, _p: Vector2) -> void: gone[0] += 1)
	node_script.set("roll_override", 0.5)
	t.check(Combat.try_hit(puff, 999, player), "Combat.try_hit works on it in daylight")
	t.check(kos == [&"creature"] and gone[0] == 1 and medals.get_stat("creatures_beaten") == beaten_before + 1
		and int(progress.get(&"creature", 0)) == 1, "a KO: enemy_knocked_out(creature), `gone`, the medal stat, progress `creature`")
	t.check(gs.get_item_count(&"fiber") == fiber_before + 2 and gs.coins == coins_before + gs.get_creature_ko_reward(&"puff"),
		"it drops fiber into the bag and pays coins")
	await t.wait_frames(2)
	t.check(wild.count_creatures(&"puff") == 0 and not is_instance_valid(puff), "and it is gone")

	var beetle = wild.spawn_creature(&"beetle", spot)
	player.global_position = spot + Vector2(-110, 0)
	player.health.heal_full()
	var hp_before: int = player.health.current_health
	var saw_windup: bool = false
	for i in 140:
		await t.physics_frame
		saw_windup = saw_windup or beetle.state == creature_script.State.WINDUP
		player.global_position = spot + Vector2(-110, 0)
		if player.health.current_health < hp_before:
			break
	t.check(saw_windup, "the beetle winds up first (a tell)")
	t.check(player.health.current_health == hp_before - gs.get_creature_damage(&"beetle"), "then its charge hurts (%d)" % gs.get_creature_damage(&"beetle"))
	player.global_position = spot + Vector2(-600, 200)
	for i in 80:
		await t.physics_frame
	t.check(beetle.state == creature_script.State.REST or beetle.state == creature_script.State.WANDER, "after the charge it rests")
	var shell_before: int = gs.get_item_count(&"bug_shell")
	beetle.take_damage(9999, player)
	t.check(gs.get_item_count(&"bug_shell") == shell_before + 1, "a beaten beetle leaves a bug shell")
	player.health.heal_full()

	var plot = t.root.get_node("Main/Overworld/Ground/RedFarmPlot")
	var crop = plot.spots[0]
	crop.plant()
	var slug = wild.spawn_creature(&"slug", crop.global_position + Vector2(40, 30))
	player.global_position = crop.global_position + Vector2(-500, 0)
	var eaten := false
	for i in 400:
		await t.physics_frame
		if crop.stage == 0:
			eaten = true
			break
	t.check(eaten, "a slug crawls to a plant and eats it")
	t.check(gs.get_creature_damage(&"slug") == 0 and gs.get_creature_damage(&"puff") == 0, "slugs and puffmoths never hurt you")
	slug.vanish()
	await t.wait_frames(2)

	tm.advance_phase()
	await t.wait_frames(2)
	t.check(tm.is_night() and wild.creatures.is_empty(), "night in a scripted run: still no creatures")
	var stalker = wild.spawn_creature(&"stalker", spot)
	player.global_position = spot + Vector2(-30, 0)
	player.health.heal_full()
	hp_before = player.health.current_health
	for i in 90:
		await t.physics_frame
		player.global_position = spot + Vector2(-30, 0)
		if player.health.current_health < hp_before:
			break
	t.check(player.health.current_health == hp_before - gs.get_creature_damage(&"stalker") and gs.get_creature_damage(&"stalker") > gs.get_creature_damage(&"beetle"),
		"the night stalker bites, harder than a beetle")
	t.check(gs.get_creature_hp(&"stalker", 4) > gs.get_creature_hp(&"stalker", 1) and gs.get_creature_hp(&"stalker", 1) == gs.get_creature_hp(&"stalker"),
		"creatures are tougher on deeper mine floors")
	stalker.vanish(true)
	wild.enabled_override = true
	gs.day_number = 3
	events.night_started.emit(3)
	t.check(wild.count_creatures(&"stalker") == gs.get_creature_count(GameConfig.WILD_NIGHT_STALKERS) and wild.count_creatures(&"stalker") >= 1,
		"with the override on, dusk brings night stalkers")
	events.day_started.emit(3)
	t.check(wild.count_creatures(&"stalker") == 0 and wild.count_creatures(&"puff") == gs.get_creature_count(GameConfig.WILD_DAY_PUFFS)
		and wild.count_creatures(&"beetle") >= 1, "dawn: the stalkers leave, puffmoths and beetles roam")
	var in_meadow: bool = true
	for c in wild.creatures:
		in_meadow = in_meadow and GameConfig.WILD_MEADOW_RECT.grow(4.0).has_point(c.global_position)
	t.check(in_meadow, "they spawn inside the east meadow")
	wild.enabled_override = null
	wild.clear_creatures()
	tm.advance_phase()
	await t.wait_frames(3)
	gs.day_number = 1
	t.check(tm.is_day() and wild.creatures.is_empty(), "back to a quiet scripted day")
	player.health.heal_full()

	print("  the mine")
	var mine = wild.mine
	var entrance = wild.entrance
	t.check(mine != null and mine.is_in_group("mine_room") and mine.global_position == GameConfig.WILD_MINE_ORIGIN
		and mine.get_bounds().size == GameConfig.WILD_MINE_ROOM_SIZE, "the mine is a room at x 8000")
	t.check(entrance.global_position == GameConfig.WILD_MINE_ENTRANCE_POS and entrance.get_interact_prompt().contains("Enter the mine")
		and nav.is_walkable(GameConfig.WILD_MINE_OUTSIDE_POS), "the entrance stands at the east clearing, free in front")
	var depth_before: int = medals.get_stat("mine_depth")
	var explore_before := int(progress.get(&"explore", 0))
	player.global_position = GameConfig.WILD_MINE_OUTSIDE_POS
	entrance.interact(player)
	await t.wait_sec(GameConfig.DOOR_FADE_SEC * 2.0 + 0.2)
	t.check(player.current_interior == mine and mine.is_player_inside() and mine.floor_number == 1
		and mine.get_walk_rect().has_point(player.global_position), "E at the entrance: you stand on floor 1")
	t.check(floors == [[1, true]] and gs.get_mine_deepest() == 1 and medals.get_stat("mine_depth") == depth_before + 1
		and int(progress.get(&"explore", 0)) == explore_before + 1, "a new depth: mine_floor_entered, deepest saved, medal stat, progress `explore`")
	var def1: Dictionary = GameConfig.WILD_MINE_FLOORS[0]
	t.check(mine.rocks.size() == 7 and mine.get_alive_count() == int(def1.creatures[&"beetle"]) and not mine.stairs.visible and not mine.cart.visible,
		"floor 1: 7 rocks, a beetle, no stairs yet, no cart yet")
	var inside: bool = true
	for r in mine.rocks:
		inside = inside and mine.get_walk_rect().has_point(r.global_position)
	t.check(inside, "the rocks stand inside the room's walk area")
	var layout: Array = []
	for r in mine.rocks:
		layout.append([r.kind, r.position])
	# The hidden stairs rock.
	var hider = null
	var other = null
	for r in mine.rocks:
		if r.hides_stairs:
			hider = r
		elif other == null:
			other = r
	t.check(hider != null, "one rock hides the stairs")
	node_script.set("roll_override", 0.99)
	for i in 8:
		other.swing(player)
	t.check(other.mined and not mine.stairs.visible, "mining another rock shows nothing")
	for i in 8:
		hider.swing(player)
	t.check(hider.mined and mine.stairs.visible and mine.stairs.get_interact_prompt().contains("2"), "mining the right one uncovers the stairs to floor 2")
	mine.go_to_floor(1)
	var same: bool = mine.rocks.size() == layout.size()
	for i in mini(layout.size(), mine.rocks.size()):
		same = same and mine.rocks[i].kind == layout[i][0] and mine.rocks[i].position == layout[i][1]
	t.check(same, "coming back the same day: the same floor")
	var mined_count: int = 0
	for r in mine.rocks:
		mined_count += 1 if r.mined else 0
	t.check(mined_count == 2 and mine.stairs.visible and mine.get_alive_count() == 1, "the two mined rocks stay mined, the stairs stay open")
	mine.stairs.interact(player)
	await t.wait_sec(GameConfig.DOOR_FADE_SEC * 2.0 + 0.2)
	t.check(mine.floor_number == 2 and gs.get_mine_deepest() == 2 and player.current_interior == mine and not mine.stairs.visible,
		"the stairs: floor 2, a new record")
	# Clearing a floor.
	var first := true
	for c in mine.creatures.duplicate():
		c.take_damage(99999, player)
		if first:
			t.check(not mine.stairs.visible, "one beetle left: no stairs")
			first = false
	t.check(mine.get_alive_count() == 0 and mine.stairs.visible and mine.is_floor_cleared(), "the floor is clear: the stairs appear")
	mine.go_to_floor(2)
	t.check(mine.get_alive_count() == 0 and mine.stairs.visible, "a cleared floor stays empty for the day")
	mine.go_to_floor(1)
	t.check(mine.cart.visible and mine.cart.get_interact_prompt().contains("2"), "floor 1 now has the cart to floor 2")
	mine.cart.interact(player)
	await t.wait_sec(GameConfig.DOOR_FADE_SEC * 2.0 + 0.2)
	t.check(mine.floor_number == 2, "the cart rides to the deepest floor")
	# The guardian.
	mine.go_to_floor(5)
	t.check(mine.floor_number == 5 and gs.get_mine_deepest() == 5 and floors[-1] == [5, true], "floor 5 is the last")
	var guardian = mine.creatures[0] if mine.creatures.size() == 1 else null
	t.check(guardian != null and guardian.kind == &"guardian" and guardian.health.max_health == gs.get_creature_hp(&"guardian", 5)
		and guardian.health.max_health > 400, "the Crystal Guardian waits there (%d HP)" % (guardian.health.max_health if guardian else 0))
	var crystals_before: int = gs.get_item_count(&"crystal")
	var relic_stat: int = medals.get_stat("relics_found")
	player.global_position = guardian.global_position + Vector2(-60, 0)
	player.health.heal_full()
	hp_before = player.health.current_health
	var saw_slam: bool = false
	for i in 120:
		await t.physics_frame
		saw_slam = saw_slam or guardian.state == creature_script.State.SLAM
		if player.health.current_health < hp_before:
			break
	t.check(saw_slam and player.health.current_health < hp_before, "his slam has a tell and hurts")
	player.health.heal_full()
	guardian.take_damage(99999, player)
	t.check(gs.get_item_count(&"crystal") == crystals_before + 5 and gs.get_item_count(&"relic_crown") == 1
		and medals.get_stat("relics_found") == relic_stat + 1 and relics == [&"relic_crown"] and mine.is_guardian_beaten(),
		"beaten: a hoard of 5 crystals and the Crystal Crown")
	t.check(not mine.stairs.visible, "no stairs below floor 5")
	gs.day_number += 1
	mine.go_to_floor(5)
	t.check(mine.get_alive_count() == 2 and mine.creatures[0].kind == &"stalker" and gs.get_item_count(&"relic_crown") == 1,
		"the next day the guardian does not come back (stalkers live there now)")
	mine.go_to_floor(1)
	mined_count = 0
	for r in mine.rocks:
		mined_count += 1 if r.mined else 0
	t.check(mined_count == 0 and mine.get_alive_count() == 1 and not mine.stairs.visible and mine.cart.visible,
		"a new day: floor 1 is whole again, the cart remembers the depth")
	gs.day_number -= 1
	mine.ladder.interact(player)
	await t.wait_sec(GameConfig.DOOR_FADE_SEC * 2.0 + 0.2)
	t.check(player.current_interior == null and player.global_position.distance_to(GameConfig.WILD_MINE_OUTSIDE_POS) < 40.0,
		"the ladder brings you back out by the entrance")
	saved = JSON.parse_string(JSON.stringify(gs.to_save_dict()))
	gs.reset()
	t.check(gs.get_mine_deepest() == 0 and not mine.is_guardian_beaten(), "a new game forgets the mine")
	gs.from_save_dict(saved)
	events.game_loaded.emit()
	t.check(gs.get_mine_deepest() == 5 and mine.is_guardian_beaten() and mine.is_floor_cleared(2), "depth, the guardian and today's cleared floors survive a save")

	print("  the ruins")
	var ruins = wild.ruins
	t.check(ruins != null and ruins.global_position == GameConfig.WILD_RUINS_POS and ruins.spots.size() == GameConfig.WILD_DIG_SPOTS_PER_DAY,
		"the ruins hold %d dig spots today" % GameConfig.WILD_DIG_SPOTS_PER_DAY)
	t.check(gs.day_number == 1 and ruins.get_relic_index() == -1, "day 1: no relic yet")
	var dig = ruins.spots[0]
	var stuff_before := _stuff(gs)
	explore_before = int(progress.get(&"explore", 0))
	player.global_position = dig.global_position + Vector2(0, 20)
	dig.interact(player)
	dig.interact(player)
	t.check(not dig.dug and dig.get_interact_prompt().contains("2/3"), "two digs: not yet")
	dig.interact(player)
	t.check(dig.dug and dig.get_interact_prompt() == "" and _stuff(gs) > stuff_before and int(progress.get(&"explore", 0)) == explore_before + 1,
		"the third opens it: a small find, progress `explore`")
	ruins.refresh()
	var still_dug: bool = false
	for s in ruins.spots:
		still_dug = still_dug or (s.index == dig.index and s.dug)
	t.check(still_dug, "a dug spot stays a hole for the day (also after a load)")
	var found_days: Array = []
	relic_stat = medals.get_stat("relics_found")
	relics.clear()
	var first_layout: Array = ruins.get_today_indices()
	var moved: bool = false
	for day in range(2, 13):
		gs.day_number = day
		events.day_started.emit(day)
		moved = moved or ruins.get_today_indices() != first_layout
		var want: int = ruins.get_relic_index()
		for s in ruins.spots:
			if s.index == want:
				for i in GameConfig.WILD_DIG_SWINGS:
					s.dig()
				found_days.append(day)
	t.check(moved, "the dig spots move from day to day")
	t.check(found_days == GameConfig.WILD_RUINS_RELIC_DAYS and relics == GameConfig.WILD_RUINS_RELICS
		and medals.get_stat("relics_found") == relic_stat + 3, "three relics over a run, on days %s" % str(found_days))
	t.check(gs.get_item_count(&"relic_idol") == 1 and gs.get_item_count(&"relic_tablet") == 1 and gs.get_item_count(&"relic_mask") == 1
		and ruins.get_relics_found() == 3 and ruins.get_relic_index() == -1, "all three are in the bag; the ruins have no more")
	gs.day_number = 1

	print("  the tutorial keeps the mine shut")
	var fake := Node.new()
	fake.set_script(_fake_tutorial_script())
	var real_tutorial = t.get_first_node_in_group("tutorial")
	if real_tutorial != null:
		real_tutorial.remove_from_group("tutorial")
	fake.add_to_group("tutorial")
	t.root.add_child(fake)
	t.check(wild.get_mine_problem() != "" and not entrance.get_interact_prompt().contains("Enter"), "while the tutorial runs the mine is closed")
	wild.enabled_override = true
	events.day_started.emit(1)
	t.check(wild.creatures.is_empty(), "and no creatures come on the guided day")
	wild.enabled_override = null
	fake.queue_free()
	await t.wait_frames(2)
	if real_tutorial != null:
		real_tutorial.add_to_group("tutorial")
	t.check(wild.get_mine_problem() == "", "afterwards it opens")

	node_script.set("roll_override", -1.0)
	creature_script.set("slug_warned_day", -1)
	events.progress_made.disconnect(on_progress)
	events.enemy_knocked_out.disconnect(on_ko)
	events.relic_found.disconnect(on_relic)
	events.mine_floor_entered.disconnect(on_floor)
	gs.extras.erase("wild")
	gs.extras.erase("bag")
	await t.wait_frames(2)


func _solid_at(space: PhysicsDirectSpaceState2D, pos: Vector2) -> bool:
	var query := PhysicsPointQueryParameters2D.new()
	query.position = pos
	query.collision_mask = 8
	return not space.intersect_point(query, 1).is_empty()


## Coins + every bag item: grows with any find.
func _stuff(gs: Node) -> int:
	var total: int = gs.coins
	for id in gs.get_items():
		total += int(gs.get_items()[id])
	return total


func _fake_tutorial_script() -> Script:
	var script := GDScript.new()
	script.source_code = "extends Node\nfunc is_active() -> bool:\n\treturn true\n"
	script.reload()
	return script
