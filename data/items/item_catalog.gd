class_name ItemCatalog
extends RefCounted
## v0.11 [CORE] Every item the bag (GameState.add_item / take_item) can hold. Each stream
## lists its own items in data/items/items_<stream>.gd; nobody else edits that file.
## Kinds: &"material", &"food", &"gear", &"gift", &"product", &"tool". "price" = coins when sold.

const SOURCES := [
	"res://data/items/items_craft.gd", "res://data/items/items_wild.gd", "res://data/items/items_gear.gd",
	"res://data/items/items_folk.gd", "res://data/items/items_ranch.gd",
]

static var _items: Dictionary = {}


static func _load() -> void:
	if not _items.is_empty():
		return
	for path in SOURCES:
		var script := load(path) as Script
		if script == null:
			continue
		for item in script.get_script_constant_map().get("ITEMS", []):
			_items[StringName(item.get("id", &""))] = item


## The item's dictionary ({} if unknown).
static func get_item(id: StringName) -> Dictionary:
	_load()
	return _items.get(id, {})


static func has_item(id: StringName) -> bool:
	_load()
	return _items.has(id)


static func all() -> Array:
	_load()
	return _items.values()


## Translated display name (the id if unknown).
static func get_name(id: StringName) -> String:
	var item := get_item(id)
	return TranslationServer.translate(String(item.get("name", String(id))))
