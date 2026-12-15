class_name Buddy
extends CharacterBody2D
## v0.9 [VS]: co-op player 2, a second red mushroom with a yellow-orange cap, on its
## own gamepad (Controls player 2: the "p2_" actions). Spawned by Main/Players
## (scenes/coop/local_players.gd) when player 2 joins a co-op session, freed when
## they leave. Not in the "player" group (that stays player 1: HUD, score, perks,
## enemies' first pick); it is in `red_helper` (raiders, minions, blue bullets and
## bombs target it, Combat.try_hit_red hurts it) and `buddy`.
##
## Controls (pad layout of Controls.PAD_LAYOUT): left stick moves, right stick aims
## (ZERO = aim where you walk) with a pad aim assist toward the nearest enemy in a
## cone, RT/X attacks with the buddy's own weapon (melee through Combat.try_hit,
## the bow's arrows, guns through Bullet.spawn RED with their own magazines; hold
## for automatic guns), B/LT dodge-rolls (i-frames like the player), A uses the
## thing in reach (plant / water / harvest a field spot, chop a tree, open a supply
## crate, a door, the neighbor's chest; hold A to keep going like hold E), Y reloads,
## RB cycles through the weapons the village owns (GameState.owned_weapons; the
## buddy picks its own, player 1's equipped weapon is untouched).
## Menus (shop, build, town) stay player 1's: the buddy never opens them.
## Stats come from GameState like the player's (shared upgrades and perks); KO =>
## back at the Town Hall after BUDDY_RESPAWN_SEC. Input is polled every physics
## frame (edge-detected), so Input.action_press("p2_...") drives it in tests.
## Look: CharacterLook &"buddy" when the ID stream's sheet exists, else the player
## sheet through buddy_cap.gdshader (red cap -> yellow-orange).

const ARROW_SCENE := preload("res://scenes/combat/arrow/arrow.tscn")
const CAP_SHADER := preload("res://scenes/coop/buddy/buddy_cap.gdshader")
const TOOL_TEXTURES := {
	&"water": preload("res://assets/sprites/tools/hd/watering_can.png"),
	&"chop": preload("res://assets/sprites/tools/hd/axe.png"),
}
const SHEET := &"buddy"
const SHEET_PATH := "res://assets/sprites/characters/hd/buddy.png"
const PLAYER := 2
## Melee weapons and tools are held this high above the feet (guns: BULLET_DRAW_HEIGHT).
const HAND_HEIGHT := 17.0
## Interactables the buddy may use (scripts by file name); InteractProxies only for
## supply crates. Everything else (shop, build lots, Town Hall board, bed...) opens
## player 1's menus, so it stays player 1's.
const USABLE_SCRIPTS: Array[String] = ["crop_spot.gd", "wood_tree.gd", "door.gd", "loot_chest.gd", "well.gd", "forage_spot.gd"]
const ACTIONS: Array[StringName] = [&"attack", &"dodge", &"interact", &"reload", &"switch_weapon"]

@onready var sprite: Sprite2D = $Sprite2D
@onready var look: CharacterLook = $CharacterLook
@onready var health: HealthComponent = $HealthComponent
@onready var interact_area: Area2D = $InteractArea
@onready var weapon_pivot: Node2D = $WeaponPivot
@onready var weapon_sprite: Sprite2D = $WeaponPivot/WeaponSprite
@onready var muzzle_flash: Sprite2D = $WeaponPivot/WeaponSprite/MuzzleFlash
@onready var attack_fx: Polygon2D = $WeaponPivot/AttackFx
@onready var health_bar: ProgressBar = $HealthBar
@onready var body_animator: BodyAnimator = $BodyAnimator
@onready var lantern: PointLight2D = $Lantern

## Direction attacks go: the right stick, else the last walk direction.
var aim: Vector2 = Vector2.RIGHT
## The room the buddy is in (null = outdoors). Main/Players moves it through doors.
var current_interior: Interior = null
## True while a door fade runs (Main/Players).
var frozen: bool = false
## The weapon in the buddy's hand (one of GameState.owned_weapons).
var weapon_id: StringName = &"fists"
## Tests: a fixed right-stick aim (ZERO = read the pad).
var aim_override: Vector2 = Vector2.ZERO
var spawn_position: Vector2

var _attack_cooldown: float = 0.0
var _knocked_out: bool = false
var _busy: float = 0.0
var _repeat_wait: float = 0.0
var _roll_time: float = 0.0
var _roll_cooldown: float = 0.0
var _iframes: float = 0.0
var _roll_dir: Vector2 = Vector2.RIGHT
var _ghost_timer: float = 0.0
var _knockback: Vector2 = Vector2.ZERO
var _step_timer: float = 0.0
var _held: Dictionary = {}
var _pressed: Dictionary = {}
var _current_interactable: Node = null
var _prompt: String = ""
var _swing_tween: Tween
var _tool_tween: Tween
var _assist_target: Node2D = null
# Guns.
var _mags: Dictionary = {}
var _reload_left: float = 0.0
var _reload_total: float = 0.0
var _reload_id: StringName = &""
var _spin: float = 0.0
var _flash_left: float = 0.0
var _gun_recoil: float = 0.0
var _gun_angle: float = 0.0
var _shot_count: int = 0
var _gun_behind: bool = false
var _world_fx: GunWorldFx = null
var _respawn_left: float = 0.0


func _ready() -> void:
	add_to_group("red_helper")
	add_to_group("buddy")
	_setup_look()
	health.setup(GameState.get_buddy_max_hp())
	health.health_changed.connect(_on_health_changed)
	health.died.connect(_on_died)
	muzzle_flash.material = GunFx.ADD
	Events.day_started.connect(_on_day_started)
	Events.stats_changed.connect(_on_stats_changed)
	Events.weapon_purchased.connect(_on_weapon_purchased)
	var tag := NameTag.make("P2", GameConfig.P2_TAG_COLOR, 90.0)
	tag.name = "P2Tag"
	add_child(tag)
	if not GameState.owns_weapon(weapon_id):
		weapon_id = GameState.equipped_weapon
	_show_weapon()
	_on_health_changed(health.current_health, health.max_health)
	_setup_world_fx.call_deferred()


## The buddy's sheet: ID's "buddy" sheet once it exists, else the player sheet
## with the cap hue-shifted to yellow-orange.
func _setup_look() -> void:
	if SHEET in CharacterLook.CHARACTERS and ResourceLoader.exists(SHEET_PATH):
		look.set_character(SHEET)
		sprite.material = null
		return
	look.set_character(&"player")
	var mat := ShaderMaterial.new()
	mat.shader = CAP_SHADER
	mat.set_shader_parameter("hue_shift", GameConfig.BUDDY_CAP_HUE_SHIFT)
	sprite.material = mat


func uses_fallback_look() -> bool:
	return sprite.material != null


func _setup_world_fx() -> void:
	if is_inside_tree():
		_world_fx = GunWorldFx.ensure(get_parent())


# --- Frame ---------------------------------------------------------------------

func _physics_process(delta: float) -> void:
	_read_buttons()
	_attack_cooldown = maxf(0.0, _attack_cooldown - delta)
	_roll_cooldown = maxf(0.0, _roll_cooldown - delta)
	_iframes = maxf(0.0, _iframes - delta)
	_tick_guns(delta)
	if _knocked_out:
		_respawn_left = maxf(0.0, _respawn_left - delta)
		return
	if GameState.is_game_over or frozen:
		velocity = Vector2.ZERO
		return
	if _roll_time > 0.0:
		_process_roll(delta)
		return
	if _busy > 0.0:
		_busy -= delta
		velocity = Vector2.ZERO
		if _busy <= 0.0:
			_show_weapon()
		_update_interact_target()
		return
	var input := Controls.get_move(PLAYER)
	if _pressed.get(&"dodge", false) and can_dodge():
		_start_roll(input)
		return
	velocity = input * GameState.get_move_speed_with(get_weapon()) + _knockback
	_knockback = _knockback.lerp(Vector2.ZERO, minf(1.0, GameConfig.KNOCKBACK_DECAY * delta))
	move_and_slide()
	var walk := get_walk_rect()
	global_position = global_position.clamp(walk.position, walk.end)
	if input.length() > 0.1:
		_step_timer -= delta
		if _step_timer <= 0.0:
			_step_timer = 0.3
			Fx.burst(get_parent(), global_position + Vector2(0, -2), &"dust", Color.WHITE, 0.3)
	_update_aim(input)
	if _pressed.get(&"switch_weapon", false):
		cycle_weapon()
	if _pressed.get(&"reload", false):
		reload()
	_process_attack(delta)
	_update_interact_target()
	if _pressed.get(&"interact", false):
		_do_interact()
	else:
		_repeat_held_interact(delta)


## Polls the p2_ buttons once per physics frame: _held = down now, _pressed = went
## down this frame (works for pads and for Input.action_press in tests).
func _read_buttons() -> void:
	for action in ACTIONS:
		var down := Controls.is_pressed(PLAYER, action)
		_pressed[action] = down and not _held.get(action, false)
		_held[action] = down


func _process(delta: float) -> void:
	_update_gun_visuals(delta)


# --- Movement ------------------------------------------------------------------

func get_walk_rect() -> Rect2:
	return current_interior.get_walk_rect() if current_interior else GameConfig.WALK_AREA


## Puts the buddy in a room (or outdoors when interior is null) at `destination`.
## Indoors it leaves `red_helper` (raiders outside can't reach it anyway).
func enter_area(interior: Interior, destination: Vector2) -> void:
	current_interior = interior
	var walk := get_walk_rect()
	global_position = destination.clamp(walk.position, walk.end)
	velocity = Vector2.ZERO
	_knockback = Vector2.ZERO
	lantern.visible = interior == null
	if interior == null:
		if not _knocked_out:
			add_to_group("red_helper")
	else:
		remove_from_group("red_helper")


func can_dodge() -> bool:
	return _roll_cooldown <= 0.0 and _roll_time <= 0.0 and _busy <= 0.0 \
		and not _knocked_out and not frozen and not GameState.is_game_over


func is_rolling() -> bool:
	return _roll_time > 0.0


func is_invulnerable() -> bool:
	return _iframes > 0.0


func is_busy() -> bool:
	return _busy > 0.0


func is_knocked_out() -> bool:
	return _knocked_out


## Seconds until a knocked-out buddy is back (0 when standing).
func get_respawn_left() -> float:
	return _respawn_left if _knocked_out else 0.0


func _start_roll(input: Vector2) -> void:
	_roll_dir = input.normalized() if input.length() > 0.1 else aim
	_roll_time = GameConfig.DODGE_SEC
	_roll_cooldown = GameState.get_dodge_cooldown()
	_iframes = GameConfig.DODGE_IFRAMES_SEC
	_knockback = Vector2.ZERO
	if absf(_roll_dir.x) > 0.1:
		sprite.flip_h = _roll_dir.x < 0
	body_animator.suspended = true
	# Spin around the body's middle (same shift as the player: CharacterLook adds the 2x fix).
	sprite.offset.y += 32.0
	sprite.position.y = -32.0
	sprite.rotation = 0.0
	var tween := create_tween()
	tween.tween_property(sprite, "rotation", TAU * (-1.0 if sprite.flip_h else 1.0), GameConfig.DODGE_SEC).set_ease(Tween.EASE_OUT)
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
		Fx.afterimage(sprite, Color(1.0, 0.78, 0.35, 0.55))
	if _roll_time <= 0.0:
		_end_roll()


func _end_roll() -> void:
	_roll_time = 0.0
	sprite.rotation = 0.0
	sprite.offset.y -= 32.0
	sprite.position.y = 0.0
	body_animator.suspended = false
	Fx.pop(sprite, 0.12)


func apply_knockback(push: Vector2) -> void:
	if not _knocked_out:
		_knockback += push


# --- Aim -----------------------------------------------------------------------

func _update_aim(input: Vector2) -> void:
	var stick := aim_override if aim_override != Vector2.ZERO else Controls.get_aim(PLAYER)
	if stick.length() > 0.1:
		aim = stick.normalized()
	elif input.length() > 0.1:
		aim = input.normalized()
	if absf(aim.x) > 0.05:
		sprite.flip_h = aim.x < 0.0
	var weapon := get_weapon()
	var cone := GameConfig.BUDDY_AIM_ASSIST_DEG if weapon.kind == WeaponData.Kind.GUN else GameConfig.BUDDY_MELEE_ASSIST_DEG
	_assist_target = _find_assist_target(weapon.reach * GameConfig.BUDDY_AIM_ASSIST_RANGE, cone)
	_aim_weapon()


## Pad aim assist: the best hittable target inside the cone around `aim`
## (close and centred wins). Null when nothing fits.
func _find_assist_target(reach: float, cone_deg: float) -> Node2D:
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


func get_assist_target() -> Node2D:
	return _assist_target if is_instance_valid(_assist_target) else null


## Where the next attack goes: toward the assist target, else `aim`.
func get_shot_dir() -> Vector2:
	var target := get_assist_target()
	if target:
		var to := target.global_position - global_position
		if to.length() > 1.0:
			return to.normalized()
	return aim


# --- Weapons -------------------------------------------------------------------

func get_weapon() -> WeaponData:
	var data := WeaponCatalog.get_by_id(weapon_id)
	return data if data else WeaponCatalog.get_by_id(WeaponCatalog.STARTING_WEAPON)


func has_gun_out() -> bool:
	return get_weapon().kind == WeaponData.Kind.GUN


## Next weapon the village owns, in catalog order (RB).
func cycle_weapon() -> void:
	var owned: Array[StringName] = []
	for data in WeaponCatalog.all():
		if GameState.owns_weapon(data.id):
			owned.append(data.id)
	if owned.size() < 2:
		return
	equip((owned[(owned.find(weapon_id) + 1) % owned.size()]))


func equip(id: StringName) -> void:
	if not GameState.owns_weapon(id) or id == weapon_id:
		return
	if is_reloading():
		_cancel_reload()
	weapon_id = id
	_spin = 0.0
	_attack_cooldown = maxf(_attack_cooldown, GameConfig.GUN_SWAP_SEC if has_gun_out() else 0.0)
	Events.sfx_cue.emit(&"weapon_swap", global_position)
	_show_weapon()
	Fx.pop(sprite, 0.06)


func _on_weapon_purchased(id: StringName) -> void:
	# A new gun for the village: the buddy grabs it too if it only had fists.
	if weapon_id == &"fists":
		equip(id)


func _process_attack(delta: float) -> void:
	var weapon := get_weapon()
	if weapon.kind == WeaponData.Kind.GUN:
		_process_trigger(weapon, delta)
		return
	_spin = 0.0
	if _pressed.get(&"attack", false) and _attack_cooldown <= 0.0:
		_attack(weapon)


func _attack(weapon: WeaponData) -> void:
	_attack_cooldown = GameState.get_attack_cooldown(weapon)
	var crit := randf() < GameState.get_crit_chance()
	var damage := GameState.get_weapon_damage(weapon)
	if crit:
		damage = GameState.get_crit_damage(damage)
	var dir := get_shot_dir()
	if weapon.kind == WeaponData.Kind.RANGED:
		var arrow := ARROW_SCENE.instantiate() as Arrow
		get_parent().add_child(arrow)
		arrow.setup(self, global_position + dir * 20.0, dir, weapon, damage, crit)
		Audio.play(&"arrow")
		return
	_melee(weapon, dir, damage, crit)


## Hits every valid body in a circle in front (feet level), like the player's swing.
## Quiet by day (no "No fighting in daylight!" toast for player 2's swings).
func _melee(weapon: WeaponData, dir: Vector2, damage: int, crit: bool) -> void:
	_play_swing(weapon, dir)
	Audio.play(&"swing", 0.0, 1.15 if crit else 1.0)
	var shape := CircleShape2D.new()
	shape.radius = weapon.reach
	var query := PhysicsShapeQueryParameters2D.new()
	query.shape = shape
	query.transform = Transform2D(0.0, global_position + Vector2(0, -8) + dir * weapon.reach * 0.75)
	query.collision_mask = Combat.ATTACK_MASK
	query.exclude = [get_rid()]
	var done := {}
	for hit in get_world_2d().direct_space_state.intersect_shape(query, 16):
		var body: Node = Combat.target_of(hit.collider)
		if done.has(body):
			continue
		done[body] = true
		Combat.try_hit(body, damage, self, crit, Vector2.INF, -1.0, true)


func _play_swing(weapon: WeaponData, dir: Vector2) -> void:
	Fx.pop(sprite, 0.12)
	if weapon.held_texture == null:
		attack_fx.visible = true
		attack_fx.modulate.a = 1.0
		weapon_pivot.rotation = dir.angle()
		var fx_tween := create_tween()
		fx_tween.tween_property(attack_fx, "modulate:a", 0.0, 0.15)
		fx_tween.tween_callback(func() -> void: attack_fx.visible = false)
		return
	var base := dir.angle()
	var side := weapon_pivot.scale.y
	if _swing_tween:
		_swing_tween.kill()
	_swing_tween = create_tween()
	weapon_pivot.rotation = base - 1.3 * side
	_swing_tween.tween_property(weapon_pivot, "rotation", base + 1.1 * side, 0.12)
	_swing_tween.tween_property(weapon_pivot, "rotation", base, 0.1)


## Guns: tap to fire, hold for automatics; the minigun spins up while held.
func _process_trigger(gun: WeaponData, delta: float) -> void:
	var held: bool = _held.get(&"attack", false)
	var pulled: bool = _pressed.get(&"attack", false)
	if gun.spin_up_sec > 0.0:
		if held and not is_reloading():
			_spin = minf(1.0, _spin + delta / gun.spin_up_sec)
		else:
			_spin = maxf(0.0, _spin - delta / (gun.spin_up_sec * GameConfig.GUN_SPIN_DOWN_MULT))
	if not pulled and not (gun.automatic and held):
		return
	if _attack_cooldown > 0.0 or is_reloading():
		return
	if gun.spin_up_sec > 0.0 and _spin < 1.0:
		return
	if GameState.get_magazine_size(gun) > 0 and get_ammo(gun.id) <= 0:
		if pulled:
			Events.sfx_cue.emit(&"dry_fire", global_position)
		reload()
		return
	_fire_gun(gun)


func _fire_gun(gun: WeaponData) -> void:
	var dir := get_shot_dir()
	_attack_cooldown = GameState.get_gun_cooldown(gun)
	var crit := randf() < GameState.get_crit_chance()
	var damage := GameState.get_gun_damage(gun)
	if crit:
		damage = GameState.get_crit_damage(damage)
	var pellets := maxi(1, gun.pellets)
	var spread := deg_to_rad(gun.spread_deg)
	var opts := {
		"speed": gun.projectile_speed, "range": gun.reach, "crit": crit, "pierce": gun.pierce,
		"explosion_radius": gun.explosion_radius, "knockback": GameState.get_gun_knockback(gun, crit),
		"kind": gun.bullet_kind, "weapon_id": gun.id, "muzzle_px": _muzzle_distance(gun) - 4.0,
	}
	var from := global_position + dir * 4.0
	for i in pellets:
		var offset := 0.0
		if pellets > 1:
			offset = (float(i) / float(pellets - 1) - 0.5) * spread
		elif spread > 0.0:
			offset = _jitter(0) * spread * 0.35
		Bullet.spawn(get_parent(), self, from, dir.rotated(offset), damage, GameConfig.Team.RED, opts)
	_shot_count += 1
	if GameState.get_magazine_size(gun) > 0:
		_mags[gun.id] = maxi(0, get_ammo(gun.id) - 1)
	Events.gun_fired.emit(gun.id, get_muzzle_position(), GameConfig.Team.RED)
	_gun_feedback(gun, dir)
	if GameState.get_magazine_size(gun) > 0 and get_ammo(gun.id) <= 0:
		reload()


## Deterministic -1..1 per shot (no global RNG: tests stay pinned).
func _jitter(i: int) -> float:
	return fposmod(float(_shot_count * 7 + i * 13) * 0.6180339887 + float(i) * 0.31, 1.0) * 2.0 - 1.0


func _muzzle_distance(gun: WeaponData) -> float:
	return GameConfig.GUN_HOLD_FORWARD + (gun.muzzle.x - gun.grip.x) * 0.5


func _gun_feedback(gun: WeaponData, dir: Vector2) -> void:
	_knockback -= dir * gun.recoil
	_gun_recoil = 1.0
	var size := gun.flash_scale
	GunFx.setup_flash_sprite(muzzle_flash, gun.flash, _shot_count % GunFx.FLASH_FRAMES, size)
	muzzle_flash.scale = Vector2.ONE * size
	muzzle_flash.position = gun.muzzle - gun.grip
	muzzle_flash.visible = true
	_flash_left = 0.07 if gun.flash != &"small" else 0.045
	if gun.casing != &"" and is_instance_valid(_world_fx):
		var port := weapon_sprite.to_global(gun.eject - gun.grip)
		_world_fx.eject(port, global_position.y, -1.0 if dir.x >= 0.0 else 1.0, gun.casing == &"shell")
	if gun.flash == &"big" or gun.bullet_kind == &"slug" or gun.flash == &"rocket":
		GunFx.smoke_puff(get_parent(), get_muzzle_position(), dir, 0.8)


func get_muzzle_position() -> Vector2:
	var weapon := get_weapon()
	if weapon.kind != WeaponData.Kind.GUN:
		return global_position + Vector2(0, -GameConfig.BULLET_DRAW_HEIGHT)
	return weapon_sprite.to_global(weapon.muzzle - weapon.grip)


## Rounds left in gun `id` (the one in hand if empty). 0 for non-guns.
func get_ammo(id: StringName = &"") -> int:
	var data := get_weapon() if id == &"" else WeaponCatalog.get_by_id(id)
	if data == null or data.kind != WeaponData.Kind.GUN:
		return 0
	return int(_mags.get(data.id, GameState.get_magazine_size(data)))


func is_reloading() -> bool:
	return _reload_left > 0.0


func get_reload_progress() -> float:
	if not is_reloading() or _reload_total <= 0.0:
		return 0.0
	return clampf(1.0 - _reload_left / _reload_total, 0.0, 1.0)


func reload() -> bool:
	var gun := get_weapon()
	if gun.kind != WeaponData.Kind.GUN or is_reloading():
		return false
	var size := GameState.get_magazine_size(gun)
	if size <= 0 or get_ammo(gun.id) >= size:
		return false
	_reload_id = gun.id
	_reload_total = GameState.get_reload_sec(gun)
	_reload_left = _reload_total
	return true


func refill_ammo() -> void:
	_cancel_reload()
	_mags.clear()


func _cancel_reload() -> void:
	_reload_left = 0.0
	_reload_total = 0.0
	_reload_id = &""


func _tick_guns(delta: float) -> void:
	if _reload_left > 0.0:
		_reload_left -= delta
		if _reload_left <= 0.0:
			var data := WeaponCatalog.get_by_id(_reload_id)
			if data:
				_mags[_reload_id] = GameState.get_magazine_size(data)
			_cancel_reload()
			Fx.pop(sprite, 0.05)


# --- Weapon visuals ------------------------------------------------------------

func _show_weapon() -> void:
	if _tool_tween:
		_tool_tween.kill()
	var weapon := get_weapon()
	weapon_sprite.hframes = 1
	weapon_sprite.frame = 0
	weapon_sprite.rotation = 0.0
	weapon_sprite.texture = weapon.held_texture
	weapon_sprite.visible = weapon.held_texture != null
	muzzle_flash.visible = false
	if weapon.kind == WeaponData.Kind.GUN:
		weapon_pivot.position = Vector2(0, -GameConfig.BULLET_DRAW_HEIGHT)
		weapon_sprite.position = Vector2(GameConfig.GUN_HOLD_FORWARD, 0)
		weapon_sprite.offset = -weapon.grip
	else:
		_set_gun_behind(false)
		weapon_pivot.position = Vector2(0, -HAND_HEIGHT)
		weapon_sprite.position = Vector2.ZERO
		if weapon.held_texture:
			var size := weapon.held_texture.get_size()
			var grip_x := 6.0 if weapon.kind == WeaponData.Kind.MELEE else size.x * 0.75
			weapon_sprite.offset = Vector2(-grip_x, -size.y / 2.0)
	_aim_weapon()


func _aim_weapon() -> void:
	if (_swing_tween and _swing_tween.is_running()) or _busy > 0.0:
		return
	var dir := get_shot_dir()
	weapon_pivot.scale.y = -1.0 if dir.x < -0.01 else 1.0
	if has_gun_out():
		_gun_angle = dir.angle()
		_set_gun_behind(dir.y < -0.6)
	else:
		weapon_pivot.rotation = dir.angle()


func _set_gun_behind(behind: bool) -> void:
	if behind == _gun_behind:
		return
	_gun_behind = behind
	move_child(weapon_pivot, sprite.get_index())


func _update_gun_visuals(delta: float) -> void:
	_flash_left -= delta
	if _flash_left <= 0.0 and muzzle_flash.visible:
		muzzle_flash.visible = false
	var gun := get_weapon()
	if gun.kind != WeaponData.Kind.GUN or _busy > 0.0:
		return
	_gun_recoil = move_toward(_gun_recoil, 0.0, delta * 9.0)
	weapon_sprite.position.x = GameConfig.GUN_HOLD_FORWARD - clampf(gun.recoil / 30.0, 1.5, 9.0) * _gun_recoil
	var tilt := sin(get_reload_progress() * PI) * 0.7 if is_reloading() else 0.0
	weapon_pivot.rotation = _gun_angle - (clampf(gun.recoil / 900.0, 0.03, 0.3) * _gun_recoil - tilt) * weapon_pivot.scale.y


# --- Interaction ---------------------------------------------------------------

## May the buddy use `node`? (Fields, trees, doors, the neighbor's chest, crates.)
func can_use(node: Node) -> bool:
	if node == null or not node.is_in_group("interactable") or not node.has_method("interact"):
		return false
	var script: Script = node.get_script()
	if script and script.resource_path.get_file() in USABLE_SCRIPTS:
		return true
	if "target" in node:
		var target = node.get("target")
		return is_instance_valid(target) and (target as Node).is_in_group("supply_crate")
	return false


## Picks the best usable interactable in reach (like the player: lowest priority,
## then the closest) and keeps its prompt for the P2 HUD (get_prompt()).
func _update_interact_target() -> void:
	var best: Node = null
	var best_score := INF
	for area in interact_area.get_overlapping_areas():
		if not can_use(area):
			continue
		var score := global_position.distance_squared_to(area.global_position)
		if area.has_method("get_interact_priority"):
			score += area.get_interact_priority() * 1.0e6
		if score < best_score:
			best = area
			best_score = score
	_current_interactable = best
	_prompt = ""
	if best and best.has_method("get_interact_prompt"):
		_prompt = _prompt_for_pad(str(best.get_interact_prompt()))


## "[E] Water plant" -> "[A] Water plant" (player 2's button).
func _prompt_for_pad(text: String) -> String:
	var key := Controls.p2_prompt(&"interact")
	if key == "":
		return text
	return text.replace("[E]", "[%s]" % key).replace("hold E", "hold " + key)


## The prompt of the thing in reach ("" = nothing), with player 2's button.
func get_prompt() -> String:
	return _prompt if not _knocked_out else ""


func get_current_interactable() -> Node:
	return _current_interactable if is_instance_valid(_current_interactable) else null


func _do_interact() -> void:
	var target := get_current_interactable()
	if target == null or _busy > 0.0:
		return
	_repeat_wait = GameConfig.INTERACT_REPEAT_SEC
	target.interact(self)
	_update_interact_target()


## Holding A keeps planting / watering / harvesting / chopping.
func _repeat_held_interact(delta: float) -> void:
	_repeat_wait -= delta
	if _repeat_wait > 0.0 or not _held.get(&"interact", false):
		return
	var target := get_current_interactable()
	if target and target.has_method("can_repeat_interact") and target.can_repeat_interact():
		_do_interact()


## A short farm/chop action (called by the thing being used): face it, show the
## tool, stand still for `seconds`. Same contract as Player.play_action().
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
	weapon_sprite.texture = tex
	weapon_sprite.visible = true
	weapon_sprite.offset = Vector2(-6, -tex.get_size().y / 2.0)
	weapon_pivot.scale.y = -1.0 if left else 1.0
	if _tool_tween:
		_tool_tween.kill()
	_tool_tween = create_tween()
	if kind == &"water":
		weapon_pivot.rotation = base
		_tool_tween.tween_property(weapon_pivot, "rotation", base + 0.75 * side, seconds * 0.25)
		_tool_tween.tween_interval(seconds * 0.5)
		_tool_tween.tween_property(weapon_pivot, "rotation", base, seconds * 0.25)
	else:
		weapon_pivot.rotation = base - 1.3 * side
		_tool_tween.tween_property(weapon_pivot, "rotation", base + 0.5 * side, seconds * 0.5)


# --- Health, KO, respawn ---------------------------------------------------------

func take_damage(amount: int, attacker: Node = null) -> void:
	if _knocked_out:
		return
	if is_invulnerable():
		Fx.float_text(get_parent(), global_position, "DODGED!", Color(0.6, 0.95, 1.0))
		return
	health.take_damage(amount)
	Fx.hit_flash(sprite)
	Fx.damage_number(get_parent(), global_position, amount, false, Color(1.0, 0.7, 0.35))
	if attacker is Node2D:
		var push := (global_position - (attacker as Node2D).global_position).normalized()
		apply_knockback(push * GameConfig.PLAYER_KNOCKBACK * 0.6)


func _on_health_changed(current: int, maximum: int) -> void:
	health_bar.max_value = maximum
	health_bar.value = current
	Events.p2_health_changed.emit(current, maximum)


func _on_stats_changed() -> void:
	var new_max := GameState.get_buddy_max_hp()
	if new_max == health.max_health:
		return
	var lost := health.max_health - health.current_health
	health.setup(new_max, maxi(1, new_max - lost) if health.current_health > 0 else 0)


## Dawn: full health and fresh magazines (like the player).
func _on_day_started(_day: int) -> void:
	refill_ammo()
	if TimeManager.resuming or _knocked_out:
		return
	if health.current_health < health.max_health:
		health.heal(health.max_health)
		Fx.burst(get_parent(), global_position + Vector2(0, -30), &"sparkle")


func _on_died() -> void:
	_knocked_out = true
	_respawn_left = GameConfig.BUDDY_RESPAWN_SEC
	if _roll_time > 0.0:
		_end_roll()
	_cancel_reload()
	_spin = 0.0
	_busy = 0.0
	_knockback = Vector2.ZERO
	remove_from_group("red_helper")
	Fx.burst(get_parent(), global_position + Vector2(0, -24), &"poof")
	visible = false
	$CollisionShape2D.set_deferred("disabled", true)
	Events.local_player_downed.emit(PLAYER)
	Events.show_message.emit(tr("Player 2 got knocked out! Back at the Town Hall in %d s...") % roundi(GameConfig.BUDDY_RESPAWN_SEC))
	await Fx.node_timer(self, GameConfig.BUDDY_RESPAWN_SEC)
	respawn()


## Back on its feet in front of the Town Hall (outdoors), full health and ammo.
func respawn() -> void:
	if not _knocked_out:
		return
	enter_area(null, _respawn_point())
	health.heal_full()
	refill_ammo()
	_knocked_out = false
	_respawn_left = 0.0
	visible = true
	$CollisionShape2D.set_deferred("disabled", false)
	add_to_group("red_helper")
	Fx.burst(get_parent(), global_position + Vector2(0, -24), &"sparkle")
	Fx.pop(sprite, 0.25)
	Events.local_player_respawned.emit(PLAYER)


func _respawn_point() -> Vector2:
	var player := get_tree().get_first_node_in_group("player") as Node2D
	if player and "spawn_position" in player:
		return (player.get("spawn_position") as Vector2) + GameConfig.BUDDY_RESPAWN_OFFSET
	return spawn_position
