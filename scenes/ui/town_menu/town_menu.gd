extends GameMenu
## v0.7 Town Hall menu (Main/TownMenu): T (open_town) or
## Events.open_town_menu_requested. Your village at a glance:
## - the Town Hall on a stage with its level badge and HP, the village level
##   pips and the big UPGRADE button (GameState.upgrade_village()) with its cost;
## - "NEXT LEVEL UNLOCKS": guns (WeaponCatalog.unlock_village_level), buildings
##   (BuildingCatalog), new lots (BuildSite unlock_level), Town Hall HP;
## - YOUR VILLAGE: population (Events.population_changed), the rival village
##   level, and every building you own (level, HP; click one to upgrade it).
## - v0.8 DAY JOBS: how many villagers farm / chop wood by day, with - / + buttons
##   (GameState.change_villager_job(); the rest are free to wander and chat).
## Pauses the game while open. Esc / T / X closes.

const TOWN_HALL_ART := preload("res://assets/sprites/buildings/hd/house_red.png")
const LOT_ICON := preload("res://assets/sprites/village/hd/build_site.png")
## v0.8 day jobs: [job, caption, tool icon].
const JOB_ROWS := [
	[&"farm", "FARMERS", preload("res://assets/sprites/tools/hd/watering_can.png")],
	[&"wood", "WOODCUTTERS", preload("res://assets/sprites/tools/hd/axe.png")],
]

var stage: ArtStage
var upgrade_button: BouncyButton
## Last population_changed(RED) numbers (-1 = never heard: count helpers).
var population: Vector2i = Vector2i(-1, -1)
var blue_level: int = 0
var unlock_tiles: Array[Control] = []
var building_rows: Array[Control] = []

var _pips: Control
var _level_label: Label
var _cost_holder: HBoxContainer
var _problem: Label
var _unlock_title: Label
var _unlock_grid: GridContainer
var _later_title: Label
var _later_box: VBoxContainer
var _pop_label: Label
var _pop_bar: ProgressBar
var _blue_label: Label
var _buildings_box: VBoxContainer
## v0.8: job -> {"count": Label, "minus": BouncyButton, "plus": BouncyButton}.
var job_controls: Dictionary = {}
var _free_label: Label


func _init() -> void:
	title_text = "TOWN HALL"
	title_color = UiKit.GOLD
	accent = Color(1.0, 0.75, 0.3)


func _ready() -> void:
	super()
	Events.open_town_menu_requested.connect(open)
	Events.population_changed.connect(_on_population_changed)
	Events.blue_village_level_changed.connect(func(l: int) -> void:
		blue_level = l
		if visible:
			_refresh())
	Events.village_level_changed.connect(func(_l: int, _u: bool) -> void:
		if visible:
			_refresh())
	Events.building_built.connect(func(_s: String, _b: StringName) -> void:
		if visible:
			_refresh())
	Events.villager_jobs_changed.connect(func(_f: int, _w: int) -> void:
		if visible:
			_refresh_jobs())


func open() -> void:
	open_menu()


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("open_town") and not event.is_echo():
		if visible:
			close()
			get_viewport().set_input_as_handled()
		elif not get_tree().paused and not GameState.is_game_over:
			open()
			get_viewport().set_input_as_handled()
		return
	super(event)


func _on_population_changed(team: int, count: int, capacity: int) -> void:
	if team == GameConfig.Team.RED:
		population = Vector2i(count, capacity)
		if visible:
			_refresh()


# --- UI -------------------------------------------------------------------------------------

func _build_content(b: VBoxContainer) -> void:
	var cols := HBoxContainer.new()
	cols.add_theme_constant_override("separation", 26)
	cols.size_flags_vertical = Control.SIZE_EXPAND_FILL
	b.add_child(cols)

	# Left: the Town Hall + level + upgrade.
	var left := VBoxContainer.new()
	left.add_theme_constant_override("separation", 10)
	left.custom_minimum_size = Vector2(560, 0)
	cols.add_child(left)
	stage = ArtStage.new()
	stage.name = "Stage"
	stage.art = TOWN_HALL_ART
	stage.art_scale = 1.0
	stage.custom_minimum_size = Vector2(560, 540)
	left.add_child(stage)
	var lv_row := HBoxContainer.new()
	lv_row.add_theme_constant_override("separation", 14)
	left.add_child(lv_row)
	_level_label = MetaStyle.label("VILLAGE LV 1", 34, UiKit.GOLD, true, 8)
	_level_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	lv_row.add_child(_level_label)
	_pips = UiKit.pips_control(15.0)
	_pips.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	lv_row.add_child(_pips)
	var cost_row := HBoxContainer.new()
	cost_row.add_theme_constant_override("separation", 16)
	left.add_child(cost_row)
	var cap := MetaStyle.label("COST", 28, Color(UiKit.CREAM, 0.8), true, 7)
	cap.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	cost_row.add_child(cap)
	_cost_holder = HBoxContainer.new()
	cost_row.add_child(_cost_holder)
	_problem = MetaStyle.label("", 26, UiKit.DENY, true, 6)
	left.add_child(_problem)
	upgrade_button = MetaStyle.make_button("UPGRADE", MetaStyle.GREEN, 44, Vector2(500, 104))
	upgrade_button.name = "UpgradeButton"
	upgrade_button.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	upgrade_button.breathe = true
	upgrade_button.pressed.connect(_on_upgrade_pressed)
	left.add_child(upgrade_button)

	# Middle: what the next level unlocks.
	var mid := PanelContainer.new()
	mid.add_theme_stylebox_override("panel", UiKit.sub_panel(Color(0.2, 0.15, 0.1, 0.97), 22))
	mid.custom_minimum_size = Vector2(530, 0)
	cols.add_child(mid)
	var mid_v := VBoxContainer.new()
	mid_v.add_theme_constant_override("separation", 12)
	mid.add_child(mid_v)
	_unlock_title = MetaStyle.label("NEXT LEVEL UNLOCKS", 36, UiKit.GOLD, true, 8)
	_unlock_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	mid_v.add_child(_unlock_title)
	_unlock_grid = GridContainer.new()
	_unlock_grid.columns = 1
	_unlock_grid.add_theme_constant_override("h_separation", 12)
	_unlock_grid.add_theme_constant_override("v_separation", 10)
	mid_v.add_child(_unlock_grid)
	var mid_spacer := Control.new()
	mid_spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	mid_v.add_child(mid_spacer)
	_later_title = MetaStyle.label("COMING LATER", 26, Color(UiKit.CREAM, 0.7), true, 6)
	mid_v.add_child(_later_title)
	_later_box = VBoxContainer.new()
	_later_box.name = "Later"
	_later_box.add_theme_constant_override("separation", 6)
	mid_v.add_child(_later_box)

	# Right: population, rival, your buildings.
	var right := PanelContainer.new()
	right.add_theme_stylebox_override("panel", UiKit.sub_panel(Color(0.17, 0.13, 0.12, 0.97), 22))
	right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	cols.add_child(right)
	var rv := VBoxContainer.new()
	rv.add_theme_constant_override("separation", 10)
	right.add_child(rv)
	var t2 := MetaStyle.label("YOUR VILLAGE", 36, Color(1, 0.55, 0.5), true, 8)
	t2.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	rv.add_child(t2)
	var pop_row := HBoxContainer.new()
	pop_row.add_theme_constant_override("separation", 10)
	rv.add_child(pop_row)
	var vic := TextureRect.new()
	vic.texture = UiKit.VILLAGER
	vic.custom_minimum_size = Vector2(54, 54)
	vic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	vic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	pop_row.add_child(vic)
	var pop_v := VBoxContainer.new()
	pop_v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	pop_v.add_theme_constant_override("separation", 2)
	pop_row.add_child(pop_v)
	_pop_label = MetaStyle.label("VILLAGERS 0", 28, Color.WHITE, true, 7)
	pop_v.add_child(_pop_label)
	_pop_bar = ProgressBar.new()
	_pop_bar.show_percentage = false
	_pop_bar.custom_minimum_size = Vector2(0, 18)
	_pop_bar.add_theme_stylebox_override("fill", UiKit.box(Color(1, 0.55, 0.45), 8, UiKit.INK, 2))
	pop_v.add_child(_pop_bar)
	_blue_label = MetaStyle.label("", 24, Color(0.55, 0.7, 1), true, 6)
	rv.add_child(_blue_label)
	_build_jobs(rv)
	var sep := ColorRect.new()
	sep.color = Color(1, 1, 1, 0.08)
	sep.custom_minimum_size = Vector2(0, 3)
	rv.add_child(sep)
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.follow_focus = true
	rv.add_child(scroll)
	_buildings_box = VBoxContainer.new()
	_buildings_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_buildings_box.add_theme_constant_override("separation", 8)
	scroll.add_child(_buildings_box)

	var prompts := GameMenu.prompt_bar([[&"ui_nav", "pick"], [&"ui_accept", "upgrade / open a building"],
		[[&"open_town", &"ui_cancel"], "close"]])
	prompts.name = "Prompts"
	b.add_child(prompts)


## DAY JOBS: one row per job (tool icon, name, - count +) and the free villagers.
func _build_jobs(parent: VBoxContainer) -> void:
	var box := PanelContainer.new()
	box.name = "Jobs"
	var sb := UiKit.box(Color(0.24, 0.19, 0.12, 0.92), 16, UiKit.INK, 3)
	sb.content_margin_left = 12
	sb.content_margin_right = 12
	sb.content_margin_top = 6
	sb.content_margin_bottom = 8
	box.add_theme_stylebox_override("panel", sb)
	parent.add_child(box)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 4)
	box.add_child(v)
	var head := HBoxContainer.new()
	v.add_child(head)
	var title := MetaStyle.label("DAY JOBS", 28, UiKit.GOLD, true, 7)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(title)
	_free_label = MetaStyle.label("FREE 0", 24, Color(UiKit.CREAM, 0.85), true, 6)
	_free_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	head.add_child(_free_label)
	for row_def in JOB_ROWS:
		var job: StringName = row_def[0]
		var row := HBoxContainer.new()
		row.name = "Job_" + String(job)
		row.add_theme_constant_override("separation", 8)
		v.add_child(row)
		var icon := TextureRect.new()
		icon.texture = row_def[2]
		icon.custom_minimum_size = Vector2(46, 44)
		icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		row.add_child(icon)
		var caption := MetaStyle.label(row_def[1], 24, Color.WHITE, true, 6)
		caption.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		caption.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		row.add_child(caption)
		var minus := MetaStyle.make_button("-", MetaStyle.RED, 30, Vector2(54, 48))
		minus.name = "Minus_" + String(job)
		minus.pressed.connect(_on_job_pressed.bind(job, -1))
		row.add_child(minus)
		var count := MetaStyle.label("0", 30, UiKit.GOLD, true, 7)
		count.custom_minimum_size = Vector2(46, 0)
		count.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		count.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		row.add_child(count)
		var plus := MetaStyle.make_button("+", MetaStyle.GREEN, 30, Vector2(54, 48))
		plus.name = "Plus_" + String(job)
		plus.pressed.connect(_on_job_pressed.bind(job, 1))
		row.add_child(plus)
		job_controls[job] = {"count": count, "minus": minus, "plus": plus}
	var tip := MetaStyle.label("By day they farm and chop near you first.", 18, Color(UiKit.CREAM, 0.7), false, 4)
	v.add_child(tip)


func _refresh_jobs() -> void:
	if _free_label == null:
		return
	var free := GameState.get_free_villagers()
	_free_label.text = tr("FREE %d") % free
	for job in job_controls:
		var c: Dictionary = job_controls[job]
		var n := GameState.get_villager_job_count(job)
		(c.count as Label).text = str(n)
		(c.minus as BouncyButton).modulate.a = 1.0 if n > 0 else 0.4
		(c.plus as BouncyButton).modulate.a = 1.0 if free > 0 else 0.4


func _on_job_pressed(job: StringName, delta: int) -> void:
	var c: Dictionary = job_controls.get(job, {})
	if not GameState.change_villager_job(job, delta):
		UiKit.cue(&"ui_deny")
		var b: BouncyButton = c.get("plus" if delta > 0 else "minus")
		if b:
			b._wobble = 1.0
		return
	UiKit.cue(&"ui_tab")
	var count: Label = c.get("count")
	if count:
		count.pivot_offset = count.size / 2.0
		count.scale = Vector2(1.4, 1.4)
		count.create_tween().tween_property(count, "scale", Vector2.ONE, 0.2).set_trans(Tween.TRANS_BACK)
	_refresh_jobs()


func _focus_default() -> void:
	upgrade_button.grab_focus()


# --- Refresh -----------------------------------------------------------------------------------

func _refresh() -> void:
	if stage == null:
		return
	var level := GameState.village_level
	var maxed := GameState.is_village_maxed()
	stage.level = level
	# The Town Hall as it looks now (tools/render_village.py: house_red_lv<N>.png).
	var art: Texture2D = null
	if level > 1:
		art = BuildingArt.load_tex(BuildingArt.variant(TOWN_HALL_ART.resource_path, "_lv%d" % level))
	stage.art = art if art else TOWN_HALL_ART
	var house := _red_house()
	var max_hp := GameState.get_red_house_max_hp()
	var hp := max_hp
	if house and house.get("health"):
		hp = int(house.health.current_health)
		max_hp = int(house.health.max_health)
	stage.hp_ratio = float(hp) / maxf(1.0, max_hp)
	stage.hp_text = tr("HP %d / %d") % [hp, max_hp]
	_level_label.text = tr("VILLAGE LV %d") % level
	_pips.set_meta(&"level", level)
	_pips.set_meta(&"max", GameConfig.VILLAGE_MAX_LEVEL)
	_pips.queue_redraw()
	for child in _cost_holder.get_children():
		_cost_holder.remove_child(child)
		child.queue_free()
	var problem := GameState.get_village_upgrade_problem()
	if maxed:
		_cost_holder.add_child(MetaStyle.label("---", 30, Color(UiKit.CREAM, 0.6), true, 7))
		upgrade_button.text = "MAX LEVEL!"
		MetaStyle.style_button(upgrade_button, MetaStyle.PURPLE, 44, 20)
		_problem.text = "Your village is as big as it gets!"
		_problem.add_theme_color_override("font_color", UiKit.GOLD)
	else:
		var cost := GameState.get_village_upgrade_cost()
		_cost_holder.add_child(UiKit.cost_box(cost, 34, GameState.coins >= cost.x, GameState.wood >= cost.y))
		upgrade_button.text = tr("UPGRADE TO LV %d") % (level + 1)
		MetaStyle.style_button(upgrade_button, MetaStyle.GREEN if problem == "" else Color(0.45, 0.36, 0.3), 44, 20)
		_problem.text = problem
		_problem.add_theme_color_override("font_color", UiKit.DENY)
	_refresh_unlocks(level + 1)
	_refresh_population()
	_refresh_jobs()
	_refresh_buildings()


## Every unlock of village level `next`: [{icon, name, kind}].
func get_unlocks(next: int) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if next > GameConfig.VILLAGE_MAX_LEVEL:
		return out
	for w in WeaponCatalog.all():
		if w.unlock_village_level == next:
			out.append({"icon": w.icon if w.icon else w.held_texture, "name": w.display_name, "kind": "NEW GUN" if w.kind == WeaponData.Kind.GUN else "WEAPON"})
	for d in BuildingCatalog.all():
		if d.unlock_village_level == next:
			var hd := BuildingArt.load_tex(BuildingArt.hd_path(d.texture.resource_path)) if d.texture else null
			out.append({"icon": hd if hd else d.texture, "name": d.display_name, "kind": "BUILDING"})
	var lots := {}
	for s in get_tree().get_nodes_in_group("build_site"):
		if int(s.get("unlock_level")) == next:
			var k := str(s.get("lot_kind"))
			lots[k] = int(lots.get(k, 0)) + 1
	for k in lots:
		var many: bool = lots[k] > 1
		var lot_text: String
		if k == "defense":
			lot_text = "+%d Defense lots" if many else "+%d Defense lot"
		else:
			lot_text = "+%d Village lots" if many else "+%d Village lot"
		out.append({"icon": LOT_ICON, "name": tr(lot_text) % lots[k], "kind": "LAND"})
	var any_levels := false
	for d in BuildingCatalog.all():
		any_levels = any_levels or d.max_level >= next
	if any_levels:
		out.append({"icon": UiKit.STAR, "name": tr("Buildings up to Lv %d") % next, "kind": "UPGRADES"})
	out.append({"icon": UiKit.HEART, "name": tr("+%d Town Hall HP") % GameConfig.TOWN_HALL_HP_PER_LEVEL, "kind": "TOUGHER"})
	return out


func _refresh_unlocks(next: int) -> void:
	for child in _unlock_grid.get_children():
		_unlock_grid.remove_child(child)
		child.queue_free()
	unlock_tiles.clear()
	if next > GameConfig.VILLAGE_MAX_LEVEL:
		_unlock_title.text = "EVERYTHING UNLOCKED!"
		_later_title.visible = false
		for child in _later_box.get_children():
			child.queue_free()
		# A trophy wall: every gun and building the village earned on the way up.
		_unlock_grid.columns = 3
		for lv in range(2, GameConfig.VILLAGE_MAX_LEVEL + 1):
			for u in get_unlocks(lv):
				if u.kind in ["NEW GUN", "WEAPON", "BUILDING"]:
					var tile := _trophy_tile(u)
					_unlock_grid.add_child(tile)
					unlock_tiles.append(tile)
		return
	_unlock_grid.columns = 1
	_unlock_title.text = tr("LV %d UNLOCKS") % next
	for u in get_unlocks(next):
		var tile := _unlock_tile(u)
		_unlock_grid.add_child(tile)
		unlock_tiles.append(tile)
	# The road after that: one compact row of icons per level.
	for child in _later_box.get_children():
		_later_box.remove_child(child)
		child.queue_free()
	for lv in range(next + 1, GameConfig.VILLAGE_MAX_LEVEL + 1):
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 8)
		var badge := MetaStyle.label(tr("LV %d") % lv, 26, UiKit.GOLD, true, 6)
		badge.custom_minimum_size = Vector2(70, 0)
		badge.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		row.add_child(badge)
		for u in get_unlocks(lv):
			if u.kind == "TOUGHER":
				continue
			var icon := TextureRect.new()
			icon.texture = u.icon
			icon.tooltip_text = u.name
			icon.custom_minimum_size = Vector2(64, 48)
			icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
			icon.modulate = Color(1, 1, 1, 0.75)
			row.add_child(icon)
		_later_box.add_child(row)
	_later_title.visible = _later_box.get_child_count() > 0


## Small square tile of the max-level trophy wall: art + name.
func _trophy_tile(u: Dictionary) -> Control:
	var p := PanelContainer.new()
	var sb := UiKit.box(Color(0.3, 0.22, 0.14, 0.9), 14, UiKit.INK, 3)
	sb.content_margin_left = 6
	sb.content_margin_right = 6
	sb.content_margin_top = 6
	sb.content_margin_bottom = 4
	p.add_theme_stylebox_override("panel", sb)
	p.custom_minimum_size = Vector2(158, 122)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 0)
	p.add_child(v)
	var icon := TextureRect.new()
	icon.texture = u.icon
	icon.custom_minimum_size = Vector2(140, 78)
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	v.add_child(icon)
	var name_label := MetaStyle.label(u.name, 18, Color.WHITE, true, 5)
	name_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	name_label.clip_text = true
	name_label.custom_minimum_size = Vector2(146, 0)
	v.add_child(name_label)
	return p


func _unlock_tile(u: Dictionary) -> Control:
	var p := PanelContainer.new()
	var sb := UiKit.box(Color(0.3, 0.22, 0.14, 0.9), 16, UiKit.INK, 3)
	sb.content_margin_left = 10
	sb.content_margin_right = 10
	sb.content_margin_top = 6
	sb.content_margin_bottom = 6
	p.add_theme_stylebox_override("panel", sb)
	p.custom_minimum_size = Vector2(460, 92)
	var hb := HBoxContainer.new()
	hb.add_theme_constant_override("separation", 8)
	p.add_child(hb)
	var icon := TextureRect.new()
	icon.texture = u.icon
	icon.custom_minimum_size = Vector2(120, 78)
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	hb.add_child(icon)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", -4)
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	hb.add_child(v)
	v.add_child(MetaStyle.label(u.kind, 18, UiKit.GOLD, true, 4))
	var name_label := MetaStyle.label(u.name, 30, Color.WHITE, true, 7)
	v.add_child(name_label)
	return p


func _refresh_population() -> void:
	var pop := population
	if pop.x < 0:
		var n := get_tree().get_nodes_in_group("red_helper").size()
		pop = Vector2i(n, n)
	if pop.y > 0:
		_pop_label.text = tr("VILLAGERS  %d / %d") % [pop.x, pop.y]
		_pop_bar.max_value = pop.y
		_pop_bar.value = pop.x
		_pop_bar.visible = true
	else:
		_pop_label.text = tr("VILLAGERS  %d") % pop.x
		_pop_bar.visible = false
	_blue_label.text = tr("Blue village: Lv %d") % blue_level if blue_level > 0 else "Blue village: watching you..."


func _refresh_buildings() -> void:
	for child in _buildings_box.get_children():
		_buildings_box.remove_child(child)
		child.queue_free()
	building_rows.clear()
	var ids: Array = GameState.village.keys()
	ids.sort()
	if ids.is_empty():
		var l := MetaStyle.label(Controls.fill_prompt("No buildings yet.\nPress E on an empty lot to build one!"), 24, Color(UiKit.CREAM, 0.7), false, 5)
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_buildings_box.add_child(l)
		return
	for id: String in ids:
		var row := _building_row(id)
		_buildings_box.add_child(row)
		building_rows.append(row)


func _building_row(id: String) -> Control:
	var data := GameState.get_building_at(id)
	var site_node: Node = null
	for s in get_tree().get_nodes_in_group("build_site"):
		if String(s.name) == id:
			site_node = s
	var level := GameState.get_building_level(id)
	var max_hp := GameState.get_building_max_hp(id)
	var hp := int(site_node.get("hp")) if site_node and site_node.get("hp") != null else max_hp
	var wrecked: bool = site_node != null and site_node.has_method("is_wrecked") and site_node.is_wrecked()
	var b := Button.new()
	b.name = "Row_" + id
	b.custom_minimum_size = Vector2(0, 74)
	b.focus_mode = Control.FOCUS_ALL
	b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	var normal := UiKit.box(Color(0.42, 0.14, 0.12, 0.9) if wrecked else Color(0.26, 0.2, 0.16, 0.9), 14, UiKit.INK, 3)
	b.add_theme_stylebox_override("normal", normal)
	b.add_theme_stylebox_override("hover", UiKit.box(Color(0.36, 0.28, 0.2, 0.95), 14, UiKit.GOLD, 3))
	b.add_theme_stylebox_override("pressed", UiKit.box(Color(0.22, 0.17, 0.13, 0.95), 14, UiKit.GOLD, 3))
	b.add_theme_stylebox_override("focus", UiKit.box(Color(0, 0, 0, 0), 14, UiKit.GOLD, 4))
	var hb := HBoxContainer.new()
	hb.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	hb.offset_left = 8
	hb.offset_right = -12
	hb.add_theme_constant_override("separation", 10)
	hb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	b.add_child(hb)
	var icon := TextureRect.new()
	var hd := BuildingArt.load_tex(BuildingArt.hd_path(data.texture.resource_path)) if data and data.texture else null
	icon.texture = hd if hd else (data.texture if data else null)
	icon.custom_minimum_size = Vector2(70, 66)
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hb.add_child(icon)
	var v := VBoxContainer.new()
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	v.add_theme_constant_override("separation", 0)
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hb.add_child(v)
	v.add_child(MetaStyle.label(data.display_name if data else id, 24, Color.WHITE, true, 6))
	var hp_bar := ProgressBar.new()
	hp_bar.show_percentage = false
	hp_bar.custom_minimum_size = Vector2(0, 12)
	hp_bar.max_value = maxi(1, max_hp)
	hp_bar.value = hp
	hp_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hp_bar.add_theme_stylebox_override("fill", UiKit.box(Color(0.4, 0.9, 0.35) if not wrecked else UiKit.DENY, 6, UiKit.INK, 2))
	v.add_child(hp_bar)
	var tag := MetaStyle.label("WRECKED" if wrecked else tr("LV %d") % level, 26, UiKit.DENY if wrecked else UiKit.GOLD, true, 7)
	tag.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	hb.add_child(tag)
	b.pressed.connect(_open_building.bind(id))
	return b


func _open_building(id: String) -> void:
	close()
	Events.open_build_menu_requested.emit(id)


func _red_house() -> Node:
	return get_tree().get_first_node_in_group("red_house")


# --- Actions -----------------------------------------------------------------------------------

func _on_upgrade_pressed() -> void:
	var problem := GameState.get_village_upgrade_problem()
	if problem != "":
		upgrade_button._wobble = 1.0
		UiKit.cue(&"ui_deny")
		fx.float_text(upgrade_button.get_global_rect().get_center() + Vector2(0, -70), problem.to_upper(), UiKit.DENY, 36)
		return
	var cost := GameState.get_village_upgrade_cost()
	if not GameState.upgrade_village():
		return
	var to := stage.get_global_rect().get_center()
	fx.fly(wallet_point(&"coins"), to, clampi(cost.x / 20, 5, 18), UiKit.COIN)
	if cost.y > 0:
		fx.fly(wallet_point(&"wood"), to, clampi(cost.y / 8, 3, 12), UiKit.WOOD)
	stage.celebrate()
	fx.burst(to, UiKit.GOLD, 24, 260.0)
	fx.confetti(Rect2(panel_rect.position, Vector2(panel_rect.size.x, 120)), 110)
	fx.float_text(to + Vector2(0, -150), tr("VILLAGE LV %d!") % GameState.village_level, UiKit.GOLD, 72)
	UiKit.cue(&"ui_upgrade")
	_refresh()
	for i in unlock_tiles.size():
		var tile := unlock_tiles[i]
		tile.pivot_offset = tile.custom_minimum_size / 2.0
		tile.scale = Vector2(0.3, 0.3)
		var tw := tile.create_tween()
		tw.tween_interval(0.15 + i * 0.06)
		tw.tween_property(tile, "scale", Vector2.ONE, 0.3).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
