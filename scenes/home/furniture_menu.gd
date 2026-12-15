class_name FurnitureMenu
extends GameMenu
## v0.10 [HOME] the mail-order furniture catalog (the book on the table in your house).
## One card per piece the catalog sells (FurnitureCatalog, starters are not listed):
##   not owned  BUY for coins (+ wood): the piece appears on its spot in the room.
##   owned      press once: the card asks "SELL FOR n?"; press again: it is sold for
##              GameConfig.HOME_SELL_REFUND of its price and leaves the room.
## The header shows your comfort and what it gives (GameState: max health, chest size).
## Made by HomeRoom on first use; pauses the game while open (GameMenu).

const CARD_SIZE := Vector2(300, 430)
const CARDS_PER_ROW := 5
const KIND_ACCENTS := {&"floor": Color(0.95, 0.45, 0.5), &"rug": Color(1.0, 0.78, 0.25), &"wall": Color(0.45, 0.65, 1.0)}

var cards: Array[ItemCard] = []
var comfort_label: Label
var bonus_label: Label

## The owned piece whose card asks "SELL FOR n?" right now (&"" = none).
var _armed: StringName = &""


func _init() -> void:
	layer = 5
	title_text = "FURNITURE CATALOG"
	title_color = Color(1, 0.62, 0.55)
	accent = UiKit.accent(&"home")


func _ready() -> void:
	super()
	Events.home_changed.connect(func() -> void:
		if visible:
			_refresh())


func open_menu() -> void:
	if not visible:
		_armed = &""
	super()


func get_card(id: StringName) -> ItemCard:
	for card in cards:
		if card.spec.get("id") == id:
			return card
	return null


func _build_content(b: VBoxContainer) -> void:
	var info := HBoxContainer.new()
	info.add_theme_constant_override("separation", 14)
	b.add_child(info)
	var star := TextureRect.new()
	star.texture = UiKit.STAR
	star.custom_minimum_size = Vector2(52, 52)
	star.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	star.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	info.add_child(star)
	comfort_label = MetaStyle.label("COMFORT 0", 36, UiKit.GOLD, true, 8)
	comfort_label.name = "Comfort"
	comfort_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	info.add_child(comfort_label)
	bonus_label = MetaStyle.label("", 24, Color(1, 0.92, 0.8, 0.85), false, 5)
	bonus_label.name = "Bonus"
	bonus_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	bonus_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	bonus_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	info.add_child(bonus_label)

	var stage_panel := PanelContainer.new()
	stage_panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var sb := UiKit.sub_panel(Color(0.19, 0.14, 0.11, 0.97), 22)
	sb.content_margin_top = 14
	stage_panel.add_theme_stylebox_override("panel", sb)
	b.add_child(stage_panel)
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	stage_panel.add_child(scroll)
	keep_focus_visible(scroll, 64.0)
	var pad := MarginContainer.new()
	pad.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	for side in ["left", "right", "top", "bottom"]:
		pad.add_theme_constant_override("margin_" + side, 14)
	scroll.add_child(pad)
	var rows := VBoxContainer.new()
	rows.add_theme_constant_override("separation", 26)
	pad.add_child(rows)
	var row: HBoxContainer = null
	for id in FurnitureCatalog.get_ids(false):
		if row == null or row.get_child_count() >= CARDS_PER_ROW:
			row = HBoxContainer.new()
			row.alignment = BoxContainer.ALIGNMENT_CENTER
			row.add_theme_constant_override("separation", 24)
			rows.add_child(row)
		var card := ItemCard.new()
		card.name = "Card_%s" % id
		card.custom_minimum_size = CARD_SIZE
		card.art_height = 190.0
		card.set_spec(_spec_for(FurnitureCatalog.get_piece(id)))
		card.pressed.connect(_on_card_pressed.bind(card))
		card.hovered.connect(_on_card_hovered)
		row.add_child(card)
		cards.append(card)
	var prompts := GameMenu.prompt_bar([[&"ui_nav", "pick"], [&"ui_accept", "buy / sell"], [&"ui_cancel", "close"]])
	prompts.name = "Prompts"
	b.add_child(prompts)


func _focus_default() -> void:
	if not cards.is_empty() and cards[0].is_inside_tree():
		cards[0].grab_focus()
	else:
		super()


func _refresh() -> void:
	if comfort_label == null:
		return
	comfort_label.text = tr("COMFORT %d / %d") % [GameState.get_home_comfort(), FurnitureCatalog.get_max_comfort()]
	bonus_label.text = tr("+%d max health. The flower chest holds %d.") % [GameState.get_comfort_max_hp(), GameState.get_chest_capacity()]
	for card in cards:
		card.set_spec(_spec_for(FurnitureCatalog.get_piece(card.spec.get("id"))))


func _spec_for(piece: Dictionary) -> Dictionary:
	var id: StringName = piece.id
	var cost: Vector2i = piece.cost
	var s := {
		"id": id, "title": piece.name, "desc": piece.desc, "desc_lines": 2,
		"tag": FurnitureCatalog.KIND_NAMES.get(piece.kind, "FLOOR"), "accent": KIND_ACCENTS.get(piece.kind, UiKit.GOLD),
		"art": FurnitureCatalog.get_texture(piece), "art_scale": 0.85,
		"price": cost, "ok_coins": GameState.coins >= cost.x, "ok_wood": GameState.wood >= cost.y,
		"info": [[UiKit.STAR, tr("COMFORT +%d") % int(piece.comfort)]], "state": &"buy",
	}
	if GameState.owns_furniture(id):
		var refund := GameState.get_furniture_sell_price(id)
		if _armed == id:
			s.state = &"equip"
			s.button = tr("SELL FOR %d?") % refund.x if refund.y <= 0 else tr("SELL: %d + %d WOOD?") % [refund.x, refund.y]
		else:
			s.state = &"owned"
			s.button = "IN YOUR HOUSE"
	return s


func _on_card_hovered(card: ItemCard) -> void:
	if _armed != &"" and card.spec.get("id") != _armed:
		_armed = &""
		_refresh()


func _on_card_pressed(card: ItemCard) -> void:
	var id: StringName = card.spec.get("id")
	var piece := FurnitureCatalog.get_piece(id)
	if GameState.owns_furniture(id):
		if _armed != id:
			_armed = id
			UiKit.cue(&"ui_tab")
			_refresh()
			return
		_armed = &""
		var refund := GameState.get_furniture_sell_price(id)
		if not GameState.sell_furniture(id):
			card.deny()
			UiKit.cue(&"ui_deny")
			return
		card.bounce(0.7)
		card.stamp("SOLD!", UiKit.GOLD)
		UiKit.cue(&"furniture_sold")
		fx.fly(card.get_footer_center(), wallet_point(&"coins"), clampi(refund.x / 8, 3, 12), UiKit.COIN)
		Events.show_message.emit(tr("%s sold.") % tr(String(piece.name)))
		_refresh()
		return
	var problem := GameState.get_furniture_problem(id)
	var cost: Vector2i = piece.cost
	if problem != "" or not GameState.buy_furniture(id):
		card.deny()
		UiKit.cue(&"ui_deny")
		var short := problem.to_upper()
		if problem == "Not enough coins":
			short = tr("NEED %d MORE") % (cost.x - GameState.coins)
		elif problem == "Not enough wood":
			short = tr("NEED %d WOOD") % (cost.y - GameState.wood)
		fx.float_text(card.get_art_center(), short, UiKit.DENY, 30)
		return
	card.bounce(1.0)
	card.stamp("DELIVERED!", UiKit.OK)
	UiKit.cue(&"ui_buy")
	UiKit.cue(&"furniture_delivered")
	fx.fly(wallet_point(&"coins"), card.get_footer_center(), clampi(cost.x / 8, 4, 14), UiKit.COIN)
	if cost.y > 0:
		fx.fly(wallet_point(&"wood"), card.get_footer_center(), clampi(cost.y / 4, 3, 10), UiKit.WOOD)
	fx.burst(card.get_art_center(), Color(1, 0.8, 0.6), 18, 150.0)
	fx.float_text(card.get_art_center() + Vector2(0, -70), tr("COMFORT +%d") % int(piece.comfort), UiKit.GOLD, 34)
	Events.show_message.emit(tr("%s delivered! Comfort %d.") % [tr(String(piece.name)), GameState.get_home_comfort()])
	_refresh()
