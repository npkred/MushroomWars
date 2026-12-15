extends Control
## The timing bar of the fishing mini-game (v0.10 DAY), in the DAY HUD region
## (x 760..1160, y 700..820), on the fishing spot's own CanvasLayer (layer 3).
## Shown only while a fish is on the line; hidden while a menu is open.
## Reads everything from `fishing` (scenes/day/pond/fishing.gd): marker, zone_start,
## zone_width (parts of the bar), the rarity colour and the time left.

const REGION := Rect2(760, 700, 400, 120)

var fishing: Node
var _menu_open: bool = false


func _ready() -> void:
	position = REGION.position
	size = REGION.size
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	visible = false
	Events.menu_visibility_changed.connect(func(open: bool) -> void:
		_menu_open = open
		queue_redraw())


func _process(_delta: float) -> void:
	if visible:
		queue_redraw()


func _draw() -> void:
	if fishing == null or _menu_open:
		return
	var color: Color = fishing.get_rarity_color()
	draw_style_box(UiKit.box(UiKit.PANEL_BG, 18, color, 4), Rect2(Vector2.ZERO, size))
	UiKit.text(self, UiKit.TITLE_FONT, Vector2(0, 38), "FISH ON!", 30, UiKit.CREAM, 6, HORIZONTAL_ALIGNMENT_CENTER, size.x)
	var bar := Rect2(30, 50, size.x - 60, 26)
	draw_style_box(UiKit.box(UiKit.INK, 8), bar.grow(4))
	draw_rect(bar, Color(0.17, 0.22, 0.3))
	var zone := Rect2(bar.position.x + bar.size.x * float(fishing.zone_start), bar.position.y,
		bar.size.x * float(fishing.zone_width), bar.size.y)
	draw_rect(zone, Color(0.38, 0.86, 0.38))
	var gold := zone.size.x * GameConfig.FISH_GOLD_PART
	draw_rect(Rect2(zone.get_center().x - gold / 2.0, zone.position.y, gold, zone.size.y), UiKit.GOLD)
	var mx := bar.position.x + bar.size.x * clampf(float(fishing.marker), 0.0, 1.0)
	draw_rect(Rect2(mx - 6, bar.position.y - 8, 12, bar.size.y + 16), UiKit.INK)
	draw_rect(Rect2(mx - 3, bar.position.y - 5, 6, bar.size.y + 10), Color.WHITE)
	draw_rect(Rect2(bar.position.x, 85, bar.size.x * float(fishing.get_time_left_ratio()), 5), color)
	UiKit.text(self, UiKit.BODY_FONT, Vector2(0, 112), Controls.fill_prompt("[E] Strike!"), 20, UiKit.CREAM, 4,
		HORIZONTAL_ALIGNMENT_CENTER, size.x)
