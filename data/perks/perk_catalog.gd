class_name PerkCatalog
extends RefCounted
## Level-up perks (v0.6). On every level-up the Arcade offers a few of these as
## cards; the one you pick stays for the rest of the run (saved).
##
## Fields:
##   id        StringName, never rename (save key)
##   name      card title
##   text      card description
##   rarity    &"common", &"rare", &"epic", &"legendary"
##   max       how many times it can be picked (stacks)
##   mods      {stat: [add, mult]} applied per stack through Arcade.modify()
##             (stats: see Arcade.STATS). Perks with special effects can have
##             empty mods and be checked with Arcade.perk_count(id).
##
## Stream B1 owns this file and fills it out; these are examples.

const PERKS: Array[Dictionary] = [
	{"id": &"thicc_stem", "name": "Thicc Stem", "text": "+25 max HP", "rarity": &"common", "max": 5,
		"mods": {&"max_hp": [25.0, 1.0]}},
	{"id": &"angry_spores", "name": "Angry Spores", "text": "+15% damage", "rarity": &"common", "max": 5,
		"mods": {&"damage": [0.0, 1.15]}},
	{"id": &"zoomies", "name": "Zoomies", "text": "+12% move speed", "rarity": &"common", "max": 3,
		"mods": {&"move_speed": [0.0, 1.12]}},
]


static func get_perk(id: StringName) -> Dictionary:
	for perk in PERKS:
		if perk.id == id:
			return perk
	return {}


static func all() -> Array[Dictionary]:
	return PERKS
