class_name SkillChip
extends Control
## v0.12 SKILL: the small pulsing "new technique" chip in the HUD (its own Control on the
## director's CanvasLayer 3; GameConfig.SKILL_CHIP_RECT, left edge above the meal chip).
## Only there while a technique choice is waiting; hidden while a menu is open, while the
## tutorial runs, with the main HUD and at game over. Code-drawn; it only reads the director.

const BG := Color(0.1, 0.07, 0.06, 0.86)

var director: SkillsDirector
## What it says now ("" = hidden): tests read it.
var text: String = ""

var _menu_open: bool = false
var _t: float = 0.0
var _color: Color = UiKit.GOLD


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	position = GameConfig.SKILL_CHIP_RECT.position
	size = GameConfig.SKILL_CHIP_RECT.size
	Events.menu_visibility_changed.connect(func(open: bool) -> void:
		_menu_open = open
		refresh())
	Events.skills_changed.connect(refresh)
	Events.controls_changed.connect(refresh)
	Events.input_device_changed.connect(func(_p: int, _pad: bool) -> void: refresh())
	Events.language_changed.connect(func(_c: String) -> void: refresh())
	refresh.call_deferred()


func refresh() -> void:
	text = ""
	if director == null or not is_inside_tree():
		return
	var pending := director.get_pending()
	if pending.is_empty():
		return
	var info := SkillCatalog.get_skill(pending[0].skill)
	_color = info.color
	if pending.size() == 1:
		text = Controls.fill_prompt(tr("[L] New %s technique") % tr(String(info.name)))
	else:
		text = Controls.fill_prompt(tr("[L] %d new techniques") % pending.size())
	queue_redraw()


func _allowed() -> bool:
	if _menu_open or GameState.is_game_over or not is_inside_tree():
		return false
	var tree := get_tree()
	if tree.get_first_node_in_group("player") == null:
		return false
	var tutorial := tree.get_first_node_in_group("tutorial")
	if tutorial != null and tutorial.has_method("is_active") and tutorial.is_active():
		return false
	var scene := tree.current_scene
	var hud := scene.get_node_or_null("HUD") as CanvasLayer if scene else null
	return hud == null or hud.visible


func _process(delta: float) -> void:
	visible = text != "" and _allowed()
	if visible:
		_t += delta
		queue_redraw()


func _draw() -> void:
	if text == "":
		return
	var pulse := 0.5 + 0.5 * sin(_t * 5.0)
	var r := Rect2(Vector2.ZERO, size)
	draw_style_box(UiKit.box(BG, 16, _color.lerp(Color.WHITE, pulse * 0.6), 4), r)
	draw_circle(Vector2(28, size.y / 2.0), 13.0 + pulse * 4.0, UiKit.GOLD)
	draw_string(UiKit.TITLE_FONT, Vector2(11, size.y / 2.0 + 10), "!", HORIZONTAL_ALIGNMENT_CENTER, 34, 28, UiKit.INK)
	var fs := UiKit.fit_size(UiKit.TITLE_FONT, text, 24, size.x - 66)
	draw_string(UiKit.TITLE_FONT, Vector2(52, size.y / 2.0 + fs * 0.36), text, HORIZONTAL_ALIGNMENT_LEFT, size.x - 60, fs, UiKit.CREAM)
