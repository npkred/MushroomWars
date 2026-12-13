class_name NameTag
extends Node2D
## v0.9 [VS]: a little "P1" / "P2" pill over a character's head in a 2-player game.
## A child of the character (so it moves, hides and y-sorts with it). Drawn at 2x
## font size and scale 0.5 (crisp under the 2x camera), unshaded, and it divides out
## the night CanvasModulate (like NightGlow) so it stays readable at night.
## Hides while its character is knocked out.

const FONT := preload("res://assets/fonts/LilitaOne-Regular.woff2")
const FONT_SIZE := 30
const INK := Color(0.07, 0.04, 0.03)

var text: String = "P2"
var color: Color = Color.WHITE
## Height of the pill's bottom above the feet (world px).
var height: float = 84.0

static var _unshaded: CanvasItemMaterial = null


static func make(p_text: String, p_color: Color, p_height: float = 84.0) -> NameTag:
	var tag := NameTag.new()
	tag.name = "NameTag"
	tag.text = p_text
	tag.color = p_color
	tag.height = p_height
	return tag


func _ready() -> void:
	if _unshaded == null:
		_unshaded = CanvasItemMaterial.new()
		_unshaded.light_mode = CanvasItemMaterial.LIGHT_MODE_UNSHADED
	material = _unshaded
	z_as_relative = false
	z_index = 60
	scale = Vector2(0.5, 0.5)
	position = Vector2(0, -height)
	queue_redraw()


func _exit_tree() -> void:
	# No static resources left alive at exit (ObjectDB leak warnings).
	_unshaded = null


func _process(_delta: float) -> void:
	var body := get_parent()
	var down: bool = body != null and body.has_method(&"is_knocked_out") and body.call(&"is_knocked_out")
	visible = not down
	if not visible:
		return
	var tint := NightGlow.canvas_tint(self)
	modulate = Color(1.0 / maxf(tint.r, 0.2), 1.0 / maxf(tint.g, 0.2), 1.0 / maxf(tint.b, 0.2), 1.0)


func set_text(p_text: String, p_color: Color) -> void:
	text = p_text
	color = p_color
	queue_redraw()


func _draw() -> void:
	var size := FONT.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, FONT_SIZE)
	var box := Rect2(Vector2(-size.x * 0.5 - 12.0, -size.y - 6.0), Vector2(size.x + 24.0, size.y + 8.0))
	var bg := StyleBoxFlat.new()
	bg.bg_color = color
	bg.border_color = INK
	bg.set_border_width_all(4)
	bg.set_corner_radius_all(14)
	draw_style_box(bg, box)
	# A little pointer under the pill.
	draw_colored_polygon(PackedVector2Array([Vector2(-9, box.end.y - 1), Vector2(9, box.end.y - 1), Vector2(0, box.end.y + 10)]), INK)
	draw_colored_polygon(PackedVector2Array([Vector2(-5, box.end.y - 3), Vector2(5, box.end.y - 3), Vector2(0, box.end.y + 4)]), color)
	draw_string(FONT, Vector2(-size.x * 0.5, -8.0), text, HORIZONTAL_ALIGNMENT_LEFT, -1, FONT_SIZE, INK)
