extends StaticBody2D
## v0.7 F1: a supply crate. It floats down under a parachute (not hittable yet),
## lands on its node position (bottom-centre = the ground), then E or ANY hit
## (by day too: it is an any-time target) opens it. FunDirector.open_crate()
## rolls and pays the loot. Unopened crates vanish at dawn (vanish()).

enum State { WAITING, FALLING, LANDED, OPENED }

const TEX_CRATE := preload("res://assets/sprites/fun/hd/crate.png")
const TEX_OPEN := preload("res://assets/sprites/fun/hd/crate_open.png")
const TEX_LID := preload("res://assets/sprites/fun/hd/crate_lid.png")
const TEX_SHADOW := preload("res://assets/sprites/fun/hd/crate_shadow.png")
const TEX_CHUTE := preload("res://assets/sprites/fun/hd/parachute.png")
const INTERACT_PROXY := preload("res://scenes/fun/common/interact_proxy.gd")
## The parachute's hook sits this many world px above the crate's top.
const CHUTE_Y := -44.0

var director: Node = null
## Seconds before it appears (the plane is still on its way).
var delay: float = 0.0
var fall_sec: float = GameConfig.SUPPLY_DROP_FALL_SEC
var height: float = GameConfig.SUPPLY_DROP_HEIGHT
var state: State = State.WAITING
## What it gave (after opening).
var loot: StringName = &""

var sprite: Sprite2D
var chute: Sprite2D
var shadow: Sprite2D
var _holder: Node2D
var _shape: CollisionShape2D
var _proxy: Area2D
var _t: float = 0.0
var _twinkle: float = 0.0


func _ready() -> void:
	collision_layer = 0
	collision_mask = 0
	add_to_group("supply_crate")
	shadow = Sprite2D.new()
	shadow.texture = TEX_SHADOW
	shadow.scale = Vector2(0.5, 0.5)
	shadow.z_as_relative = false
	shadow.z_index = -3
	shadow.modulate.a = 0.0
	add_child(shadow)
	_holder = Node2D.new()
	add_child(_holder)
	chute = Sprite2D.new()
	BuildingArt.place(chute, TEX_CHUTE)
	chute.position = Vector2(0, CHUTE_Y)
	_holder.add_child(chute)
	sprite = Sprite2D.new()
	BuildingArt.place(sprite, TEX_CRATE)
	sprite.set_meta(&"base_scale", sprite.scale)
	_holder.add_child(sprite)
	_shape = CollisionShape2D.new()
	var rect := RectangleShape2D.new()
	rect.size = Vector2(40, 16)
	_shape.shape = rect
	_shape.position = Vector2(0, -6)
	_shape.disabled = true
	add_child(_shape)
	_proxy = INTERACT_PROXY.make(self, 34.0, Vector2(0, -10), -1)
	add_child(_proxy)
	_proxy.disable()
	visible = false
	z_as_relative = false
	z_index = 6
	_place(0.0)


func _process(delta: float) -> void:
	match state:
		State.WAITING:
			delay -= delta
			if delay <= 0.0:
				state = State.FALLING
				visible = true
		State.FALLING:
			_t += delta
			_place(clampf(_t / maxf(fall_sec, 0.01), 0.0, 1.0))
			queue_redraw()
			if _t >= fall_sec:
				_land()
		State.LANDED:
			# A little twinkle now and then: "open me!"
			_twinkle -= delta
			if _twinkle <= 0.0:
				_twinkle = 1.3
				Fx.burst(get_parent(), global_position + Vector2(randf_range(-14.0, 14.0), -44.0), &"sparkle", Color(1.0, 0.9, 0.5), 0.35)


func _place(k: float) -> void:
	var sway := sin(_t * 1.8) * 12.0 * (1.0 - k)
	_holder.position = Vector2(sway, -height * (1.0 - k))
	chute.rotation = sin(_t * 1.8 + 0.7) * 0.16 * (1.0 - k * 0.5)
	sprite.rotation = -chute.rotation * 0.25
	shadow.scale = Vector2(0.5, 0.5) * lerpf(0.35, 1.0, k)
	shadow.modulate.a = lerpf(0.15, 0.9, k)


## A pulsing "drop zone" ring on the ground while it falls.
func _draw() -> void:
	if state != State.FALLING:
		return
	var pulse := 0.5 + 0.5 * sin(_t * 7.0)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2(1.0, 0.38))
	draw_arc(Vector2.ZERO, 30.0 + pulse * 6.0, 0.0, TAU, 40, Color(1.0, 0.86, 0.3, 0.35 + 0.3 * pulse), 3.0, true)
	draw_arc(Vector2.ZERO, 12.0, 0.0, TAU, 24, Color(1.0, 0.86, 0.3, 0.3), 2.0, true)


## Skips the fall (tests, screenshots).
func land_now() -> void:
	if state == State.WAITING or state == State.FALLING:
		visible = true
		_t = fall_sec
		_land()


func _land() -> void:
	state = State.LANDED
	z_index = 0
	z_as_relative = true
	_place(1.0)
	sprite.rotation = 0.0
	queue_redraw()
	collision_layer = 4  # the enemy layer: melee swings, arrows and bullets find it
	_shape.disabled = false
	add_to_group(Combat.ANY_TIME_GROUP)
	_proxy.enable()
	Fx.pop(sprite, 0.25)
	Fx.burst(get_parent(), global_position, &"dust", Color.WHITE, 1.4)
	Fx.shake(0.12)
	Events.sfx_cue.emit(&"crate_land", global_position)
	# The parachute collapses beside the crate and fades.
	var side := 1.0 if randf() < 0.5 else -1.0
	var tween := chute.create_tween().set_parallel(true)
	tween.tween_property(chute, "rotation", 1.25 * side, 0.55).set_ease(Tween.EASE_IN)
	tween.tween_property(chute, "position", Vector2(36.0 * side, -6.0), 0.55).set_ease(Tween.EASE_IN)
	tween.tween_property(chute, "scale", Vector2(0.6, 0.22), 0.55)
	tween.tween_property(chute, "modulate:a", 0.0, 0.5).set_delay(0.6)
	tween.chain().tween_callback(chute.queue_free)


func is_landed() -> bool:
	return state == State.LANDED


# --- Opening ---------------------------------------------------------------------------

func interact(player: Node) -> void:
	open(player)


func get_interact_prompt() -> String:
	return "[E] Open the supply crate" if state == State.LANDED else ""


func set_highlighted(on: bool) -> void:
	if sprite:
		sprite.self_modulate = Color(1.2, 1.18, 1.0) if on else Color.WHITE


## Any hit opens it (Combat: it's an any-time target).
func take_damage(_amount: int, attacker: Node = null) -> void:
	open(attacker)


## Opens it: the lid flies off, the loot pays out. Returns the loot kind.
func open(_by: Node = null) -> StringName:
	if state != State.LANDED:
		return &""
	state = State.OPENED
	collision_layer = 0
	_shape.set_deferred("disabled", true)
	remove_from_group(Combat.ANY_TIME_GROUP)
	remove_from_group("supply_crate")
	_proxy.disable()
	BuildingArt.place(sprite, TEX_OPEN)
	sprite.self_modulate = Color.WHITE
	Fx.pop(sprite, 0.3)
	_fling_lid()
	var parent := get_parent()
	Fx.burst(parent, global_position + Vector2(0, -36), &"confetti", Color.WHITE, 0.9)
	Fx.burst(parent, global_position + Vector2(0, -30), &"sparkle", Color(1.0, 0.9, 0.5), 1.2)
	Fx.shake(0.18)
	Events.sfx_cue.emit(&"crate_open", global_position)
	if is_instance_valid(director):
		loot = director.open_crate(global_position)
	else:
		loot = &"coins"
		Events.progress_made.emit(&"crate", 1)
		Events.fun_event_ended.emit(&"supply_drop", true)
	_fade_out(1.6)
	return loot


func _fling_lid() -> void:
	var lid := Sprite2D.new()
	lid.texture = TEX_LID
	lid.scale = Vector2(0.5, 0.5)
	lid.position = Vector2(0, -50)
	lid.z_index = 1
	add_child(lid)
	var side := 1.0 if randf() < 0.5 else -1.0
	var tween := lid.create_tween().set_parallel(true)
	tween.tween_property(lid, "position:x", 46.0 * side, 0.7)
	tween.tween_property(lid, "position:y", -96.0, 0.28).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_QUAD)
	tween.tween_property(lid, "position:y", -6.0, 0.42).set_delay(0.28).set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_QUAD)
	tween.tween_property(lid, "rotation", 3.4 * side, 0.7)
	tween.tween_property(lid, "modulate:a", 0.0, 0.3).set_delay(0.9)


## Unopened at dawn: it's gone (poof).
func vanish() -> void:
	if state == State.OPENED:
		return
	var was_landed := state == State.LANDED
	state = State.OPENED
	collision_layer = 0
	remove_from_group(Combat.ANY_TIME_GROUP)
	remove_from_group("supply_crate")
	if _proxy:
		_proxy.disable()
	if is_inside_tree() and visible:
		Fx.burst(get_parent(), global_position + Vector2(0, -20), &"poof")
	if was_landed or visible:
		Events.fun_event_ended.emit(&"supply_drop", false)
	_fade_out(0.0)


func _fade_out(wait: float) -> void:
	if wait > 0.0:
		await Fx.node_timer(self, wait)
	if not is_inside_tree():
		return
	var tween := create_tween()
	tween.tween_property(self, "modulate:a", 0.0, 0.4)
	tween.tween_callback(queue_free)
