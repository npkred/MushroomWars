extends RefCounted
## v0.8 JOBS: villagers help you work. Day jobs (farm / wood / free) kept in
## GameState.villager_jobs (saved, v8), newcomers get a job, villagers plant,
## water, harvest and chop for you (preferring work near you), carry their tool,
## stop at night, and the Town Hall menu's DAY JOBS rows change the numbers.

var _jobs_events: Array = []


func run(t) -> void:
	await t.new_game()
	var gs: Node = t.root.get_node("GameState")
	var tm: Node = t.root.get_node("TimeManager")
	var ev: Node = t.root.get_node("Events")
	ev.villager_jobs_changed.connect(func(f: int, w: int) -> void: _jobs_events.append([f, w]))
	var ysort: Node = t.root.get_node("Main/Overworld/YSort")
	var village = ysort.get_node("RedVillage")
	var player = t.get_first_node_in_group("player")
	await t.wait_frames(3)

	# --- Jobs follow the population -------------------------------------------------------
	var beds: int = GameConfig.TOWN_HALL_HOUSING[0]
	t.check(gs.get_villager_job_count(&"farm") + gs.get_villager_job_count(&"wood") == beds
		and gs.get_free_villagers() == 0, "a new village: every villager has a day job")
	t.check(gs.get_villager_job_count(&"farm") >= gs.get_villager_job_count(&"wood"), "farming first on a tie")
	t.check(village.villagers[0].job == &"farm" and village.villagers[beds - 1].job == &"wood",
		"RedVillage hands out the jobs by slot")
	t.check(not village.jobs_enabled(), "villagers don't work in tests unless switched on")
	gs.coins = 100000
	gs.wood = 10000
	t.check(gs.build("VillageSite1", &"mushroom_home"), "build a Mushroom Home")
	await t.wait_frames(2)
	var pop: int = gs.get_population()
	t.check(pop > beds and gs.get_villager_job_count(&"farm") + gs.get_villager_job_count(&"wood") == pop,
		"newcomers get a job")
	t.check(absi(gs.get_villager_job_count(&"farm") - gs.get_villager_job_count(&"wood")) <= 1,
		"newcomers split evenly between the jobs")

	# --- Changing the numbers --------------------------------------------------------------
	_jobs_events.clear()
	t.check(gs.set_villager_job_count(&"farm", 0), "set farmers to 0")
	await t.wait_frames(1)
	t.check(village.get_workers(&"farm").is_empty() and gs.get_free_villagers() == pop - gs.get_villager_job_count(&"wood"),
		"no farmers: those villagers are free")
	t.check(not _jobs_events.is_empty() and _jobs_events[-1] == [0, gs.get_villager_job_count(&"wood")],
		"villager_jobs_changed(farmers, woodcutters)")
	gs.change_villager_job(&"wood", 100)
	t.check(gs.get_villager_job_count(&"wood") == pop and gs.get_free_villagers() == 0,
		"a job can't take more villagers than there are")
	t.check(not gs.change_villager_job(&"farm", 1), "no free villager: + does nothing")
	gs.set_villager_job_count(&"wood", 0)
	t.check(not gs.change_villager_job(&"wood", -1), "can't go below 0")
	t.check(not gs.set_villager_job_count(&"dance", 2), "unknown jobs are refused")

	# --- Save / load ------------------------------------------------------------------------
	gs.set_villager_job_count(&"farm", 2)
	gs.set_villager_job_count(&"wood", 1)
	var saved: Dictionary = gs.to_save_dict()
	t.check(int(saved.villager_jobs.farm) == 2 and int(saved.villager_jobs.wood) == 1, "the save keeps the jobs")
	gs.set_villager_job_count(&"farm", 0)
	gs.from_save_dict(saved)
	t.check(gs.get_villager_job_count(&"farm") == 2 and gs.get_villager_job_count(&"wood") == 1
		and gs.get_free_villagers() == pop - 3, "jobs load back (free villagers stay free)")
	var old: Dictionary = saved.duplicate(true)
	old.erase("villager_jobs")
	gs.from_save_dict(old)
	t.check(gs.get_free_villagers() == 0 and gs.get_villager_job_count(&"farm") + gs.get_villager_job_count(&"wood") == pop,
		"an old save (no jobs): every villager gets one")
	var migrated: Dictionary = t.root.get_node("SaveManager")._migrate({"version": 7, "game_state": old})
	t.check(int(migrated.version) == GameConfig.SAVE_VERSION and GameConfig.SAVE_VERSION >= 8, "v7 saves migrate to v8")

	# --- Work speed grows with the village ------------------------------------------------
	var speed1: float = gs.get_villager_work_speed()
	gs.village_level = 3
	t.check(gs.get_villager_work_speed() > speed1, "villagers work faster in a bigger village")
	gs.village_level = 1

	# --- Farming ---------------------------------------------------------------------------
	village.jobs_enabled_override = 1
	gs.set_villager_job_count(&"wood", 0)
	gs.set_villager_job_count(&"farm", 1)
	await t.wait_frames(2)
	var farmer = village.get_workers(&"farm")[0]
	var plot = _first_red_plot(t)
	var spot = plot.spots[0]
	for s in plot.spots:
		s.stage = CropSpot.Stage.EMPTY
		s.claimed_by = null
	player.global_position = plot.global_position + Vector2(0, 160)
	farmer.global_position = spot.global_position + Vector2(0, 24)
	farmer._start_idle()
	farmer._job_think = 0.0
	var coins: int = gs.coins
	await _wait_until(t, func() -> bool: return farmer.is_working(), 3.0)
	t.check(farmer.is_working() and farmer.get_job_target() is CropSpot, "a farmer goes to work on your field")
	t.check(farmer.gun_sprite.visible and str(farmer.gun_sprite.texture.resource_path).ends_with("watering_can.png"),
		"farmers carry a watering can")
	var planted := func() -> bool:
		for s in plot.spots:
			if s.stage != CropSpot.Stage.EMPTY:
				return true
		return false
	await _wait_until(t, planted, 6.0)
	t.check(planted.call() and gs.coins == coins - GameConfig.SEED_COST, "the farmer plants (you pay the seed)")
	# Harvest: a blooming spot right next to the farmer.
	var bloom = plot.spots[plot.spots.size() - 1]
	bloom.stage = CropSpot.Stage.BLOOMING
	bloom._refresh_visual(false)
	for s in plot.spots:
		if s != bloom:
			s.stage = CropSpot.Stage.GROWING
			s.water = GameConfig.WATER_LASTS_SEC
	var flowers: int = gs.flowers
	await _wait_until(t, func() -> bool: return gs.flowers > flowers, 8.0)
	t.check(gs.flowers > flowers and bloom.stage != CropSpot.Stage.BLOOMING, "the farmer harvests: flowers go to you")

	# --- Help the Mayor: work near you feels closer ------------------------------------------
	var near: Vector2 = player.global_position + Vector2(50, 0)
	var far: Vector2 = player.global_position + Vector2(GameConfig.VILLAGER_HELP_RADIUS + 300.0, 0)
	farmer.global_position = player.global_position + Vector2(200, 0)
	t.check(farmer._job_distance(near, player) < farmer.global_position.distance_to(near)
		and is_equal_approx(farmer._job_distance(far, player), farmer.global_position.distance_to(far)),
		"jobs near the player come first")

	# --- Wood ----------------------------------------------------------------------------------
	gs.set_villager_job_count(&"farm", 0)
	gs.set_villager_job_count(&"wood", 1)
	await t.wait_frames(2)
	t.check(not farmer.is_working(), "a villager taken off the job stops working")
	var cutter = village.get_workers(&"wood")[0]
	var tree = _standing_tree(t)
	t.check(tree != null, "a standing tree to chop")
	player.global_position = tree.global_position + Vector2(0, 120)
	cutter.global_position = tree.get_chop_point() + Vector2(10, 0)
	cutter._start_idle()
	cutter._job_think = 0.0
	var wood: int = gs.wood
	await _wait_until(t, func() -> bool: return cutter.is_working(), 3.0)
	t.check(cutter.is_working() and cutter.get_job_target() is WoodTree, "a woodcutter goes to a tree")
	t.check(str(cutter.gun_sprite.texture.resource_path).ends_with("axe.png"), "woodcutters carry an axe")
	var target = cutter.get_job_target()
	await _wait_until(t, func() -> bool: return gs.wood > wood, 9.0)
	t.check(gs.wood == wood + GameConfig.WOOD_PER_TREE and not target.is_standing(), "the woodcutter fells it: wood goes to you")

	# --- Night: everyone goes home ----------------------------------------------------------
	await _wait_until(t, func() -> bool: return cutter.is_working(), 4.0)
	var claimed = cutter.get_job_target()
	tm.advance_phase()
	await t.wait_frames(3)
	t.check(not cutter.is_working() and (claimed == null or claimed.claimed_by == null), "at night workers drop the job")
	tm.advance_phase()
	await t.wait_frames(3)

	# --- Town Hall menu: DAY JOBS --------------------------------------------------------------
	village.jobs_enabled_override = -1
	gs.set_villager_job_count(&"wood", 0)
	gs.set_villager_job_count(&"farm", 0)
	var town: Node = t.root.get_node("Main/TownMenu")
	ev.open_town_menu_requested.emit()
	await t.wait_frames(3)
	t.check(town.visible and town.job_controls.has(&"farm") and town.job_controls.has(&"wood"), "the town menu has DAY JOBS rows")
	(town.job_controls[&"farm"].plus as BaseButton).pressed.emit()
	await t.wait_frames(1)
	t.check(gs.get_villager_job_count(&"farm") == 1 and town.job_controls[&"farm"].count.text == "1", "+ adds a farmer")
	(town.job_controls[&"farm"].minus as BaseButton).pressed.emit()
	await t.wait_frames(1)
	t.check(gs.get_villager_job_count(&"farm") == 0 and town._free_label.text == "FREE %d" % pop, "- frees one again")
	town.close()
	await t.wait_frames(3)
	t.root.get_tree().paused = false


func _wait_until(t, cond: Callable, max_sec: float) -> void:
	var waited := 0.0
	while waited < max_sec and not cond.call():
		await t.wait_sec(0.1)
		waited += 0.1


func _first_red_plot(t) -> Node:
	for plot in t.root.get_tree().get_nodes_in_group("red_plot"):
		if plot.is_unlocked():
			return plot
	return null


func _standing_tree(t) -> Node:
	for tree in t.root.get_tree().get_nodes_in_group("tree"):
		if tree.is_standing() and tree.claimed_by == null:
			return tree
	return null
