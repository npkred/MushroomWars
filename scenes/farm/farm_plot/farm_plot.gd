class_name FarmPlot
extends Node2D
## A patch of soil split into CropSpots that are planted one at a time.
## Used for both farms: yours (RED, red flowers) and the neighbor's (BLUE,
## blue flowers, drawn mirrored).
##
## Spot art: one atlas per flower colour, made by
## tools/extract_sprites_from_sketch.py from the original sketch frames.
## When every spot is at the same stage the plot looks exactly like the sketch.

## Spot centres in plot-sprite pixels (198x95 image).
## KEEP IN SYNC with SPOT_CENTERS in tools/extract_sprites_from_sketch.py
const SPOT_CENTERS: Array[Vector2] = [
	Vector2(27, 39), Vector2(59, 22), Vector2(58, 47), Vector2(92, 26),
	Vector2(97, 50), Vector2(129, 30), Vector2(127, 58), Vector2(152, 41),
]
const PLOT_SIZE := Vector2(198, 95)
const ATLASES := {
	GameConfig.Team.RED: preload("res://assets/sprites/farm/crops_red_atlas.png"),
	GameConfig.Team.BLUE: preload("res://assets/sprites/farm/crops_blue_atlas.png"),
}
const CROP_SPOT_SCENE_PATH := "res://scenes/farm/crop_spot/crop_spot.tscn"

@export var team: GameConfig.Team = GameConfig.Team.RED
## Draw the plot flipped left-right (the neighbor's farm faces yours).
@export var mirrored: bool = false
## Unique key in the save file.
@export var save_id: String = "farm_plot_1"

@onready var soil: Sprite2D = $Soil
@onready var spots_root: Node2D = $Spots

var spots: Array[CropSpot] = []


func _ready() -> void:
	add_to_group("saveable")
	add_to_group("red_plot" if team == GameConfig.Team.RED else "blue_plot")
	soil.flip_h = mirrored
	var top_left := Vector2(-PLOT_SIZE.x / 2.0, -PLOT_SIZE.y)
	var spot_scene: PackedScene = load(CROP_SPOT_SCENE_PATH)
	for i in SPOT_CENTERS.size():
		var spot := spot_scene.instantiate() as CropSpot
		var pos := SPOT_CENTERS[i] + top_left
		if mirrored:
			pos.x = -pos.x
		spot.position = pos
		spot.name = "Spot%d" % i
		spots_root.add_child(spot)
		spot.setup(team, i, ATLASES[team], top_left, mirrored)
		spots.append(spot)


## First spot that needs planting, watering or harvesting (neighbor AI).
func get_next_job() -> CropSpot:
	for spot in spots:
		if spot.needs_work():
			return spot
	return null


# --- Save --------------------------------------------------------------------

func save_data() -> Dictionary:
	var list := []
	for spot in spots:
		list.append(spot.save_data())
	return {"spots": list}


func load_data(data: Dictionary) -> void:
	var list: Array = data.get("spots", [])
	for i in mini(list.size(), spots.size()):
		spots[i].load_data(list[i])
