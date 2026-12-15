extends SceneTree
## v0.10 [SAVE] look check: the title with CONTINUE naming the slot + SAVE SLOTS, the
## slot cards (a running run, an empty slot, a won run) and the DELETE question.
## Needs a real display (xvfb):
##   xvfb-run -a -s "-screen 0 1920x1080x24" godot --rendering-driver opengl3 --fixed-fps 30 \
##       --path . -s res://tests/shots/v10_save.gd -- <output_folder>
## Same autoload caveat as smoke_test.gd: no class names that use autoloads.
## Writes the three save slots of the user folder and deletes them again: run it with a
## user folder of its own (XDG_DATA_HOME), never over real saves.

const TITLE := "res://scenes/ui/title_screen/title_screen.tscn"
const MAIN := "res://scenes/main/main.tscn"

var out_dir := "user://screenshots_v10_save"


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
	var sm: Node = root.get_node("SaveManager")
	root.size = Vector2i(1920, 1080)
	root.get_node("Medals").persist = false
	for slot in range(1, GameConfig.SAVE_SLOTS + 1):
		sm.delete_save(slot)

	# Slot 1: night 4 of 12, grudge 3. Slot 3: a won run in endless. Slot 2 stays empty.
	for run in [[1, 4, 230, 3, false], [3, 15, 1840, 1, true]]:
		gs.reset()
		tm.reset()
		sm.clear_pending()
		change_scene_to_file(MAIN)
		await wait(0.4)
		gs.day_number = run[1]
		gs.coins = run[2]
		gs.run_grudge = run[3]
		gs.run_won = run[4]
		sm.current_slot = run[0]
		sm.save_game()
	sm.current_slot = 1

	change_scene_to_file(TITLE)
	await wait(1.8)
	await shot("v10_save_01_title")
	current_scene.open_slots()
	await wait(0.5)
	await shot("v10_save_02_slots")
	current_scene.slots_panel.ask_delete(3)
	await wait(0.4)
	await shot("v10_save_03_delete_question")
	current_scene.slots_panel.answer(false)
	current_scene.slots_panel.pick_new_run(1)
	await wait(0.4)
	await shot("v10_save_04_replace_question")

	for slot in range(1, GameConfig.SAVE_SLOTS + 1):
		sm.delete_save(slot)
	change_scene_to_file(TITLE)
	await wait(0.3)
	quit()
