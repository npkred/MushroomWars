class_name TownQuestTracker
extends Control
## v0.10 TOWN: the quest tracker in the HUD (TOWN's region: x 1590..1900, y 330..560 of the
## 1920x1080 canvas, under the score panel; kept at the right edge on wider screens). Its
## own Control on its own CanvasLayer 3 (made by TownArea), code-drawn; it only reads
## TownDirector / GameState.
## Shows: your active quests (line, bar, count; a delivery shows what you carry), and a row
## of small chips for what the town gave you: today's market when it is not a normal day,
## a packed repair kit, the hired guard, the stew, the fertilizer's seconds.
## Hidden when there is nothing to show, while a menu is open, while the tutorial runs,
## with the HUD (screenshot tours hide it) and at game over. It fades while the combo
## counter (which shares this corner at night) is up.

const REGION := Rect2(1590, 330, 310, 230)
const RIGHT_MARGIN := 20.0
const PAD := 12.0
const ROW_H := 62.0
const CHIP_H := 30.0
const BG := Color(0.1, 0.07, 0.06, 0.8)
const GOOD := Color(0.55, 1.0, 0.45)
const POOR := Color(1.0, 0.5, 0.42)

var director: TownDirector
## What is drawn now (tests): the quest lines and the chip texts.
var lines: PackedStringArray = []
var chips: PackedStringArray = []

var _menu_open: bool = false
var _combo: int = 0
var _alpha: float = 1.0
var _flash: float = 0.0
var _t: float = 0.0
var _chip_colors: Array[Color] = []
var _rows: Array = []


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	position = REGION.position
	size = REGION.size
	Events.menu_visibility_changed.connect(func(open: bool) -> void:
		_menu_open = open
		refresh())
	Events.combo_changed.connect(func(count: int) -> void: _combo = count)
	Events.quests_changed.connect(_on_quests_changed)
	Events.town_changed.connect(refresh)
	Events.flowers_changed.connect(func(_v: int) -> void: refresh())
	Events.wood_changed.connect(func(_v: int) -> void: refresh())
	Events.day_started.connect(func(_d: int) -> void: refresh())
	Events.night_started.connect(func(_d: int) -> void: refresh())
	Events.buff_changed.connect(func(_id: StringName, _s: float) -> void: refresh())
	Events.language_changed.connect(func(_c: String) -> void: refresh())
	refresh.call_deferred()


func _on_quests_changed() -> void:
	_flash = 1.0
	refresh()


## True when the HUD around us is showing (not hidden by a tour, the tutorial or a menu).
func _allowed() -> bool:
	if _menu_open or GameState.is_game_over or not is_inside_tree():
		return false
	var tutorial := get_tree().get_first_node_in_group("tutorial")
	if tutorial != null and tutorial.has_method("is_active") and tutorial.is_active():
		return false
	var scene := get_tree().current_scene
	var hud := scene.get_node_or_null("HUD") as CanvasLayer if scene else null
	return hud == null or hud.visible


## Reads the quests and chips again.
func refresh() -> void:
	if director == null or not is_inside_tree():
		return
	_rows = []
	lines = PackedStringArray()
	for q: Dictionary in director.get_active():
		var count := director.get_quest_count(q)
		var target := int(q.get("target", 1))
		var text := QuestCatalog.display_text(q)
		_rows.append({"text": text, "count": count, "target": target,
			"ready": q.get("deliver", false) and count >= target, "night": q.get("night", false)})
		lines.append(text)
	chips = PackedStringArray()
	_chip_colors = []
	var mood := director.get_market_mood()
	if mood != 0:
		_add_chip(tr("FLOWERS x%.1f") % GameState.get_market_factor(), GOOD if mood > 0 else POOR)
	if director.has_repair_kit():
		_add_chip("REPAIR KIT", Color(0.75, 0.9, 1.0))
	if director.is_guard_hired():
		_add_chip("GUARD", Color(1.0, 0.75, 0.6))
	if director.is_stew_ready() and TimeManager.is_day():
		_add_chip("STEW", Color(1.0, 0.7, 0.4))
	var fert := Arcade.get_buff_time_left(TownDirector.FERTILIZER_BUFF)
	if fert > 0.0:
		_add_chip(tr("GROW %ds") % ceili(fert), GOOD)
	queue_redraw()


func _add_chip(s: String, color: Color) -> void:
	chips.append(s)
	_chip_colors.append(color)


func has_content() -> bool:
	return not _rows.is_empty() or not chips.is_empty()


func _process(delta: float) -> void:
	_t += delta
	_flash = maxf(0.0, _flash - delta * 1.8)
	var view := get_viewport_rect().size
	position = Vector2(maxf(REGION.position.x, view.x - RIGHT_MARGIN - REGION.size.x), REGION.position.y)
	visible = has_content() and _allowed()
	if not visible:
		return
	# The fertilizer chip counts down.
	if Arcade.has_buff(TownDirector.FERTILIZER_BUFF) and int(_t * 2.0) != int((_t - delta) * 2.0):
		refresh()
	var target := 0.3 if _combo > 0 and TimeManager.is_night() else 1.0
	_alpha = lerpf(_alpha, target, minf(1.0, delta * 8.0))
	modulate.a = _alpha
	if _flash > 0.0:
		queue_redraw()


func _draw() -> void:
	if not has_content():
		return
	var font := MetaStyle.TITLE_FONT
	var body := MetaStyle.BODY_FONT
	var w := REGION.size.x
	var chip_rows := _chip_layout(font, w - PAD * 2.0)
	var h := PAD
	if not _rows.is_empty():
		h += 26.0 + _rows.size() * ROW_H
	if not chip_rows.is_empty():
		h += chip_rows.size() * (CHIP_H + 6.0)
	h += PAD - 4.0
	h = minf(h, REGION.size.y)
	var sb := StyleBoxFlat.new()
	sb.bg_color = BG
	sb.border_color = MetaStyle.GOLD.darkened(0.25).lerp(Color.WHITE, _flash * 0.6)
	sb.set_border_width_all(3)
	sb.set_corner_radius_all(16)
	sb.anti_aliasing = true
	sb.shadow_color = Color(0, 0, 0, 0.35)
	sb.shadow_size = 5
	draw_style_box(sb, Rect2(0, 0, w, h))
	var y := PAD
	if not _rows.is_empty():
		UiKit.text(self, font, Vector2(PAD, y + 18.0), "QUESTS", 20, MetaStyle.GOLD, 5)
		y += 26.0
		for row: Dictionary in _rows:
			var done: bool = row.ready
			var text := String(row.text)
			var fs := UiKit.fit_size(body, text, 21, w - PAD * 2.0, 14)
			UiKit.text(self, body, Vector2(PAD, y + 20.0), text, fs, Color(0.75, 0.82, 1.0) if row.night else MetaStyle.CREAM, 5)
			var count_text := "%d/%d" % [int(row.count), int(row.target)]
			if done:
				count_text = tr("HAND IN!")
			var cw := font.get_string_size(count_text, HORIZONTAL_ALIGNMENT_LEFT, -1, 18).x
			var bar := Rect2(PAD, y + 32.0, w - PAD * 2.0 - cw - 10.0, 14.0)
			var ratio := clampf(float(row.count) / maxf(1.0, float(row.target)), 0.0, 1.0)
			UiKit.draw_bar(self, bar, ratio, GOOD if done else MetaStyle.GOLD, -1.0, _flash, 1)
			UiKit.text(self, font, Vector2(w - PAD - cw, y + 45.0), count_text, 18, GOOD if done else Color.WHITE, 5)
			y += ROW_H
	for chip_row: Array in chip_rows:
		var x := PAD
		for i: int in chip_row:
			var s := chips[i]
			var cw2 := font.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, 17).x + 18.0
			var r := Rect2(x, y, cw2, CHIP_H)
			var csb := StyleBoxFlat.new()
			csb.bg_color = Color(_chip_colors[i].darkened(0.62), 0.95)
			csb.border_color = _chip_colors[i].darkened(0.15)
			csb.set_border_width_all(2)
			csb.set_corner_radius_all(10)
			csb.anti_aliasing = true
			draw_style_box(csb, r)
			UiKit.text(self, font, Vector2(x + 9.0, y + 21.0), s, 17, _chip_colors[i].lightened(0.3), 4)
			x += cw2 + 6.0
		y += CHIP_H + 6.0


## Chips wrapped into rows: an Array of Arrays of chip indices.
func _chip_layout(font: Font, width: float) -> Array:
	var rows: Array = []
	var row: Array = []
	var x := 0.0
	for i in chips.size():
		var cw := font.get_string_size(chips[i], HORIZONTAL_ALIGNMENT_LEFT, -1, 17).x + 24.0
		if not row.is_empty() and x + cw > width:
			rows.append(row)
			row = []
			x = 0.0
		row.append(i)
		x += cw
	if not row.is_empty():
		rows.append(row)
	return rows
