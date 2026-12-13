class_name MedalBadge
extends Control
## One medal badge: the pre-rendered picture (tools/make_medal_art.py), or a
## drawn stand-in if the PNG is missing. Locked = dark silhouette, with a "?"
## for secret medals. `glow` adds a slow pulsing halo behind it (new medals).

const FONT := preload("res://assets/fonts/LilitaOne-Regular.woff2")
const HALO := preload("res://assets/sprites/fx/soft_circle.png")
const LOCKED_TINT := Color(0.07, 0.06, 0.08, 0.92)

var medal: Dictionary = {}
var locked: bool = false
var glow: bool = false
## 0..1: a white flash over the badge (toast intro).
var flash: float = 0.0

var _texture: Texture2D
var _t: float = 0.0


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _ready() -> void:
	set_process(glow)


func setup(medal_data: Dictionary, is_locked: bool, with_glow: bool = false) -> void:
	medal = medal_data
	locked = is_locked
	glow = with_glow and not is_locked
	_texture = MedalCatalog.get_icon(medal) if not medal.is_empty() else null
	set_process(glow)
	queue_redraw()


func _process(delta: float) -> void:
	_t += delta
	queue_redraw()


func _draw() -> void:
	var side := minf(size.x, size.y)
	var rect := Rect2((size - Vector2(side, side)) / 2.0, Vector2(side, side))
	var tier: StringName = medal.get("tier", &"bronze")
	var tier_col := MedalCatalog.tier_color(tier)
	if glow:
		var pulse := 0.55 + 0.25 * sin(_t * 3.0)
		var halo := rect.grow(side * 0.32)
		draw_texture_rect(HALO, halo, false, Color(tier_col, pulse))
	var tint := LOCKED_TINT if locked else Color.WHITE
	if _texture:
		draw_texture_rect(_texture, rect, false, tint)
	else:
		_draw_fallback(rect, tier_col, tint)
	if locked:
		var font_size := int(side * 0.42)
		var mark := "?" if medal.get("secret", false) else ""
		if mark != "":
			var w := FONT.get_string_size(mark, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
			var pos := rect.get_center() + Vector2(-w / 2.0, font_size * 0.36)
			draw_string_outline(FONT, pos, mark, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, 8, Color(0, 0, 0, 0.9))
			draw_string(FONT, pos, mark, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, Color(0.62, 0.58, 0.66))
		else:
			_draw_lock(rect)
	if flash > 0.0 and _texture:
		draw_texture_rect(_texture, rect, false, Color(4, 4, 4, flash * 0.6))


## Small padlock over a locked (non-secret) medal.
func _draw_lock(rect: Rect2) -> void:
	var s := rect.size.x
	var c := rect.get_center() + Vector2(0, s * 0.06)
	var body := Rect2(c - Vector2(s * 0.14, s * 0.06), Vector2(s * 0.28, s * 0.22))
	var col := Color(0.55, 0.52, 0.58)
	draw_arc(c - Vector2(0, s * 0.06), s * 0.09, PI, TAU, 16, Color(0, 0, 0, 0.9), s * 0.07)
	draw_arc(c - Vector2(0, s * 0.06), s * 0.09, PI, TAU, 16, col, s * 0.04)
	draw_rect(body.grow(s * 0.025), Color(0, 0, 0, 0.9))
	draw_rect(body, col)
	draw_circle(body.get_center(), s * 0.03, Color(0.15, 0.13, 0.16))


func _draw_fallback(rect: Rect2, tier_col: Color, tint: Color) -> void:
	var c := rect.get_center()
	var r := rect.size.x * 0.4
	draw_circle(c + Vector2(2, 4), r + 3, Color(0, 0, 0, 0.3 * tint.a))
	draw_circle(c, r + 3, Color(0.07, 0.04, 0.03) * tint)
	draw_circle(c, r, tier_col * tint)
	draw_circle(c, r * 0.78, tier_col.darkened(0.45) * tint)
	draw_circle(c - Vector2(r * 0.3, r * 0.3), r * 0.25, Color(1, 1, 1, 0.25 * tint.a))
