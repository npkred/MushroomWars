extends SceneTree
## Screenshots of the v0.10 RAID stream: his village at Lv 1-5 (day), field thieves
## (the warning, picking, carrying, knocked out + the dropped flower bundle), a raider
## stomping plants, the Spore Sentry aiming + firing, burning huts, a wrecked hut and
## the ruins by day. Needs a display:
##   xvfb-run -a -s "-screen 0 1920x1080x24" godot --rendering-driver opengl3 --fixed-fps 30 \
##       --path . -s res://tests/shots/v10_raid.gd -- <output_folder>
## Same autoload caveat as smoke_test.gd: no class names that use autoloads.

const BLOOMING := 5
const BUDDING := 4
const GROWING := 3
const JOB_WORK := 1  # ThiefJob.State.WORK
const JOB_HOME := 2  # ThiefJob.State.HOME
## Where the camera shows all of his village (the view is 960 x 540 world px).
const VILLAGE_VIEW := Vector2(1500, 760)

var out_dir := "user://screenshots_v10_raid"
var main: Node
var _hidden: Array = []


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		out_dir = args[0]
	DirAccess.make_dir_recursive_absolute(out_dir)
	_run.call_deferred()


func shot(name: String) -> void:
	await process_frame
	await process_frame
	var img := root.get_texture().get_image()
	img.save_png(out_dir.path_join(name + ".png"))
	print("saved ", name)


## Waits `sec` of GAME time (physics frames): under xvfb rendering is slow.
func wait(sec: float) -> void:
	for i in maxi(1, roundi(sec * Engine.physics_ticks_per_second)):
		await physics_frame


func wait_until(cond: Callable, max_sec: float) -> bool:
	var t := 0.0
	while t < max_sec:
		if cond.call():
			return true
		await wait(0.02)
		t += 0.02
	return cond.call()


func place(player, pos: Vector2) -> void:
	player.global_position = pos
	player.health.heal_full()
	player.camera.reset_smoothing()


## Hides the HUD layers that are showing (and brings exactly those back).
func hud(on: bool) -> void:
	if on:
		for c in _hidden:
			c.visible = true
		_hidden.clear()
		return
	for c in main.get_children():
		if c is CanvasLayer and c.layer >= 3 and c.visible:
			c.visible = false
			_hidden.append(c)


func set_plot(plot, stage: int) -> void:
	for spot in plot.spots:
		spot.stage = stage
		spot.water = 1.0
		spot.golden = false
		spot._set_golden(false)
		spot._refresh_visual(false)
		spot._update_wet(0.0, true)


func _run() -> void:
	var gs: Node = root.get_node("GameState")
	var tm: Node = root.get_node("TimeManager")
	var sm: Node = root.get_node("SaveManager")
	root.size = Vector2i(1920, 1080)
	sm.clear_pending()
	gs.reset()
	tm.reset()
	root.get_node("Progress").paused = true
	change_scene_to_file("res://scenes/main/main.tscn")
	await wait(0.5)
	main = current_scene
	var raid = main.get_node("Raid")
	var waves = main.get_node("Waves")
	var ysort = main.get_node("Overworld/YSort")
	var camp = ysort.get_node("BlueCamp")
	var plot = main.get_node("Overworld/Ground/RedFarmPlot")
	var player = get_first_node_in_group("player")
	var neighbor = get_first_node_in_group("enemy")
	main.get_node("Mayhem").drop_chance_override = 0.0
	main.get_node("Fun").auto_events = false
	waves.enabled_override = 0
	raid.enabled_override = 1
	raid.timing_scale = 1000.0  # thieves are placed by hand here
	gs.coins = 500
	neighbor.set_physics_process(false)
	neighbor.global_position = Vector2(1090, 905)

	# 1) His village by day at Lv 1 and Lv 2 (the sentry appears at Lv 2).
	hud(false)
	place(player, VILLAGE_VIEW)
	await wait(1.5)
	await shot("raid_01_camp_lv1")
	gs.day_number = 4
	camp.hire_up_to_target(false)
	camp._sync_level(false)
	await wait(1.0)
	await shot("raid_02_camp_lv2")
	hud(true)

	# 2) Night 4: the first thief leaves his door (the one warning of the night).
	set_plot(plot, BLOOMING)
	place(player, Vector2(820, 905))
	for m in camp.minions:
		m.set_physics_process(false)  # (his own minions stay home in these shots)
	tm.advance_phase()
	await wait(4.2)  # the NIGHT banner fades
	tm.time_left = 45.0
	var thief_a = raid.spawn_thief()
	await wait(1.0)
	await shot("raid_03_thief_warning")

	# 3) Thieves in your field: one bends over a bloom, a stomper hops on a plant.
	place(player, Vector2(520, 880))
	var thief_b = raid.spawn_thief(false, plot.global_position + Vector2(170, 30))
	var stomper = raid.spawn_thief(true, plot.global_position + Vector2(20, 130))
	await wait_until(func() -> bool: return thief_b.night_job.state == JOB_WORK, 8.0)
	await wait(0.5)
	await shot("raid_04_thieves_in_field")
	# One heads home with a full sack (the bundle over his head).
	await wait_until(func() -> bool: return thief_b.night_job.state == JOB_HOME and thief_b.night_job.carried > 0, 10.0)
	await wait(0.6)
	await shot("raid_05_thief_carrying")
	# Knocked out (in the open, so the house does not hide it): the flowers drop as a pickup.
	thief_b.global_position = player.global_position + Vector2(-150, 60)
	await wait(0.1)
	thief_b.take_damage(9999, player)
	await wait(0.9)
	await shot("raid_06_thief_ko_bundle")
	for thief in raid.get_thieves():
		thief.take_damage(9999, player)
	await wait(1.5)
	tm.time_left = 45.0

	# 4) A raider of the wave goes for the fields first.
	set_plot(plot, GROWING)
	waves.night = 4
	waves.plan = waves.make_plan(4, 2)
	place(player, Vector2(700, 905))  # (he gives up the plants when you come close)
	var grunt = waves.spawn_raider(&"grunt", 1, plot.global_position + Vector2(140, 60))
	await wait_until(func() -> bool: return grunt.field_job != null and grunt._windup > 0.0, 8.0)
	await wait(0.3)
	await shot("raid_07_field_raider_stomping")
	grunt.vanish()
	await wait(0.5)
	tm.time_left = 45.0

	# 5) The Spore Sentry: the laser tell, then blue shots.
	var sentry = camp.get_node("Lv2Sentry")
	var hut1 = camp.get_node("Hut1")
	var hut2 = camp.get_node("Hut2")
	place(player, sentry.global_position + Vector2(150, 40))
	await wait_until(func() -> bool: return sentry.is_aiming(), 4.0)
	await wait(0.55)
	await shot("raid_08_sentry_aims")
	await wait_until(func() -> bool:
		for b in camp.get_children():  # (its bullets are the camp's children)
			if b.get("weapon_id") == &"blue_spore_sentry":
				return true
		return false, 3.0)
	await wait(0.1)
	await shot("raid_09_sentry_fires")
	sentry.armed_override = 0
	await wait(1.0)
	tm.time_left = 45.0

	# 6) His huts take damage, burn, and fall: loot + a ruin.
	place(player, hut1.global_position + Vector2(95, 45))
	hut1.take_damage(int(hut1.get_max_hp() * 0.45), player)
	hut2.take_damage(int(hut2.get_max_hp() * 0.8), player)
	await wait(1.2)
	await shot("raid_10_huts_damaged")
	hut1.take_damage(99999, player)
	await wait(0.3)
	await shot("raid_11_hut_wrecked")
	sentry.take_damage(99999, player)
	await wait(2.0)
	await shot("raid_12_ruins_night")

	# 7) The next day the ruins are still there; two dawns later they stand again,
	#    and his village keeps growing: Lv 3, 4, 5.
	hud(false)
	place(player, VILLAGE_VIEW)
	for m in camp.minions:
		m.set_physics_process(true)
	for step in [[5, "raid_13_ruins_by_day"], [7, "raid_14_camp_lv3_rebuilt"], [10, "raid_15_camp_lv4"], [13, "raid_16_camp_lv5"]]:
		gs.day_number = step[0]
		tm.phase = 0  # DAY, without the dawn-only effects (like loading a save)
		tm.time_left = 60.0
		tm.begin()
		await wait(1.5)
		await shot(step[1])
	hud(true)

	sm.delete_save()
	await wait(2.0)
	quit(0)
