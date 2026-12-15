class_name TownBoard
extends GameMenu
## v0.10 TOWN: the town's menu (a child of the TownArea slot scene, canvas layer 5), one page
## per place in the street; TownPlace opens its own with open_page():
##   &"market"   today's and tomorrow's flower price, what your flowers fetch, SELL ALL
##   &"quests"   the offers of the day (TAKE), your quests (HAND IN a delivery, DROP), trinkets
##   &"tinker"   the tinkerer's wares (BUY)
##   &"fortune"  pay for a reading: what tonight and tomorrow night bring, tomorrow's market
## It shows what TownDirector / GameState say and calls their functions; no rules here.
## The page is rebuilt on every change (coins, quests, town state); the focused button is
## found again by its name. `buttons` (name -> Button) is what tests and the pad focus use.

const ART_DIR := "res://assets/sprites/town/hd/"
const MOON := preload("res://assets/sprites/ui/icons/moon.png")
const GIFT := preload("res://assets/sprites/ui/icons/gift.png")
const CHECK := preload("res://assets/sprites/ui/icons/check.png")
const PAGES := {
	&"market": {"title": "MARKET BOARD", "color": Color(0.62, 0.95, 0.45), "art": "market_board"},
	&"quests": {"title": "QUEST BOARD", "color": Color(1.0, 0.82, 0.3), "art": "quest_board"},
	&"tinker": {"title": "THE TINKERER", "color": Color(1.0, 0.64, 0.32), "art": "tinker_stall"},
	&"fortune": {"title": "FORTUNE TELLER", "color": Color(0.82, 0.64, 1.0), "art": "fortune_tent"},
}
const GOOD := Color(0.55, 1.0, 0.45)
const POOR := Color(1.0, 0.45, 0.38)
const CARD := Color(0.2, 0.15, 0.12, 0.96)
const CARD_DARK := Color(0.15, 0.11, 0.1, 0.96)

var director: TownDirector
var page: StringName = &"market"
## name -> Button of the page shown now.
var buttons: Dictionary = {}

var _page_box: VBoxContainer
var _prompts: PromptBar


func _init() -> void:
	title_text = "TOWN"
	title_color = UiKit.GOLD
	accent = UiKit.GOLD
	panel_rect = Rect2(210, 96, 1500, 888)


func _ready() -> void:
	super()
	Events.quests_changed.connect(_on_changed)
	Events.town_changed.connect(_on_changed)
	Events.night_started.connect(func(_d: int) -> void: close())


func _build_content(b: VBoxContainer) -> void:
	_page_box = VBoxContainer.new()
	_page_box.name = "Page"
	_page_box.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_page_box.add_theme_constant_override("separation", 14)
	b.add_child(_page_box)
	_prompts = GameMenu.prompt_bar([[&"ui_nav", "pick"], [&"ui_accept", "choose"], [&"ui_cancel", "close"]])
	_prompts.name = "Prompts"
	b.add_child(_prompts)


## Shows the page of a place (pauses the game like every menu).
func open_page(kind: StringName) -> void:
	if not PAGES.has(kind) or director == null:
		return
	page = kind
	var def: Dictionary = PAGES[kind]
	accent = def.color
	title_label.text = def.title
	title_label.add_theme_color_override("font_color", def.color)
	panel.add_theme_stylebox_override("panel", UiKit.menu_panel(accent))
	if kind == &"quests":
		director.mark_board_seen()
	open_menu()


func _on_changed() -> void:
	if visible:
		_refresh()


func _focus_default() -> void:
	for key: String in buttons:
		var b := buttons[key] as Button
		if is_instance_valid(b) and not b.disabled and b.is_inside_tree():
			b.grab_focus()
			return
	super()


func _refresh() -> void:
	if _page_box == null or director == null:
		return
	var focused := get_viewport().gui_get_focus_owner() if is_inside_tree() else null
	var keep := String(focused.name) if focused and _page_box.is_ancestor_of(focused) else ""
	for c in _page_box.get_children():
		_page_box.remove_child(c)
		c.queue_free()
	buttons = {}
	match page:
		&"market":
			_build_market()
		&"quests":
			_build_quests()
		&"tinker":
			_build_tinker()
		&"fortune":
			_build_fortune()
	if keep != "":
		_restore_focus.call_deferred(keep)


## After a rebuild: the button with the same name gets the focus back (the page may have
## been rebuilt again meanwhile, so it is looked up now, not when the rebuild happened).
func _restore_focus(key: String) -> void:
	if not visible:
		return
	var again := buttons.get(key) as Button
	if is_instance_valid(again) and again.is_inside_tree() and not again.disabled:
		again.grab_focus()
	else:
		_focus_default()


# --- Small builders -----------------------------------------------------------------------

func _label(s: String, font_size: int, color: Color = UiKit.CREAM, title: bool = true) -> Label:
	var l := MetaStyle.label(s, font_size, color, title)
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	return l


func _wrapped(s: String, font_size: int, color: Color = UiKit.CREAM, title: bool = false) -> Label:
	var l := _label(s, font_size, color, title)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return l


func _icon(tex: Texture2D, px: float, tint: Color = Color.WHITE) -> TextureRect:
	var t := TextureRect.new()
	t.texture = tex
	t.custom_minimum_size = Vector2(px, px)
	t.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	t.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	t.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	t.mouse_filter = Control.MOUSE_FILTER_IGNORE
	t.modulate = tint
	return t


func _card(tint: Color = CARD) -> PanelContainer:
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", UiKit.sub_panel(tint, 20))
	return p


func _vbox(sep: int = 8) -> VBoxContainer:
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", sep)
	return v


func _hbox(sep: int = 12) -> HBoxContainer:
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", sep)
	return h


func _spacer(expand: bool = true, px: float = 0.0) -> Control:
	var c := Control.new()
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	c.custom_minimum_size = Vector2(px, px)
	if expand:
		c.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		c.size_flags_vertical = Control.SIZE_EXPAND_FILL
	return c


func _button(key: String, s: String, color: Color, font_size: int, min_size: Vector2, on_press: Callable,
		off: bool = false) -> BouncyButton:
	var b := MetaStyle.make_button(s, color, font_size, min_size)
	b.name = key
	b.disabled = off
	b.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	b.pressed.connect(on_press)
	buttons[key] = b
	return b


func _pill(s: String, bg: Color, fg: Color = UiKit.INK, font_size: int = 22) -> PanelContainer:
	var p := PanelContainer.new()
	var sb := UiKit.box(bg, 12)
	sb.content_margin_left = 14
	sb.content_margin_right = 14
	sb.content_margin_top = 3
	sb.content_margin_bottom = 3
	p.add_theme_stylebox_override("panel", sb)
	p.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	p.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var l := MetaStyle.label(s, font_size, fg, true, 0)
	p.add_child(l)
	return p


func _art(max_size: Vector2) -> TextureRect:
	var t := TextureRect.new()
	t.texture = load(ART_DIR + String(PAGES[page].art) + ".png")
	t.custom_minimum_size = max_size
	t.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	t.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	t.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return t


## An amount with its icon: coins, wood or a trinket (name + what it does).
func _reward_row(quest: Dictionary, font_size: int = 30) -> HBoxContainer:
	var row := _hbox(8)
	var info := QuestCatalog.reward_info(quest, GameState.get_quest_reward)
	match String(info.kind):
		"trinket":
			var trinket := QuestCatalog.get_trinket(String(info.id))
			row.add_child(_icon(GIFT, font_size * 1.3, (trinket.get("color", Color.WHITE) as Color).lightened(0.25)))
			var v := _vbox(0)
			v.add_child(_label(String(trinket.get("name", "Trinket")), font_size - 4, trinket.get("color", UiKit.GOLD)))
			v.add_child(_label(String(trinket.get("text", "")), font_size - 10, Color(UiKit.CREAM, 0.85), false))
			row.add_child(v)
		"wood":
			row.add_child(_icon(UiKit.WOOD, font_size * 1.25))
			row.add_child(_label("+%d" % int(info.amount), font_size, Color(1.0, 0.86, 0.62)))
		_:
			row.add_child(_icon(UiKit.COIN, font_size * 1.25))
			row.add_child(_label("+%d" % int(info.amount), font_size, UiKit.GOLD))
	return row


# --- Market -------------------------------------------------------------------------------

func _build_market() -> void:
	var today := GameState.get_flower_price()
	var tomorrow := GameState.get_flower_price_on(GameState.day_number + 1)
	var cols := _hbox(26)
	cols.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_page_box.add_child(cols)
	cols.add_child(_art(Vector2(330, 420)))
	var right := _vbox(16)
	right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	cols.add_child(right)

	var days := _hbox(20)
	right.add_child(days)
	days.add_child(_market_card("TODAY", today, GameState.get_market_factor(), 0))
	days.add_child(_market_card("TOMORROW", tomorrow, GameState.get_market_factor(GameState.day_number + 1), signi(tomorrow - today)))

	var advice := "The same price tomorrow: sell whenever you like."
	var advice_color := UiKit.CREAM
	if tomorrow > today:
		advice = "Tomorrow pays better: flowers you keep are worth more."
		advice_color = Color(0.75, 0.9, 1.0)
	elif tomorrow < today:
		advice = "Today is the better day: sell before the price drops!"
		advice_color = GOOD
	var advice_label := _wrapped(advice, 30, advice_color, true)
	advice_label.name = "Advice"
	advice_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	right.add_child(advice_label)

	var sell_card := _card(CARD_DARK)
	sell_card.size_flags_vertical = Control.SIZE_EXPAND_FILL
	right.add_child(sell_card)
	var sell_row := _hbox(18)
	sell_card.add_child(sell_row)
	sell_row.add_child(_icon(UiKit.FLOWER, 78))
	var info := _vbox(2)
	info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	info.alignment = BoxContainer.ALIGNMENT_CENTER
	sell_row.add_child(info)
	var n := GameState.flowers
	info.add_child(_label(tr("You carry %d flowers") % n, 34))
	if n > 0:
		info.add_child(_label(tr("%d coins today  -  %d coins tomorrow") % [n * today, n * tomorrow], 26, Color(UiKit.CREAM, 0.85), false))
	else:
		info.add_child(_label("Grow some and come back!", 26, Color(UiKit.CREAM, 0.7), false))
	sell_row.add_child(_button("SellAll", "SELL ALL", MetaStyle.GREEN, 40, Vector2(300, 96), _on_sell_all, n <= 0))
	right.add_child(_wrapped("The shop and your market stalls pay this price too. It changes every morning.", 22, Color(UiKit.CREAM, 0.65)))


func _market_card(caption: String, price: int, factor: float, trend: int) -> PanelContainer:
	var card := _card()
	card.name = "Day" + caption.capitalize().replace(" ", "")
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var v := _vbox(6)
	card.add_child(v)
	var head := _label(caption, 30, Color(UiKit.CREAM, 0.85))
	head.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(head)
	var row := _hbox(10)
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	v.add_child(row)
	row.add_child(_icon(UiKit.FLOWER, 64))
	row.add_child(_label("=", 50, Color(UiKit.CREAM, 0.7)))
	row.add_child(_icon(UiKit.COIN, 64))
	var price_label := _label(str(price), 76, UiKit.GOLD)
	price_label.name = "Price"
	row.add_child(price_label)
	if trend != 0:
		row.add_child(_label("UP" if trend > 0 else "DOWN", 28, GOOD if trend > 0 else POOR))
	var mood := "NORMAL DAY"
	var bg := Color(0.75, 0.7, 0.6)
	var percent := roundi((factor - 1.0) * 100.0)
	if factor >= GameConfig.MARKET_GOOD_FACTOR:
		mood = tr("GOOD DAY  +%d%%") % percent
		bg = GOOD
	elif factor <= GameConfig.MARKET_POOR_FACTOR:
		mood = tr("POOR DAY  %d%%") % percent
		bg = POOR
	var pill := _pill(mood, bg, UiKit.INK, 26)
	pill.name = "Mood"
	pill.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	v.add_child(pill)
	return card


func _on_sell_all() -> void:
	var from := (buttons.get("SellAll") as Control).get_global_rect().get_center() if buttons.has("SellAll") else Vector2.ZERO
	var earned := GameState.sell_all_flowers()
	if earned <= 0:
		UiKit.cue(&"ui_deny")
		return
	UiKit.cue(&"ui_buy")
	fx.fly(from, wallet_point(&"coins"), mini(14, 3 + earned / 20))


# --- Quests -------------------------------------------------------------------------------

func _build_quests() -> void:
	var cols := _hbox(22)
	cols.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_page_box.add_child(cols)

	var left := _vbox(10)
	left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	left.size_flags_stretch_ratio = 1.0
	cols.add_child(left)
	left.add_child(_label("ON OFFER TODAY", 32, UiKit.GOLD))
	var offers := director.get_offers()
	if offers.is_empty():
		left.add_child(_wrapped("Nothing left on the board. New jobs go up every morning.", 26, Color(UiKit.CREAM, 0.75)))
	for q: Dictionary in offers:
		left.add_child(_offer_card(q))
	left.add_child(_spacer())

	var right := _vbox(10)
	right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right.size_flags_stretch_ratio = 1.0
	cols.add_child(right)
	var active := director.get_active()
	var mine := _label(tr("YOUR QUESTS  %d / %d") % [active.size(), GameConfig.QUEST_ACTIVE_MAX], 32, Color(1, 0.6, 0.5))
	mine.name = "Mine"
	right.add_child(mine)
	if active.is_empty():
		right.add_child(_wrapped("Take a job from the board. It pays when the work is done, wherever you are.", 26, Color(UiKit.CREAM, 0.75)))
	for q: Dictionary in active:
		right.add_child(_active_card(q))
	right.add_child(_spacer())
	right.add_child(_trinket_strip())


func _quest_head(quest: Dictionary) -> VBoxContainer:
	var v := _vbox(2)
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var line := _hbox(8)
	v.add_child(line)
	if quest.get("night", false):
		line.add_child(_icon(MOON, 34))
	line.add_child(_wrapped(QuestCatalog.display_text(quest), 30, Color.WHITE, true))
	var who := QuestCatalog.who_text(quest)
	if who != "":
		v.add_child(_label(tr("for %s") % who, 22, Color(UiKit.CREAM, 0.65), false))
	return v


func _offer_card(quest: Dictionary) -> PanelContainer:
	var uid := String(quest.get("uid", ""))
	var card := _card()
	card.name = "Offer_" + uid
	var row := _hbox(14)
	card.add_child(row)
	var v := _quest_head(quest)
	v.add_child(_reward_row(quest))
	row.add_child(v)
	row.add_child(_button("Take_" + uid, "TAKE", MetaStyle.GREEN, 32, Vector2(170, 78),
		_on_take.bind(uid), not director.can_accept()))
	return card


func _active_card(quest: Dictionary) -> PanelContainer:
	var uid := String(quest.get("uid", ""))
	var card := _card(CARD_DARK)
	card.name = "Active_" + uid
	var v := _vbox(8)
	card.add_child(v)
	v.add_child(_quest_head(quest))
	var count := director.get_quest_count(quest)
	var target := int(quest.get("target", 1))
	var bar_row := _hbox(12)
	v.add_child(bar_row)
	var bar := ProgressBar.new()
	bar.show_percentage = false
	bar.max_value = target
	bar.value = count
	bar.custom_minimum_size = Vector2(0, 22)
	bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	bar.add_theme_stylebox_override("background", UiKit.box(Color(0.08, 0.06, 0.05), 9, UiKit.INK, 2))
	bar.add_theme_stylebox_override("fill", UiKit.box(GOOD if count >= target else UiKit.GOLD, 9, UiKit.INK, 2))
	bar_row.add_child(bar)
	bar_row.add_child(_label("%d / %d" % [count, target], 26, Color.WHITE))
	var foot := _hbox(12)
	v.add_child(foot)
	var reward := _reward_row(quest, 28)
	reward.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	foot.add_child(reward)
	if quest.get("deliver", false):
		var hand := _button("HandIn_" + uid, "HAND IN", MetaStyle.GREEN, 28, Vector2(180, 66),
			_on_hand_in.bind(uid), not director.can_deliver(quest))
		foot.add_child(hand)
	foot.add_child(_button("Drop_" + uid, "DROP", MetaStyle.RED, 24, Vector2(110, 60), _on_drop.bind(uid)))
	return card


func _trinket_strip() -> PanelContainer:
	var card := _card(Color(0.17, 0.13, 0.16, 0.96))
	card.name = "Trinkets"
	var v := _vbox(4)
	card.add_child(v)
	v.add_child(_label("TRINKETS", 24, Color(0.9, 0.75, 1.0)))
	var mine := director.get_trinkets()
	if mine.is_empty():
		v.add_child(_wrapped("None yet. Some quests pay a trinket: a small bonus for the rest of the run.", 22, Color(UiKit.CREAM, 0.7)))
		return card
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 18)
	grid.add_theme_constant_override("v_separation", 2)
	v.add_child(grid)
	for id in mine:
		var t := QuestCatalog.get_trinket(String(id))
		if t.is_empty():
			continue
		var row := _hbox(6)
		row.add_child(_icon(GIFT, 28, (t.color as Color).lightened(0.25)))
		row.add_child(_label(String(t.name), 22, t.color))
		row.add_child(_label(String(t.text), 19, Color(UiKit.CREAM, 0.8), false))
		grid.add_child(row)
	return card


func _button_center(key: String) -> Vector2:
	var b := buttons.get(key) as Control
	return b.get_global_rect().get_center() if is_instance_valid(b) else panel.get_global_rect().get_center()


func _on_take(uid: String) -> void:
	var at := _button_center("Take_" + uid)
	if director.accept_quest(uid):
		fx.burst(at, UiKit.GOLD)
	else:
		UiKit.cue(&"ui_deny")


func _on_drop(uid: String) -> void:
	director.drop_quest(uid)


func _on_hand_in(uid: String) -> void:
	var at := _button_center("HandIn_" + uid)
	if director.deliver_quest(uid):
		fx.burst(at, GOOD, 20)
	else:
		UiKit.cue(&"ui_deny")


# --- Tinkerer -----------------------------------------------------------------------------

func _build_tinker() -> void:
	var quote := _wrapped("\"Bits and bobs for brave mushrooms. One of each a day, no refunds!\"", 28, Color(1, 0.9, 0.75), false)
	quote.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_page_box.add_child(quote)
	var row := _hbox(18)
	row.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_page_box.add_child(row)
	for ware: Dictionary in QuestCatalog.WARES:
		row.add_child(_ware_card(ware))
	# v0.11 [GEAR]: the tinkerer also works on your gear (the bag screen in forge mode).
	var forge := _button("Forge", "UPGRADE GEAR", MetaStyle.PURPLE, 30, Vector2(420, 66), func() -> void:
		close()
		Events.open_bag_requested.emit(true))
	forge.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_page_box.add_child(forge)


## What a ware you paid for is doing now ("" = nothing to say).
func _ware_status(id: StringName) -> String:
	match id:
		&"repair_kit":
			return "PACKED: it waits for trouble" if director.has_repair_kit() else ""
		&"guard":
			return "HIRED: he comes at dusk" if director.is_guard_hired() else ""
		&"fertilizer":
			var left := Arcade.get_buff_time_left(TownDirector.FERTILIZER_BUFF)
			return tr("WORKING: %d s left") % ceili(left) if left > 0.0 else ""
		&"stew":
			return "PACKED: you eat it at dusk" if director.is_stew_ready() else ""
	return ""


func _ware_card(ware: Dictionary) -> PanelContainer:
	var id: StringName = ware.id
	var card := _card()
	card.name = "Ware_" + String(id)
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var v := _vbox(8)
	card.add_child(v)
	var icon := _icon(load(String(ware.icon)), 120)
	icon.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	v.add_child(icon)
	var name_label := _wrapped(String(ware.name), 32, Color.WHITE, true)
	name_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(name_label)
	var tag := _pill(String(ware.when), Color(1.0, 0.72, 0.3), UiKit.INK, 20)
	tag.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	v.add_child(tag)
	var text := _wrapped(String(ware.text), 23, Color(UiKit.CREAM, 0.9))
	text.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	text.size_flags_vertical = Control.SIZE_EXPAND_FILL
	text.vertical_alignment = VERTICAL_ALIGNMENT_TOP
	v.add_child(text)
	var status := _ware_status(id)
	var problem := director.get_ware_problem(id)
	var note := _wrapped(status if status != "" else (problem if problem != "Not enough coins" else ""), 22,
		GOOD if status != "" else POOR, true)
	note.name = "Note"
	note.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	note.custom_minimum_size = Vector2(0, 58)
	v.add_child(note)
	var price := GameState.get_tinker_price(id)
	var cost := UiKit.cost_box(Vector2i(price, 0), 34, GameState.coins >= price)
	cost.alignment = BoxContainer.ALIGNMENT_CENTER
	v.add_child(cost)
	var buy := _button("Buy_" + String(id), "BUY", MetaStyle.GREEN, 34, Vector2(0, 80), _on_buy.bind(id), problem != "")
	buy.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.add_child(buy)
	return card


func _on_buy(id: StringName) -> void:
	var at := _button_center("Buy_" + String(id))
	if director.buy_ware(id):
		UiKit.cue(&"ui_buy")
		fx.burst(at, accent)
	else:
		UiKit.cue(&"ui_deny")


# --- Fortune teller -----------------------------------------------------------------------

func _build_fortune() -> void:
	var cols := _hbox(26)
	cols.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_page_box.add_child(cols)
	cols.add_child(_art(Vector2(330, 460)))
	var right := _vbox(14)
	right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	cols.add_child(right)
	if not director.has_fortune():
		right.add_child(_spacer())
		var quote := _wrapped("\"Cross my palm with coins, little cap, and the moon will tell me what the nights bring...\"", 32, Color(0.92, 0.82, 1.0), false)
		quote.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		right.add_child(quote)
		var price := GameState.get_fortune_price()
		var pay := _hbox(18)
		pay.alignment = BoxContainer.ALIGNMENT_CENTER
		right.add_child(pay)
		pay.add_child(UiKit.cost_box(Vector2i(price, 0), 40, GameState.coins >= price))
		pay.add_child(_button("Ask", "ASK THE MOON", MetaStyle.PURPLE, 38, Vector2(380, 96), _on_ask,
			director.get_fortune_problem() != ""))
		right.add_child(_spacer())
		return
	var night := GameState.day_number
	var cards := _hbox(18)
	cards.size_flags_vertical = Control.SIZE_EXPAND_FILL
	right.add_child(cards)
	cards.add_child(_forecast_card("TONIGHT", director.get_forecast(night)))
	cards.add_child(_forecast_card("TOMORROW NIGHT", director.get_forecast(night + 1)))
	var today := GameState.get_flower_price()
	var tomorrow := GameState.get_flower_price_on(night + 1)
	var market := "\"And the market? Flowers will fetch the same tomorrow.\""
	if tomorrow > today:
		market = "\"And the market? Flowers will fetch MORE tomorrow.\""
	elif tomorrow < today:
		market = "\"And the market? Flowers will fetch LESS tomorrow.\""
	var market_label := _wrapped(market, 26, Color(0.92, 0.82, 1.0), false)
	market_label.name = "Market"
	market_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	right.add_child(market_label)


func _forecast_card(caption: String, forecast: Dictionary) -> PanelContainer:
	var blood: bool = forecast.blood_moon
	var card := _card(Color(0.3, 0.08, 0.1, 0.96) if blood else Color(0.14, 0.13, 0.22, 0.96))
	card.name = "Night" + str(int(forecast.night))
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var v := _vbox(10)
	card.add_child(v)
	var head := _label(caption, 32, Color(1, 0.5, 0.45) if blood else Color(0.8, 0.85, 1.0))
	head.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(head)
	var moon := _icon(MOON, 110, Color(1.0, 0.35, 0.3) if blood else Color.WHITE)
	moon.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	v.add_child(moon)
	var lines: Array = []
	if forecast.final:
		lines.append(["THE FINAL NIGHT!", Color(1, 0.5, 0.45), 30])
	if blood:
		lines.append(["A BLOOD MOON rises.", Color(1, 0.5, 0.45), 30])
		lines.append(["Everything blue is stronger, and something big comes with them.", Color(UiKit.CREAM, 0.9), 23])
	else:
		lines.append(["A calm moon.", Color(0.8, 0.9, 1.0), 30])
	lines.append([tr("%d raid waves, up to %d raiders in one.") % [int(forecast.waves), int(forecast.biggest_wave)], Color.WHITE, 26])
	if forecast.gun:
		lines.append(["The neighbor brings his gun.", Color(1, 0.85, 0.6), 24])
	for row: Array in lines:
		var l := _wrapped(String(row[0]), int(row[2]), row[1], int(row[2]) >= 26)
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		v.add_child(l)
	return card


func _on_ask() -> void:
	var at := _button_center("Ask")
	if director.buy_fortune():
		fx.burst(at, accent, 22, 220.0)
	else:
		UiKit.cue(&"ui_deny")
