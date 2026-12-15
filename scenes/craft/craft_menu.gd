class_name CraftMenu
extends GameMenu
## v0.12 CRAFT: the recipe menu of a craft station (a child of CraftDirector, canvas layer 5).
## Left: the station's recipes (locked tiers greyed). Right: the picked recipe: what it
## makes, what it needs against what you have, CRAFT / CRAFT MAX, and USE for things you can
## eat or use. Bottom row: the usable things in your bag (one press = use one).
## It shows what CraftDirector says and calls its functions; no rules here. Rebuilt on every
## change; `buttons` (name -> Button) is what tests and the pad focus use:
## "Recipe_<id>", "Craft", "CraftMax", "Use", "Bag_<item id>".

const GOOD := Color(0.55, 1.0, 0.45)
const POOR := Color(1.0, 0.45, 0.38)
const CARD := Color(0.2, 0.15, 0.12, 0.96)
const STATION_COLORS := {&"bench": Color(1.0, 0.72, 0.36), &"pot": Color(1.0, 0.56, 0.42)}

var director: CraftDirector
var station: StringName = &"bench"
var selected: StringName = &""
var buttons: Dictionary = {}

var _page: HBoxContainer
var _list: VBoxContainer
var _detail: VBoxContainer
var _bag_row: HBoxContainer
var _prompts: PromptBar
var _building: bool = false


func _init() -> void:
	title_text = "WORKBENCH"
	panel_rect = Rect2(210, 96, 1500, 888)


func _ready() -> void:
	super()
	Events.items_changed.connect(func(_id: StringName, _n: int) -> void: _on_changed())
	Events.craft_station_upgraded.connect(func(_s: StringName, _t: int) -> void: _on_changed())


func _build_content(b: VBoxContainer) -> void:
	_page = HBoxContainer.new()
	_page.name = "Page"
	_page.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_page.add_theme_constant_override("separation", 16)
	b.add_child(_page)
	var scroll := ScrollContainer.new()
	scroll.name = "Scroll"
	scroll.custom_minimum_size = Vector2(520, 0)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_page.add_child(scroll)
	keep_focus_visible(scroll, 40.0)
	_list = VBoxContainer.new()
	_list.name = "List"
	_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_list.add_theme_constant_override("separation", 8)
	scroll.add_child(_list)
	var card := PanelContainer.new()
	card.name = "DetailCard"
	card.add_theme_stylebox_override("panel", UiKit.sub_panel(CARD, 20))
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_page.add_child(card)
	_detail = VBoxContainer.new()
	_detail.name = "Detail"
	_detail.add_theme_constant_override("separation", 10)
	card.add_child(_detail)
	_bag_row = HBoxContainer.new()
	_bag_row.name = "BagRow"
	_bag_row.add_theme_constant_override("separation", 10)
	_bag_row.custom_minimum_size = Vector2(0, 64)
	b.add_child(_bag_row)
	_prompts = GameMenu.prompt_bar([[&"ui_nav", "pick"], [&"ui_accept", "choose"], [&"ui_cancel", "close"]])
	_prompts.name = "Prompts"
	b.add_child(_prompts)


## Shows the recipes of a station (pauses the game like every menu).
func open_station(p_station: StringName) -> void:
	if director == null or not RecipeCatalog.STATION_NAMES.has(p_station):
		return
	station = p_station
	accent = STATION_COLORS.get(station, UiKit.GOLD)
	title_label.add_theme_color_override("font_color", accent)
	panel.add_theme_stylebox_override("panel", UiKit.menu_panel(accent))
	var list := RecipeCatalog.for_station(station)
	selected = list[0].id if not list.is_empty() else &""
	for r in list:  # start on the first thing you can make
		if director.get_problem(r.id) == "":
			selected = r.id
			break
	open_menu()


func select(recipe_id: StringName) -> void:
	if recipe_id == selected or RecipeCatalog.get_recipe(recipe_id).is_empty():
		return
	selected = recipe_id
	_build_detail()
	_build_bag_row()


func _on_changed() -> void:
	if visible and not _building:
		_refresh()


func _focus_default() -> void:
	var b := buttons.get("Recipe_" + String(selected)) as Button
	if is_instance_valid(b) and b.is_inside_tree():
		b.grab_focus()
		return
	super()


func _refresh() -> void:
	if _list == null or director == null:
		return
	var focused := get_viewport().gui_get_focus_owner() if is_inside_tree() else null
	var keep := String(focused.name) if focused and root.is_ancestor_of(focused) and focused != close_button else ""
	title_label.text = tr("%s  LV %d") % [tr(String(RecipeCatalog.STATION_NAMES[station])).to_upper(), director.get_tier(station)]
	_building = true
	buttons = {}
	_build_list()
	_build_detail()
	_build_bag_row()
	_building = false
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


# --- Builders -----------------------------------------------------------------------------

func _clear(box: Node) -> void:
	for c in box.get_children():
		box.remove_child(c)
		c.queue_free()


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


func _hbox(sep: int = 12) -> HBoxContainer:
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", sep)
	return h


func _button(key: String, s: String, color: Color, font_size: int, min_size: Vector2, on_press: Callable,
		off: bool = false) -> BouncyButton:
	var b := MetaStyle.make_button(s, color, font_size, min_size)
	b.name = key
	b.disabled = off
	b.pressed.connect(on_press)
	buttons[key] = b
	return b


func _build_list() -> void:
	_clear(_list)
	var tier := director.get_tier(station)
	for r: Dictionary in RecipeCatalog.for_station(station):
		var id: StringName = r.id
		var locked := int(r.get("tier", 1)) > tier
		var done := r.has("upgrade") and tier > int(r.get("tier", 1))
		if done:
			continue  # an upgrade you already built
		var can := director.get_problem(id) == ""
		var color := MetaStyle.GREEN if can else (Color(0.3, 0.27, 0.25) if locked else MetaStyle.WOOD)
		var text := RecipeCatalog.display_name(r)
		if locked:
			text = tr("%s  (Lv %d)") % [text, int(r.tier)]
		var b := _button("Recipe_" + String(id), text, color, 26, Vector2(0, 62), _on_recipe_pressed.bind(id))
		b.hover_scale = 1.02
		b.icon = RecipeCatalog.icon(r)
		b.expand_icon = true
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.add_theme_constant_override("icon_max_width", 44)
		b.clip_text = true
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.focus_entered.connect(select.bind(id))
		_list.add_child(b)


func _need_row(tex: Texture2D, text: String, have: int, need: int) -> HBoxContainer:
	var row := _hbox(10)
	row.add_child(_icon(tex, 40))
	var name_label := _label(text, 26, UiKit.CREAM, false)
	name_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(name_label)
	row.add_child(_label("%d / %d" % [have, need], 28, GOOD if have >= need else POOR))
	return row


func _build_detail() -> void:
	for key in ["Craft", "CraftMax", "Use"]:
		buttons.erase(key)
	_clear(_detail)
	var r := RecipeCatalog.get_recipe(selected)
	if r.is_empty():
		return
	var item := RecipeCatalog.main_item(r)
	var head := _hbox(16)
	_detail.add_child(head)
	head.add_child(_icon(RecipeCatalog.icon(r), 108))
	var hv := VBoxContainer.new()
	hv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(hv)
	var made := int((r.get("makes", {}) as Dictionary).get(item, 1))
	var title := RecipeCatalog.display_name(r) + ("  x%d" % made if made > 1 else "")
	hv.add_child(_wrapped(title, 40, accent, true))
	hv.add_child(_wrapped(RecipeCatalog.description(r), 24, Color(UiKit.CREAM, 0.9)))
	if GameConfig.CRAFT_MEALS.has(item):
		_detail.add_child(_label(tr("Lasts %d s  -  heals %d HP  -  one meal at a time")
			% [roundi(GameState.get_meal_sec(item)), GameState.get_meal_heal(item)], 22, Color(1.0, 0.85, 0.5), false))
	_detail.add_child(_label("NEEDS", 26, UiKit.GOLD))
	var needs: Dictionary = r.get("needs", {})
	for id in needs:
		var sid := StringName(id)
		_detail.add_child(_need_row(RecipeCatalog.item_icon(sid), RecipeCatalog.item_name(sid), GameState.get_item_count(sid), int(needs[id])))
	if int(r.get("wood", 0)) > 0:
		_detail.add_child(_need_row(UiKit.WOOD, tr("Wood"), GameState.wood, int(r.wood)))
	if int(r.get("flowers", 0)) > 0:
		_detail.add_child(_need_row(UiKit.FLOWER, tr("Flowers"), GameState.flowers, int(r.flowers)))
	if int(r.get("coins", 0)) > 0:
		_detail.add_child(_need_row(UiKit.COIN, tr("Coins"), GameState.coins, int(r.coins)))
	var gap := Control.new()
	gap.size_flags_vertical = Control.SIZE_EXPAND_FILL
	gap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_detail.add_child(gap)
	var problem := director.get_problem(selected)
	var have := GameState.get_item_count(item) if item != &"" else 0
	var note := _wrapped(tr(problem) if problem != "" else (tr("In your bag: %d") % have if item != &"" else ""), 24,
		POOR if problem != "" else GOOD, true)
	note.name = "Note"
	_detail.add_child(note)
	var row := _hbox(14)
	_detail.add_child(row)
	var upgrade := r.has("upgrade")
	var craft := _button("Craft", "BUILD" if upgrade else ("COOK" if station == &"pot" else "CRAFT"), MetaStyle.GREEN, 34,
		Vector2(0, 80), _on_craft.bind(1), problem != "")
	craft.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(craft)
	var n := director.max_count(selected)
	if not upgrade and not r.has("special"):
		var all := _button("CraftMax", tr("MAX  x%d") % maxi(n, 1), MetaStyle.YELLOW, 34, Vector2(0, 80), _on_craft.bind(-1), n < 2)
		all.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(all)
	if item != &"" and director.is_usable(item):
		var use_problem := director.get_use_problem(item)
		var use := _button("Use", "EAT" if GameConfig.CRAFT_MEALS.has(item) else "USE", MetaStyle.BLUE, 34, Vector2(0, 80),
			_on_use.bind(item), use_problem != "")
		use.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		use.tooltip_text = tr(use_problem)
		row.add_child(use)


func _build_bag_row() -> void:
	for key: String in buttons.keys():
		if key.begins_with("Bag_"):
			buttons.erase(key)
	_clear(_bag_row)
	_bag_row.add_child(_label("IN YOUR BAG:", 24, UiKit.GOLD))
	var any := false
	var items := GameState.get_items()
	for key: String in items:
		var id := StringName(key)
		if not director.is_usable(id):
			continue
		any = true
		var b := _button("Bag_" + key, "x%d" % int(items[key]), MetaStyle.BLUE, 24, Vector2(104, 58), _on_use.bind(id),
			not director.can_use_item(id))
		b.icon = RecipeCatalog.item_icon(id)
		b.expand_icon = true
		b.add_theme_constant_override("icon_max_width", 36)
		b.tooltip_text = RecipeCatalog.item_name(id)
		_bag_row.add_child(b)
	if not any:
		_bag_row.add_child(_label("nothing to eat or use yet", 22, Color(UiKit.CREAM, 0.6), false))


# --- Actions ------------------------------------------------------------------------------

func _on_recipe_pressed(id: StringName) -> void:
	select(id)
	UiKit.cue(&"ui_tab")


func _on_craft(count: int) -> void:
	var n := director.max_count(selected) if count < 0 else count
	var made := director.craft(selected, n)
	if made <= 0:
		UiKit.cue(&"ui_deny")
		return
	_refresh()


func _on_use(id: StringName) -> void:
	if not director.use_item(id):
		UiKit.cue(&"ui_deny")
		var problem := director.get_use_problem(id)
		if problem != "":
			Events.show_message.emit(problem)
		return
	_refresh()
