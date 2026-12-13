extends Node2D
## v0.7 (G2): the "I'm about to shoot you" tell of enemy guns (raider gunners,
## the neighbor's gun). A glowing dotted laser from the muzzle along the line
## the bullet will fly (bullets fly at feet level and are drawn
## BULLET_DRAW_HEIGHT higher, so the laser is too), a charge glow on the muzzle
## and a shrinking reticle on the ground where it points. Cyan while it tracks
## you, red and blinking once the aim is locked: move NOW.
## Unshaded + additive so it reads at night. The owner calls aim() every frame
## while aiming and clear() when done. Draws in world space (top_level).

const SOFT := preload("res://assets/sprites/fx/soft_circle.png")
const TRACK_COLOR := Color(0.35, 0.85, 1.0)
const LOCK_COLOR := Color(1.0, 0.22, 0.16)

var _active: bool = false
var _muzzle: Vector2 = Vector2.ZERO
var _from: Vector2 = Vector2.ZERO
var _dir: Vector2 = Vector2.RIGHT
var _length: float = 100.0
var _progress: float = 0.0
var _locked: bool = false
var _t: float = 0.0


func _ready() -> void:
	top_level = true
	z_index = 6
	material = MayhemFx.unshaded_material(true)
	visible = false


## muzzle: the gun's tip (world). from: the shooter's feet (world), where the
## bullet starts. dir/length: the bullet's line. progress 0..1 of the aim.
func aim(muzzle: Vector2, from: Vector2, dir: Vector2, length: float, progress: float, locked: bool) -> void:
	_active = true
	_muzzle = muzzle
	_from = from
	_dir = dir.normalized() if dir.length() > 0.001 else Vector2.RIGHT
	_length = length
	_progress = clampf(progress, 0.0, 1.0)
	_locked = locked
	visible = true
	global_position = Vector2.ZERO
	queue_redraw()


func clear() -> void:
	if _active:
		_active = false
		visible = false


func is_aiming() -> bool:
	return _active


func _process(delta: float) -> void:
	if _active:
		_t += delta
		queue_redraw()


func _draw() -> void:
	if not _active:
		return
	var lift := Vector2(0, -GameConfig.BULLET_DRAW_HEIGHT)
	var end := _from + _dir * _length
	var start := _muzzle
	var tip := end + lift
	var blink := 1.0
	if _locked:
		blink = 0.55 + 0.45 * float(fmod(_t * 14.0, 1.0) < 0.5)
	var color := LOCK_COLOR if _locked else TRACK_COLOR
	var strength := (0.35 + 0.65 * _progress) * blink
	# Soft wide glow, then a dotted core that runs toward the target.
	draw_line(start, tip, Color(color, 0.16 * strength), 9.0, true)
	draw_line(start, tip, Color(color, 0.3 * strength), 3.5, true)
	var along := tip - start
	var total := along.length()
	if total > 1.0:
		var step := 14.0
		var phase := fmod(_t * 90.0, step)
		var d := phase
		while d < total:
			var a := start + along * (d / total)
			var b := start + along * (minf(d + 7.0, total) / total)
			draw_line(a, b, Color(color.lightened(0.5), 0.85 * strength), 1.6, true)
			d += step
	# Muzzle charge.
	var charge := 10.0 + 22.0 * _progress
	draw_texture_rect(SOFT, Rect2(start - Vector2(charge, charge) * 0.5, Vector2(charge, charge)), false, Color(color, 0.8 * strength))
	draw_circle(start, 1.5 + 2.0 * _progress, Color(1, 1, 1, 0.9 * strength))
	# Ground reticle (squashed ellipse) at the bullet's end point + a ghost on its body.
	var r := lerpf(24.0, 11.0, _progress)
	draw_set_transform(end, 0.0, Vector2(1.0, 0.5))
	draw_arc(Vector2.ZERO, r, 0.0, TAU, 32, Color(color, 0.75 * strength), 2.4, true)
	for i in 4:
		var a := float(i) * TAU / 4.0 + _t * (5.0 if _locked else 1.5)
		var dir := Vector2.from_angle(a)
		draw_line(dir * (r + 3.0), dir * (r + 9.0), Color(color, 0.9 * strength), 2.4, true)
	draw_set_transform(Vector2.ZERO)
	draw_texture_rect(SOFT, Rect2(tip - Vector2(12, 12), Vector2(24, 24)), false, Color(color, 0.45 * strength))
