class_name FarmPlot
extends Node2D
## A patch of soil split into CropSpots that are planted one at a time.
## Used for both farms: yours (RED, red flowers) and the neighbor's (BLUE,
## blue flowers, drawn mirrored).
##
## Art (v0.6): a pre-rendered soil bed (tools/render_props.py, 2x, scale 0.5) with
## 4 raised diagonal rows, 2 spots per row. The mirrored plot uses its own render
## (soil_mirrored.png) instead of flip_h, so the light still comes from the upper
## left. Each CropSpot draws its own hill, wet patch and plant sprites.
##
## Extra fields (v0.4): unlock_level > 0 means the field is for sale until the
## "More Farmland" upgrade reaches that level. Locked fields show a faint
## outline and a FOR SALE sign (field_sign.gd) where you can buy them.
##
## v0.10 [FARM]: the field remembers the flower kind the player planted on it last
## (`seed_kind`, saved): farmhands and villagers plant that kind here. Sprinklers ask
## get_thirsty_spots().

## Spot centres in plot pixels (the 198x95 footprint).
## KEEP IN SYNC with SPOT_CENTERS in tools/render_props.py (and the older
## tools/extract_sprites_from_sketch.py).
const SPOT_CENTERS: Array[Vector2] = [
	Vector2(27, 39), Vector2(59, 22), Vector2(58, 47), Vector2(92, 26),
	Vector2(97, 50), Vector2(129, 30), Vector2(127, 58), Vector2(152, 41),
]
const PLOT_SIZE := Vector2(198, 95)
const SOIL_TEXTURE := preload("res://assets/sprites/farm/hd/soil.png")
const SOIL_MIRRORED_TEXTURE := preload("res://assets/sprites/farm/hd/soil_mirrored.png")
const CROP_SPOT_SCENE_PATH := "res://scenes/farm/crop_spot/crop_spot.tscn"

@export var team: GameConfig.Team = GameConfig.Team.RED
## Draw the plot flipped left-right (the neighbor's farm faces yours).
@export var mirrored: bool = false
## Unique key in the save file.
@export var save_id: String = "farm_plot_1"
## 0 = yours from the start. N = unlocked by More Farmland level N.
@export var unlock_level: int = 0

@onready var soil: Sprite2D = $Soil
@onready var spots_root: Node2D = $Spots
@onready var for_sale_sign: Area2D = $ForSaleSign

var spots: Array[CropSpot] = []
## v0.10: the flower kind (FlowerCatalog id) the player planted last on this field.
var seed_kind: StringName = FlowerCatalog.DEFAULT


func _ready() -> void:
	add_to_group("saveable")
	add_to_group("red_plot" if team == GameConfig.Team.RED else "blue_plot")
	soil.texture = SOIL_MIRRORED_TEXTURE if mirrored else SOIL_TEXTURE
	soil.flip_h = false
	# Plants overlap their neighbours: draw the ones further back first.
	spots_root.y_sort_enabled = true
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
		spot.setup(self, team, i, mirrored)
		spots.append(spot)
	for_sale_sign.plot = self
	Events.upgrade_purchased.connect(_on_upgrade_purchased)
	_apply_lock(false)


func _process(_delta: float) -> void:
	if team != GameConfig.Team.RED or not is_unlocked():
		return
	var player := get_tree().get_first_node_in_group("player") as Node2D
	var near := player != null and player.global_position.distance_to(get_center()) < GameConfig.SPOT_DETAILS_RANGE
	if near != spots[0].show_details:
		for spot in spots:
			spot.show_details = near


func is_unlocked() -> bool:
	return unlock_level == 0 or GameState.get_field_count() > unlock_level


## Middle of the soil, in world coordinates.
func get_center() -> Vector2:
	return global_position + Vector2(0, -PLOT_SIZE.y / 2.0)


## Shows or hides the field depending on whether it is bought.
func _apply_lock(animate: bool) -> void:
	var unlocked := is_unlocked()
	soil.modulate.a = 1.0 if unlocked else 0.3
	spots_root.visible = unlocked
	for_sale_sign.visible = not unlocked
	for_sale_sign.collision_layer = 0 if unlocked else 16
	for spot in spots:
		spot.collision_layer = 16 if unlocked else 0
		spot.set_process(unlocked)
	if unlocked and animate:
		Fx.pop(soil, 0.2)


func _on_upgrade_purchased(id: StringName, _level: int) -> void:
	if id == &"farm_more_fields" and unlock_level > 0:
		var was_locked := not spots_root.visible
		_apply_lock(was_locked)
		if was_locked and is_unlocked():
			Events.show_message.emit("New field! 8 more spots to plant.")


## The Big Watering Can splashes water on thirsty neighbours of `center`.
func splash_water(center: CropSpot, radius: float) -> void:
	if radius <= 0.0:
		return
	for spot in spots:
		if spot != center and spot.can_water() and spot.position.distance_to(center.position) <= radius:
			spot.water_plant()


## v0.10: the kind helpers plant here (CropSpot.get_helper_seed() checks it is unlocked).
func get_seed_kind() -> StringName:
	return seed_kind


func set_seed_kind(kind: StringName) -> void:
	seed_kind = kind if FlowerCatalog.has_kind(kind) else FlowerCatalog.DEFAULT


## v0.10: the plants that have run dry, the ones closest to blooming first (sprinklers).
func get_thirsty_spots() -> Array[CropSpot]:
	var list: Array[CropSpot] = []
	for spot in spots:
		if spot.is_thirsty():
			list.append(spot)
	list.sort_custom(func(a: CropSpot, b: CropSpot) -> bool: return a.stage > b.stage)
	return list


## First spot that needs planting, watering or harvesting (neighbor AI and helpers).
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
	var data := {"spots": list}
	# v0.10: only written for the new flowers (a missing "seed" = the daisy).
	if seed_kind != FlowerCatalog.DEFAULT:
		data["seed"] = String(seed_kind)
	return data


func load_data(data: Dictionary) -> void:
	seed_kind = FlowerCatalog.clean_id(data.get("seed", FlowerCatalog.DEFAULT))
	var list: Array = data.get("spots", [])
	for i in mini(list.size(), spots.size()):
		spots[i].load_data(list[i])
