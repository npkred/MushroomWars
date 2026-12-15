class_name FolkTalkMenu
extends GameMenu
## v0.12 FOLK: the menu you get when you press E at one of the folk, at the mailbox or at
## Perry's crate (a child of FolkDirector, canvas layer 5; pauses like every GameMenu, so a
## chat costs no daylight).
##   open_person(id)   their line (or the story chapter they tell), hearts, their request
##                     (HAND OVER a delivery) and the gifts in your bag (one a day)
##   open_mail()       the letters in the mailbox, one after the other
##   open_trader()     Perry: his wares, and Granny's letter if you carry it
## It shows what FolkDirector says and calls its functions; no rules here. Rebuilt on every
## change; `buttons` (name -> Button) is what tests and the pad focus use.

var director: FolkDirector
var mode: StringName = &"person"
var folk_id: StringName = &""
var buttons: Dictionary = {}
## What the speech card shows (tests read these).
var speech: String = ""
var speech_title: String = ""
var speech_note: String = ""
var letter: Dictionary = {}

var _page: VBoxContainer
var _note_color: Color = UiKit.GOLD


func _init() -> void:
	layer = 5
	title_text = "FOLK"
	title_color = UiKit.GOLD
	accent = UiKit.GOLD
	panel_rect = Rect2(210, 96, 1500, 888)


func _ready() -> void:
	super()
	Events.folk_changed.connect(func() -> void:
		if visible:
			_refresh())


func _build_content(b: VBoxContainer) -> void:
	_page = FolkUi.vbox(14)
	_page.name = "Page"
	_page.size_flags_vertical = Control.SIZE_EXPAND_FILL
	b.add_child(_page)
	var prompts := GameMenu.prompt_bar([[&"ui_nav", "pick"], [&"ui_accept", "choose"], [&"ui_cancel", "close"]])
	prompts.name = "Prompts"
	b.add_child(prompts)


func _set_look(title: String, color: Color) -> void:
	accent = color
	title_label.text = title
	title_label.add_theme_color_override("font_color", color.lightened(0.2))
	panel.add_theme_stylebox_override("panel", UiKit.menu_panel(accent))


## E at one of the folk: the chat happens now (friendship, story, request).
func open_person(id: StringName) -> void:
	var f := FolkCatalog.get_folk(id)
	if f.is_empty() or director == null:
		return
	mode = &"person"
	folk_id = id
	var said := director.talk(id)
	speech = said.text
	speech_title = ""
	speech_note = ""
	if int(said.chapter) > 0:
		speech_title = tr("Chapter %d: %s") % [int(said.chapter), tr(FolkStory.chapter(int(said.chapter)).title)]
	_set_look(f.name, f.color)
	open_menu()


func open_mail() -> void:
	if director == null:
		return
	mode = &"mail"
	letter = director.read_next_letter()
	if letter.is_empty():
		return
	_set_look("MAILBOX", Color(0.95, 0.45, 0.35))
	open_menu()


func open_trader() -> void:
	if director == null:
		return
	mode = &"trader"
	var said := director.talk_trader()
	speech = said.text
	speech_title = ""
	speech_note = ""
	if int(said.chapter) > 0:
		speech_title = tr("Chapter %d: %s") % [int(said.chapter), tr(FolkStory.chapter(int(said.chapter)).title)]
	_set_look("PERRY", Color(0.58, 0.64, 0.98))
	open_menu()


func _focus_default() -> void:
	for key: String in buttons:
		var b := buttons[key] as Button
		if is_instance_valid(b) and not b.disabled and b.is_inside_tree():
			b.grab_focus()
			return
	super()


func _refresh() -> void:
	if _page == null or director == null:
		return
	var focused := get_viewport().gui_get_focus_owner() if is_inside_tree() else null
	var keep := String(focused.name) if focused and _page.is_ancestor_of(focused) else ""
	for c in _page.get_children():
		_page.remove_child(c)
		c.queue_free()
	buttons = {}
	_focus_scrolls.clear()
	match mode:
		&"person":
			_build_person()
		&"mail":
			_build_mail()
		&"trader":
			_build_trader()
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


func _button(key: String, s: String, color: Color, font_size: int, min_size: Vector2, on_press: Callable,
		off: bool = false) -> BouncyButton:
	var b := MetaStyle.make_button(s, color, font_size, min_size)
	b.name = key
	b.disabled = off
	b.pressed.connect(on_press)
	buttons[key] = b
	return b


# --- A person -----------------------------------------------------------------------------

func _who_column(sheet: StringName, role: String, hearts: int, to_next: int) -> VBoxContainer:
	var left := FolkUi.vbox(10)
	left.custom_minimum_size = Vector2(350, 0)
	left.add_child(FolkUi.portrait(sheet, Vector2(350, 360)))
	var role_label := FolkUi.wrapped(role, 24, Color(UiKit.CREAM, 0.85))
	role_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	left.add_child(role_label)
	if hearts >= 0:
		var row := FolkUi.hearts_row(hearts, 44.0)
		row.alignment = BoxContainer.ALIGNMENT_CENTER
		left.add_child(row)
		var next := FolkUi.label(tr("Next heart: %d more") % to_next if to_next > 0 else tr("Best friends"), 22,
			Color(1.0, 0.7, 0.75), false)
		next.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		left.add_child(next)
	return left


func _speech_card() -> PanelContainer:
	var card := FolkUi.card(FolkUi.CARD_DARK)
	card.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.custom_minimum_size = Vector2(0, 200)
	card.add_child(scroll)
	var v := FolkUi.vbox(8)
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(v)
	if speech_title != "":
		v.add_child(FolkUi.label(speech_title, 30, UiKit.GOLD))
	var text := FolkUi.wrapped(speech if speech_title != "" else "\"%s\"" % speech, 26 if speech_title != "" else 32)
	text.name = "Speech"
	v.add_child(text)
	if speech_note != "":
		v.add_child(FolkUi.label(speech_note, 26, _note_color))
	return card


func _build_person() -> void:
	var f := FolkCatalog.get_folk(folk_id)
	var cols := FolkUi.hbox(24)
	cols.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_page.add_child(cols)
	cols.add_child(_who_column(f.sheet, f.role, director.get_hearts(folk_id), director.get_points_to_next(folk_id)))
	var right := FolkUi.vbox(14)
	right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	cols.add_child(right)
	right.add_child(_speech_card())
	right.add_child(_request_card())
	right.add_child(_gift_card(f))


func _request_card() -> PanelContainer:
	var card := FolkUi.card()
	var row := FolkUi.hbox(16)
	card.add_child(row)
	var r := director.get_request(folk_id)
	var v := FolkUi.vbox(2)
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(v)
	v.add_child(FolkUi.label("A FAVOUR", 22, UiKit.GOLD))
	if r.is_empty():
		v.add_child(FolkUi.wrapped("Nothing more to ask. You did all three.", 24, Color(UiKit.CREAM, 0.8)))
		return card
	if r.locked:
		v.add_child(FolkUi.wrapped(tr("Has something to ask, once you know each other better (%d hearts).") % int(r.hearts), 24,
			Color(UiKit.CREAM, 0.8)))
		return card
	v.add_child(FolkUi.wrapped("\"%s\"" % tr(r.text), 24))
	var have := FolkUi.label("%d / %d" % [int(r.have), int(r.need)], 34, UiKit.OK if int(r.have) >= int(r.need) else UiKit.CREAM)
	row.add_child(have)
	row.add_child(FolkUi.icon(UiKit.COIN, 36))
	row.add_child(FolkUi.label("+%d" % int(r.coins), 30, UiKit.GOLD))
	if r.has("deliver"):
		row.add_child(_button("Deliver", "HAND OVER", MetaStyle.GREEN, 28, Vector2(220, 64), _on_deliver,
			not director.can_deliver_request(folk_id)))
	return card


func _gift_card(f: Dictionary) -> PanelContainer:
	var card := FolkUi.card()
	var v := FolkUi.vbox(8)
	card.add_child(v)
	var gifted := director.gifted_today(folk_id)
	v.add_child(FolkUi.label(tr("GIVE A GIFT") if not gifted else tr("GIVE A GIFT (tomorrow: one a day)"), 22, UiKit.GOLD))
	var gifts := director.get_giftables()
	if gifts.is_empty():
		v.add_child(FolkUi.wrapped("Your bag is empty. Flowers make a fine gift: three to a bunch.", 24, Color(UiKit.CREAM, 0.8)))
		return card
	var scroll := ScrollContainer.new()
	scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.custom_minimum_size = Vector2(0, 92)
	v.add_child(scroll)
	keep_focus_visible(scroll, 40.0)
	var row := FolkUi.hbox(10)
	scroll.add_child(row)
	for entry: Array in gifts:
		var item: StringName = entry[0]
		var known := director.get_known_reaction(folk_id, item)
		var text := "%s (%d)" % [FolkCatalog.item_name(item), int(entry[1])]
		if known != &"":
			text += "\n" + tr(FolkUi.REACTION_WORDS[known])
		var color: Color = MetaStyle.WOOD if known == &"" else (FolkUi.REACTION_COLORS[known] as Color).darkened(0.35)
		var b := _button("Gift_" + String(item), text, color, 22, Vector2(190, 78), _on_gift.bind(item), gifted)
		b.icon = _item_icon(item)
		b.expand_icon = true
		b.add_theme_constant_override("icon_max_width", 44)
		row.add_child(b)
	return card


func _item_icon(item: StringName) -> Texture2D:
	if item == &"flowers":
		return UiKit.FLOWER
	var path := String(ItemCatalog.get_item(item).get("icon", ""))
	return load(path) as Texture2D if path != "" and ResourceLoader.exists(path) else null


func _on_gift(item: StringName) -> void:
	var how := director.give_gift(folk_id, item)
	if how == &"":
		return
	speech = tr(director.last_gift_line)
	speech_title = ""
	var points := GameState.get_folk_gift_points(how)
	speech_note = "%s (%s%d)" % [tr(FolkUi.REACTION_WORDS[how]).capitalize(), "+" if points >= 0 else "", points]
	_note_color = FolkUi.REACTION_COLORS[how]
	_refresh()


func _on_deliver() -> void:
	if director.deliver_request(folk_id):
		speech = tr(director.last_gift_line)
		speech_title = ""
		speech_note = tr("Favour done (+%d)") % GameConfig.FOLK_REQUEST_POINTS
		_note_color = UiKit.OK
		_refresh()


# --- The mailbox --------------------------------------------------------------------------

func _build_mail() -> void:
	var paper := FolkUi.card(FolkUi.PAPER)
	paper.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_page.add_child(paper)
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	paper.add_child(scroll)
	var v := FolkUi.vbox(14)
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(v)
	var head := MetaStyle.label(tr("From: %s") % tr(letter.get("from", "?")), 26, FolkUi.PAPER_INK.lightened(0.25), false, 0)
	v.add_child(head)
	var body_text := MetaStyle.label(FolkStory.join(letter.get("text", [])), 30, FolkUi.PAPER_INK, false, 0)
	body_text.name = "Letter"
	body_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	body_text.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.add_child(body_text)
	var row := FolkUi.hbox(16)
	row.alignment = BoxContainer.ALIGNMENT_END
	_page.add_child(row)
	if director.has_mail():
		row.add_child(_button("Next", tr("NEXT LETTER (%d)") % director.get_mail().size(), MetaStyle.YELLOW, 28, Vector2(320, 64),
			_on_next_letter))
	row.add_child(_button("Done", "PUT IT AWAY", MetaStyle.GREEN, 28, Vector2(260, 64), close))


func _on_next_letter() -> void:
	var next := director.read_next_letter()
	if next.is_empty():
		close()
		return
	letter = next
	_refresh()


# --- Perry --------------------------------------------------------------------------------

func _build_trader() -> void:
	var cols := FolkUi.hbox(24)
	cols.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_page.add_child(cols)
	cols.add_child(_who_column(&"folk_perry", "From the blue side. Was never here.", -1, 0))
	var right := FolkUi.vbox(14)
	right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	cols.add_child(right)
	right.add_child(_speech_card())
	if director.can_deliver_letter():
		var card := FolkUi.card()
		var row := FolkUi.hbox(16)
		card.add_child(row)
		row.add_child(FolkUi.icon(_item_icon(&"gift_invitation"), 56))
		row.add_child(FolkUi.wrapped("Granny's letter. For his boss.", 26))
		row.add_child(_button("Letter", "GIVE IT TO PERRY", MetaStyle.PURPLE, 26, Vector2(300, 64), _on_letter))
		right.add_child(card)
	for w: Array in GameConfig.FOLK_TRADER_WARES:
		var id: StringName = w[0]
		var card := FolkUi.card()
		var row := FolkUi.hbox(16)
		card.add_child(row)
		var gives: Dictionary = w[2]
		row.add_child(FolkUi.icon(_item_icon(StringName(gives.keys()[0])) if gives.keys()[0] != "coins" else UiKit.COIN, 52))
		var v := FolkUi.vbox(0)
		v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(v)
		v.add_child(FolkUi.label(FolkUi.goods_text(gives), 28))
		v.add_child(FolkUi.label(tr("for %s") % FolkUi.goods_text(w[1]), 22, Color(UiKit.CREAM, 0.8), false))
		row.add_child(FolkUi.label(tr("%d left today") % director.get_ware_left(id), 22, Color(UiKit.CREAM, 0.7), false))
		row.add_child(_button("Ware_" + String(id), "TRADE", MetaStyle.BLUE, 28, Vector2(200, 64), _on_ware.bind(id),
			director.get_ware_problem(id) != ""))
		right.add_child(card)


func _on_ware(id: StringName) -> void:
	if director.buy_ware(id):
		speech = tr("Pleasure. I mean: this never happened.")
		speech_title = ""
		_refresh()


func _on_letter() -> void:
	if director.deliver_letter():
		speech = tr(FolkStory.PERRY_LETTER_THANKS)
		speech_title = ""
		_refresh()
