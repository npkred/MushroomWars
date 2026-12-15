extends SceneTree
## v0.11 GEAR screenshots: the bag screen (items of every kind, an unknown id, worn gear),
## the player wearing a set next to four pickups (one per rarity) by day and at night.
##   xvfb-run -a -s "-screen 0 1920x1080x24" godot --rendering-driver opengl3 --fixed-fps 30 \
##       --path . -s res://tests/shots/v11_gear.gd -- <out dir>

var out_dir := "user://screenshots_v11_gear"
var player
var cam: Camera2D


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		out_dir = args[0]
	DirAccess.make_dir_recursive_absolute(out_dir)
	_run.call_deferred()


func shot(name: String) -> void:
	await process_frame
	await process_frame
	root.get_texture().get_image().save_png(out_dir.path_join(name + ".png"))
	print("saved ", name)


func wait(sec: float) -> void:
	await create_timer(sec).timeout


func _run() -> void:
	var gs: Node = root.get_node("GameState")
	var tm: Node = root.get_node("TimeManager")
	root.size = Vector2i(1920, 1080)
	gs.reset()
	tm.reset()
	root.get_node("SaveManager").clear_pending()
	root.get_node("Progress").paused = true
	root.get_node("Arcade").paused = true
	change_scene_to_file("res://scenes/main/main.tscn")
	await wait(0.6)
	player = get_first_node_in_group("player")
	cam = player.get_node("Camera2D")
	var main: Node = root.get_node("Main")
	var director = main.get_node("Gear")
	gs.coins = 480
	for id in [&"gear_spore_crown", &"gear_bramble_mail", &"gear_crystal_charm", &"gear_ore_blade", &"gear_war_bucket",
			&"gear_feather_cap", &"gear_wood_shield", &"gear_lucky_pebble", &"gear_coin_magnet", &"gear_moonfang"]:
		gs.add_item(id, 1)
	gs.add_item(&"gear_lucky_pebble", 1)
	gs.add_item(&"ore", 9)
	gs.add_item(&"crystal", 2)
	gs.add_item(&"stone", 14)
	gs.add_item(&"honey", 3)
	gs.add_item(&"mystery_thing", 1)
	director.equip(&"gear_spore_crown")
	director.equip(&"gear_bramble_mail")
	director.equip(&"gear_crystal_charm")
	director.upgrade(&"gear_spore_crown")
	director.upgrade(&"gear_ore_blade")

	# 1. The player wearing a set, four pickups around him (day).
	player.global_position = Vector2(700, 760)
	cam.zoom = Vector2(3, 3)
	cam.reset_smoothing()
	gs.gear_drop_chance_override = 1.0
	var at := 0
	for id in [&"gear_straw_hat", &"gear_miner_lamp", &"gear_beetle_plate", &"gear_lucky_clover"]:
		var p = director.spawn_pickup(id, player.global_position + Vector2(-150 + at * 100, 60))
		p.setup(id, Vector2.ZERO)
		p._z = 0.0
		p._vz = 0.0
		at += 1
	player.set_physics_process(false)
	for p in get_nodes_in_group("gear_pickup"):
		p._t = -100.0  # stay put: no magnet while the picture is taken
	await wait(0.5)
	await shot("v11_gear_worn_day")
	tm.advance_phase()
	await wait(1.5)
	await shot("v11_gear_worn_night")
	for p in get_nodes_in_group("gear_pickup"):
		p.queue_free()

	# 2. The bag screen.
	cam.zoom = Vector2(2, 2)
	director.open_bag(false)
	await wait(0.8)
	await shot("v11_gear_bag")
	director.bag.buttons["Slot_head"].pressed.emit()
	await wait(0.4)
	await shot("v11_gear_bag_worn")
	director.bag.close()
	director.open_bag(true)
	director.bag.buttons["Item_gear_ore_blade"].pressed.emit()
	await wait(0.6)
	await shot("v11_gear_forge")
	director.bag.close()
	await wait(0.2)
	quit()
