class_name CropSpot
extends Area2D
## One planting spot inside a FarmPlot. Planted, watered and harvested one at
## a time.
##
## EMPTY --plant--> SEEDED -> SPROUT -> GROWING -> BUDDING -> BLOOMING --harvest--> EMPTY
## A plant only grows while it has water (GameConfig.WATER_LASTS_SEC of growth
## per watering) and only in daylight. Thirsty plants show a bobbing water drop.
##
## Owned by a team: RED spots are yours. BLUE spots belong to the neighbor (his
## AI farms them); you can only steal his blooming flowers at night.

enum Stage { EMPTY, SEEDED, SPROUT, GROWING, BUDDING, BLOOMING }

## Size of one frame in the crop atlas (= the farm plot sprite size).
const FRAME_SIZE := Vector2(198, 95)
const WET_COLOR := Color(0.22, 0.13, 0.07, 0.5)
const DROP_COLOR := Color(0.3, 0.6, 1.0)
const HIGHLIGHT_COLOR := Color(1.0, 0.95, 0.4, 0.9)

@onready var plant_pivot: Node2D = $PlantPivot
@onready var plant_sprite: Sprite2D = $PlantPivot/PlantSprite
@onready var overlay: Node2D = $Overlay

var team: int = GameConfig.Team.RED
var index: int = 0
var stage: Stage = Stage.EMPTY
## Growth seconds done in the current stage.
var progress: float = 0.0
## Growth seconds of water left. 0 = thirsty.
var water: float = 0.0

var _highlighted: bool = false
var _time: float = 0.0
var _splash: float = 0.0


func _ready() -> void:
	add_to_group("interactable")
	overlay.draw.connect(_draw_overlay)


## Called by FarmPlot right after creating the spot.
## plot_top_left = the plot sprite's top-left corner, in plot coordinates.
func setup(p_team: int, p_index: int, atlas: Texture2D, plot_top_left: Vector2, mirrored: bool) -> void:
	team = p_team
	index = p_index
	plant_sprite.texture = atlas
	plant_sprite.flip_h = mirrored
	# Line the atlas frame up exactly with the plot sprite underneath.
	plant_sprite.position = plot_top_left - position
	_refresh_visual(false)


func _process(delta: float) -> void:
	_time += delta
	if _splash > 0.0:
		_splash = maxf(0.0, _splash - delta * 2.5)
	if is_growing() and water > 0.0 and (TimeManager.is_day() or GameConfig.GROWS_AT_NIGHT):
		water = maxf(0.0, water - delta)
		progress += delta * GameState.get_growth_multiplier()
		if progress >= GameConfig.GROWTH_STAGE_SEC:
			progress = 0.0
			stage = (stage + 1) as Stage
			_refresh_visual(true)
		if water == 0.0:
			queue_redraw()
	if is_thirsty() or _highlighted or _splash > 0.0:
		overlay.queue_redraw()


# --- State queries --------------------------------------------------------------

func is_growing() -> bool:
	return stage != Stage.EMPTY and stage != Stage.BLOOMING


func is_thirsty() -> bool:
	return is_growing() and water <= 0.0


## True if the owner has something to do here (used by the neighbor AI).
func needs_work() -> bool:
	return stage == Stage.EMPTY or stage == Stage.BLOOMING or is_thirsty()


func get_stage_name() -> String:
	return Stage.keys()[stage].capitalize()


# --- Actions (no cost checks; callers handle coins) -----------------------------

func plant() -> void:
	stage = Stage.SEEDED
	progress = 0.0
	water = 0.0
	_refresh_visual(true)


func water_plant() -> void:
	water = GameConfig.WATER_LASTS_SEC
	_splash = 1.0
	queue_redraw()


## Empties the spot. Returns how many flowers it gave (0 if not blooming).
func harvest() -> int:
	if stage != Stage.BLOOMING:
		return 0
	stage = Stage.EMPTY
	progress = 0.0
	water = 0.0
	_refresh_visual(true)
	return GameState.roll_harvest_amount() if team == GameConfig.Team.RED else GameConfig.FLOWERS_PER_SPOT


## The neighbor AI's one-button farming.
func do_work() -> void:
	if stage == Stage.EMPTY:
		plant()
		water_plant()
	elif stage == Stage.BLOOMING:
		harvest()
	elif is_thirsty():
		water_plant()


# --- Player interaction ---------------------------------------------------------

func get_interact_prompt() -> String:
	if team != GameConfig.Team.RED:
		if stage == Stage.BLOOMING:
			return "[E] Steal blue flowers!" if TimeManager.is_night() else "Neighbor's flowers (steal them at night!)"
		return "Neighbor's garden"
	match stage:
		Stage.EMPTY:
			return "[E] Plant a seed (%d coin)" % GameConfig.SEED_COST
		Stage.BLOOMING:
			return "[E] Harvest flowers"
	if is_thirsty():
		return "[E] Water plant (%s)" % get_stage_name()
	var pct := int(progress / GameConfig.GROWTH_STAGE_SEC * 100.0)
	var note := "  (sleeping until morning)" if TimeManager.is_night() and not GameConfig.GROWS_AT_NIGHT else ""
	return "%s %d%%  -  watered%s" % [get_stage_name(), pct, note]


func interact(_player: Node) -> void:
	if team != GameConfig.Team.RED:
		_interact_with_neighbor_spot()
		return
	if stage == Stage.EMPTY:
		if GameState.try_spend(GameConfig.SEED_COST):
			plant()
		else:
			Events.show_message.emit("Not enough coins for seeds!")
	elif stage == Stage.BLOOMING:
		var amount := harvest()
		GameState.add_flowers(amount)
		Events.show_message.emit("+%d flowers" % amount)
	elif is_thirsty():
		water_plant()


func _interact_with_neighbor_spot() -> void:
	if stage == Stage.BLOOMING and TimeManager.is_night():
		var amount := harvest()
		GameState.add_flowers(amount)
		Events.show_message.emit("Stole %d blue flowers! They sell just as well." % amount)
	elif stage == Stage.BLOOMING:
		Events.show_message.emit("Not in daylight! He'd see you. Come back at night.")


func set_highlighted(on: bool) -> void:
	_highlighted = on
	overlay.queue_redraw()


# --- Drawing --------------------------------------------------------------------

func _refresh_visual(animate: bool) -> void:
	plant_sprite.visible = stage != Stage.EMPTY
	if stage != Stage.EMPTY:
		var row := int(stage) - 1 # atlas rows: seeded, sprout, growing, budding, blooming
		plant_sprite.region_rect = Rect2(Vector2(index * FRAME_SIZE.x, row * FRAME_SIZE.y), FRAME_SIZE)
		if animate:
			Fx.pop(plant_pivot, 0.12)
	queue_redraw()
	overlay.queue_redraw()


## Wet soil patch (drawn under the plants).
func _draw() -> void:
	if water > 0.0:
		draw_set_transform(Vector2.ZERO, 0.0, Vector2(1.0, 0.45))
		draw_circle(Vector2.ZERO, 24.0, WET_COLOR)


## Highlight ring, thirsty drop and splash (drawn above the plants).
func _draw_overlay() -> void:
	if _highlighted:
		overlay.draw_set_transform(Vector2.ZERO, 0.0, Vector2(1.0, 0.45))
		overlay.draw_arc(Vector2.ZERO, 26.0, 0.0, TAU, 32, HIGHLIGHT_COLOR, 3.0)
		overlay.draw_set_transform(Vector2.ZERO)
	if _splash > 0.0:
		overlay.draw_set_transform(Vector2.ZERO, 0.0, Vector2(1.0, 0.45))
		overlay.draw_arc(Vector2.ZERO, 12.0 + 22.0 * (1.0 - _splash), 0.0, TAU, 24, Color(DROP_COLOR, _splash), 3.0)
		overlay.draw_set_transform(Vector2.ZERO)
	if is_thirsty():
		var top := Vector2(0, -34 + sin(_time * 4.0) * 3.0)
		overlay.draw_colored_polygon(PackedVector2Array([top + Vector2(0, -9), top + Vector2(-5, 0), top + Vector2(5, 0)]), DROP_COLOR)
		overlay.draw_circle(top, 5.0, DROP_COLOR)
		overlay.draw_arc(top, 5.0, 0.0, PI, 8, Color.BLACK, 1.5)


# --- Save --------------------------------------------------------------------

func save_data() -> Dictionary:
	return {"stage": int(stage), "progress": progress, "water": water}


func load_data(data: Dictionary) -> void:
	stage = clampi(int(data.get("stage", 0)), 0, Stage.BLOOMING) as Stage
	progress = float(data.get("progress", 0.0))
	water = float(data.get("water", 0.0))
	_refresh_visual(false)
