extends Node
## Pathfinding for everyone who walks (autoload `Nav`): the neighbor, MEGA BLUE, helpers,
## minions, raiders, villagers. v0.10 (PATH stream): a real grid instead of straight lines.
##
## Contract (keep the names and meanings):
##   next_point(from, to)  -> the next world point to walk toward on the way to `to`
##                            (== `to` when the way is clear or there is no path).
##   is_walkable(pos)      -> false inside a solid footprint or outside the walk area.
##   nearest_walkable(pos) -> the closest point that is walkable.
##   request_rebuild()     -> solids changed; the grid is rebuilt soon (also runs on
##                            Events.nav_changed, building_built / wrecked / repaired).
## Added by PATH:
##   next_point_for(walker, to) -> next_point() for a walking node, with a cached path per
##                            walker. The steering functions call this every physics frame.
##   find_path(from, to)   -> the whole way as points (tests, debug views).
##   rebuilt (signal), get_version(), debug_grid(), last_rebuild_usec.
##
## How it works:
## - One AStarGrid2D over GameConfig.WALK_AREA (cells of GameConfig.NAV_CELL px). Every
##   footprint on physics layer 4 (collision_layer bit 8) that exists at rebuild time is
##   marked, grown by a walker's feet circle, so new solids (walls, a pond, huts) need no
##   list: add the body and emit Events.nav_changed.
## - Breakable blockers stay passable at a high cost (GameConfig.NAV_BREAKABLE_WEIGHT), so a
##   walled-in target gets its attackers at the wall. A solid is breakable when its body or
##   a parent is in the group `nav_breakable`, has `is_nav_breakable()` returning true, or is
##   a build lot holding a building from GameConfig.NAV_BREAKABLE_BUILDINGS (the barricade).
## - Rebuilds are deferred (two physics frames after the request, so the physics space has
##   the new bodies) and happen at most once a frame. A cheap poll (NAV_POLL_SEC) also
##   catches solids that switch their layer without telling anyone (camp huts, trees).
## - Rooms (interiors, the town: east of NAV_OVERWORLD_END_X) have no grid: Nav answers `to`.


signal rebuilt

const FREE := 0
const SOLID := 1
const BREAKABLE := 2
const NO_CELL := Vector2i(-1, -1)


## What Nav remembers about one walker.
class Plan:
	extends RefCounted
	var path := PackedVector2Array()
	var index := 0
	var goal := Vector2.INF
	var version := -1
	var direct := true
	var check_at := 0
	var look_at := 0
	var last_frame := -100
	var last_pos := Vector2.INF
	var still := 0
	var escape_until := 0
	var escape_dir := Vector2.ZERO


## Time the last full rebuild took (the solids had changed), for measurements.
var last_rebuild_usec := 0
## Path searches done so far (measurements).
var searches := 0

var _grid := AStarGrid2D.new()
var _cells := PackedByteArray()
var _origin := Vector2.ZERO
var _min := Vector2.ZERO  # the walk area, grown by 1 px (what the grid covers)
var _max := Vector2.ZERO
var _end_x := 0.0
var _cell := 16.0
var _w := 0
var _h := 0
var _version := 0
var _signature := -1
var _dirty_in := 0
var _poll_left := 0.0
var _scene_id := 0
var _budget := 0.0
var _plans := {}
var _cache := {}


func _ready() -> void:
	_cell = float(GameConfig.NAV_CELL)
	var area: Rect2 = GameConfig.WALK_AREA
	_origin = area.position
	_min = area.position - Vector2.ONE
	_max = area.end + Vector2.ONE
	_end_x = GameConfig.NAV_OVERWORLD_END_X
	_w = ceili(area.size.x / _cell)
	_h = ceili(area.size.y / _cell)
	_grid.region = Rect2i(0, 0, _w, _h)
	_grid.cell_size = Vector2(_cell, _cell)
	_grid.offset = _origin + Vector2(_cell, _cell) * 0.5
	_grid.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_ONLY_IF_NO_OBSTACLES
	_grid.default_compute_heuristic = AStarGrid2D.HEURISTIC_OCTILE
	_grid.default_estimate_heuristic = AStarGrid2D.HEURISTIC_MANHATTAN
	_grid.update()
	_cells.resize(_w * _h)
	Events.nav_changed.connect(request_rebuild)
	Events.building_built.connect(request_rebuild.unbind(2))
	Events.building_wrecked.connect(request_rebuild.unbind(1))
	Events.building_repaired.connect(request_rebuild.unbind(1))
	request_rebuild()


func _physics_process(delta: float) -> void:
	_budget = GameConfig.NAV_SEARCH_BUDGET
	var scene := get_tree().current_scene
	var scene_id := scene.get_instance_id() if scene else 0
	if scene_id != _scene_id:
		_scene_id = scene_id
		_plans.clear()
		request_rebuild()
	_poll_left -= delta
	if _dirty_in > 0:
		_dirty_in -= 1
		if _dirty_in == 0:
			_rebuild()
	elif _poll_left <= 0.0:
		_rebuild()
	if Engine.get_physics_frames() % 300 == 0:
		for id: int in _plans.keys():
			if not is_instance_id_valid(id):
				_plans.erase(id)


# --- The contract ------------------------------------------------------------------

func next_point(from: Vector2, to: Vector2) -> Vector2:
	if not _covers(from) or not _is_overworld(to) or _line_clear(from, to):
		return to
	var a := _free_cell_near(from)
	var b := _free_cell_near(to)
	if a == NO_CELL or b == NO_CELL:
		return to
	var key := (a.y * _w + a.x) * 100000 + b.y * _w + b.x
	if not _cache.has(key):
		if _cache.size() >= 256:
			_cache.clear()
		searches += 1
		_cache[key] = _grid.get_point_path(a, b, true)
	var path: PackedVector2Array = _cache[key]
	var last := path.size() - 1
	if last < 0:
		return to
	# The furthest of the next points that is a straight clear walk from here.
	var j := mini(last, GameConfig.NAV_LOOK_AHEAD)
	while j > 0 and not _line_clear(from, path[j]):
		j >>= 1
	if j == last and from.distance_to(path[j]) <= GameConfig.NAV_REACH:
		return to
	return path[j]


func is_walkable(pos: Vector2) -> bool:
	if not _is_overworld(pos):
		return true  # rooms keep their own walk rects (no grid there)
	return _covers(pos) and _value_at(pos) == FREE


func nearest_walkable(pos: Vector2) -> Vector2:
	if not _is_overworld(pos):
		return pos
	var area: Rect2 = GameConfig.WALK_AREA
	var p := pos.clamp(area.position, area.end)
	if _value_at(p) == FREE:
		return p
	var cell := _nearest_free(_clamped_cell(p), 24)
	return p if cell == NO_CELL else _center(cell)


func request_rebuild() -> void:
	if _dirty_in == 0:
		_dirty_in = GameConfig.NAV_REBUILD_DELAY_FRAMES


# --- For walkers -------------------------------------------------------------------

## The next point for `walker` on its way to `to` (see the header). Call it every physics
## frame while walking; the path is kept per walker and only searched again when the grid
## changed, the target moved away from where the path leads, or the walker is stuck.
func next_point_for(walker: Node2D, to: Vector2) -> Vector2:
	if walker == null:
		return to
	var from := walker.global_position
	if from.x < _min.x or from.y < _min.y or from.x > _max.x or from.y > _max.y or to.x >= _end_x:
		return to  # not on the grid (a raider still walking in, a room)
	var id := walker.get_instance_id()
	var plan: Plan = _plans.get(id)
	if plan == null:
		plan = Plan.new()
		_plans[id] = plan
	var frame := Engine.get_physics_frames()
	if frame - plan.last_frame > 3:
		# A new walk (it stood, fought or was somewhere else in between).
		plan.still = 0
		plan.last_pos = from
		plan.look_at = frame + GameConfig.NAV_LOOK_FRAMES
		plan.escape_until = 0
	plan.last_frame = frame
	if frame < plan.escape_until:
		return from + plan.escape_dir * 64.0
	var replan := plan.version != _version or frame >= plan.check_at
	if not replan and not plan.direct:
		var tolerance := maxf(_cell, from.distance_to(to) * 0.2)
		replan = plan.goal.distance_squared_to(to) > tolerance * tolerance
	if replan:
		_make_plan(plan, id, from, to, frame)
	var look := frame >= plan.look_at
	if look:
		plan.look_at = frame + GameConfig.NAV_LOOK_FRAMES + id % 3
	var point := to if plan.direct else _follow(plan, from, to, look)
	if look and _is_stuck(plan, walker, from, to, point, frame):
		return from + plan.escape_dir * 64.0
	return point


## The whole way from `from` to `to` as world points (`to` is the last one). Just [to]
## when the way is clear or there is no grid (rooms).
func find_path(from: Vector2, to: Vector2) -> PackedVector2Array:
	var path := PackedVector2Array()
	if _covers(from) and _is_overworld(to) and not _line_clear(from, to):
		path = _search(from, to)
	path.append(to)
	return path


## Goes up by one every time the grid really changed.
func get_version() -> int:
	return _version


## The grid for debug views: origin (world), cell (px), size (cells), cells (0 free,
## 1 solid, 2 breakable; row by row).
func debug_grid() -> Dictionary:
	return {"origin": _origin, "cell": _cell, "size": Vector2i(_w, _h), "cells": _cells}


func _make_plan(plan: Plan, id: int, from: Vector2, to: Vector2, frame: int) -> void:
	if _line_clear(from, to):
		plan.direct = true
		plan.goal = to
		plan.version = _version
		plan.check_at = frame + GameConfig.NAV_DIRECT_RECHECK_FRAMES + id % 5
		return
	if _budget <= 0.0:
		# Enough searches for this frame: keep walking the old way, ask again next frame.
		plan.check_at = frame + 1
		return
	_budget -= 1.0 + from.distance_to(to) / (_cell * 40.0)
	plan.path = _search(from, to)
	plan.index = 0
	if plan.path.size() > 1 and _clamped_cell(from) == _clamped_cell(plan.path[0]):
		plan.index = 1  # already in the first cell: no step back to its centre
	plan.direct = plan.path.is_empty()
	plan.goal = to
	plan.version = _version
	plan.look_at = frame
	# A path is only searched again for a reason (grid, target, stuck); a straight walk
	# checks its line now and then.
	plan.check_at = frame + (GameConfig.NAV_DIRECT_RECHECK_FRAMES if plan.direct else 1 << 30)


func _follow(plan: Plan, from: Vector2, to: Vector2, look: bool) -> Vector2:
	var n := plan.path.size()
	var reach := GameConfig.NAV_REACH * GameConfig.NAV_REACH
	while plan.index < n and from.distance_squared_to(plan.path[plan.index]) <= reach:
		plan.index += 1
	if look and plan.index < n:
		# String pulling: skip to the furthest of the next points in a straight clear line.
		var j := mini(n - 1, plan.index + GameConfig.NAV_LOOK_AHEAD)
		while j > plan.index and not _line_clear(from, plan.path[j]):
			j = plan.index + ((j - plan.index) >> 1)
		plan.index = j
		if j == n - 1 and _line_clear(from, to):
			plan.index = n
	return to if plan.index >= n else plan.path[plan.index]


## No progress for a while although Nav said "walk": first search again, then slide along
## whatever is in the way for a moment (a body bigger than the grid's walker, a stale grid).
## Pressing a breakable wall on the way, or the target itself, is not being stuck.
func _is_stuck(plan: Plan, walker: Node2D, from: Vector2, to: Vector2, point: Vector2, frame: int) -> bool:
	var moved := from.distance_squared_to(plan.last_pos)
	plan.last_pos = from
	if moved > 2.25 or from.distance_squared_to(to) < 48.0 * 48.0:
		plan.still = 0
		return false
	var dir := from.direction_to(point)
	if _value_at(point) == BREAKABLE or _value_at(from + dir * _cell) == BREAKABLE:
		plan.still = 0
		return false
	plan.still += 1
	if plan.still == GameConfig.NAV_STUCK_LOOKS:
		plan.version = -1
		return false
	if plan.still < GameConfig.NAV_STUCK_LOOKS * 2:
		return false
	plan.still = 0
	var tangent := dir.orthogonal()
	var body := walker as CharacterBody2D
	if body and body.get_slide_collision_count() > 0:
		tangent = body.get_slide_collision(0).get_normal().orthogonal()
	if tangent.dot(to - from) < 0.0:
		tangent = -tangent
	plan.escape_dir = tangent
	plan.escape_until = frame + GameConfig.NAV_ESCAPE_FRAMES
	plan.version = -1
	return true


# --- The grid ----------------------------------------------------------------------

func _is_overworld(pos: Vector2) -> bool:
	return pos.x < _end_x


## Inside the walk area (the grid).
func _covers(pos: Vector2) -> bool:
	return pos.x >= _min.x and pos.y >= _min.y and pos.x <= _max.x and pos.y <= _max.y


func _clamped_cell(pos: Vector2) -> Vector2i:
	return Vector2i(clampi(floori((pos.x - _origin.x) / _cell), 0, _w - 1),
			clampi(floori((pos.y - _origin.y) / _cell), 0, _h - 1))


func _center(cell: Vector2i) -> Vector2:
	return _origin + (Vector2(cell) + Vector2(0.5, 0.5)) * _cell


## FREE / SOLID / BREAKABLE at a world position (SOLID outside the grid).
func _value_at(pos: Vector2) -> int:
	if not _covers(pos):
		return SOLID
	var cell := _clamped_cell(pos)
	return _cells[cell.y * _w + cell.x]


## True when a straight walk from a to b only crosses free cells.
func _line_clear(a: Vector2, b: Vector2) -> bool:
	var d := b - a
	var n := ceili(maxf(absf(d.x), absf(d.y)) / (_cell * 0.75))
	var step := d / maxf(1.0, float(n))
	var ox := _origin.x
	var oy := _origin.y
	var inv := 1.0 / _cell
	var px := a.x
	var py := a.y
	for i in n + 1:
		var cx := floori((px - ox) * inv)
		var cy := floori((py - oy) * inv)
		if cx < 0 or cy < 0 or cx >= _w or cy >= _h or _cells[cy * _w + cx] != FREE:
			return false
		px += step.x
		py += step.y
	return true


func _free_cell_near(pos: Vector2) -> Vector2i:
	var cell := _clamped_cell(pos)
	if _cells[cell.y * _w + cell.x] == FREE:
		return cell
	return _nearest_free(cell, 16)


## The closest free cell around `cell`, ring by ring.
func _nearest_free(cell: Vector2i, rings: int) -> Vector2i:
	for r in range(1, rings + 1):
		var best := NO_CELL
		var best_d := 1 << 30
		for dy in range(-r, r + 1):
			var y := cell.y + dy
			if y < 0 or y >= _h:
				continue
			var whole_row := absi(dy) == r
			var dx := -r
			while dx <= r:
				var x := cell.x + dx
				if x >= 0 and x < _w and _cells[y * _w + x] == FREE:
					var d := dx * dx + dy * dy
					if d < best_d:
						best_d = d
						best = Vector2i(x, y)
				dx += 1 if whole_row else 2 * r
		if best != NO_CELL:
			return best
	return NO_CELL


func _search(from: Vector2, to: Vector2) -> PackedVector2Array:
	var a := _free_cell_near(from)
	var b := _free_cell_near(to)
	if a == NO_CELL or b == NO_CELL:
		return PackedVector2Array()
	searches += 1
	return _grid.get_point_path(a, b, true)


# --- Rebuild -----------------------------------------------------------------------

func _rebuild() -> void:
	_poll_left = GameConfig.NAV_POLL_SEC
	var started := Time.get_ticks_usec()
	var solids := _collect()
	var signature := 0
	for s: Array in solids:
		signature += hash([s[1] * (s[0] as Shape2D).get_rect(), s[1], s[2], (s[0] as Shape2D).get_class()])
	if signature == _signature:
		return
	_signature = signature
	var cells := _rasterize(solids)
	var changed := false
	for i in cells.size():
		var value := cells[i]
		if value != _cells[i]:
			changed = true
			@warning_ignore("integer_division")
			var id := Vector2i(i % _w, i / _w)
			_grid.set_point_solid(id, value == SOLID)
			_grid.set_point_weight_scale(id, GameConfig.NAV_BREAKABLE_WEIGHT if value == BREAKABLE else 1.0)
	_cells = cells
	last_rebuild_usec = Time.get_ticks_usec() - started
	if changed:
		_version += 1
		_cache.clear()
		rebuilt.emit()


## Every shape on the solid layer around the walk area: [Shape2D, world Transform2D, breakable].
func _collect() -> Array:
	var out := []
	var area: Rect2 = GameConfig.WALK_AREA.grow(48.0)
	var box := RectangleShape2D.new()
	box.size = area.size
	var query := PhysicsShapeQueryParameters2D.new()
	query.shape = box
	query.transform = Transform2D(0.0, area.get_center())
	query.collision_mask = GameConfig.NAV_SOLID_MASK
	var seen := {}
	for hit: Dictionary in get_viewport().world_2d.direct_space_state.intersect_shape(query, 1024):
		var body := hit.get("collider") as CollisionObject2D
		if body == null or seen.has(body.get_instance_id()):
			continue
		seen[body.get_instance_id()] = true
		var breakable := _is_breakable(body)
		for owner_id in body.get_shape_owners():
			if body.is_shape_owner_disabled(owner_id):
				continue
			var xf: Transform2D = body.global_transform * body.shape_owner_get_transform(owner_id)
			for i in body.shape_owner_get_shape_count(owner_id):
				var shape := body.shape_owner_get_shape(owner_id, i)
				if shape:
					out.append([shape, xf, breakable])
	return out


func _is_breakable(body: Node) -> bool:
	var node := body
	for i in 4:
		if node == null:
			break
		if node.is_in_group(GameConfig.NAV_BREAKABLE_GROUP):
			return true
		if node.has_method(&"is_nav_breakable"):
			return bool(node.call(&"is_nav_breakable"))
		if node.has_method(&"get_building"):
			var data: Variant = node.call(&"get_building")
			return data != null and GameConfig.NAV_BREAKABLE_BUILDINGS.has(data.get("id"))
		node = node.get_parent()
	return false


## The cell values for a list of solids. A solid is grown by the walker's feet circle
## (GameConfig.NAV_AGENT_RADIUS, sitting NAV_AGENT_LIFT above the walker's origin) and
## every cell it touches is taken, so a path keeps walkers clear of the real footprint.
func _rasterize(solids: Array) -> PackedByteArray:
	var cells := PackedByteArray()
	cells.resize(_w * _h)
	var radius: float = GameConfig.NAV_AGENT_RADIUS
	var lift: float = GameConfig.NAV_AGENT_LIFT
	for s: Array in solids:
		var shape: Shape2D = s[0]
		var xf: Transform2D = s[1]
		var value := BREAKABLE if s[2] else SOLID
		var box: Rect2 = xf * shape.get_rect()
		var x0 := maxi(0, floori((box.position.x - radius - _origin.x) / _cell))
		var x1 := mini(_w - 1, ceili((box.end.x + radius - _origin.x) / _cell) - 1)
		var y0 := maxi(0, floori((box.position.y - radius + lift - _origin.y) / _cell))
		var y1 := mini(_h - 1, ceili((box.end.y + radius + lift - _origin.y) / _cell) - 1)
		if x0 > x1 or y0 > y1:
			continue
		# Not an upright box: test the cell centres against the grown outline.
		var outline := _outline(shape, xf)
		if not outline.is_empty():
			var grown := Geometry2D.offset_polygon(outline, radius + _cell * 0.5)
			outline = grown[0] if not grown.is_empty() else PackedVector2Array()
		for y in range(y0, y1 + 1):
			for x in range(x0, x1 + 1):
				if not outline.is_empty() and not Geometry2D.is_point_in_polygon(
						_origin + Vector2((x + 0.5) * _cell, (y + 0.5) * _cell - lift), outline):
					continue
				var i := y * _w + x
				if value == SOLID or cells[i] == FREE:
					cells[i] = value
	return cells


## World outline of a shape that is not an upright box (empty for those: their bounds are
## the footprint; also for shapes Nav only knows the bounds of, like capsules).
func _outline(shape: Shape2D, xf: Transform2D) -> PackedVector2Array:
	var points := PackedVector2Array()
	var circle := shape as CircleShape2D
	var convex := shape as ConvexPolygonShape2D
	var concave := shape as ConcavePolygonShape2D
	var rect := shape as RectangleShape2D
	if circle:
		for i in 12:
			points.append(Vector2.from_angle(TAU * i / 12.0) * circle.radius)
	elif convex:
		points = convex.points
	elif concave:
		points = Geometry2D.convex_hull(concave.segments)
	elif rect and (absf(xf.x.y) > 0.01 or absf(xf.y.x) > 0.01):
		var half := rect.size * 0.5
		points = PackedVector2Array([-half, Vector2(half.x, -half.y), half, Vector2(-half.x, half.y)])
	return xf * points
