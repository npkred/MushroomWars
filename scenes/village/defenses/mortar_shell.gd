class_name MortarShell
extends Node2D
## v0.7 [V2 DEFENSES]: a Puffball Mortar shell. Flies a high arc from the muzzle
## to a ground point (drawn above everything, with a smoke trail), while a red
## target marker on the ground fills up until it lands. Whistles
## (Events.sfx_cue &"mortar_whistle") just before impact, then blows up with
## DefenseBase.explode() (splash damage + knockback, night only).

const SHELL_TEX := preload("res://assets/sprites/defenses/hd/mortar_shell.png")
## The whistle starts this long before impact (s).
const WHISTLE_LEAD := 0.55
const MARKER_COLOR := Color(1.0, 0.3, 0.2)
const TRAIL_POINTS := 12
## The shell is drawn a bit larger than 2x art (readable in the air).
const SHELL_SCALE := 0.7

var attacker: Node2D = null
var damage: int = 20
var radius: float = 70.0
var knockback: float = 500.0
var flight: float = 1.1

var _from_ground: Vector2
var _height0: float = 60.0
var _target: Vector2
var _apex: float = 200.0
var _t: float = 0.0
var _whistled: bool = false
var _marker: Node2D = null
var _trail: Array[Vector2] = []
var _spin: float = 0.0


## Launches a shell from `muzzle` (world px; `muzzle_height` px above its ground
## point) to the ground point `target`.
static func launch(parent: Node, p_attacker: Node2D, muzzle: Vector2, muzzle_height: float, target: Vector2, opts: Dictionary) -> MortarShell:
	var shell := MortarShell.new()
	shell.attacker = p_attacker
	shell.damage = int(opts.get("damage", 20))
	shell.radius = float(opts.get("radius", 70.0))
	shell.knockback = float(opts.get("knockback", 500.0))
	shell.flight = maxf(0.2, float(opts.get("flight", 1.1)))
	shell._from_ground = muzzle + Vector2(0, muzzle_height)
	shell._height0 = muzzle_height
	shell._target = target
	shell._apex = 170.0 + shell._from_ground.distance_to(target) * 0.35
	shell.z_as_relative = false
	shell.z_index = Fx.FX_Z - 4
	# Readable at night: unshaded, with a little night put back (MayhemFx.unlit).
	shell.material = MayhemFx.unshaded_material(false)
	parent.add_child(shell)
	shell.global_position = muzzle
	shell._spin = randf_range(-3.0, 3.0)
	return shell


func _ready() -> void:
	_marker = Node2D.new()
	_marker.name = "MortarMarker"
	_marker.z_as_relative = false
	_marker.z_index = -2
	_marker.material = MayhemFx.unshaded_material(false)
	_marker.draw.connect(_draw_marker)
	var parent := get_parent()
	_marker.position = _target - (parent as Node2D).global_position if parent is Node2D else _target
	parent.add_child.call_deferred(_marker)
	_trail.append(global_position)


func _exit_tree() -> void:
	if is_instance_valid(_marker):
		_marker.queue_free()


## 0..1 of the flight.
func progress() -> float:
	return clampf(_t / flight, 0.0, 1.0)


func _ground_point(u: float) -> Vector2:
	return _from_ground.lerp(_target, u)


func _height(u: float) -> float:
	return lerpf(_height0, 0.0, u) + 4.0 * _apex * u * (1.0 - u)


func _physics_process(delta: float) -> void:
	_t += delta
	var u := progress()
	global_position = _ground_point(u) - Vector2(0, _height(u))
	_trail.append(global_position)
	if _trail.size() > TRAIL_POINTS:
		_trail.pop_front()
	if not _whistled and flight - _t <= WHISTLE_LEAD:
		_whistled = true
		Events.sfx_cue.emit(&"mortar_whistle", _target)
	queue_redraw()
	if is_instance_valid(_marker):
		_marker.modulate = MayhemFx.unlit(0.9)
		_marker.queue_redraw()
	if u >= 1.0:
		_land()


func _land() -> void:
	set_physics_process(false)
	var parent := get_parent()
	DefenseBase.explode(parent, _target, radius, damage, knockback, attacker if is_instance_valid(attacker) else null, Color(1.0, 0.62, 0.3))
	# A puffball bursts: warm spores and embers.
	Fx.burst(parent, _target + Vector2(0, -24), &"spores", Color(1.0, 0.82, 0.6), 0.55)
	Fx.burst(parent, _target + Vector2(0, -20), &"embers", Color.WHITE, 1.0)
	queue_free()


func _draw() -> void:
	# Smoke trail (local coordinates).
	var night := MayhemFx.unlit(0.6)
	var n := _trail.size()
	for i in range(1, n):
		var a := float(i) / n
		draw_line(_trail[i - 1] - global_position, _trail[i] - global_position, Color(0.9, 0.88, 0.84, 0.5 * a) * night, 2.0 + 6.0 * a, true)
	var u := progress()
	var step := 0.02
	var ahead := _ground_point(minf(1.0, u + step)) - Vector2(0, _height(minf(1.0, u + step)))
	var behind := _ground_point(maxf(0.0, u - step)) - Vector2(0, _height(maxf(0.0, u - step)))
	var angle := (ahead - behind).angle() + PI * 0.5 + sin(_t * 9.0) * 0.08 * _spin
	draw_set_transform(Vector2.ZERO, angle, Vector2(SHELL_SCALE, SHELL_SCALE))
	draw_texture(SHELL_TEX, -SHELL_TEX.get_size() * 0.5, night)
	# The burning fuse.
	var fuse := Vector2(0, -SHELL_TEX.get_height() * 0.5 + 4.0)
	var flick := 0.8 + 0.2 * sin(_t * 40.0)
	draw_circle(fuse, 9.0 * flick, Color(1.0, 0.55, 0.15, 0.45))
	draw_circle(fuse, 4.5 * flick, Color(1.0, 0.92, 0.6, 1.0))
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


## The target marker on the ground: a dashed ring the size of the blast, filling up.
func _draw_marker() -> void:
	var u := progress()
	var squash := GameConfig.DEFENSE_GROUND_SQUASH
	var pulse := 0.75 + 0.25 * sin(_t * 18.0)
	_marker.draw_set_transform(Vector2.ZERO, 0.0, Vector2(1.0, squash))
	_marker.draw_circle(Vector2.ZERO, radius * u, Color(MARKER_COLOR, 0.16 + 0.12 * u))
	MayhemFx.draw_dashed_ring(_marker, radius, Color(MARKER_COLOR, 0.75 * pulse), 3.0, 22, _t * 1.5)
	_marker.draw_circle(Vector2.ZERO, 5.0, Color(MARKER_COLOR, 0.9))
	# The shell's own shadow, sharper as it comes down.
	var shadow_at := (_ground_point(u) - _target)
	shadow_at.y /= squash
	_marker.draw_circle(shadow_at, lerpf(4.0, 9.0, u), Color(0, 0, 0, 0.12 + 0.3 * u))
	_marker.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
