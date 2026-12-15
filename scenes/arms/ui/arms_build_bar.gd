class_name ArmsBuildBar
extends Control
## v0.10 [ARMS]: the build-mode bar (HUD region x 560..1360, y 860..930 of the 1920x1080
## UI; anchored bottom-centre so it stays there on wider screens). Only visible while build
## mode is on and no menu is open. Left: the pieces with their keys (locked ones show
## the Town Hall level they need). Middle: the chosen piece, what it does or why it can't
## go where the ghost is, and the keys. Right: the price (red = can't pay) and how many
## pieces stand of how many you may have (GameState.get_arms_cap()).

const SIZE := Vector2(800, 70)
const SLOT := Vector2(58, 54)
const SLOT_GAP := 6.0
const ACCENT := Color(0.62, 0.86, 0.45)

var field: ArmsField = null

var _t: float = 0.0
var _pop: float = 0.0
var _menu_open: bool = false
var _last_index: int = -1


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	anchor_left = 0.5
	anchor_right = 0.5
	anchor_top = 1.0
	anchor_bottom = 1.0
	offset_left = -SIZE.x / 2.0
	offset_right = SIZE.x / 2.0
	offset_top = -220.0
	offset_bottom = -150.0
	visible = false
	Events.build_mode_changed.connect(_on_build_mode_changed)
	Events.menu_visibility_changed.connect(func(open: bool) -> void: _menu_open = open)
	Events.input_device_changed.connect(func(_p: int, _pad: bool) -> void: queue_redraw())
	Events.controls_changed.connect(queue_redraw)


func _on_build_mode_changed(on: bool) -> void:
	if on:
		_pop = 1.0
	queue_redraw()


func _process(delta: float) -> void:
	var mode := field.build_mode if is_instance_valid(field) else null
	var want := mode != null and mode.active and not _menu_open and not field.is_tutorial_active()
	if want != visible:
		visible = want
	if not visible:
		return
	_t += delta
	_pop = maxf(0.0, _pop - delta * 3.0)
	if mode.index != _last_index:
		_last_index = mode.index
		_pop = maxf(_pop, 0.5)
	queue_redraw()


func _draw() -> void:
	var mode := field.build_mode if is_instance_valid(field) else null
	if mode == null:
		return
	var lift := -6.0 * sin(_pop * PI)
	var panel := Rect2(Vector2(0, lift), SIZE)
	draw_style_box(UiKit.box(Color(0, 0, 0, 0.35), 22), Rect2(panel.position + Vector2(0, 5), panel.size))
	draw_style_box(UiKit.box(Color(0.13, 0.095, 0.075, 0.94), 20, ACCENT.darkened(0.25), 3), panel)
	var kinds := GameConfig.ARMS_KINDS
	var kind := mode.get_kind()
	# --- The pieces ---
	for i in kinds.size():
		var k := kinds[i]
		var on := i == mode.index
		var locked := ArmsCatalog.unlock_level(k) > GameState.village_level
		var r := Rect2(panel.position + Vector2(10 + i * (SLOT.x + SLOT_GAP), 8 - (4.0 if on else 0.0)), SLOT)
		var rim := UiKit.GOLD if on else Color(0.35, 0.28, 0.24)
		draw_style_box(UiKit.box(Color(0.3, 0.22, 0.14, 0.95) if on else Color(0.2, 0.15, 0.12, 0.9), 12, rim, 3 if on else 2), r)
		var tex := ArmsCatalog.texture(k)
		if tex:
			var tint := Color(0.45, 0.42, 0.4, 0.8) if locked else (Color.WHITE if on else Color(1, 1, 1, 0.78))
			draw_texture_rect(tex, UiKit.fit_rect(tex, r.grow(-7), 1.0), false, tint)
		if locked:
			draw_texture_rect(UiKit.LOCK, Rect2(r.get_center() - Vector2(11, 16), Vector2(22, 22)), false)
			UiKit.text(self, UiKit.TITLE_FONT, Vector2(r.position.x, r.end.y - 5), tr("Lv %d") % ArmsCatalog.unlock_level(k), 14,
				UiKit.CREAM, 4, HORIZONTAL_ALIGNMENT_CENTER, r.size.x)
		var kc := r.position + Vector2(7, 6)
		draw_circle(kc, 10.0, UiKit.INK)
		draw_circle(kc, 8.5, UiKit.GOLD if on else Color(0.85, 0.8, 0.72))
		UiKit.text(self, UiKit.TITLE_FONT, kc + Vector2(-10, 5), str(i + 1), 14, UiKit.INK, 0, HORIZONTAL_ALIGNMENT_CENTER, 20)
	# --- The chosen piece ---
	var x := panel.position.x + 10 + kinds.size() * (SLOT.x + SLOT_GAP) + 8.0
	var mid_w := 296.0
	var title := ArmsCatalog.display_name(kind)
	var line := ArmsCatalog.hint(kind)
	var line_color := Color(1, 0.94, 0.82, 0.85)
	if mode.problem != "":
		line = mode.problem
		line_color = UiKit.DENY
	var fs := UiKit.fit_size(UiKit.TITLE_FONT, title, 24, mid_w, 16)
	UiKit.text(self, UiKit.TITLE_FONT, Vector2(x, panel.position.y + 27), title, fs, Color.WHITE, 6)
	var ls := UiKit.fit_size(UiKit.BODY_FONT, line, 16, mid_w, 11)
	UiKit.text(self, UiKit.BODY_FONT, Vector2(x, panel.position.y + 45), line, ls, line_color, 4)
	var keys := "[Space] Place   [Q] Next   [B] Done"
	if ArmsCatalog.can_turn(kind):
		keys = "[Space] Place   [Q] Next   [R] Turn   [B] Done"
	keys = Controls.fill_prompt(keys)
	var ks := UiKit.fit_size(UiKit.BODY_FONT, keys, 14, mid_w, 10)
	UiKit.text(self, UiKit.BODY_FONT, Vector2(x, panel.position.y + 62), keys, ks, Color(1, 0.92, 0.8, 0.6), 3)
	# --- Price and how many ---
	var cost := GameState.get_arms_cost(kind)
	var price := Rect2(Vector2(panel.end.x - 226, panel.position.y + 8), Vector2(112, 54))
	draw_style_box(UiKit.box(Color(0.2, 0.15, 0.12, 0.9), 12), price)
	UiKit.draw_cost(self, price, cost, 22, GameState.coins >= cost.x, GameState.wood >= cost.y)
	var cap := GameState.get_arms_cap()
	var standing := GameState.get_arms_count()
	var full := standing >= cap
	var box := Rect2(Vector2(panel.end.x - 106, panel.position.y + 8), Vector2(96, 54))
	draw_style_box(UiKit.box(Color(0.2, 0.15, 0.12, 0.9), 12), box)
	UiKit.text(self, UiKit.TITLE_FONT, Vector2(box.position.x, box.position.y + 30), "%d / %d" % [standing, cap], 24,
		UiKit.DENY if full else Color.WHITE, 6, HORIZONTAL_ALIGNMENT_CENTER, box.size.x)
	UiKit.text(self, UiKit.BODY_FONT, Vector2(box.position.x, box.position.y + 47), "PIECES", 13, Color(1, 0.92, 0.8, 0.7), 3,
		HORIZONTAL_ALIGNMENT_CENTER, box.size.x)
