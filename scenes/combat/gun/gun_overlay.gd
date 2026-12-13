extends Node2D
## v0.7 (G1 Guns): the player's small in-world gun HUD (child "GunOverlay" of the
## Player): a reload bar under the health bar, and for keyboard aim a lock-on
## marker on the aim-assist target. Unshaded, so it stays readable at night.
## (The big ammo counter is the HUD's job: Events.ammo_changed.)

const BAR := Rect2(-24.0, -69.0, 48.0, 4.0)
const INK := Color(0.07, 0.04, 0.03, 0.9)

var _player: Node
var _t: float = 0.0
var _drawn: bool = false


func _ready() -> void:
	_player = get_parent()
	material = GunFx.UNSHADED
	z_as_relative = false
	z_index = Fx.TEXT_Z - 1


func _process(delta: float) -> void:
	_t += delta
	var show: bool = _player.is_reloading() or _player.get_assist_target() != null
	if show or _drawn:
		queue_redraw()
	_drawn = show


func _draw() -> void:
	if _player.is_reloading():
		var p: float = _player.get_reload_progress()
		draw_rect(BAR.grow(1.5), INK)
		draw_rect(Rect2(BAR.position, Vector2(BAR.size.x * p, BAR.size.y)), Color(1.0, 0.82, 0.28))
		# The bar's tip glints as it moves.
		draw_rect(Rect2(BAR.position + Vector2(BAR.size.x * p - 1.5, -0.5), Vector2(1.5, BAR.size.y + 1.0)), Color(1, 1, 0.9))
	var target: Node2D = _player.get_assist_target()
	if target:
		var c := to_local(target.global_position) + Vector2(0, -26)
		var r := 15.0 + 1.5 * sin(_t * 9.0)
		var a0 := _t * 1.6
		for i in 4:
			var a := a0 + i * PI * 0.5
			draw_arc(c, r, a - 0.42, a + 0.42, 8, INK, 4.0, true)
			draw_arc(c, r, a - 0.4, a + 0.4, 8, Color(1.0, 0.3, 0.22), 2.0, true)
		draw_circle(c, 2.2, INK)
		draw_circle(c, 1.4, Color(1.0, 0.3, 0.22))
