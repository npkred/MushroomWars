extends SceneTree
## v0.9 [RUN] look check: the title (LEGACY button, DEMO ribbon), the NEW RUN panel, the
## LEGACY screen, the run badge by day / at night with strikes, the FINAL NIGHT warning,
## the dawn fireworks + golden cap, the victory results and the loss results.
## Needs a real display (xvfb):
##   xvfb-run -a -s "-screen 0 1920x1080x24" godot --rendering-driver opengl3 --fixed-fps 30 \
##       --path . -s res://tests/shots/v09_run.gd -- <output_folder>
## Same autoload caveat as smoke_test.gd: no class names that use autoloads.
## Legacy never writes legacy.json in scripted runs (Legacy.persist is off).

const TITLE := "res://scenes/ui/title_screen/title_screen.tscn"
const MAIN := "res://scenes/main/main.tscn"

var out_dir := "user://screenshots_v09_run"
var gs: Node
var tm: Node
var events: Node
var legacy: Node
var sm: Node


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
	gs = root.get_node("GameState")
	tm = root.get_node("TimeManager")
	events = root.get_node("Events")
	legacy = root.get_node("Legacy")
	sm = root.get_node("SaveManager")
	root.size = Vector2i(1920, 1080)
	root.get_node("Medals").persist = false
	sm.delete_save()

	# A player with a few runs behind them (in memory only).
	legacy.reset_all()
	legacy.add_points(160)
	for id in [&"nest_egg", &"sidearm", &"thick_cap", &"quick_feet", &"cap_gold", &"fireworks"]:
		legacy.buy(id)
	legacy.runs = 7
	legacy.wins = 3
	legacy.best_grudge_won = 2
	legacy.grudge_unlocked = 3
	legacy.last_grudge = 3

	# --- Title: LEGACY button + DEMO ribbon ---------------------------------------------------
	change_scene_to_file(TITLE)
	await wait(1.6)
	current_scene._add_demo_ribbon()
	await wait(0.2)
	await shot("v09_run_01_title")

	# --- NEW RUN panel --------------------------------------------------------------------------
	current_scene.open_new_run()
	await wait(0.4)
	var panel = current_scene.new_run_panel
	panel.set_mode(&"coop")
	await wait(0.3)
	await shot("v09_run_02_new_run_panel")
	panel.close()
	await wait(0.2)

	# --- LEGACY screen ----------------------------------------------------------------------------
	current_scene.open_legacy()
	await wait(0.5)
	await shot("v09_run_03_legacy_screen")
	current_scene.legacy_screen.close()
	await wait(0.2)

	# --- A grudge-3 run: the badge by day ---------------------------------------------------------
	gs.set_session_mode(&"solo")
	gs.prepare_run(3, legacy.get_run_unlocks())
	gs.reset()
	tm.reset()
	root.get_node("Progress").paused = true
	root.get_node("Arcade").paused = true
	gs.crit_chance_override = 0.0
	change_scene_to_file(MAIN)
	await wait(1.0)
	root.get_node("Arcade").pending_perks = 0
	var player = get_first_node_in_group("player")
	var hall = get_first_node_in_group("red_house")
	player.global_position = hall.global_position + Vector2(160, 90)
	player.camera.reset_smoothing()
	await wait(0.8)
	await shot("v09_run_04_badge_day")

	# --- Night 4 with two strikes -------------------------------------------------------------------
	gs.day_number = 2
	tm.advance_phase()
	await wait(0.2)
	events.house_destroyed.emit(GameConfig.Team.BLUE)
	tm.advance_phase()
	gs.day_number = 4
	tm.advance_phase()
	await wait(0.3)
	events.house_destroyed.emit(GameConfig.Team.BLUE)
	await wait(0.9)
	await shot("v09_run_05_strike_two")
	await wait(3.5)
	await shot("v09_run_05b_badge_night_strikes")

	# --- The Final Night ------------------------------------------------------------------------------
	tm.advance_phase()  # dawn of day 5 ... skip ahead to the last day
	gs.day_number = gs.run_nights
	events.run_changed.emit()
	await wait(0.6)
	await shot("v09_run_06_final_day")
	tm.advance_phase()  # dusk: the Final Night
	await wait(0.7)
	await shot("v09_run_07_final_night_warning")
	await wait(3.0)
	await shot("v09_run_08_final_night_badge")

	# --- Dawn: HE MOVED OUT! (fireworks, golden cap) ---------------------------------------------------
	player.global_position = hall.global_position + Vector2(220, 30)
	player.camera.reset_smoothing()
	tm.advance_phase()
	await wait(1.6)
	await shot("v09_run_09_dawn_fireworks")
	await wait(GameConfig.RUN_VICTORY_DELAY_SEC + 0.4)
	var overlay = current_scene.get_node("MetaOverlay")
	await wait(1.2)
	await shot("v09_run_10_victory_intro")
	overlay.results_screen.finish_now()
	await wait(0.6)
	await shot("v09_run_11_victory_results")
	overlay.results_screen.find_child("KeepPlayingButton", true, false).pressed.emit()
	await wait(0.8)
	await shot("v09_run_12_endless_badge")

	# --- A loss --------------------------------------------------------------------------------------------
	paused = false
	gs.reset()
	tm.reset()
	change_scene_to_file(MAIN)
	await wait(1.0)
	root.get_node("Arcade").pending_perks = 0
	gs.day_number = 6
	tm.advance_phase()
	await wait(0.3)
	events.house_destroyed.emit(GameConfig.Team.RED)
	await wait(1.0)
	current_scene.get_node("MetaOverlay").results_screen.finish_now()
	await wait(0.6)
	await shot("v09_run_13_loss_results")

	paused = false
	sm.delete_save()
	legacy.reset_all()
	quit()
