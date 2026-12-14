class_name ItemCard
extends Button
## A big illustrated shop / build card, all drawn by hand: dark card with an
## accent rim, an art "well" (glow, rays, the item art, its floor shadow), a
## tag pill, name, description, stat bars or level pips, info chips and a
## chunky price footer. Ribbons (OWNED / EQUIPPED / MAXED) and a lock badge
## show the state. The whole card is the button: click / Enter / Space.
##
## Feed it set_spec({...}) (keys below); juice with bounce(), deny(), stamp().
## spec keys (all optional but title):
##   title, desc, tag, accent (Color), art (Texture2D), art_scale (max upscale),
##   art_frame (int: AtlasTexture frame of a sheet, else -1)
##   stats: [{label, value (0..1), next (0..1, -1 none), text}]
##   pips: Vector2i(level, max)        info: [[Texture2D, "text"], ...]
##   state: &"buy" &"equip" &"equipped" &"locked" &"maxed" &"upgrade" &"build" &"owned" &"busy"
##   price: Vector2i(coins, wood), ok_coins, ok_wood (bools)
##   button: footer text (non-price states), lock: lock ribbon text,
##   ribbon: corner ribbon text, ribbon_color, badge: small corner text ("1")

signal hovered(card: ItemCard)

const TITLE_FONT := UiKit.TITLE_FONT
const BODY_FONT := UiKit.BODY_FONT
const RADIUS := 22
const PAD := 12.0

## Height of the art well (px). Set before the first draw.
var art_height: float = 196.0
var spec: Dictionary = {}

var _t: float = 0.0
var _hover: bool = false
var _hover_amt: float = 0.0
var _bounce: float = 0.0
var _shake: float = 0.0
var _flash: float = 0.0
var _stamp_text: String = ""
var _stamp_color: Color = Color.WHITE
var _stamp_t: float = -1.0
var _press: bool = false


func _init() -> void:
	focus_mode = Control.FOCUS_ALL
	mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	for style in ["normal", "hover", "pressed", "disabled", "focus", "hover_pressed"]:
		add_theme_stylebox_override(style, StyleBoxEmpty.new())


func _ready() -> void:
	mouse_entered.connect(_set_hover.bind(true))
	mouse_exited.connect(_set_hover.bind(false))
	focus_entered.connect(_set_hover.bind(true))
	focus_exited.connect(_set_hover.bind(false))
	button_down.connect(func() -> void: _press = true)
	button_up.connect(func() -> void: _press = false)
	resized.connect(func() -> void: pivot_offset = size / 2.0)
	pivot_offset = size / 2.0
	_t = randf() * 4.0


func set_spec(new_spec: Dictionary) -> void:
	spec = new_spec
	tooltip_text = ""
	queue_redraw()


func get_state() -> StringName:
	return spec.get("state", &"buy")


func is_hovered_card() -> bool:
	return _hover


## Punchy scale bounce + white flash (bought / upgraded).
func bounce(strength: float = 1.0) -> void:
	_bounce = strength
	_flash = 1.0


## "No!" wiggle + red flash (can't afford / locked).
func deny() -> void:
	_shake = 1.0
	_flash = -1.0


## A rubber stamp slams onto the art ("SOLD!", "EQUIPPED!", "LV 3!").
func stamp(s: String, color: Color = UiKit.OK) -> void:
	_stamp_text = s
	_stamp_color = color
	_stamp_t = 0.0
	Audio.play(&"stamp", -2.0)


## Centre of the price footer in canvas coords (coins fly there).
func get_footer_center() -> Vector2:
	return get_global_rect().position + Vector2(size.x / 2.0, size.y - 40.0) * get_global_transform().get_scale()


func get_art_center() -> Vector2:
	return get_global_rect().position + Vector2(size.x / 2.0, PAD + art_height / 2.0) * get_global_transform().get_scale()


func _set_hover(on: bool) -> void:
	if on and not _hover:
		hovered.emit(self)
	_hover = on
	if not on:
		_press = false


func _process(delta: float) -> void:
	_t += delta
	_hover_amt = move_toward(_hover_amt, 1.0 if _hover else 0.0, delta * 7.0)
	_bounce = maxf(0.0, _bounce - delta * 2.4)
	_shake = maxf(0.0, _shake - delta * 2.8)
	_flash = move_toward(_flash, 0.0, delta * 3.0)
	if _stamp_t >= 0.0:
		_stamp_t += delta
		if _stamp_t > 1.6:
			_stamp_t = -1.0
	var wobble := sin(_bounce * 18.0) * _bounce * 0.12
	var s := 1.0 + 0.035 * _hover_amt + wobble
	scale = Vector2(s, s)
	queue_redraw()


func _draw() -> void:
	var w := size.x
	var h := size.y
	var accent: Color = spec.get("accent", UiKit.GOLD)
	var state: StringName = get_state()
	var locked := state == &"locked"
	var lift := 8.0 * _hover_amt
	var sx := sin(_t * 60.0) * 9.0 * _shake

	# Floor shadow stays put while the card lifts.
	draw_style_box(UiKit.box(Color(0, 0, 0, 0.32 + 0.1 * _hover_amt), RADIUS), Rect2(Vector2(6, 10), size))
	draw_set_transform(Vector2(sx, -lift), 0.0, Vector2.ONE)

	# Body + glow.
	var body := UiKit.box(UiKit.CARD_BG.lerp(accent, 0.06), RADIUS, UiKit.INK, 5)
	if _hover_amt > 0.0:
		body.shadow_color = Color(UiKit.GOLD, 0.55 * _hover_amt)
		body.shadow_size = int(16 * _hover_amt)
	draw_style_box(body, Rect2(Vector2.ZERO, size))
	var rim := UiKit.box(Color(0, 0, 0, 0), RADIUS - 5, accent.darkened(0.25).lerp(UiKit.GOLD, _hover_amt), 3)
	rim.draw_center = false
	if state == &"equipped":
		rim.border_color = UiKit.GOLD
		rim.set_border_width_all(4)
	draw_style_box(rim, Rect2(Vector2(5, 5), size - Vector2(10, 10)))

	# Art well.
	var well := Rect2(Vector2(PAD, PAD), Vector2(w - PAD * 2.0, art_height))
	var well_col := accent.darkened(0.62) if not locked else Color(0.12, 0.11, 0.13)
	draw_style_box(UiKit.box(well_col, RADIUS - 8), well)
	var glow_c := well.get_center() + Vector2(0, 6)
	if not locked:
		var ray_a := 0.05 + 0.07 * _hover_amt + (0.05 if state == &"equipped" else 0.0)
		UiKit.draw_rays(self, glow_c, well.grow(-3), _t * 0.25, Color(accent.lightened(0.4), ray_a), 14)
		var gs := well.size.x * 1.25
		draw_texture_rect(UiKit.SOFT, Rect2(glow_c - Vector2(gs, gs * 0.8) / 2.0, Vector2(gs, gs * 0.8)), false, Color(accent.lightened(0.2), 0.5))
	# Floor ellipse under the item.
	var floor_c := Vector2(w / 2.0, well.end.y - 26.0)
	draw_set_transform(Vector2(sx, -lift) + floor_c, 0.0, Vector2(1.0, 0.22))
	draw_circle(Vector2.ZERO, well.size.x * 0.33, Color(0, 0, 0, 0.32))
	draw_set_transform(Vector2(sx, -lift), 0.0, Vector2.ONE)

	var art: Texture2D = spec.get("art")
	if art:
		var area := Rect2(well.position + Vector2(16, 18), well.size - Vector2(32, 44))
		var r := UiKit.fit_rect(art, area, float(spec.get("art_scale", 2.0)))
		var bob := sin(_t * 2.6) * 4.0 * (0.4 + _hover_amt)
		var grow := 1.0 + 0.06 * _hover_amt
		var c := r.get_center() + Vector2(0, bob - 4.0 * _hover_amt)
		r = Rect2(c - r.size * grow / 2.0, r.size * grow)
		var tilt := sin(_t * 1.9) * 0.04 * _hover_amt
		draw_set_transform(Vector2(sx, -lift) + c, tilt, Vector2.ONE)
		var mod := Color(0.22, 0.2, 0.26) if locked else Color.WHITE
		draw_texture_rect(art, Rect2(r.position - c, r.size), false, mod)
		draw_set_transform(Vector2(sx, -lift), 0.0, Vector2.ONE)
	if locked:
		var ls := 92.0 + 6.0 * sin(_t * 3.0)
		var lc := well.get_center() + Vector2(0, -8)
		draw_set_transform(Vector2(sx, -lift) + lc, sin(_t * 2.2) * 0.12, Vector2.ONE)
		draw_texture_rect(UiKit.LOCK, Rect2(Vector2(-ls, -ls) / 2.0, Vector2(ls, ls)), false)
		draw_set_transform(Vector2(sx, -lift), 0.0, Vector2.ONE)
		var lock_text: String = spec.get("lock", "LOCKED")
		UiKit.draw_ribbon(self, Vector2(w / 2.0, well.end.y - 22.0), lock_text, Color(0.75, 0.2, 0.18), 20, -0.05, well.size.x + 14.0, Vector2(sx, -lift))

	# Tag pill on the top edge.
	var tag: String = spec.get("tag", "")
	if tag != "":
		UiKit.draw_pill(self, Vector2(w / 2.0, 2.0), tag, 16, accent.lightened(0.15), UiKit.INK, Vector2(14, 5))
	var badge: String = spec.get("badge", "")
	if badge != "":
		draw_circle(Vector2(PAD + 16, PAD + 16), 18, UiKit.INK)
		draw_circle(Vector2(PAD + 16, PAD + 16), 14.5, Color(0.95, 0.92, 0.85))
		UiKit.text(self, TITLE_FONT, Vector2(PAD - 2, PAD + 24), badge, 22, UiKit.INK, 0, HORIZONTAL_ALIGNMENT_CENTER, 36)

	# Name + description.
	var y := well.end.y + 40.0
	var title: String = spec.get("title", "")
	var tfs := UiKit.fit_size(TITLE_FONT, title, 30, w - PAD * 2.0 - 8.0)
	UiKit.text(self, TITLE_FONT, Vector2(PAD, y), title, tfs, Color.WHITE if not locked else Color(0.75, 0.72, 0.7), 8, HORIZONTAL_ALIGNMENT_CENTER, w - PAD * 2.0)
	y += 8.0
	var desc: String = tr(spec.get("desc", ""))
	var desc_lines: int = spec.get("desc_lines", 3)
	if desc != "":
		var dfs := 17
		draw_multiline_string(BODY_FONT, Vector2(PAD + 6, y + dfs), desc, HORIZONTAL_ALIGNMENT_CENTER, w - PAD * 2.0 - 12.0,
				dfs, desc_lines, Color(UiKit.CREAM, 0.82 if not locked else 0.55))
		y += BODY_FONT.get_height(dfs) * desc_lines + 6.0

	var pulse := 0.5 + 0.5 * sin(_t * 5.0)
	# Level pips.
	if spec.has("pips"):
		var pv: Vector2i = spec.pips
		y += 14.0
		UiKit.draw_pips(self, Vector2(w / 2.0, y), pv.x, pv.y, 9.0, UiKit.GOLD, pulse, state != &"maxed" and not locked)
		y += 22.0
	# Stat bars.
	var stats: Array = spec.get("stats", [])
	for st: Dictionary in stats:
		var row_h := 26.0
		var label_w := 66.0
		var text_w := 74.0
		var stat_label: String = st.get("label", "")
		var lfs := UiKit.fit_size(TITLE_FONT, stat_label, 16, label_w - 4.0, 10)   # long words in other languages
		UiKit.text(self, TITLE_FONT, Vector2(PAD + 6, y + 18), stat_label, lfs, Color(UiKit.CREAM, 0.9), 4)
		var val_s: String = st.get("text", "")
		var tw := text_w if val_s != "" else 0.0
		var bar := Rect2(Vector2(PAD + 6 + label_w, y + 4), Vector2(w - PAD * 2.0 - 12 - label_w - tw, 16))
		UiKit.draw_bar(self, bar, st.get("value", 0.0), accent.lightened(0.1) if not locked else Color(0.45, 0.42, 0.4), st.get("next", -1.0), pulse)
		if val_s != "":
			var vfs := UiKit.fit_size(TITLE_FONT, val_s, 18, text_w - 6)
			UiKit.text(self, TITLE_FONT, Vector2(w - PAD - 6 - text_w, y + 19), val_s, vfs, Color.WHITE, 5, HORIZONTAL_ALIGNMENT_RIGHT, text_w)
		y += row_h
	# "now -> next" comparison (upgrades).
	var compare: Array = spec.get("compare", [])
	if compare.size() == 2:
		y += 4.0
		var a: String = compare[0]
		var b: String = compare[1]
		var cfs := 21
		var aw := TITLE_FONT.get_string_size(a, HORIZONTAL_ALIGNMENT_LEFT, -1, cfs).x
		var bw := TITLE_FONT.get_string_size(b, HORIZONTAL_ALIGNMENT_LEFT, -1, cfs).x
		var total := aw + bw + 44.0
		var x0 := (w - total) / 2.0
		UiKit.text(self, TITLE_FONT, Vector2(x0, y + 20), a, cfs, Color(UiKit.CREAM, 0.85), 5)
		var ax := x0 + aw + 14.0 + 3.0 * sin(_t * 6.0)
		draw_colored_polygon(PackedVector2Array([Vector2(ax, y + 6), Vector2(ax + 14, y + 13), Vector2(ax, y + 20)]), UiKit.GOLD)
		UiKit.text(self, TITLE_FONT, Vector2(x0 + aw + 44.0, y + 20), b, cfs, UiKit.OK, 5)
		y += 28.0
	# Trait pills (AUTO, PIERCE...).
	var traits: Array = spec.get("traits", [])
	if not traits.is_empty():
		y += 10.0
		var tfs2 := 15
		var widths: Array[float] = []
		var total_w := 0.0
		for tr: Array in traits:
			var tw2 := TITLE_FONT.get_string_size(str(tr[0]), HORIZONTAL_ALIGNMENT_LEFT, -1, tfs2).x + 20.0
			widths.append(tw2)
			total_w += tw2 + 6.0
		var tx := (w - total_w + 6.0) / 2.0
		for i in traits.size():
			var tcol: Color = traits[i][1] if not locked else Color(0.4, 0.38, 0.38)
			UiKit.draw_pill(self, Vector2(tx + widths[i] / 2.0, y + 12.0), str(traits[i][0]), tfs2, tcol, UiKit.INK, Vector2(10, 4))
			tx += widths[i] + 6.0
		y += 26.0
	# Info chips (build cards: HP, housing...).
	var info: Array = spec.get("info", [])
	if not info.is_empty():
		y += 6.0
		var chip_w := (w - PAD * 2.0 - 8.0 * (info.size() - 1)) / info.size()
		for i in info.size():
			var chip := Rect2(Vector2(PAD + i * (chip_w + 8.0), y), Vector2(chip_w, 34))
			draw_style_box(UiKit.box(Color(0, 0, 0, 0.3), 12), chip)
			var icon: Texture2D = info[i][0]
			if icon:
				draw_texture_rect(icon, Rect2(chip.position + Vector2(6, 3), Vector2(28, 28)), false)
			UiKit.text(self, TITLE_FONT, Vector2(chip.position.x + 36, chip.position.y + 25), str(info[i][1]),
					UiKit.fit_size(TITLE_FONT, str(info[i][1]), 19, chip_w - 42), UiKit.CREAM, 4)

	# Footer button.
	var foot := Rect2(Vector2(PAD, h - 70.0), Vector2(w - PAD * 2.0, 60.0))
	_draw_footer(foot, state, accent)

	# Corner ribbon.
	var ribbon: String = spec.get("ribbon", "")
	if ribbon != "":
		UiKit.draw_ribbon(self, Vector2(w - 70.0, PAD + 30.0), ribbon, spec.get("ribbon_color", UiKit.OK.darkened(0.25)), 18, 0.12, 0.0, Vector2(sx, -lift))

	# Flash overlay (white = bought, red = denied).
	if absf(_flash) > 0.01:
		var fc := Color(1, 1, 1, 0.45 * _flash) if _flash > 0.0 else Color(1, 0.15, 0.1, 0.35 * -_flash)
		draw_style_box(UiKit.box(fc, RADIUS), Rect2(Vector2.ZERO, size))
	# Stamp.
	if _stamp_t >= 0.0 and _stamp_text != "":
		var k := clampf(_stamp_t / 0.16, 0.0, 1.0)
		var sc := lerpf(2.6, 1.0, ease(k, 0.4))
		var fade := clampf((1.6 - _stamp_t) / 0.35, 0.0, 1.0)
		var sc_c := well.get_center()
		draw_set_transform(Vector2(sx, -lift) + sc_c, -0.22, Vector2(sc, sc))
		var fs := UiKit.fit_size(TITLE_FONT, _stamp_text, 46, w - 70.0)
		var tw := TITLE_FONT.get_string_size(_stamp_text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
		var sr := Rect2(Vector2(-tw / 2.0 - 18, -fs * 0.75), Vector2(tw + 36, fs * 1.35))
		var sb := UiKit.box(Color(0, 0, 0, 0), 12, Color(_stamp_color, 0.95 * fade), 6)
		sb.draw_center = false
		draw_style_box(sb, sr)
		UiKit.text(self, TITLE_FONT, Vector2(-tw / 2.0, fs * 0.33), _stamp_text, fs, Color(_stamp_color, fade), 0)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


func _draw_footer(foot: Rect2, state: StringName, accent: Color) -> void:
	var price: Vector2i = spec.get("price", Vector2i.ZERO)
	var ok_c: bool = spec.get("ok_coins", true)
	var ok_w: bool = spec.get("ok_wood", true)
	var label: String = spec.get("button", "")
	var color := MetaStyle.GREEN
	var show_price := false
	match state:
		&"buy", &"build", &"upgrade":
			show_price = true
			color = MetaStyle.GREEN if (ok_c and ok_w) else Color(0.42, 0.33, 0.28)
		&"equip":
			color = MetaStyle.BLUE
			label = label if label != "" else "EQUIP"
		&"equipped":
			color = MetaStyle.YELLOW.darkened(0.1)
			label = label if label != "" else "EQUIPPED"
		&"owned":
			color = Color(0.32, 0.5, 0.3)
			label = label if label != "" else "OWNED"
		&"maxed":
			color = MetaStyle.PURPLE
			label = label if label != "" else "MAXED!"
		&"locked":
			color = Color(0.3, 0.27, 0.28)
			show_price = true
		_:
			color = Color(0.36, 0.32, 0.3)
	if _hover_amt > 0.0 and state != &"locked" and state != &"equipped" and state != &"maxed":
		color = color.lightened(0.12 * _hover_amt)
	var face := UiKit.draw_button_face(self, foot, color, _press)
	if show_price:
		var verb := label
		if verb == "":
			verb = {&"buy": "BUY", &"build": "BUILD", &"upgrade": "UPGRADE"}.get(state, "")
		var vfs := 20
		var vw := TITLE_FONT.get_string_size(verb, HORIZONTAL_ALIGNMENT_LEFT, -1, vfs).x
		# Wood + coins: no room for the verb.
		if verb != "" and state != &"locked" and price.y <= 0:
			# "BUY" small on the left, price centred in the rest.
			UiKit.text(self, TITLE_FONT, Vector2(face.position.x + 14, face.get_center().y + vfs * 0.36), verb, vfs, Color(1, 1, 1, 0.92), 5)
			var rest := Rect2(face.position + Vector2(vw + 20, 0), Vector2(face.size.x - vw - 26, face.size.y))
			UiKit.draw_cost(self, rest, price, 26, ok_c, ok_w)
		elif state == &"locked":
			UiKit.draw_cost(self, face, price, 26, true, true, Color(0.72, 0.68, 0.64))
		else:
			UiKit.draw_cost(self, face, price, 26, ok_c, ok_w)
	else:
		var fs := UiKit.fit_size(TITLE_FONT, label, 28, face.size.x - 24)
		if state == &"equipped" or state == &"owned":
			label = "✔ " + label if TITLE_FONT.has_char("✔".unicode_at(0)) else label
		UiKit.text(self, TITLE_FONT, Vector2(face.position.x, face.get_center().y + fs * 0.36), label, fs, Color.WHITE, 6, HORIZONTAL_ALIGNMENT_CENTER, face.size.x)
