class_name FurnitureCatalog
extends RefCounted
## v0.10 [HOME] every furniture piece of the red house. The catalog on the table sells the
## ones without `starter`; the starters come with the house and always stand there. Every
## piece has ONE fixed spot in the room: buy it and it stands there, sell it and it is gone.
## What you bought is saved in GameState.get_extra(&"home")["owned"].
##
## Fields (one piece per line):
##   id       StringName, never rename (save key)
##   name     shown on the card          desc  one line for the card
##   kind     &"floor" = solid, stands on floor cells (one row deep, you walk around it)
##            &"rug"   = lies on floor cells, you walk over it, solids may stand on it
##            &"wall"  = hangs on the wall row
##   size     cells it takes: Vector2i(cols, rows) of the floor grid (GameConfig.HOME_CELL);
##            wall pieces: Vector2i(wall cells, 1) (GameConfig.HOME_WALL_CELL_W wide each)
##   comfort  comfort points while you own it
##   cost     Vector2i(coins, wood)
##   starter  true = it comes with the house (free, comfort 0, can't be sold)
##   spot     its cell: Vector2i(col, row) (wall pieces: Vector2i(wall col, 0)). Spots must
##            fit together: HomeLayout.check_catalog() (run by tests/sections/36_home.gd)
##   art      file in ART_DIR (2x art from tools/render_v10_home.py), or a full res:// path
##   feet     floor pieces: 2x px between the picture's bottom edge and the line it stands on
##   wall_top wall pieces: room y of the picture's top edge
##   glow     optional light: [Vector2 2x px from the picture's top-left, Color, scale of glow.png]

const ART_DIR := "res://assets/sprites/home/hd/"
## Wall art has this many 2x px of baked wall shadow on its right and bottom edge
## (tools/render_v10_home.py WALL_PAD): it is not part of the piece's width.
const WALL_ART_PAD := 24.0
const KIND_NAMES := {&"floor": "FLOOR", &"rug": "RUG", &"wall": "WALL"}

const PIECES: Array[Dictionary] = [
	# --- Came with the house (the v0.6 room had them painted in) ---------------------
	{"id": &"rug_braided", "name": "Braided Rug", "desc": "It came with the house. So did the crumbs.", "kind": &"rug", "size": Vector2i(7, 3), "comfort": 0, "cost": Vector2i(0, 0), "starter": true, "spot": Vector2i(4, 1), "art": "rug_braided.png"},
	{"id": &"plant_pot", "name": "Potted Plant", "desc": "Needs no water. Nobody knows why.", "kind": &"floor", "size": Vector2i(1, 1), "comfort": 0, "cost": Vector2i(0, 0), "starter": true, "spot": Vector2i(14, 0), "art": "res://assets/sprites/furniture/hd/plant_pot.png", "feet": 8.0},
	{"id": &"jar_shelf", "name": "Jar Shelf", "desc": "Jam, pickles and one jar nobody dares to open.", "kind": &"wall", "size": Vector2i(4, 1), "comfort": 0, "cost": Vector2i(0, 0), "starter": true, "spot": Vector2i(1, 0), "art": "jar_shelf.png", "wall_top": 118.0},
	{"id": &"clock", "name": "Wall Clock", "desc": "Tick, tock. The night always comes.", "kind": &"wall", "size": Vector2i(2, 1), "comfort": 0, "cost": Vector2i(0, 0), "starter": true, "spot": Vector2i(18, 0), "art": "clock.png", "wall_top": 84.0},
	{"id": &"painting_landscape", "name": "Landscape Painting", "desc": "The hills behind your fields, on a sunny day.", "kind": &"wall", "size": Vector2i(3, 1), "comfort": 0, "cost": Vector2i(0, 0), "starter": true, "spot": Vector2i(20, 0), "art": "painting_landscape.png", "wall_top": 91.0},
	# --- Mail order ------------------------------------------------------------------
	{"id": &"pouf", "name": "Pouf", "desc": "A squishy seat for tired stems.", "kind": &"floor", "size": Vector2i(1, 1), "comfort": 1, "cost": Vector2i(25, 0), "spot": Vector2i(5, 3), "art": "pouf.png", "feet": 10.0},
	{"id": &"rug_sun", "name": "Sun Rug", "desc": "A sunny rug. Warm toes, happy shroom.", "kind": &"rug", "size": Vector2i(4, 2), "comfort": 1, "cost": Vector2i(30, 0), "spot": Vector2i(11, 2), "art": "rug_sun.png"},
	{"id": &"flower_stand", "name": "Flower Stand", "desc": "Your best blooms, shown off on a tall stand.", "kind": &"floor", "size": Vector2i(1, 1), "comfort": 1, "cost": Vector2i(35, 0), "spot": Vector2i(13, 0), "art": "flower_stand.png", "feet": 10.0},
	{"id": &"floor_lamp", "name": "Floor Lamp", "desc": "A warm light for long nights.", "kind": &"floor", "size": Vector2i(1, 1), "comfort": 1, "cost": Vector2i(40, 0), "spot": Vector2i(9, 0), "art": "floor_lamp.png", "feet": 10.0, "glow": [Vector2(55, 60), Color(1.0, 0.8, 0.45, 0.6), 0.75]},
	{"id": &"nightstand", "name": "Side Table", "desc": "A little table with a candle on it.", "kind": &"floor", "size": Vector2i(1, 1), "comfort": 1, "cost": Vector2i(20, 6), "spot": Vector2i(4, 2), "art": "nightstand.png", "feet": 10.0, "glow": [Vector2(40, 37), Color(1.0, 0.75, 0.4, 0.5), 0.4]},
	{"id": &"portrait", "name": "Family Portrait", "desc": "Great-grandshroom keeps an eye on you.", "kind": &"wall", "size": Vector2i(3, 1), "comfort": 2, "cost": Vector2i(70, 0), "spot": Vector2i(23, 0), "art": "portrait.png", "wall_top": 82.0},
	{"id": &"armchair", "name": "Armchair", "desc": "Big, red and very comfy.", "kind": &"floor", "size": Vector2i(2, 1), "comfort": 2, "cost": Vector2i(60, 8), "spot": Vector2i(2, 3), "art": "armchair.png", "feet": 10.0},
	{"id": &"gramophone", "name": "Gramophone", "desc": "It plays the same record. You love it anyway.", "kind": &"floor", "size": Vector2i(1, 1), "comfort": 2, "cost": Vector2i(110, 0), "spot": Vector2i(14, 1), "art": "gramophone.png", "feet": 10.0},
	{"id": &"stove", "name": "Iron Stove", "desc": "A hot stove makes any house a home.", "kind": &"floor", "size": Vector2i(2, 1), "comfort": 3, "cost": Vector2i(140, 0), "spot": Vector2i(13, 3), "art": "stove.png", "feet": 10.0, "glow": [Vector2(100, 196), Color(1.0, 0.55, 0.25, 0.55), 0.55]},
	{"id": &"tub", "name": "Wash Tub", "desc": "A hot bath after a long fight.", "kind": &"floor", "size": Vector2i(2, 1), "comfort": 3, "cost": Vector2i(120, 15), "spot": Vector2i(0, 5), "art": "tub.png", "feet": 10.0},
]


static func all() -> Array[Dictionary]:
	return PIECES


## The piece with this id ({} if there is none).
static func get_piece(id: StringName) -> Dictionary:
	for piece in PIECES:
		if piece.id == id:
			return piece
	return {}


static func has_piece(id: StringName) -> bool:
	return not get_piece(id).is_empty()


## Ids in catalog order: the starters (`starter` true), what the catalog sells (false).
static func get_ids(starter: bool) -> Array[StringName]:
	var ids: Array[StringName] = []
	for piece in PIECES:
		if bool(piece.get("starter", false)) == starter:
			ids.append(piece.id)
	return ids


## Comfort of everything the catalog sells (the most you can have).
static func get_max_comfort() -> int:
	var total := 0
	for piece in PIECES:
		total += int(piece.get("comfort", 0))
	return total


static func get_art_path(piece: Dictionary) -> String:
	var art := String(piece.get("art", ""))
	return art if art.begins_with("res://") else ART_DIR + art


static func get_texture(piece: Dictionary) -> Texture2D:
	var path := get_art_path(piece)
	if not ResourceLoader.exists(path):
		return null
	return load(path) as Texture2D
