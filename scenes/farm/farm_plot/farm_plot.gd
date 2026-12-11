class_name FarmPlot
extends Area2D
## A patch of soil that grows red flowers.
##
## EMPTY --[E, pay seeds]--> SEEDED -> SPROUT -> GROWING -> BUDDING -> BLOOMING
## BLOOMING --[E]--> harvest flowers, back to EMPTY.
## Grows only during the day (GameConfig.GROWS_AT_NIGHT). The 5 growth
## textures come straight from the original sketch video.

enum Stage { EMPTY, SEEDED, SPROUT, GROWING, BUDDING, BLOOMING }

const STAGE_TEXTURES: Array[Texture2D] = [
	preload("res://assets/sprites/farm/farm_plot_empty.png"),
	preload("res://assets/sprites/farm/farm_plot_stage_0.png"),
	preload("res://assets/sprites/farm/farm_plot_stage_1.png"),
	preload("res://assets/sprites/farm/farm_plot_stage_2.png"),
	preload("res://assets/sprites/farm/farm_plot_stage_3.png"),
	preload("res://assets/sprites/farm/farm_plot_stage_4.png"),
]

## Unique key in the save file. Give every plot a different one!
@export var save_id: String = "farm_plot_1"

@onready var sprite: Sprite2D = $Sprite2D
@onready var grow_bar: ProgressBar = $GrowBar

var stage: Stage = Stage.EMPTY
## Seconds of growth in the current stage.
var progress: float = 0.0


func _ready() -> void:
	add_to_group("interactable")
	add_to_group("saveable")
	_refresh_visual(false)


func _process(delta: float) -> void:
	if not _is_growing():
		return
	if TimeManager.is_night() and not GameConfig.GROWS_AT_NIGHT:
		return
	progress += delta * GameState.get_growth_multiplier()
	if progress >= GameConfig.GROWTH_STAGE_SEC:
		progress = 0.0
		stage = (stage + 1) as Stage
		_refresh_visual(true)
	grow_bar.value = progress / GameConfig.GROWTH_STAGE_SEC


func get_interact_prompt() -> String:
	match stage:
		Stage.EMPTY:
			return "[E] Plant seeds (%d coins)" % GameConfig.SEED_COST
		Stage.BLOOMING:
			return "[E] Harvest %d flowers" % GameState.get_harvest_amount()
		_:
			return "Growing... (%s)" % Stage.keys()[stage].capitalize()


func interact(_player: Node) -> void:
	match stage:
		Stage.EMPTY:
			if GameState.try_spend(GameConfig.SEED_COST):
				stage = Stage.SEEDED
				progress = 0.0
				_refresh_visual(true)
			else:
				Events.show_message.emit("Not enough coins for seeds!")
		Stage.BLOOMING:
			var amount := GameState.get_harvest_amount()
			GameState.add_flowers(amount)
			Events.show_message.emit("Harvested %d flowers! Sell them at the shop." % amount)
			stage = Stage.EMPTY
			progress = 0.0
			_refresh_visual(true)
		_:
			if TimeManager.is_night() and not GameConfig.GROWS_AT_NIGHT:
				Events.show_message.emit("Flowers sleep at night. They grow again in the morning.")


func _is_growing() -> bool:
	return stage != Stage.EMPTY and stage != Stage.BLOOMING


func _refresh_visual(animate: bool) -> void:
	sprite.texture = STAGE_TEXTURES[stage]
	grow_bar.visible = _is_growing()
	grow_bar.value = progress / GameConfig.GROWTH_STAGE_SEC
	if animate:
		Fx.pop(sprite, 0.1)


# --- Save --------------------------------------------------------------------

func save_data() -> Dictionary:
	return {"stage": int(stage), "progress": progress}


func load_data(data: Dictionary) -> void:
	stage = clampi(int(data.get("stage", 0)), 0, Stage.BLOOMING) as Stage
	progress = float(data.get("progress", 0.0))
	_refresh_visual(false)
