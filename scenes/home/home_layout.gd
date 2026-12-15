class_name HomeLayout
extends RefCounted
## v0.10 [HOME] the grid of the red house: where a furniture piece's fixed spot
## (FurnitureCatalog `spot`) lies in the room, and the check that all spots fit together.
## Pure maths over FurnitureCatalog and the HOME_* numbers in GameConfig.
##
## Three layers: solid floor pieces (cells of HOME_GRID_SIZE; the bed, the flower chest and
## the catalog table are fixtures that take cells too), rugs (floor cells, under everything)
## and the wall row (narrow cells; the window, the fireplace and the bookcase block some).
## A cell is Vector2i(col, row), wall cells Vector2i(wall col, 0); a piece's spot is the
## top-left cell of its footprint.

const NEIGHBORS: Array[Vector2i] = [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]


## The floor cells `size` cells from `cell`, as a rect in room pixels.
static func floor_rect(cell: Vector2i, size: Vector2i = Vector2i.ONE) -> Rect2:
	return Rect2(GameConfig.HOME_GRID_ORIGIN + Vector2(cell) * GameConfig.HOME_CELL, Vector2(size) * GameConfig.HOME_CELL)


## `cols` wall cells from wall col `col`, as a rect in room pixels.
static func wall_rect(col: int, cols: int = 1) -> Rect2:
	return Rect2(GameConfig.HOME_WALL_ORIGIN_X + col * GameConfig.HOME_WALL_CELL_W, GameConfig.HOME_WALL_TOP_Y,
			cols * GameConfig.HOME_WALL_CELL_W, GameConfig.HOME_WALL_LINE_Y - GameConfig.HOME_WALL_TOP_Y)


## The cells a piece takes on its spot (wall pieces: Vector2i(wall col, 0) each).
static func cells_of(piece: Dictionary) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	var size: Vector2i = piece.size
	var spot: Vector2i = piece.spot
	for y in size.y:
		for x in size.x:
			out.append(spot + Vector2i(x, y))
	return out


## The piece's footprint in room pixels (its floor cells or its wall strip).
static func footprint_rect(piece: Dictionary) -> Rect2:
	var size: Vector2i = piece.size
	var spot: Vector2i = piece.spot
	return wall_rect(spot.x, size.x) if piece.kind == &"wall" else floor_rect(spot, size)


## Where the piece's node goes: its feet (floor), its middle (rug), the wall's foot (wall).
static func get_anchor(piece: Dictionary) -> Vector2:
	var r := footprint_rect(piece)
	match piece.kind:
		&"wall":
			return Vector2(r.get_center().x, GameConfig.HOME_WALL_LINE_Y)
		&"rug":
			return r.get_center()
	return Vector2(r.get_center().x, r.end.y - GameConfig.HOME_BODY_FEET_INSET)


## The solid body of a floor piece (what you bump into), in room pixels.
static func body_rect(piece: Dictionary) -> Rect2:
	var feet := get_anchor(piece)
	var width := float(piece.size.x) * GameConfig.HOME_CELL.x - GameConfig.HOME_BODY_SIDE_MARGIN * 2.0
	return Rect2(feet.x - width / 2.0, feet.y - GameConfig.HOME_BODY_DEPTH, width, GameConfig.HOME_BODY_DEPTH)


## Everything wrong with the catalog's spots ([] = all pieces fit in the room together):
## inside their layer, not on each other, solids off the fixtures and off the cells that
## must stay free, and every free floor cell still reachable from the door.
static func check_catalog() -> PackedStringArray:
	var problems := PackedStringArray()
	var grid := Rect2i(Vector2i.ZERO, GameConfig.HOME_GRID_SIZE)
	var solid := {}
	var fixtures := {}
	for rect in GameConfig.HOME_FIXTURE_CELLS:
		for y in rect.size.y:
			for x in rect.size.x:
				fixtures[rect.position + Vector2i(x, y)] = true
				solid[rect.position + Vector2i(x, y)] = &"fixture"
	var keep := {}
	for rect in GameConfig.HOME_KEEP_CLEAR_CELLS:
		for y in rect.size.y:
			for x in rect.size.x:
				keep[rect.position + Vector2i(x, y)] = true
	var wall := {}
	for span in GameConfig.HOME_WALL_BLOCKED:
		for col in range(span.x, span.y + 1):
			wall[col] = &"room"
	var rugs := {}
	for piece in FurnitureCatalog.PIECES:
		var size: Vector2i = piece.size
		var spot: Vector2i = piece.spot
		var id: StringName = piece.id
		if piece.kind == &"wall":
			if spot.y != 0 or spot.x < 0 or spot.x + size.x > GameConfig.HOME_WALL_CELLS:
				problems.append("%s: off the wall" % id)
				continue
			for c in cells_of(piece):
				if wall.has(c.x):
					problems.append("%s: wall cell %d is taken by %s" % [id, c.x, wall[c.x]])
				wall[c.x] = id
			continue
		if not grid.encloses(Rect2i(spot, size)):
			problems.append("%s: outside the floor grid" % id)
			continue
		for c in cells_of(piece):
			if piece.kind == &"rug":
				if rugs.has(c) or fixtures.has(c):
					problems.append("%s: cell %s is taken" % [id, c])
				rugs[c] = id
			else:
				if solid.has(c):
					problems.append("%s: cell %s is taken by %s" % [id, c, solid[c]])
				if keep.has(c):
					problems.append("%s: cell %s must stay free" % [id, c])
				solid[c] = id
	# Walk from the door over the free cells: none may be walled off.
	var seen := {GameConfig.HOME_ENTRY_CELL: true}
	var queue: Array[Vector2i] = [GameConfig.HOME_ENTRY_CELL]
	if solid.has(GameConfig.HOME_ENTRY_CELL):
		problems.append("the entry cell is taken")
	while not queue.is_empty():
		var at: Vector2i = queue.pop_back()
		for step in NEIGHBORS:
			var next := at + step
			if grid.has_point(next) and not solid.has(next) and not seen.has(next):
				seen[next] = true
				queue.append(next)
	var free := grid.size.x * grid.size.y - solid.size()
	if seen.size() != free:
		problems.append("%d free floor cells can't be reached from the door" % (free - seen.size()))
	return problems
