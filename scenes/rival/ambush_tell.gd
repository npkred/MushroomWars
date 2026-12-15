extends Node2D
## v0.10 [RIVAL]: the tell of the neighbor's ambush in his own house. Sits on his hiding
## spot behind the table: the table rattles, two angry eyes rise over it, a big "!" pops
## up and dust falls, for RIVAL_AMBUSH_TELL_SEC. Then he pounces (NeighborSchemes frees
## this node and puts the table back).

const EYE := Color(1.0, 0.95, 0.6)
const ANGRY := Color(1.0, 0.3, 0.2)

var duration: float = 0.9
var _t: float = 0.0
var _table: Node2D = null
var _table_home: Vector2 = Vector2.ZERO
var _dust_t: float = 0.0
var _mark: Label = null


func setup(seconds: float, table_sprite: Node2D) -> void:
	duration = maxf(0.1, seconds)
	_table = table_sprite
	if _table != null:
		_table_home = _table.position


func _ready() -> void:
	z_as_relative = false
	z_index = 45  # above the room's night shade (40)
	MayhemFx.make_unshaded(self)
	_mark = Label.new()
	_mark.text = "!"
	_mark.add_theme_font_override("font", UiKit.TITLE_FONT)
	_mark.add_theme_font_size_override("font_size", 120)
	_mark.add_theme_color_override("font_color", Color(1.0, 0.85, 0.3))
	_mark.add_theme_color_override("font_outline_color", Color(0.3, 0.05, 0.02))
	_mark.add_theme_constant_override("outline_size", 22)
	_mark.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_mark.size = Vector2(120, 150)
	_mark.pivot_offset = Vector2(60, 150)
	_mark.position = Vector2(-60, -150 - 96)
	_mark.scale = Vector2.ZERO
	_mark.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_mark)
	var tween := _mark.create_tween()
	tween.tween_property(_mark, "scale", Vector2(0.62, 0.62), 0.16).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tween.tween_property(_mark, "scale", Vector2(0.5, 0.5), 0.1)
	Fx.shake(0.15)


func _exit_tree() -> void:
	if is_instance_valid(_table):
		_table.position = _table_home
		_table.rotation = 0.0


func _process(delta: float) -> void:
	_t += delta
	var k := clampf(_t / duration, 0.0, 1.0)
	if is_instance_valid(_table):
		var amp := 1.5 + 3.5 * k
		_table.position = _table_home + Vector2(sin(_t * 61.0) * amp, absf(sin(_t * 47.0)) * -amp)
		_table.rotation = sin(_t * 53.0) * 0.012 * (1.0 + 2.0 * k)
	_dust_t -= delta
	if _dust_t <= 0.0:
		_dust_t = 0.16
		Fx.burst(get_parent(), global_position + Vector2(randf_range(-60.0, 60.0), 30.0), &"dust", Color(0.9, 0.85, 0.8), 0.4)
	queue_redraw()


func _draw() -> void:
	var k := clampf(_t / duration, 0.0, 1.0)
	# The eyes rise from behind the table top.
	var rise := lerpf(-34.0, -62.0, ease(k, 0.4))
	var glow := 0.55 + 0.45 * sin(_t * 18.0)
	for side: float in [-1.0, 1.0]:
		var c := Vector2(side * 11.0, rise)
		draw_circle(c, 13.0, Color(ANGRY, 0.16 + 0.2 * glow * k))
		draw_circle(c, 6.5, EYE)
		draw_circle(c + Vector2(side * -1.5, 1.0), 3.0, Color(0.1, 0.05, 0.05))
		# Angry brow.
		draw_line(c + Vector2(side * 9.0, -11.0), c + Vector2(side * -7.0, -5.0), Color(0.12, 0.08, 0.2), 4.0)
