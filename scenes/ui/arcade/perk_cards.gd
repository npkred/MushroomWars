extends Control
## The LEVEL UP! screen: pauses the game and shows 3 (or 4) big perk cards
## (rarity colours, icon, name, text, stacks). Pick with the mouse or 1/2/3/4
## (arrows / A-D + Enter also work once you've moved the highlight, so mashing
## Space in a fight never picks a card by accident). Then
## Arcade.choose_perk(id), the cards fly off and the game resumes.
## Only unpauses what it paused itself; waits while a menu has the game paused.
## v0.9 PAD: with a gamepad the D-pad / left stick moves the highlight (ui_left/right) and
## A takes the highlighted card (the first press only highlights, like the keyboard, so
## mashing A in a fight never picks); the hint line shows the pad's buttons.

signal closed

const TITLE_FONT := preload("res://assets/fonts/LilitaOne-Regular.woff2")
const BODY_FONT := preload("res://assets/fonts/Fredoka-SemiBold.woff2")
const INK := Color(0.06, 0.03, 0.02)
const GOLD := Color(1.0, 0.84, 0.25)
const PURPLE := Color(0.5, 0.2, 0.85)
## Seconds after the "LEVEL UP!" callout before the cards come in.
const OPEN_DELAY := 0.55
## Keys do nothing this long after the cards appear.
const INPUT_LOCK := 0.5
const CARD_TOP := 322.0
const CARD_HEIGHT := 540.0

var _waiting: Array = []
var _cards: Array = []
var _open: bool = false
var _closing: bool = false
var _chosen: int = -1
var _highlight: int = -1
var _keyboard_used: bool = false
var _paused_by_us: bool = false
var _delay: float = 0.0
var _lock: float = 0.0
var _fade: float = 0.0
var _time: float = 0.0
var _header_age: float = 0.0
var _level: int = 1


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	visible = false


func _exit_tree() -> void:
	if _paused_by_us and is_inside_tree():
		get_tree().paused = false


func is_open() -> bool:
	return _open


## Arcade asked for a pick (Events.perk_choice_requested).
func queue_choices(choices: Array) -> void:
	if choices.is_empty():
		return
	_waiting.append(choices.duplicate())
	if not _open:
		_delay = OPEN_DELAY


func _process(delta: float) -> void:
	var real := delta / maxf(Engine.time_scale, 0.001)
	_time += real
	_lock = maxf(0.0, _lock - real)
	_header_age += real
	if _open:
		_fade = minf(1.0, _fade + real * 5.0) if not _closing else maxf(0.0, _fade - real * 5.0)
		_update_hover(real)
		queue_redraw()
	elif not _waiting.is_empty():
		_delay -= real
		if _delay <= 0.0 and not get_tree().paused and not GameState.is_game_over:
			_show(_waiting.pop_front())


func _show(choices: Array) -> void:
	# Stale offer (picked elsewhere, new game, replaced by a newer one)? Skip it.
	if Arcade.current_offer.is_empty() or choices != Arcade.current_offer:
		return
	_open = true
	_closing = false
	_chosen = -1
	_highlight = -1
	_keyboard_used = false
	_fade = 0.0
	_header_age = 0.0
	_lock = INPUT_LOCK
	_level = Arcade.level
	visible = true
	mouse_filter = Control.MOUSE_FILTER_STOP
	if not get_tree().paused:
		get_tree().paused = true
		_paused_by_us = true
	for c in _cards:
		c.queue_free()
	_cards = []
	var n := choices.size()
	var card_w := 380.0 if n <= 3 else 340.0
	var gap := 46.0 if n <= 3 else 30.0
	var total := n * card_w + (n - 1) * gap
	var x0 := (size.x - total) / 2.0
	for i in n:
		var card := PerkCard.new()
		card.setup(PerkCatalog.get_perk(StringName(choices[i])), i, Vector2(card_w, CARD_HEIGHT))
		add_child(card)
		card.base_position = Vector2(x0 + i * (card_w + gap), CARD_TOP)
		card.position = card.base_position + Vector2(0, 760)
		card.rotation = randf_range(-0.3, 0.3)
		card.modulate.a = 0.0
		card.clicked.connect(_choose)
		card.hovered.connect(func(index: int) -> void:
			if not _keyboard_used or index >= 0:
				_highlight = index)
		var tw := card.create_tween().set_ignore_time_scale(true).set_parallel(true)
		tw.tween_property(card, "position", card.base_position, 0.5).set_delay(0.12 + i * 0.09).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		tw.tween_property(card, "rotation", 0.0, 0.45).set_delay(0.12 + i * 0.09).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		tw.tween_property(card, "modulate:a", 1.0, 0.15).set_delay(0.12 + i * 0.09)
		tw.finished.connect(func() -> void: card.settled = true)
		_cards.append(card)


func _update_hover(real: float) -> void:
	for card in _cards:
		var target := 1.0 if card.index == _highlight and _chosen < 0 else 0.0
		card.hover = move_toward(card.hover, target, real * 7.0)
		card.dimmed = _highlight >= 0 and card.index != _highlight and _chosen < 0


func _input(event: InputEvent) -> void:
	if not _open:
		return
	if event is InputEventKey and event.pressed and not event.echo and _chosen < 0 and _lock <= 0.0:
		var key: Key = event.physical_keycode
		var number := -1
		match key:
			KEY_1, KEY_KP_1: number = 0
			KEY_2, KEY_KP_2: number = 1
			KEY_3, KEY_KP_3: number = 2
			KEY_4, KEY_KP_4: number = 3
			KEY_LEFT, KEY_A:
				_move_highlight(-1)
			KEY_RIGHT, KEY_D:
				_move_highlight(1)
			KEY_ENTER, KEY_KP_ENTER, KEY_SPACE, KEY_E:
				if _keyboard_used and _highlight >= 0:
					_choose(_highlight)
		if number >= 0 and number < _cards.size():
			_highlight = number
			_choose(number)
	_pad_input(event)
	# The game is paused under the cards: nothing else gets keys (no pause menu).
	if event is InputEventKey or event.is_action("pause"):
		get_viewport().set_input_as_handled()


## Pad: D-pad / stick (sent as ui_left/right by Controls) and A (ui_accept).
func _pad_input(event: InputEvent) -> void:
	if not (event is InputEventJoypadButton or event is InputEventAction):
		return
	if event.is_action("ui_left") or event.is_action("ui_right") or event.is_action("ui_accept") \
			or event.is_action("ui_up") or event.is_action("ui_down") or event.is_action("ui_cancel"):
		get_viewport().set_input_as_handled()
	if not event.is_pressed() or _chosen >= 0 or _lock > 0.0:
		return
	if event.is_action_pressed("ui_left"):
		_move_highlight(-1)
	elif event.is_action_pressed("ui_right"):
		_move_highlight(1)
	elif event.is_action_pressed("ui_accept"):
		if _keyboard_used and _highlight >= 0:
			_choose(_highlight)
		else:
			_move_highlight(1)


func _move_highlight(step: int) -> void:
	_keyboard_used = true
	if _highlight < 0:
		_highlight = 0 if step > 0 else _cards.size() - 1
	else:
		_highlight = wrapi(_highlight + step, 0, _cards.size())


func _choose(index: int) -> void:
	if _chosen >= 0 or _lock > 0.0 or index < 0 or index >= _cards.size():
		return
	_chosen = index
	var card: PerkCard = _cards[index]
	Arcade.choose_perk(card.perk.id)
	card.picked()
	for other in _cards:
		if other == card:
			continue
		var tw: Tween = other.create_tween().set_ignore_time_scale(true).set_parallel(true)
		tw.tween_property(other, "position:y", other.position.y + 700.0, 0.35).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_IN)
		tw.tween_property(other, "modulate:a", 0.0, 0.3)
	var done := create_tween().set_ignore_time_scale(true)
	done.tween_interval(0.75)
	done.tween_callback(_close)


func _close() -> void:
	_closing = true
	for card in _cards:
		var tw: Tween = card.create_tween().set_ignore_time_scale(true)
		tw.tween_property(card, "modulate:a", 0.0, 0.18)
	var done := create_tween().set_ignore_time_scale(true)
	done.tween_interval(0.2)
	done.tween_callback(_finish)


func _finish() -> void:
	for card in _cards:
		card.queue_free()
	_cards = []
	_open = false
	_closing = false
	visible = false
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	if _paused_by_us:
		_paused_by_us = false
		get_tree().paused = false
	_delay = 0.25
	closed.emit()


func _draw() -> void:
	if not _open:
		return
	var a := _fade
	draw_rect(Rect2(Vector2.ZERO, size), Color(0.03, 0.01, 0.05, 0.68 * a))
	var center := Vector2(size.x / 2.0, 560)
	# Slowly turning sunburst behind the cards.
	var n := 18
	for i in n:
		var ang := _time * 0.18 + i * TAU / n
		var p1 := center + Vector2.RIGHT.rotated(ang - 0.07) * 1300.0
		var p2 := center + Vector2.RIGHT.rotated(ang + 0.07) * 1300.0
		var col := GOLD if i % 2 == 0 else PURPLE
		draw_colored_polygon(PackedVector2Array([center, p1, p2]), Color(col, 0.07 * a))
	# Header: LEVEL UP! slams in.
	var t := _header_age
	var s := lerpf(2.4, 1.0, ease(minf(1.0, t / 0.18), 0.5)) if t < 0.18 else 1.0 + 0.03 * sin(_time * 3.0)
	var title := tr("LEVEL UP!")
	var size_px := 104
	var w := TITLE_FONT.get_string_size(title, HORIZONTAL_ALIGNMENT_LEFT, -1, size_px).x
	draw_set_transform(Vector2(size.x / 2.0, 146), -0.04, Vector2(s, s))
	var p := Vector2(-w / 2.0, size_px * 0.36)
	draw_string_outline(TITLE_FONT, p + Vector2(7, 9), title, HORIZONTAL_ALIGNMENT_LEFT, -1, size_px, 34, Color(0, 0, 0, 0.45 * a))
	draw_string_outline(TITLE_FONT, p, title, HORIZONTAL_ALIGNMENT_LEFT, -1, size_px, 36, Color(INK, a))
	draw_string_outline(TITLE_FONT, p, title, HORIZONTAL_ALIGNMENT_LEFT, -1, size_px, 22, Color(PURPLE, a))
	draw_string(TITLE_FONT, p, title, HORIZONTAL_ALIGNMENT_LEFT, -1, size_px, Color(GOLD, a))
	draw_set_transform(Vector2.ZERO)
	var sub := tr("LEVEL %d  -  PICK A PERK") % _level
	_centered(BODY_FONT, Vector2(size.x / 2.0, 238), sub, 30, Color(1, 0.95, 0.85, a), 8, a)
	if Controls.using_pad():
		_draw_pad_hint(Vector2(size.x / 2.0, CARD_TOP + CARD_HEIGHT + 44), a)
	else:
		var keys := tr("Press 1 / 2 / 3%s  or click a card") % (" / 4" if _cards.size() > 3 else "")
		_centered(BODY_FONT, Vector2(size.x / 2.0, CARD_TOP + CARD_HEIGHT + 52), keys, 26, Color(1, 1, 1, 0.8 * a), 7, a)
	if Arcade.pending_perks > 0 and _chosen < 0:
		_draw_more_sticker(Vector2(size.x / 2.0 + w / 2.0 + 96.0, 128), Arcade.pending_perks, a)


## "[D-pad] pick   [A] take it" with the pad's glyphs, centred on `c`.
func _draw_pad_hint(c: Vector2, a: float) -> void:
	var parts := [[&"ui_nav", tr("pick")], [&"ui_accept", tr("take it")]]
	var gh := 44.0
	var fs := 26
	var widths: Array[float] = []
	var total := 0.0
	for p in parts:
		var w: float = ButtonGlyph.glyph_size(p[0], gh).x + 8.0 + BODY_FONT.get_string_size(p[1], HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
		widths.append(w)
		total += w
	total += 40.0 * (parts.size() - 1)
	var x := c.x - total / 2.0
	for i in parts.size():
		var gs := ButtonGlyph.glyph_size(parts[i][0], gh)
		ButtonGlyph.draw_glyph(self, parts[i][0], Rect2(Vector2(x, c.y - gh / 2.0), gs), 1, 0, Color(1, 1, 1, a))
		var tp := Vector2(x + gs.x + 8.0, c.y + fs * 0.35)
		draw_string_outline(BODY_FONT, tp, parts[i][1], HORIZONTAL_ALIGNMENT_LEFT, -1, fs, 7, Color(INK, a))
		draw_string(BODY_FONT, tp, parts[i][1], HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(1, 1, 1, 0.85 * a))
		x += widths[i] + 40.0


## A tilted gold "+2 MORE!" sticker next to the title: more cards are queued.
func _draw_more_sticker(c: Vector2, count: int, a: float) -> void:
	var bob := 1.0 + 0.06 * sin(_time * 5.0)
	draw_set_transform(c, 0.18 + 0.04 * sin(_time * 2.3), Vector2(bob, bob))
	var burst := PackedVector2Array()
	for i in 28:
		var r := 66.0 if i % 2 == 0 else 56.0
		burst.append(Vector2.RIGHT.rotated(i * PI / 14.0) * r)
	draw_colored_polygon(burst, Color(INK, a))
	var inner := PackedVector2Array()
	for p in burst:
		inner.append(p * 0.86)
	draw_colored_polygon(inner, Color(GOLD, a))
	draw_circle(Vector2.ZERO, 42.0, Color(1.0, 0.93, 0.55, a))
	var big := "+%d" % count
	var bw := TITLE_FONT.get_string_size(big, HORIZONTAL_ALIGNMENT_LEFT, -1, 44).x
	draw_string_outline(TITLE_FONT, Vector2(-bw / 2.0, 8), big, HORIZONTAL_ALIGNMENT_LEFT, -1, 44, 8, Color(INK, a))
	draw_string(TITLE_FONT, Vector2(-bw / 2.0, 8), big, HORIZONTAL_ALIGNMENT_LEFT, -1, 44, Color(1, 0.45, 0.2, a))
	var small := tr("MORE!")
	var sw := TITLE_FONT.get_string_size(small, HORIZONTAL_ALIGNMENT_LEFT, -1, 20).x
	draw_string(TITLE_FONT, Vector2(-sw / 2.0, 32), small, HORIZONTAL_ALIGNMENT_LEFT, -1, 20, Color(INK, a))
	draw_set_transform(Vector2.ZERO)


func _centered(font: Font, pos: Vector2, text: String, size_px: int, color: Color, outline: int, alpha: float) -> void:
	var w := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, size_px).x
	draw_string_outline(font, pos - Vector2(w / 2.0, 0), text, HORIZONTAL_ALIGNMENT_LEFT, -1, size_px, outline, Color(INK, alpha))
	draw_string(font, pos - Vector2(w / 2.0, 0), text, HORIZONTAL_ALIGNMENT_LEFT, -1, size_px, color)


## One perk card.
class PerkCard extends Control:
	signal clicked(index: int)
	signal hovered(index: int)

	const TITLE_FONT := preload("res://assets/fonts/LilitaOne-Regular.woff2")
	const BODY_FONT := preload("res://assets/fonts/Fredoka-SemiBold.woff2")
	const INK := Color(0.06, 0.03, 0.02)
	const ICON_Y := 168.0
	const ICON_R := 84.0

	var perk: Dictionary = {}
	var index: int = 0
	var base_position: Vector2 = Vector2.ZERO
	## 0..1 hover/highlight amount (the screen animates it).
	var hover: float = 0.0
	var dimmed: bool = false
	## The fly-in animation is over (hover may move the card now).
	var settled: bool = false
	var _rarity_color: Color = Color.WHITE
	var _time: float = 0.0
	var _flash: float = 0.0
	var _picked: bool = false
	var _body: StyleBoxFlat
	var _icon: PerkIcon
	var _sparkles: Array = []

	func setup(p_perk: Dictionary, p_index: int, card_size: Vector2) -> void:
		perk = p_perk
		index = p_index
		size = card_size
		pivot_offset = card_size / 2.0
		mouse_filter = Control.MOUSE_FILTER_STOP
		mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		_rarity_color = PerkCatalog.get_rarity_color(perk.get("rarity", &"common"))
		_body = StyleBoxFlat.new()
		_body.bg_color = Color(0.14, 0.1, 0.13).lerp(_rarity_color, 0.08)
		_body.border_color = _rarity_color
		_body.set_border_width_all(7)
		_body.set_corner_radius_all(26)
		_body.shadow_color = Color(0, 0, 0, 0.5)
		_body.shadow_size = 14
		_body.shadow_offset = Vector2(0, 10)
		_icon = PerkIcon.new()
		_icon.icon = perk.get("icon", &"star")
		_icon.size = Vector2(128, 128)
		_icon.position = Vector2(card_size.x / 2.0 - 64.0, ICON_Y - 64.0)
		add_child(_icon)
		var title: String = perk.get("name", "?")
		var title_size := 38
		while title_size > 24 and TITLE_FONT.get_string_size(title, HORIZONTAL_ALIGNMENT_LEFT, -1, title_size).x > card_size.x - 44:
			title_size -= 2
		var name_label := _label(title, TITLE_FONT, title_size, Color.WHITE, 10)
		name_label.position = Vector2(16, 272)
		name_label.size = Vector2(card_size.x - 32, 52)
		var text_label := _label(perk.get("text", ""), BODY_FONT, 24, Color(1, 0.93, 0.8), 7)
		text_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		text_label.position = Vector2(26, 332)
		text_label.size = Vector2(card_size.x - 52, 120)
		text_label.vertical_alignment = VERTICAL_ALIGNMENT_TOP
		for i in 7:
			_sparkles.append(Vector2(randf_range(20, card_size.x - 20), randf_range(60, card_size.y - 80)))
		mouse_entered.connect(func() -> void: hovered.emit(index))
		mouse_exited.connect(func() -> void: hovered.emit(-1))

	func _label(text: String, font: Font, size_px: int, color: Color, outline: int) -> Label:
		var l := Label.new()
		l.text = text
		l.add_theme_font_override("font", font)
		l.add_theme_font_size_override("font_size", size_px)
		l.add_theme_color_override("font_color", color)
		l.add_theme_color_override("font_outline_color", INK)
		l.add_theme_constant_override("outline_size", outline)
		l.add_theme_constant_override("shadow_offset_y", 0)
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		l.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(l)
		return l

	func picked() -> void:
		_picked = true
		_flash = 1.0
		hover = 1.0
		var tw := create_tween().set_ignore_time_scale(true)
		tw.tween_property(self, "scale", Vector2(1.2, 1.2), 0.16).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		tw.tween_property(self, "scale", Vector2(1.1, 1.1), 0.2)

	func _gui_input(event: InputEvent) -> void:
		if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
			clicked.emit(index)
			accept_event()

	func _process(delta: float) -> void:
		var real := delta / maxf(Engine.time_scale, 0.001)
		_time += real
		_flash = maxf(0.0, _flash - real * 2.5)
		if not _picked:
			scale = Vector2.ONE * (1.0 + 0.07 * hover)
			if settled:
				position.y = lerpf(position.y, base_position.y - 18.0 * hover, minf(1.0, real * 14.0))
			var shade := 0.7 if dimmed else 1.0
			modulate = Color(shade, shade, shade, modulate.a)
		else:
			modulate = Color(1, 1, 1, modulate.a).lerp(Color(2.2, 2.2, 2.2, modulate.a), _flash)
		queue_redraw()

	func _draw() -> void:
		var rarity: StringName = perk.get("rarity", &"common")
		var glow := 0.25 + 0.75 * hover
		if rarity == &"legendary":
			glow = maxf(glow, 0.55 + 0.25 * sin(_time * 4.0))
		elif rarity == &"epic":
			glow = maxf(glow, 0.35 + 0.15 * sin(_time * 3.0))
		# Rarity glow (a soft shadow in the rarity colour).
		var halo := StyleBoxFlat.new()
		halo.bg_color = Color(0, 0, 0, 0)
		halo.set_corner_radius_all(30)
		halo.shadow_color = Color(_rarity_color, 0.55 * glow)
		halo.shadow_size = int(16 + 22 * glow)
		draw_style_box(halo, Rect2(Vector2.ZERO, size))
		draw_style_box(_body, Rect2(Vector2.ZERO, size))
		# Icon area: a darker rarity-tinted window at the top.
		var window := StyleBoxFlat.new()
		window.bg_color = _rarity_color.darkened(0.72)
		window.set_corner_radius_all(18)
		draw_style_box(window, Rect2(14, 14, size.x - 28, 246))
		# Rays behind the icon for the shiny ones.
		var c := Vector2(size.x / 2.0, ICON_Y)
		if rarity == &"epic" or rarity == &"legendary" or hover > 0.0:
			var n := 12
			var ray_a := 0.16 if rarity != &"common" else 0.1 * hover
			for i in n:
				var ang := _time * 0.6 + i * TAU / n
				var p1 := c + Vector2.RIGHT.rotated(ang - 0.11) * 118.0
				var p2 := c + Vector2.RIGHT.rotated(ang + 0.11) * 118.0
				draw_colored_polygon(PackedVector2Array([c, p1, p2]), Color(_rarity_color.lightened(0.3), ray_a))
		draw_circle(c, ICON_R + 6.0, INK)
		draw_circle(c, ICON_R, _rarity_color.darkened(0.45))
		draw_circle(c, ICON_R - 10.0, _rarity_color.darkened(0.25))
		draw_circle(c + Vector2(-18, -24), ICON_R * 0.45, Color(1, 1, 1, 0.08))
		# Rarity pill.
		var label := tr(String(rarity).to_upper())
		var lw := TITLE_FONT.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, 20).x
		var pill := Rect2(size.x / 2.0 - lw / 2.0 - 16, -16, lw + 32, 34)
		var pill_box := StyleBoxFlat.new()
		pill_box.bg_color = _rarity_color
		pill_box.border_color = INK
		pill_box.set_border_width_all(4)
		pill_box.set_corner_radius_all(17)
		draw_style_box(pill_box, pill)
		draw_string(TITLE_FONT, Vector2(size.x / 2.0 - lw / 2.0, 9), label, HORIZONTAL_ALIGNMENT_LEFT, -1, 20, INK)
		# Key badge.
		var kc := Vector2(30, 30)
		draw_circle(kc, 23, INK)
		draw_circle(kc, 19, Color(1, 1, 1, 0.95) if hover > 0.5 else Color(0.25, 0.2, 0.22))
		var key := str(index + 1)
		var kw := TITLE_FONT.get_string_size(key, HORIZONTAL_ALIGNMENT_LEFT, -1, 28).x
		draw_string(TITLE_FONT, kc + Vector2(-kw / 2.0, 10), key, HORIZONTAL_ALIGNMENT_LEFT, -1, 28, INK if hover > 0.5 else Color.WHITE)
		_draw_stacks()
		# Legendary twinkles.
		if rarity == &"legendary" or rarity == &"epic":
			for i in _sparkles.size():
				var tw := sin(_time * 3.0 + i * 1.7)
				if tw > 0.3:
					var p: Vector2 = _sparkles[i]
					var r := 7.0 * tw
					var star := PackedVector2Array()
					for k in 8:
						star.append(p + Vector2.RIGHT.rotated(k * PI / 4.0) * (r if k % 2 == 0 else r * 0.3))
					draw_colored_polygon(star, Color(1, 1, 0.85, 0.8 * tw))

	func _draw_stacks() -> void:
		var max_stacks := int(perk.get("max", 1))
		var owned := Arcade.perk_count(perk.get("id", &""))
		var y := size.y - 46.0
		if owned == 0:
			var tag := tr("NEW!")
			var tw := TITLE_FONT.get_string_size(tag, HORIZONTAL_ALIGNMENT_LEFT, -1, 26).x
			var tag_pos := Vector2(size.x / 2.0 - tw / 2.0, y + 9)
			draw_string_outline(TITLE_FONT, tag_pos, tag, HORIZONTAL_ALIGNMENT_LEFT, -1, 26, 8, INK)
			draw_string(TITLE_FONT, tag_pos, tag, HORIZONTAL_ALIGNMENT_LEFT, -1, 26, Color(1, 0.86, 0.3))
		if max_stacks <= 1:
			return
		var pip_gap := 30.0
		var x0 := size.x / 2.0 - (max_stacks - 1) * pip_gap / 2.0
		var pip_y := y - 30.0 if owned == 0 else y
		for i in max_stacks:
			var p := Vector2(x0 + i * pip_gap, pip_y)
			draw_circle(p, 11, INK)
			if i < owned:
				draw_circle(p, 7.5, _rarity_color)
			elif i == owned:
				var pulse := 0.5 + 0.5 * sin(_time * 6.0)
				draw_circle(p, 7.5, Color(1, 1, 1, 0.35 + 0.5 * pulse))
			else:
				draw_circle(p, 7.5, Color(0.3, 0.26, 0.28))
		if owned > 0:
			var text := tr("OWNED %d/%d") % [owned, max_stacks]
			var tw := BODY_FONT.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, 17).x
			draw_string(BODY_FONT, Vector2(size.x / 2.0 - tw / 2.0, pip_y - 18), text, HORIZONTAL_ALIGNMENT_LEFT, -1, 17, Color(1, 1, 1, 0.65))
