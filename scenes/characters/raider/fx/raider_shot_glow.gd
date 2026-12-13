extends Node2D
## v0.7 (G2): the look of an enemy bullet (raider gunners, the neighbor's gun):
## a slow glowing blue orb you can see coming at night. Soft halo, white-hot
## core and a short fading trail, drawn at bullet height. A child of the Bullet
## (G1 owns the bullet's own look; this just rides along), so it moves and dies
## with it. When the bullet stops it leaves a small blue pop.

const SOFT := preload("res://assets/sprites/fx/soft_circle.png")
const TRAIL_POINTS := 7

var color: Color = Color(0.3, 0.7, 1.0)
var _trail: Array[Vector2] = []
var _t: float = 0.0
var _start: Vector2 = Vector2.ZERO
var _popped: bool = false


func _ready() -> void:
	z_index = 5
	material = MayhemFx.unshaded_material(true)
	_start = global_position


func _process(delta: float) -> void:
	_t += delta
	var bullet := get_parent()
	if not _popped and bullet != null and bool(bullet.get("_done")):
		# The bullet hit something (it frees itself at the end of this frame).
		_popped = true
		visible = false
		var world := bullet.get_parent()
		if world != null:
			MayhemFx.impact_flash(world, global_position + Vector2(0, -GameConfig.BULLET_DRAW_HEIGHT), 56.0, color, 0.18)
		return
	_trail.push_front(global_position)
	if _trail.size() > TRAIL_POINTS:
		_trail.pop_back()
	queue_redraw()


func _draw() -> void:
	var lift := Vector2(0, -GameConfig.BULLET_DRAW_HEIGHT)
	# Fade in over the first few px so it doesn't pop up inside the shooter.
	var fade := clampf(global_position.distance_to(_start) / 18.0, 0.25, 1.0)
	for i in range(_trail.size() - 1, 0, -1):
		var k := 1.0 - float(i) / TRAIL_POINTS
		var p := to_local(_trail[i]) + lift
		var s := 7.0 + 9.0 * k
		draw_texture_rect(SOFT, Rect2(p - Vector2(s, s) * 0.5, Vector2(s, s)), false, Color(color, 0.35 * k * fade))
	var pulse := 1.0 + 0.15 * sin(_t * 30.0)
	var halo := 46.0 * pulse
	draw_texture_rect(SOFT, Rect2(lift - Vector2(halo, halo) * 0.5, Vector2(halo, halo)), false, Color(color, 0.9 * fade))
	var inner := 22.0 * pulse
	draw_texture_rect(SOFT, Rect2(lift - Vector2(inner, inner) * 0.5, Vector2(inner, inner)), false, Color(color.lightened(0.3), fade))
	draw_arc(lift, 6.2, 0.0, TAU, 16, Color(color.lightened(0.2), 0.9 * fade), 1.6, true)
	draw_circle(lift, 4.2, Color(0.75, 0.92, 1.0, fade))
	draw_circle(lift, 2.4, Color(1, 1, 1, fade))
