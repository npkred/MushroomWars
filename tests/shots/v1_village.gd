extends SceneTree
## Stream V1 (v0.7 village) screenshots: the red village at Town Hall Lv1 and
## Lv5 (villagers, speech bubbles, homes, huts per level, locked lots), every
## Town Hall level, the blue village growing, damaged + wrecked buildings and the
## night militia.
## Needs a real display (xvfb is fine):
##   godot --rendering-driver opengl3 --path . -s res://tests/shots/v1_village.gd -- <out_dir>
## Same autoload caveat as smoke_test.gd: no class names that use autoloads.

var out_dir := "user://screenshots/v1"
var cam: Camera2D
var main: Node
var gs: Node
var tm: Node
var ysort: Node


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		out_dir = args[0]
	DirAccess.make_dir_recursive_absolute(out_dir)
	_run.call_deferred()


func shot(shot_name: String) -> void:
	await process_frame
	await process_frame
	await process_frame
	var img := root.get_texture().get_image()
	img.save_png(out_dir.path_join(shot_name + ".png"))
	print("saved ", shot_name)


func wait(sec: float) -> void:
	await create_timer(sec).timeout


func look(at: Vector2, zoom: float = 2.0) -> void:
	cam.global_position = at
	cam.zoom = Vector2(zoom, zoom)
	cam.make_current()
	await wait(0.25)


func hud(on: bool) -> void:
	for c in main.get_children():
		if c is CanvasLayer and c.layer >= 2:
			c.visible = on


## Make a few villagers talk so the shot shows bubbles.
func chatter(lines: Array) -> void:
	var village = ysort.get_node("RedVillage")
	var i := 0
	for v in village.villagers:
		if i >= lines.size():
			break
		if v.visible:
			v.say(lines[i], 30.0)
			i += 1


func _run() -> void:
	gs = root.get_node("GameState")
	tm = root.get_node("TimeManager")
	root.size = Vector2i(1920, 1080)
	gs.reset()
	tm.reset()
	root.get_node("SaveManager").clear_pending()
	root.get_node("Progress").paused = true
	root.get_node("Arcade").paused = true
	change_scene_to_file("res://scenes/main/main.tscn")
	await wait(0.6)
	main = current_scene
	var world: Node = main.get_node("Overworld")
	ysort = world.get_node("YSort")
	var player = get_first_node_in_group("player")
	var neighbor = get_first_node_in_group("enemy")
	neighbor.process_mode = Node.PROCESS_MODE_DISABLED
	neighbor.global_position = Vector2(1180, 760)
	player.global_position = Vector2(-560, 760)
	cam = Camera2D.new()
	world.add_child(cam)
	hud(false)
	tm.time_left = 999.0

	# --- Lv1: a small village (homes, huts, market) ---------------------------------
	gs.add_coins(20000)
	gs.add_wood(3000)
	gs.build("VillageSite1", &"mushroom_home")
	gs.build("VillageSite2", &"farmhand_hut")
	gs.build("VillageSite3", &"mushroom_home")
	gs.build("VillageSite4", &"guard_hut")
	gs.build("VillageSite5", &"market_stall")
	gs.build("VillageSite6", &"woodcutter_hut")
	await wait(4.0)
	chatter(["Did you hear? The neighbor\nsleeps in a bucket.", "Nice weather for\nflowers, huh?", "I LOVE TAXES!", "Me too!"])
	await wait(0.6)
	await look(Vector2(-880, 690), 1.0)
	await shot("v1_01_village_lv1_wide")
	await look(Vector2(-960, 700), 2.0)
	await shot("v1_02_village_lv1_close")
	await look(Vector2(-960, 520), 3.0)
	await shot("v1_03_locked_lots")
	await look(Vector2(560, 730), 2.0)
	await shot("v1_04_town_hall_lv1_board")
	await look(Vector2(660, 640), 2.0)
	await shot("v1_05_defense_lots_lv1")
	var village = ysort.get_node("RedVillage")
	var first = village.villagers[0]
	first.say("Welcome to\nMushroom Town!", 30.0)
	await look(first.global_position + Vector2(0, -30), 4.0)
	await shot("v1_06_villager_close")

	# The neighbor's village on day 1 (it grows with the days and with yours).
	var camp = ysort.get_node("BlueCamp")
	camp.hire_up_to_target(false)
	await wait(1.0)
	await look(Vector2(1520, 720), 1.5)
	await shot("v1_30_blue_village_lv1")

	# Every Town Hall level, close-up.
	for lv in range(1, 6):
		gs.village_level = lv
		root.get_node("Events").village_level_changed.emit(lv, false)
		await wait(0.3)
		await look(Vector2(470, 740), 2.5)
		await shot("v1_1%d_town_hall_lv%d" % [lv, lv])

	# --- Lv5: a busy town -----------------------------------------------------------
	gs.village_level = 4
	gs.upgrade_village()
	gs.build("VillageSite7", &"armory")
	gs.build("VillageSite8", &"mushroom_home")
	for site in ["VillageSite1", "VillageSite3", "VillageSite8"]:
		gs.upgrade_building(site)
		gs.upgrade_building(site)
	gs.upgrade_building("VillageSite2")
	gs.upgrade_building("VillageSite4")
	gs.upgrade_building("VillageSite4")
	gs.upgrade_building("VillageSite5")
	gs.upgrade_building("VillageSite6")
	gs.upgrade_building("VillageSite6")
	gs.upgrade_building("VillageSite7")
	gs.upgrade_building("VillageSite7")
	await wait(9.0)
	chatter(["Town Hall Lv 5!\nWe're basically a city!", "Do we have a mayor?", "You're looking at him.", "He's a mushroom.", "So are you!"])
	await wait(0.6)
	await look(Vector2(-880, 690), 1.0)
	await shot("v1_20_village_lv5_wide")
	await look(Vector2(-960, 660), 2.0)
	await shot("v1_21_village_lv5_close")
	await look(Vector2(-180, 690), 1.0)
	await shot("v1_22_town_lv5_center")
	await look(Vector2(560, 730), 2.0)
	await shot("v1_23_town_hall_lv5")

	# --- Blue village grows ------------------------------------------------------------
	gs.day_number = 13
	camp._sync_level(true)
	camp.hire_up_to_target(false)
	camp._sync_villagers()
	await wait(2.5)
	await look(Vector2(1520, 720), 1.5)
	await shot("v1_31_blue_village_lv5")

	# --- Damage: smoking hut, burning stall, wrecked home ---------------------------
	var hut = ysort.get_node("VillageSite2")
	hut.take_damage(int(hut.get_max_hp() * 0.45))
	var stall = ysort.get_node("VillageSite5")
	stall.take_damage(int(stall.get_max_hp() * 0.75))
	var home = ysort.get_node("VillageSite1")
	home.take_damage(home.get_max_hp())
	await wait(1.5)
	await look(Vector2(-900, 720), 2.0)
	await shot("v1_40_damaged_wrecked")

	# --- Night: militia with guns ------------------------------------------------------
	tm.advance_phase()
	tm.time_left = 999.0
	await wait(4.0)
	# Bring the raiders to the Town Hall so the militia has something to shoot.
	var raiders: Array = []
	for m in camp.minions:
		raiders.append(m)
	var i := 0
	for m in raiders:
		m.global_position = Vector2(820 + 50 * (i % 3), 730 + 40 * (i / 3))
		i += 1
	await wait(1.0)
	await look(Vector2(560, 760), 2.0)
	await shot("v1_50_night_militia")
	await wait(0.5)
	await look(Vector2(480, 700), 1.0)
	await shot("v1_51_night_wide")
	await look(Vector2(-900, 720), 2.0)
	await shot("v1_52_village_night")
	quit()
