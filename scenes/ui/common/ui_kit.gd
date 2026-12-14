class_name UiKit
extends RefCounted
## v0.7 shared look for the big menus (shop, build, town, settings) and the new
## HUD widgets: icons (tools/make_ui_art.py), accent colours, text drawing
## helpers, cost pills, stat-bar drawing and panel styles. Built on MetaStyle
## (fonts, palette, chunky buttons) so menus match the v0.6 meta screens.

const TITLE_FONT := preload("res://assets/fonts/LilitaOne-Regular.woff2")
const BODY_FONT := preload("res://assets/fonts/Fredoka-SemiBold.woff2")

const COIN := preload("res://assets/sprites/ui/hd/coin.png")
const WOOD := preload("res://assets/sprites/ui/hd/wood.png")
const LOCK := preload("res://assets/sprites/ui/hd/lock.png")
const VILLAGER := preload("res://assets/sprites/ui/hd/villager.png")
const TOWN := preload("res://assets/sprites/ui/hd/town.png")
const SWORDS := preload("res://assets/sprites/ui/hd/swords.png")
const AMMO := preload("res://assets/sprites/ui/hd/ammo.png")
const GEAR := preload("res://assets/sprites/ui/hd/gear.png")
const FLOWER := preload("res://assets/sprites/ui/icons/flower.png")
const HEART := preload("res://assets/sprites/ui/icons/heart.png")
const STAR := preload("res://assets/sprites/ui/icons/star.png")
const SOFT := preload("res://assets/sprites/fx/soft_circle.png")
const TWINKLE := preload("res://assets/sprites/fx/twinkle.png")
const TAB_ICONS := {
	&"guns": preload("res://assets/sprites/ui/hd/tab_guns.png"),
	&"melee": preload("res://assets/sprites/ui/hd/tab_melee.png"),
	&"hero": preload("res://assets/sprites/ui/hd/tab_hero.png"),
	&"farm": preload("res://assets/sprites/ui/hd/tab_farm.png"),
	&"town": preload("res://assets/sprites/ui/hd/tab_town.png"),
}

const INK := Color(0.07, 0.04, 0.03)
const CREAM := Color(1, 0.96, 0.86)
const GOLD := Color(1, 0.82, 0.3)
const PANEL_BG := Color(0.13, 0.095, 0.075, 0.98)
const CARD_BG := Color(0.21, 0.15, 0.12)
const DENY := Color(1, 0.36, 0.3)
const OK := Color(0.5, 1, 0.42)

## Accent colour per shop tab / build category.
const ACCENTS := {
	&"guns": Color(1.0, 0.52, 0.2),
	&"melee": Color(0.72, 0.78, 0.95),
	&"hero": Color(0.95, 0.32, 0.36),
	&"farm": Color(0.45, 0.85, 0.35),
	&"town": Color(1.0, 0.78, 0.25),
	&"work": Color(0.85, 0.6, 0.32),
	&"home": Color(0.95, 0.45, 0.5),
	&"economy": Color(1.0, 0.8, 0.25),
	&"defense": Color(0.45, 0.65, 1.0),
	&"fun": Color(0.8, 0.5, 1.0),
}

## Build-menu category headers.
const CATEGORY_NAMES := {
	&"work": "WORKSHOPS", &"home": "HOMES", &"economy": "ECONOMY", &"defense": "DEFENSES", &"fun": "FUN",
}
const CATEGORY_ORDER: Array[StringName] = [&"defense", &"work", &"home", &"economy", &"fun"]


static func accent(key: StringName) -> Color:
	return ACCENTS.get(key, GOLD)


## Text with an ink outline. `pos` = baseline left; with width > 0 the text is
## aligned inside [pos.x, pos.x + width].
static func text(ci: CanvasItem, font: Font, pos: Vector2, s: String, font_size: int, color: Color,
		outline: int = 0, align: HorizontalAlignment = HORIZONTAL_ALIGNMENT_LEFT, width: float = -1.0) -> void:
	s = String(TranslationServer.translate(s))
	if outline > 0:
		ci.draw_string_outline(font, pos, s, align, width, font_size, outline, INK)
	ci.draw_string(font, pos, s, align, width, font_size, color)


## Biggest font size <= font_size at which `s` fits in max_width.
static func fit_size(font: Font, s: String, font_size: int, max_width: float, min_size: int = 12) -> int:
	s = String(TranslationServer.translate(s))
	var fs := font_size
	while fs > min_size and font.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x > max_width:
		fs -= 1
	return fs


static func box(bg: Color, radius: int = 16, border: Color = INK, border_width: int = 0) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.set_corner_radius_all(radius)
	sb.border_color = border
	sb.set_border_width_all(border_width)
	sb.anti_aliasing = true
	return sb


## A chunky 3D pill/button face: thick bottom edge (pressed = flatter).
static func draw_button_face(ci: CanvasItem, r: Rect2, color: Color, pressed: bool = false, radius: int = 16) -> Rect2:
	var sb := box(color, radius, color.darkened(0.72), 4)
	sb.border_width_bottom = 5 if pressed else 10
	var face := r
	if pressed:
		face.position.y += 4
		face.size.y -= 4
	ci.draw_style_box(sb, face)
	var gloss := box(Color(1, 1, 1, 0.16), int(radius * 0.6))
	ci.draw_style_box(gloss, Rect2(face.position + Vector2(8, 5), Vector2(face.size.x - 16, (face.size.y - 10) * 0.38)))
	return Rect2(face.position, Vector2(face.size.x, face.size.y - (5 if pressed else 10)))


## Coin (+ wood) price centred in `r`. Unaffordable amounts are red.
## Returns the drawn width.
static func draw_cost(ci: CanvasItem, r: Rect2, cost: Vector2i, font_size: int = 30,
		ok_coins: bool = true, ok_wood: bool = true, color: Color = CREAM) -> float:
	var icon := float(font_size) * 1.15
	var gap := 6.0
	var parts: Array = []
	if cost.x > 0 or cost.y <= 0:
		parts.append([COIN, str(cost.x), ok_coins])
	if cost.y > 0:
		parts.append([WOOD, str(cost.y), ok_wood])
	var total := 0.0
	for p in parts:
		total += icon + gap + TITLE_FONT.get_string_size(p[1], HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
	total += 18.0 * (parts.size() - 1)
	var x := r.position.x + (r.size.x - total) / 2.0
	var cy := r.position.y + r.size.y / 2.0
	for p in parts:
		ci.draw_texture_rect(p[0], Rect2(Vector2(x, cy - icon / 2.0), Vector2(icon, icon)), false)
		x += icon + gap
		var c: Color = color if p[2] else DENY
		text(ci, TITLE_FONT, Vector2(x, cy + font_size * 0.36), p[1], font_size, c, maxi(5, font_size / 5))
		x += TITLE_FONT.get_string_size(p[1], HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x + 18.0
	return total


## A segmented stat bar: value 0..1 filled in `color`, next (> value) previewed
## as a pulsing green segment (upgrade preview). `pulse` 0..1.
static func draw_bar(ci: CanvasItem, r: Rect2, value: float, color: Color, next: float = -1.0, pulse: float = 0.0, segments: int = 10) -> void:
	ci.draw_style_box(box(Color(0.06, 0.04, 0.03, 0.9), int(r.size.y / 2.0), INK, 2), r)
	var inner := r.grow(-3.0)
	var v := clampf(value, 0.0, 1.0)
	if next > v:
		var n := clampf(next, 0.0, 1.0)
		var nr := Rect2(inner.position, Vector2(inner.size.x * n, inner.size.y))
		ci.draw_style_box(box(OK.lerp(Color.WHITE, 0.3 * pulse) * Color(1, 1, 1, 0.55 + 0.45 * pulse), int(inner.size.y / 2.0)), nr)
	if v > 0.0:
		var fr := Rect2(inner.position, Vector2(maxf(inner.size.y, inner.size.x * v), inner.size.y))
		ci.draw_style_box(box(color, int(inner.size.y / 2.0)), fr)
		ci.draw_style_box(box(Color(1, 1, 1, 0.28), int(inner.size.y / 4.0)),
				Rect2(fr.position + Vector2(3, 1), Vector2(fr.size.x - 6, fr.size.y * 0.38)))
	for i in range(1, segments):
		var x := inner.position.x + inner.size.x * i / float(segments)
		ci.draw_line(Vector2(x, inner.position.y + 1), Vector2(x, inner.end.y - 1), Color(0, 0, 0, 0.35), 2.0)


## Level pips: `level` filled of `maximum`, the next one pulses (if `show_next`).
static func draw_pips(ci: CanvasItem, center: Vector2, level: int, maximum: int, radius: float = 9.0,
		color: Color = GOLD, pulse: float = 0.0, show_next: bool = true) -> void:
	var gap := radius * 2.7
	var x0 := center.x - gap * (maximum - 1) / 2.0
	for i in maximum:
		var p := Vector2(x0 + gap * i, center.y)
		ci.draw_circle(p, radius + 3.0, INK)
		if i < level:
			ci.draw_circle(p, radius, color)
			ci.draw_circle(p + Vector2(-radius * 0.3, -radius * 0.3), radius * 0.35, Color(1, 1, 1, 0.55))
		elif i == level and show_next:
			ci.draw_circle(p, radius, Color(0.2, 0.15, 0.12))
			ci.draw_arc(p, radius - 1.0, 0.0, TAU, 20, OK * Color(1, 1, 1, 0.5 + 0.5 * pulse), 3.0, true)
		else:
			ci.draw_circle(p, radius, Color(0.2, 0.15, 0.12))


## A rounded pill with text, centred on `center`. Returns its rect.
static func draw_pill(ci: CanvasItem, center: Vector2, s: String, font_size: int, bg: Color, fg: Color = INK,
		pad: Vector2 = Vector2(16, 6)) -> Rect2:
	s = String(TranslationServer.translate(s))
	var w := TITLE_FONT.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x + pad.x * 2.0
	var h := font_size + pad.y * 2.0
	var r := Rect2(center - Vector2(w, h) / 2.0, Vector2(w, h))
	ci.draw_style_box(box(bg, int(h / 2.0), INK, 3), r)
	text(ci, TITLE_FONT, Vector2(r.position.x, center.y + font_size * 0.36), s, font_size, fg, 0, HORIZONTAL_ALIGNMENT_CENTER, w)
	return r


## Slanted ribbon across a rect corner/edge (OWNED, MAXED, LOCKED...).
## `base` = the canvas offset the caller draws with (restored afterwards).
static func draw_ribbon(ci: CanvasItem, center: Vector2, s: String, color: Color, font_size: int = 22, tilt: float = -0.12,
		width: float = 0.0, base: Vector2 = Vector2.ZERO) -> void:
	var w := maxf(width, TITLE_FONT.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x + 40.0)
	var h := font_size + 16.0
	ci.draw_set_transform(base + center, tilt, Vector2.ONE)
	var r := Rect2(Vector2(-w / 2.0, -h / 2.0), Vector2(w, h))
	ci.draw_rect(r.grow(3.0), INK)
	ci.draw_rect(r, color)
	ci.draw_rect(Rect2(r.position, Vector2(w, h * 0.35)), Color(1, 1, 1, 0.18))
	text(ci, TITLE_FONT, Vector2(-w / 2.0, font_size * 0.36), s, font_size, Color.WHITE, 6, HORIZONTAL_ALIGNMENT_CENTER, w)
	ci.draw_set_transform(base, 0.0, Vector2.ONE)


## Rotating sunburst rays inside `r` (clipped to it), alpha per ray.
static func draw_rays(ci: CanvasItem, center: Vector2, r: Rect2, angle: float, color: Color, rays: int = 12) -> void:
	var reach := r.size.length()
	for i in rays:
		var a0 := angle + TAU * i / rays
		var a1 := a0 + TAU / rays * 0.5
		var p0 := _clip_ray(center, Vector2.from_angle(a0), r, reach)
		var p1 := _clip_ray(center, Vector2.from_angle(a1), r, reach)
		ci.draw_colored_polygon(PackedVector2Array([center, p0, p1]), color)


static func _clip_ray(o: Vector2, d: Vector2, r: Rect2, reach: float) -> Vector2:
	var t := reach
	if absf(d.x) > 0.0001:
		t = minf(t, ((r.end.x if d.x > 0 else r.position.x) - o.x) / d.x)
	if absf(d.y) > 0.0001:
		t = minf(t, ((r.end.y if d.y > 0 else r.position.y) - o.y) / d.y)
	return o + d * maxf(t, 0.0)


## Texture rect that fits `tex` inside `area` (keeps aspect, no upscale past max_scale).
static func fit_rect(tex: Texture2D, area: Rect2, max_scale: float = 2.0) -> Rect2:
	if tex == null:
		return Rect2(area.get_center(), Vector2.ZERO)
	var ts := tex.get_size()
	var k := minf(minf(area.size.x / ts.x, area.size.y / ts.y), max_scale)
	var sz := ts * k
	return Rect2(area.get_center() - sz / 2.0, sz)


## 1,234 / "1.2k" style short numbers for tight spots.
static func short_number(v: int) -> String:
	if absi(v) >= 10000:
		return "%.1fk" % (v / 1000.0)
	return MetaStyle.thousands(v)


## Panel style for the big menus: dark wood with a coloured rim.
static func menu_panel(rim: Color) -> StyleBoxFlat:
	var sb := MetaStyle.panel_box(rim.darkened(0.25), PANEL_BG, 30, 6)
	sb.content_margin_left = 34
	sb.content_margin_right = 34
	sb.content_margin_top = 22
	sb.content_margin_bottom = 22
	sb.shadow_size = 30
	sb.shadow_color = Color(0, 0, 0, 0.55)
	return sb


## A sub panel (inside a menu): slightly lighter, thin ink border.
static func sub_panel(tint: Color = Color(0.2, 0.15, 0.12, 0.95), radius: int = 20) -> StyleBoxFlat:
	var sb := box(tint, radius, INK, 4)
	sb.content_margin_left = 18
	sb.content_margin_right = 18
	sb.content_margin_top = 12
	sb.content_margin_bottom = 12
	return sb


## Emits a v0.7 UI sound cue (S1 maps it in audio.gd).
static func cue(kind: StringName) -> void:
	Events.sfx_cue.emit(kind, Vector2.ZERO)


## Control version of a price: coin (+ wood) icons with amounts (red = can't afford).
static func cost_box(cost: Vector2i, font_size: int = 34, ok_coins: bool = true, ok_wood: bool = true) -> HBoxContainer:
	var hb := HBoxContainer.new()
	hb.add_theme_constant_override("separation", 8)
	hb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var parts: Array = [[COIN, cost.x, ok_coins]]
	if cost.y > 0:
		parts.append([WOOD, cost.y, ok_wood])
	for i in parts.size():
		var p: Array = parts[i]
		if i > 0:
			var gap := Control.new()
			gap.custom_minimum_size = Vector2(14, 0)
			hb.add_child(gap)
		var icon := TextureRect.new()
		icon.texture = p[0]
		icon.custom_minimum_size = Vector2(font_size * 1.2, font_size * 1.2)
		icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		hb.add_child(icon)
		var l := MetaStyle.label(MetaStyle.thousands(int(p[1])), font_size, CREAM if p[2] else DENY, true, maxi(6, font_size / 5))
		l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		hb.add_child(l)
	return hb


## A Control that draws level pips (big, for menus). Set meta "level"/"max" and queue_redraw().
static func pips_control(radius: float = 15.0) -> Control:
	var c := Control.new()
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	c.custom_minimum_size = Vector2(0, radius * 2.0 + 10.0)
	c.set_meta(&"level", 0)
	c.set_meta(&"max", 1)
	c.draw.connect(func() -> void:
		var lv: int = c.get_meta(&"level")
		var mx: int = c.get_meta(&"max")
		var pulse := 0.5 + 0.5 * sin(Time.get_ticks_msec() / 160.0)
		var gap := radius * 2.7
		draw_pips(c, Vector2(radius + 6.0 + gap * (mx - 1) / 2.0, c.size.y / 2.0), lv, mx, radius, GOLD, pulse, lv < mx))
	return c
