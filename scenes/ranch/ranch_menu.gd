class_name RanchMenu
extends GameMenu
## v0.11 [RANCH] The ranch menu (a child of RanchArea, canvas layer 5; E at the ranch sign).
## Before the pen exists: what a ranch is and the BUILD button. After: your animals on the
## left (name, mood, what waits, what it loves; RENAME) and on the right what you can do:
## buy an animal of each kind, hire the watch beetle, fill the trough, sell your products,
## and how safe the pen is tonight. It shows what GameState says and calls its functions:
## no rules here. Rebuilt on every change; `buttons` (name -> Button) is what tests and
## the pad focus use.

const GOOD := Color(0.55, 1.0, 0.45)
const POOR := Color(1.0, 0.45, 0.38)
const CARD := Color(0.2, 0.15, 0.12, 0.96)
const CARD_DARK := Color(0.15, 0.11, 0.1, 0.96)

var area: Node
## name -> Button of what is shown now.
var buttons: Dictionary = {}

var _page: VBoxContainer
var _prompts: PromptBar
var _scroll: ScrollContainer


func _init() -> void:
	title_text = "RANCH"
	title_color = Color(1.0, 0.8, 0.4)
	accent = Color(1.0, 0.8, 0.4)
	panel_rect = Rect2(160, 70, 1600, 940)


func _ready() -> void:
	super()
	Events.ranch_changed.connect(_on_changed)
	Events.items_changed.connect(func(_id: StringName, _count: int) -> void: _on_changed())
	Events.upgrade_purchased.connect(func(_id: StringName, _level: int) -> void: _on_changed())
	Events.night_started.connect(func(_d: int) -> void: close())


func _build_content(b: VBoxContainer) -> void:
	_page = VBoxContainer.new()
	_page.name = "Page"
	_page.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_page.add_theme_constant_override("separation", 12)
	b.add_child(_page)
	_prompts = GameMenu.prompt_bar([[&"ui_nav", "pick"], [&"ui_accept", "choose"], [&"ui_cancel", "close"]])
	_prompts.name = "Prompts"
	b.add_child(_prompts)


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
	if _page == null:
		return
	var focused := get_viewport().gui_get_focus_owner() if is_inside_tree() else null
	var keep := String(focused.name) if focused and _page.is_ancestor_of(focused) else ""
	var scroll_y := _scroll.scroll_vertical if is_instance_valid(_scroll) else 0
	_focus_scrolls.clear()
	for c in _page.get_children():
		_page.remove_child(c)
		c.queue_free()
	buttons = {}
	_scroll = null
	if GameState.has_ranch_pen():
		_build_ranch()
	else:
		_build_sale()
	if is_instance_valid(_scroll):
		_scroll.set_deferred("scroll_vertical", scroll_y)
	if keep != "":
		_restore_focus.call_deferred(keep)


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


func _icon(tex: Texture2D, px: float) -> TextureRect:
	var t := TextureRect.new()
	t.texture = tex
	t.custom_minimum_size = Vector2(px, px)
	t.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	t.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	t.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	t.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return t


func _card(tint: Color = CARD) -> PanelContainer:
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", UiKit.sub_panel(tint, 18))
	return p


func _vbox(sep: int = 8) -> VBoxContainer:
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", sep)
	return v


func _hbox(sep: int = 12) -> HBoxContainer:
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", sep)
	return h


func _button(key: String, s: String, color: Color, font_size: int, min_size: Vector2, on_press: Callable,
		off: bool = false) -> BouncyButton:
	var b := MetaStyle.make_button(s, color, font_size, min_size)
	b.name = key
	b.disabled = off
	b.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	b.pressed.connect(on_press)
	buttons[key] = b
	return b


func _pill(s: String, bg: Color, font_size: int = 20) -> PanelContainer:
	var p := PanelContainer.new()
	var sb := UiKit.box(bg, 12)
	sb.content_margin_left = 12
	sb.content_margin_right = 12
	sb.content_margin_top = 2
	sb.content_margin_bottom = 2
	p.add_theme_stylebox_override("panel", sb)
	p.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	p.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	p.add_child(MetaStyle.label(s, font_size, UiKit.INK, true, 0))
	return p


func _deny(problem: String) -> void:
	UiKit.cue(&"ui_deny")
	if problem != "":
		Events.show_message.emit(problem)


# --- Before the pen -----------------------------------------------------------------------

func _build_sale() -> void:
	var cols := _hbox(30)
	cols.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_page.add_child(cols)
	var art := _vbox(10)
	art.alignment = BoxContainer.ALIGNMENT_CENTER
	cols.add_child(art)
	var row := _hbox(18)
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	art.add_child(row)
	for kind in GameConfig.RANCH_KIND_ORDER:
		row.add_child(_icon(RanchCatalog.icon(kind), 110))
	var row2 := _hbox(18)
	row2.alignment = BoxContainer.ALIGNMENT_CENTER
	art.add_child(row2)
	for item: StringName in GameConfig.RANCH_PRODUCT_PRICES:
		row2.add_child(_icon(RanchCatalog.product_icon(item), 84))
	var right := _vbox(16)
	right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right.alignment = BoxContainer.ALIGNMENT_CENTER
	cols.add_child(right)
	right.add_child(_wrapped("AN ANIMAL PEN", 46, title_color, true))
	right.add_child(_wrapped("Keep bees, ladybugs, silk snails and dairy beetles. Feed them, pet them every day, and each morning they leave you honey, eggs, silk and milk: good coins, and good for cooking.", 28))
	right.add_child(_wrapped("Happy animals give more. Hungry, lonely or scared ones give nothing.", 26, Color(UiKit.CREAM, 0.8)))
	var cost := GameState.get_ranch_pen_cost()
	var buy := _hbox(20)
	right.add_child(buy)
	buy.add_child(UiKit.cost_box(cost, 40, GameState.coins >= cost.x, GameState.wood >= cost.y))
	buy.add_child(_button("BuildPen", "BUILD THE PEN", MetaStyle.GREEN, 40, Vector2(420, 100), _on_build))


func _on_build() -> void:
	var problem := GameState.get_ranch_pen_problem()
	if problem != "":
		_deny(problem)
		return
	GameState.build_ranch_pen()
	UiKit.cue(&"ui_buy")
	Events.sfx_cue.emit(&"ranch_built", GameConfig.RANCH_PEN_CENTER)
	Events.show_message.emit("The pen is built! Buy your first animal at the sign.")


# --- The ranch ------------------------------------------------------------------------------

func _build_ranch() -> void:
	var cols := _hbox(22)
	cols.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_page.add_child(cols)

	# Left: the animals.
	var left := _vbox(10)
	left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	left.size_flags_stretch_ratio = 1.25
	cols.add_child(left)
	var list := GameState.get_ranch_animals()
	var head := _label(tr("YOUR ANIMALS  %d / %d") % [list.size(), GameState.get_ranch_capacity()], 32, title_color)
	head.name = "AnimalCount"
	left.add_child(head)
	_scroll = ScrollContainer.new()
	_scroll.name = "Animals"
	_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	left.add_child(_scroll)
	keep_focus_visible(_scroll, 40.0)
	var rows := _vbox(8)
	rows.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_scroll.add_child(rows)
	if list.is_empty():
		rows.add_child(_wrapped("The pen is empty. Buy an animal on the right.", 28, Color(UiKit.CREAM, 0.75)))
	for data: Dictionary in list:
		rows.add_child(_animal_card(data))

	# Right: what you can do.
	var right := _vbox(10)
	right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	cols.add_child(right)
	right.add_child(_label("BUY", 32, title_color))
	for kind in GameConfig.RANCH_KIND_ORDER:
		right.add_child(_buy_card(kind))
	right.add_child(_care_card())
	right.add_child(_guard_card())


func _animal_card(data: Dictionary) -> PanelContainer:
	var id := int(data.get("id", 0))
	var kind := StringName(data.get("kind", ""))
	var mood := int(data.get("mood", 0))
	var card := _card()
	card.name = "Animal%d" % id
	var row := _hbox(12)
	card.add_child(row)
	row.add_child(_icon(RanchCatalog.icon(kind), 84))
	var info := _vbox(0)
	info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(info)
	var top := _hbox(10)
	info.add_child(top)
	top.add_child(_label(String(data.get("name", "")), 30))
	var what := RanchCatalog.kind_name(kind)
	if int(data.get("baby", 0)) > 0:
		what = tr("Baby %s") % what
	top.add_child(_label(what, 22, Color(UiKit.CREAM, 0.7), false))
	var state := _hbox(8)
	info.add_child(state)
	state.add_child(_pill("%s %d%%" % [tr(RanchCatalog.mood_word(mood)), mood], RanchCatalog.mood_color(mood)))
	var notes := PackedStringArray()
	if int(data.get("ready", 0)) > 0:
		notes.append(tr("%d ready") % int(data.get("ready", 0)))
	if bool(data.get("taken", false)):
		notes.append(tr("STOLEN!"))
	elif not bool(data.get("petted", false)):
		notes.append(tr("wants a pet"))
	notes.append(tr("loves %s") % RanchCatalog.treat_name(kind))
	state.add_child(_label("  ".join(notes), 20, Color(UiKit.CREAM, 0.8), false))
	row.add_child(_button("Rename%d" % id, "RENAME", MetaStyle.BLUE, 20, Vector2(120, 52), func() -> void:
		GameState.rename_ranch_animal(id)
		UiKit.cue(&"ui_tab")))
	return card


func _buy_card(kind: StringName) -> PanelContainer:
	var def: Dictionary = GameConfig.RANCH_KINDS[kind]
	var card := _card(CARD_DARK)
	var row := _hbox(12)
	card.add_child(row)
	row.add_child(_icon(RanchCatalog.icon(kind), 80))
	var info := _vbox(0)
	info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(info)
	info.add_child(_label(RanchCatalog.kind_name(kind), 26))
	info.add_child(_wrapped(String(RanchCatalog.LOOKS[kind].text), 18, Color(UiKit.CREAM, 0.75)))
	row.add_child(_icon(RanchCatalog.product_icon(def.product), 44))
	var cost := GameState.get_ranch_animal_cost(kind)
	row.add_child(UiKit.cost_box(Vector2i(cost, 0), 28, GameState.coins >= cost))
	row.add_child(_button("Buy" + String(kind).capitalize(), "BUY", MetaStyle.GREEN, 26, Vector2(110, 60), func() -> void: _on_buy(kind),
		GameState.get_ranch_buy_problem(kind) != ""))
	return card


func _on_buy(kind: StringName) -> void:
	var problem := GameState.get_ranch_buy_problem(kind)
	if problem != "":
		_deny(problem)
		return
	var data := GameState.buy_ranch_animal(kind)
	UiKit.cue(&"ui_buy")
	Events.sfx_cue.emit(&"ranch_buy", GameConfig.RANCH_PEN_CENTER)
	Events.show_message.emit(tr("%s the %s moved in. Pet it every day!") % [String(data.get("name", "")), RanchCatalog.kind_name(kind)])


func _care_card() -> PanelContainer:
	var card := _card()
	var row := _hbox(12)
	card.add_child(row)
	row.add_child(_icon(RanchCatalog.texture("trough_full"), 80))
	var feed := GameState.get_ranch_feed()
	var info := _vbox(0)
	info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(info)
	var feed_label := _label(tr("TROUGH  %d / %d") % [feed, GameConfig.RANCH_TROUGH_SIZE], 26,
		POOR if feed < GameState.get_ranch_animals().size() else UiKit.CREAM)
	feed_label.name = "Feed"
	info.add_child(feed_label)
	info.add_child(_wrapped(tr("Every animal eats one portion each morning (fiber, a berry, herbs or %d flowers).") % GameConfig.RANCH_FEED_FLOWERS, 18,
		Color(UiKit.CREAM, 0.75)))
	row.add_child(_button("Fill", "FILL +1", MetaStyle.GREEN, 24, Vector2(130, 60), _on_fill, GameState.get_ranch_feed_problem() != ""))
	var value := GameState.get_ranch_product_value()
	var sell := _button("Sell", tr("SELL  +%d") % value if value > 0 else tr("SELL"), MetaStyle.YELLOW,
		24, Vector2(170, 60), _on_sell, value <= 0)
	row.add_child(sell)
	return card


func _on_fill() -> void:
	if GameState.add_ranch_feed() == &"":
		_deny(GameState.get_ranch_feed_problem())
		return
	UiKit.cue(&"ui_tab")


func _on_sell() -> void:
	var earned := GameState.sell_ranch_products()
	if earned <= 0:
		UiKit.cue(&"ui_deny")
		return
	UiKit.cue(&"ui_buy")
	Events.show_message.emit(tr("Sold your ranch products for %d coins.") % earned)


func _guard_card() -> PanelContainer:
	var card := _card(CARD_DARK)
	var row := _hbox(12)
	card.add_child(row)
	row.add_child(_icon(RanchCatalog.texture("watch_a"), 80))
	var info := _vbox(0)
	info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(info)
	var safe := GameState.is_ranch_guarded()
	var status := _label("THE PEN IS GUARDED" if safe else "RUSTLERS COME AT NIGHT!", 24, GOOD if safe else POOR)
	status.name = "Guard"
	info.add_child(status)
	var text := "No rustler gets past him." if GameState.has_ranch_watch() else \
		"A watch beetle, or the strongest fence (shop), keeps rustlers out. Without one, a rustler takes an animal each night unless you knock him out."
	if safe and not GameState.has_ranch_watch():
		text = "The fence is too strong for rustlers."
	info.add_child(_wrapped(text, 18, Color(UiKit.CREAM, 0.75)))
	if not GameState.has_ranch_watch():
		row.add_child(UiKit.cost_box(Vector2i(GameConfig.RANCH_WATCH_COST, 0), 28, GameState.coins >= GameConfig.RANCH_WATCH_COST))
		row.add_child(_button("Watch", "HIRE", MetaStyle.GREEN, 26, Vector2(110, 60), _on_watch, GameState.get_ranch_watch_problem() != ""))
	return card


func _on_watch() -> void:
	var problem := GameState.get_ranch_watch_problem()
	if problem != "":
		_deny(problem)
		return
	GameState.buy_ranch_watch()
	UiKit.cue(&"ui_buy")
	Events.sfx_cue.emit(&"ranch_watch", GameConfig.RANCH_PEN_CENTER)
	Events.show_message.emit("The watch beetle is on duty. Rustlers stay away.")
