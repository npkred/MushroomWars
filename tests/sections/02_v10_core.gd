extends RefCounted
## v0.10 groundwork: per-feature saved extras (save format v10), the Nav contract (straight
## lines until PATH builds the grid), the crop contract for raiders and thieves, and the
## scene slots the streams fill.


func run(t) -> void:
	var gs: Node = t.root.get_node("GameState")
	var sm: Node = t.root.get_node("SaveManager")
	var nav: Node = t.root.get_node("Nav")
	var events: Node = t.root.get_node("Events")
	await t.new_game()
	var main: Node = t.root.get_node("Main")

	# --- Extras ----------------------------------------------------------------------------
	t.check(GameConfig.SAVE_VERSION >= 10, "save format is v10 or newer")
	var extra: Dictionary = gs.get_extra(&"core_test")
	extra["count"] = 3
	extra["names"] = ["a", "b"]
	t.check(gs.get_extra(&"core_test").get("count") == 3, "get_extra() hands out the same dictionary")
	var saved: Dictionary = JSON.parse_string(JSON.stringify(gs.to_save_dict()))
	gs.extras = {}
	gs.from_save_dict(saved)
	var back: Dictionary = gs.get_extra(&"core_test")
	t.check(int(back.get("count", 0)) == 3 and back.get("names", []).size() == 2, "extras survive a save (through JSON)")
	gs.reset()
	t.check(gs.extras.is_empty(), "a new game clears the extras")
	var v9 := {"version": 9, "game_state": {"coins": 5, "day_number": 3}, "run": {}}
	var migrated: Dictionary = sm._migrate(v9)
	t.check(int(migrated.get("version", 0)) >= 10 and migrated.game_state.get("extras") is Dictionary,
		"a v9 save migrates: empty extras")
	await t.new_game()
	main = t.root.get_node("Main")

	# --- Nav contract -----------------------------------------------------------------------
	var a := Vector2(200, 700)
	var b := Vector2(900, 760)
	var step: Vector2 = nav.next_point(a, b)
	t.check(step.is_finite() and GameConfig.WALK_AREA.grow(4.0).has_point(step), "Nav.next_point() gives a point in the walk area")
	t.check(nav.is_walkable(a) and not nav.is_walkable(Vector2(-99999, 0)), "Nav.is_walkable(): inside yes, far outside no")
	t.check(GameConfig.WALK_AREA.grow(1.0).has_point(nav.nearest_walkable(Vector2(-99999, -99999))), "Nav.nearest_walkable() lands in the walk area")
	nav.request_rebuild()
	events.nav_changed.emit()

	# --- Crop contract ----------------------------------------------------------------------
	var plot = null
	for p in t.get_nodes_in_group("red_plot"):
		if p.is_unlocked():
			plot = p
			break
	var spot = plot.spots[0]
	var seen := {"trampled": 0, "stolen": 0}
	var on_trample := func(_pos: Vector2, _team: int) -> void: seen.trampled += 1
	var on_steal := func(_pos: Vector2, _team: int, amount: int) -> void: seen.stolen += amount
	events.crop_trampled.connect(on_trample)
	events.crop_stolen.connect(on_steal)
	t.check(not spot.trample(), "trampling an empty spot does nothing")
	spot.plant()
	t.check(spot.trample() and spot.stage == 0 and seen.trampled == 1, "trample() kills the plant and says so")
	t.check(spot.steal_bloom() == 0, "nothing to steal from an empty spot")
	spot.plant()
	spot.stage = 5
	var flowers_before: int = gs.flowers
	var taken: int = spot.steal_bloom()
	t.check(taken > 0 and spot.stage == 0 and seen.stolen == taken and gs.flowers == flowers_before,
		"steal_bloom() empties a bloom, returns the flowers, pays the player nothing")
	events.crop_trampled.disconnect(on_trample)
	events.crop_stolen.disconnect(on_steal)

	# --- Slots ------------------------------------------------------------------------------
	for path in ["Raid", "Rival", "Overworld/YSort/FarmWorks", "Overworld/YSort/DayActivities",
			"Overworld/YSort/ArmsField", "Overworld/YSort/TownArea"]:
		t.check(main.get_node_or_null(path) != null, "slot Main/%s exists" % path)
	var town: Node2D = main.get_node("Overworld/YSort/TownArea")
	t.check(town.global_position.is_equal_approx(GameConfig.TOWN_AREA_ORIGIN), "the town area sits at TOWN_AREA_ORIGIN")
