extends SceneTree
## v0.10 [TOWN] look check: the gate in the overworld, the town street (left / middle /
## right), the four menu pages (market, quests, tinkerer, fortune teller before and after
## paying), the quest tracker in the HUD, and dusk sending you home (the closed gate at night).
## Needs a real display (xvfb):
##   xvfb-run -a -s "-screen 0 1920x1080x24" godot --rendering-driver opengl3 --fixed-fps 30 \
##       --path . -s res://tests/shots/v10_town.gd -- <output_folder>
## Same autoload caveat as smoke_test.gd: no class names that use autoloads.

const MAIN := "res://scenes/main/main.tscn"

var out_dir := "user://screenshots_v10_town"


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		out_dir = args[0]
	DirAccess.make_dir_recursive_absolute(out_dir)
	_run.call_deferred()


func shot(shot_name: String) -> void:
	await process_frame
	await process_frame
	var img := root.get_texture().get_image()
	img.save_png(out_dir.path_join(shot_name + ".png"))
	print("saved ", shot_name)


func wait(sec: float) -> void:
	await create_timer(sec, true, false, true).timeout


func _run() -> void:
	var gs: Node = root.get_node("GameState")
	var tm: Node = root.get_node("TimeManager")
	var events: Node = root.get_node("Events")
	var catalog = load("res://data/quests/quest_catalog.gd")
	root.size = Vector2i(1920, 1080)
	root.get_node("Medals").persist = false
	root.get_node("SaveManager").delete_save()
	gs.reset()
	tm.reset()
	root.get_node("Progress").reset()
	root.get_node("Arcade").reset()
	change_scene_to_file(MAIN)
	await wait(1.0)
	var main: Node = root.get_node("Main")
	var town = main.get_node("Overworld/YSort/TownArea")
	var gate = main.get_node("Overworld/YSort/TownSign")
	var outside: Node2D = main.get_node("Overworld/Markers/TownOutside")
	var player = get_first_node_in_group("player")
	var director = town.director
	var board = town.board
	gs.add_coins(400)
	gs.add_flowers(18)
	gs.add_wood(6)

	# The gate by day.
	player.global_position = outside.global_position + Vector2(-30, 0)
	await wait(0.8)
	await shot("01_gate_day")

	# The street.
	gate.interact(player)
	await wait(1.0)
	await shot("02_street_left")
	player.global_position = town.global_position + Vector2(640, 400)
	await wait(0.6)
	await shot("03_street_middle")
	player.global_position = town.global_position + Vector2(1010, 380)
	await wait(0.6)
	await shot("04_street_right")

	# A market with a good day today.
	gs.market_enabled_override = 1
	for d in range(2, 30):
		if gs.get_market_factor(d) >= 1.2 and gs.get_market_factor(d + 1) != gs.get_market_factor(d):
			gs.day_number = d
			break
	director.roll_offers()
	town.get_place(&"market").interact(player)
	await wait(0.7)
	await shot("05_market")
	board.close()

	# Quests: two taken (one a delivery you can hand in), a trinket owned, one on offer for a trinket.
	var offers: Array = director.get_offers()
	if offers.size() > 0:
		director.accept_quest(String(offers[0].uid))
	var bring: Dictionary = catalog.make_quest(catalog.get_template("bring_flowers"), gs.day_number, "coins", gs.get_normal_flower_price())
	bring["uid"] = "shot_bring"
	bring["target"] = 12
	var charm: Dictionary = catalog.make_quest(catalog.get_template("raider_ko"), gs.day_number, "swift_feather", gs.get_normal_flower_price())
	charm["uid"] = "shot_charm"
	director.state()["offers"].append(bring)
	director.state()["offers"].append(charm)
	director.accept_quest("shot_bring")
	director.give_trinket("lucky_clover")
	events.progress_made.emit(StringName(String(director.get_active()[0].kind)), 5)
	town.get_place(&"quests").interact(player)
	await wait(0.7)
	await shot("06_quests")
	board.close()

	town.get_place(&"tinker").interact(player)
	await wait(0.5)
	director.buy_ware(&"fertilizer")
	director.buy_ware(&"guard")
	await wait(0.4)
	await shot("07_tinker")
	board.close()

	town.get_place(&"fortune").interact(player)
	await wait(0.7)
	await shot("08_fortune_ask")
	director.buy_fortune()
	await wait(0.5)
	await shot("09_fortune_reading")
	board.close()

	# The tracker in the HUD, in the street.
	player.global_position = town.global_position + Vector2(700, 420)
	await wait(0.8)
	await shot("10_tracker")

	# Dusk: the bell, and out.
	tm.advance_phase()
	await wait(1.3)
	await shot("11_dusk_sent_home")
	await wait(2.5)
	await shot("12_gate_night")
	gs.market_enabled_override = -1
	quit()
