class_name WeaponCatalog
extends RefCounted
## Every weapon in the game, in shop order. Lazy-loaded with load() for the
## same reason as UpgradeCatalog (docs/decisions/0003).

const PATHS: Array[String] = [
	"res://data/weapons/fists.tres",
	"res://data/weapons/sword.tres",
	"res://data/weapons/bow.tres",
	"res://data/weapons/pistol.tres",
	"res://data/weapons/shotgun.tres",
	"res://data/weapons/smg.tres",
	"res://data/weapons/rifle.tres",
	"res://data/weapons/rocket.tres",
	"res://data/weapons/minigun.tres",
]
const STARTING_WEAPON := &"fists"

static var _cache: Array[WeaponData] = []


static func all() -> Array[WeaponData]:
	if _cache.is_empty():
		for path in PATHS:
			var data := load(path) as WeaponData
			if data == null:
				push_error("Weapon failed to load: %s" % path)
				continue
			_cache.append(data)
	return _cache


static func get_by_id(id: StringName) -> WeaponData:
	for data in all():
		if data.id == id:
			return data
	return null
