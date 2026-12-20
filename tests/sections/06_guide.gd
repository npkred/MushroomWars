extends RefCounted
## v0.13: longer days, staged openings and the NEXT chip (scenes/guide/guide.gd).


func run(t) -> void:
	print("Guide: staged openings, next-step chip")
	await t.new_game()
	var gs: Node = t.root.get_node("GameState")
	var events: Node = t.root.get_node("Events")
	var main: Node = t.root.get_node("Main")
	var guide: Node = main.get_node("Guide")
	var wild: Node2D = main.get_node("Overworld/YSort/Wild")
	var folk: Node2D = main.get_node("Overworld/YSort/FolkPlaces")
	t.check(GameConfig.DAY_LENGTH_SEC >= 120.0, "days are at least two minutes")
	t.check(not guide.is_enabled() and wild.visible and guide.current_text == "", "scripted runs: everything open, no chip")
	guide.enabled_override = 1
	t.check(not wild.visible and wild.process_mode == Node.PROCESS_MODE_DISABLED and not folk.visible,
		"day 1: the meadow and the folk are not there yet")
	t.check(guide.current_text.contains("sell"), "the chip starts with farming: %s" % guide.current_text)
	events.progress_made.emit(&"sell", 5)
	t.check(guide.current_text.contains("gun"), "selling moves on to the next step: %s" % guide.current_text)
	events.wood_changed.emit(1)
	t.check(guide.current_text.contains("gun"), "a later step's signal does not finish the current one")
	gs.day_number = 4
	events.day_started.emit(4)
	t.check(wild.visible and folk.visible and not main.get_node("Overworld/YSort/Ranch").visible,
		"day 4: meadow and folk open, the ranch not yet")
	guide.enabled_override = 0
	t.check(main.get_node("Overworld/YSort/Ranch").visible and guide.current_text == "", "switched off: all open again")
	guide.enabled_override = -1
	gs.extras.erase("guide")
	gs.day_number = 1
