class_name UpgradeData
extends Resource
## Definition of one shop upgrade. Each upgrade is a .tres file in
## data/upgrades/ and MUST also be listed in upgrade_catalog.gd.
##
## How to add a new upgrade: see docs/HOW_TO.md ("Add an upgrade").

enum Category { HOUSE, FARM, PLAYER }

## Unique id used in code and in save files. Never rename after release!
@export var id: StringName
@export var display_name: String = ""
@export_multiline var description: String = ""
@export var category: Category = Category.HOUSE
@export var max_level: int = 5
@export var base_cost: int = 10
## Each level costs base_cost * cost_multiplier ^ current_level.
@export var cost_multiplier: float = 1.6
## Bonus added per level (meaning depends on the upgrade, see description).
@export var value_per_level: float = 1.0
@export var icon: Texture2D


func get_cost(current_level: int) -> int:
	return int(round(base_cost * pow(cost_multiplier, current_level)))


func get_value(level: int) -> float:
	return value_per_level * level
