class_name BouncyButton
extends Button
## A chunky arcade button: wobbles and grows on hover/focus, squashes when
## pressed, optional idle "breathing" (for the big PLAY button) and a glossy
## highlight across its top half. Scale/rotation only, so containers don't care.

@export var breathe: bool = false
@export var hover_scale: float = 1.07
@export var gloss: bool = true
## Optional second line under the text (e.g. "Day 4 - 230 coins").
@export var subtitle: String = "":
	set(value):
		subtitle = value
		queue_redraw()

const SUB_FONT := preload("res://assets/fonts/Fredoka-SemiBold.woff2")

var _hover: bool = false
var _t: float = 0.0
var _wobble: float = 0.0
var _squash: float = 0.0


func _ready() -> void:
	mouse_entered.connect(_set_hover.bind(true))
	mouse_exited.connect(_set_hover.bind(false))
	focus_entered.connect(_set_hover.bind(true))
	focus_exited.connect(_set_hover.bind(false))
	button_down.connect(func() -> void: _squash = 1.0)
	resized.connect(func() -> void: pivot_offset = size / 2.0)
	pivot_offset = size / 2.0
	_t = randf() * 3.0


func _set_hover(on: bool) -> void:
	if on and not _hover and not disabled:
		_wobble = 1.0
	_hover = on and not disabled


func _process(delta: float) -> void:
	_t += delta
	_wobble = maxf(0.0, _wobble - delta * 2.2)
	_squash = maxf(0.0, _squash - delta * 5.0)
	var target := hover_scale if _hover else 1.0
	if breathe and not disabled:
		target += 0.025 * sin(_t * 3.4)
	var s := lerpf(scale.x, target, minf(1.0, delta * 14.0))
	var squash := _squash * 0.12
	scale = Vector2(s * (1.0 + squash), s * (1.0 - squash))
	rotation = sin(_t * 22.0) * 0.06 * _wobble + (sin(_t * 2.6) * 0.012 if _hover else 0.0)


func _draw() -> void:
	if gloss:
		var r := Rect2(Vector2(10, 6), Vector2(size.x - 20, size.y * 0.34))
		var sb := StyleBoxFlat.new()
		sb.bg_color = Color(1, 1, 1, 0.16 if not disabled else 0.05)
		sb.set_corner_radius_all(int(minf(12.0, r.size.y * 0.5)))
		draw_style_box(sb, r)
	if subtitle != "":
		var fs := 22
		var sub := tr(subtitle)
		var w := SUB_FONT.get_string_size(sub, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
		var pos := Vector2((size.x - w) / 2.0, size.y - 22)
		draw_string_outline(SUB_FONT, pos, sub, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, 6, Color(0, 0, 0, 0.6))
		draw_string(SUB_FONT, pos, sub, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(1, 1, 0.9, 0.95))
