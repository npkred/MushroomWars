extends Node2D
## The DAY slot (v0.10): Overworld/YSort/DayActivities. Holds the fishing pond (child scene
## `Pond`, scenes/day/pond) and today's forage spots (scenes/day/forage/forage_spot.gd).
##
## Foraging: at dawn FORAGE_SPOTS_PER_DAY spots appear on free grass inside
## GameConfig.FORAGE_AREA (open meadow, nothing solid or usable within FORAGE_CLEARANCE,
## FORAGE_MIN_SPACING apart). They stay until picked or the next dawn. Today's spots are
## saved in GameState.get_extra(&"day"):
##   "forage_day": int, "forage": [[kind, x, y, picked], ...]
## so a loaded game shows the same spots (picked ones stay gone).
## No spots while the tutorial runs (they appear when it ends) and, like every random
## extra, none in scripted runs (Arcade.paused) unless `forage_enabled_override` is 1.

const FORAGE_SPOT := preload("res://scenes/day/forage/forage_spot.gd")

## -1 = automatic (on in real games, off while Arcade.paused), 0 = never, 1 = always.
var forage_enabled_override: int = -1
## Tests pin the layout (>= 0). Scripted runs use the day number, real games are random.
var forage_seed_override: int = -1

var _rolling: bool = false


func _ready() -> void:
	add_to_group("day_activities")
	Events.day_started.connect(func(_day: int) -> void: sync_forage())
	Events.hud_reveal_started.connect(clear_forage)  # the guided first day begins
	Events.tutorial_finished.connect(func(_skipped: bool) -> void: sync_forage())
	sync_forage.call_deferred()


func forage_on() -> bool:
	var tutorial := get_tree().get_first_node_in_group("tutorial")
	if tutorial != null and tutorial.has_method("is_active") and tutorial.is_active():
		return false
	if forage_enabled_override >= 0:
		return forage_enabled_override == 1
	return not Arcade.paused


func get_forage_spots() -> Array:
	return get_children().filter(func(c: Node) -> bool: return c.is_in_group("forage_spot") and not c.is_queued_for_deletion())


## Shows today's spots: the saved ones if they are from today, new ones otherwise.
func sync_forage() -> void:
	if not forage_on():
		clear_forage()
		return
	var extra := GameState.get_extra(&"day")
	if int(extra.get("forage_day", -1)) == GameState.day_number and extra.get("forage") is Array:
		_show(extra["forage"])
	else:
		await roll_forage()


## Places new spots for `day` (today by default) and saves them. Returns how many.
func roll_forage(day: int = -1) -> int:
	if _rolling:
		return 0
	_rolling = true
	clear_forage()  # yesterday's leftovers go at once
	await get_tree().physics_frame  # shape queries are only safe in a physics frame
	_rolling = false
	var d := GameState.day_number if day < 0 else day
	var rng := RandomNumberGenerator.new()
	if forage_seed_override >= 0:
		rng.seed = forage_seed_override
	elif Arcade.paused or not Arcade.persist:
		rng.seed = 7919 * d + 17  # scripted runs: the same spots every time
	else:
		rng.randomize()
	clear_forage()
	var list: Array = []
	var placed: Array[Vector2] = []
	var truffles := 0
	for i in rng.randi_range(GameConfig.FORAGE_SPOTS_PER_DAY.x, GameConfig.FORAGE_SPOTS_PER_DAY.y):
		var pos := _pick_place(rng, placed)
		if pos == Vector2.INF:
			continue
		var kind := _roll_kind(rng, truffles < GameConfig.FORAGE_MAX_TRUFFLES)
		if kind == &"truffle":
			truffles += 1
		placed.append(pos)
		list.append([String(kind), roundi(pos.x), roundi(pos.y), false])
	var extra := GameState.get_extra(&"day")
	extra["forage_day"] = d
	extra["forage"] = list
	_show(list)
	Events.forage_rolled.emit(list.size())
	return list.size()


func clear_forage() -> void:
	for spot in get_forage_spots():
		spot.queue_free()


## Builds the spot nodes from a saved list ([kind, x, y, picked]; JSON gives floats).
func _show(list: Array) -> void:
	clear_forage()
	for i in list.size():
		var e: Variant = list[i]
		if not (e is Array) or (e as Array).size() < 4 or bool(e[3]):
			continue
		var spot := FORAGE_SPOT.new()
		spot.name = "Forage%d" % i
		spot.setup(StringName(String(e[0])))
		spot.position = to_local(Vector2(float(e[1]), float(e[2])))
		spot.set_meta(&"forage_index", i)
		spot.picked_up.connect(_on_spot_picked)
		add_child(spot)


func _on_spot_picked(spot: Node) -> void:
	var list: Variant = GameState.get_extra(&"day").get("forage")
	var i := int(spot.get_meta(&"forage_index", -1))
	if list is Array and i >= 0 and i < (list as Array).size() and list[i] is Array:
		list[i][3] = true


func _roll_kind(rng: RandomNumberGenerator, truffle_ok: bool) -> StringName:
	var total := 0
	for k in GameConfig.FORAGE_KINDS:
		if truffle_ok or k != &"truffle":
			total += int(GameConfig.FORAGE_KINDS[k].weight)
	var roll := rng.randi_range(1, maxi(1, total))
	for k in GameConfig.FORAGE_KINDS:
		if not truffle_ok and k == &"truffle":
			continue
		roll -= int(GameConfig.FORAGE_KINDS[k].weight)
		if roll <= 0:
			return k
	return &"berries"


func _pick_place(rng: RandomNumberGenerator, placed: Array[Vector2]) -> Vector2:
	var area := GameConfig.FORAGE_AREA
	for attempt in 60:
		var pos := Vector2(rng.randf_range(area.position.x, area.end.x), rng.randf_range(area.position.y, area.end.y))
		var crowded := false
		for other in placed:
			if other.distance_to(pos) < GameConfig.FORAGE_MIN_SPACING:
				crowded = true
				break
		if not crowded and is_free_place(pos):
			return pos
	return Vector2.INF


## Open meadow with nothing solid, no character and nothing you can use close by.
func is_free_place(pos: Vector2) -> bool:
	if not Terrain.is_open_grass(pos):
		return false
	var shape := CircleShape2D.new()
	shape.radius = GameConfig.FORAGE_CLEARANCE
	var query := PhysicsShapeQueryParameters2D.new()
	query.shape = shape
	query.transform = Transform2D(0.0, pos + Vector2(0, -8))
	query.collision_mask = 1 | 8 | 16
	query.collide_with_areas = true
	# Old spots on their way out don't count; new ones are kept apart by FORAGE_MIN_SPACING.
	var old_spots: Array[RID] = []
	for node in get_tree().get_nodes_in_group("forage_spot"):
		old_spots.append((node as Area2D).get_rid())
	query.exclude = old_spots
	return get_world_2d().direct_space_state.intersect_shape(query, 1).is_empty()
