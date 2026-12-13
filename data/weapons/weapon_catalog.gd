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
## v0.7 (G1): the gun hotbar. Keys 1-6 (actions weapon_1..weapon_6) pick these
## guns (if owned); pressing the key of the gun in your hand again switches back
## to the weapon you had before. Q (switch_weapon) cycles every owned weapon.
const SLOTS: Array[StringName] = [&"pistol", &"shotgun", &"smg", &"rifle", &"rocket", &"minigun"]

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


## v0.7: weapon id on hotbar slot 1..6 (&"" = none).
static func get_slot_weapon(slot: int) -> StringName:
	return SLOTS[slot - 1] if slot >= 1 and slot <= SLOTS.size() else &""


## v0.7: hotbar slot (1..6) of weapon `id`, 0 = not on the hotbar.
static func get_slot_of(id: StringName) -> int:
	return SLOTS.find(id) + 1
