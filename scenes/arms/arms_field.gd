class_name ArmsField
extends Node2D
## v0.10 [ARMS]: everything the player builds by hand (Overworld/YSort/ArmsField, group
## `arms_field`): the free-placed pieces (log walls, spike traps, bomb-shroom mines), the
## guard snail and the bow's quiver.
##
## Children it makes itself:
##   Snare (ArmsSnare)         slows enemies for the spike trap
##   Quiver (ArmsQuiver)       the bow's arrows (player.gd calls its static helpers)
##   BuildMode (ArmsBuildMode) the build_mode action: ghost, placing, picking up
##   Ui (CanvasLayer 3)        the build bar (x 560..1360, y 860..930, only in build mode)
##   GuardSnail                while the "arms_guard_snail" upgrade is owned
##   one ArmsPiece per saved row
## and a quiver chip it hangs on the HUD's weapon card (ArmsQuiverChip).
##
## Save: GameState.get_extra(&"arms") = {"pieces": [row, ...], "arrows": n, "hint": 1}.
## Rows are documented in ArmsPiece. Pieces write their own state into their
## row; a new game / a loaded save swaps the whole dictionary, which _process notices
## (the array is another object) and rebuilds the nodes from.
##
## Rules for WHERE a piece may stand live here (get_spot_problem); whether you MAY place
## one at all (village level, cap, money) is GameState.get_arms_problem().

const PIECE_SCRIPTS := {
	&"wall": preload("res://scenes/arms/pieces/arms_wall.gd"),
	&"spike_trap": preload("res://scenes/arms/pieces/spike_trap.gd"),
	&"mine": preload("res://scenes/arms/pieces/mine.gd"),
}
## Layers a piece may not overlap: world (1) + buildings (8).
const SOLID_MASK := 1 | 8
## Solid pieces also need the spot free of characters: red side (2) + enemies (4).
const CHARACTER_MASK := 2 | 4
## The space kept free around a building lot (empty or built), from the lot's origin.
const LOT_KEEP := Rect2(-84, -50, 168, 70)
const DOOR_KEEP := 46.0
const EXIT_KEEP := 30.0

var snare: ArmsSnare = null
var quiver: ArmsQuiver = null
var build_mode: ArmsBuildMode = null
var bar: ArmsBuildBar = null
var snail: GuardSnail = null

var _rows_ref: Array = []
var _synced: bool = false
var _pieces: Array[ArmsPiece] = []
var _player_ref: WeakRef = null
var _chip: Control = null
var _chip_tries: int = 0
var _query_shape: RectangleShape2D = null


func _ready() -> void:
	add_to_group(&"arms_field")
	snare = ArmsSnare.new()
	snare.name = "Snare"
	add_child(snare)
	quiver = ArmsQuiver.new()
	quiver.name = "Quiver"
	add_child(quiver)
	build_mode = ArmsBuildMode.new()
	build_mode.name = "BuildMode"
	build_mode.field = self
	add_child(build_mode)
	var layer := CanvasLayer.new()
	layer.name = "Ui"
	layer.layer = 3
	add_child(layer)
	bar = ArmsBuildBar.new()
	bar.name = "BuildBar"
	bar.field = self
	layer.add_child(bar)
	Events.upgrade_purchased.connect(_on_upgrade_purchased)
	Events.day_started.connect(_on_day_started)
	_sync()


func _process(_delta: float) -> void:
	_sync()
	if _chip == null and _chip_tries < 120:
		_chip_tries += 1
		_attach_chip()


# --- Pieces ------------------------------------------------------------------------------

## The saved rows (made on first use).
func rows() -> Array:
	var arms := GameState.get_extra(&"arms")
	if not (arms.get("pieces") is Array):
		arms["pieces"] = []
	return arms["pieces"]


func pieces() -> Array[ArmsPiece]:
	return _pieces


func count(kind: StringName = &"") -> int:
	if kind == &"":
		return _pieces.size()
	var n := 0
	for piece in _pieces:
		if piece.kind == kind:
			n += 1
	return n


## The piece whose footprint (a little grown) holds `point`, or null.
func piece_at(point: Vector2, grow: float = 5.0) -> ArmsPiece:
	var best: ArmsPiece = null
	var best_dist := INF
	for piece in _pieces:
		if not piece.get_rect().grow(grow).has_point(point):
			continue
		var d := piece.get_center().distance_squared_to(point)
		if d < best_dist:
			best = piece
			best_dist = d
	return best


## Why `kind` can't be placed at `pos` right now ("" = it can): GameState's rules
## (village level, cap, money) first, then the spot.
func get_place_problem(kind: StringName, pos: Vector2, turned: bool = false) -> String:
	var problem := GameState.get_arms_problem(kind)
	if problem != "":
		return problem
	return get_spot_problem(kind, pos, turned)


## Why the spot is no good ("" = free): your side only, inside the walk area, not on a
## footprint, a field, a lot, a doorway, another piece or right next to something you
## use with E; solid pieces also not on top of somebody.
func get_spot_problem(kind: StringName, pos: Vector2, turned: bool = false) -> String:
	if not ArmsCatalog.has_kind(kind):
		return "Unknown piece"
	var rect := ArmsCatalog.rect_at(kind, pos, turned)
	var keep := rect.grow(GameConfig.ARMS_CLEARANCE)
	if rect.end.x > GameConfig.ARMS_BUILD_MAX_X:
		return "Only on your side of the valley"
	if not GameConfig.WALK_AREA.grow(-2.0).encloses(rect):
		return "Not here"
	for point: Vector2 in [rect.get_center(), rect.position, rect.end, Vector2(rect.position.x, rect.end.y), Vector2(rect.end.x, rect.position.y)]:
		if not Nav.is_walkable(point):
			return "Something is in the way"
	for piece in _pieces:
		if piece.get_rect().intersects(keep):
			return "Too close to another piece"
	for group: StringName in [&"red_plot", &"blue_plot"]:
		for node in get_tree().get_nodes_in_group(group):
			var plot := node as Node2D
			if plot and _plot_rect(plot).intersects(keep):
				return "Not on a field"
	for node in get_tree().get_nodes_in_group(&"build_site"):
		var lot := node as Node2D
		if lot and Rect2(lot.global_position + LOT_KEEP.position, LOT_KEEP.size).intersects(rect):
			return "Keep the building lots free"
	for point in _exit_points():
		if ArmsCatalog.rect_distance(rect, point) < EXIT_KEEP:
			return "Keep the doorway free"
	for node in get_tree().get_nodes_in_group(&"interactable"):
		var thing := node as Node2D
		if thing == null or thing is ArmsPiece or not thing.is_visible_in_tree():
			continue
		if thing.is_in_group(&"build_site") or thing is CropSpot:
			continue  # covered above
		var room := DOOR_KEEP if thing is Door else GameConfig.ARMS_INTERACT_CLEARANCE
		if ArmsCatalog.rect_distance(rect, thing.global_position) < room:
			return "Keep the doorway free" if thing is Door else "Too close to something you use"
	if _overlaps(keep, SOLID_MASK):
		return "Something is in the way"
	if ArmsCatalog.is_solid(kind) and _overlaps(rect, CHARACTER_MASK):
		return "Someone is standing there"
	return ""


## Puts a piece down. With `pay` (the normal way) it checks get_place_problem() and takes
## the price; without, it is simply there (tests, scripted scenes). Null if it can't.
func place(kind: StringName, pos: Vector2, turned: bool = false, pay: bool = true) -> ArmsPiece:
	if not ArmsCatalog.has_kind(kind):
		return null
	turned = turned and ArmsCatalog.can_turn(kind)
	if pay:
		if get_place_problem(kind, pos, turned) != "":
			return null
		var cost := GameState.get_arms_cost(kind)
		if not GameState.try_spend(cost.x):
			return null
		if cost.y > 0:
			GameState.add_wood(-cost.y)
	var row := {"k": String(kind), "x": pos.x, "y": pos.y, "t": 1 if turned else 0}
	rows().append(row)
	var piece := _spawn(row, true)
	if piece == null:
		rows().erase(row)
		return null
	if kind == &"wall":
		Medals.bump("walls_placed")
	Events.arms_piece_placed.emit(kind, pos)
	Events.sfx_cue.emit(&"hammer", piece.get_center())
	return piece


## E on a piece: it comes back as coins / wood (GameState.get_arms_refund()).
func pick_up(piece: ArmsPiece, player: Node = null) -> void:
	if piece == null or piece.is_gone():
		return
	var refund := piece.get_refund()
	var center := piece.get_center()
	_give_back(refund)
	var parts: PackedStringArray = []
	if refund.x > 0:
		parts.append(tr("+%d coins") % refund.x)
	if refund.y > 0:
		parts.append(tr("+%d wood") % refund.y)
	if not parts.is_empty():
		Fx.float_text(self, center, "  ".join(parts), Color(0.9, 1.0, 0.75))
	Fx.burst(self, center, &"dust", Color.WHITE, 0.6)
	Events.sfx_cue.emit(&"hammer", center)
	remove_piece(piece)


## Takes a piece out of the world and out of the save (no refund).
func remove_piece(piece: ArmsPiece) -> void:
	if piece == null or piece.is_gone():
		return
	var list := rows()
	for i in list.size():
		if is_same(list[i], piece.entry):
			list.remove_at(i)
			break
	_pieces.erase(piece)
	var kind := piece.kind
	var at := piece.global_position
	piece.mark_gone()
	piece.queue_free()
	Events.arms_piece_removed.emit(kind, at)


## Every piece gone (tests, a fresh start).
func clear() -> void:
	for piece in _pieces.duplicate():
		remove_piece(piece)


# --- Player / world lookups --------------------------------------------------------------

func get_player() -> Node2D:
	var player: Node2D = _player_ref.get_ref() as Node2D if _player_ref else null
	if player == null or not player.is_inside_tree():
		player = get_tree().get_first_node_in_group(&"player") as Node2D
		_player_ref = weakref(player) if player else null
	return player


## The guided tutorial is running (build mode waits for it to finish).
func is_tutorial_active() -> bool:
	var tutorial := get_tree().get_first_node_in_group(&"tutorial")
	return tutorial != null and tutorial.has_method("is_active") and bool(tutorial.call("is_active"))


## Where the snail waits by day: beside the Town Hall (your house).
func get_snail_post() -> Vector2:
	var house := get_tree().get_first_node_in_group(&"red_house") as Node2D
	var base := house.global_position if house else Vector2(462, 842)
	return Nav.nearest_walkable(base + GameConfig.SNAIL_POST_OFFSET)


func _plot_rect(plot: Node2D) -> Rect2:
	var size := FarmPlot.PLOT_SIZE
	return Rect2(plot.global_position + Vector2(-size.x * 0.5, -size.y), size)


## Where you stand after leaving a building (Overworld/Markers).
func _exit_points() -> Array[Vector2]:
	var out: Array[Vector2] = []
	var world := get_parent().get_parent() if get_parent() else null
	var markers := world.get_node_or_null("Markers") if world else null
	if markers:
		for child in markers.get_children():
			if child is Node2D:
				out.append((child as Node2D).global_position)
	return out


func _overlaps(rect: Rect2, mask: int) -> bool:
	if _query_shape == null:
		_query_shape = RectangleShape2D.new()
	_query_shape.size = rect.size
	var query := PhysicsShapeQueryParameters2D.new()
	query.shape = _query_shape
	query.transform = Transform2D(0.0, rect.get_center())
	query.collision_mask = mask
	query.collide_with_areas = false
	return not get_world_2d().direct_space_state.intersect_shape(query, 1).is_empty()


# --- Sync with the save ------------------------------------------------------------------

func _sync() -> void:
	var list := rows()
	if _synced and is_same(list, _rows_ref):
		return
	_synced = true
	_rows_ref = list
	var had_solid := false
	for piece in _pieces:
		had_solid = had_solid or piece.is_solid()
		piece.mark_gone()
		piece.queue_free()
	_pieces.clear()
	if snare:
		snare.release_all()
	for i in range(list.size() - 1, -1, -1):
		if not (list[i] is Dictionary) or not ArmsCatalog.has_kind(StringName(str((list[i] as Dictionary).get("k", "")))):
			list.remove_at(i)
	for row: Dictionary in list:
		_spawn(row, false)
	if had_solid and count(&"wall") == 0:
		Events.nav_changed.emit()
	_sync_snail()
	if quiver:
		quiver.on_state_replaced()


func _spawn(row: Dictionary, fresh: bool) -> ArmsPiece:
	var kind := StringName(str(row.get("k", "")))
	var script: GDScript = PIECE_SCRIPTS.get(kind)
	if script == null:
		return null
	var piece: ArmsPiece = script.new()
	piece.name = "Piece"
	piece.setup(self, row, fresh)
	_pieces.append(piece)
	add_child(piece, true)
	return piece


func _give_back(refund: Vector2i) -> void:
	if refund.x > 0:
		GameState.add_coins(refund.x)
	if refund.y > 0:
		# (Not add_wood(): wood you get back is not wood you gathered: no goal progress.)
		GameState.wood += refund.y
		Events.wood_changed.emit(GameState.wood)


# --- Guard snail -------------------------------------------------------------------------

func _sync_snail() -> void:
	var owned := GameState.has_snail()
	if owned and not is_instance_valid(snail):
		snail = GuardSnail.new()
		snail.name = "GuardSnail"
		snail.field = self
		add_child(snail)
	elif not owned and is_instance_valid(snail):
		snail.queue_free()
		snail = null


func _on_upgrade_purchased(id: StringName, _level: int) -> void:
	if id == &"arms_guard_snail":
		_sync_snail()
		if is_instance_valid(snail):
			snail.celebrate()


# --- HUD bits ----------------------------------------------------------------------------

## Hangs the quiver chip on the HUD's weapon card (it draws the arrows where the card
## shows the infinity sign for weapons without ammo).
func _attach_chip() -> void:
	var card := _find_weapon_card()
	if card == null:
		return
	_chip = ArmsQuiverChip.new()
	_chip.name = "ArmsQuiverChip"
	card.add_child(_chip)


func _find_weapon_card() -> Control:
	var node: Node = self
	while node != null:
		var hud := node.get_node_or_null("HUD")
		if hud != null:
			var card := hud.get_node_or_null("%WeaponCard") as Control
			if card == null:
				card = hud.find_child("WeaponCard", true, false) as Control
			return card
		node = node.get_parent()
	return null


func _exit_tree() -> void:
	if is_instance_valid(_chip):
		_chip.queue_free()
	_chip = null


## One reminder that build mode exists, the first morning after a night (not in
## scripted runs, not while the tutorial talks).
func _on_day_started(day: int) -> void:
	if TimeManager.resuming or day < 2 or ArmsBuildMode.is_scripted_run() or is_tutorial_active():
		return
	var arms := GameState.get_extra(&"arms")
	if int(arms.get("hint", 0)) != 0:
		return
	arms["hint"] = 1
	Events.show_message.emit(Controls.fill_prompt("[B] Build mode: log walls and traps for the night."))
