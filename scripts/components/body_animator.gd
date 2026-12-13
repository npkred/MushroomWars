class_name BodyAnimator
extends Node2D
## Makes a character feel alive: a soft shadow under its feet, a waddle and
## bounce while walking, slow breathing while standing still.
##
## Add as a child of a CharacterBody2D (it reads the body's velocity) and point
## `target` at the sprite. Only touches the sprite's position.y and rotation,
## so Fx.pop (scale) and hit flashes (self_modulate) still work on top.
## Set `suspended` to take over the sprite yourself (the player's dodge roll).

@export var target: Node2D
## Ellipse radius (x, y) of the shadow, in pixels.
@export var shadow_size: Vector2 = Vector2(22, 7)
@export var bob_height: float = 4.0
## Max lean (radians) while walking.
@export var waddle: float = 0.1
## Steps per second at full speed.
@export var step_rate: float = 2.2

const SHADOW_COLOR := Color(0, 0, 0, 0.26)

var suspended: bool = false
var _t: float = 0.0
var _idle_t: float = 0.0
var _base_y: float = 0.0
var _lift: float = 0.0


func _ready() -> void:
	z_index = -1
	_idle_t = randf() * TAU
	if target:
		_base_y = target.position.y


func _process(delta: float) -> void:
	var body := get_parent() as CharacterBody2D
	var speed := body.velocity.length() if body else 0.0
	var moving := speed > 12.0
	if suspended or target == null:
		return
	if moving:
		_t += delta * TAU * step_rate * clampf(speed / 200.0, 0.6, 1.6)
		_lift = absf(sin(_t)) * bob_height
		target.position.y = _base_y - _lift
		target.rotation = sin(_t) * waddle
	else:
		_idle_t += delta * 2.4
		_lift = lerpf(_lift, 0.0, minf(1.0, delta * 12.0))
		target.position.y = lerpf(target.position.y, _base_y - (sin(_idle_t) * 0.5 + 0.5) * 1.2, minf(1.0, delta * 12.0))
		target.rotation = lerp_angle(target.rotation, 0.0, minf(1.0, delta * 12.0))
	queue_redraw()


func _draw() -> void:
	if not get_parent().visible:
		return
	# The shadow shrinks a little while the body is in the air.
	var k := 1.0 - _lift / maxf(bob_height, 0.01) * 0.18
	draw_set_transform(Vector2.ZERO, 0.0, Vector2(1.0, shadow_size.y / shadow_size.x) * k)
	draw_circle(Vector2.ZERO, shadow_size.x, SHADOW_COLOR)
