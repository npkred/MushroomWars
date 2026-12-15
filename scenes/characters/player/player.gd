class_name Player
extends CharacterBody2D
## The red mushroom (you).
##
## Controls: WASD/arrows move, E interacts (plant, water, harvest, doors...),
## Space/J attacks with the equipped weapon (damage only at night), Q switches weapon.
## Aim = the last direction you moved (8 directions).
## Can be outdoors (current_interior == null) or inside an Interior room;
## enter_area() moves the player and re-limits the camera.
## Has the game Camera2D as a child (zoom from GameConfig.CAMERA_ZOOM).
## Collides with buildings (physics layer 4) but walks over farm plots.
## Stats (speed, damage) come from GameState so upgrades apply instantly.
## Farm/chop actions call play_action(): a short busy moment with a tool in
## hand (watering can, axe). Holding E repeats actions on the next spot/tree
## (interactables opt in with can_repeat_interact()).
## v0.5: Shift/K dodge-rolls (invulnerable for GameConfig.DODGE_IFRAMES_SEC),
## swings and arrows can crit, enemy hits push you back, a lantern lights
## the night (NightLight child), BodyAnimator makes you waddle.
##
## v0.7 (G1 Guns): guns (WeaponData.Kind.GUN) fire Bullets from a MAGAZINE per
## gun (kept while you swap, refilled at dawn and on respawn); R reloads, an
## empty gun reloads by itself. Aim: at the mouse while it moved/clicked in the
## last GUN_MOUSE_AIM_SEC, else the last walk direction plus a light aim assist
## toward the nearest hittable target in a cone (keyboard players). Click/Space
## fires; hold it for `automatic` guns; the minigun spins up first. Each shot:
## recoil push, camera kick, shake, muzzle flash + light, a casing (GunWorldFx),
## heavy guns slow your walk. Keys 1-6 pick a gun (WeaponCatalog.SLOTS), Q cycles.
## Never fires while a menu is open (Events.menu_visibility_changed) or when a
## mouse click lands on a UI control. Guns fire by day too: bullets fly through
## enemies (only any-time targets get hurt by day). The crosshair cursor and the
## in-world reload bar / lock-on marker are the GunCursor and GunOverlay children.
## API for other streams: refill_ammo(), get_ammo(id), is_reloading(),
## get_reload_progress(), reload(), select_slot(n), has_gun_out(), is_menu_open().
##
## v0.9 PAD (gamepad, via Controls): the right stick aims (twin-stick; is_stick_aiming())
## with its own narrower aim assist (PAD_AIM_ASSIST_*), keeping the stick's direction
## PAD_AIM_HOLD_SEC after you let go; the camera leans that way. LB = previous weapon
## (RB = next, like Q). An analog trigger only attacks / dodges once per squeeze
## (Controls.is_fresh_press()). Aim assist follows the settings option (Controls.aim_assist).
## Interaction prompts name the button of the device in use (Controls.fill_prompt()).

@onready var sprite: Sprite2D = $Sprite2D
@onready var health: HealthComponent = $HealthComponent
@onready var interact_area: Area2D = $InteractArea
@onready var weapon_pivot: Node2D = $WeaponPivot
@onready var weapon_sprite: Sprite2D = $WeaponPivot/WeaponSprite
@onready var attack_fx: Polygon2D = $WeaponPivot/AttackFx
@onready var health_bar: ProgressBar = $HealthBar
@onready var camera: Camera2D = $Camera2D
@onready var body_animator: BodyAnimator = $BodyAnimator
@onready var muzzle_flash: Sprite2D = $WeaponPivot/WeaponSprite/MuzzleFlash
@onready var muzzle_light: PointLight2D = $WeaponPivot/MuzzleLight

const ARROW_SCENE := preload("res://scenes/combat/arrow/arrow.tscn")
const TOOL_TEXTURES := {
	&"water": preload("res://assets/sprites/tools/hd/watering_can.png"),
	&"chop": preload("res://assets/sprites/tools/hd/axe.png"),
}

## The minigun's held art with its barrels turned (4 frames, same size as minigun.png).
const MINIGUN_SPIN := preload("res://assets/sprites/weapons/hd/guns/minigun_spin.png")
const MINIGUN_SPIN_FRAMES := 4
## Melee weapons and tools are held this high above the feet (guns: BULLET_DRAW_HEIGHT).
const HAND_HEIGHT := 17.0
const SLOT_ACTIONS: Array[StringName] = [&"weapon_1", &"weapon_2", &"weapon_3", &"weapon_4", &"weapon_5", &"weapon_6"]

var spawn_position: Vector2
## Direction attacks go (last movement direction, normalized).
var aim: Vector2 = Vector2.RIGHT
## The room the player is in, or null when outdoors.
var current_interior: Interior = null
## True while walking through a door (Main fades the screen).
var frozen: bool = false
var _attack_cooldown: float = 0.0
var _attack_queued: bool = false
var _swing_tween: Tween
var _knocked_out: bool = false
var _current_interactable: Node = null
## Seconds left of the current farm/chop action (can't move meanwhile).
var _busy: float = 0.0
var _repeat_wait: float = 0.0
var _tool_tween: Tween
var _last_prompt: String = ""
## Dodge roll: time left of the roll, cooldown, invulnerability, direction.
var _roll_time: float = 0.0
var _roll_cooldown: float = 0.0
var _iframes: float = 0.0
var _roll_dir: Vector2 = Vector2.RIGHT
var _roll_queued: bool = false
var _ghost_timer: float = 0.0
## Push from enemy hits (fades out).
var _knockback: Vector2 = Vector2.ZERO
var _step_timer: float = 0.0

# --- Guns (v0.7 G1) ---
## Tests: false turns the keyboard aim assist off.
var aim_assist: bool = true
## Rounds in each gun's magazine (weapon id -> int); missing = full.
var _mags: Dictionary = {}
var _reload_left: float = 0.0
var _reload_total: float = 0.0
var _reload_id: StringName = &""
## Drawing the gun after a swap: can't fire meanwhile.
var _swap_left: float = 0.0
## A trigger pull waiting for the gun to be ready (cooldown, swap, spin-up).
var _fire_buffer: float = 0.0
## The current press of the attack button began on a UI control / in a menu.
var _trigger_block: bool = false
var _menu_open: bool = false
var _mouse_aim_left: float = 0.0
## v0.9 PAD: right-stick aim (direction, how far the stick is pushed, time left to keep it).
var _stick_dir: Vector2 = Vector2.RIGHT
var _stick_amount: float = 0.0
var _stick_aim_left: float = 0.0
var _assist_target: Node2D = null
## Minigun barrels: 0 = still, 1 = spun up (fires).
var _spin: float = 0.0
var _spin_phase: float = 0.0
## Spread bloom 0..1 (grows with sustained fire) and time since the last shot.
var _bloom: float = 0.0
var _since_shot: float = 10.0
var _shot_count: int = 0
var _dry_left: float = 0.0
## Camera kick (settles) and lean toward the mouse, added to the camera offset.
var _kick: Vector2 = Vector2.ZERO
var _lead: Vector2 = Vector2.ZERO
## Visual recoil of the gun in your hand (1 = just fired).
var _gun_recoil: float = 0.0
var _gun_angle: float = 0.0
var _flash_left: float = 0.0
var _shown_id: StringName = &""
var _previous_id: StringName = &""
## The gun in your hand (null for fists / sword / bow).
var _gun: WeaponData = null
var _gun_behind: bool = false
var _world_fx: GunWorldFx = null


func _ready() -> void:
	add_to_group("player")
	spawn_position = global_position
	health.setup(GameState.get_player_max_hp())
	health.health_changed.connect(_on_health_changed)
	health.died.connect(_on_died)
	attack_fx.visible = false
	# Our _process adds the gun kick / mouse lean on top of the camera's shake,
	# so it must run after ShakeCamera._process (lower priority runs first).
	process_priority = 10
	muzzle_flash.visible = false
	muzzle_flash.material = GunFx.ADD
	muzzle_light.enabled = false
	Events.weapon_equipped.connect(_on_weapon_equipped)
	Events.day_started.connect(_on_day_started)
	Events.stats_changed.connect(_on_stats_changed)
	Events.menu_visibility_changed.connect(_on_menu_visibility_changed)
	_on_weapon_equipped(GameState.equipped_weapon)
	_setup_world_fx.call_deferred()
	camera.zoom = Vector2.ONE * GameConfig.CAMERA_ZOOM
	camera.limit_bottom = int(GameConfig.WORLD_RECT.end.y)
	camera.position_smoothing_speed = GameConfig.CAMERA_SMOOTHING_SPEED
	camera.reset_smoothing.call_deferred()
	_on_health_changed(health.current_health, health.max_health)


func _physics_process(delta: float) -> void:
	_attack_cooldown = maxf(0.0, _attack_cooldown - delta)
	_roll_cooldown = maxf(0.0, _roll_cooldown - delta)
	_iframes = maxf(0.0, _iframes - delta)
	_tick_guns(delta)
	if _knocked_out or GameState.is_game_over or frozen:
		velocity = Vector2.ZERO
		_roll_queued = false
		_fire_buffer = 0.0
		return
	if _roll_queued:
		_roll_queued = false
		_start_roll()
	if _roll_time > 0.0:
		_process_roll(delta)
		return
	if _busy > 0.0:
		_busy -= delta
		velocity = Vector2.ZERO
		if _busy <= 0.0:
			_show_weapon()
		_update_interact_prompt()
		return

	var input := Input.get_vector("move_left", "move_right", "move_up", "move_down")
	velocity = input * GameState.get_move_speed_with(GameState.get_equipped_weapon()) + _knockback
	_knockback = _knockback.lerp(Vector2.ZERO, minf(1.0, GameConfig.KNOCKBACK_DECAY * delta))
	move_and_slide()
	var walk := get_walk_rect()
	global_position = global_position.clamp(walk.position, walk.end)
	if input.length() > 0.1:
		_step_timer -= delta
		if _step_timer <= 0.0:
			_step_timer = 0.3
			Fx.burst(get_parent(), global_position + Vector2(0, -2), &"dust", Color.WHITE, 0.3)

	_update_aim(input, delta)

	if _attack_queued:
		_attack_queued = false
		_perform_attack()
	_process_trigger(delta)

	_update_interact_prompt()
	_repeat_held_interact(delta)


## Holding E keeps planting / watering / harvesting / chopping.
func _repeat_held_interact(delta: float) -> void:
	_repeat_wait -= delta
	if _repeat_wait > 0.0 or not Input.is_action_pressed("interact"):
		return
	if is_instance_valid(_current_interactable) and _current_interactable.has_method("can_repeat_interact") \
			and _current_interactable.can_repeat_interact():
		_do_interact()


func _do_interact() -> void:
	_repeat_wait = GameConfig.INTERACT_REPEAT_SEC
	_current_interactable.interact(self)
	_update_interact_prompt()


## Sees every event first (before the UI): mouse movement switches to mouse
## aim, and a press of the attack button that starts on a UI control or in a
## menu is remembered, so holding it never fires an automatic gun.
func _input(event: InputEvent) -> void:
	if event is InputEventMouseMotion:
		if (event as InputEventMouseMotion).relative.length_squared() > 4.0:
			_mouse_aim_left = GameConfig.GUN_MOUSE_AIM_SEC
	elif event is InputEventMouseButton and event.is_pressed():
		_mouse_aim_left = GameConfig.GUN_MOUSE_AIM_SEC
	if event.is_action("attack"):
		if event.is_pressed() and not event.is_echo():
			_trigger_block = _menu_open or (event is InputEventMouseButton and is_mouse_over_ui())
		elif event.is_released():
			_trigger_block = false


func _unhandled_input(event: InputEvent) -> void:
	if _knocked_out or GameState.is_game_over or frozen:
		return
	# v0.9 PAD: an analog trigger sends a stream of events while held; one press each squeeze.
	if event is InputEventJoypadMotion and not Controls.is_fresh_press(event):
		return
	if event.is_action_pressed("attack"):
		if _menu_open or (event is InputEventMouseButton and is_mouse_over_ui()):
			return
		attack()
	elif event.is_action_pressed("reload"):
		reload()
	elif event.is_action_pressed("dodge"):
		dodge()
	elif event.is_action_pressed("switch_weapon"):
		GameState.cycle_weapon()
	elif InputMap.has_action(&"weapon_prev") and event.is_action_pressed(&"weapon_prev"):
		cycle_weapon_back()
	elif event.is_action_pressed("interact") and is_instance_valid(_current_interactable) and _busy <= 0.0:
		_do_interact()
	else:
		for i in SLOT_ACTIONS.size():
			if event.is_action_pressed(SLOT_ACTIONS[i]):
				select_slot(i + 1)
				break


## Queues an attack with the equipped weapon. It happens on the next physics
## frame (physics queries are only safe there). Guns: a trigger pull that fires
## as soon as the gun is ready (cooldown, swap, minigun spin-up).
func attack() -> void:
	if _gun:
		_fire_buffer = maxf(GameConfig.GUN_INPUT_BUFFER_SEC, _swap_left + 0.1)
		if _gun.spin_up_sec > 0.0:
			_fire_buffer = maxf(_fire_buffer, (1.0 - _spin) * _gun.spin_up_sec + 0.15)
		return
	if _attack_cooldown <= 0.0:
		_attack_queued = true


## Queues a dodge roll (performed on the next physics frame).
func dodge() -> void:
	if can_dodge():
		_roll_queued = true


func can_dodge() -> bool:
	return _roll_cooldown <= 0.0 and _roll_time <= 0.0 and _busy <= 0.0 \
		and not _knocked_out and not frozen and not GameState.is_game_over


func is_rolling() -> bool:
	return _roll_time > 0.0


func is_invulnerable() -> bool:
	return _iframes > 0.0


func _start_roll() -> void:
	if not can_dodge():
		return
	var input := Input.get_vector("move_left", "move_right", "move_up", "move_down")
	_roll_dir = input.normalized() if input.length() > 0.1 else aim
	_roll_time = GameConfig.DODGE_SEC
	_roll_cooldown = GameState.get_dodge_cooldown()
	_iframes = GameConfig.DODGE_IFRAMES_SEC
	_knockback = Vector2.ZERO
	if absf(_roll_dir.x) > 0.1:
		sprite.flip_h = _roll_dir.x < 0
	body_animator.suspended = true
	# Spin around the body's middle instead of the feet.
	sprite.offset.y += 32.0
	sprite.position.y = -32.0
	var spin := TAU * (-1.0 if sprite.flip_h else 1.0)
	var tween := create_tween()
	sprite.rotation = 0.0
	tween.tween_property(sprite, "rotation", spin, GameConfig.DODGE_SEC).set_ease(Tween.EASE_OUT)
	Fx.burst(get_parent(), global_position, &"dust", Color.WHITE, 0.8)
	Audio.play(&"dodge")


func _process_roll(delta: float) -> void:
	_roll_time -= delta
	var t := 1.0 - _roll_time / GameConfig.DODGE_SEC
	velocity = _roll_dir * GameConfig.DODGE_SPEED * lerpf(1.0, 0.45, t)
	move_and_slide()
	var walk := get_walk_rect()
	global_position = global_position.clamp(walk.position, walk.end)
	_ghost_timer -= delta
	if _ghost_timer <= 0.0:
		_ghost_timer = 0.035
		Fx.afterimage(sprite)
	if _roll_time <= 0.0:
		_end_roll()


func _end_roll() -> void:
	_roll_time = 0.0
	sprite.rotation = 0.0
	sprite.offset.y -= 32.0
	sprite.position.y = 0.0
	body_animator.suspended = false
	Fx.pop(sprite, 0.12)


func _perform_attack() -> void:
	if _attack_cooldown > 0.0:
		return
	var weapon := GameState.get_equipped_weapon()
	if weapon.kind == WeaponData.Kind.GUN:
		# (Guns go through the trigger: ammo, spin-up, swap time.)
		_fire_buffer = GameConfig.GUN_INPUT_BUFFER_SEC
		return
	if weapon.kind == WeaponData.Kind.RANGED and not ArmsQuiver.take_arrow(self):  # v0.10 [ARMS]: the quiver
		return
	_attack_cooldown = GameState.get_attack_cooldown(weapon)
	var crit := randf() < GameState.get_crit_chance()
	var damage := GameState.get_weapon_damage(weapon)
	if crit:
		damage = GameState.get_crit_damage(damage)
	if weapon.kind == WeaponData.Kind.RANGED:
		_shoot_arrow(weapon, damage, crit)
	else:
		_melee_attack(weapon, damage, crit)


## Hits every valid body in a circle in front of you (at feet level, where
## footprints and feet shapes are).
func _melee_attack(weapon: WeaponData, damage: int, crit: bool) -> void:
	# v0.8 [DUEL]: told before the hit lands (the neighbor may roll out of it).
	Events.player_swing_started.emit(global_position, aim, weapon.reach)
	_play_swing(weapon)
	Audio.play(&"swing", 0.0, 1.15 if crit else 1.0)
	var shape := CircleShape2D.new()
	shape.radius = weapon.reach
	var query := PhysicsShapeQueryParameters2D.new()
	query.shape = shape
	query.transform = Transform2D(0.0, global_position + Vector2(0, -8) + aim * weapon.reach * 0.75)
	query.collision_mask = Combat.ATTACK_MASK
	query.exclude = [get_rid()]
	var already_hit := {}
	for hit in get_world_2d().direct_space_state.intersect_shape(query, 16):
		var body: Node = hit.collider
		if already_hit.has(body):
			continue
		already_hit[body] = true
		Combat.try_hit(body, damage, self, crit)


func _shoot_arrow(weapon: WeaponData, damage: int, crit: bool) -> void:
	var arrow := ARROW_SCENE.instantiate() as Arrow
	get_parent().add_child(arrow)
	arrow.setup(self, global_position + aim * 20.0, aim, weapon, damage, crit)
	Audio.play(&"arrow")
	var tween := create_tween()
	tween.tween_property(weapon_sprite, "position:x", -6.0, 0.06)
	tween.tween_property(weapon_sprite, "position:x", 0.0, 0.12)


## Moves the player to a room (or outdoors when interior is null) and sets the
## camera limits to match. Main calls this halfway through the door fade.
func enter_area(interior: Interior, destination: Vector2) -> void:
	current_interior = interior
	global_position = destination
	velocity = Vector2.ZERO
	var bounds := interior.get_bounds() if interior else GameConfig.WORLD_RECT
	camera.limit_left = int(bounds.position.x)
	camera.limit_top = int(bounds.position.y)
	camera.limit_right = int(bounds.end.x)
	camera.limit_bottom = int(bounds.end.y)
	camera.reset_smoothing()
	$Lantern.visible = interior == null
	Events.area_changed.emit(interior)


func get_walk_rect() -> Rect2:
	return current_interior.get_walk_rect() if current_interior else GameConfig.WALK_AREA


func take_damage(amount: int, attacker: Node = null) -> void:
	if _knocked_out:
		return
	if is_invulnerable():
		Fx.float_text(get_parent(), global_position, "DODGED!", Color(0.6, 0.95, 1.0))
		Events.player_dodged.emit()
		Events.progress_made.emit(&"dodge", 1)
		return
	health.take_damage(amount)
	Fx.hit_flash(sprite)
	Fx.damage_number(get_parent(), global_position, amount, false, Color(1.0, 0.45, 0.4))
	Fx.shake(0.35)
	Events.player_hurt.emit(amount)
	if attacker is Node2D:
		var push := (global_position - (attacker as Node2D).global_position).normalized()
		apply_knockback(push * GameConfig.PLAYER_KNOCKBACK)


## Pushes you away (enemy hits). Fades out by itself.
func apply_knockback(push: Vector2) -> void:
	_knockback += push


func is_knocked_out() -> bool:
	return _knocked_out


# --- Interaction -----------------------------------------------------------------

## Picks the best "interactable" in reach: lowest get_interact_priority()
## first (e.g. a thirsty plant beats a watered one), then the closest.
## Highlights it (if it can be highlighted) and shows its prompt. Prompt text is re-read every frame so
## live values (growth %) stay current; the signal only fires on changes.
func _update_interact_prompt() -> void:
	var best: Node = null
	var best_score := INF
	for area in interact_area.get_overlapping_areas():
		if area.is_in_group("interactable") and area.has_method("interact"):
			var score := global_position.distance_squared_to(area.global_position)
			if area.has_method("get_interact_priority"):
				score += area.get_interact_priority() * 1.0e6
			if score < best_score:
				best = area
				best_score = score
	if best != _current_interactable:
		if is_instance_valid(_current_interactable) and _current_interactable.has_method("set_highlighted"):
			_current_interactable.set_highlighted(false)
		_current_interactable = best
		if best and best.has_method("set_highlighted"):
			best.set_highlighted(true)
	var text := ""
	if best and best.has_method("get_interact_prompt"):
		text = Controls.fill_prompt(best.get_interact_prompt())
	if text != _last_prompt:
		_last_prompt = text
		Events.interact_prompt_changed.emit(text)


# --- Knock-out / respawn --------------------------------------------------------

## Perks/buffs changed: grow (or shrink) max HP, keeping the HP you've lost.
func _on_stats_changed() -> void:
	_clamp_magazines()
	var new_max := GameState.get_player_max_hp()
	if new_max == health.max_health:
		return
	var lost := health.max_health - health.current_health
	health.setup(new_max, maxi(1, new_max - lost) if health.current_health > 0 else 0)


## A good night's sleep: back to full health at dawn.
func _on_day_started(_day: int) -> void:
	# Fresh magazines every morning (also on load: saves happen at dawn).
	refill_ammo()
	if TimeManager.resuming or health.current_health <= 0:
		return
	if health.current_health < health.max_health:
		health.heal(health.max_health)
		Fx.burst(get_parent(), global_position + Vector2(0, -30), &"sparkle")


func _on_health_changed(current: int, maximum: int) -> void:
	health_bar.max_value = maximum
	health_bar.value = current
	Events.player_health_changed.emit(current, maximum)


func _on_died() -> void:
	_knocked_out = true
	if _roll_time > 0.0:
		_end_roll()
	if is_reloading():
		_cancel_reload()
	_spin = 0.0
	_knockback = Vector2.ZERO
	Fx.burst(get_parent(), global_position + Vector2(0, -24), &"poof")
	Fx.shake(0.6)
	visible = false
	Events.player_knocked_out.emit()
	Events.show_message.emit("You got knocked out! Respawning at home...")
	await Fx.node_timer(self, GameConfig.PLAYER_RESPAWN_SEC)
	enter_area(null, spawn_position)
	health.heal_full()
	refill_ammo()
	visible = true
	_knocked_out = false
	Fx.burst(get_parent(), global_position + Vector2(0, -24), &"sparkle")
	Fx.pop(sprite, 0.25)
	Events.player_respawned.emit()


# --- Farm / chop actions ------------------------------------------------------

## A short action at `at` (water, plant, harvest, chop): face it, show the
## tool and stand still for `seconds`. Called by the thing you interact with.
func play_action(kind: StringName, at: Vector2, seconds: float) -> void:
	_busy = seconds
	var dir := at - global_position
	if absf(dir.x) > 2.0:
		sprite.flip_h = dir.x < 0
	Fx.pop(sprite, 0.1)
	Audio.play(kind)
	var tex: Texture2D = TOOL_TEXTURES.get(kind)
	if tex == null:
		return
	var left := sprite.flip_h
	var side := -1.0 if left else 1.0
	var base := PI if left else 0.0
	_set_gun_behind(false)
	muzzle_flash.visible = false
	weapon_pivot.position = Vector2(0, -HAND_HEIGHT)
	weapon_sprite.position = Vector2.ZERO
	weapon_sprite.rotation = 0.0
	weapon_sprite.hframes = 1
	weapon_sprite.frame = 0
	weapon_sprite.texture = tex
	weapon_sprite.visible = true
	weapon_sprite.offset = Vector2(-6, -tex.get_size().y / 2.0)
	weapon_pivot.scale.y = -1.0 if left else 1.0
	if _tool_tween:
		_tool_tween.kill()
	_tool_tween = create_tween()
	if kind == &"water":
		# Tip the can over the plant, hold it while it pours, tip it back.
		weapon_pivot.rotation = base
		_tool_tween.tween_property(weapon_pivot, "rotation", base + 0.75 * side, seconds * 0.25)
		_tool_tween.tween_interval(seconds * 0.5)
		_tool_tween.tween_property(weapon_pivot, "rotation", base, seconds * 0.25)
	else:
		weapon_pivot.rotation = base - 1.3 * side
		_tool_tween.tween_property(weapon_pivot, "rotation", base + 0.5 * side, seconds * 0.5)


func is_busy() -> bool:
	return _busy > 0.0


# --- Weapon visuals --------------------------------------------------------------

## Puts the equipped weapon's sprite in your hand (none for fists).
func _show_weapon() -> void:
	if _tool_tween:
		_tool_tween.kill()
	var weapon := GameState.get_equipped_weapon()
	weapon_sprite.hframes = 1
	weapon_sprite.frame = 0
	weapon_sprite.rotation = 0.0
	weapon_sprite.texture = weapon.held_texture
	weapon_sprite.visible = weapon.held_texture != null
	muzzle_flash.visible = false
	if weapon.kind == WeaponData.Kind.GUN:
		# Held at bullet height, the bore line through the pivot: tracers leave the muzzle.
		weapon_pivot.position = Vector2(0, -GameConfig.BULLET_DRAW_HEIGHT)
		weapon_sprite.position = Vector2(GameConfig.GUN_HOLD_FORWARD, 0)
		weapon_sprite.offset = -weapon.grip
		if weapon.id == &"minigun" and MINIGUN_SPIN.get_width() == weapon.held_texture.get_width() * MINIGUN_SPIN_FRAMES:
			weapon_sprite.texture = MINIGUN_SPIN
			weapon_sprite.hframes = MINIGUN_SPIN_FRAMES
	else:
		_set_gun_behind(false)
		weapon_pivot.position = Vector2(0, -HAND_HEIGHT)
		weapon_sprite.position = Vector2.ZERO
		if weapon.held_texture:
			var size := weapon.held_texture.get_size()
			# Melee: hold the handle (left end). Bow: hold it near the middle.
			var grip_x := 6.0 if weapon.kind == WeaponData.Kind.MELEE else size.x * 0.75
			weapon_sprite.offset = Vector2(-grip_x, -size.y / 2.0)
	_aim_weapon()


func _aim_weapon() -> void:
	if (_swing_tween and _swing_tween.is_running()) or _busy > 0.0:
		return
	var dir := get_shot_dir() if _gun else aim
	# Don't draw the weapon upside down when aiming left.
	weapon_pivot.scale.y = -1.0 if dir.x < -0.01 else 1.0
	if _gun:
		_gun_angle = dir.angle()
		# Pointing up (away from the camera): the gun goes behind your body.
		_set_gun_behind(dir.y < -0.6)
	else:
		weapon_pivot.rotation = dir.angle()


func _play_swing(weapon: WeaponData) -> void:
	Fx.pop(sprite, 0.12)
	if weapon.held_texture == null:
		attack_fx.visible = true
		attack_fx.modulate.a = 1.0
		var fx_tween := create_tween()
		fx_tween.tween_property(attack_fx, "modulate:a", 0.0, 0.15)
		fx_tween.tween_callback(func() -> void: attack_fx.visible = false)
		return
	var base := aim.angle()
	var dir := weapon_pivot.scale.y
	if _swing_tween:
		_swing_tween.kill()
	_swing_tween = create_tween()
	weapon_pivot.rotation = base - 1.3 * dir
	_swing_tween.tween_property(weapon_pivot, "rotation", base + 1.1 * dir, 0.12)
	_swing_tween.tween_property(weapon_pivot, "rotation", base, 0.1)


# --- Guns (v0.7 G1) ----------------------------------------------------------------

func _setup_world_fx() -> void:
	_world_fx = GunWorldFx.ensure(get_parent())
	_emit_ammo()


## True while a gun is in your hand.
func has_gun_out() -> bool:
	return _gun != null


func is_menu_open() -> bool:
	return _menu_open


## Aiming with the mouse (it moved or clicked in the last GUN_MOUSE_AIM_SEC).
func is_mouse_aiming() -> bool:
	return _mouse_aim_left > 0.0 and not _menu_open


## v0.9 PAD: aiming with the right stick (or just let go of it: PAD_AIM_HOLD_SEC).
func is_stick_aiming() -> bool:
	return _stick_aim_left > 0.0 and not _menu_open


## v0.9 PAD: the weapon before the one in hand (LB), in the same order Q / RB cycle.
func cycle_weapon_back() -> void:
	var owned: Array[StringName] = []
	for data in WeaponCatalog.all():
		if GameState.owns_weapon(data.id):
			owned.append(data.id)
	if owned.size() > 1:
		var i := owned.find(GameState.equipped_weapon)
		GameState.equip_weapon(owned[(i - 1 + owned.size()) % owned.size()])


## Where shots start visually: the gun pivot (bullet height above the feet).
func get_aim_origin() -> Vector2:
	return global_position + Vector2(0, -GameConfig.BULLET_DRAW_HEIGHT)


## The keyboard aim-assist lock (null when aiming with the mouse or nothing is in the cone).
func get_assist_target() -> Node2D:
	return _assist_target if is_instance_valid(_assist_target) else null


## Direction the next shot goes (aim, or toward the aim-assist target).
func get_shot_dir() -> Vector2:
	var target := get_assist_target()
	if target:
		var to := target.global_position - global_position
		if to.length() > 1.0:
			return to.normalized()
	return aim


## The gun's muzzle in the world (where the flash is).
func get_muzzle_position() -> Vector2:
	if _gun == null:
		return get_aim_origin()
	return weapon_sprite.to_global(_gun.muzzle - _gun.grip)


## Rounds in the magazine of gun `id` (the equipped one if empty). 0 for non-guns.
func get_ammo(id: StringName = &"") -> int:
	var data := _gun if id == &"" else WeaponCatalog.get_by_id(id)
	if data == null or data.kind != WeaponData.Kind.GUN:
		return 0
	return int(_mags.get(data.id, GameState.get_magazine_size(data)))


func is_reloading() -> bool:
	return _reload_left > 0.0


## 0..1 through the current reload (0 when not reloading).
func get_reload_progress() -> float:
	if not is_reloading() or _reload_total <= 0.0:
		return 0.0
	return clampf(1.0 - _reload_left / _reload_total, 0.0, 1.0)


## Starts reloading the gun in your hand (R). False if there's nothing to reload.
func reload() -> bool:
	if ArmsQuiver.handles_reload(self):  # v0.10 [ARMS]: R with the bow makes arrows from wood
		return ArmsQuiver.craft_arrows(self)
	var gun := _gun
	if gun == null or is_reloading():
		return false
	var size := GameState.get_magazine_size(gun)
	if size <= 0 or get_ammo(gun.id) >= size:
		return false
	_reload_id = gun.id
	_reload_total = GameState.get_reload_sec(gun)
	_reload_left = _reload_total
	_fire_buffer = 0.0
	Events.reload_started.emit(gun.id, _reload_total)
	_emit_ammo()
	return true


## Every gun's magazine full again (dawn, respawn, supply crates...).
func refill_ammo() -> void:
	if is_reloading():
		_cancel_reload()
	_mags.clear()
	ArmsQuiver.refill(self)  # v0.10 [ARMS]
	_emit_ammo()


## Picks the gun on hotbar slot 1..6 (WeaponCatalog.SLOTS). The slot of the gun
## already in your hand switches back to the weapon you had before.
func select_slot(slot: int) -> void:
	var id := WeaponCatalog.get_slot_weapon(slot)
	if id == &"":
		return
	var data := WeaponCatalog.get_by_id(id)
	if not GameState.owns_weapon(id):
		if data:
			Fx.float_text(get_parent(), global_position, tr("No %s yet!") % tr(data.display_name), Color(1.0, 0.75, 0.6))
		return
	if GameState.equipped_weapon == id:
		if _previous_id != &"" and _previous_id != id and GameState.owns_weapon(_previous_id):
			GameState.equip_weapon(_previous_id)
		return
	GameState.equip_weapon(id)


## True if a mouse click here would land on a UI control (not a full-screen
## layer that lets clicks through).
func is_mouse_over_ui() -> bool:
	var vp := get_viewport()
	var control := vp.gui_get_hovered_control() if vp else null
	if control == null or not control.is_visible_in_tree():
		return false
	var screen := vp.get_visible_rect().size
	var size := control.get_global_rect().size
	return size.x < screen.x * 0.9 or size.y < screen.y * 0.9


## The attack button is held for a gun (not a press that began on the UI).
func is_trigger_held() -> bool:
	return Input.is_action_pressed("attack") and not _trigger_block and not _menu_open \
		and not GameState.is_game_over and not ArmsBuildMode.is_on()  # v0.10 [ARMS]: placing, not shooting


func _on_menu_visibility_changed(menu_open: bool) -> void:
	_menu_open = menu_open
	_fire_buffer = 0.0
	if menu_open:
		_trigger_block = true


func _on_weapon_equipped(id: StringName) -> void:
	var weapon := GameState.get_equipped_weapon()
	if id == _shown_id:
		# State sync (new game / load): just make sure it's shown.
		_show_weapon()
		_emit_ammo()
		return
	var first := _shown_id == &""
	if not first:
		_previous_id = _shown_id
		Events.sfx_cue.emit(&"weapon_swap", global_position)
	_shown_id = weapon.id
	if is_reloading() and _reload_id != weapon.id:
		_cancel_reload()
	_spin = 0.0
	_bloom = 0.0
	_fire_buffer = 0.0
	_gun = weapon if weapon.kind == WeaponData.Kind.GUN else null
	_swap_left = GameConfig.GUN_SWAP_SEC if _gun and not first else 0.0
	_show_weapon()
	if not first:
		Fx.pop(sprite, 0.06)
	_emit_ammo()
	if _gun and get_ammo() <= 0:
		reload()


func _emit_ammo() -> void:
	var weapon := GameState.get_equipped_weapon()
	if weapon.kind != WeaponData.Kind.GUN:
		if not ArmsQuiver.emit_ammo(self, weapon):  # v0.10 [ARMS]: the bow reports its arrows
			Events.ammo_changed.emit(weapon.id, 0, 0, false)
		return
	Events.ammo_changed.emit(weapon.id, get_ammo(weapon.id), GameState.get_magazine_size(weapon), is_reloading())


func _cancel_reload() -> void:
	_reload_left = 0.0
	_reload_total = 0.0
	_reload_id = &""
	_emit_ammo()


func _finish_reload() -> void:
	var id := _reload_id
	_reload_left = 0.0
	_reload_total = 0.0
	_reload_id = &""
	var data := WeaponCatalog.get_by_id(id)
	if data:
		_mags[id] = GameState.get_magazine_size(data)
	Events.reload_finished.emit(id)
	_emit_ammo()
	if _gun and _gun.id == id:
		Fx.pop(sprite, 0.05)


## Magazine perks/buffs ended: no magazine holds more than it can.
func _clamp_magazines() -> void:
	for id in _mags.keys():
		var data := WeaponCatalog.get_by_id(id)
		if data:
			_mags[id] = mini(int(_mags[id]), GameState.get_magazine_size(data))
	_emit_ammo()


## Timers that run whatever you're doing (reload goes on while you roll).
func _tick_guns(delta: float) -> void:
	_fire_buffer = maxf(0.0, _fire_buffer - delta)
	_swap_left = maxf(0.0, _swap_left - delta)
	_dry_left = maxf(0.0, _dry_left - delta)
	_since_shot += delta
	if _since_shot > 0.15:
		_bloom = maxf(0.0, _bloom - GameConfig.GUN_BLOOM_RECOVER * delta)
	if _reload_left > 0.0:
		_reload_left -= delta
		if _reload_left <= 0.0:
			_finish_reload()


func _update_aim(input: Vector2, delta: float) -> void:
	_mouse_aim_left = maxf(0.0, _mouse_aim_left - delta)
	_stick_aim_left = maxf(0.0, _stick_aim_left - delta)
	var stick := Controls.get_aim(1)
	_stick_amount = stick.length()
	if _stick_amount > 0.0:
		# v0.9 PAD: the right stick wins over an old mouse aim.
		_stick_dir = stick / _stick_amount
		_stick_aim_left = GameConfig.PAD_AIM_HOLD_SEC
		_mouse_aim_left = 0.0
	var assist := aim_assist and Controls.aim_assist
	if is_mouse_aiming():
		var to := get_global_mouse_position() - get_aim_origin()
		if to.length() > 4.0:
			aim = to.normalized()
		if absf(aim.x) > 0.05:
			sprite.flip_h = aim.x < 0.0
		_assist_target = null
	elif is_stick_aiming():
		aim = _stick_dir
		if absf(aim.x) > 0.05:
			sprite.flip_h = aim.x < 0.0
		_assist_target = _find_assist_target(GameConfig.PAD_AIM_ASSIST_DEG, GameConfig.PAD_AIM_ASSIST_RANGE) \
			if _gun and assist else null
	else:
		if input.length() > 0.1:
			aim = input.normalized()
			if absf(input.x) > 0.1:
				sprite.flip_h = input.x < 0
		_assist_target = _find_assist_target() if _gun and assist else null
	_aim_weapon()


## Keyboard aim assist: the best hittable target inside the cone around `aim`
## (close and centred wins). v0.9 PAD: the right stick passes its own cone and reach.
func _find_assist_target(cone_deg: float = GameConfig.GUN_AIM_ASSIST_DEG,
		range_mult: float = GameConfig.GUN_AIM_ASSIST_RANGE) -> Node2D:
	var reach := _gun.reach * range_mult
	var cos_max := cos(deg_to_rad(cone_deg))
	var best: Node2D = null
	var best_score := INF
	for group in [&"enemy", Combat.ANY_TIME_GROUP]:
		for node in get_tree().get_nodes_in_group(group):
			var body := node as Node2D
			if body == null or not body.visible or not Combat.can_hit_now(body, self):
				continue
			if body.has_method("is_knocked_out") and body.call("is_knocked_out"):
				continue
			var to := body.global_position - global_position
			var dist := to.length()
			if dist < 1.0 or dist > reach:
				continue
			var c := to.dot(aim) / dist
			if c < cos_max:
				continue
			var score := dist * (2.0 - c)
			if score < best_score:
				best = body
				best_score = score
	return best


## Fires the gun if the trigger is pulled (or held, for automatics) and it's ready.
func _process_trigger(delta: float) -> void:
	var gun := _gun
	if gun == null:
		_spin = 0.0
		return
	var held := is_trigger_held()
	var pulled := _fire_buffer > 0.0
	if gun.spin_up_sec > 0.0:
		if (held or pulled) and not is_reloading() and _swap_left <= 0.0:
			if _spin <= 0.0:
				Events.sfx_cue.emit(&"minigun_spin", global_position)
			_spin = minf(1.0, _spin + delta / gun.spin_up_sec)
		else:
			_spin = maxf(0.0, _spin - delta / (gun.spin_up_sec * GameConfig.GUN_SPIN_DOWN_MULT))
	if not pulled and not (gun.automatic and held):
		return
	if _swap_left > 0.0 or _attack_cooldown > 0.0:
		return
	if gun.spin_up_sec > 0.0 and _spin < 1.0:
		return
	if is_reloading():
		if pulled:
			_dry_fire()
		_fire_buffer = 0.0
		return
	if GameState.get_magazine_size(gun) > 0 and get_ammo(gun.id) <= 0:
		_dry_fire()
		_fire_buffer = 0.0
		reload()
		return
	_fire_buffer = 0.0
	_fire_gun(gun)


func _dry_fire() -> void:
	if _dry_left > 0.0:
		return
	_dry_left = GameConfig.GUN_DRY_FIRE_REPEAT_SEC
	Events.sfx_cue.emit(&"dry_fire", global_position)


## Deterministic pseudo-random -1..1 per shot and pellet (spread patterns; no
## global RNG, so tests stay pinned).
func _jitter(i: int) -> float:
	return fposmod(float(_shot_count * 7 + i * 13) * 0.6180339887 + float(i) * 0.31, 1.0) * 2.0 - 1.0


## Distance from the feet to the muzzle along the shot (the gun's length in hand).
func _muzzle_distance(gun: WeaponData) -> float:
	return GameConfig.GUN_HOLD_FORWARD + (gun.muzzle.x - gun.grip.x) * 0.5


## One trigger pull: pellets (spread), ammo, events, recoil, kick, flash, casing.
func _fire_gun(gun: WeaponData) -> void:
	var dir := get_shot_dir()
	_attack_cooldown = GameState.get_gun_cooldown(gun)
	var crit := randf() < GameState.get_crit_chance()
	var damage := GameState.get_gun_damage(gun)
	if crit:
		damage = GameState.get_crit_damage(damage)
	var pellets := maxi(1, gun.pellets)
	var spread := deg_to_rad(gun.spread_deg)
	# Bullets start near your middle (point-blank hits count); the tracer only
	# shows from the muzzle on.
	var from := global_position + dir * 4.0
	var opts := {
		"speed": gun.projectile_speed, "range": gun.reach, "crit": crit, "pierce": gun.pierce,
		"explosion_radius": gun.explosion_radius, "knockback": GameState.get_gun_knockback(gun, crit),
		"kind": gun.bullet_kind, "weapon_id": gun.id, "muzzle_px": _muzzle_distance(gun) - 4.0,
	}
	for i in pellets:
		var offset := 0.0
		var o := opts
		if pellets > 1:
			offset = (float(i) / float(pellets - 1) - 0.5) * spread + _jitter(i) * spread / float(pellets) * 0.45
			o = opts.duplicate()
			o.speed = gun.projectile_speed * (1.0 + _jitter(i + 5) * 0.08)
		elif spread > 0.0:
			offset = _jitter(0) * spread * 0.5 * lerpf(GameConfig.GUN_BLOOM_MIN, 1.0, _bloom)
		Bullet.spawn(get_parent(), self, from, dir.rotated(offset), damage, GameConfig.Team.RED, o)
	_shot_count += 1
	_since_shot = 0.0
	_bloom = minf(1.0, _bloom + 1.0 / GameConfig.GUN_BLOOM_SHOTS)
	var size := GameState.get_magazine_size(gun)
	if size > 0:
		_mags[gun.id] = maxi(0, get_ammo(gun.id) - 1)
	Events.gun_fired.emit(gun.id, get_muzzle_position(), GameConfig.Team.RED)
	_gun_feedback(gun, dir)
	_emit_ammo()
	if size > 0 and int(_mags[gun.id]) <= 0:
		reload()


## The feel of one shot: recoil push, camera kick, shake, muzzle flash + light,
## a casing, smoke for the big ones.
func _gun_feedback(gun: WeaponData, dir: Vector2) -> void:
	_knockback -= dir * gun.recoil
	_kick -= dir * gun.recoil * GameConfig.GUN_KICK_PER_RECOIL
	if gun.shake > 0.0:
		Fx.shake(gun.shake)
	_gun_recoil = 1.0
	# Muzzle flash (child of the gun sprite: its scale 0.5 already applies).
	var size := gun.flash_scale * (0.9 + 0.2 * absf(_jitter(2)))
	GunFx.setup_flash_sprite(muzzle_flash, gun.flash, _shot_count % GunFx.FLASH_FRAMES, size)
	muzzle_flash.scale = Vector2.ONE * size
	muzzle_flash.position = gun.muzzle - gun.grip
	muzzle_flash.rotation = _jitter(3) * 0.08
	muzzle_flash.visible = true
	_flash_left = 0.07 if gun.flash != &"small" else 0.045
	muzzle_light.position = Vector2(_muzzle_distance(gun) + 6.0, 0.0)
	muzzle_light.energy = 2.0 if gun.flash != &"small" else 1.4
	muzzle_light.enabled = true
	var parent := get_parent()
	var muzzle := get_muzzle_position()
	if gun.casing != &"" and is_instance_valid(_world_fx):
		var port := weapon_sprite.to_global(gun.eject - gun.grip)
		_world_fx.eject(port, global_position.y, -1.0 if dir.x >= 0.0 else 1.0, gun.casing == &"shell")
	if gun.flash == &"big" or gun.bullet_kind == &"slug":
		GunFx.smoke_puff(parent, muzzle, dir, 0.8)
	if gun.flash == &"rocket":
		var back := weapon_sprite.to_global(gun.eject - gun.grip)
		GunFx.smoke_puff(parent, back, -dir, 2.2)
		GunFx.muzzle_flash(parent, back, -dir, &"big", 0.7)
	if gun.recoil >= 150.0:
		Fx.pop(sprite, clampf(gun.recoil / 2500.0, 0.05, 0.14))


func _set_gun_behind(behind: bool) -> void:
	if behind == _gun_behind:
		return
	_gun_behind = behind
	move_child(weapon_pivot, sprite.get_index())


func _process(delta: float) -> void:
	_update_gun_visuals(delta)
	_update_camera_feel(delta)


## Gun in hand: recoil slide + muzzle climb, reload animation (a pistol twirl,
## the others dip and bounce), drawing after a swap, minigun barrels, flash.
func _update_gun_visuals(delta: float) -> void:
	_flash_left -= delta
	if _flash_left <= 0.0 and muzzle_flash.visible:
		muzzle_flash.visible = false
	if muzzle_light.enabled:
		muzzle_light.energy = move_toward(muzzle_light.energy, 0.0, delta * 28.0)
		muzzle_light.enabled = muzzle_light.energy > 0.02
	if _gun == null or _busy > 0.0 or (_swing_tween and _swing_tween.is_running()):
		return
	_gun_recoil = move_toward(_gun_recoil, 0.0, delta * 9.0)
	var slide := clampf(_gun.recoil / 30.0, 1.5, 9.0) * _gun_recoil
	weapon_sprite.position.x = GameConfig.GUN_HOLD_FORWARD - slide
	var climb := clampf(_gun.recoil / 900.0, 0.03, 0.3) * _gun_recoil
	var tilt := 0.0
	var twirl := 0.0
	if is_reloading():
		var p := get_reload_progress()
		if _gun.id == &"pistol":
			twirl = TAU * ease(p, -2.2)
		else:
			tilt = sin(p * PI) * 0.7 + 0.12 * exp(-pow((p - 0.62) / 0.06, 2.0))
	if _swap_left > 0.0:
		tilt += (_swap_left / GameConfig.GUN_SWAP_SEC) * 1.1
	weapon_pivot.rotation = _gun_angle - (climb - tilt) * weapon_pivot.scale.y
	weapon_sprite.rotation = -twirl
	if weapon_sprite.hframes == MINIGUN_SPIN_FRAMES:
		_spin_phase = fmod(_spin_phase + delta * 30.0 * _spin, float(MINIGUN_SPIN_FRAMES))
		weapon_sprite.frame = int(_spin_phase) % MINIGUN_SPIN_FRAMES


## Adds the gun kick and the lean toward the mouse to the camera offset (after
## ShakeCamera wrote its shake: process_priority).
func _update_camera_feel(delta: float) -> void:
	_kick = _kick.lerp(Vector2.ZERO, minf(1.0, GameConfig.GUN_KICK_RETURN * delta))
	var lead := Vector2.ZERO
	if _gun and is_mouse_aiming() and not frozen and not _knocked_out:
		var vp := get_viewport()
		var rel := vp.get_mouse_position() - vp.get_visible_rect().size * 0.5
		lead = (rel / camera.zoom * GameConfig.GUN_CAMERA_LEAD).limit_length(GameConfig.GUN_CAMERA_LEAD_MAX)
	elif _gun and is_stick_aiming() and not frozen and not _knocked_out:
		lead = _stick_dir * GameConfig.PAD_CAMERA_LEAD * maxf(_stick_amount, 0.5)
	_lead = _lead.lerp(lead, minf(1.0, 5.0 * delta))
	var extra := _kick + _lead
	if extra.length_squared() > 0.0025:
		camera.offset += extra


# --- v0.10 [SAVE] mid-game saves (docs/SAVE_SYSTEM.md). Appended block: keep it last. ---

var save_id := "player"


func _enter_tree() -> void:
	add_to_group("saveable")


## Where you stand (the room too) and your HP. Knocked out = you wake up at home.
func save_data() -> Dictionary:
	return {
		"pos": [global_position.x, global_position.y],
		"room": String(get_parent().get_path_to(current_interior)) if current_interior else "",
		"hp": health.current_health,
		"max_hp": health.max_health,
		"ko": _knocked_out,
	}


func load_data(data: Dictionary) -> void:
	var pos: Array = data.get("pos", [])
	if bool(data.get("ko", false)) or int(data.get("hp", 1)) <= 0 or pos.size() < 2:
		return
	var room: Interior = null
	var room_path := String(data.get("room", ""))
	if room_path != "":
		room = get_parent().get_node_or_null(room_path) as Interior
		if room == null:
			return  # the room is gone (renamed): start at home
	var rect := room.get_walk_rect() if room else GameConfig.WALK_AREA
	enter_area(room, Vector2(float(pos[0]), float(pos[1])).clamp(rect.position, rect.end))
	health.setup(GameState.get_player_max_hp(), SaveManager.hp_from_save(data, GameState.get_player_max_hp()))
