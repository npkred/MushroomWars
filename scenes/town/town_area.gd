class_name TownArea
extends Interior
## v0.10 TOWN: the town street, a room in the same world like the interiors (decision 0007)
## at GameConfig.TOWN_AREA_ORIGIN (slot Overworld/YSort/TownArea). You come in through the
## gate at the east edge (scenes/buildings/town_sign), by day only, and leave by the
## "HOME" sign on the left (a plain exit Door, so co-op player 2 can use it too) to
## Overworld/Markers/TownOutside. At dusk TownDirector rings the bell and walks you out.
##
## The scene holds the fixed parts (Background, EntrySpawn, ExitDoor, NightShade and the
## Director = the rules); their spots come from GameConfig (TOWN_*), set here. This script
## builds the rest: the four places (TownPlace: market board, quest board, tinkerer,
## fortune teller), the townsfolk (TownFolk), the menu (TownBoard, canvas layer 5) and
## the quest tracker in the HUD (TownQuestTracker, own canvas layer 3).
## The backdrop (sky, hills, the three houses, the cobbles) is one painted picture from
## tools/render_v10_town.py: nothing behind the walk area is solid or sorted.

const ART_DIR := "res://assets/sprites/town/hd/"
const BOARD_LAYER := 5
const HUD_LAYER := 3
## kind -> [art, prompt, footprint size (solid), has a glow layer].
const PLACE_DEFS := {
	&"tinker": ["tinker_stall", "[E] Tinkerer", Vector2(148, 18), false],
	&"market": ["market_board", "[E] Market board", Vector2(92, 12), false],
	&"quests": ["quest_board", "[E] Quest board", Vector2(92, 12), false],
	&"fortune": ["fortune_tent", "[E] Fortune teller", Vector2(104, 26), true],
}

var director: TownDirector
var board: TownBoard
var tracker: TownQuestTracker
## kind -> TownPlace.
var places: Dictionary = {}
var folk: Array[TownFolk] = []


func _ready() -> void:
	room_size = GameConfig.TOWN_ROOM_SIZE
	walk_rect = GameConfig.TOWN_WALK_RECT
	add_to_group("town_area")
	($EntrySpawn as Node2D).position = GameConfig.TOWN_ENTRY_POS
	($ExitDoor as Node2D).position = GameConfig.TOWN_EXIT_POS
	($NightShade as ColorRect).size = room_size
	director = $Director as TownDirector
	super._ready()
	_build_places()
	_build_folk()
	_build_ui()


## Outdoors again: the marker by the gate (the slot's instance sets no exit_marker).
func get_exit_position() -> Vector2:
	var marker := get_node_or_null(exit_marker) as Node2D if not exit_marker.is_empty() else null
	if marker == null:
		marker = get_node_or_null(^"../../Markers/TownOutside") as Node2D
	return marker.global_position if marker else GameConfig.TOWN_OUTSIDE_POS


## Opens the menu page of a place (&"market", &"quests", &"tinker", &"fortune").
func open_place(kind: StringName) -> void:
	if board == null or GameState.is_game_over:
		return
	if not TimeManager.is_day():
		Events.show_message.emit("Everybody has gone home for the night.")
		return
	board.open_page(kind)


func get_place(kind: StringName) -> TownPlace:
	return places.get(kind) as TownPlace


func _build_places() -> void:
	for kind: StringName in PLACE_DEFS:
		var def: Array = PLACE_DEFS[kind]
		var art := String(def[0])
		var place := TownPlace.new()
		place.name = art.to_pascal_case()
		place.position = GameConfig.TOWN_PLACES[kind]
		place.setup(kind, String(def[1]), load(ART_DIR + art + ".png"), load(ART_DIR + art + "_shadow.png"),
			load(ART_DIR + art + "_glow.png") if def[3] else null, def[2])
		add_child(place)
		places[kind] = place


func _build_folk() -> void:
	for i in GameConfig.TOWN_FOLK_COUNT:
		var one := TownFolk.make(i, get_walk_rect(), global_position)
		add_child(one)
		folk.append(one)


func _build_ui() -> void:
	board = TownBoard.new()
	board.name = "TownBoard"
	board.layer = BOARD_LAYER
	board.director = director
	add_child(board)
	var hud_layer := CanvasLayer.new()
	hud_layer.name = "TownHud"
	hud_layer.layer = HUD_LAYER
	add_child(hud_layer)
	tracker = TownQuestTracker.new()
	tracker.name = "QuestTracker"
	tracker.director = director
	hud_layer.add_child(tracker)
