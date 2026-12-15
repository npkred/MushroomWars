extends RefCounted
## v0.11 [GEAR] items (see docs/swarm/BRIEF_v11.md "Items"). One dictionary per item:
## {"id": &"stone", "name": "Stone", "desc": "...", "icon": "res://...png", "kind": &"material", "price": 2}
## Every gear piece is an item: the list IS the gear catalog (data/gear/gear_catalog.gd), whose
## entries carry the item keys plus slot / rarity / mods.
const ITEMS: Array[Dictionary] = GearCatalog.PIECES
