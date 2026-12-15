class_name FolkJournal
extends GameMenu
## v0.12 FOLK: the journal ([N], action open_journal; a child of FolkDirector, layer 5).
## Three pages (LB / RB or Q / E turn them):
##   &"folk"      the six folk: hearts, what you found out they like, what each heart paid
##   &"requests"  the favour each of them is on
##   &"story"     the feud, chapter by chapter, and the letters you have read
## Read-only: it shows what FolkDirector says and never creates saved state.

const PAGES: Array[StringName] = [&"folk", &"requests", &"story"]
const PAGE_NAMES := {&"folk": "FOLK", &"requests": "FAVOURS", &"story": "THE FEUD"}

var director: FolkDirector
var page: StringName = &"folk"
var buttons: Dictionary = {}
## The story entry shown: "c<n>" for a chapter, "l<letter id>" for a letter.
var story_pick: String = ""

var _tabs: HBoxContainer
var _page: VBoxContainer


func _init() -> void:
	layer = 5
	title_text = "JOURNAL"
	title_color = Color(1.0, 0.8, 0.55)
	accent = Color(0.9, 0.62, 0.35)
	panel_rect = Rect2(110, 60, 1700, 960)


func _ready() -> void:
	super()
	Events.folk_changed.connect(func() -> void:
		if visible:
			_refresh())


func _build_content(b: VBoxContainer) -> void:
	_tabs = FolkUi.hbox(10)
	_tabs.name = "Tabs"
	b.add_child(_tabs)
	for p in PAGES:
		var tab := MetaStyle.make_button(PAGE_NAMES[p], MetaStyle.WOOD, 28, Vector2(240, 58))
		tab.name = "Tab_" + String(p)
		tab.pressed.connect(show_page.bind(p))
		_tabs.add_child(tab)
	_page = FolkUi.vbox(12)
	_page.name = "Page"
	_page.size_flags_vertical = Control.SIZE_EXPAND_FILL
	b.add_child(_page)
	var prompts := GameMenu.prompt_bar([[&"ui_tab_next", "page"], [&"ui_nav", "pick"], [&"ui_cancel", "close"]])
	prompts.name = "Prompts"
	b.add_child(prompts)


## [N] again closes it (the director that opened it is paused while it is up).
func _menu_input(event: InputEvent) -> void:
	if event.is_action_pressed(&"open_journal") and not event.is_echo():
		close()
		get_viewport().set_input_as_handled()


func show_page(p: StringName) -> void:
	page = p
	_refresh()


func _tab_step(step: int) -> bool:
	show_page(PAGES[posmod(PAGES.find(page) + step, PAGES.size())])
	(_tabs.get_node("Tab_" + String(page)) as Button).grab_focus.call_deferred()
	return true


func _focus_default() -> void:
	(_tabs.get_node("Tab_" + String(page)) as Button).grab_focus()


func _refresh() -> void:
	if _page == null or director == null:
		return
	for p in PAGES:
		var tab := _tabs.get_node("Tab_" + String(p)) as Button
		MetaStyle.style_button(tab, MetaStyle.YELLOW if p == page else MetaStyle.WOOD, 28)
	for c in _page.get_children():
		_page.remove_child(c)
		c.queue_free()
	buttons = {}
	_focus_scrolls.clear()
	match page:
		&"folk":
			_build_folk()
		&"requests":
			_build_requests()
		&"story":
			_build_story()


# --- Folk ---------------------------------------------------------------------------------

func _build_folk() -> void:
	var grid := GridContainer.new()
	grid.columns = 3
	grid.add_theme_constant_override("h_separation", 14)
	grid.add_theme_constant_override("v_separation", 14)
	grid.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_page.add_child(grid)
	for f in FolkCatalog.FOLK:
		grid.add_child(_folk_card(f))


func _folk_card(f: Dictionary) -> PanelContainer:
	var id: StringName = f.id
	var met := director.has_met(id)
	var hearts := director.get_hearts(id)
	var card := FolkUi.card()
	card.name = "Card_" + String(id)
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	card.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var row := FolkUi.hbox(12)
	card.add_child(row)
	var pic := FolkUi.portrait(f.sheet, Vector2(130, 150))
	pic.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	if not met:
		pic.modulate = Color(0.1, 0.08, 0.08)
	row.add_child(pic)
	var v := FolkUi.vbox(4)
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(v)
	v.add_child(FolkUi.label(f.name if met else "???", 30, (f.color as Color).lightened(0.3)))
	v.add_child(FolkUi.hearts_row(hearts, 28.0))
	if not met:
		v.add_child(FolkUi.wrapped("Somebody in the village. Go and say hello.", 20, Color(UiKit.CREAM, 0.7)))
		return card
	v.add_child(FolkUi.wrapped(f.role, 20, Color(UiKit.CREAM, 0.8)))
	var likes: PackedStringArray = []
	var hates: PackedStringArray = []
	for item: String in director.get_known(id):
		var how := FolkCatalog.reaction(id, StringName(item))
		if how == &"loved":
			likes.insert(0, FolkCatalog.item_name(StringName(item)) + "!")
		elif how == &"liked":
			likes.append(FolkCatalog.item_name(StringName(item)))
		elif how == &"disliked":
			hates.append(FolkCatalog.item_name(StringName(item)))
	v.add_child(FolkUi.wrapped(tr("Likes: %s") % (", ".join(likes) if not likes.is_empty() else tr("find out with gifts")), 20,
		Color(1.0, 0.72, 0.76)))
	if not hates.is_empty():
		v.add_child(FolkUi.wrapped(tr("Hates: %s") % ", ".join(hates), 20, Color(0.78, 0.68, 0.95)))
	if hearts > 0:
		v.add_child(FolkUi.wrapped(tr(f.hearts[hearts - 1].text), 20, UiKit.GOLD))
	if hearts < 5:
		v.add_child(FolkUi.label(tr("Next heart: %d more") % director.get_points_to_next(id), 18, Color(UiKit.CREAM, 0.6), false))
	return card


# --- Favours ------------------------------------------------------------------------------

func _build_requests() -> void:
	for f in FolkCatalog.FOLK:
		var id: StringName = f.id
		var card := FolkUi.card()
		card.name = "Request_" + String(id)
		var row := FolkUi.hbox(16)
		card.add_child(row)
		row.add_child(FolkUi.portrait(f.sheet, Vector2(84, 96)))
		var v := FolkUi.vbox(2)
		v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(v)
		var done := director.get_requests_done(id)
		v.add_child(FolkUi.label("%s  (%d / %d)" % [tr(f.name), done, (f.requests as Array).size()], 26, (f.color as Color).lightened(0.3)))
		var r := director.get_request(id)
		if r.is_empty():
			v.add_child(FolkUi.wrapped("All favours done.", 22, UiKit.OK))
		elif r.locked:
			v.add_child(FolkUi.wrapped(tr("Will ask for something at %d hearts.") % int(r.hearts), 22, Color(UiKit.CREAM, 0.7)))
		elif not r.asked:
			v.add_child(FolkUi.wrapped("Has a favour to ask. Go and talk.", 22, UiKit.GOLD))
		else:
			v.add_child(FolkUi.wrapped("\"%s\"" % tr(r.text), 22))
			row.add_child(FolkUi.label("%d / %d" % [int(r.have), int(r.need)], 32,
				UiKit.OK if int(r.have) >= int(r.need) else UiKit.CREAM))
			row.add_child(FolkUi.icon(UiKit.COIN, 32))
			row.add_child(FolkUi.label("+%d" % int(r.coins), 26, UiKit.GOLD))
		_page.add_child(card)


# --- The feud -----------------------------------------------------------------------------

func _build_story() -> void:
	var cols := FolkUi.hbox(18)
	cols.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_page.add_child(cols)
	var list_scroll := ScrollContainer.new()
	list_scroll.custom_minimum_size = Vector2(470, 0)
	list_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	cols.add_child(list_scroll)
	keep_focus_visible(list_scroll, 40.0)
	var list := FolkUi.vbox(8)
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	list_scroll.add_child(list)
	if story_pick == "":
		story_pick = "c%d" % maxi(1, director.get_open_chapters())
	for c in FolkStory.CHAPTERS:
		var n := int(c.n)
		var open := director.is_chapter_open(n)
		var key := "c%d" % n
		var b := MetaStyle.make_button("%d. %s" % [n, tr(c.title) if open else "???"],
			MetaStyle.YELLOW if key == story_pick else (MetaStyle.WOOD if open else Color(0.3, 0.26, 0.24)), 24, Vector2(450, 54))
		b.name = "Story_" + key
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.pressed.connect(_pick_story.bind(key))
		buttons[b.name] = b
		list.add_child(b)
	var read := director.get_read_letters()
	if not read.is_empty():
		list.add_child(FolkUi.label("LETTERS", 22, UiKit.GOLD))
	for id: String in read:
		var l := FolkStory.letter(StringName(id))
		var key := "l" + id
		var b := MetaStyle.make_button(tr(l.get("title", id)), MetaStyle.YELLOW if key == story_pick else MetaStyle.WOOD, 22,
			Vector2(450, 48))
		b.name = "Story_" + key
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.pressed.connect(_pick_story.bind(key))
		buttons[b.name] = b
		list.add_child(b)

	var paper := FolkUi.card(FolkUi.PAPER)
	paper.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	cols.add_child(paper)
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	paper.add_child(scroll)
	var v := FolkUi.vbox(12)
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(v)
	var title := ""
	var text := ""
	if story_pick.begins_with("l"):
		var l := FolkStory.letter(StringName(story_pick.substr(1)))
		title = tr("From: %s") % tr(l.get("from", "?"))
		text = FolkStory.join(l.get("text", []))
	else:
		var c := FolkStory.chapter(int(story_pick.substr(1)))
		if director.is_chapter_open(int(c.n)):
			title = tr("Chapter %d: %s") % [int(c.n), tr(c.title)]
			text = FolkStory.join(c.text)
		else:
			title = tr("Chapter %d") % int(c.n)
			text = tr(c.hint)
	v.add_child(MetaStyle.label(title, 34, FolkUi.PAPER_INK, true, 0))
	var body_text := MetaStyle.label(text, 26, FolkUi.PAPER_INK, false, 0)
	body_text.name = "StoryText"
	body_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	body_text.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.add_child(body_text)


func _pick_story(key: String) -> void:
	story_pick = key
	_refresh()
	var again := buttons.get("Story_" + key) as Button
	if again:
		again.grab_focus.call_deferred()
