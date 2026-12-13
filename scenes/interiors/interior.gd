class_name Interior
extends Node2D
## A room (shop, houses). Rooms live in the same world as the overworld, far
## to the right of it (x >= 2200), so everything outside keeps running while
## you are inside: crops grow, the neighbor keeps attacking.
##
## Children it expects:
##   EntrySpawn (Marker2D)  where you appear when you come in
##   ExitDoor   (Door, is_exit = true)
## Set `exit_marker` on the instance (in overworld.tscn) to the Marker2D
## outdoors where you appear when you leave.
##
## y_sort_enabled is on so furniture sorts with the player (who stays a child
## of Overworld/YSort; this room is a child of YSort too).
##
## v0.6 time-of-day dressing (all optional, found by name):
##   NightShade   ColorRect with a multiply material: the room darkens at night
##   WindowNight  night view in the window glass, fades in with the darkness
##   Sunbeam      additive light shaft from the window, fades out at night
##   Fire         fireplace flames, a horizontal strip of FIRE_FRAMES frames
##   Glow*        additive glows (fire, lanterns) that flicker, stronger at night

## Room size in world pixels. Matches a 2x-zoomed screen (960x540).
@export var room_size: Vector2 = Vector2(960, 540)
## Where you can walk, relative to the room's top-left.
@export var walk_rect: Rect2 = Rect2(30, 250, 900, 270)
## Marker2D outdoors to come out at.
@export var exit_marker: NodePath
@export var display_name: String = "Room"

const FIRE_FPS := 11.0
## Multiply colour of NightShade at full darkness (the fire glow is drawn above it).
const NIGHT_SHADE := Color(0.46, 0.5, 0.74)
## Glow alpha by day and at night.
const GLOW_DAY := 0.35
const GLOW_NIGHT := 0.8

var _time: float = 0.0
var _glows: Array[CanvasItem] = []
var _glow_alpha: Array[float] = []

@onready var _shade: ColorRect = get_node_or_null("NightShade") as ColorRect
@onready var _window_night: CanvasItem = get_node_or_null("WindowNight") as CanvasItem
@onready var _sunbeam: CanvasItem = get_node_or_null("Sunbeam") as CanvasItem
@onready var _fire: Sprite2D = get_node_or_null("Fire") as Sprite2D


func _ready() -> void:
	for child in get_children():
		if child is CanvasItem and String(child.name).begins_with("Glow"):
			_glows.append(child as CanvasItem)
			_glow_alpha.append((child as CanvasItem).modulate.a)
	_time = randf() * 10.0
	_update_lighting(0.0)


func _process(delta: float) -> void:
	_update_lighting(delta)


## Darkness 0 (day) .. 1 (night), the same curve the overworld tint uses.
func get_darkness() -> float:
	return TimeManager.get_darkness() if is_inside_tree() else 0.0


func _update_lighting(delta: float) -> void:
	_time += delta
	var dark := clampf(get_darkness(), 0.0, 1.0)
	if _shade:
		_shade.color = Color.WHITE.lerp(NIGHT_SHADE, dark)
	if _window_night:
		_window_night.modulate.a = dark
		_window_night.visible = dark > 0.01
	if _sunbeam:
		_sunbeam.modulate.a = 1.0 - dark
		_sunbeam.visible = dark < 0.99
	if _fire and _fire.hframes > 1:
		_fire.frame = int(_time * FIRE_FPS) % _fire.hframes
	var flicker := 0.85 + 0.1 * sin(_time * 7.3) + 0.05 * sin(_time * 17.9 + 1.3)
	for i in _glows.size():
		_glows[i].modulate.a = _glow_alpha[i] * lerpf(GLOW_DAY, GLOW_NIGHT, dark) * flicker


func get_bounds() -> Rect2:
	return Rect2(global_position, room_size)


func get_walk_rect() -> Rect2:
	return Rect2(global_position + walk_rect.position, walk_rect.size)


func get_entry_position() -> Vector2:
	return ($EntrySpawn as Node2D).global_position


func get_exit_position() -> Vector2:
	var marker := get_node_or_null(exit_marker) as Node2D
	if marker == null:
		push_error("Interior %s has no exit_marker" % name)
		return GameConfig.WORLD_RECT.get_center()
	return marker.global_position
