class_name BuildingCatalog
extends RefCounted
## Every village building, in build-menu order. Lazy-loaded with load() for the
## same reason as UpgradeCatalog (docs/decisions/0003).

const PATHS: Array[String] = [
	"res://data/buildings/woodcutter_hut.tres",
	"res://data/buildings/farmhand_hut.tres",
	"res://data/buildings/guard_hut.tres",
	"res://data/buildings/mushroom_home.tres",
	"res://data/buildings/armory.tres",
	"res://data/buildings/market_stall.tres",
	"res://data/buildings/target_range.tres",
	# v0.7 [V2 DEFENSES] (defense lots only)
	"res://data/buildings/spore_turret.tres",
	"res://data/buildings/barricade.tres",
	"res://data/buildings/mortar.tres",
	"res://data/buildings/tesla_shroom.tres",
	# v0.10 [FARM] (sprinkler...): add below
	"res://data/buildings/sprinkler.tres",
	#
	# v0.10 [ARMS] (lot-built defenses, if any): add below
	#
	# v0.10 [TOWN]: add below
	# v0.11 [SEASON]: add below
	#
	# v0.11 [SKILL]: add below
	#
	# v0.11 [CRAFT]: add below
	#
	# v0.11 [WILD]: add below
	#
	# v0.11 [GEAR]: add below
	#
	# v0.11 [FOLK]: add below
	#
	# v0.11 [RANCH]: add below
	#
]

static var _cache: Array[BuildingData] = []


static func all() -> Array[BuildingData]:
	if _cache.is_empty():
		for path in PATHS:
			var data := load(path) as BuildingData
			if data == null:
				push_error("Building failed to load: %s" % path)
				continue
			_cache.append(data)
	return _cache


static func get_by_id(id: StringName) -> BuildingData:
	for data in all():
		if data.id == id:
			return data
	return null
