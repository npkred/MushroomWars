class_name SeasonChip
extends Control
## v0.12 [SEASON] The HUD chip right of the clock (GameConfig.SEASON_CHIP_RECT, the SEASON
## region x 1100..1340, y 20..70): the season's icon and name, the day in the season,
## today's weather and (smaller, after the arrow) tomorrow's forecast.
## Code-drawn; it only reads GameState. Hidden while a menu is open, while the guided
## tutorial runs, when the main HUD is hidden and while seasons are not live (scripted runs).

const ART := "res://assets/sprites/season/hd/"
const BG := Color(0.1, 0.07, 0.06, 0.78)

## What is shown now (tests read these).
var season: StringName = &"spring"
var day_in_season: int = 1
var weather: StringName = &"clear"
var forecast: StringName = &"clear"

var _menu_open: bool = false
var _pop: float = 0.0
var _icons: Dictionary = {}


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	position = GameConfig.SEASON_CHIP_RECT.position
	size = GameConfig.SEASON_CHIP_RECT.size
	Events.menu_visibility_changed.connect(func(open: bool) -> void: _menu_open = open)
	Events.weather_changed.connect(func(_k: StringName) -> void: _pop = 1.0)
	refresh()


func _process(delta: float) -> void:
	_pop = maxf(0.0, _pop - delta * 2.0)
	visible = should_show()
	if visible:
		refresh()
		queue_redraw()


func refresh() -> void:
	season = GameState.get_season()
	day_in_season = GameState.get_day_in_season()
	weather = GameState.get_weather()
	forecast = GameState.get_forecast()


func should_show() -> bool:
	if _menu_open or not is_inside_tree() or not GameState.is_season_live():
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
	draw_style_box(UiKit.box(BG, 16), Rect2(Vector2.ZERO, size))
	var accent: Color = GameConfig.SEASON_COLORS[season]
	_icon(Rect2(5, 4, 42, 42), "season_%s" % season, 1.0)
	var title := "%s %d/%d" % [tr(GameConfig.SEASON_NAMES[season]), day_in_season, GameConfig.SEASON_DAYS]
	UiKit.text(self, UiKit.TITLE_FONT, Vector2(52, 23), title,
		UiKit.fit_size(UiKit.TITLE_FONT, title, 19, 98.0, 11), accent, 4)
	var sub: String = GameConfig.WEATHER_NAMES[weather]
	UiKit.text(self, UiKit.BODY_FONT, Vector2(52, 41), sub,
		UiKit.fit_size(UiKit.BODY_FONT, sub, 15, 98.0, 9), UiKit.CREAM, 3)
	var pop := 1.0 + 0.3 * sin(_pop * PI)
	_icon(Rect2(154, 6, 38, 38), "weather_%s" % weather, pop)
	# Tomorrow: an arrow and a smaller, dimmer icon.
	var mid := Vector2(199, 25)
	draw_colored_polygon(PackedVector2Array([mid + Vector2(-4, -6), mid + Vector2(4, 0), mid + Vector2(-4, 6)]),
		Color(1, 0.96, 0.86, 0.7))
	_icon(Rect2(207, 11, 28, 28), "weather_%s" % forecast, 1.0, Color(1, 1, 1, 0.85))


func _icon(r: Rect2, name_: String, scale_: float, tint: Color = Color.WHITE) -> void:
	if not _icons.has(name_):
		var path := ART + name_ + ".png"
		_icons[name_] = load(path) if ResourceLoader.exists(path) else null
	var tex: Texture2D = _icons[name_]
	if tex == null:
		return
	draw_set_transform(r.get_center(), 0.0, Vector2(scale_, scale_))
	draw_texture_rect(tex, Rect2(-r.size / 2.0, r.size), false, tint)
	draw_set_transform(Vector2.ZERO)
