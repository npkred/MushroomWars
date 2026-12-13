class_name ArtStage
extends Control
## A little illustrated "stage" for one big picture (the Town Hall, a building):
## warm sky with slow rays, a grassy mound with a shadow, the art bobbing on
## it, a star level badge, an optional HP bar and a WRECKED overlay.
## celebrate() makes it jump (level up!).

var art: Texture2D:
	set(value):
		art = value
		queue_redraw()
var level: int = 0
var accent: Color = UiKit.GOLD
## 0..1, < 0 = no HP bar.
var hp_ratio: float = -1.0
var hp_text: String = ""
var wrecked: bool = false
## Max upscale of the art.
var art_scale: float = 1.0

var _t: float = 0.0
var _jump: float = 0.0


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	clip_contents = true


func celebrate() -> void:
	_jump = 1.0


func _process(delta: float) -> void:
	_t += delta
	_jump = maxf(0.0, _jump - delta * 1.6)
	queue_redraw()


func _draw() -> void:
	var s := size
	var r := Rect2(Vector2.ZERO, s)
	var sky_top := Color(0.36, 0.62, 0.92) if not wrecked else Color(0.25, 0.2, 0.24)
	var sky_bot := Color(1.0, 0.82, 0.55) if not wrecked else Color(0.5, 0.3, 0.25)
	var pts := PackedVector2Array([Vector2.ZERO, Vector2(s.x, 0), s, Vector2(0, s.y)])
	draw_polygon(pts, PackedColorArray([sky_top, sky_top, sky_bot, sky_bot]))
	UiKit.draw_rays(self, Vector2(s.x / 2.0, s.y * 0.62), r, _t * 0.12, Color(1, 1, 0.85, 0.09 + 0.12 * _jump), 16)
	# Ground mound.
	var ground_y := s.y * 0.8
	draw_set_transform(Vector2(s.x / 2.0, ground_y + s.y * 0.2), 0.0, Vector2(1.0, 0.36))
	draw_circle(Vector2.ZERO, s.x * 0.62, Color(0.3, 0.55, 0.22) if not wrecked else Color(0.3, 0.28, 0.2))
	draw_circle(Vector2(0, -12), s.x * 0.58, Color(0.42, 0.7, 0.3) if not wrecked else Color(0.38, 0.34, 0.25))
	draw_set_transform(Vector2(s.x / 2.0, ground_y), 0.0, Vector2(1.0, 0.25))
	draw_circle(Vector2.ZERO, s.x * 0.26, Color(0, 0, 0, 0.3))
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	if art:
		var area := Rect2(Vector2(s.x * 0.12, s.y * 0.06), Vector2(s.x * 0.76, ground_y - s.y * 0.06 + 6.0))
		var ar := UiKit.fit_rect(art, area, art_scale)
		var hop := -absf(sin(_jump * PI * 3.0)) * 60.0 * _jump
		var squash := 1.0 + 0.08 * sin(_t * 2.2) * 0.3
		var feet := Vector2(s.x / 2.0, ground_y + 6.0 + hop)
		draw_set_transform(feet, sin(_jump * 20.0) * 0.06 * _jump, Vector2(1.0 / squash, squash))
		var mod := Color(0.5, 0.42, 0.4) if wrecked else Color.WHITE
		draw_texture_rect(art, Rect2(Vector2(-ar.size.x / 2.0, -ar.size.y), ar.size), false, mod)
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	# Round the corners: paint the panel colour outside a 22 px arc, then the frame on top.
	for corner in 4:
		var c := Vector2(22.0 if corner in [0, 3] else s.x - 22.0, 22.0 if corner < 2 else s.y - 22.0)
		var tip := Vector2(0.0 if corner in [0, 3] else s.x, 0.0 if corner < 2 else s.y)
		var start: float = [PI, PI * 1.5, 0.0, PI * 0.5][corner]
		var mask := PackedVector2Array([tip])
		for i in 9:
			mask.append(c + Vector2.from_angle(start + PI * 0.5 * i / 8.0) * 22.0)
		draw_colored_polygon(mask, Color(UiKit.PANEL_BG, 1.0))
	# Frame.
	var frame := UiKit.box(Color(0, 0, 0, 0), 22, UiKit.INK, 6)
	frame.draw_center = false
	draw_style_box(frame, r)
	# Level badge (star).
	if level > 0:
		var c := Vector2(66, 66)
		var pop := 1.0 + 0.35 * _jump
		draw_set_transform(c, sin(_t * 1.5) * 0.08, Vector2(pop, pop))
		var star := PackedVector2Array()
		for i in 20:
			var rad := 52.0 if i % 2 == 0 else 38.0
			var a := -PI / 2.0 + TAU * i / 20.0
			star.append(Vector2.from_angle(a) * rad)
		draw_colored_polygon(star, UiKit.INK)
		var inner := PackedVector2Array()
		for p in star:
			inner.append(p * 0.86)
		draw_colored_polygon(inner, accent)
		draw_circle(Vector2.ZERO, 30.0, accent.lightened(0.25))
		UiKit.text(self, UiKit.TITLE_FONT, Vector2(-40, -10), "LV", 18, UiKit.INK, 0, HORIZONTAL_ALIGNMENT_CENTER, 80)
		UiKit.text(self, UiKit.TITLE_FONT, Vector2(-40, 22), str(level), 38, Color.WHITE, 8, HORIZONTAL_ALIGNMENT_CENTER, 80)
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	if hp_ratio >= 0.0:
		var bar := Rect2(Vector2(30, s.y - 62), Vector2(s.x - 60, 30))
		draw_style_box(UiKit.box(Color(0, 0, 0, 0.55), 15, UiKit.INK, 3), bar.grow(2))
		var fill := Rect2(bar.position + Vector2(3, 3), Vector2((bar.size.x - 6) * clampf(hp_ratio, 0.0, 1.0), bar.size.y - 6))
		var col := Color(0.4, 0.9, 0.35).lerp(Color(1, 0.3, 0.25), 1.0 - clampf(hp_ratio, 0.0, 1.0))
		if fill.size.x > 2.0:
			draw_style_box(UiKit.box(col, 12), fill)
		UiKit.text(self, UiKit.TITLE_FONT, Vector2(bar.position.x, bar.position.y + 23), hp_text, 22, Color.WHITE, 6, HORIZONTAL_ALIGNMENT_CENTER, bar.size.x)
	if wrecked:
		UiKit.draw_ribbon(self, Vector2(s.x / 2.0, s.y * 0.42), "WRECKED!", Color(0.8, 0.18, 0.15), 34, -0.12, s.x * 0.8)
