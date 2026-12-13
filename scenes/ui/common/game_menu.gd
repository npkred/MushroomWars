class_name GameMenu
extends CanvasLayer
## Base for the v0.7 full-screen menus (shop, build, town): a dim backdrop with
## slowly turning rays, one big panel that pops in, a title, wallet chips,
## a round close button, a juice layer (UiFx) and the shared open/close rules:
## pauses the game (and only unpauses what it paused), Esc closes, emits
## Events.menu_visibility_changed(true/false) and the ui_open/ui_close cues.
## Subclasses build their content in _build_content(body) and refresh in _refresh().
## v0.9 PAD: the panel is centred on any screen shape (16:10 Steam Deck = a taller
## canvas), B closes (ui_cancel), LB / RB / Q / E reach _tab_step(), footers use
## prompt_bar() (button glyphs that follow the device), focus is released on close.

signal closed

## Panel rect on the 1920x1080 canvas.
var panel_rect: Rect2 = Rect2(70, 36, 1780, 1008)
var accent: Color = UiKit.GOLD
var title_text: String = "MENU"
var title_color: Color = Color(1, 0.45, 0.4)

var root: Control
var panel: PanelContainer
var body: VBoxContainer
var header: HBoxContainer
var title_label: Label
var wallet: HBoxContainer
var fx: UiFx
var close_button: Button
var coins_chip: ResourceChip
var wood_chip: ResourceChip
var flowers_chip: ResourceChip

var _backdrop: Control
## v0.9 PAD: scroll areas that keep the focused card in view: [ScrollContainer, margin].
var _focus_scrolls: Array = []
var _paused_by_me: bool = false
var _t: float = 0.0
var _focus_before: Control


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_build_frame()
	_build_content(body)
	visible = false
	Events.coins_changed.connect(_on_wallet_changed)
	Events.wood_changed.connect(_on_wallet_changed)
	Events.flowers_changed.connect(_on_wallet_changed)


func is_open() -> bool:
	return visible


## Shows the menu (pauses the game). Safe to call while open (refreshes).
func open_menu() -> void:
	if visible:
		_refresh()
		return
	if get_tree().paused:
		_paused_by_me = false
	else:
		get_tree().paused = true
		_paused_by_me = true
	visible = true
	_center_panel()
	fx.clear()
	_sync_wallet(false)
	_refresh()
	Events.menu_visibility_changed.emit(true)
	UiKit.cue(&"ui_open")
	panel.pivot_offset = panel.size / 2.0
	panel.scale = Vector2(0.82, 0.82)
	panel.modulate.a = 0.0
	_backdrop.modulate.a = 0.0
	var tw := create_tween().set_parallel(true)
	tw.tween_property(panel, "scale", Vector2.ONE, 0.32).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_property(panel, "modulate:a", 1.0, 0.12)
	tw.tween_property(_backdrop, "modulate:a", 1.0, 0.2)
	_focus_default.call_deferred()


## Hides the menu at once (tests and doors rely on that) and unpauses.
func close() -> void:
	if not visible:
		return
	var focused := get_viewport().gui_get_focus_owner() if get_viewport() else null
	if focused and root.is_ancestor_of(focused):
		focused.release_focus()
	visible = false
	if _paused_by_me:
		get_tree().paused = false
	_paused_by_me = false
	fx.clear()
	Events.menu_visibility_changed.emit(false)
	UiKit.cue(&"ui_close")
	closed.emit()


func _unhandled_input(event: InputEvent) -> void:
	if not visible:
		return
	if event.is_action_pressed("pause") or event.is_action_pressed("ui_cancel"):
		close()
		get_viewport().set_input_as_handled()
		return
	var step := 0
	if event.is_action_pressed(&"ui_tab_prev") and not event.is_echo():
		step = -1
	elif event.is_action_pressed(&"ui_tab_next") and not event.is_echo():
		step = 1
	if step != 0 and _tab_step(step):
		get_viewport().set_input_as_handled()
		return
	_menu_input(event)


func _process(delta: float) -> void:
	if visible:
		_t += delta
		_backdrop.queue_redraw()


# --- For subclasses ----------------------------------------------------------------

func _build_content(_body: VBoxContainer) -> void:
	pass


func _refresh() -> void:
	pass


func _menu_input(_event: InputEvent) -> void:
	pass


## LB / RB (Q / E): switch tabs. Return true if the menu used it.
func _tab_step(_step: int) -> bool:
	return false


## Called after opening: give the keyboard something to focus.
func _focus_default() -> void:
	if close_button and close_button.is_inside_tree():
		close_button.grab_focus()


# --- Frame ------------------------------------------------------------------------

func _build_frame() -> void:
	root = Control.new()
	root.name = "Root"
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(root)

	_backdrop = Control.new()
	_backdrop.name = "Backdrop"
	_backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_backdrop.mouse_filter = Control.MOUSE_FILTER_STOP
	_backdrop.draw.connect(_draw_backdrop)
	root.add_child(_backdrop)

	panel = PanelContainer.new()
	panel.name = "Panel"
	panel.position = panel_rect.position
	panel.size = panel_rect.size
	panel.custom_minimum_size = panel_rect.size
	panel.add_theme_stylebox_override("panel", UiKit.menu_panel(accent))
	root.add_child(panel)

	body = VBoxContainer.new()
	body.name = "Body"
	body.add_theme_constant_override("separation", 14)
	panel.add_child(body)

	header = HBoxContainer.new()
	header.name = "Header"
	header.add_theme_constant_override("separation", 14)
	body.add_child(header)
	title_label = MetaStyle.label(title_text, 64, title_color, true, 16)
	title_label.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.5))
	title_label.add_theme_constant_override("shadow_offset_y", 6)
	title_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	header.add_child(title_label)

	wallet = HBoxContainer.new()
	wallet.name = "Wallet"
	wallet.add_theme_constant_override("separation", 10)
	wallet.alignment = BoxContainer.ALIGNMENT_END
	header.add_child(wallet)
	coins_chip = _make_chip(UiKit.COIN, Color(1.4, 1.25, 0.7))
	wood_chip = _make_chip(UiKit.WOOD, Color(1.35, 1.1, 0.8))
	flowers_chip = _make_chip(UiKit.FLOWER, Color(1.4, 0.8, 0.85))
	wallet.add_child(coins_chip)
	wallet.add_child(wood_chip)
	wallet.add_child(flowers_chip)

	close_button = Button.new()
	close_button.name = "CloseButton"
	close_button.text = "X"
	close_button.custom_minimum_size = Vector2(74, 74)
	close_button.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	MetaStyle.style_button(close_button, MetaStyle.RED, 34, 37)
	for st in ["normal", "hover", "pressed", "disabled"]:
		var sb := close_button.get_theme_stylebox(st) as StyleBoxFlat
		if sb:
			sb.content_margin_left = 0
			sb.content_margin_right = 0
	close_button.pressed.connect(close)
	header.add_child(close_button)

	fx = UiFx.new()
	fx.name = "Fx"
	root.add_child(fx)
	root.resized.connect(_center_panel)


## v0.9 PAD: `scroll` follows the keyboard / pad focus like follow_focus, but keeps
## `margin` px around the focused control in view (card tags and section titles).
func keep_focus_visible(scroll: ScrollContainer, margin: float = 64.0) -> void:
	scroll.follow_focus = false
	_focus_scrolls.append([scroll, margin])
	var vp := get_viewport()
	if vp and not vp.gui_focus_changed.is_connected(_on_gui_focus_changed):
		vp.gui_focus_changed.connect(_on_gui_focus_changed)


func _on_gui_focus_changed(control: Control) -> void:
	if not visible or control == null:
		return
	for entry: Array in _focus_scrolls:
		var sc: ScrollContainer = entry[0]
		if not is_instance_valid(sc) or not sc.is_ancestor_of(control):
			continue
		var m: float = entry[1]
		var view := sc.get_global_rect()
		var r := control.get_global_rect()
		if sc.vertical_scroll_mode != ScrollContainer.SCROLL_MODE_DISABLED:
			var top := r.position.y - view.position.y - m
			var bottom := r.end.y - view.position.y + m
			if top < 0.0:
				sc.scroll_vertical += floori(top)
			elif bottom > view.size.y:
				sc.scroll_vertical += ceili(minf(bottom - view.size.y, top))
		if sc.horizontal_scroll_mode != ScrollContainer.SCROLL_MODE_DISABLED:
			var left := r.position.x - view.position.x - m
			var right := r.end.x - view.position.x + m
			if left < 0.0:
				sc.scroll_horizontal += floori(left)
			elif right > view.size.x:
				sc.scroll_horizontal += ceili(minf(right - view.size.x, left))


## Keeps the panel in the middle of the canvas (taller on 16:10, wider on 21:9).
func _center_panel() -> void:
	if panel == null or root == null:
		return
	var area := root.size if root.size.x > 0.0 else panel_rect.end + panel_rect.position
	var pos := ((area - panel_rect.size) / 2.0).floor().max(Vector2.ZERO)
	# Offsets, not position / size: those store the CURRENT size, and while the menu is
	# hidden its minimum can be a stale, too-tall one. With the offsets the panel keeps
	# the designed rect and only grows while its content really needs more.
	panel.offset_left = pos.x
	panel.offset_top = pos.y
	panel.offset_right = pos.x + panel_rect.size.x
	panel.offset_bottom = pos.y + panel_rect.size.y


func _make_chip(icon: Texture2D, gain: Color) -> ResourceChip:
	var chip := ResourceChip.new()
	chip.icon = icon
	chip.icon_size = 44.0
	chip.font_size = 36
	chip.gain_color = gain
	return chip


func _draw_backdrop() -> void:
	var s := _backdrop.size
	_backdrop.draw_rect(Rect2(Vector2.ZERO, s), Color(0.03, 0.02, 0.04, 0.66))
	UiKit.draw_rays(_backdrop, s / 2.0, Rect2(Vector2.ZERO, s), _t * 0.05, Color(accent, 0.035), 18)


func _on_wallet_changed(_v: int) -> void:
	if visible:
		_sync_wallet(true)
		_refresh()


func _sync_wallet(animate: bool) -> void:
	if coins_chip == null or not coins_chip.is_node_ready():
		return
	coins_chip.set_value(GameState.coins, animate)
	wood_chip.set_value(GameState.wood, animate)
	flowers_chip.set_value(GameState.flowers, animate)


## Canvas position of a wallet chip's icon (coins fly from / to it).
func wallet_point(kind: StringName = &"coins") -> Vector2:
	var chip: Control = {&"coins": coins_chip, &"wood": wood_chip, &"flowers": flowers_chip}.get(kind, coins_chip)
	var r := chip.get_global_rect()
	return r.position + Vector2(34, r.size.y / 2.0)


## v0.9 PAD: footer button hints with glyphs, e.g. [[&"ui_accept", "buy"], [&"ui_cancel", "close"]]
## (see PromptBar). Follows the device the player uses.
static func prompt_bar(items: Array) -> PromptBar:
	var bar := PromptBar.make(items, 40.0, 24)
	bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return bar


## A small hint line of keycap-ish text for the footer.
static func hint_label(s: String) -> Label:
	var l := MetaStyle.label(s, 22, Color(1, 0.92, 0.8, 0.75), false, 5)
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	return l
