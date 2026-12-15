extends SceneTree
## v0.12 FOLK screenshots: the folk at home, the mailbox with its flag, the festival ground
## on a festival day, Perry's crate, the talk menu (a chat, a letter, the trader) and the
## journal's three pages.
##   xvfb-run -a -s "-screen 0 1920x1080x24" godot --rendering-driver opengl3 --fixed-fps 30 \
##       --path . -s res://tests/shots/v11_folk.gd -- <out dir>

var out_dir := "user://screenshots_v11_folk"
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


func look_at(pos: Vector2, zoom: float = 2.0) -> void:
	player.global_position = pos
	cam.zoom = Vector2(zoom, zoom)
	cam.reset_smoothing()
	await wait(0.4)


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
	var folk = main.get_node("Folk")
	var places = main.get_node("Overworld/YSort/FolkPlaces")
	folk.enabled_override = 1
	gs.coins = 300
	gs.add_flowers(30)

	# 1. Homes: Granny by the well and shop, Truffle in front of the shop.
	await look_at(Vector2(110, 800))
	await shot("v11_folk_village")
	await look_at(Vector2(-600, 800), 1.4)
	await shot("v11_folk_west")

	# 2. The mailbox with a letter in it.
	gs.day_number = 2
	folk.post_letter(&"complaint")
	places._sync()
	await look_at(GameConfig.FOLK_MAILBOX_POS + Vector2(-30, -10), 3.0)
	await shot("v11_folk_mailbox")
	places.mailbox.interact(player)
	await wait(0.6)
	await shot("v11_folk_letter")
	folk.talk_menu.close()

	# 3. A chat with a friend (gifts in the bag, a favour asked).
	gs.add_item(&"honey", 2)
	gs.add_item(&"gift_blue_jam", 1)
	folk.add_points(&"granny", 30)
	gs.day_number = 3
	folk.give_gift(&"granny", &"honey")
	gs.day_number = 4
	places.get_person(&"granny").talk(player)
	await wait(0.6)
	await shot("v11_folk_talk")
	folk.talk_menu.close()
	gs.day_number = 3
	folk.talk_menu.open_person(&"granny")
	await wait(0.6)
	await shot("v11_folk_chapter")
	folk.talk_menu.close()

	# 4. The festival (day 3 = the last day of spring).
	Events_emit_progress(&"harvest", 18)
	for id in places.people:
		var p = places.people[id]
		p.global_position = p.get_routine_spot()
	places._sync()
	await look_at(GameConfig.FOLK_FESTIVAL_POS + Vector2(0, 10))
	await wait(0.6)
	await shot("v11_folk_festival")
	await look_at(GameConfig.FOLK_FESTIVAL_POS + Vector2(0, 10), 1.2)
	await shot("v11_folk_festival_wide")

	# 5. Perry.
	gs.day_number = 6
	places._sync()
	await look_at(GameConfig.FOLK_TRADER_POS + Vector2(-10, 0), 3.0)
	await shot("v11_folk_trader")
	gs.add_item(&"gift_scarf", 1)
	places.trader.interact(player)
	await wait(0.6)
	await shot("v11_folk_trader_menu")
	folk.talk_menu.close()

	# 6. The journal.
	folk.talk(&"sarge")
	folk.talk(&"chanty")
	folk.add_points(&"chanty", 50)
	folk.journal.open_menu()
	await wait(0.6)
	await shot("v11_folk_journal_folk")
	folk.journal.show_page(&"requests")
	await wait(0.3)
	await shot("v11_folk_journal_favours")
	folk.journal.show_page(&"story")
	await wait(0.3)
	await shot("v11_folk_journal_story")
	folk.journal.close()
	quit()


func Events_emit_progress(kind: StringName, n: int) -> void:
	root.get_node("Events").progress_made.emit(kind, n)
