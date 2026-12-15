class_name CraftYard
extends Node2D
## v0.12 CRAFT: the craft yard south of the road by your house (slot Overworld/YSort/CraftYard,
## children at world positions): the workbench and the cooking pot (CraftStation, group
## "workstation") and the scarecrows the player puts up by a field.
## A scarecrow guards ONE field: its crop spots join group "scarecrow_guarded" until the dawn
## after its last night (RaidRules.spot_has() and NeighborSchemes._spot_ok() skip that group).
## Saved in GameState extras "craft" -> "scarecrows": [{"x", "y", "until"}] (until = last day).

const ART_DIR := "res://assets/sprites/craft/hd/"
const GUARD_GROUP := &"scarecrow_guarded"
## station -> [art, prompt, footprint (solid), position].
const STATIONS := {
	&"bench": ["workbench", "[E] Workbench", Vector2(84, 20), GameConfig.CRAFT_BENCH_POS],
	&"pot": ["cooking_pot", "[E] Cooking pot", Vector2(46, 18), GameConfig.CRAFT_POT_POS],
}

## station -> CraftStation.
var stations: Dictionary = {}
var _scarecrows: Array[Sprite2D] = []


func _ready() -> void:
	add_to_group("craft_yard")
	for key: StringName in STATIONS:
		var def: Array = STATIONS[key]
		var st := CraftStation.new()
		st.name = "Bench" if key == &"bench" else "Pot"
		st.setup(key, def[1], load(ART_DIR + String(def[0]) + ".png"), def[2])
		st.position = def[3]
		add_child(st)
		stations[key] = st
	Events.game_loaded.connect(sync_scarecrows)
	Events.nav_changed.emit.call_deferred()
	sync_scarecrows.call_deferred()


func _saved() -> Array:
	var craft = GameState.extras.get("craft")
	var list = craft.get("scarecrows", []) if craft is Dictionary else []
	return list if list is Array else []


## True if a scarecrow watches `plot` now.
func is_guarded(plot: Node) -> bool:
	var spots = plot.get("spots")
	return spots is Array and not spots.is_empty() and (spots[0] as Node).is_in_group(GUARD_GROUP)


## Puts a scarecrow up at `plot` (CraftDirector.use_item(&"scarecrow_kit")).
func add_scarecrow(plot: Node2D) -> void:
	var at := plot.global_position + GameConfig.CRAFT_SCARECROW_OFFSET
	var craft := GameState.get_extra(&"craft")
	var list: Array = _saved().duplicate()
	list.append({"x": at.x, "y": at.y, "until": GameState.day_number + GameConfig.CRAFT_SCARECROW_NIGHTS - 1})
	craft["scarecrows"] = list
	sync_scarecrows()
	if not _scarecrows.is_empty():
		var s := _scarecrows[_scarecrows.size() - 1]
		Fx.pop(s, 0.25)
		Fx.burst(self, s.global_position, &"dust", Color(0.9, 0.8, 0.5), 0.6)


## Rebuilds the scarecrow sprites and the guarded group from the saved list; drops the ones
## whose last night is over.
func sync_scarecrows() -> void:
	if not is_inside_tree():
		return
	for s in _scarecrows:
		s.queue_free()
	_scarecrows = []
	for spot in get_tree().get_nodes_in_group(GUARD_GROUP):
		spot.remove_from_group(GUARD_GROUP)
	var saved := _saved()
	if saved.is_empty():
		return
	var keep: Array = []
	for row in saved:
		if row is Dictionary and int(row.get("until", 0)) >= GameState.day_number:
			keep.append(row)
	if keep.size() != saved.size():
		GameState.get_extra(&"craft")["scarecrows"] = keep
	for row: Dictionary in keep:
		var at := Vector2(float(row.get("x", 0.0)), float(row.get("y", 0.0)))
		var s := Sprite2D.new()
		s.name = "Scarecrow%d" % _scarecrows.size()
		s.texture = load(ART_DIR + "scarecrow.png")
		s.scale = Vector2(0.5, 0.5)
		s.position = to_local(at)
		add_child(s)
		_scarecrows.append(s)
		var plot := _plot_at(at - GameConfig.CRAFT_SCARECROW_OFFSET)
		if plot:
			for spot in plot.get("spots"):
				(spot as Node).add_to_group(GUARD_GROUP)


func get_scarecrow_count() -> int:
	return _scarecrows.size()


func _plot_at(at: Vector2) -> Node2D:
	for node in get_tree().get_nodes_in_group("red_plot"):
		var plot := node as Node2D
		if plot and plot.global_position.distance_to(at) < 40.0:
			return plot
	return null
