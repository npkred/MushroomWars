extends Node
## v0.10 groundwork stub (autoload name: Nav; PATH builds the real thing).
## Pathfinding for everyone who walks: the neighbor, MEGA BLUE, helpers, minions,
## raiders, villagers. Callers only use the contract below; it already "works" (straight
## lines, like before), so other streams can call it today.
##
## Contract (keep the names and meanings):
##   next_point(from, to)  -> the next world point to walk toward on the way to `to`
##                            (== `to` when the way is clear or there is no path).
##   is_walkable(pos)      -> false inside a solid footprint or outside the walk area.
##   nearest_walkable(pos) -> the closest point that is walkable.
##   request_rebuild()     -> solids changed; the grid is rebuilt soon (also runs on
##                            Events.nav_changed, building_built / wrecked / repaired).


func next_point(_from: Vector2, to: Vector2) -> Vector2:
	return to


func is_walkable(pos: Vector2) -> bool:
	return GameConfig.WALK_AREA.has_point(pos)


func nearest_walkable(pos: Vector2) -> Vector2:
	var r := GameConfig.WALK_AREA
	return Vector2(clampf(pos.x, r.position.x, r.end.x), clampf(pos.y, r.position.y, r.end.y))


func request_rebuild() -> void:
	pass
