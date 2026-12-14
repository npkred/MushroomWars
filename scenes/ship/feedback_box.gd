extends CanvasLayer
## The F8 playtest feedback box (v0.9 SHIP; the Playtest autoload owns it, so it works
## on every screen). "How fun is it right now?" 1-5 + a free note. Pauses the game
## while open (and restores whatever pause state was there). Ctrl+Enter or SEND saves
## (Playtest.save_feedback), Esc or CANCEL closes. Mouse, keyboard and gamepad focus.

signal submitted(text: String, fun: int)
signal closed

const FUN_WORDS := ["Boring", "Meh", "OK", "Fun", "Great!"]
const FUN_COLORS := [Color(0.55, 0.5, 0.48), Color(0.85, 0.55, 0.3), Color(0.95, 0.78, 0.25),
	Color(0.5, 0.8, 0.3), Color(0.3, 0.85, 0.45)]

## 0 = not picked yet, else 1..5.
var fun: int = 0
var text_edit: TextEdit
var fun_buttons: Array[Button] = []
var send_button: Button
var cancel_button: Button
var status_label: Label

var _was_paused: bool = false
var _panel: PanelContainer


func _ready() -> void:
	layer = 30
	process_mode = Node.PROCESS_MODE_ALWAYS
	visible = false
	_build()


func open() -> void:
	if visible:
		return
	_was_paused = get_tree().paused
	get_tree().paused = true
	visible = true
	fun = 0
	text_edit.text = ""
	status_label.text = "Saved on this computer (%s). Thanks!" % ProjectSettings.globalize_path(Playtest.log_dir)
	_refresh_fun()
	text_edit.grab_focus()
	_panel.pivot_offset = _panel.size / 2.0
	_panel.scale = Vector2(0.85, 0.85)
	create_tween().tween_property(_panel, "scale", Vector2.ONE, 0.18).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


func close() -> void:
	if not visible:
		return
	visible = false
	get_tree().paused = _was_paused
	closed.emit()


## Saves the note (needs a score or some text). Returns true when it was sent.
func submit() -> bool:
	var text := text_edit.text.strip_edges()
	if text == "" and fun == 0:
		status_label.text = "Pick a score or write a line first."
		return false
	submitted.emit(text, fun)
	close()
	return true


func pick_fun(value: int) -> void:
	fun = clampi(value, 0, 5)
	_refresh_fun()


func _input(event: InputEvent) -> void:
	if not visible:
		return
	var key := event as InputEventKey
	if event.is_action_pressed("ui_cancel") or (key and key.pressed and key.keycode == KEY_ESCAPE):
		close()
		get_viewport().set_input_as_handled()
		return
	if key and key.pressed and not key.echo and key.keycode in [KEY_ENTER, KEY_KP_ENTER] and key.ctrl_pressed:
		submit()
		get_viewport().set_input_as_handled()


func _build() -> void:
	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.55)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	dim.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(dim)
	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(center)
	_panel = PanelContainer.new()
	_panel.add_theme_stylebox_override("panel", MetaStyle.panel_box(MetaStyle.GOLD.darkened(0.25), Color(0.14, 0.1, 0.08, 0.98), 24, 5))
	_panel.custom_minimum_size = Vector2(900, 0)
	center.add_child(_panel)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 14)
	_panel.add_child(v)

	var title := MetaStyle.label("PLAYTEST FEEDBACK", 44, MetaStyle.GOLD, true, 9)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(title)
	v.add_child(MetaStyle.label("How fun is it right now?", 28, MetaStyle.CREAM, false, 6))
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	v.add_child(row)
	for i in 5:
		var b := MetaStyle.make_button("%d  %s" % [i + 1, tr(FUN_WORDS[i])], FUN_COLORS[i], 24, Vector2(158, 64))
		b.name = "Fun%d" % (i + 1)
		b.pressed.connect(pick_fun.bind(i + 1))
		row.add_child(b)
		fun_buttons.append(b)

	v.add_child(MetaStyle.label("What happened? Confusing, too hard, too easy, boring, great?", 24, MetaStyle.CREAM, false, 5))
	text_edit = TextEdit.new()
	text_edit.name = "Note"
	text_edit.custom_minimum_size = Vector2(0, 190)
	text_edit.wrap_mode = TextEdit.LINE_WRAPPING_BOUNDARY
	text_edit.placeholder_text = "e.g. Night 2: the gunners killed me before I saw them."
	text_edit.add_theme_font_override("font", MetaStyle.BODY_FONT)
	text_edit.add_theme_font_size_override("font_size", 26)
	text_edit.set("tab_input_mode", false)  # Tab moves focus on (Godot 4.4+)
	v.add_child(text_edit)

	var buttons := HBoxContainer.new()
	buttons.add_theme_constant_override("separation", 20)
	buttons.alignment = BoxContainer.ALIGNMENT_CENTER
	v.add_child(buttons)
	send_button = MetaStyle.make_button("SEND  (Ctrl+Enter)", MetaStyle.GREEN, 30, Vector2(340, 72))
	send_button.name = "Send"
	send_button.pressed.connect(submit)
	buttons.add_child(send_button)
	cancel_button = MetaStyle.make_button("CANCEL  (Esc)", MetaStyle.RED, 30, Vector2(280, 72))
	cancel_button.name = "Cancel"
	cancel_button.pressed.connect(close)
	buttons.add_child(cancel_button)
	status_label = MetaStyle.label("", 20, Color(1, 0.94, 0.84, 0.8), false, 4)
	status_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	status_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	status_label.custom_minimum_size = Vector2(840, 0)
	v.add_child(status_label)
	# Focus loop: note -> scores -> send -> cancel (gamepads: D-pad / A).
	text_edit.focus_next = fun_buttons[0].get_path()
	fun_buttons[0].focus_neighbor_top = text_edit.get_path()
	for b in fun_buttons:
		b.focus_neighbor_bottom = send_button.get_path()
	send_button.focus_neighbor_top = fun_buttons[2].get_path()
	cancel_button.focus_neighbor_top = fun_buttons[4].get_path()


func _refresh_fun() -> void:
	for i in fun_buttons.size():
		var b := fun_buttons[i]
		var chosen := fun == i + 1
		b.modulate = Color.WHITE if (fun == 0 or chosen) else Color(1, 1, 1, 0.45)
		b.text = ("> %d  %s <" if chosen else "%d  %s") % [i + 1, tr(FUN_WORDS[i])]
