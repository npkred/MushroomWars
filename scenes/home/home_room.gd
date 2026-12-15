class_name HomeRoom
extends Node2D
## v0.10 [HOME] the furniture side of your house: the node `Home` in
## red_house_interior.tscn, at the room's top-left corner (so its local pixels are the
## room's). It is y-sorted like the room, so pieces sort with you.
##
##   pieces   one FurniturePiece for every piece you own (GameState.owns_furniture()), on
##            its fixed spot (FurnitureCatalog). sync() brings the nodes in line: at start,
##            after a load, whenever Events.home_changed fires, and when you walk in.
##   catalog  the mail-order book on the table (CatalogTable): open_catalog() shows the
##            FurnitureMenu (buy, sell).
##   chest    the flower chest (FlowerChest): open_chest() shows the ChestMenu.
## The menus are made on first use (Main is loaded many times in tests). Everything is
## shut while the guided first day runs (is_usable()).

## Groups of everybody who can stand in the room.
const CHARACTER_GROUPS: Array[StringName] = [&"player", &"buddy", &"red_helper"]

## The menus (null until first used).
var catalog_menu: FurnitureMenu = null
var chest_menu: ChestMenu = null

## piece id -> FurniturePiece standing in the room.
var _pieces: Dictionary = {}
var _synced_once: bool = false


func _ready() -> void:
	add_to_group("home_room")
	Events.home_changed.connect(sync)
	Events.game_loaded.connect(sync)
	Events.area_changed.connect(_on_area_changed)
	sync()


## Brings the piece nodes in line with what you own (cheap when nothing changed).
func sync() -> void:
	var solids_changed := false
	for id: StringName in _pieces.keys():
		var node: FurniturePiece = _pieces[id]
		if GameState.owns_furniture(id) and is_instance_valid(node):
			continue
		if is_instance_valid(node):
			solids_changed = solids_changed or node.is_solid()
			node.queue_free()
		_pieces.erase(id)
	for piece in FurnitureCatalog.PIECES:
		var id: StringName = piece.id
		if _pieces.has(id) or not GameState.owns_furniture(id):
			continue
		var node := FurniturePiece.make(id)
		add_child(node)
		_pieces[id] = node
		if node.is_solid():
			solids_changed = true
			_make_room_for(piece)
		if _synced_once:
			node.pop_in()
	_synced_once = true
	if solids_changed:
		Events.nav_changed.emit()


## The node of a piece you own (null otherwise).
func get_piece_node(id: StringName) -> FurniturePiece:
	var node: FurniturePiece = _pieces.get(id)
	return node if is_instance_valid(node) else null


func get_interior() -> Interior:
	return get_parent() as Interior


## False while the guided first day runs: the catalog and the chest stay shut.
func is_usable() -> bool:
	if not is_inside_tree():
		return false
	var tutorial := get_tree().get_first_node_in_group("tutorial")
	return tutorial == null or not tutorial.has_method("is_active") or not tutorial.is_active()


func open_catalog() -> void:
	if not is_usable():
		return
	if catalog_menu == null:
		catalog_menu = FurnitureMenu.new()
		catalog_menu.name = "FurnitureMenu"
		add_child(catalog_menu)
	catalog_menu.open_menu()


func open_chest() -> void:
	if not is_usable():
		return
	if chest_menu == null:
		chest_menu = ChestMenu.new()
		chest_menu.name = "ChestMenu"
		add_child(chest_menu)
	chest_menu.open_menu()


## A solid piece just appeared: whoever stands on its spot steps in front of it (or
## behind it when there is no floor in front).
func _make_room_for(piece: Dictionary) -> void:
	var interior := get_interior()
	if interior == null or not is_inside_tree():
		return
	var margin := GameConfig.HOME_CHARACTER_MARGIN
	var body := HomeLayout.body_rect(piece).grow(margin)
	var walk := interior.walk_rect
	for group in CHARACTER_GROUPS:
		for node in get_tree().get_nodes_in_group(group):
			var who := node as Node2D
			if who == null or not body.has_point(to_local(who.global_position)):
				continue
			var at := to_local(who.global_position)
			at.y = body.end.y + 1.0 if body.end.y + 1.0 <= walk.end.y else body.position.y - 1.0
			who.global_position = to_global(at)


func _on_area_changed(interior: Node) -> void:
	if interior != null and interior == get_interior():
		sync()
