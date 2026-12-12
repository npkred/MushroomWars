extends CanvasLayer
## Village build menu: opens when you press E on an empty BuildSite
## (Events.open_build_menu_requested). Lists every building in BuildingCatalog
## with its coin + wood cost; Build calls GameState.build(). Pauses the game.
## The UI is made in code (rows come from data anyway) and uses the game theme.

var _site_id: String = ""
var _list: VBoxContainer
var _resources: Label
var _close: Button


func _ready() -> void:
	_build_ui()
	hide()
	Events.open_build_menu_requested.connect(open)
	Events.coins_changed.connect(func(_v: int) -> void: _refresh())
	Events.wood_changed.connect(func(_v: int) -> void: _refresh())


func open(site_id: String) -> void:
	_site_id = site_id
	_refresh()
	show()
	get_tree().paused = true
	_close.grab_focus()


func close() -> void:
	hide()
	get_tree().paused = false


func _unhandled_input(event: InputEvent) -> void:
	if visible and event.is_action_pressed("pause"):
		close()
		get_viewport().set_input_as_handled()


func _build_ui() -> void:
	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.5)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(dim)
	var panel := PanelContainer.new()
	panel.set_anchors_preset(Control.PRESET_CENTER)
	panel.offset_left = -560
	panel.offset_right = 560
	panel.offset_top = -380
	panel.offset_bottom = 380
	add_child(panel)
	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 16)
	panel.add_child(vbox)
	var header := HBoxContainer.new()
	vbox.add_child(header)
	var title := Label.new()
	title.text = "BUILD IN YOUR VILLAGE"
	title.add_theme_font_size_override("font_size", 40)
	title.add_theme_color_override("font_color", Color(0.55, 0.85, 0.4))
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(title)
	_resources = Label.new()
	header.add_child(_resources)
	var hint := Label.new()
	hint.text = "Huts come with a mushroom helper. Chop trees for wood (E on a tree)."
	hint.modulate = Color(1, 1, 1, 0.8)
	vbox.add_child(hint)
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	vbox.add_child(scroll)
	_list = VBoxContainer.new()
	_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_list.add_theme_constant_override("separation", 14)
	scroll.add_child(_list)
	_close = Button.new()
	_close.text = "Close  (Esc)"
	_close.custom_minimum_size.y = 56
	_close.pressed.connect(close)
	vbox.add_child(_close)


func _refresh() -> void:
	if _list == null:
		return
	_resources.text = "Coins: %d   Wood: %d" % [GameState.coins, GameState.wood]
	for child in _list.get_children():
		child.queue_free()
	for data in BuildingCatalog.all():
		_list.add_child(_make_row(data))


func _make_row(data: BuildingData) -> Control:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 16)
	var icon := TextureRect.new()
	icon.texture = data.texture
	icon.custom_minimum_size = Vector2(110, 100)
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	row.add_child(icon)

	var info := VBoxContainer.new()
	info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var name_label := Label.new()
	var owned := GameState.count_buildings(data.id)
	name_label.text = "%s   %d coins + %d wood%s" % [data.display_name, data.coin_cost, data.wood_cost,
		"   (you have %d)" % owned if owned > 0 else ""]
	var desc := Label.new()
	desc.text = data.description
	desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	desc.custom_minimum_size.x = 520
	desc.add_theme_font_size_override("font_size", 20)
	desc.modulate = Color(1, 1, 1, 0.8)
	info.add_child(name_label)
	info.add_child(desc)
	row.add_child(info)

	var button := Button.new()
	button.custom_minimum_size = Vector2(240, 56)
	button.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var problem := GameState.get_build_problem(data.id)
	button.text = "Build" if problem == "" else problem
	button.disabled = problem != ""
	button.pressed.connect(_on_build_pressed.bind(data.id))
	row.add_child(button)
	return row


func _on_build_pressed(id: StringName) -> void:
	if GameState.build(_site_id, id):
		Events.show_message.emit("Built a %s!" % BuildingCatalog.get_by_id(id).display_name)
		close()
	else:
		_refresh()
