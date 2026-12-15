extends Control
## v0.12 CRAFT: the active meal on the HUD (own canvas layer 3, region GameConfig.CRAFT_CHIP_RECT):
## icon, name and a bar that runs down; or "FERTILIZER" while only that works. Hidden when
## there is nothing to show, while a menu is open, while the tutorial runs and when the HUD is off.

var director: Node

var _menu_open: bool = false
var _icon: Texture2D
var _icon_id: StringName = &""


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	position = GameConfig.CRAFT_CHIP_RECT.position
	size = GameConfig.CRAFT_CHIP_RECT.size
	visible = false
	Events.menu_visibility_changed.connect(func(open: bool) -> void: _menu_open = open)


func has_content() -> bool:
	return director != null and (director.get_meal() != &"" or GameState.is_fertilized())


func _allowed() -> bool:
	if _menu_open or GameState.is_game_over or not is_inside_tree():
		return false
	var tutorial := get_tree().get_first_node_in_group("tutorial")
	if tutorial != null and tutorial.has_method("is_active") and tutorial.is_active():
		return false
	var scene := get_tree().current_scene
	var hud := scene.get_node_or_null("HUD") as CanvasLayer if scene else null
	return hud == null or hud.visible


func _process(_delta: float) -> void:
	visible = has_content() and _allowed()
	if visible:
		queue_redraw()


func _draw() -> void:
	if director == null:
		return
	var meal: StringName = director.get_meal()
	var r := Rect2(Vector2.ZERO, size)
	draw_style_box(UiKit.box(Color(0.1, 0.07, 0.06, 0.82), 18, UiKit.INK, 3), r)
	var font := MetaStyle.TITLE_FONT
	if meal == &"":
		UiKit.text(self, font, Vector2(18, 39), "FERTILIZER: UNTIL DAWN", 22, Color(0.65, 1.0, 0.5), 6)
		return
	if meal != _icon_id:
		_icon_id = meal
		_icon = RecipeCatalog.item_icon(meal)
	if _icon:
		draw_texture_rect(_icon, Rect2(8, 6, 48, 48), false)
	var title := RecipeCatalog.item_name(meal)
	var fs := UiKit.fit_size(font, title, 24, size.x - 130.0)
	UiKit.text(self, font, Vector2(64, 28), title, fs, UiKit.CREAM, 6)
	var left: float = director.get_meal_left()
	var total := maxf(GameState.get_meal_sec(meal), 1.0)
	UiKit.text(self, font, Vector2(size.x - 66, 28), "%ds" % ceili(left), 22, UiKit.GOLD, 6, HORIZONTAL_ALIGNMENT_RIGHT, 54.0)
	var bar := Rect2(64, 37, size.x - 78, 12)
	draw_rect(bar, Color(0, 0, 0, 0.55))
	var k := clampf(left / total, 0.0, 1.0)
	draw_rect(Rect2(bar.position, Vector2(bar.size.x * k, bar.size.y)), Color(1.0, 0.72, 0.25) if k > 0.2 else Color(1.0, 0.4, 0.3))
	if GameState.is_fertilized():
		draw_circle(Vector2(size.x - 14, 12), 6.0, Color(0.55, 1.0, 0.4))
