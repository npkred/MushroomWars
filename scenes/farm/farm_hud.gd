class_name FarmHud
extends Control
## v0.10 [FARM] The farm's HUD widget (FarmWorks puts it on its own CanvasLayer 3), in the
## FARM region of the screen: x 20..320, y 770..838 (bottom left, above the weapon slots).
##   row 1  the watering can: a gauge with one segment per pour and "8/12"; it turns red
##          and blinks when the can is low, and says REFILL when it is empty
##   row 2  the seed chip (only once a second flower kind is unlocked): the button that
##          switches seeds (G / click the right stick), the seed's icon, name, cost and twist
## Code-drawn; it only reads GameState and listens to Events. Hidden while a menu is
## open, while the guided tutorial runs, inside menus-only moments (no player) and
## whenever the main HUD is hidden (trailer / screenshot scripts).

const REGION := Rect2(20, 770, 300, 68)
const ROW1 := Rect2(0, 0, 300, 30)
const ROW2 := Rect2(0, 34, 300, 34)
const BG := Color(0.1, 0.07, 0.06, 0.78)
const WATER := Color(0.3, 0.66, 1.0)
const WATER_LOW := Color(1.0, 0.36, 0.3)
const CAN_ICON := preload("res://assets/sprites/ui/hd/up_watering.png")

## What is shown now (tests read these).
var water: int = 0
var capacity: int = 0
var low: bool = false
var seed_kind: StringName = FlowerCatalog.DEFAULT
var seed_row_shown: bool = false

var _menu_open: bool = false
var _t: float = 0.0
## 1 -> 0 pops: the gauge after a pour / refill, the chip after a seed change.
var _water_pop: float = 0.0
var _seed_pop: float = 0.0
var _icons: Dictionary = {}


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	position = REGION.position
	size = REGION.size
	Events.menu_visibility_changed.connect(func(open: bool) -> void: _menu_open = open)
	Events.can_water_changed.connect(func(_w: int, _c: int) -> void: _water_pop = 1.0)
	Events.seed_selected.connect(func(_k: StringName) -> void: _seed_pop = 1.0)
	refresh()


func _process(delta: float) -> void:
	_t += delta
	_water_pop = maxf(0.0, _water_pop - delta * 3.0)
	_seed_pop = maxf(0.0, _seed_pop - delta * 3.0)
	visible = should_show()
	if visible:
		refresh()
		queue_redraw()


## Reads the can and the seed from GameState.
func refresh() -> void:
	water = GameState.get_can_water()
	capacity = GameState.get_can_capacity()
	low = GameState.is_can_low()
	seed_kind = GameState.get_selected_seed()
	seed_row_shown = GameState.get_unlocked_flowers().size() > 1


## Hidden while a menu is open, while the tutorial runs and when the main HUD is hidden.
func should_show() -> bool:
	if _menu_open or not is_inside_tree():
		return false
	var tree := get_tree()
	var tutorial := tree.get_first_node_in_group("tutorial")
	if tutorial != null and tutorial.has_method("is_active") and tutorial.is_active():
		return false
	if tree.get_first_node_in_group("player") == null:
		return false
	var main_hud := tree.root.get_node_or_null("Main/HUD") as CanvasLayer
	return main_hud == null or main_hud.visible


func _draw() -> void:
	_draw_water_row()
	if seed_row_shown:
		_draw_seed_row()


func _draw_water_row() -> void:
	var empty := water <= 0 and GameState.is_can_limited()
	var blink := 0.5 + 0.5 * sin(_t * 9.0)
	var bg := BG
	if empty:
		bg = BG.lerp(Color(0.5, 0.06, 0.05, 0.9), 0.4 + 0.4 * blink)
	draw_style_box(UiKit.box(bg, 14), ROW1)
	var pop := 1.0 + 0.18 * sin(_water_pop * PI)
	var icon := Rect2(Vector2(4, 0), Vector2(30, 30))
	draw_set_transform(icon.get_center(), -0.12 * sin(_water_pop * PI), Vector2(pop, pop))
	draw_texture_rect(CAN_ICON, Rect2(-icon.size / 2.0, icon.size), false)
	draw_set_transform(Vector2.ZERO)
	var color := WATER
	if low:
		color = WATER_LOW.lerp(Color.WHITE, 0.25 * blink)
	var bar := Rect2(40, 7, 176, 16)
	var fraction := float(water) / float(maxi(1, capacity))
	UiKit.draw_bar(self, bar, fraction, color, -1.0, 0.0, clampi(capacity, 1, 30))
	var label := "%d/%d" % [water, capacity]
	var label_color := UiKit.CREAM
	if empty:
		label = "REFILL"
		label_color = WATER_LOW.lerp(Color.WHITE, 0.5 * blink)
	elif low:
		label_color = WATER_LOW.lerp(Color.WHITE, 0.3)
	var fs := UiKit.fit_size(UiKit.TITLE_FONT, label, 20, 70.0, 12)
	UiKit.text(self, UiKit.TITLE_FONT, Vector2(222, 22), label, fs, label_color, 4, HORIZONTAL_ALIGNMENT_CENTER, 74.0)


func _draw_seed_row() -> void:
	draw_style_box(UiKit.box(BG, 14), ROW2)
	var y := ROW2.position.y
	ButtonGlyph.draw_glyph(self, &"cycle_seed", Rect2(Vector2(5, y + 4), Vector2(26, 26)))
	var pop := 1.0 + 0.25 * sin(_seed_pop * PI)
	var icon := Rect2(Vector2(36, y + 1), Vector2(32, 32))
	var tex := _icon(seed_kind)
	if tex:
		draw_set_transform(icon.get_center(), 0.0, Vector2(pop, pop))
		draw_texture_rect(tex, Rect2(-icon.size / 2.0, icon.size), false)
		draw_set_transform(Vector2.ZERO)
	var cost := GameState.get_seed_cost(seed_kind)
	var affordable := GameState.coins >= cost
	var cost_text := str(cost)
	var cost_w := UiKit.TITLE_FONT.get_string_size(cost_text, HORIZONTAL_ALIGNMENT_LEFT, -1, 18).x
	var right := ROW2.end.x - 8.0
	draw_texture_rect(UiKit.COIN, Rect2(Vector2(right - 18, y + 4), Vector2(18, 18)), false)
	UiKit.text(self, UiKit.TITLE_FONT, Vector2(right - 22 - cost_w, y + 19), cost_text, 18,
		UiKit.GOLD if affordable else UiKit.DENY, 4)
	var name_w := right - 30.0 - cost_w - 74.0
	var seed_name := FlowerCatalog.get_display_name(seed_kind)
	var color := FlowerCatalog.get_color(seed_kind).lerp(Color.WHITE, 0.25 + 0.5 * _seed_pop)
	UiKit.text(self, UiKit.TITLE_FONT, Vector2(74, y + 18), seed_name,
		UiKit.fit_size(UiKit.TITLE_FONT, seed_name, 19, name_w, 12), color, 4)
	var twist := FlowerCatalog.get_twist(seed_kind)
	UiKit.text(self, UiKit.BODY_FONT, Vector2(74, y + 30), twist,
		UiKit.fit_size(UiKit.BODY_FONT, twist, 12, right - 74.0, 8), Color(1, 0.96, 0.86, 0.85), 0)


func _icon(kind: StringName) -> Texture2D:
	if not _icons.has(kind):
		var path := FlowerCatalog.get_icon_path(kind)
		_icons[kind] = load(path) if ResourceLoader.exists(path) else null
	return _icons[kind]
