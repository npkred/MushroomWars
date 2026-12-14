extends "res://tests/shots/v09_trailer.gd"
## v0.9 SHIP shots: the demo's "Thanks for playing" screen and the F8 playtest feedback
## box, at 1920x1080 and at Steam Deck size (1280x800), over a grown village.
##   xvfb-run -a -s "-screen 0 1920x1080x24" godot --rendering-driver opengl3 --fixed-fps 30 \
##       --path . -s res://tests/shots/v09_ship.gd -- <out dir>
## Writes ship_demo_end_<w>x<h>.png and ship_feedback_<w>x<h>.png. No files outside
## <out dir> (the real save is kept, medals/records/logs are off like in any scripted run).


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	out_dir = args[0] if args.size() > 0 else "user://ship_shots"
	DirAccess.make_dir_recursive_absolute(out_dir)
	_run.call_deferred()


func snap(shot_name: String) -> void:
	await process_frame
	await process_frame
	var img := root.get_texture().get_image()
	var path := out_dir.path_join("%s_%dx%d.png" % [shot_name, img.get_width(), img.get_height()])
	img.save_png(path)
	print("shot ", path)


func _run() -> void:
	await setup_world()
	gs.day_number = 4
	var playtest := root.get_node("Playtest")
	var gate = main.get_node("Demo")
	gate.demo_override = 1
	for size in [Vector2i(1920, 1080), Vector2i(1280, 800)]:
		root.size = size
		set_hud("full")
		place(Vector2(700, 800), Vector2.RIGHT, 1.6)
		await wait(0.6)
		# The thank-you screen (as at the dawn after night 3).
		gate.end_demo()
		await wait(1.6)  # intro tween + confetti
		await snap("ship_demo_end")
		gate.end_layer.queue_free()
		gate.end_layer = null
		gate.ended = false
		paused = false
		await wait(0.3)
		# The F8 box with a score picked and a note typed.
		var box = playtest.open_feedback()
		box.pick_fun(4)
		box.text_edit.text = "Night 3 felt hard: the bombers took my Town Hall from 300 to 40.\nLoved the rocket!"
		await wait(0.4)
		await snap("ship_feedback")
		box.close()
		await wait(0.3)
	finish()
