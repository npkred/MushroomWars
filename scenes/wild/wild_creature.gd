class_name WildCreature
extends CharacterBody2D
## v0.12 WILD: a creature of the meadow or the mine. One script, five kinds
## (GameConfig.WILD_CREATURES):
##   puff      Puffmoth: timid, runs from you, drops fiber.
##   beetle    Horn Beetle: sees you, winds up (a tell), charges in a straight line, then
##             rests a moment (hit it then). Drops a bug shell.
##   slug      Crop Slug: crawls to your fields and eats a plant every few seconds
##             (CropSpot.trample) until you squash it. Never fights back.
##   stalker   Night Stalker: only in the dark (the meadow at night, the deep mine); hunts
##             you and bites hard after a short tell.
##   guardian  Crystal Guardian (mine floor 5): slow, a ground slam with a ring tell and the
##             beetle's rush.
## They are hittable at any time of day: groups `wild_creature` + Combat.ANY_TIME_GROUP (so
## no extra arm in Combat is needed: fists, arrows, bullets and blasts all work). They hurt
## your side with Combat.try_hit_red(). Numbers through GameState (get_creature_hp / _damage /
## _ko_reward: day, mine floor, difficulty). A KO puts the drops in the bag, pays coins, emits
## Events.enemy_knocked_out(self, pos, &"creature") (score, ragdoll, sounds),
## Events.creature_beaten, progress &"creature", Medals "creatures_beaten", then `beaten` and
## `gone`. vanish() (dawn, dusk, leaving the mine floor) only emits `gone`.
## Walking: Nav.next_point_for() outdoors (rooms have no grid), kept inside `home_rect`.
## Art: one pre-rendered frame per kind (tools/render_v11_wild.py), animated by code
## (hop, squash, shake, flip).

signal gone(creature: Node, world_position: Vector2)
signal beaten(creature: Node)

enum State { WANDER, FLEE, CHASE, WINDUP, CHARGE, REST, BITE, SLAM, EAT }

const ART := "res://assets/sprites/wild/hd/creature_%s.png"
const FOE_GROUPS: Array[StringName] = [&"player", &"buddy"]
const TELL_COLOR := Color(1.5, 1.2, 1.1)

## Day the "a slug is eating your flowers" line was last shown (once a day).
static var slug_warned_day: int = -1

var kind: StringName = &"puff"
## Where it may walk.
var home_rect: Rect2 = GameConfig.WILD_MEADOW_RECT
## 0 = the meadow; 1..5 = the mine floor it lives on (tougher deeper).
var mine_floor: int = 0
var state: State = State.WANDER
var sprite: Sprite2D
var health: HealthComponent
## For the KO launch (MayhemDirector reads them by name).
var ko_direction: Vector2 = Vector2.RIGHT
var ko_power: float = GameConfig.KNOCKBACK

var _def: Dictionary = {}
var _damage: int = 0
var _speed: float = 60.0
var _t: float = 0.0
var _state_left: float = 0.0
var _cooldown: float = 0.0
var _rush_left: float = 0.0
var _move: Vector2 = Vector2.ZERO
var _knock: Vector2 = Vector2.ZERO
var _dir: Vector2 = Vector2.RIGHT
var _wander_to: Vector2 = Vector2.INF
var _wander_wait: float = 0.0
var _charge_hit: bool = false
var _knocked_out: bool = false
var _leaving: bool = false
var _spot: CropSpot = null
var _spot_check: float = 0.0
var _base_y: float = 0.0


static func make(p_kind: StringName, pos: Vector2, p_home: Rect2, p_floor: int = 0) -> WildCreature:
	var c := WildCreature.new()
	c.kind = p_kind if GameConfig.WILD_CREATURES.has(p_kind) else &"puff"
	c.position = pos
	c.home_rect = p_home
	c.mine_floor = p_floor
	c._build()
	return c


func _build() -> void:
	_def = GameConfig.WILD_CREATURES[kind]
	name = "Creature%s" % String(kind).capitalize()
	collision_layer = 4
	collision_mask = 9
	motion_mode = CharacterBody2D.MOTION_MODE_FLOATING
	add_to_group("wild_creature")
	add_to_group(Combat.ANY_TIME_GROUP)
	var feet := CollisionShape2D.new()
	var circle := CircleShape2D.new()
	circle.radius = float(_def.get("radius", 10.0))
	feet.shape = circle
	feet.position = Vector2(0, -circle.radius * 0.6)
	add_child(feet)
	sprite = Sprite2D.new()
	sprite.name = "Sprite"
	sprite.texture = load(ART % kind)
	sprite.scale = Vector2(0.5, 0.5)
	add_child(sprite)
	health = HealthComponent.new()
	health.name = "HealthComponent"
	add_child(health)
	_speed = float(_def.get("speed", 60.0))
	_rush_left = GameConfig.WILD_GUARDIAN_RUSH_EVERY_SEC


func _ready() -> void:
	health.setup(GameState.get_creature_hp(kind, mine_floor))
	_damage = GameState.get_creature_damage(kind, mine_floor)
	_t = randf() * 6.0
	_wander_wait = randf_range(0.2, 1.5)


func get_display_name() -> String:
	return tr(String(_def.get("name", "Creature")))


func is_knocked_out() -> bool:
	return _knocked_out


## Sparks and damage numbers sit this high (Combat asks big bodies).
func get_extra_height() -> float:
	return maxf(0.0, float(_def.get("height", 30.0)) - 30.0)


func note_hit(push: Vector2, power: float) -> void:
	ko_direction = push
	ko_power = power


func apply_knockback(force: Vector2) -> void:
	_knock = force * (0.25 if kind == &"guardian" else 0.7)


func take_damage(amount: int, attacker: Node = null) -> void:
	if _knocked_out or _leaving or amount <= 0:
		return
	if attacker == null or attacker.is_in_group("player"):
		Arcade.credit(self)
	health.take_damage(amount)
	Fx.hit_flash(sprite)
	Events.sfx_cue.emit(&"creature_hurt", global_position)
	queue_redraw()
	if health.is_dead():
		_knock_out()
	elif kind == &"puff":
		_set_state(State.FLEE, 1.2)


## Leaves without a KO (dawn, dusk, the floor is left): a poof, no drops.
func vanish(quiet: bool = false) -> void:
	if _knocked_out or _leaving:
		return
	_leaving = true
	if not quiet and is_inside_tree():
		Fx.burst(get_parent(), global_position + Vector2(0, -16), &"poof", Color(0.8, 0.8, 0.9), 0.7)
	_leave()


func _leave() -> void:
	remove_from_group("wild_creature")
	remove_from_group(Combat.ANY_TIME_GROUP)
	collision_layer = 0
	collision_mask = 0
	visible = false
	set_physics_process(false)
	gone.emit(self, global_position)
	queue_free()


func _knock_out() -> void:
	if _knocked_out:
		return
	_knocked_out = true
	var pos := global_position
	var parent := get_parent()
	var parts := PackedStringArray()
	var drop: Dictionary = _def.get("drop", {})
	for id: StringName in drop:
		var range_: Array = drop[id]
		var n := randi_range(int(range_[0]), int(range_[1]))
		if WildNode.roll_override >= 0.0:
			n = int(range_[1])
		if n > 0:
			GameState.add_item(id, n)
			parts.append("+%d %s" % [n, WildNode.item_name(id)])
	var coins := GameState.get_creature_ko_reward(kind)
	GameState.add_coins(coins)
	Events.coin_burst.emit(pos + Vector2(0, -20), coins)
	if not parts.is_empty():
		Fx.float_text(parent, pos + Vector2(0, -float(_def.get("height", 30.0)) - 14.0), "  ".join(parts), Color(0.85, 1.0, 0.7))
	Fx.burst(parent, pos + Vector2(0, -16), &"poof", Color.WHITE, 1.2 if kind != &"guardian" else 3.0)
	# Mayhem launches a ragdoll copy of the sprite: emit while still visible.
	Events.enemy_knocked_out.emit(self, pos, &"creature")
	Events.creature_beaten.emit(kind, pos)
	Events.progress_made.emit(&"creature", 1)
	Medals.bump("creatures_beaten")
	beaten.emit(self)
	_leave()


# --- Brains ---------------------------------------------------------------------------

func _physics_process(delta: float) -> void:
	if _knocked_out or _leaving:
		return
	_t += delta
	_state_left -= delta
	_cooldown = maxf(0.0, _cooldown - delta)
	_move = Vector2.ZERO
	match kind:
		&"puff":
			_tick_puff(delta)
		&"beetle":
			_tick_beetle(delta)
		&"slug":
			_tick_slug(delta)
		&"stalker":
			_tick_stalker(delta)
		&"guardian":
			_tick_guardian(delta)
	_knock = _knock.lerp(Vector2.ZERO, minf(1.0, GameConfig.KNOCKBACK_DECAY * delta))
	velocity = _move + _knock
	move_and_slide()
	var kept := Vector2(clampf(global_position.x, home_rect.position.x, home_rect.end.x),
		clampf(global_position.y, home_rect.position.y, home_rect.end.y))
	if kept != global_position:
		global_position = kept
		_wander_to = Vector2.INF
	_animate()


func _set_state(next: State, seconds: float = 0.0) -> void:
	state = next
	_state_left = seconds
	sprite.modulate = Color.WHITE


func _nearest_foe(max_range: float) -> Node2D:
	var best: Node2D = null
	var best_d := max_range
	for group in FOE_GROUPS:
		for node in get_tree().get_nodes_in_group(group):
			var foe := node as Node2D
			if foe == null or not foe.visible:
				continue
			if foe.has_method("is_knocked_out") and foe.call("is_knocked_out"):
				continue
			var d := foe.global_position.distance_to(global_position)
			if d < best_d:
				best_d = d
				best = foe
	return best


func _steer(target: Vector2, speed: float) -> void:
	var point := Nav.next_point_for(self, target)
	var to := point - global_position
	if to.length() < 2.0:
		return
	_dir = to.normalized()
	_move = _dir * speed


func _wander(delta: float, speed_scale: float = 0.4) -> void:
	if _wander_wait > 0.0:
		_wander_wait -= delta
		return
	if _wander_to == Vector2.INF:
		var p := global_position + Vector2(randf_range(-130, 130), randf_range(-80, 80))
		_wander_to = Vector2(clampf(p.x, home_rect.position.x + 8.0, home_rect.end.x - 8.0),
			clampf(p.y, home_rect.position.y + 8.0, home_rect.end.y - 8.0))
		_state_left = 4.0
	if global_position.distance_to(_wander_to) < 10.0 or _state_left <= 0.0:
		_wander_to = Vector2.INF
		_wander_wait = randf_range(0.6, 2.2)
		return
	_steer(_wander_to, _speed * speed_scale)


func _tick_puff(delta: float) -> void:
	var foe := _nearest_foe(GameConfig.WILD_PUFF_FLEE_RANGE)
	if foe != null:
		var away := (global_position - foe.global_position).normalized()
		if away == Vector2.ZERO:
			away = Vector2.RIGHT
		# Near the edge of its home it slides along it instead of standing in the corner.
		var ahead := global_position + away * 40.0
		if not home_rect.has_point(ahead):
			away = away.rotated(1.2 if int(_t) % 2 == 0 else -1.2)
		_dir = away
		_move = away * _speed
		_wander_to = Vector2.INF
		return
	if state == State.FLEE and _state_left > 0.0:
		_move = _dir * _speed
		return
	state = State.WANDER
	_wander(delta)


## The beetle's attack, also the guardian's rush: WINDUP (tell) -> CHARGE -> REST.
func _tick_charge(foe: Node2D) -> bool:
	match state:
		State.WINDUP:
			if foe != null:
				_dir = (foe.global_position - global_position).normalized()
			sprite.modulate = TELL_COLOR
			if _state_left <= 0.0:
				_set_state(State.CHARGE, GameConfig.WILD_BEETLE_CHARGE_SEC)
				_charge_hit = false
				Events.sfx_cue.emit(&"creature_charge", global_position)
			return true
		State.CHARGE:
			_move = _dir * GameConfig.WILD_BEETLE_CHARGE_SPEED
			if not _charge_hit:
				var reach := GameConfig.WILD_CHARGE_HIT_RANGE + float(_def.get("radius", 10.0))
				var hit := _nearest_foe(reach)
				if hit != null and Combat.try_hit_red(hit, _damage, self, global_position, GameConfig.WILD_CREATURE_KNOCKBACK):
					_charge_hit = true
					Events.sfx_cue.emit(&"creature_bite", global_position)
			if _state_left <= 0.0:
				_set_state(State.REST, GameConfig.WILD_BEETLE_REST_SEC)
			return true
		State.REST:
			if _state_left <= 0.0:
				_set_state(State.WANDER)
			return true
	return false


func _start_charge() -> void:
	_set_state(State.WINDUP, GameConfig.WILD_BEETLE_WINDUP_SEC)
	Events.sfx_cue.emit(&"creature_tell", global_position)
	Fx.float_text(get_parent(), global_position + Vector2(0, -float(_def.get("height", 30.0)) - 8.0), "!", Color(1.0, 0.5, 0.3))


func _tick_beetle(delta: float) -> void:
	var foe := _nearest_foe(GameConfig.WILD_BEETLE_AGGRO_RANGE)
	if _tick_charge(foe):
		return
	if foe != null:
		_start_charge()
		return
	_wander(delta)


func _tick_slug(delta: float) -> void:
	_spot_check -= delta
	if _spot_check <= 0.0 or (_spot != null and (not is_instance_valid(_spot) or _spot.stage == CropSpot.Stage.EMPTY)):
		_spot_check = 1.0
		_spot = _find_crop()
		if state == State.EAT and _spot == null:
			_set_state(State.WANDER)
	if _spot == null:
		_wander(delta, 0.8)
		return
	var at := _spot.global_position
	if global_position.distance_to(at) > 18.0:
		if state == State.EAT:
			_set_state(State.WANDER)
		_steer(at, _speed)
		return
	if state != State.EAT:
		_set_state(State.EAT, GameConfig.WILD_SLUG_EAT_SEC)
		if slug_warned_day != GameState.day_number:
			slug_warned_day = GameState.day_number
			Events.show_message.emit("A slug is eating your flowers! Squash it!")
		return
	if _state_left <= 0.0:
		var eaten := _spot.trample(self)
		if _knocked_out or _leaving:
			return
		if eaten:
			Events.sfx_cue.emit(&"slug_munch", global_position)
			Fx.float_text(get_parent(), global_position + Vector2(0, -30), "MUNCH!", Color(0.75, 0.95, 0.4))
		_spot = null
		_spot_check = 0.0
		_set_state(State.WANDER)


## The nearest plant on one of your fields (slugs walk out of the meadow for these).
func _find_crop() -> CropSpot:
	var best: CropSpot = null
	var best_d := INF
	for plot in get_tree().get_nodes_in_group("red_plot"):
		if plot.has_method("is_unlocked") and not plot.is_unlocked():
			continue
		for spot: CropSpot in plot.spots:
			if spot.stage == CropSpot.Stage.EMPTY:
				continue
			var d := spot.global_position.distance_squared_to(global_position)
			if d < best_d:
				best_d = d
				best = spot
	return best


func _tick_stalker(delta: float) -> void:
	var foe := _nearest_foe(GameConfig.WILD_STALKER_RANGE)
	match state:
		State.BITE:
			sprite.modulate = TELL_COLOR
			if _state_left <= 0.0:
				var hit := _nearest_foe(GameConfig.WILD_STALKER_REACH)
				if hit != null and Combat.try_hit_red(hit, _damage, self, global_position, GameConfig.WILD_CREATURE_KNOCKBACK):
					Events.sfx_cue.emit(&"creature_bite", global_position)
				_cooldown = GameConfig.WILD_STALKER_COOLDOWN_SEC
				_set_state(State.REST, GameConfig.WILD_STALKER_COOLDOWN_SEC * 0.5)
			return
		State.REST:
			if _state_left <= 0.0:
				_set_state(State.WANDER)
			return
	if foe == null:
		_wander(delta)
		return
	var d := foe.global_position.distance_to(global_position)
	if d <= GameConfig.WILD_STALKER_REACH * 0.75 and _cooldown <= 0.0:
		_dir = (foe.global_position - global_position).normalized()
		_set_state(State.BITE, GameConfig.WILD_STALKER_WINDUP_SEC)
		Events.sfx_cue.emit(&"creature_tell", global_position)
		return
	if d > GameConfig.WILD_STALKER_REACH * 0.6:
		_steer(foe.global_position, _speed)


func _tick_guardian(delta: float) -> void:
	var foe := _nearest_foe(900.0)
	if state == State.SLAM:
		sprite.modulate = TELL_COLOR
		if _state_left <= 0.0:
			_slam()
		return
	if _tick_charge(foe):
		return
	if foe == null:
		_wander(delta)
		return
	_rush_left -= delta
	var d := foe.global_position.distance_to(global_position)
	if d <= GameConfig.WILD_GUARDIAN_SLAM_RANGE and _cooldown <= 0.0:
		_set_state(State.SLAM, GameConfig.WILD_GUARDIAN_SLAM_SEC)
		Events.sfx_cue.emit(&"creature_tell", global_position)
		Fx.ground_ring(get_parent(), global_position, GameConfig.WILD_GUARDIAN_SLAM_RADIUS, Color(0.75, 0.6, 1.0),
			GameConfig.WILD_GUARDIAN_SLAM_SEC, 8.0)
		return
	if _rush_left <= 0.0 and d > GameConfig.WILD_GUARDIAN_SLAM_RANGE:
		_rush_left = GameConfig.WILD_GUARDIAN_RUSH_EVERY_SEC
		_start_charge()
		return
	_steer(foe.global_position, _speed)


func _slam() -> void:
	var parent := get_parent()
	Events.sfx_cue.emit(&"guardian_slam", global_position)
	Fx.shake(0.5)
	Fx.burst(parent, global_position, &"dust", Color(0.8, 0.75, 0.9), 2.5)
	Fx.ground_ring(parent, global_position, GameConfig.WILD_GUARDIAN_SLAM_RADIUS, Color(1.0, 0.9, 1.0), 0.25, 14.0)
	for group in FOE_GROUPS:
		for node in get_tree().get_nodes_in_group(group):
			var foe := node as Node2D
			if foe != null and foe.global_position.distance_to(global_position) <= GameConfig.WILD_GUARDIAN_SLAM_RADIUS:
				Combat.try_hit_red(foe, _damage, self, global_position, GameConfig.WILD_CREATURE_KNOCKBACK * 1.5)
	_cooldown = GameConfig.WILD_GUARDIAN_COOLDOWN_SEC
	_set_state(State.REST, GameConfig.WILD_GUARDIAN_COOLDOWN_SEC * 0.6)


# --- Looks ----------------------------------------------------------------------------

func _animate() -> void:
	if absf(_dir.x) > 0.1 and kind == &"slug":
		sprite.flip_h = _dir.x < 0.0
	var moving := _move.length() > 4.0
	var y := 0.0
	var squash := 1.0
	match kind:
		&"puff":
			y = -6.0 - absf(sin(_t * (11.0 if moving else 5.0))) * (8.0 if moving else 3.0)
		&"slug":
			squash = 1.0 + sin(_t * (7.0 if moving else 2.0)) * 0.07
		&"guardian":
			y = -absf(sin(_t * 5.0)) * (3.0 if moving else 0.0)
		_:
			y = -absf(sin(_t * 12.0)) * (4.0 if moving else 0.0)
	var shake := 0.0
	if state == State.WINDUP or state == State.BITE or state == State.SLAM:
		shake = sin(_t * 60.0) * 1.6
		squash = 0.92
	elif state == State.EAT:
		squash = 1.0 + sin(_t * 16.0) * 0.08
	sprite.position = Vector2(shake, y)
	sprite.scale = Vector2(0.5 * (2.0 - squash), 0.5 * squash)


func _draw() -> void:
	if health == null or health.current_health >= health.max_health or health.is_dead():
		return
	var w := 36.0 if kind != &"guardian" else 90.0
	var top := -float(_def.get("height", 30.0)) - 12.0
	draw_rect(Rect2(-w / 2.0 - 1.0, top - 1.0, w + 2.0, 6.0), Color(0.08, 0.05, 0.05, 0.85))
	draw_rect(Rect2(-w / 2.0, top, w * health.get_ratio(), 4.0), Color(0.9, 0.3, 0.3))
