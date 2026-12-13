extends SceneTree
## Screenshots of the v0.7 G1 Guns stream: every gun mid-fire at night (flash,
## tracers, casings, impacts), the rocket in flight, the explosion (fireball,
## mushroom cloud, scorch), reloads, and guns in hand by day. Needs a display (xvfb):
##   xvfb-run -a -s "-screen 0 1920x1080x24" godot --fixed-fps 30 --rendering-driver opengl3 --path . \
##       -s res://tests/shots/g1_guns.gd -- <output_folder>
## Same autoload caveat as smoke_test.gd: no class names that use autoloads.
## Shots freeze time (Engine.time_scale = 0) the moment a gun fires, so the
## 50 ms muzzle flash is in the picture. Run it with `--fixed-fps 30` (after
## the binary): xvfb renders slowly, and in real time one frame can be longer
## than the moments the script waits for.

var out_dir := "user://screenshots_g1"
var player
var neighbor
var events: Node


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


func wait(sec: float) -> void:
	await create_timer(sec, true, false, true).timeout


func place(pos: Vector2, aim: Vector2 = Vector2.RIGHT) -> void:
	player.global_position = pos
	player._knockback = Vector2.ZERO
	player.aim = aim.normalized()
	player.sprite.flip_h = aim.x < 0.0
	player.health.heal_full()
	player.camera.reset_smoothing()


## The neighbor stands still at `pos` (full HP so he doesn't get KO'd).
func pin_neighbor(pos: Vector2) -> void:
	neighbor.global_position = pos
	neighbor._knockback = Vector2.ZERO
	neighbor.health.current_health = neighbor.health.max_health


func equip(id: StringName) -> void:
	root.get_node("GameState").equip_weapon(id)
	player._swap_left = 0.0
	player.refill_ammo()
	await wait(0.15)


## Holds the trigger for `hold` seconds (re-pulling for semi-autos), then
## freezes time `extra` seconds after the next shot and takes the screenshot.
func fire_shot(name: String, hold: float, extra: float = 0.0, automatic: bool = true) -> void:
	if automatic:
		Input.action_press(&"attack")
	var t := 0.0
	while t < hold:
		if not automatic:
			player.attack()
		await wait(0.05)
		t += 0.05
	if not automatic:
		player._attack_cooldown = 0.0
		player.attack()
	await events.gun_fired
	# _gun_feedback runs right after the signal: grab the flash state before
	# this frame's _process (its delta was computed before any freeze).
	await process_frame
	var look := [player._flash_left, player.muzzle_flash.visible, player.muzzle_light.energy, player._gun_recoil]
	if extra > 0.0:
		await wait(extra)
	await freeze()
	player._flash_left = look[0]
	player.muzzle_flash.visible = look[1]
	player.muzzle_light.energy = look[2]
	player.muzzle_light.enabled = look[2] > 0.02
	player._gun_recoil = look[3]
	await shot(name)
	await resume()
	Input.action_release(&"attack")


## Stops time (from the next frame on: the current frame's delta is already set).
func freeze() -> void:
	Engine.time_scale = 0.0
	await process_frame
	await process_frame


## Time runs again (one frame later: the current frame's delta is already set).
func resume() -> void:
	Engine.time_scale = 1.0
	await process_frame


func _run() -> void:
	var gs: Node = root.get_node("GameState")
	var tm: Node = root.get_node("TimeManager")
	var sm: Node = root.get_node("SaveManager")
	events = root.get_node("Events")
	root.size = Vector2i(1920, 1080)
	sm.clear_pending()
	gs.reset()
	tm.reset()
	root.get_node("Progress").paused = true
	root.get_node("Arcade").paused = true
	gs.crit_chance_override = 0.0
	Fx.hit_stop_enabled = false
	change_scene_to_file("res://scenes/main/main.tscn")
	await wait(0.5)
	current_scene.get_node("Mayhem").drop_chance_override = 0.0
	player = get_first_node_in_group("player")
	neighbor = get_first_node_in_group("enemy")
	player.aim_assist = false
	gs.coins = 1000000
	gs.wood = 1000000
	while gs.upgrade_village():
		pass
	for id in [&"pistol", &"shotgun", &"smg", &"rifle", &"rocket", &"minigun"]:
		gs.buy_weapon(id)

	# Day: guns in hand (the open meadow east of his farm; the DAY banner gone).
	await equip(&"shotgun")
	place(Vector2(1400, 760), Vector2(1, 0.35))
	await wait(3.0)
	await shot("g1_01_day_shotgun")
	await equip(&"minigun")
	place(Vector2(1400, 760), Vector2(-1, -0.6))
	await wait(0.6)
	await shot("g1_02_day_minigun_up")

	# Night 3 (his minions are out).
	gs.day_number = 3
	tm.advance_phase()
	tm.time_left = 90.0
	await wait(3.0)  # the NIGHT banner fades
	neighbor.set_physics_process(false)
	var spot := Vector2(1380, 770)
	var target := spot + Vector2(230, -10)

	# 1) Pistol: a few shots in a row.
	await equip(&"pistol")
	place(spot)
	pin_neighbor(target)
	await wait(0.4)
	await fire_shot("g1_03_pistol", 0.5, 0.0, false)
	await wait(0.6)

	# 2) Shotgun blast (pellets halfway).
	await equip(&"shotgun")
	place(spot)
	pin_neighbor(target)
	await wait(0.3)
	await fire_shot("g1_04_shotgun", 0.0, 0.05, false)
	await wait(0.9)

	# 3) SMG spray (casings piling up).
	await equip(&"smg")
	place(spot)
	pin_neighbor(target)
	await wait(0.3)
	await fire_shot("g1_05_smg", 0.9)
	await wait(0.4)

	# 4) Rifle: the slug trail.
	await equip(&"rifle")
	place(spot)
	pin_neighbor(target)
	await wait(0.3)
	await fire_shot("g1_06_rifle", 0.0, 0.07, false)
	await wait(0.9)

	# 5) Minigun at full spin.
	await equip(&"minigun")
	place(spot)
	pin_neighbor(target)
	await wait(0.3)
	await fire_shot("g1_07_minigun", 1.3)
	await wait(0.5)

	# 6) Aim assist lock-on (keyboard aim) + a shotgun aimed down-left.
	player.aim_assist = true
	await equip(&"smg")
	place(spot, Vector2(1, 0.1))
	pin_neighbor(spot + Vector2(200, 50))
	await wait(0.4)
	await shot("g1_14_aim_assist")
	player.aim_assist = false
	await equip(&"shotgun")
	place(spot + Vector2(100, -60), Vector2(-0.7, 0.7))
	await wait(0.3)
	await fire_shot("g1_15_shotgun_down", 0.0, 0.03, false)
	await wait(0.6)

	# 7) Rocket: in flight, then the explosion (fireball, mushroom cloud, scorch).
	await equip(&"rocket")
	place(spot + Vector2(-120, 0))
	pin_neighbor(spot + Vector2(150, 0))
	await wait(0.3)
	await fire_shot("g1_08_rocket_flight", 0.0, 0.12, false)
	await events.explosion
	await wait(0.08)
	await freeze()
	await shot("g1_09_explosion_fireball")
	await resume()
	await wait(0.55)
	await freeze()
	await shot("g1_10_explosion_cloud")
	await resume()
	await wait(1.2)
	await shot("g1_11_explosion_scorch")

	# 8) Reloads (pistol twirl, rifle dip) with the reload bar.
	await equip(&"pistol")
	place(spot)
	await wait(0.3)
	player._mags[&"pistol"] = 0
	player.reload()
	await wait(0.32)
	await freeze()
	await shot("g1_12_reload_pistol")
	await resume()
	await wait(1.0)
	await equip(&"rifle")
	place(spot, Vector2(-1, 0.2))
	await wait(0.3)
	player._mags[&"rifle"] = 0
	player.reload()
	await wait(0.6)
	await freeze()
	await shot("g1_13_reload_rifle")
	await resume()

	neighbor.set_physics_process(true)
	Engine.time_scale = 1.0
	sm.delete_save()
	quit(0)
