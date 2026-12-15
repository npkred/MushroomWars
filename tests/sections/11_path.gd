extends RefCounted
## v0.10 PATH stream: the real Nav (a grid from the solid footprints, breakable walls at a
## cost, rebuilt on events, rooms answer `to`) and the walkers that steer with it: the
## neighbor, a helper and a raider go around a house and through a gap, and a wall that
## closes the way.
## Same rules as smoke_test.gd: no class names that use autoloads.

const SPEED := 240.0

var _rebuilds := 0


func run(t) -> void:
	print("Nav: grid from the footprints")
	await t.new_game()
	var nav: Node = t.root.get_node("Nav")
	var gs: Node = t.root.get_node("GameState")
	var events: Node = t.root.get_node("Events")
	var ysort: Node = t.current_scene.get_node("Overworld/YSort")
	var waves = t.current_scene.get_node("Waves")
	await _frames(t, 8)
	var house = t.get_first_node_in_group("red_house")
	var foot := _solid_center(house)
	var west := foot + Vector2(-115, 2)
	var east := foot + Vector2(115, 2)
	t.check(nav.get_version() > 0, "the grid was built from the scene's footprints")
	t.check(not nav.is_walkable(foot), "a house footprint is not walkable")
	t.check(nav.is_walkable(west) and nav.is_walkable(east), "open ground beside the house is walkable")
	t.check(not nav.is_walkable(Vector2(foot.x, 300)), "outside the walk area is not walkable")
	var near: Vector2 = nav.nearest_walkable(foot)
	t.check(nav.is_walkable(near) and near.distance_to(foot) < 90.0, "nearest_walkable() leaves the footprint")
	t.check(nav.nearest_walkable(west) == west, "nearest_walkable() keeps a walkable point")
	t.check(nav.next_point(west, west + Vector2(-24, 0)) == west + Vector2(-24, 0), "a clear way answers `to`")
	var first: Vector2 = nav.next_point(west, east)
	t.check(first != east and nav.is_walkable(first), "a house in the way: the next point goes around it")
	var path: PackedVector2Array = nav.find_path(west, east)
	var length := west.distance_to(path[0])
	var clear := true
	for i in path.size() - 1:
		length += path[i].distance_to(path[i + 1])
		clear = clear and nav.is_walkable(path[i])
	t.check(path[path.size() - 1] == east and clear and length > west.distance_to(east) + 20.0 and length < 420.0,
		"find_path() walks around the house on free cells (%d px)" % roundi(length))
	var room := Vector2(2700, 420)
	t.check(nav.next_point(Vector2(2500, 400), room) == room and nav.next_point(west, room) == room
		and nav.is_walkable(room), "rooms have no grid: inside one or across two, Nav answers `to`")

	print("Nav: walkers go around a house")
	var neighbor = t.get_first_node_in_group("enemy")
	neighbor.set_physics_process(false)
	if neighbor.get_node_or_null("Duel"):
		neighbor.get_node("Duel").set_physics_process(false)
	var helper = load("res://scenes/characters/helper/helper.tscn").instantiate()
	helper.setup(GameConfig.Team.RED, GameConfig.HelperJob.WOODCUTTER, east + Vector2(0, 6), 0)
	ysort.add_child(helper)
	helper.set_physics_process(false)
	var raider = waves.spawn_raider(&"grunt", 0, foot + Vector2(0, -52))
	raider.set_physics_process(false)
	neighbor.global_position = west
	await _frames(t, 2)
	raider.collision_mask = 9  # by day the director sends raiders home (no collisions): solid again
	var jobs := [
		[neighbor, &"_move_toward", east],
		[helper, &"_move_to", west + Vector2(0, 6)],
		[raider, &"_move_to", foot + Vector2(0, 58)],
	]
	var took: int = await _walk(t, jobs, 260)
	t.check(took >= 0 and neighbor.global_position.distance_to(east) < 12.0,
		"the neighbor walks around the house (%d frames)" % took)
	t.check(took >= 0 and helper.global_position.distance_to(west + Vector2(0, 6)) < 12.0,
		"a helper walks around the house the other way")
	t.check(took >= 0 and raider.global_position.distance_to(foot + Vector2(0, 58)) < 12.0,
		"a raider gets from behind the house to its front")
	t.check(_longest_stop < 30, "nobody stood stuck on the way (longest stop %d frames)" % _longest_stop)

	print("Nav: through a gap, rebuilt on Events.nav_changed")
	nav.rebuilt.connect(_on_rebuilt)
	var version: int = nav.get_version()
	var upper := _wall(ysort, Rect2(1420, 480, 16, 150))
	var lower := _wall(ysort, Rect2(1420, 700, 16, GameConfig.WALK_AREA.end.y - 690.0))
	for i in 5:
		events.nav_changed.emit()
	nav.request_rebuild()
	t.check(nav.is_walkable(Vector2(1428, 800)), "the rebuild is deferred (not in the frame of the request)")
	await _frames(t, 4)
	t.check(not nav.is_walkable(Vector2(1428, 800)) and nav.is_walkable(Vector2(1428, 672)),
		"new solids are on the grid, the gap between them stays open")
	t.check(_rebuilds == 1 and nav.get_version() == version + 1, "many requests in a frame = one rebuild")
	raider.global_position = Vector2(1500, 800)
	helper.global_position = Vector2(1500, 560)
	_gap_low = INF
	_gap_high = -INF
	_gap_x = 1428.0
	jobs = [[raider, &"_move_to", Vector2(1340, 800)], [helper, &"_move_to", Vector2(1340, 560)]]
	took = await _walk(t, jobs, 300)
	t.check(took >= 0 and raider.global_position.distance_to(Vector2(1340, 800)) < 12.0
		and helper.global_position.distance_to(Vector2(1340, 560)) < 12.0,
		"a raider and a helper reach the other side of the wall (%d frames)" % took)
	t.check(_gap_low > 630.0 and _gap_high < 700.0,
		"both crossed through the gap (y %d..%d)" % [roundi(_gap_low), roundi(_gap_high)])
	t.check(_longest_stop < 30, "nobody stood stuck at the wall (longest stop %d frames)" % _longest_stop)

	print("Nav: a wall closes the way")
	var filler := _wall(ysort, Rect2(1420, 630, 16, 70))
	events.nav_changed.emit()
	await _frames(t, 4)
	raider.global_position = Vector2(1500, 800)
	var stop: Vector2 = nav.next_point(raider.global_position, Vector2(1340, 800))
	path = nav.find_path(raider.global_position, Vector2(1340, 800))
	t.check(stop.x > 1436.0 and path[maxi(0, path.size() - 2)].x > 1436.0,
		"a solid wall all the way across: the path ends on our side (no error, no way through)")
	filler.add_to_group("nav_breakable")
	events.nav_changed.emit()
	await _frames(t, 4)
	var grid: Dictionary = nav.debug_grid()
	var cell := Vector2i(((Vector2(1428, 665) - grid.origin) / grid.cell).floor())
	t.check(grid.cells[cell.y * grid.size.x + cell.x] == 2 and not nav.is_walkable(Vector2(1428, 665)),
		"a `nav_breakable` wall is marked breakable (still not walkable)")
	path = nav.find_path(raider.global_position, Vector2(1340, 800))
	var through := false
	for p in path:
		through = through or (absf(p.x - 1428.0) < 16.0 and p.y > 630.0 and p.y < 700.0)
	t.check(through, "the path goes through the breakable part of the wall, at a cost")
	jobs = [[raider, &"_move_to", Vector2(1340, 800)]]
	took = await _walk(t, jobs, 150)
	var at: Vector2 = raider.global_position
	t.check(took < 0 and at.x > 1436.0 and at.x < 1476.0 and at.y > 622.0 and at.y < 708.0,
		"the attacker ends up AT the breakable wall, not at a corner (%d, %d)" % [roundi(at.x), roundi(at.y)])
	filler.queue_free()
	events.nav_changed.emit()
	await _frames(t, 4)
	took = await _walk(t, jobs, 200)
	t.check(took >= 0, "the wall is gone: the raider walks on to the target")
	upper.queue_free()
	lower.queue_free()
	raider.vanish()
	helper.queue_free()

	print("Nav: a round solid")
	var pond := StaticBody2D.new()
	pond.collision_layer = 8
	pond.collision_mask = 0
	var water := CollisionShape2D.new()
	var circle := CircleShape2D.new()
	circle.radius = 60.0
	water.shape = circle
	pond.add_child(water)
	pond.position = Vector2(1560, 700)
	ysort.add_child(pond)
	events.nav_changed.emit()
	await _frames(t, 4)
	t.check(not nav.is_walkable(Vector2(1560, 700)) and not nav.is_walkable(Vector2(1492, 700)),
		"a round solid (a pond) is on the grid, grown by a walker's feet")
	t.check(nav.is_walkable(Vector2(1626, 642)), "its outline is used, not its bounding box (the corner stays free)")
	pond.queue_free()

	print("Nav: buildings built and wrecked")
	gs.village_level = 5
	gs.coins = 100000
	gs.wood = 100000
	var site = ysort.get_node("VillageSite1")
	var lot: Vector2 = site.body_shape.global_position
	t.check(nav.is_walkable(lot), "an empty lot is walkable")
	gs.build("VillageSite1", &"farmhand_hut")
	gs.build("DefenseSite1", &"barricade")
	await _frames(t, 4)
	t.check(not nav.is_walkable(lot), "a new hut is on the grid (Events.building_built)")
	var barricade = ysort.get_node("DefenseSite1")
	var spikes: Vector2 = barricade.body_shape.global_position
	grid = nav.debug_grid()
	cell = Vector2i(((spikes - grid.origin) / grid.cell).floor())
	t.check(grid.cells[cell.y * grid.size.x + cell.x] == 2, "the barricade is a breakable blocker")
	barricade.take_damage(100000)
	await _frames(t, 4)
	t.check(barricade.is_wrecked() and nav.is_walkable(spikes), "a wrecked barricade opens the way (Events.building_wrecked)")
	nav.rebuilt.disconnect(_on_rebuilt)
	neighbor.set_physics_process(true)


var _longest_stop := 0
var _gap_x := INF
var _gap_low := INF
var _gap_high := -INF


func _on_rebuilt() -> void:
	_rebuilds += 1


func _frames(t, n: int) -> void:
	for i in n:
		await t.physics_frame


## Calls each job's steering function ([walker, method, target]) once per physics frame
## until all of them arrived or `max_frames` passed. Returns the frames it took, -1 when
## somebody did not arrive. Also notes the longest time a walker did not move
## (`_longest_stop`) and where walkers crossed x = `_gap_x` (`_gap_low`, `_gap_high`).
func _walk(t, jobs: Array, max_frames: int) -> int:
	var done := []
	var stopped := []
	var before := []
	for job in jobs:
		done.append(false)
		stopped.append(0)
		before.append(job[0].global_position)
	_longest_stop = 0
	for f in max_frames:
		await t.physics_frame
		var all := true
		for i in jobs.size():
			if done[i]:
				continue
			var walker = jobs[i][0]
			if walker.call(jobs[i][1], jobs[i][2], SPEED):
				done[i] = true
				continue
			all = false
			var pos: Vector2 = walker.global_position
			if (before[i].x - _gap_x) * (pos.x - _gap_x) <= 0.0:
				_gap_low = minf(_gap_low, pos.y)
				_gap_high = maxf(_gap_high, pos.y)
			stopped[i] = stopped[i] + 1 if pos.distance_to(before[i]) < 0.5 else 0
			_longest_stop = maxi(_longest_stop, stopped[i])
			before[i] = pos
		if all:
			return f
	return -1


## Centre of the first solid footprint (physics layer 4) of `node` or its children.
func _solid_center(node: Node) -> Vector2:
	var bodies: Array = node.find_children("*", "StaticBody2D", true, false)
	bodies.push_front(node)
	for body in bodies:
		if body is StaticBody2D and body.collision_layer & 8:
			for shape in body.find_children("*", "CollisionShape2D", true, false):
				return shape.global_position
	return Vector2.INF


func _wall(parent: Node, rect: Rect2) -> StaticBody2D:
	var body := StaticBody2D.new()
	body.collision_layer = 8
	body.collision_mask = 0
	var shape := CollisionShape2D.new()
	var box := RectangleShape2D.new()
	box.size = rect.size
	shape.shape = box
	body.add_child(shape)
	body.position = rect.get_center()
	parent.add_child(body)
	return body
