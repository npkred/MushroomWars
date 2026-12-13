extends Node2D
## Ground slam tell (v0.6, B3): a red disk fills up under MEGA BLUE while he
## rises; when it is full, he lands. The dashed ring shows how far the
## shockwave will reach. Freed by the boss when the slam lands.

var radius: float = 150.0
var wave_radius: float = 340.0
var duration: float = 1.0
var _t: float = 0.0


func setup(p_radius: float, p_wave_radius: float, p_sec: float) -> void:
	radius = p_radius
	wave_radius = p_wave_radius
	duration = p_sec


func _ready() -> void:
	z_as_relative = false
	z_index = -5
	MayhemFx.make_unshaded(self)


func _process(delta: float) -> void:
	_t += delta
	modulate = MayhemFx.unlit(0.9)
	queue_redraw()


func _draw() -> void:
	var k := clampf(_t / duration, 0.0, 1.0)
	var pulse := 0.5 + 0.5 * sin(_t * (14.0 + 16.0 * k))
	draw_set_transform(Vector2.ZERO, 0.0, Vector2(1.0, GameConfig.BOSS_GROUND_SQUASH))
	# Danger zone: where the shockwave will reach.
	MayhemFx.draw_dashed_ring(self, wave_radius * (0.92 + 0.08 * k), Color(1.0, 0.3, 0.2, 0.25 + 0.3 * k), 4.0, 36, _t * 0.6)
	draw_circle(Vector2.ZERO, wave_radius, Color(1.0, 0.2, 0.1, 0.05 + 0.06 * k))
	# The filling disk (full = impact).
	draw_circle(Vector2.ZERO, radius, Color(1.0, 0.15, 0.1, 0.16))
	draw_circle(Vector2.ZERO, radius * k, Color(1.0, 0.35, 0.15, 0.32 + 0.2 * k))
	draw_arc(Vector2.ZERO, radius * k, 0.0, TAU, 56, Color(1.0, 0.8, 0.45, 0.9), 4.0, true)
	draw_arc(Vector2.ZERO, radius, 0.0, TAU, 64, Color(1.0, 0.25, 0.15, 0.55 + 0.45 * pulse), 7.0, true)
	draw_arc(Vector2.ZERO, radius + 9.0, 0.0, TAU, 64, Color(1.0, 0.25, 0.15, 0.25 * pulse), 12.0, true)
