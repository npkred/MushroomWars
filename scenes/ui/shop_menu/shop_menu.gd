extends CanvasLayer
## Shop window: sell flowers, buy House / Farm / Mushroom upgrades.
## Opens from the SHOP tower (Events.open_shop_requested). Pauses the game.
## Upgrade rows are generated from UpgradeCatalog, so new upgrades appear
## automatically once they are in the catalog.

@onready var sell_label: Label = %SellLabel
@onready var sell_button: Button = %SellButton
@onready var coins_label: Label = %ShopCoinsLabel
@onready var close_button: Button = %CloseButton
@onready var lists := {
	UpgradeData.Category.HOUSE: %HouseList,
	UpgradeData.Category.FARM: %FarmList,
	UpgradeData.Category.PLAYER: %PlayerList,
}


func _ready() -> void:
	hide()
	Events.open_shop_requested.connect(open)
	Events.coins_changed.connect(func(_v: int) -> void: _refresh())
	Events.flowers_changed.connect(func(_v: int) -> void: _refresh())
	sell_button.pressed.connect(_on_sell_pressed)
	close_button.pressed.connect(close)


func open() -> void:
	_refresh()
	show()
	get_tree().paused = true
	close_button.grab_focus()


func close() -> void:
	hide()
	get_tree().paused = false


func _unhandled_input(event: InputEvent) -> void:
	if visible and event.is_action_pressed("pause"):
		close()
		get_viewport().set_input_as_handled()


func _refresh() -> void:
	if not is_node_ready():
		return
	coins_label.text = "Coins: %d" % GameState.coins
	var price := GameState.get_flower_price()
	sell_label.text = "You have %d flowers  (%d coins each)" % [GameState.flowers, price]
	sell_button.text = "Sell all (+%d)" % (GameState.flowers * price)
	sell_button.disabled = GameState.flowers == 0
	for category in lists:
		var list: VBoxContainer = lists[category]
		for child in list.get_children():
			child.queue_free()
		for data in UpgradeCatalog.get_by_category(category):
			list.add_child(_make_row(data))


func _make_row(data: UpgradeData) -> Control:
	var level := GameState.get_upgrade_level(data.id)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 16)

	var info := VBoxContainer.new()
	info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var title := Label.new()
	title.text = "%s   Lv %d/%d" % [data.display_name, level, data.max_level]
	var desc := Label.new()
	desc.text = data.description
	desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	desc.custom_minimum_size.x = 560
	desc.add_theme_font_size_override("font_size", 20)
	desc.modulate = Color(1, 1, 1, 0.8)
	info.add_child(title)
	info.add_child(desc)
	row.add_child(info)

	var buy := Button.new()
	buy.custom_minimum_size = Vector2(240, 56)
	buy.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	if GameState.is_upgrade_maxed(data.id):
		buy.text = "MAXED"
		buy.disabled = true
	else:
		var cost := GameState.get_upgrade_cost(data.id)
		buy.text = "Buy - %d coins" % cost
		buy.disabled = GameState.coins < cost
		buy.pressed.connect(_on_buy_pressed.bind(data.id))
	row.add_child(buy)
	return row


func _on_sell_pressed() -> void:
	var earned := GameState.sell_all_flowers()
	Events.show_message.emit("Sold flowers for %d coins!" % earned)


func _on_buy_pressed(id: StringName) -> void:
	if GameState.buy_upgrade(id):
		Events.show_message.emit("Bought %s!" % UpgradeCatalog.get_by_id(id).display_name)
	_refresh()
