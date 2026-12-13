extends RefCounted
## v0.7 G1 Guns: hotbar slots, ammo per gun, reload (R + auto), automatic fire,
## minigun spin-up, shotgun pellets, rifle pierce, rocket explosions, the day
## rule, aim assist, no shooting with a menu open, dawn refill, gun stats.
## (No Player type hints: -s scripts compile before the autoloads exist.)

## An open spot east of the blue farm: nothing solid in the line of fire.
const SPOT := Vector2(1400, 760)

var t
var player
var counts := {}


func run(runner) -> void:
	t = runner
	await t.new_game()
	var gs: Node = t.root.get_node("GameState")
	var tm: Node = t.root.get_node("TimeManager")
	var ev: Node = t.root.get_node("Events")
	player = t.get_first_node_in_group("player")
	var neighbor = t.get_first_node_in_group("enemy")
	neighbor.set_physics_process(false)
	neighbor.global_position = SPOT + Vector2(0, 200)
	player.aim_assist = false

	ev.gun_fired.connect(func(_id: StringName, pos: Vector2, _team: int) -> void:
		_count(&"fired")
		# (stays connected after this section: the player may be gone by then)
		if is_instance_valid(player) and Combat.is_player_shot(t.root.get_tree(), pos) \
				and pos.distance_to(player.global_position) > 8.0:
			_count(&"player_shot_at_muzzle"))
	ev.reload_started.connect(func(_id: StringName, _sec: float) -> void: _count(&"reload_started"))
	ev.reload_finished.connect(func(_id: StringName) -> void: _count(&"reload_finished"))
	ev.ammo_changed.connect(func(_id: StringName, _in: int, _size: int, _r: bool) -> void: _count(&"ammo"))
	ev.explosion.connect(func(_pos: Vector2, radius: float, _team: int) -> void:
		_count(&"explosion")
		counts[&"radius"] = radius)
	ev.sfx_cue.connect(func(kind: StringName, _pos: Vector2) -> void: _count(kind))

	# Buy every gun (Town Hall to the top first).
	gs.coins = 1000000
	gs.wood = 1000000
	while gs.upgrade_village():
		pass
	for id in WeaponCatalog.SLOTS:
		t.check(gs.buy_weapon(id), "buy the %s" % id)

	# Hotbar slots 1-6 (+ the same key again = the weapon you had before).
	t.check(WeaponCatalog.SLOTS.size() == 6 and WeaponCatalog.get_slot_of(&"rifle") == 4, "six gun slots, rifle on 4")
	player.select_slot(1)
	t.check(gs.equipped_weapon == &"pistol", "slot 1 = pistol")
	counts.erase(&"weapon_swap")
	player.select_slot(2)
	t.check(gs.equipped_weapon == &"shotgun" and counts.get(&"weapon_swap", 0) == 1, "slot 2 = shotgun (swap cue)")
	player.select_slot(2)
	t.check(gs.equipped_weapon == &"pistol", "same slot again switches back")
	var ammo_events: int = counts.get(&"ammo", 0)
	t.check(ammo_events > 0, "swapping emits ammo_changed")

	# Ammo per gun: shots use the magazine, swapping keeps it.
	tm.advance_phase()  # night
	await t.wait_frames(2)
	var pistol = WeaponCatalog.get_by_id(&"pistol")
	var pistol_mag: int = gs.get_magazine_size(pistol)
	t.check(player.has_gun_out() and player.get_ammo() == pistol_mag, "pistol starts full")
	_place(SPOT)
	for i in 3:
		await _fire()
	t.check(counts.get(&"fired", 0) == 3, "three trigger pulls = three shots")
	t.check(counts.get(&"player_shot_at_muzzle", 0) == 3, "listeners know the player's shots (gun_fired at the muzzle)")
	t.check(player.get_ammo(&"pistol") == pistol_mag - 3, "each shot uses a round")
	player.select_slot(3)
	await t.wait_frames(2)
	var smg = WeaponCatalog.get_by_id(&"smg")
	t.check(player.get_ammo() == gs.get_magazine_size(smg), "the SMG has its own full magazine")
	player.select_slot(1)
	t.check(player.get_ammo() == pistol_mag - 3, "the pistol magazine was kept while swapping")

	# Reload with R.
	counts.erase(&"reload_started")
	counts.erase(&"reload_finished")
	player._unhandled_input(_action(&"reload", true))
	t.check(player.is_reloading() and counts.get(&"reload_started", 0) == 1, "R reloads (reload_started)")
	var fired_before: int = counts.get(&"fired", 0)
	counts.erase(&"dry_fire")
	await _fire()
	t.check(counts.get(&"fired", 0) == fired_before and counts.get(&"dry_fire", 0) == 1, "no shot while reloading (dry fire click)")
	await t.wait_sec(gs.get_reload_sec(pistol) + 0.15)
	t.check(not player.is_reloading() and counts.get(&"reload_finished", 0) == 1, "reload_finished")
	t.check(player.get_ammo() == pistol_mag, "magazine full after the reload")
	t.check(not player.reload(), "a full gun doesn't reload")

	# Auto reload when the last round goes.
	player._mags[&"pistol"] = 1
	counts.erase(&"reload_started")
	await _fire()
	t.check(player.get_ammo() == 0 and player.is_reloading() and counts.get(&"reload_started", 0) == 1, "empty magazine reloads by itself")
	player.refill_ammo()
	t.check(not player.is_reloading() and player.get_ammo() == pistol_mag, "refill_ammo() fills every gun")

	# Semi-auto: holding the button fires once.
	_place(SPOT)
	fired_before = counts.get(&"fired", 0)
	Input.action_press(&"attack")
	await _fire()
	await t.wait_sec(0.6)
	Input.action_release(&"attack")
	t.check(counts.get(&"fired", 0) == fired_before + 1, "holding a semi-auto gun fires once")

	# Automatic: hold to keep firing.
	player.select_slot(3)
	player._swap_left = 0.0
	await t.wait_frames(2)
	_place(SPOT)
	fired_before = counts.get(&"fired", 0)
	var smg_before: int = player.get_ammo()
	Input.action_press(&"attack")
	await t.wait_sec(0.5)
	Input.action_release(&"attack")
	var auto_shots: int = counts.get(&"fired", 0) - fired_before
	t.check(auto_shots >= 4, "holding the SMG keeps firing (%d shots)" % auto_shots)
	t.check(player.get_ammo() == smg_before - auto_shots, "every automatic shot uses a round")
	await t.wait_sec(0.2)
	t.check(counts.get(&"fired", 0) - fired_before == auto_shots, "letting go stops the SMG")

	# Minigun: spin up first, then fire.
	player.select_slot(6)
	player._swap_left = 0.0
	_place(SPOT)
	counts.erase(&"minigun_spin")
	fired_before = counts.get(&"fired", 0)
	Input.action_press(&"attack")
	await t.wait_sec(0.25)
	t.check(counts.get(&"fired", 0) == fired_before and counts.get(&"minigun_spin", 0) == 1, "the minigun spins up before it fires")
	await t.wait_sec(0.6)
	Input.action_release(&"attack")
	t.check(counts.get(&"fired", 0) > fired_before + 2, "then it fires non-stop")
	var minigun = WeaponCatalog.get_by_id(&"minigun")
	t.check(gs.get_move_speed_with(minigun) < gs.get_player_speed(), "the minigun slows you down")
	await t.wait_sec(0.2)

	# Shotgun: one shot = 7 pellets, each with the per-pellet damage.
	player.select_slot(2)
	await t.wait_frames(2)
	_place(SPOT)
	var shotgun = WeaponCatalog.get_by_id(&"shotgun")
	var bullets: Array = []
	var on_added := func(node: Node) -> void:
		if node is Bullet:
			bullets.append(node)
	t.node_added.connect(on_added)
	await _fire()
	t.node_added.disconnect(on_added)
	t.check(bullets.size() == shotgun.pellets and shotgun.pellets == 7, "a shotgun blast = %d pellets" % bullets.size())
	var same_damage := true
	var spread_ok := false
	for b in bullets:
		if is_instance_valid(b):
			same_damage = same_damage and b.damage == gs.get_gun_damage(shotgun)
			spread_ok = spread_ok or absf(b.direction.angle()) > deg_to_rad(4.0)
	t.check(same_damage and spread_ok, "pellets spread out, each does the pellet damage")
	await t.wait_sec(0.5)

	# Rifle: pierces up to 3 targets in a row; the pistol stops at the first.
	player.select_slot(4)
	await t.wait_frames(2)
	_place(SPOT)
	var row: Array = []
	for i in 3:
		row.append(_target(SPOT + Vector2(160 + i * 70, 0)))
	await _physics(2)
	await _fire()
	await t.wait_sec(0.3)
	t.check(row.all(func(d) -> bool: return d.taken > 0), "a rifle round pierces three targets")
	for d in row:
		d.taken = 0
	player.select_slot(1)
	await t.wait_frames(2)
	_place(SPOT)
	await _fire()
	await t.wait_sec(0.4)
	t.check(row[0].taken > 0 and row[1].taken == 0 and row[2].taken == 0, "a pistol bullet stops at the first target")
	for d in row:
		d.queue_free()

	# Rocket: a big explosion hurts everything around the impact.
	player.select_slot(5)
	await t.wait_frames(2)
	_place(SPOT)
	neighbor.global_position = SPOT + Vector2(230, 0)
	var side_target = _target(SPOT + Vector2(230, 80))
	await _physics(2)
	var hp_before: int = neighbor.health.current_health
	counts.erase(&"explosion")
	await _fire()
	await t.wait_sec(0.7)
	t.check(counts.get(&"explosion", 0) == 1 and is_equal_approx(counts.get(&"radius", 0.0), WeaponCatalog.get_by_id(&"rocket").explosion_radius), "a rocket explodes (Events.explosion)")
	t.check(neighbor.health.current_health < hp_before, "the explosion hurts the neighbor")
	t.check(side_target.taken > 0, "and everything else in the blast")
	t.check(t.get_nodes_in_group(&"gun_world_fx").size() == 1, "one GunWorldFx draws the explosions")
	side_target.queue_free()

	# Day rule: bullets fly through the neighbor by day, any-time targets still get hit.
	tm.advance_phase()  # day
	await t.wait_frames(2)
	neighbor.health.current_health = neighbor.health.max_health
	player.select_slot(1)
	await t.wait_frames(2)
	_place(SPOT)
	neighbor.global_position = SPOT + Vector2(150, 0)
	var day_target = _target(SPOT + Vector2(300, 0))
	await _physics(2)
	hp_before = neighbor.health.current_health
	await _fire()
	await t.wait_sec(0.4)
	t.check(neighbor.health.current_health == hp_before, "bullets can't hurt the neighbor by day")
	t.check(day_target.taken > 0, "they fly on and hit an any-time target")

	# Somebody else's RED bullet (guard, turret): its shooter may be freed in
	# flight, it still hits, and it doesn't shake YOUR screen.
	var cam = t.get_first_node_in_group("shake_camera")
	await t.wait_sec(0.6)
	cam.trauma = 0.0
	day_target.taken = 0
	var guard := Node2D.new()
	player.get_parent().add_child(guard)
	guard.global_position = SPOT + Vector2(150, 40)
	Bullet.spawn(player.get_parent(), guard, guard.global_position, (day_target.global_position - guard.global_position).normalized(),
		9, GameConfig.Team.RED, {"speed": 1500.0, "range": 400.0, "weapon_id": &"pistol"})
	guard.free()
	await t.wait_sec(0.3)
	t.check(day_target.taken == 9, "a bullet whose shooter is gone still hits")
	t.check(cam.trauma == 0.0, "other shooters' hits don't shake your screen")

	# Aim assist (keyboard players): locks on to a target inside the cone.
	player.aim_assist = true
	player.aim = Vector2.RIGHT
	day_target.global_position = SPOT + Vector2(260, 60)
	neighbor.global_position = SPOT + Vector2(0, 220)
	await _physics(3)
	t.check(player.get_assist_target() == day_target, "aim assist picks the target in the cone")
	t.check(player.get_shot_dir().angle() > deg_to_rad(5.0), "shots bend toward it")
	player.aim_assist = false
	await _physics(2)
	t.check(player.get_assist_target() == null, "aim assist can be turned off")
	day_target.queue_free()

	# Never fire with a menu open.
	_place(SPOT)
	fired_before = counts.get(&"fired", 0)
	ev.menu_visibility_changed.emit(true)
	player._input(_action(&"attack", true))
	player._unhandled_input(_action(&"attack", true))
	Input.action_press(&"attack")
	await t.wait_sec(0.35)
	Input.action_release(&"attack")
	player._input(_action(&"attack", false))
	t.check(counts.get(&"fired", 0) == fired_before, "no shots while a menu is open")
	ev.menu_visibility_changed.emit(false)
	player._input(_action(&"attack", true))
	player._unhandled_input(_action(&"attack", true))
	await _physics(3)
	player._input(_action(&"attack", false))
	t.check(counts.get(&"fired", 0) == fired_before + 1, "the menu closed: the click fires")

	# Dawn refills every magazine.
	player._mags[&"pistol"] = 2
	player._mags[&"smg"] = 0
	tm.advance_phase()  # night
	await t.wait_frames(2)
	tm.advance_phase()  # dawn
	await t.wait_frames(2)
	t.check(player.get_ammo(&"pistol") == pistol_mag and player.get_ammo(&"smg") == gs.get_magazine_size(smg), "dawn refills every gun")

	# Gun stats: strength adds a percentage to EVERY pellet, cooldowns have a floor.
	var base_pellet: int = gs.get_gun_damage(shotgun)
	gs.upgrade_levels[&"player_strength"] = 4
	var strength: float = gs.get_upgrade_value(&"player_strength")
	t.check(gs.get_gun_damage(shotgun) == maxi(1, roundi(shotgun.damage * (1.0 + strength * GameConfig.GUN_STRENGTH_PCT_PER_POINT))) \
		and gs.get_gun_damage(shotgun) > base_pellet, "Mushroom Muscles scales each pellet")
	gs.upgrade_levels.erase(&"player_strength")
	var fast := WeaponData.new()
	fast.cooldown = 0.001
	t.check(gs.get_gun_cooldown(fast) >= GameConfig.GUN_MIN_COOLDOWN, "gun cooldowns have a floor")
	var rocket = WeaponCatalog.get_by_id(&"rocket")
	t.check(gs.get_gun_knockback(rocket, false) > gs.get_gun_knockback(smg, false), "rockets push harder than the SMG")

	neighbor.set_physics_process(true)
	Input.action_release(&"attack")


func _count(key: StringName) -> void:
	counts[key] = int(counts.get(key, 0)) + 1


## Puts the player at `pos`, aiming right, with no leftover push.
func _place(pos: Vector2) -> void:
	player.global_position = pos
	player._knockback = Vector2.ZERO
	player.velocity = Vector2.ZERO
	player.aim = Vector2.RIGHT


## One trigger pull, ready right away (no cooldown/swap left).
func _fire() -> void:
	player._attack_cooldown = 0.0
	player._swap_left = 0.0
	player.aim = Vector2.RIGHT
	player.attack()
	await _physics(2)


func _physics(n: int) -> void:
	for i in n:
		await t.physics_frame


func _action(action: StringName, pressed: bool) -> InputEventAction:
	var e := InputEventAction.new()
	e.action = action
	e.pressed = pressed
	return e


## A practice target (any-time target with a body bullets can hit).
func _target(pos: Vector2) -> Node2D:
	var d := _Target.new()
	player.get_parent().add_child(d)
	d.global_position = pos
	return d


class _Target extends CharacterBody2D:
	var taken := 0

	func _init() -> void:
		collision_layer = 4
		collision_mask = 0
		var shape := CollisionShape2D.new()
		var circle := CircleShape2D.new()
		circle.radius = 14.0
		shape.shape = circle
		add_child(shape)
		add_to_group(Combat.ANY_TIME_GROUP)

	func take_damage(amount: int, _attacker: Node = null) -> void:
		taken += amount
