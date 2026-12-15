extends RefCounted
## v0.11 groundwork: the bag, the calendar, the stream slots (docs/swarm/BRIEF_v11.md).


func run(t) -> void:
	print("v0.11 core: bag, seasons, slots")
	await t.new_game()
	var gs: Node = t.root.get_node("GameState")
	t.check(gs.get_item_count(&"stone") == 0 and not gs.extras.has("bag"), "reading the bag does not create it")
	gs.add_item(&"stone", 3)
	t.check(gs.get_item_count(&"stone") == 3 and gs.has_items({"stone": 2}), "add_item / has_items")
	t.check(not gs.take_items({"stone": 2, "ore": 1}) and gs.get_item_count(&"stone") == 3, "take_items takes all or nothing")
	t.check(gs.take_item(&"stone", 3) and gs.get_items().is_empty(), "take_item empties the bag")
	gs.extras.erase("bag")
	gs.day_number = 1
	var spring: StringName = gs.get_season()
	gs.day_number = 4
	var summer: StringName = gs.get_season()
	gs.day_number = 12
	t.check(spring == &"spring" and summer == &"summer" and gs.get_season() == &"winter", "12 days = 4 seasons")
	gs.day_number = 1
	var main: Node = t.root.get_node("Main")
	for path in ["Season", "Skills", "Craft", "Gear", "Folk", "Overworld/YSort/Wild", "Overworld/YSort/Ranch",
			"Overworld/YSort/CraftYard", "Overworld/YSort/FolkPlaces"]:
		t.check(main.get_node_or_null(path) != null, "slot %s exists" % path)
	for action in [&"open_bag", &"open_skills", &"open_journal"]:
		t.check(InputMap.has_action(action), "input action %s" % action)
