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

# --- v0.7 villages ------------------------------------------------------------------
## Build-menu group: &"work" (helper huts), &"home" (villagers live there),
## &"economy" (market...), &"defense" (turrets, walls), &"fun" (target range...).
@export var category: StringName = &"work"
## Which lots take it: &"village" (VillageSite*) or &"defense" (DefenseSite*).
@export var lot_kind: StringName = &"village"
## Village level (Town Hall) needed to build it.
@export var unlock_village_level: int = 1
## Levels 1..max_level. Cost to go from level L to L+1 = level_coin_costs[L-1]
## (+ level_wood_costs[L-1]); arrays have max_level - 1 entries.
@export var max_level: int = 1
@export var level_coin_costs: Array[int] = []
@export var level_wood_costs: Array[int] = []
## HP of the building (wrecked at 0 until dawn); + hp_per_level per level above 1.
@export var max_hp: int = 120
@export var hp_per_level: int = 60
## Villagers who live here (homes), per level. 0 for most buildings.
@export var housing: int = 0
## Optional scene added on top of the site when built (turrets, target range...).
## Its root may implement setup(site: BuildSite) and set_level(level: int).
@export_file("*.tscn") var scene_path: String = ""

# --- v0.7 [V1 VILLAGE] per-level jobs and perks (index = level - 1; a level past
# the end of an array uses its last entry; empty = the default) ---------------------
## Helpers a job hut sends out per level (default 1 when the building has a job).
@export var workers_per_level: Array[int] = []
## Work speed per level (1.0 = normal; farm / chop actions take 1/speed as long).
@export var work_speed_per_level: Array[float] = []
## Gun its fighters carry per level (guards, Armory militia): an id from
## GameConfig.VILLAGER_GUNS, or &"" = melee (spear).
@export var gun_per_level: Array[StringName] = []
## Armory: villagers armed as night militia per level.
@export var militia_per_level: Array[int] = []
## Coins it pays at dawn (with the villagers' tax) per level.
@export var dawn_income_per_level: Array[int] = []


## Value of a per-level array for `level` (1-based); `fallback` when it is empty.
static func at_level(values: Array, level: int, fallback: Variant) -> Variant:
	if values.is_empty():
		return fallback
	return values[clampi(level - 1, 0, values.size() - 1)]
