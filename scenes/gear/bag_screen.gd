class_name BagScreen
extends GameMenu
## v0.11 [GEAR] The bag (open_bag, default I; GearDirector owns it; canvas layer 5).
## Left: the four equipment slots and what your gear adds up to. Middle: a grid of everything
## in the bag (GameState.get_items(); an id nobody listed in the ItemCatalog still shows, with
## its id as the name and a plain icon). Right: the picked item with its buttons:
##   gear in the bag   WEAR, UPGRADE, SALVAGE, SELL
##   gear you wear     TAKE OFF, UPGRADE
##   anything else     USE (if a node in group item_user can use it now), SELL, SELL ALL
## Selling pays GameConfig.BAG_SELL_FACTOR of the price, the full price inside the shop.
## forge = opened at the tinkerer's (upgrades cost less coins).
## `buttons` (name -> Button) is what tests and the pad focus use: "Item_<id>", "Slot_<slot>",
## "Wear", "TakeOff", "Upgrade", "Salvage", "Sell", "SellAll", "Use".

const CARD := Color(0.2, 0.15, 0.12, 0.95)
const TILE := Vector2(124, 124)
const KIND_ORDER: Array[StringName] = [&"gear", &"tool", &"food", &"product", &"material", &"gift"]
const KIND_NAMES := {&"gear": "GEAR", &"tool": "TOOL", &"food": "FOOD", &"product": "PRODUCT",
	&"material": "MATERIAL", &"gift": "GIFT"}

var director: Node
var forge: bool = false
## The picked item, and whether it is the worn copy.
var selected: StringName = &""
var selected_worn: bool = false
var buttons: Dictionary = {}
## What the detail panel says now (tests).
var detail_lines: PackedStringArray = []

var _slots_box: VBoxContainer
var _grid: GridContainer
var _scroll: ScrollContainer
var _detail: VBoxContainer
var _totals: Label
var _empty: Label
var _note: Label
## The button that gets the focus after the next rebuild ("" = whoever had it).
var _focus_wish: String = ""


func _init() -> void:
	layer = 5
	title_text = "BAG"
	title_color = Color(1.0, 0.78, 0.4)
	accent = Color(1.0, 0.7, 0.3)
	panel_rect = Rect2(110, 60, 1700, 960)


func _ready() -> void:
	super()
	Events.items_changed.connect(func(_id: StringName, _n: int) -> void: _on_changed())
	Events.gear_changed.connect(func(_slot: StringName) -> void: _on_changed())


func open_bag(p_forge: bool = false) -> void:
	forge = p_forge
	title_label.text = "THE TINKERER'S FORGE" if forge else "BAG"
	open_menu()


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed(&"open_bag") and not event.is_echo():
		if visible:
			close()
			get_viewport().set_input_as_handled()
		elif not get_tree().paused and not GameState.is_game_over:
			open_bag(false)
			get_viewport().set_input_as_handled()
		return
	super(event)


func _on_changed() -> void:
	if visible:
		_refresh()


# --- Layout -----------------------------------------------------------------------------------

func _build_content(b: VBoxContainer) -> void:
	var cols := HBoxContainer.new()
	cols.name = "Columns"
	cols.add_theme_constant_override("separation", 20)
	cols.size_flags_vertical = Control.SIZE_EXPAND_FILL
	b.add_child(cols)

	var left := _panel(Vector2(360, 0))
	cols.add_child(left)
	var lv := _vbox(10)
	left.add_child(lv)
	lv.add_child(_label("EQUIPPED", 34, UiKit.GOLD))
	_slots_box = _vbox(10)
	lv.add_child(_slots_box)
	_totals = _label("", 22, Color(0.7, 1.0, 0.6), false)
	_totals.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_totals.size_flags_vertical = Control.SIZE_EXPAND_FILL
	lv.add_child(_totals)

	var mid := _panel(Vector2.ZERO)
	mid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	cols.add_child(mid)
	var mv := _vbox(10)
	mid.add_child(mv)
	mv.add_child(_label("ITEMS", 34, UiKit.GOLD))
	_empty = _label("The bag is empty. Knock things out, mine, craft: it all lands here.", 26, Color(UiKit.CREAM, 0.7), false)
	_empty.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	mv.add_child(_empty)
	_scroll = ScrollContainer.new()
	_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	mv.add_child(_scroll)
	_grid = GridContainer.new()
	_grid.columns = 5
	_grid.add_theme_constant_override("h_separation", 10)
	_grid.add_theme_constant_override("v_separation", 10)
	_scroll.add_child(_grid)
	keep_focus_visible(_scroll, 20.0)
	_note = _label("", 22, Color(1.0, 0.86, 0.6), false)
	mv.add_child(_note)

	var right := _panel(Vector2(470, 0))
	cols.add_child(right)
	_detail = _vbox(8)
	right.add_child(_detail)

	var prompts := GameMenu.prompt_bar([[&"ui_nav", "pick"], [&"ui_accept", "choose"], [[&"open_bag", &"ui_cancel"], "close"]])
	prompts.name = "Prompts"
	b.add_child(prompts)


func _panel(min_size: Vector2) -> PanelContainer:
	var p := PanelContainer.new()
	p.custom_minimum_size = min_size
	p.add_theme_stylebox_override("panel", UiKit.sub_panel(CARD, 20))
	return p


func _vbox(sep: int) -> VBoxContainer:
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", sep)
	return v


func _label(s: String, font_size: int, color: Color = UiKit.CREAM, title: bool = true) -> Label:
	var l := MetaStyle.label(s, font_size, color, title)
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	return l


func _wrapped(s: String, font_size: int, color: Color = UiKit.CREAM, title: bool = false) -> Label:
	var l := _label(s, font_size, color, title)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return l


static func icon_of(id: StringName) -> Texture2D:
	var path := String(ItemCatalog.get_item(id).get("icon", ""))
	if path == "" or not ResourceLoader.exists(path):
		path = GearCatalog.PLAIN_ICON
	return load(path)


func _icon(tex: Texture2D, px: float) -> TextureRect:
	var t := TextureRect.new()
	t.texture = tex
	t.custom_minimum_size = Vector2(px, px)
	t.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	t.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	t.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return t


func _tile_style(border: Color, bg: Color, width: int) -> StyleBoxFlat:
	var sb := UiKit.box(bg, 16, border, width)
	sb.set_content_margin_all(6)
	return sb


## A square button with an icon in it (an item of the grid).
func _tile(key: String, tex: Texture2D, border: Color, picked: bool) -> Button:
	var b := Button.new()
	b.name = key
	b.custom_minimum_size = TILE
	b.focus_mode = Control.FOCUS_ALL
	var bg := Color(0.3, 0.23, 0.18) if picked else Color(0.15, 0.11, 0.09)
	b.add_theme_stylebox_override("normal", _tile_style(border.darkened(0.25), bg, 6 if picked else 4))
	b.add_theme_stylebox_override("hover", _tile_style(border, bg.lightened(0.08), 5))
	b.add_theme_stylebox_override("pressed", _tile_style(border, bg.lightened(0.12), 6))
	b.add_theme_stylebox_override("disabled", _tile_style(border.darkened(0.45), Color(0.11, 0.085, 0.07), 4))
	b.add_theme_stylebox_override("focus", _tile_style(Color.WHITE, Color(0, 0, 0, 0), 4))
	var icon := _icon(tex, TILE.x - 28.0)
	icon.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT, Control.PRESET_MODE_MINSIZE, 12)
	b.add_child(icon)
	buttons[key] = b
	return b


func _corner_label(b: Button, s: String, color: Color, right_bottom: bool) -> void:
	var l := MetaStyle.label(s, 24, color, true, 6)
	l.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	l.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT, Control.PRESET_MODE_MINSIZE, 8)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT if right_bottom else HORIZONTAL_ALIGNMENT_LEFT
	l.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM if right_bottom else VERTICAL_ALIGNMENT_TOP
	b.add_child(l)


func _button(key: String, s: String, color: Color, on_press: Callable, off: bool = false) -> BouncyButton:
	var b := MetaStyle.make_button(s, color, 28, Vector2(0, 62))
	b.name = key
	b.disabled = off
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b.pressed.connect(on_press)
	buttons[key] = b
	return b


# --- Content ----------------------------------------------------------------------------------

## Bag ids in display order: by kind (gear first), then by name; ids without a catalog entry last.
func sorted_ids() -> Array[StringName]:
	var out: Array[StringName] = []
	for key in GameState.get_items():
		if int(GameState.get_items()[key]) > 0:
			out.append(StringName(String(key)))
	out.sort_custom(func(a: StringName, b: StringName) -> bool:
		var ka := _kind_rank(a)
		var kb := _kind_rank(b)
		if ka != kb:
			return ka < kb
		if ka == 0 and GearCatalog.rarity_index(a) != GearCatalog.rarity_index(b):
			return GearCatalog.rarity_index(a) > GearCatalog.rarity_index(b)
		return String(a) < String(b))
	return out


func _kind_rank(id: StringName) -> int:
	var at := KIND_ORDER.find(StringName(ItemCatalog.get_item(id).get("kind", &"")))
	return at if at >= 0 else KIND_ORDER.size()


func _refresh() -> void:
	if _grid == null or director == null:
		return
	var focused := get_viewport().gui_get_focus_owner() if is_inside_tree() else null
	var keep := String(focused.name) if focused and root.is_ancestor_of(focused) and focused != close_button else ""
	if _focus_wish != "":
		keep = _focus_wish
		_focus_wish = ""
	var ids := sorted_ids()
	# Keep the selection on something that still exists.
	if selected_worn and (selected == &"" or not director.is_equipped(selected)):
		selected_worn = false
	if not selected_worn and not (selected in ids):
		selected = ids[0] if not ids.is_empty() else &""
		if selected == &"":
			for slot in GameConfig.GEAR_SLOTS:
				if GameState.get_equipped(slot) != &"":
					selected = GameState.get_equipped(slot)
					selected_worn = true
					break
	buttons = {}
	_build_slots()
	_build_grid(ids)
	_build_detail()
	_note.text = tr("The tinkerer upgrades gear for less coins.") if forge else \
		(tr("You are in the shop: items sell at full price.") if director.is_at_shop() else tr("Items sell at half price here, at full price in the shop."))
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


func _focus_default() -> void:
	for key: String in ["Item_" + String(selected), "Slot_" + String(GearCatalog.slot_of(selected))]:
		var b := buttons.get(key) as Button
		if is_instance_valid(b) and b.is_inside_tree():
			b.grab_focus()
			return
	super()


func _build_slots() -> void:
	for c in _slots_box.get_children():
		_slots_box.remove_child(c)
		c.queue_free()
	var total := {}
	for slot in GameConfig.GEAR_SLOTS:
		var id := GameState.get_equipped(slot)
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 12)
		var border := GearCatalog.rarity_color(GearCatalog.rarity_of(id)) if id != &"" else Color(0.45, 0.38, 0.32)
		var tile := _tile("Slot_" + String(slot), icon_of(id) if id != &"" else null, border, selected_worn and selected == id and id != &"")
		tile.custom_minimum_size = Vector2(104, 104)
		tile.disabled = id == &""
		tile.focus_mode = Control.FOCUS_ALL if id != &"" else Control.FOCUS_NONE
		tile.pressed.connect(_pick.bind(id, true))
		tile.focus_entered.connect(_pick.bind(id, true, false))
		if id != &"" and GameState.get_gear_level(id) > 0:
			_corner_label(tile, "+%d" % GameState.get_gear_level(id), UiKit.GOLD, false)
		row.add_child(tile)
		var v := _vbox(0)
		v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		v.alignment = BoxContainer.ALIGNMENT_CENTER
		v.add_child(_label(String(GameConfig.GEAR_SLOT_NAMES[slot]), 22, Color(UiKit.CREAM, 0.6)))
		var name_label := _wrapped(String(GearCatalog.get_piece(id).get("name", "")) if id != &"" else "nothing", 24,
			border.lightened(0.2) if id != &"" else Color(UiKit.CREAM, 0.4), true)
		v.add_child(name_label)
		row.add_child(v)
		_slots_box.add_child(row)
		if id != &"":
			var mods := GameState.get_gear_mods(id)
			for stat in mods:
				var m: Array = total.get(stat, [0.0, 1.0])
				total[stat] = [m[0] + float(mods[stat][0]), m[1] * float(mods[stat][1])]
	_totals.text = "\n".join(GearCatalog.stat_lines(total)) if not total.is_empty() else tr("Wear gear to get its bonuses.")


func _build_grid(ids: Array[StringName]) -> void:
	for c in _grid.get_children():
		_grid.remove_child(c)
		c.queue_free()
	_empty.visible = ids.is_empty()
	_scroll.visible = not ids.is_empty()
	for id in ids:
		var is_gear := GearCatalog.is_gear(id)
		var border := GearCatalog.rarity_color(GearCatalog.rarity_of(id)) if is_gear else Color(0.62, 0.5, 0.38)
		var tile := _tile("Item_" + String(id), icon_of(id), border, not selected_worn and selected == id)
		tile.pressed.connect(_pick.bind(id, false))
		tile.focus_entered.connect(_pick.bind(id, false, false))
		var n := GameState.get_item_count(id)
		if n > 1 or not is_gear:
			_corner_label(tile, "x%d" % n, Color.WHITE, true)
		if is_gear and GameState.get_gear_level(id) > 0:
			_corner_label(tile, "+%d" % GameState.get_gear_level(id), UiKit.GOLD, false)
		_grid.add_child(tile)


## Picks what the detail panel shows. rebuild = false (focus moved): only the panel changes.
func _pick(id: StringName, worn: bool, rebuild: bool = true) -> void:
	if id == &"" or (selected == id and selected_worn == worn and not rebuild):
		return
	selected = id
	selected_worn = worn
	if rebuild:
		_focus_wish = ("Slot_" + String(GearCatalog.slot_of(id))) if worn else ("Item_" + String(id))
		_refresh()
	else:
		for key in ["Wear", "TakeOff", "Upgrade", "Salvage", "Sell", "SellAll", "Use"]:
			buttons.erase(key)
		_build_detail()


func _build_detail() -> void:
	for c in _detail.get_children():
		_detail.remove_child(c)
		c.queue_free()
	detail_lines = PackedStringArray()
	var id := selected
	if id == &"":
		_detail.add_child(_wrapped("Pick an item to see what it does.", 26, Color(UiKit.CREAM, 0.6)))
		return
	var item := ItemCatalog.get_item(id)
	var piece := GearCatalog.get_piece(id)
	var is_gear := not piece.is_empty()
	var color := GearCatalog.rarity_color(GearCatalog.rarity_of(id)) if is_gear else UiKit.CREAM
	var level := GameState.get_gear_level(id)

	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 14)
	head.add_child(_icon(icon_of(id), 116))
	var hv := _vbox(2)
	hv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hv.alignment = BoxContainer.ALIGNMENT_CENTER
	var item_name := GearCatalog.item_name(id) + (" +%d" % level if level > 0 else "")
	var name_label := _wrapped(item_name, 34, color, true)
	name_label.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	hv.add_child(name_label)
	detail_lines.append(item_name)
	var tag := ""
	if is_gear:
		tag = "%s  %s" % [tr(String(GameConfig.GEAR_RARITY_NAMES[piece.rarity])), tr(String(GameConfig.GEAR_SLOT_NAMES[piece.slot]))]
		if selected_worn:
			tag += "  " + tr("(WORN)")
	elif not item.is_empty():
		tag = tr(String(KIND_NAMES.get(StringName(item.get("kind", &"")), "ITEM")))
	if tag != "":
		var tag_label := _label(tag, 22, color.darkened(0.1) if is_gear else Color(UiKit.CREAM, 0.6))
		tag_label.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
		hv.add_child(tag_label)
	head.add_child(hv)
	_detail.add_child(head)

	var desc := String(item.get("desc", ""))
	if desc != "":
		_detail.add_child(_wrapped(desc, 23, Color(UiKit.CREAM, 0.85)))
	if is_gear:
		for line in GearCatalog.stat_lines(GameState.get_gear_mods(id)):
			var l := _label(line, 26, Color(0.6, 1.0, 0.5) if not line.begins_with("-") or _lower_is_better(line) else Color(1.0, 0.55, 0.45))
			l.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
			_detail.add_child(l)
			detail_lines.append(line)
		var effect: StringName = piece.get("effect", &"")
		if effect != &"":
			var text := String(GearCatalog.EFFECT_TEXT.get(effect, ""))
			_detail.add_child(_wrapped(text, 24, UiKit.GOLD, true))
			detail_lines.append(text)
	var at_shop: bool = director.is_at_shop()
	var price := GameState.get_item_sell_price(id, at_shop)
	var spacer := Control.new()
	spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_detail.add_child(spacer)

	# --- Buttons ---
	if is_gear:
		var cost := GameState.get_gear_upgrade_cost(id, forge)
		if not cost.is_empty():
			var parts := PackedStringArray()
			parts.append("%d %s" % [int(cost.ore), GearCatalog.item_name(&"ore")])
			if int(cost.crystal) > 0:
				parts.append("%d %s" % [int(cost.crystal), GearCatalog.item_name(&"crystal")])
			parts.append(tr("%d coins") % int(cost.coins))
			var problem: String = director.get_upgrade_problem(id, forge)
			var cost_label := _wrapped(tr("Upgrade to +%d: %s") % [level + 1, ", ".join(parts)], 21,
				Color(UiKit.CREAM, 0.8) if problem == "" else UiKit.DENY)
			cost_label.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
			_detail.add_child(cost_label)
			detail_lines.append(cost_label.text)
			_detail.add_child(_button("Upgrade", "UPGRADE", MetaStyle.PURPLE, _on_upgrade.bind(id), problem != ""))
		else:
			_detail.add_child(_label("Fully upgraded", 22, UiKit.GOLD))
		if selected_worn:
			_detail.add_child(_button("TakeOff", "TAKE OFF", MetaStyle.YELLOW, _on_take_off.bind(StringName(piece.slot))))
		else:
			_detail.add_child(_button("Wear", "WEAR", MetaStyle.GREEN, _on_wear.bind(id)))
			var row := HBoxContainer.new()
			row.add_theme_constant_override("separation", 10)
			var salvage := _button("Salvage", "", MetaStyle.WOOD, _on_salvage.bind(id))
			salvage.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
			salvage.text = tr("SALVAGE +%d ore") % GameState.get_gear_salvage_ore(id)
			row.add_child(salvage)
			row.add_child(_sell_button("Sell", tr("SELL +%d") % price, id, 1, price))
			_detail.add_child(row)
	else:
		var user: Node = director.find_user(id)
		if user != null:
			_detail.add_child(_button("Use", "USE", MetaStyle.GREEN, _on_use.bind(id)))
		var n := GameState.get_item_count(id)
		if price > 0:
			var row := HBoxContainer.new()
			row.add_theme_constant_override("separation", 10)
			row.add_child(_sell_button("Sell", tr("SELL +%d") % price, id, 1, price))
			if n > 1:
				row.add_child(_sell_button("SellAll", tr("SELL ALL +%d") % (price * n), id, n, price))
			_detail.add_child(row)
		elif user == null:
			_detail.add_child(_wrapped("Nobody buys this.", 22, Color(UiKit.CREAM, 0.6)))


func _sell_button(key: String, s: String, id: StringName, amount: int, price: int) -> BouncyButton:
	var b := _button(key, "", MetaStyle.YELLOW, _on_sell.bind(id, amount), price <= 0)
	b.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	b.text = s
	return b


## "-10% Reload time" is good news: the line names a lower-is-better stat.
func _lower_is_better(line: String) -> bool:
	for stat in GearCatalog.STAT_INFO:
		var info: Array = GearCatalog.STAT_INFO[stat]
		if info[2] and line.ends_with(tr(String(info[0]))):
			return true
	return false


func _center_of(key: String) -> Vector2:
	var b := buttons.get(key) as Control
	return b.get_global_rect().get_center() if is_instance_valid(b) else panel.get_global_rect().get_center()


# --- Actions ----------------------------------------------------------------------------------

func _on_wear(id: StringName) -> void:
	if director.equip(id):
		selected = id
		selected_worn = true
		_focus_wish = "TakeOff"
		_refresh()
		fx.burst(_center_of("Slot_" + String(GearCatalog.slot_of(id))), GearCatalog.rarity_color(GearCatalog.rarity_of(id)))
	else:
		UiKit.cue(&"ui_deny")


func _on_take_off(slot: StringName) -> void:
	var id := GameState.get_equipped(slot)
	if director.unequip(slot):
		selected = id
		selected_worn = false
		_focus_wish = "Wear"
		_refresh()
	else:
		UiKit.cue(&"ui_deny")


func _on_upgrade(id: StringName) -> void:
	var at := _center_of("Upgrade")
	if director.upgrade(id, forge):
		fx.burst(at, MetaStyle.PURPLE.lightened(0.3), 18)
		fx.float_text(at + Vector2(0, -40), "+%d" % GameState.get_gear_level(id), UiKit.GOLD, 44)
		_refresh()
	else:
		UiKit.cue(&"ui_deny")


func _on_salvage(id: StringName) -> void:
	var at := _center_of("Salvage")
	var ore := GameState.get_gear_salvage_ore(id)
	if director.salvage(id):
		fx.float_text(at + Vector2(0, -40), tr("+%d ore") % ore, Color(0.8, 0.85, 0.95), 34)
		_refresh()
	else:
		UiKit.cue(&"ui_deny")


func _on_sell(id: StringName, amount: int) -> void:
	var at := _center_of("Sell")
	var paid: int = director.sell(id, amount)
	if paid > 0:
		UiKit.cue(&"ui_buy")
		fx.fly(at, wallet_point(&"coins"), clampi(paid / 5, 3, 14))
		_refresh()
	else:
		UiKit.cue(&"ui_deny")


func _on_use(id: StringName) -> void:
	if director.use(id):
		fx.burst(_center_of("Use"), UiKit.OK)
		_refresh()
	else:
		UiKit.cue(&"ui_deny")
