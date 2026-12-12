class_name BuildingData
extends Resource
## Definition of one village building (built on a BuildSite in your village).
## Each building is a .tres file in data/buildings/ and MUST also be listed in
## building_catalog.gd. Most buildings come with a mushroom helper (job).
##
## How to add a building: see docs/HOW_TO.md ("Add a village building").

## Unique id used in code and in save files. Never rename after release!
@export var id: StringName
@export var display_name: String = ""
@export_multiline var description: String = ""
@export var coin_cost: int = 20
@export var wood_cost: int = 5
## The helper that moves in (NONE = no helper, e.g. the market stall).
@export var job: GameConfig.HelperJob = GameConfig.HelperJob.NONE
## How many you may build (0 = no limit).
@export var max_count: int = 0
## Drawn at 2x like the other placeholder art (Sprite2D scale 0.5), anchored bottom-centre.
@export var texture: Texture2D
## Solid base, in world pixels (width, height), centred on the anchor.
@export var footprint: Vector2 = Vector2(70, 24)
