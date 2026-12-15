class_name SkillsScreen
extends GameMenu
## v0.12 SKILL: the skills screen ([L], action open_skills; child "Screen" of SkillsDirector,
## canvas layer 5). Left: the eight skills (icon, level, xp bar, a "!" when a technique waits).
## Right: the picked skill: what it is, what earns xp, the level bonus now, and the three
## technique levels with their two options. A technique is picked with TWO presses (the first
## arms the card, the second learns it): it is kept for the whole run.
## It only shows what GameState / SkillsDirector say and calls director.choose().
## `buttons` (name -> Button: "skill_<id>", "tech_<id>") is what tests and the pad focus use.

const ICONS := {
	&"farming": &"sprout", &"combat": &"fist", &"woodcraft": &"axe", &"fishing": &"drop",
	&"mining": &"diamond", &"cooking": &"drumstick", &"husbandry": &"heart", &"charm": &"sunglasses",
}
const CARD := Color(0.2, 0.15, 0.12, 0.96)
const CARD_DARK := Color(0.13, 0.1, 0.09, 0.96)
const DIM := Color(1, 0.94, 0.84, 0.55)

var director: SkillsDirector
var selected: StringName = &"farming"
## The technique armed by a first press (&"" = none).
var armed: StringName = &""
var buttons: Dictionary = {}

var _list: VBoxContainer
var _detail: VBoxContainer
var _prompts: PromptBar


func _init() -> void:
	title_text = "SKILLS"
	title_color = Color(0.6, 0.95, 0.5)
	accent = Color(0.6, 0.95, 0.5)
	panel_rect = Rect2(160, 60, 1600, 960)


func _ready() -> void:
	super()
	Events.skills_changed.connect(func() -> void:
		if visible:
			_refresh())


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed(&"open_skills") and not event.is_echo():
		if visible:
			close()
			get_viewport().set_input_as_handled()
		elif can_open():
			open_menu()
			get_viewport().set_input_as_handled()
		return
	super(event)


## Not over another menu, a pause, the game over screen or the guided tutorial.
func can_open() -> bool:
	if get_tree().paused or GameState.is_game_over:
		return false
	if get_tree().get_first_node_in_group("player") == null:
		return false
	var tutorial := get_tree().get_first_node_in_group("tutorial")
	return not (tutorial != null and tutorial.has_method("is_active") and tutorial.is_active())


func open_menu() -> void:
	if not visible:
		armed = &""
		var pending := director.get_pending() if director else []
		if not pending.is_empty():
			selected = pending[0].skill
	super()


func _build_content(b: VBoxContainer) -> void:
	var cols := HBoxContainer.new()
	cols.name = "Cols"
	cols.add_theme_constant_override("separation", 22)
	cols.size_flags_vertical = Control.SIZE_EXPAND_FILL
	b.add_child(cols)
	_list = VBoxContainer.new()
	_list.name = "List"
	_list.custom_minimum_size = Vector2(500, 0)
	_list.add_theme_constant_override("separation", 8)
	cols.add_child(_list)
	var frame := PanelContainer.new()
	frame.name = "DetailFrame"
	frame.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	frame.add_theme_stylebox_override("panel", UiKit.sub_panel())
	cols.add_child(frame)
	_detail = VBoxContainer.new()
	_detail.name = "Detail"
	_detail.add_theme_constant_override("separation", 8)
	frame.add_child(_detail)
	_prompts = GameMenu.prompt_bar([[&"ui_nav", "pick"], [&"ui_accept", "choose"], [&"ui_cancel", "close"]])
	_prompts.name = "Prompts"
	b.add_child(_prompts)


func _focus_default() -> void:
	var b := buttons.get("skill_%s" % selected) as Button
	if is_instance_valid(b) and b.is_inside_tree():
		b.grab_focus()
		return
	super()


func _refresh() -> void:
	if _list == null or director == null:
		return
	var focused := get_viewport().gui_get_focus_owner() if is_inside_tree() else null
	var keep := String(focused.name) if focused and (_list.is_ancestor_of(focused) or _detail.is_ancestor_of(focused)) else ""
	for box: Node in [_list, _detail]:
		for c in box.get_children():
			box.remove_child(c)
			c.queue_free()
	buttons = {}
	for skill in SkillCatalog.ids():
		var row := SkillRow.new()
		row.name = "skill_%s" % skill
		row.setup(skill, skill == selected, director.has_pending(skill))
		row.pressed.connect(_select.bind(skill))
		row.focus_entered.connect(_select.bind(skill, false))
		_list.add_child(row)
		buttons[String(row.name)] = row
	_build_detail()
	if keep != "":
		_restore_focus.call_deferred(keep)


func _restore_focus(key: String) -> void:
	if not visible:
		return
	var again := buttons.get(key) as Button
	if is_instance_valid(again) and again.is_inside_tree() and not again.disabled:
		again.grab_focus()


func _select(skill: StringName, refocus: bool = true) -> void:
	if skill == selected:
		return
	selected = skill
	armed = &""
	_refresh()
	if refocus:
		_restore_focus.call_deferred("skill_%s" % skill)


func _build_detail() -> void:
	var info := SkillCatalog.get_skill(selected)
	if info.is_empty():
		return
	var level := GameState.get_skill_level(selected)
	var color: Color = info.color
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 16)
	_detail.add_child(head)
	var icon := PerkIcon.new()
	icon.icon = ICONS.get(selected, &"star")
	icon.custom_minimum_size = Vector2(84, 84)
	head.add_child(icon)
	var title := MetaStyle.label("%s  -  %s" % [tr(String(info.name)).to_upper(), tr("LEVEL %d") % level], 44, color, true, 10)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	head.add_child(title)
	var prog := SkillCatalog.level_progress(GameState.get_skill_xp(selected))
	var xp_text := tr("MAX LEVEL") if prog.y == 0 else tr("%d / %d xp") % [prog.x, prog.y]
	var xp := MetaStyle.label(xp_text, 26, UiKit.CREAM, false, 5)
	xp.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	head.add_child(xp)
	_detail.add_child(_line(tr(String(info.desc)), 24, UiKit.CREAM))
	_detail.add_child(_line(tr("Earns xp: %s") % tr(String(info.earn)), 22, DIM))
	var bonus := tr("At level 1 there is no bonus yet. Every level adds a little.") if level <= 1 else director.bonus_text(selected)
	_detail.add_child(_line(tr("Now: %s") % bonus, 24, color))
	if level < GameConfig.SKILL_MAX_LEVEL:
		_detail.add_child(_line(tr("Next level: %s") % director.bonus_text(selected, level + 1), 22, DIM))
	for tech_level in GameConfig.SKILL_TECH_LEVELS:
		_build_tier(tech_level, level, color)


func _line(s: String, font_size: int, color: Color) -> Label:
	var l := MetaStyle.label(s, font_size, color, false, 5)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	return l


func _build_tier(tech_level: int, level: int, color: Color) -> void:
	var pick := GameState.get_technique_pick(selected, tech_level)
	var unlocked := level >= tech_level
	var head := tr("LEVEL %d TECHNIQUE") % tech_level
	if not unlocked:
		head += "  -  " + tr("locked")
	elif pick == &"":
		head += "  -  " + tr("choose one (for the whole run)")
	_detail.add_child(MetaStyle.label(head, 24, color if unlocked else DIM, true, 6))
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 14)
	row.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_detail.add_child(row)
	for tech in SkillCatalog.get_choices(selected, tech_level):
		var card := TechCard.new()
		card.name = "tech_%s" % tech.id
		var kind := &"locked"
		if pick == tech.id:
			kind = &"chosen"
		elif pick != &"":
			kind = &"passed"
		elif unlocked:
			kind = &"armed" if armed == tech.id else &"open"
		card.setup(tech, kind, color)
		card.pressed.connect(_on_card.bind(tech.id))
		row.add_child(card)
		buttons[String(card.name)] = card


func _on_card(id: StringName) -> void:
	if director.get_choice_problem(id) != "":
		UiKit.cue(&"ui_deny")
		return
	if armed != id:
		armed = id
		Events.sfx_cue.emit(&"technique_arm", Vector2.ZERO)
		_refresh()
		_restore_focus.call_deferred("tech_%s" % id)
		return
	armed = &""
	director.choose(id)  # emits skills_changed -> _refresh()
	_restore_focus.call_deferred("tech_%s" % id)


# --- Widgets --------------------------------------------------------------------------------

## One skill in the list: icon, name, level, xp bar, "!" when a technique waits.
class SkillRow extends Button:
	var skill: StringName
	var is_selected: bool = false
	var pending: bool = false
	var _icon: PerkIcon

	func setup(p_skill: StringName, p_selected: bool, p_pending: bool) -> void:
		skill = p_skill
		is_selected = p_selected
		pending = p_pending
		custom_minimum_size = Vector2(500, 88)
		size_flags_vertical = Control.SIZE_EXPAND_FILL
		focus_mode = Control.FOCUS_ALL
		for st in ["normal", "hover", "pressed", "focus", "disabled"]:
			add_theme_stylebox_override(st, StyleBoxEmpty.new())
		_icon = PerkIcon.new()
		_icon.icon = SkillsScreen.ICONS.get(skill, &"star")
		_icon.position = Vector2(12, 10)
		_icon.size = Vector2(66, 66)
		add_child(_icon)
		focus_entered.connect(queue_redraw)
		focus_exited.connect(queue_redraw)

	func _draw() -> void:
		var info := SkillCatalog.get_skill(skill)
		var color: Color = info.color
		var r := Rect2(Vector2.ZERO, size)
		var bg := UiKit.box(SkillsScreen.CARD if is_selected else SkillsScreen.CARD_DARK, 16,
			color if is_selected else UiKit.INK, 4 if is_selected else 2)
		draw_style_box(bg, r)
		if has_focus():
			draw_style_box(UiKit.box(Color(0, 0, 0, 0), 16, UiKit.GOLD, 4), r)
		var level := GameState.get_skill_level(skill)
		draw_string(UiKit.TITLE_FONT, Vector2(92, 38), tr(String(info.name)), HORIZONTAL_ALIGNMENT_LEFT, 260, 30, color)
		var lv := tr("Lv %d") % level
		draw_string(UiKit.TITLE_FONT, Vector2(size.x - 164, 38), lv, HORIZONTAL_ALIGNMENT_RIGHT, 100, 30, UiKit.CREAM)
		var prog := SkillCatalog.level_progress(GameState.get_skill_xp(skill))
		var fill := 1.0 if prog.y == 0 else float(prog.x) / float(prog.y)
		var bar := Rect2(92, 52, size.x - 92 - 50, 18)
		draw_style_box(UiKit.box(Color(0.05, 0.03, 0.03), 9), bar)
		if fill > 0.0:
			draw_style_box(UiKit.box(color, 9), Rect2(bar.position, Vector2(maxf(18.0, bar.size.x * fill), bar.size.y)))
		if pending:
			var c := Vector2(size.x - 26, 26)
			draw_circle(c, 17, UiKit.GOLD)
			draw_string(UiKit.TITLE_FONT, c + Vector2(-17, 11), "!", HORIZONTAL_ALIGNMENT_CENTER, 34, 30, UiKit.INK)


## One technique option. kind: locked, open, armed, chosen, passed.
class TechCard extends Button:
	var tech: Dictionary
	var kind: StringName = &"locked"
	var color: Color = Color.WHITE

	func setup(p_tech: Dictionary, p_kind: StringName, p_color: Color) -> void:
		tech = p_tech
		kind = p_kind
		color = p_color
		custom_minimum_size = Vector2(0, 150)
		size_flags_horizontal = Control.SIZE_EXPAND_FILL
		size_flags_vertical = Control.SIZE_EXPAND_FILL
		focus_mode = Control.FOCUS_ALL
		for st in ["normal", "hover", "pressed", "focus", "disabled"]:
			add_theme_stylebox_override(st, StyleBoxEmpty.new())
		focus_entered.connect(queue_redraw)
		focus_exited.connect(queue_redraw)

	func _draw() -> void:
		var r := Rect2(Vector2.ZERO, size)
		var bg := SkillsScreen.CARD
		var rim := UiKit.INK
		var ink := UiKit.CREAM
		match kind:
			&"locked", &"passed":
				bg = SkillsScreen.CARD_DARK
				ink = Color(1, 0.94, 0.84, 0.4)
			&"armed":
				bg = Color(0.3, 0.24, 0.1, 0.98)
				rim = UiKit.GOLD
			&"chosen":
				bg = Color(color.r * 0.28, color.g * 0.28, color.b * 0.28, 0.98)
				rim = color
		draw_style_box(UiKit.box(bg, 16, rim, 4), r)
		if has_focus():
			draw_style_box(UiKit.box(Color(0, 0, 0, 0), 16, UiKit.GOLD, 4), r.grow(3))
		var w := size.x - 36
		draw_string(UiKit.TITLE_FONT, Vector2(18, 38), tr(String(tech.name)), HORIZONTAL_ALIGNMENT_LEFT, w, 30,
			color if kind in [&"open", &"armed", &"chosen"] else ink)
		draw_multiline_string(UiKit.BODY_FONT, Vector2(18, 66), tr(String(tech.text)), HORIZONTAL_ALIGNMENT_LEFT, w, 21, 3, ink)
		var tag := ""
		var tag_color := UiKit.GOLD
		match kind:
			&"open":
				tag = tr("PRESS TO PICK")
			&"armed":
				tag = tr("PRESS AGAIN TO LEARN")
			&"chosen":
				tag = tr("LEARNED")
				tag_color = color
			&"passed":
				tag = tr("NOT TAKEN")
				tag_color = ink
			&"locked":
				tag = tr("Needs level %d") % int(tech.level)
				tag_color = ink
		draw_string(UiKit.TITLE_FONT, Vector2(18, size.y - 14), tag, HORIZONTAL_ALIGNMENT_LEFT, w, 20, tag_color)
