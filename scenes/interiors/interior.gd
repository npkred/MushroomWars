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

## Room size in world pixels. Matches a 2x-zoomed screen (960x540).
@export var room_size: Vector2 = Vector2(960, 540)
## Where you can walk, relative to the room's top-left.
@export var walk_rect: Rect2 = Rect2(30, 250, 900, 270)
## Marker2D outdoors to come out at.
@export var exit_marker: NodePath
@export var display_name: String = "Room"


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
		return Vector2(GameConfig.WORLD_SIZE / 2.0)
	return marker.global_position
