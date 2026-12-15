extends Node2D
## v0.10 [RIVAL]: the tell before the neighbor bursts into the room you are in. Sits on
## the room's exit door (NeighborSchemes adds it to the room): a door slab slams shut in
## the doorway and jolts with every knock (BANG!, dust, a small shake), red light leaks in
## around it and grows, the knocks come faster toward the end. Freed by NeighborSchemes
## when he bursts in (or gives up).

## The doorway in the room art, relative to the exit door (room px).
const DOORWAY := Rect2(-66.0, -27.0, 132.0, 39.0)
const WOOD := Color(0.42, 0.27, 0.16)
const WOOD_DARK := Color(0.26, 0.16, 0.1)
const GLOW := Color(1.0, 0.3, 0.2)

var duration: float = 1.6
var knocks: int = 0
var _t: float = 0.0
var _next: float = 0.0
var _kick: float = 0.0
var _side: float = 1.0


func setup(seconds: float) -> void:
	duration = maxf(0.1, seconds)


func _ready() -> void:
	z_as_relative = false
	z_index = 45  # above the room's night shade (40): the tell must read in the dark
	MayhemFx.make_unshaded(self)


func _process(delta: float) -> void:
	_t += delta
	_kick = maxf(0.0, _kick - delta * 5.5)
	_next -= delta
	if _next <= 0.0:
		_next = lerpf(0.44, 0.2, clampf(_t / duration, 0.0, 1.0))
		_knock()
	queue_redraw()


func _knock() -> void:
	knocks += 1
	_kick = 1.0
	_side = -_side
	var room := get_parent()
	var at := global_position + Vector2(randf_range(-34.0, 34.0), -8.0)
	Fx.float_text(room, at + Vector2(0, 34), "BANG!", Color(1.0, 0.62, 0.4))
	Fx.burst(room, at, &"dust", Color(0.9, 0.8, 0.7), 0.5)
	Fx.shake(0.14)
	Events.sfx_cue.emit(&"rival_door_knock", global_position)


func _draw() -> void:
	var k := clampf(_t / duration, 0.0, 1.0)
	var pulse := 0.5 + 0.5 * sin(_t * (10.0 + 14.0 * k))
	# Red light around the door: grows as he loses patience.
	var glow := DOORWAY.grow(5.0 + 7.0 * k + 3.0 * _kick)
	draw_rect(glow, Color(GLOW, 0.2 + 0.3 * k + 0.2 * _kick * pulse))
	# The slab, jolted inward by each knock.
	var jolt := Vector2(_side * 3.5 * _kick, -4.0 * _kick)
	draw_set_transform(jolt, _side * 0.03 * _kick)
	draw_rect(DOORWAY, WOOD)
	var plank := DOORWAY.size.x / 4.0
	for i in range(1, 4):
		var x := DOORWAY.position.x + plank * i
		draw_line(Vector2(x, DOORWAY.position.y), Vector2(x, DOORWAY.end.y), WOOD_DARK, 2.0)
	draw_rect(Rect2(DOORWAY.position + Vector2(0, 8), Vector2(DOORWAY.size.x, 5)), WOOD_DARK)
	draw_rect(DOORWAY, WOOD_DARK, false, 3.0)
	# Cracks of light between the planks, brighter with every knock.
	var light := Color(1.0, 0.55, 0.35, 0.25 + 0.5 * k + 0.25 * _kick)
	for i in range(1, 4):
		var x := DOORWAY.position.x + plank * i
		draw_line(Vector2(x, DOORWAY.position.y + 15.0), Vector2(x, DOORWAY.end.y - 3.0), light, 1.5 + 2.0 * k)
	draw_set_transform(Vector2.ZERO, 0.0)
	draw_rect(DOORWAY.grow(2.0), Color(GLOW, 0.4 + 0.5 * pulse * k), false, 3.0 + 2.0 * k)
