extends SceneTree
## v0.10 [RIVAL] look check: the neighbor's schemes and the new bosses.
## Trample trip (ring + hop, stomp, interrupted), the door (knock, burst, fight in your
## house, following you out), the ambush in his house (hint at his door, the rattling
## table, the pounce, the win), Flower Snack, the dawn shopping message, hired thugs,
## MEGA BLUE's leap and barrage, MEGA MOLD. Needs a real display (xvfb):
##   xvfb-run -a -s "-screen 0 1920x1080x24" godot --rendering-driver opengl3 --fixed-fps 30 \
##       --path . -s res://tests/shots/v10_rival.gd -- <output_folder>
## Same autoload caveat as smoke_test.gd: no class names that use autoloads.

const SPOT := Vector2(600, 760)
const CHASE := 3
const MARCH := 1

var out_dir := "user://screenshots_v10_rival"
var gs: Node
var tm: Node
var events: Node
var main: Node
var ysort: Node
var player
var neighbor
var duel
var schemes
var director
var beats: Array[StringName] = []
var cues: Array[StringName] = []
## Second argument "boss": only the blood moon part (the pass is slow on a busy machine).
var only := ""


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		out_dir = args[0]
	if args.size() > 1:
		only = args[1]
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


## Waits (up to max_sec) until cond() is true.
func wait_until(cond: Callable, max_sec: float) -> bool:
	var t := 0.0
	while t < max_sec:
		if cond.call():
			return true
		await physics_frame
		t += 1.0 / 60.0
	return cond.call()


func wait_beat(kind: StringName, max_sec: float = 6.0) -> bool:
	return await wait_until(func() -> bool: return beats.has(kind), max_sec)


func place(pos: Vector2, aim: Vector2 = Vector2.RIGHT) -> void:
	if player.current_interior != null:
		player.enter_area(null, pos)
	player.global_position = pos
	player._knockback = Vector2.ZERO
	player.velocity = Vector2.ZERO
	player.aim = aim.normalized()
	player.sprite.flip_h = aim.x < 0.0
	player.health.setup(5000)
	player.camera.reset_smoothing()


## The neighbor at `pos` in `state`, no scheme, every trick cooled down.
func stage(pos: Vector2, state: int) -> void:
	schemes.cancel()
	duel.reset()
	neighbor._cancel_gun(false)
	if neighbor._windup > 0.0:
		neighbor._windup = 0.0
		neighbor._windup_target = null
		neighbor._reset_windup_look(false)
	neighbor._knockback = Vector2.ZERO
	neighbor._detour_time = 0.0
	neighbor.global_position = pos
	neighbor.state = state
	neighbor._chase_target = null
	neighbor._attack_cooldown = 99.0
	neighbor._gun_cooldown = 99.0
	duel._lunge_cooldown = 99.0
	duel._bomb_cooldown = 99.0
	duel._gap = 0.0
	neighbor.health.setup(gs.get_neighbor_max_hp())
	beats.clear()


func _run() -> void:
	gs = root.get_node("GameState")
	tm = root.get_node("TimeManager")
	events = root.get_node("Events")
	root.size = Vector2i(1920, 1080)
	root.get_node("Medals").persist = false
	root.get_node("SaveManager").clear_pending()
	gs.reset()
	tm.reset()
	root.get_node("Progress").paused = true
	Fx.hit_stop_enabled = false
	change_scene_to_file("res://scenes/main/main.tscn")
	await wait(0.8)
	main = current_scene
	ysort = main.get_node("Overworld/YSort")
	player = get_first_node_in_group("player")
	neighbor = get_first_node_in_group("enemy")
	duel = neighbor.get_node("Duel")
	schemes = neighbor.schemes
	director = main.get_node("Rival")
	director.enabled_override = 0
	main.get_node("Fun").auto_events = false
	main.get_node("Mayhem").drop_chance_override = 0.0
	main.get_node("Waves").enabled_override = 0
	gs.neighbor_dodge_chance_override = 0.0
	events.rival_scheme.connect(func(kind: StringName, _p: Vector2) -> void: beats.append(kind))
	events.mayhem_cue.connect(func(kind: StringName, _p: Vector2) -> void: cues.append(kind))
	gs.day_number = 2
	tm.advance_phase()
	await wait(0.2)
	if tm.is_day():
		tm.advance_phase()
	tm.time_left = 45.0
	await wait(0.6)
	if only != "boss":
		await _schemes_part()
	var ok: bool = await _boss_part()
	gs.rival_boss_moves_override = -1
	gs.neighbor_dodge_chance_override = -1.0
	root.get_node("SaveManager").delete_save()
	await wait(0.3)
	quit(0 if ok else 1)


func _schemes_part() -> void:
	# 1) The trample trip: ring + hop over a plant (the tell), the stomp, a hit stops it.
	var plot = get_first_node_in_group("red_plot")
	for i in plot.spots.size():
		plot.spots[i].stage = [5, 5, 4, 5, 3, 5, 4, 5][i % 8]
		plot.spots[i]._refresh_visual(false)
	place(plot.global_position + Vector2(-170, -40))
	stage(plot.global_position + Vector2(40, -120), MARCH)
	schemes.start_trample(3)
	await wait_until(func() -> bool: return schemes.get_scheme_name() == "TRAMPLE_STOMP", 6.0)
	await wait(0.42)
	await shot("v10_rival_01_trample_tell")
	await wait_beat(&"trample", 2.0)
	await wait(0.1)
	await shot("v10_rival_02_trample_stomp")
	beats.clear()
	await wait_until(func() -> bool: return schemes.get_scheme_name() == "TRAMPLE_STOMP", 6.0)
	await wait(0.3)
	neighbor.take_damage(5, player)
	neighbor._attack_cooldown = 99.0
	await wait(0.25)
	await shot("v10_rival_03_trample_interrupted")
	await wait(0.8)

	# 2) The door: you are in your house, he bangs on the door, bursts in, fights, follows you out.
	var room = ysort.get_node("RedHouseInterior")
	stage(room.get_exit_position() + Vector2(110, -6), MARCH)
	player.enter_area(room, room.get_entry_position() + Vector2(-120, -50))
	player.health.setup(5000)
	player.camera.reset_smoothing()
	await wait(0.2)
	schemes.follow_into(room)
	await wait_beat(&"door_knock", 6.0)
	await wait(0.7)
	await shot("v10_rival_04_door_knock")
	await wait_beat(&"door_burst", 3.0)
	await wait(0.12)
	await shot("v10_rival_05_door_burst")
	neighbor._attack_cooldown = 0.0
	await wait_until(func() -> bool: return neighbor._windup > 0.0, 4.0)
	await wait(0.15)
	await shot("v10_rival_06_indoor_fight")
	neighbor._attack_cooldown = 99.0
	await wait(0.6)
	player.enter_area(null, room.get_exit_position() + Vector2(-110, -8))
	player.camera.reset_smoothing()
	await wait_beat(&"door_leave", 3.0)
	await wait(0.1)
	await shot("v10_rival_07_follows_you_out")
	await wait(0.5)

	# 3) The ambush: he slips into his own house (a message, his door says so), the table
	#    rattles when you come close, he pounces, you win.
	var blue = ysort.get_node("BlueHouseInterior")
	var out: Vector2 = blue.get_exit_position()
	place(out + Vector2(-150, -10))
	stage(out + Vector2(130, -6), MARCH)
	await wait(0.2)
	schemes.start_lurk(blue, 40.0)
	await wait_beat(&"lurk", 6.0)
	player.global_position = out + Vector2(0, -6)
	player.camera.reset_smoothing()
	await wait(0.6)
	await shot("v10_rival_08_lurk_hint")
	player.enter_area(blue, blue.get_entry_position())
	player.camera.reset_smoothing()
	await wait(0.7)
	await shot("v10_rival_09_too_quiet")
	player.global_position = neighbor.global_position + Vector2(105, 80)
	player.camera.reset_smoothing()
	await wait_beat(&"ambush_tell", 2.0)
	await wait(0.5)
	await shot("v10_rival_10_ambush_tell")
	await wait_beat(&"ambush", 2.0)
	await wait(0.28)
	await shot("v10_rival_11_pounce")
	await wait_until(func() -> bool: return schemes.get_scheme_name() == "INDOORS", 2.0)
	await wait(0.1)
	await shot("v10_rival_12_pounce_landing")
	neighbor.note_hit(Vector2.LEFT, 1.0)
	neighbor.take_damage(99999, player)
	await wait(0.3)
	await shot("v10_rival_13_ambush_won")
	place(SPOT)
	await wait_until(func() -> bool: return neighbor.visible and not neighbor.is_knocked_out(), 12.0)

	# 4) Flower Snack: badly hurt, he stops and munches.
	gs.get_extra(&"rival")["levels"] = {"trick": 1}
	place(SPOT)
	stage(SPOT + Vector2(150, -6), CHASE)
	schemes.on_respawned()
	neighbor.take_damage(int(neighbor.health.max_health * 0.7), null)
	await wait_beat(&"snack_start", 2.0)
	await wait(0.55)
	await shot("v10_rival_14_flower_snack")
	await wait_beat(&"snack", 2.0)
	await wait(0.15)
	await shot("v10_rival_15_snack_heal")
	neighbor._reset_stats()
	await wait(0.5)

	# 5) Dawn: he goes shopping and you are told.
	director.enabled_override = 1
	director.ambush_chance_override = 0.0
	gs.get_extra(&"rival")["coins"] = 80.0
	place(SPOT)
	stage(SPOT + Vector2(400, 0), MARCH)
	tm.advance_phase()
	await wait(GameConfig.RIVAL_ANNOUNCE_DELAY_SEC + 0.7)
	await shot("v10_rival_16_dawn_purchase")
	print("announcement: ", director.last_announcement)

	# 6) Hired Thugs at nightfall.
	gs.get_extra(&"rival")["levels"]["minions"] = 2
	place(neighbor.home_position + Vector2(-190, 50))
	tm.advance_phase()
	tm.time_left = 45.0
	await wait(0.7)
	await shot("v10_rival_17_hired_thugs")
	director.enabled_override = 0
	gs.get_extra(&"rival")["levels"].erase("minions")
	director._spawn_thugs()
	await wait(0.3)


func _boss_part() -> bool:
	# 7) Blood moon: MEGA BLUE with both new moves.
	tm.advance_phase()
	await wait(0.3)
	gs.day_number = 5
	gs.rival_boss_moves_override = 2
	tm.advance_phase()
	tm.time_left = 70.0
	if not await wait_until(func() -> bool: return neighbor.boss != null, 15.0):
		push_error("MEGA BLUE never showed up")
		return false
	var brain = neighbor.boss
	neighbor.global_position = Vector2(1620, 760)
	neighbor._knockback = Vector2.ZERO
	place(Vector2(1400, 800))
	await wait(GameConfig.BOSS_INTRO_UI_DELAY_SEC + 1.2)
	await shot("v10_rival_18_boss_new_move")
	# The leap: ring on you, in the air, the landing.
	await wait_until(func() -> bool: return brain.get_move_name() == "FIGHT", 4.0)
	neighbor.global_position = Vector2(1700, 740)
	neighbor._knockback = Vector2.ZERO
	place(Vector2(1400, 800))
	brain.force_move(&"leap")
	await wait_until(func() -> bool: return brain.get_move_name() == "LEAP_WINDUP", 3.0)
	await wait(0.75)
	await shot("v10_rival_19_leap_tell")
	await wait_until(func() -> bool: return brain.get_move_name() == "LEAP", 3.0)
	await wait(0.24)
	await shot("v10_rival_20_leap_air")
	cues.clear()
	await wait_until(func() -> bool: return cues.has(&"leap"), 3.0)
	await wait(0.08)
	await shot("v10_rival_21_leap_landing")
	# The barrage: the shout, the bombs with their rings, the blasts.
	await wait_until(func() -> bool: return brain.get_move_name() == "FIGHT", 4.0)
	neighbor.global_position = Vector2(1720, 740)
	neighbor._knockback = Vector2.ZERO
	place(Vector2(1380, 800))
	brain.force_move(&"barrage")
	await wait_until(func() -> bool: return brain.get_move_name() == "BARRAGE_WINDUP", 3.0)
	await wait(0.45)
	await shot("v10_rival_22_barrage_tell")
	await wait_until(func() -> bool: return brain.get_move_name() == "RECOVER", 4.0)
	await wait(0.3)
	await shot("v10_rival_23_barrage_bombs")
	await wait(1.15)
	await shot("v10_rival_24_barrage_blasts")
	await wait(1.5)

	# 8) MEGA MOLD (the variant): his look, his name on the boss bar, his barrage.
	await wait_until(func() -> bool: return brain.get_move_name() == "FIGHT", 4.0)
	brain.boss_kind = &"mega_mold"
	brain._announce(0.0)
	neighbor.global_position = Vector2(1600, 750)
	neighbor._knockback = Vector2.ZERO
	place(Vector2(1400, 800))
	await wait(0.9)
	await shot("v10_rival_25_mega_mold")
	neighbor.global_position = Vector2(1720, 740)
	place(Vector2(1380, 800))
	brain.force_move(&"barrage")
	await wait_until(func() -> bool: return brain.get_move_name() == "BARRAGE", 4.0)
	await wait(0.5)
	await shot("v10_rival_26_mold_barrage")
	await wait(2.2)
	if not neighbor.is_knocked_out():
		neighbor.note_hit(Vector2.RIGHT, 1.0)
		neighbor.take_damage(999999, player)
	await wait(0.4)
	await shot("v10_rival_27_mold_down")
	return true
