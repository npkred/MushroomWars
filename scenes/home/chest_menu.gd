class_name ChestMenu
extends GameMenu
## v0.10 [HOME] the flower chest in your house: put flowers from your bag into the chest and
## take them out again (GameState.store_flowers() / take_flowers(); they wait there for a
## better price). The chest holds GameState.get_chest_capacity() flowers (grows with comfort).
## Made by HomeRoom on first use; pauses the game while open (GameMenu).

const CHEST_ART := preload("res://assets/sprites/home/hd/flower_chest_open.png")

var bag_label: Label
var chest_label: Label
var price_label: Label
var store_all_button: BouncyButton
var store_some_button: BouncyButton
var take_some_button: BouncyButton
var take_all_button: BouncyButton

var _bar: Control
var _chest_art: TextureRect


func _init() -> void:
	layer = 5
	title_text = "FLOWER CHEST"
	title_color = Color(1, 0.72, 0.78)
	accent = UiKit.accent(&"farm")
	panel_rect = Rect2(360, 190, 1200, 700)


func _ready() -> void:
	super()
	Events.home_changed.connect(func() -> void:
		if visible:
			_refresh())


func _build_content(b: VBoxContainer) -> void:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 26)
	row.size_flags_vertical = Control.SIZE_EXPAND_FILL
	b.add_child(row)
	bag_label = MetaStyle.label("0", 96, Color.WHITE, true, 16)
	bag_label.name = "Bag"
	row.add_child(_side("IN YOUR BAG", UiKit.FLOWER, bag_label, null))
	chest_label = MetaStyle.label("0 / 0", 72, Color.WHITE, true, 14)
	chest_label.name = "Chest"
	_bar = Control.new()
	_bar.custom_minimum_size = Vector2(0, 28)
	_bar.draw.connect(_draw_bar)
	var side := _side("IN THE CHEST", CHEST_ART, chest_label, _bar)
	row.add_child(side)

	price_label = MetaStyle.label("", 24, Color(1, 0.92, 0.8, 0.85), false, 5)
	price_label.name = "Price"
	price_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	b.add_child(price_label)

	var buttons := HBoxContainer.new()
	buttons.name = "Buttons"
	buttons.alignment = BoxContainer.ALIGNMENT_CENTER
	buttons.add_theme_constant_override("separation", 18)
	b.add_child(buttons)
	var step := GameConfig.HOME_CHEST_STEP
	store_all_button = _button(buttons, "StoreAll", "STORE ALL", MetaStyle.GREEN, func() -> void: _store(GameState.flowers))
	store_some_button = _button(buttons, "StoreSome", tr("STORE %d") % step, MetaStyle.GREEN, func() -> void: _store(step))
	take_some_button = _button(buttons, "TakeSome", tr("TAKE %d") % step, MetaStyle.BLUE, func() -> void: _take(step))
	take_all_button = _button(buttons, "TakeAll", "TAKE ALL", MetaStyle.BLUE, func() -> void: _take(GameState.get_chest_flowers()))
	var prompts := GameMenu.prompt_bar([[&"ui_nav", "pick"], [&"ui_accept", "store / take"], [&"ui_cancel", "close"]])
	prompts.name = "Prompts"
	b.add_child(prompts)


## One half of the menu: a caption, a picture, a big number (and the capacity bar).
func _side(caption: String, art: Texture2D, number: Label, extra: Control) -> Control:
	var panel := PanelContainer.new()
	panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	panel.add_theme_stylebox_override("panel", UiKit.sub_panel())
	var box := VBoxContainer.new()
	box.alignment = BoxContainer.ALIGNMENT_CENTER
	box.add_theme_constant_override("separation", 6)
	panel.add_child(box)
	var title := MetaStyle.label(caption, 30, UiKit.GOLD, true, 7)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(title)
	var pic := TextureRect.new()
	pic.texture = art
	pic.custom_minimum_size = Vector2(0, 150)
	pic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	pic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	box.add_child(pic)
	if art == CHEST_ART:
		_chest_art = pic
	number.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(number)
	if extra:
		box.add_child(extra)
	return panel


func _button(parent: Control, node_name: String, text: String, color: Color, action: Callable) -> BouncyButton:
	var button := MetaStyle.make_button(text, color, 32, Vector2(250, 84))
	button.name = node_name
	button.pressed.connect(action)
	parent.add_child(button)
	return button


func _focus_default() -> void:
	var button := store_all_button if GameState.flowers > 0 or GameState.get_chest_flowers() <= 0 else take_all_button
	if button and button.is_inside_tree():
		button.grab_focus()


func _refresh() -> void:
	if bag_label == null:
		return
	var held := GameState.get_chest_flowers()
	var price := GameState.get_flower_price()
	bag_label.text = str(GameState.flowers)
	chest_label.text = "%d / %d" % [held, GameState.get_chest_capacity()]
	price_label.text = tr("Flowers in the chest wait for a better price. Today: %d coins each, the chest is worth %d.") % [price, held * price]
	_bar.queue_redraw()


func _draw_bar() -> void:
	var capacity := maxi(1, GameState.get_chest_capacity())
	var r := Rect2(Vector2(30, 2), Vector2(_bar.size.x - 60, _bar.size.y - 4))
	UiKit.draw_bar(_bar, r, float(GameState.get_chest_flowers()) / capacity, Color(0.95, 0.45, 0.6))


func _store(amount: int) -> void:
	var moved := GameState.store_flowers(amount)
	if moved <= 0:
		_no(store_all_button, "Nothing to store" if GameState.flowers <= 0 else "The chest is full")
		return
	UiKit.cue(&"chest_store")
	fx.fly(wallet_point(&"flowers"), _chest_point(), clampi(moved / 2, 3, 12), UiKit.FLOWER)
	_refresh()


func _take(amount: int) -> void:
	var moved := GameState.take_flowers(amount)
	if moved <= 0:
		_no(take_all_button, "The chest is empty")
		return
	UiKit.cue(&"chest_take")
	fx.fly(_chest_point(), wallet_point(&"flowers"), clampi(moved / 2, 3, 12), UiKit.FLOWER)
	_refresh()


func _no(button: BouncyButton, why: String) -> void:
	UiKit.cue(&"ui_deny")
	fx.float_text(button.get_global_rect().get_center() + Vector2(0, -70), why, UiKit.DENY, 30)


func _chest_point() -> Vector2:
	return _chest_art.get_global_rect().get_center() if _chest_art else panel.get_global_rect().get_center()
