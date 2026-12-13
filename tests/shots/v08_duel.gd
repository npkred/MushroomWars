extends SceneTree
## v0.8 [DUEL] look check: the neighbor's new tricks and the difficulty row.
## Lunge tell (lane on the ground), spore bomb (ring while it flies/fuses), dodge
## roll vs a pistol shot, rage (red + steam), combo follow-up, and the settings panel
## with the DIFFICULTY row. Needs a real display (xvfb):
##   xvfb-run -a -s "-screen 0 1920x1080x24" godot --rendering-driver opengl3 --fixed-fps 30 \
##       --path . -s res://tests/shots/v08_duel.gd -- <output_folder>
## Same autoload caveat as smoke_test.gd: no class names that use autoloads.

const SPOT := Vector2(600, 760)
const CHASE := 3
const MARCH := 1

var out_dir := "user://screenshots_v08_duel"
var gs: Node
var tm: Node
var events: Node
var main: Node
var player
var neighbor
var duel
var tactics: Array[StringName] = []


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


func place(pos: Vector2, aim: Vector2 = Vector2.RIGHT) -> void:
	player.global_position = pos
	player._knockback = Vector2.ZERO
	player.velocity = Vector2.ZERO
	player.aim = aim.normalized()
	player.sprite.flip_h = aim.x < 0.0
	player.health.setup(5000)
	player.camera.reset_smoothing()


func equip(id: StringName) -> void:
	gs.equip_weapon(id)
	player._swap_left = 0.0
	player.refill_ammo()
	await wait(0.15)


## The neighbor at `offset` from the player in `state`, every trick cooled down.
func stage(offset: Vector2, state: int) -> void:
	duel.reset()
	neighbor._cancel_gun(false)
	if neighbor._windup > 0.0:  # (quietly: no "INTERRUPTED!" in the picture)
		neighbor._windup = 0.0
		neighbor._windup_target = null
		neighbor._reset_windup_look(false)
	neighbor._knockback = Vector2.ZERO
	neighbor._detour_time = 0.0
	neighbor.global_position = player.global_position + offset
	neighbor.state = state
	neighbor._chase_target = null
	neighbor._attack_cooldown = 99.0
	neighbor._gun_cooldown = 99.0
	duel._lunge_cooldown = 99.0
	duel._bomb_cooldown = 99.0
	duel._dodge_cooldown = 0.0
	duel._gap = 0.0
	neighbor.health.setup(gs.get_neighbor_max_hp())
	tactics.clear()


func wait_for(kind: StringName, max_sec: float = 2.0) -> bool:
	var t := 0.0
	while not tactics.has(kind) and t < max_sec:
		await physics_frame
		t += 1.0 / 30.0
	return tactics.has(kind)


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
	player = get_first_node_in_group("player")
	neighbor = get_first_node_in_group("enemy")
	duel = neighbor.get_node("Duel")
	main.get_node("Fun").auto_events = false
	main.get_node("Mayhem").drop_chance_override = 0.0
	main.get_node("Waves").enabled_override = 0
	gs.add_coins(5000)
	gs.add_wood(500)
	gs.upgrade_village()
	gs.buy_weapon(&"pistol")
	gs.neighbor_dodge_chance_override = 0.0
	events.neighbor_tactic.connect(func(kind: StringName, _p: Vector2) -> void: tactics.append(kind))
	gs.day_number = 2
	tm.advance_phase()
	await wait(0.2)
	if tm.is_day():
		tm.advance_phase()
	tm.time_left = 45.0
	await wait(0.6)

	# 1) The lunge tell: he crouches, the lane shows where he'll dash.
	await equip(&"fists")
	place(SPOT, Vector2.RIGHT)
	stage(Vector2(190, -10), CHASE)
	duel._lunge_cooldown = 0.0
	await wait_for(&"lunge_windup")
	await wait(0.22)
	await shot("v08_01_lunge_telegraph")
	await wait(0.8)

	# 2) The spore bomb: thrown at you, its ring fills while the fuse burns.
	place(SPOT, Vector2.RIGHT)
	stage(Vector2(330, -30), MARCH)
	duel._bomb_cooldown = 0.0
	await wait_for(&"bomb_throw")
	neighbor._attack_cooldown = 99.0
	await wait(0.95)
	await shot("v08_02_spore_bomb")
	await wait(2.4)  # the blast and its smoke clear

	# 3) The dodge roll: you shoot, he rolls out of the line.
	await equip(&"pistol")
	place(SPOT, Vector2.RIGHT)
	stage(Vector2(240, 0), CHASE)
	neighbor._attack_cooldown = 5.0
	gs.neighbor_dodge_chance_override = 1.0
	await wait(0.1)
	place(SPOT, neighbor.global_position - SPOT)
	player._attack_cooldown = 0.0
	player.attack()
	await wait_for(&"dodge", 1.0)
	await wait(0.14)
	await shot("v08_03_dodge_roll")
	gs.neighbor_dodge_chance_override = 0.0
	await wait(0.8)

	# 4) Combo: a wound-up hit, then the quick follow-up swing.
	await equip(&"fists")
	place(SPOT, Vector2.RIGHT)
	stage(Vector2(40, 0), CHASE)
	neighbor._start_windup(player)
	await wait_for(&"combo", 1.5)
	await wait(0.05)
	await shot("v08_04_combo")
	await wait(1.0)

	# 5) Rage: below 40% HP he goes red, steams and speeds up.
	place(SPOT, Vector2.RIGHT)
	stage(Vector2(150, 0), CHASE)
	neighbor._attack_cooldown = 5.0
	neighbor.take_damage(int(neighbor.health.max_health * 0.65), null)
	await wait(0.45)
	await shot("v08_05_rage")
	neighbor._reset_stats()
	await wait(0.5)

	# 6) The settings panel with the DIFFICULTY row (HARD picked).
	var hud: Node = main.get_node("HUD")
	hud._toggle_pause()
	await wait(0.4)
	hud.get_node("%SettingsButton").pressed.emit()
	await wait(0.6)
	var panel: Node = hud._popup_layer.get_child(0) if hud._popup_layer else null
	if panel:
		panel.difficulty_buttons[2].pressed.emit()
		await wait(0.3)
		await shot("v08_06_settings_difficulty")
		panel.difficulty_buttons[1].pressed.emit()
		panel.close()
	await wait(0.3)
	hud._toggle_pause()
	gs.set_difficulty(1)
	gs.neighbor_dodge_chance_override = -1.0
	await wait(0.3)
	quit()
