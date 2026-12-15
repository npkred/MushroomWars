class_name UpgradeCatalog
extends RefCounted
## The list of every upgrade in the game, in shop order.
## Add new upgrade .tres paths to PATHS or they will not appear in the shop.
##
## NOTE: these are loaded lazily with load(), NOT preload(). Preloading
## UpgradeData resources inside a const here makes Godot load them while
## upgrade_data.gd is still compiling, and they come back as plain Resources.

const PATHS: Array[String] = [
	# House
	"res://data/upgrades/house_walls.tres",
	"res://data/upgrades/house_thorns.tres",
	# Farm
	"res://data/upgrades/farm_fertilizer.tres",
	"res://data/upgrades/farm_bigger_harvest.tres",
	"res://data/upgrades/farm_flower_quality.tres",
	"res://data/upgrades/farm_more_fields.tres",
	"res://data/upgrades/farm_watering_can.tres",
	# Player
	"res://data/upgrades/player_strength.tres",
	"res://data/upgrades/player_boots.tres",
	# v0.10 [FARM] (flower kinds, can, well...): add below
	"res://data/upgrades/farm_seed_catalog.tres",
	#
	# v0.10 [DAY] (rod, basket...): add below
	"res://data/upgrades/day_fishing_rod.tres",
	"res://data/upgrades/day_basket.tres",
	#
	# v0.10 [ARMS] (quiver...): add below
	"res://data/upgrades/arms_guard_snail.tres",
	#
	# v0.10 [HOME]: add below
	# v0.11 [SEASON]: add below
	#
	# v0.11 [SKILL]: add below
	#
	# v0.11 [CRAFT]: add below
	#
	# v0.11 [WILD]: add below
	"res://data/upgrades/wild_pickaxe.tres",
	#
	# v0.11 [GEAR]: add below
	#
	# v0.11 [FOLK]: add below
	#
	# v0.11 [RANCH]: add below
	"res://data/upgrades/ranch_pen.tres",
	"res://data/upgrades/ranch_fence.tres",
	"res://data/upgrades/ranch_feeder.tres",
	"res://data/upgrades/ranch_breeds.tres",
	#
]

static var _cache: Array[UpgradeData] = []


static func all() -> Array[UpgradeData]:
	if _cache.is_empty():
		for path in PATHS:
			var data := load(path) as UpgradeData
			if data == null:
				push_error("Upgrade failed to load: %s" % path)
				continue
			_cache.append(data)
	return _cache


static func get_by_id(id: StringName) -> UpgradeData:
	for data in all():
		if data.id == id:
			return data
	return null


static func get_by_category(category: UpgradeData.Category) -> Array[UpgradeData]:
	var result: Array[UpgradeData] = []
	for data in all():
		if data.category == category:
			result.append(data)
	return result
