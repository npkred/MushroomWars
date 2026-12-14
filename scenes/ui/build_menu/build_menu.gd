extends GameMenu
## Village build menu (v0.7). Opens on Events.open_build_menu_requested(site_id).
## - Empty lot: building cards grouped by category (DEFENSES, WORKSHOPS, HOMES,
##   ECONOMY, FUN), only what this lot takes (BuildSite.accepts()), coin + wood
##   costs, lock badges from GameState.get_build_problem(). Click/Enter builds.
## - Built lot: an upgrade panel: the building on a stage with its level badge
##   and HP, level pips, NOW -> NEXT stats, the cost, why you can't yet, and a
##   big UPGRADE button (GameState.upgrade_building()).
## Pauses the game while open. Esc / X closes.

const CARD_SIZE := Vector2(300, 476)
const CARDS_PER_ROW := 5
const CATEGORY_TAGS := {&"work": "WORKSHOP", &"home": "HOME", &"economy": "SHOP", &"defense": "DEFENSE", &"fun": "FUN"}
const HELPER_ICON := preload("res://assets/sprites/characters/helper_red.png")
const LOT_ICON := preload("res://assets/sprites/village/hd/build_site.png")
## Seconds the BUILT! stamp shows before the menu closes.

var site_id: String = ""
## The BuildSite node (null if none has that id, e.g. in tests).
var site: Node = null
## &"build" (empty lot) or &"upgrade" (a building stands here).
var mode: StringName = &"build"
var cards: Array[ItemCard] = []
var upgrade_button: BouncyButton
var stage: ArtStage

var _build_view: VBoxContainer
var _upgrade_view: HBoxContainer
var _sections: HFlowContainer
var _ladder: Control
var _lot_hint: Label
var _stage_panel: PanelContainer
var _empty_box: VBoxContainer
var _lot_label: Label
var _empty_label: Label
var _up_name: Label
var _up_desc: Label
var _up_pips: Control
var _up_stats: GridContainer
var _up_cost_holder: HBoxContainer
var _up_problem: Label
var _up_level_label: Label
var _closing: bool = false


## v0.9 PAD: "(press T)" follows the device (Controls.fill_prompt()).
const NUDGE_TEXT := "Grow your Town Hall (press T) to unlock more buildings."

var _nudge: Label


func _init() -> void:
	title_text = "BUILD"
	title_color = Color(0.55, 0.9, 0.4)
	accent = Color(0.55, 0.85, 0.35)


func _ready() -> void:
	super()
	Events.open_build_menu_requested.connect(open)
	Events.village_level_changed.connect(func(_l: int, _u: bool) -> void: _refresh())
	Events.building_health_changed.connect(func(id: String, _c: int, _m: int) -> void:
		if visible and id == site_id:
			_refresh())


func open(p_site_id: String) -> void:
	site_id = p_site_id
	site = _find_site(site_id)
	_closing = false
	mode = &"upgrade" if GameState.get_building_at(site_id) else &"build"
	_build_view.visible = mode == &"build"
	_upgrade_view.visible = mode == &"upgrade"
	if mode == &"build":
		_rebuild_cards()
	var was_open := visible
	open_menu()
	if not was_open and mode == &"build":
		for i in cards.size():
			var card := cards[i]
			card.modulate.a = 0.0
			var tw := card.create_tween()
			tw.tween_interval(0.04 + i * 0.05)
			tw.tween_callback(func() -> void: card.bounce(0.6))
			tw.tween_property(card, "modulate:a", 1.0, 0.12)


func get_card(id: StringName) -> ItemCard:
	for card in cards:
		if card.spec.get("id") == id:
			return card
	return null


## Building ids this lot takes, in catalog order.
func get_offered_ids() -> Array[StringName]:
	var ids: Array[StringName] = []
	for data in BuildingCatalog.all():
		if _accepts(data):
			ids.append(data.id)
	return ids


func _accepts(data: BuildingData) -> bool:
	if site and site.has_method("accepts"):
		return site.accepts(data)
	return data.lot_kind == &"village"


func _find_site(id: String) -> Node:
	for s in get_tree().get_nodes_in_group("build_site"):
		if String(s.name) == id or str(s.get("site_id")) == id:
			return s
	return null


func _lot_kind() -> StringName:
	return StringName(str(site.get("lot_kind"))) if site and site.get("lot_kind") != null else &"village"


# --- UI -----------------------------------------------------------------------------------

func _build_content(b: VBoxContainer) -> void:
	_build_view = VBoxContainer.new()
	_build_view.name = "BuildView"
	_build_view.add_theme_constant_override("separation", 10)
	_build_view.size_flags_vertical = Control.SIZE_EXPAND_FILL
	b.add_child(_build_view)
	var info := HBoxContainer.new()
	info.add_theme_constant_override("separation", 14)
	_build_view.add_child(info)
	var lot_icon := TextureRect.new()
	lot_icon.texture = LOT_ICON
	lot_icon.custom_minimum_size = Vector2(84, 50)
	lot_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	lot_icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	info.add_child(lot_icon)
	_lot_label = MetaStyle.label("VILLAGE LOT", 30, UiKit.GOLD, true, 7)
	_lot_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	info.add_child(_lot_label)
	_lot_hint = MetaStyle.label("", 22, Color(1, 0.92, 0.8, 0.8), false, 5)
	_lot_hint.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_lot_hint.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_lot_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	info.add_child(_lot_hint)

	var stage_panel := PanelContainer.new()
	_stage_panel = stage_panel
	stage_panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var sb := UiKit.sub_panel(Color(0.19, 0.14, 0.11, 0.97), 22)
	sb.content_margin_top = 14
	stage_panel.add_theme_stylebox_override("panel", sb)
	_build_view.add_child(stage_panel)
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	stage_panel.add_child(scroll)
	keep_focus_visible(scroll, 64.0)
	var pad := MarginContainer.new()
	pad.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	for side in ["left", "right", "top", "bottom"]:
		pad.add_theme_constant_override("margin_" + side, 10)
	scroll.add_child(pad)
	# Category sections sit side by side and wrap: few buildings = one tidy row.
	_sections = HFlowContainer.new()
	_sections.name = "Sections"
	_sections.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_sections.add_theme_constant_override("h_separation", 48)
	_sections.add_theme_constant_override("v_separation", 26)
	pad.add_child(_sections)
	# Empty lot state: a big lock and a nudge towards the Town Hall.
	_empty_box = VBoxContainer.new()
	_empty_box.name = "EmptyBox"
	_empty_box.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_empty_box.alignment = BoxContainer.ALIGNMENT_CENTER
	_empty_box.add_theme_constant_override("separation", 18)
	_build_view.add_child(_empty_box)
	var lock := TextureRect.new()
	lock.texture = UiKit.LOCK
	lock.custom_minimum_size = Vector2(150, 150)
	lock.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	lock.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	lock.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_empty_box.add_child(lock)
	_empty_label = MetaStyle.label("Nothing can be built on this lot yet.", 46, UiKit.CREAM, true, 10)
	_empty_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_empty_box.add_child(_empty_label)
	var nudge := MetaStyle.label(NUDGE_TEXT, 28, Color(UiKit.CREAM, 0.75), false, 6)
	nudge.name = "Nudge"
	nudge.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_empty_box.add_child(nudge)
	_nudge = nudge
	var prompts := GameMenu.prompt_bar([[&"ui_nav", "pick"], [&"ui_accept", "build"], [&"ui_cancel", "close"]])
	prompts.name = "Prompts"
	_build_view.add_child(prompts)

	_build_upgrade_view(b)


func _build_upgrade_view(b: VBoxContainer) -> void:
	_upgrade_view = HBoxContainer.new()
	_upgrade_view.name = "UpgradeView"
	_upgrade_view.add_theme_constant_override("separation", 36)
	_upgrade_view.size_flags_vertical = Control.SIZE_EXPAND_FILL
	b.add_child(_upgrade_view)
	stage = ArtStage.new()
	stage.name = "Stage"
	stage.custom_minimum_size = Vector2(640, 760)
	stage.art_scale = 1.3
	_upgrade_view.add_child(stage)

	var right := VBoxContainer.new()
	right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right.add_theme_constant_override("separation", 14)
	_upgrade_view.add_child(right)
	_up_name = MetaStyle.label("Guard Hut", 62, Color.WHITE, true, 14)
	right.add_child(_up_name)
	_up_desc = MetaStyle.label("", 26, Color(UiKit.CREAM, 0.85), false, 5)
	_up_desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_up_desc.custom_minimum_size = Vector2(800, 0)
	right.add_child(_up_desc)

	var lv_row := HBoxContainer.new()
	lv_row.add_theme_constant_override("separation", 18)
	right.add_child(lv_row)
	_up_level_label = MetaStyle.label("LEVEL 1", 40, UiKit.GOLD, true, 9)
	_up_level_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	lv_row.add_child(_up_level_label)
	_up_pips = UiKit.pips_control(17.0)
	_up_pips.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	lv_row.add_child(_up_pips)

	var stats_panel := PanelContainer.new()
	stats_panel.add_theme_stylebox_override("panel", UiKit.sub_panel())
	right.add_child(stats_panel)
	_up_stats = GridContainer.new()
	_up_stats.columns = 4
	_up_stats.add_theme_constant_override("h_separation", 30)
	_up_stats.add_theme_constant_override("v_separation", 8)
	stats_panel.add_child(_up_stats)

	var ladder_caption := MetaStyle.label("ALL LEVELS", 26, Color(UiKit.CREAM, 0.7), true, 6)
	right.add_child(ladder_caption)
	_ladder = Control.new()
	_ladder.name = "Ladder"
	_ladder.custom_minimum_size = Vector2(0, 150)
	_ladder.draw.connect(_draw_ladder)
	right.add_child(_ladder)

	var spacer := Control.new()
	spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	right.add_child(spacer)

	var cost_row := HBoxContainer.new()
	cost_row.add_theme_constant_override("separation", 20)
	right.add_child(cost_row)
	var cost_caption := MetaStyle.label("UPGRADE COST", 30, Color(UiKit.CREAM, 0.85), true, 7)
	cost_caption.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	cost_row.add_child(cost_caption)
	_up_cost_holder = HBoxContainer.new()
	cost_row.add_child(_up_cost_holder)
	_up_problem = MetaStyle.label("", 30, UiKit.DENY, true, 7)
	right.add_child(_up_problem)
	upgrade_button = MetaStyle.make_button("UPGRADE", MetaStyle.GREEN, 50, Vector2(720, 112))
	upgrade_button.name = "UpgradeButton"
	upgrade_button.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	upgrade_button.breathe = true
	upgrade_button.pressed.connect(_on_upgrade_pressed)
	right.add_child(upgrade_button)
	var prompts := GameMenu.prompt_bar([["", "Wrecked buildings are repaired for free at dawn."],
		[&"ui_accept", "upgrade"], [&"ui_cancel", "close"]])
	prompts.name = "Prompts"
	right.add_child(prompts)


func _process(delta: float) -> void:
	super(delta)
	if visible and mode == &"upgrade" and _ladder:
		_ladder.queue_redraw()


func _focus_default() -> void:
	if mode == &"upgrade":
		if upgrade_button.is_visible_in_tree():
			upgrade_button.grab_focus()
	elif not cards.is_empty():
		if cards[0].is_inside_tree():
			cards[0].grab_focus()
	else:
		super()


# --- Refresh --------------------------------------------------------------------------------

func _refresh() -> void:
	if _sections == null:
		return
	if _nudge:
		_nudge.text = Controls.fill_prompt(NUDGE_TEXT)
	if mode == &"build":
		_refresh_build()
	else:
		_refresh_upgrade()


func _rebuild_cards() -> void:
	for child in _sections.get_children():
		_sections.remove_child(child)
		child.queue_free()
	cards.clear()
	var by_cat := {}
	for id in get_offered_ids():
		var data := BuildingCatalog.get_by_id(id)
		if not by_cat.has(data.category):
			by_cat[data.category] = []
		(by_cat[data.category] as Array).append(data)
	var order: Array = UiKit.CATEGORY_ORDER.duplicate()
	for cat in by_cat:
		if not order.has(cat):
			order.append(cat)
	for cat in order:
		if not by_cat.has(cat):
			continue
		var section := VBoxContainer.new()
		section.name = "Section_" + String(cat)
		section.add_theme_constant_override("separation", 22)
		section.add_child(_section_header(cat))
		_sections.add_child(section)
		var row: HBoxContainer = null
		for data: BuildingData in by_cat[cat]:
			if row == null or row.get_child_count() >= CARDS_PER_ROW:
				row = HBoxContainer.new()
				row.add_theme_constant_override("separation", 22)
				section.add_child(row)
			var card := ItemCard.new()
			card.name = "Card_" + String(data.id)
			card.custom_minimum_size = CARD_SIZE
			card.art_height = 200.0
			card.set_spec(_spec_for(data))
			card.pressed.connect(_on_card_pressed.bind(card))
			row.add_child(card)
			cards.append(card)
	_empty_box.visible = cards.is_empty()
	_stage_panel.visible = not cards.is_empty()


func _section_header(cat: StringName) -> Control:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	var bar := ColorRect.new()
	bar.color = UiKit.accent(cat)
	bar.custom_minimum_size = Vector2(10, 40)
	row.add_child(bar)
	var l := MetaStyle.label(UiKit.CATEGORY_NAMES.get(cat, String(cat).to_upper()), 34, UiKit.accent(cat), true, 8)
	row.add_child(l)
	return row


func _refresh_build() -> void:
	var kind := _lot_kind()
	title_label.text = "BUILD A DEFENSE" if kind == &"defense" else "BUILD IN YOUR VILLAGE"
	_lot_label.text = tr("%s LOT  -  TOWN HALL LV %d") % [tr("DEFENSE") if kind == &"defense" else tr("VILLAGE"), GameState.village_level]
	_lot_hint.text = "Defenses guard your village against the night waves." if kind == &"defense" \
			else Controls.fill_prompt("Huts bring a mushroom helper. Chop trees for wood ([E] on a tree).")
	var ids := get_offered_ids()
	_empty_box.visible = ids.is_empty()
	_stage_panel.visible = not ids.is_empty()
	if ids != cards.map(func(c: ItemCard) -> StringName: return c.spec.get("id")):
		_rebuild_cards()
		return
	for card in cards:
		card.set_spec(_spec_for(BuildingCatalog.get_by_id(card.spec.get("id"))))


func _spec_for(data: BuildingData) -> Dictionary:
	var problem := GameState.get_build_problem(data.id)
	var hd := BuildingArt.load_tex(BuildingArt.hd_path(data.texture.resource_path)) if data.texture else null
	var info: Array = [[UiKit.HEART, tr("%d HP") % data.max_hp]]
	if data.housing > 0:
		info.append([UiKit.VILLAGER, "+%d" % data.housing])
	elif data.job != GameConfig.HelperJob.NONE:
		info.append([HELPER_ICON, "HELPER"])
	if data.max_level > 1:
		info.append([UiKit.STAR, tr("LV 1-%d") % data.max_level])
	var owned := GameState.count_buildings(data.id)
	var s := {
		"id": data.id, "title": data.display_name, "desc": data.description, "desc_lines": 3,
		"tag": CATEGORY_TAGS.get(data.category, String(data.category).to_upper()), "accent": UiKit.accent(data.category),
		"art": hd if hd else data.texture, "art_scale": 0.75 if hd else 0.55,
		"price": Vector2i(data.coin_cost, data.wood_cost),
		"ok_coins": GameState.coins >= data.coin_cost, "ok_wood": GameState.wood >= data.wood_cost,
		"info": info, "state": &"build",
	}
	if owned > 0:
		s.ribbon = tr("YOU HAVE %d") % owned
		s.ribbon_color = Color(0.35, 0.55, 0.85)
	if data.unlock_village_level > GameState.village_level:
		s.state = &"locked"
		s.lock = tr("TOWN HALL LV %d") % data.unlock_village_level
	elif problem == "You already have one":
		s.state = &"owned"
		s.button = "ONLY ONE"
	return s


func _refresh_upgrade() -> void:
	var data := GameState.get_building_at(site_id)
	if data == null:
		return
	title_label.text = "UPGRADE"
	var level := GameState.get_building_level(site_id)
	var maxed := level >= data.max_level
	var hd := BuildingArt.load_tex(BuildingArt.hd_path(data.texture.resource_path)) if data.texture else null
	stage.art = hd if hd else data.texture
	stage.art_scale = 1.4 if hd else 0.9
	stage.level = level
	stage.accent = UiKit.accent(data.category)
	var max_hp := GameState.get_building_max_hp(site_id)
	var hp := max_hp
	if site and site.get("hp") != null:
		hp = int(site.get("hp"))
	stage.wrecked = site != null and site.has_method("is_wrecked") and site.is_wrecked()
	stage.hp_ratio = float(hp) / maxf(1.0, max_hp)
	stage.hp_text = tr("HP %d / %d") % [hp, max_hp]
	_up_name.text = data.display_name
	_up_desc.text = data.description
	_up_level_label.text = tr("LEVEL %d") % level
	_up_pips.set_meta(&"level", level)
	_up_pips.set_meta(&"max", maxi(1, data.max_level))
	_up_pips.queue_redraw()
	_ladder.queue_redraw()
	# NOW -> NEXT table.
	for child in _up_stats.get_children():
		_up_stats.remove_child(child)
		child.queue_free()
	_stat_row("", "NOW", "" if maxed else "NEXT", true)
	_stat_row("Level", str(level), "" if maxed else str(level + 1))
	_stat_row("Max HP", str(max_hp), "" if maxed else str(max_hp + data.hp_per_level))
	if data.housing > 0:
		_stat_row("Villagers", str(data.housing * level), "" if maxed else str(data.housing * (level + 1)))
	# Cost + problem + button.
	for child in _up_cost_holder.get_children():
		_up_cost_holder.remove_child(child)
		child.queue_free()
	var cost := GameState.get_building_upgrade_cost(site_id)
	var problem := GameState.get_building_upgrade_problem(site_id)
	if maxed:
		_up_cost_holder.add_child(MetaStyle.label("---", 34, Color(UiKit.CREAM, 0.6), true, 7))
		upgrade_button.text = "MAX LEVEL!"
		MetaStyle.style_button(upgrade_button, MetaStyle.PURPLE, 50, 20)
	else:
		_up_cost_holder.add_child(UiKit.cost_box(cost, 36, GameState.coins >= cost.x, GameState.wood >= cost.y))
		upgrade_button.text = tr("UPGRADE TO LV %d") % (level + 1)
		MetaStyle.style_button(upgrade_button, MetaStyle.GREEN if problem == "" else Color(0.45, 0.36, 0.3), 50, 20)
	_up_problem.text = "" if maxed else problem
	if stage.wrecked:
		_up_problem.text = "Wrecked! It stops working until dawn (free repair)."


## One tile per level: done (gold), next (green), later (dim, with its Town Hall need).
func _draw_ladder() -> void:
	var data := GameState.get_building_at(site_id)
	if data == null:
		return
	var level := GameState.get_building_level(site_id)
	var n := maxi(1, data.max_level)
	var gap := 14.0
	var w := minf(200.0, (_ladder.size.x - gap * (n - 1)) / n)
	var h := _ladder.size.y - 8.0
	var t := Time.get_ticks_msec() / 1000.0
	for i in n:
		var lv := i + 1
		var r := Rect2(Vector2(i * (w + gap), 4), Vector2(w, h))
		var done := lv <= level
		var is_next := lv == level + 1
		var bg := Color(0.32, 0.25, 0.12) if done else (Color(0.16, 0.26, 0.13) if is_next else Color(0.17, 0.13, 0.11))
		var rim := UiKit.GOLD if done else (UiKit.OK if is_next else Color(0.36, 0.3, 0.26))
		if lv == level:
			r = r.grow(2.0 + sin(t * 3.0))
		_ladder.draw_style_box(UiKit.box(bg, 16, rim, 4 if (done or is_next) else 2), r)
		var fc := Color.WHITE if (done or is_next) else Color(1, 1, 1, 0.45)
		UiKit.text(_ladder, UiKit.TITLE_FONT, r.position + Vector2(0, 40), tr("LV %d") % lv, 32, fc, 7, HORIZONTAL_ALIGNMENT_CENTER, r.size.x)
		var hp := data.max_hp + data.hp_per_level * i
		UiKit.text(_ladder, UiKit.BODY_FONT, r.position + Vector2(0, 78), tr("%d HP") % hp, 22, Color(UiKit.CREAM, 0.9 if (done or is_next) else 0.45), 5, HORIZONTAL_ALIGNMENT_CENTER, r.size.x)
		if data.housing > 0:
			UiKit.text(_ladder, UiKit.BODY_FONT, r.position + Vector2(0, 104), tr("%d villagers") % (data.housing * lv), 20, Color(UiKit.CREAM, 0.8 if (done or is_next) else 0.4), 5, HORIZONTAL_ALIGNMENT_CENTER, r.size.x)
		if done:
			UiKit.draw_pill(_ladder, Vector2(r.get_center().x, r.end.y - 18), "DONE" if lv < level else "NOW", 16, UiKit.GOLD, UiKit.INK, Vector2(12, 5))
		elif lv > GameState.village_level:
			UiKit.draw_pill(_ladder, Vector2(r.get_center().x, r.end.y - 18), tr("TOWN HALL %d") % lv, 15, Color(0.5, 0.2, 0.18), Color.WHITE, Vector2(12, 5))
		elif is_next:
			UiKit.draw_pill(_ladder, Vector2(r.get_center().x, r.end.y - 18), "NEXT", 16, UiKit.OK, UiKit.INK, Vector2(12, 5))


func _stat_row(label: String, now: String, next: String, header: bool = false) -> void:
	var c := Color(UiKit.CREAM, 0.7) if header else UiKit.CREAM
	var fs := 24 if header else 32
	_up_stats.add_child(MetaStyle.label(label, fs, c, true, 6))
	_up_stats.add_child(MetaStyle.label(now, fs, c if header else Color.WHITE, true, 7))
	_up_stats.add_child(MetaStyle.label("" if next == "" else ">", fs, UiKit.GOLD, true, 6))
	_up_stats.add_child(MetaStyle.label(next, fs, c if header else UiKit.OK, true, 7))


# --- Actions ---------------------------------------------------------------------------------

func _on_card_pressed(card: ItemCard) -> void:
	if _closing:
		return
	var id: StringName = card.spec.get("id")
	var data := BuildingCatalog.get_by_id(id)
	var problem := GameState.get_build_problem(id)
	if problem != "" or (site != null and not _accepts(data)):
		card.deny()
		UiKit.cue(&"ui_deny")
		var short := problem.to_upper()
		if problem == "Not enough coins":
			short = tr("NEED %d MORE") % (data.coin_cost - GameState.coins)
		elif problem == "Not enough wood":
			short = tr("NEED %d WOOD") % (data.wood_cost - GameState.wood)
		fx.float_text(card.get_art_center(), short, UiKit.DENY, 30)
		return
	if not GameState.build(site_id, id):
		card.deny()
		UiKit.cue(&"ui_deny")
		return
	card.bounce(1.0)
	card.stamp("BUILT!", UiKit.OK)
	UiKit.cue(&"ui_buy")
	fx.fly(wallet_point(&"coins"), card.get_footer_center(), clampi(data.coin_cost / 8, 4, 14), UiKit.COIN)
	if data.wood_cost > 0:
		fx.fly(wallet_point(&"wood"), card.get_footer_center(), clampi(data.wood_cost / 4, 3, 10), UiKit.WOOD)
	fx.burst(card.get_art_center(), Color(0.7, 1, 0.5), 18, 150.0)
	Events.show_message.emit(tr("Built a %s!") % tr(data.display_name))
	_closing = true
	var tw := create_tween()
	tw.tween_interval(GameConfig.U1_BUILT_CLOSE_SEC)
	tw.tween_callback(func() -> void:
		if _closing:
			close())


func _on_upgrade_pressed() -> void:
	var data := GameState.get_building_at(site_id)
	if data == null:
		return
	var problem := GameState.get_building_upgrade_problem(site_id)
	if problem != "":
		upgrade_button._wobble = 1.0
		UiKit.cue(&"ui_deny")
		fx.float_text(upgrade_button.get_global_rect().get_center() + Vector2(0, -60), problem.to_upper(), UiKit.DENY, 34)
		return
	var cost := GameState.get_building_upgrade_cost(site_id)
	if GameState.upgrade_building(site_id):
		var to := stage.get_global_rect().get_center()
		fx.fly(wallet_point(&"coins"), to, clampi(cost.x / 10, 4, 16), UiKit.COIN)
		if cost.y > 0:
			fx.fly(wallet_point(&"wood"), to, clampi(cost.y / 6, 3, 10), UiKit.WOOD)
		stage.celebrate()
		fx.burst(to, UiKit.GOLD, 20, 220.0)
		fx.confetti(Rect2(stage.get_global_rect().position, Vector2(stage.size.x, 100)), 50)
		fx.float_text(to + Vector2(0, -120), tr("LEVEL %d!") % GameState.get_building_level(site_id), UiKit.GOLD, 64)
		UiKit.cue(&"ui_upgrade")
		Events.show_message.emit(tr("%s upgraded to Lv %d!") % [tr(data.display_name), GameState.get_building_level(site_id)])
	_refresh()


func close() -> void:
	_closing = false
	super()
