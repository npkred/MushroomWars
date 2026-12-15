class_name SaveSlotsPanel
extends Control
## v0.10 SAVE: the SAVE SLOTS panel of the title screen. One card per save slot
## (SaveManager, GameConfig.SAVE_SLOTS): where the run stands (night / goal, grudge,
## coins, WON) or EMPTY, with CONTINUE, NEW RUN and DELETE. DELETE and a NEW RUN over a
## saved run ask first (the question starts on KEEP IT). The panel only deletes files
## itself; picking a slot is told to the title screen (`continue_picked`,
## `new_run_picked`), which loads the save or opens the NEW RUN panel for that slot.
## BACK / Esc / B closes it (`closed`). Keyboard + gamepad: focus starts on the current
## slot's main button; every action is a Button.

signal continue_picked(slot: int)
signal new_run_picked(slot: int)
signal closed

const CARD_SIZE := Vector2(400, 0)

## One per slot: {slot, used, info, box, lines, continue_button, new_button, delete_button}.
var cards: Array[Dictionary] = []
## The open question box (null = none).
var confirm: Control = null

var _back: BouncyButton
var _question: Dictionary = {}
var _done: bool = false


static func create() -> SaveSlotsPanel:
	var panel := SaveSlotsPanel.new()
	panel.name = "SaveSlotsPanel"
	return panel


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	process_mode = Node.PROCESS_MODE_ALWAYS
	_build()
	refresh()
	modulate.a = 0.0
	var tw := create_tween()
	tw.tween_property(self, "modulate:a", 1.0, 0.18)
	_focus_slot.call_deferred(SaveManager.current_slot)


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Color(0.05, 0.03, 0.05, 0.9))


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("pause") or event.is_action_pressed("ui_cancel"):
		if confirm != null:
			answer(false)
		else:
			close()
		get_viewport().set_input_as_handled()


func close() -> void:
	if _done:
		return
	_done = true
	UiKit.cue(&"ui_close")
	closed.emit()
	queue_free()


# --- Actions -----------------------------------------------------------------------------

func pick_continue(slot: int) -> void:
	if _done or confirm != null or not SaveManager.has_save(slot):
		return
	_done = true
	UiKit.cue(&"ui_buy")
	continue_picked.emit(slot)
	queue_free()


## A new run in `slot`. A slot that holds a run asks first.
func pick_new_run(slot: int) -> void:
	if _done or confirm != null:
		return
	if SaveManager.has_save(slot):
		_ask(slot, &"new_run")
		return
	_start_new_run(slot)


func ask_delete(slot: int) -> void:
	if _done or confirm != null or not SaveManager.has_save(slot):
		return
	_ask(slot, &"delete")


## Answers the open question: true = do it (DELETE / NEW RUN), false = KEEP IT.
func answer(yes: bool) -> void:
	if confirm == null:
		return
	var slot: int = _question.slot
	var what: StringName = _question.what
	confirm.queue_free()
	confirm = null
	_question = {}
	if yes and what == &"new_run":
		_start_new_run(slot)
		return
	if yes:
		SaveManager.delete_save(slot)
		UiKit.cue(&"ui_buy")
		refresh()
	else:
		UiKit.cue(&"ui_close")
	_focus_slot(slot)


func _start_new_run(slot: int) -> void:
	_done = true
	new_run_picked.emit(slot)
	queue_free()


# --- Build ---------------------------------------------------------------------------------

func _build() -> void:
	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(center)
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", MetaStyle.panel_box(MetaStyle.GOLD.darkened(0.35), Color(0.14, 0.1, 0.08, 0.98), 28, 6))
	center.add_child(panel)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 18)
	panel.add_child(column)
	var title := MetaStyle.label("SAVE SLOTS", 72, MetaStyle.GOLD, true, 14)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	column.add_child(title)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 22)
	column.add_child(row)
	for slot in range(1, GameConfig.SAVE_SLOTS + 1):
		row.add_child(_build_card(slot))
	_back = MetaStyle.make_button("BACK", MetaStyle.RED, 36, Vector2(240, 84))
	_back.name = "BackButton"
	_back.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_back.pressed.connect(close)
	column.add_child(_back)


func _build_card(slot: int) -> Control:
	var box := PanelContainer.new()
	box.name = "Slot%d" % slot
	box.custom_minimum_size = CARD_SIZE
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 8)
	box.add_child(v)
	var head := MetaStyle.label(tr("SLOT %d") % slot, 40, Color.WHITE, true, 10)
	head.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(head)
	var lines: Array[Label] = []
	for spec in [[30, MetaStyle.GOLD, true], [22, MetaStyle.CREAM, false], [20, Color(1, 0.94, 0.84, 0.7), false]]:
		var line := MetaStyle.label("", spec[0], spec[1], spec[2], 6)
		line.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		line.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		line.custom_minimum_size = Vector2(CARD_SIZE.x - 60, 34)
		v.add_child(line)
		lines.append(line)
	var go := MetaStyle.make_button("CONTINUE", MetaStyle.GREEN, 40, Vector2(0, 92))
	go.name = "ContinueButton"
	go.pressed.connect(pick_continue.bind(slot))
	v.add_child(go)
	var fresh := MetaStyle.make_button("NEW RUN", MetaStyle.WOOD.lightened(0.15), 30, Vector2(0, 66))
	fresh.name = "NewRunButton"
	fresh.pressed.connect(pick_new_run.bind(slot))
	v.add_child(fresh)
	var delete := MetaStyle.make_button("DELETE", MetaStyle.RED.darkened(0.15), 24, Vector2(0, 54))
	delete.name = "DeleteButton"
	delete.pressed.connect(ask_delete.bind(slot))
	v.add_child(delete)
	cards.append({"slot": slot, "used": false, "info": {}, "box": box, "lines": lines,
		"continue_button": go, "new_button": fresh, "delete_button": delete})
	return box


## Reads the slots again and fills the cards.
func refresh() -> void:
	for card in cards:
		var slot: int = card.slot
		var info: Dictionary = SaveManager.peek_save(slot)
		var used := not info.is_empty()
		var current := slot == SaveManager.current_slot
		card.used = used
		card.info = info
		var frame := MetaStyle.GOLD if current and used else (MetaStyle.WOOD if used else Color(0.3, 0.26, 0.24))
		(card.box as PanelContainer).add_theme_stylebox_override("panel",
			MetaStyle.panel_box(frame, Color(0.2, 0.14, 0.1, 0.95) if used else Color(0.12, 0.1, 0.1, 0.9), 20, 5))
		var lines: Array[Label] = card.lines
		if used:
			lines[0].text = "WON" if bool(info.won) else tr("Night %d / %d") % [mini(int(info.day), int(info.nights)), int(info.nights)]
			lines[1].text = _details(info)
			lines[2].text = String(info.saved_at).replace("T", "  ").left(17)
		else:
			lines[0].text = "EMPTY"
			lines[1].text = "No run saved here yet."
			lines[2].text = ""
		lines[0].add_theme_color_override("font_color", MetaStyle.GOLD if used else Color(1, 1, 1, 0.45))
		(card.continue_button as Button).visible = used
		(card.delete_button as Button).visible = used
		MetaStyle.style_button(card.new_button, MetaStyle.WOOD.lightened(0.15) if used else MetaStyle.GREEN, 30)


## "Day 4  -  grudge 3  -  230 coins" (the grudge only when there is one).
func _details(info: Dictionary) -> String:
	var text := tr("Day %d") % int(info.day)
	if int(info.grudge) > 0:
		text += String(tr("  -  grudge %d")) % int(info.grudge)
	return text + String(tr("  -  %d coins")) % int(info.coins)


func _focus_slot(slot: int) -> void:
	if _done or not is_inside_tree():
		return
	for card in cards:
		if card.slot == slot:
			var button: Button = card.continue_button if card.used else card.new_button
			button.grab_focus()
			return
	_back.grab_focus()


# --- The question ("sure?") ------------------------------------------------------------------

func _ask(slot: int, what: StringName) -> void:
	_question = {"slot": slot, "what": what}
	UiKit.cue(&"ui_open")
	confirm = Control.new()
	confirm.name = "Confirm"
	confirm.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	confirm.mouse_filter = Control.MOUSE_FILTER_STOP
	confirm.draw.connect(func() -> void: confirm.draw_rect(Rect2(Vector2.ZERO, confirm.size), Color(0, 0, 0, 0.6)))
	add_child(confirm)
	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	confirm.add_child(center)
	var box := PanelContainer.new()
	box.add_theme_stylebox_override("panel", MetaStyle.panel_box(MetaStyle.RED.darkened(0.2), Color(0.16, 0.08, 0.07, 0.99), 24, 6))
	center.add_child(box)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 16)
	box.add_child(v)
	var deleting := what == &"delete"
	var head := MetaStyle.label((tr("DELETE SLOT %d?") if deleting else tr("NEW RUN IN SLOT %d?")) % slot, 52, Color.WHITE, true, 12)
	head.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(head)
	var info: Dictionary = SaveManager.peek_save(slot)
	var body := MetaStyle.label(tr("The run saved here is gone for good: %s") % _details(info), 26, MetaStyle.CREAM, false, 6)
	body.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	body.custom_minimum_size = Vector2(760, 0)
	v.add_child(body)
	var buttons := HBoxContainer.new()
	buttons.alignment = BoxContainer.ALIGNMENT_CENTER
	buttons.add_theme_constant_override("separation", 30)
	v.add_child(buttons)
	var keep := MetaStyle.make_button("KEEP IT", MetaStyle.GREEN, 40, Vector2(320, 92))
	keep.name = "KeepButton"
	keep.pressed.connect(answer.bind(false))
	buttons.add_child(keep)
	var yes := MetaStyle.make_button("DELETE" if deleting else "NEW RUN", MetaStyle.RED, 40, Vector2(320, 92))
	yes.name = "YesButton"
	yes.pressed.connect(answer.bind(true))
	buttons.add_child(yes)
	# The focus stays inside the question.
	for pair in [[keep, yes], [yes, keep]]:
		var a: Button = pair[0]
		var b: Button = pair[1]
		for side in [SIDE_LEFT, SIDE_RIGHT]:
			a.set_focus_neighbor(side, a.get_path_to(b))
		for side in [SIDE_TOP, SIDE_BOTTOM]:
			a.set_focus_neighbor(side, a.get_path_to(a))
		a.focus_next = a.get_path_to(b)
		a.focus_previous = a.get_path_to(b)
	keep.grab_focus.call_deferred()
