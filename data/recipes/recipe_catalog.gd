class_name RecipeCatalog
extends RefCounted
## v0.12 CRAFT: every recipe of the craft yard. ONE dictionary per recipe: this is the place
## to balance them. Fields:
##   id       unique name
##   station  &"bench" (workbench) or &"pot" (cooking pot)
##   tier     station tier it needs (1..GameConfig.CRAFT_MAX_TIER)
##   needs    {bag item id: count} (ids of any stream: stone, ore, honey...)
##   wood / coins / flowers   the old counters, when the recipe wants them
##   makes    {bag item id: count} it puts in the bag
##   upgrade  instead of `makes`: raises that station to `tier + 1`
##   special  &"arrows": fills the quiver instead of making an item
##   name / desc / icon   only when there is no single item to take them from
## The rules (can I make it, pay, give) live in scenes/craft/craft_director.gd.

const BENCH := &"bench"
const POT := &"pot"
const STATION_NAMES := {BENCH: "Workbench", POT: "Cooking Pot"}

const RECIPES: Array[Dictionary] = [
	# --- Cooking pot ---
	{"id": &"meal_skewer", "station": POT, "tier": 1, "needs": {&"fish": 1}, "wood": 1, "makes": {&"meal_skewer": 1}},
	{"id": &"meal_salad", "station": POT, "tier": 1, "needs": {&"berry": 2, &"herb": 1}, "makes": {&"meal_salad": 1}},
	{"id": &"meal_stew", "station": POT, "tier": 1, "needs": {&"fish": 2, &"herb": 1}, "makes": {&"meal_stew": 1}},
	{"id": &"bandage", "station": POT, "tier": 1, "needs": {&"herb": 2}, "makes": {&"bandage": 1}},
	{"id": &"fertilizer", "station": POT, "tier": 1, "needs": {&"fish": 1, &"herb": 1}, "flowers": 1, "makes": {&"fertilizer": 1}},
	{"id": &"pot_tier_2", "station": POT, "tier": 1, "upgrade": POT, "needs": {&"stone": 4}, "wood": 8, "coins": 25,
		"name": "Bigger Pot", "desc": "A wider pot on a stone ring: pies, tea and cake.",
		"icon": "res://assets/sprites/craft/icons/upgrade_pot.png"},
	{"id": &"meal_pie", "station": POT, "tier": 2, "needs": {&"berry": 3}, "flowers": 4, "makes": {&"meal_pie": 1}},
	{"id": &"meal_tea", "station": POT, "tier": 2, "needs": {&"herb": 2, &"honey": 1}, "makes": {&"meal_tea": 1}},
	{"id": &"meal_cake", "station": POT, "tier": 2, "needs": {&"honey": 2, &"ladybug_egg": 1}, "flowers": 3, "makes": {&"meal_cake": 1}},
	{"id": &"pot_tier_3", "station": POT, "tier": 2, "upgrade": POT, "needs": {&"ore": 4, &"stone": 6}, "coins": 60,
		"name": "Feast Kitchen", "desc": "An iron pot big enough for the Harvest Feast.",
		"icon": "res://assets/sprites/craft/icons/upgrade_pot.png"},
	{"id": &"meal_feast", "station": POT, "tier": 3,
		"needs": {&"fish": 2, &"berry": 2, &"beetle_milk": 1, &"ladybug_egg": 1}, "makes": {&"meal_feast": 1}},
	# --- Workbench ---
	{"id": &"arrows", "station": BENCH, "tier": 1, "special": &"arrows", "needs": {&"stone": 1}, "wood": 2,
		"name": "Arrow Bundle", "desc": "Stone tips by the bundle: fills your quiver to the top.",
		"icon": "res://assets/sprites/craft/icons/arrows.png"},
	{"id": &"scarecrow_kit", "station": BENCH, "tier": 1, "needs": {&"fiber": 2}, "wood": 5, "flowers": 2, "makes": {&"scarecrow_kit": 1}},
	{"id": &"seed_pouch", "station": BENCH, "tier": 1, "flowers": 5, "makes": {&"seed_pouch": 1},
		"name": "Seed Press", "desc": "Press flowers into a pouch of seeds."},
	{"id": &"build_kit", "station": BENCH, "tier": 1, "needs": {&"stone": 3}, "wood": 3, "makes": {&"build_kit": 1}},
	{"id": &"gear_wood_shield", "station": BENCH, "tier": 1, "needs": {&"fiber": 4}, "wood": 12, "makes": {&"gear_wood_shield": 1}},
	{"id": &"bench_tier_2", "station": BENCH, "tier": 1, "upgrade": BENCH, "needs": {&"stone": 6}, "wood": 10, "coins": 30,
		"name": "Tool Rack", "desc": "Proper tools on the bench: bombs, blades and armor.",
		"icon": "res://assets/sprites/craft/icons/upgrade_bench.png"},
	{"id": &"bomb", "station": BENCH, "tier": 2, "needs": {&"stone": 2, &"ore": 1, &"fiber": 1}, "makes": {&"bomb": 1}},
	{"id": &"gear_ore_blade", "station": BENCH, "tier": 2, "needs": {&"ore": 5, &"stone": 2}, "wood": 4, "makes": {&"gear_ore_blade": 1}},
	{"id": &"gear_shell_armor", "station": BENCH, "tier": 2,
		"needs": {&"bug_shell": 6, &"snail_silk": 2, &"fiber": 3}, "makes": {&"gear_shell_armor": 1}},
	{"id": &"bench_tier_3", "station": BENCH, "tier": 2, "upgrade": BENCH, "needs": {&"ore": 6, &"crystal": 1}, "wood": 12, "coins": 70,
		"name": "Master Bench", "desc": "A jeweller's vice and a steady lamp: crystal work.",
		"icon": "res://assets/sprites/craft/icons/upgrade_bench.png"},
	{"id": &"gear_crystal_charm", "station": BENCH, "tier": 3,
		"needs": {&"crystal": 2, &"ore": 2, &"honey": 1}, "makes": {&"gear_crystal_charm": 1}},
	{"id": &"bomb_crate", "station": BENCH, "tier": 3, "needs": {&"ore": 2, &"stone": 4, &"fiber": 2}, "wood": 2, "makes": {&"bomb": 3},
		"name": "Crate of Bombs", "desc": "Three bombs for less ore."},
]

const PLAIN_ICON := "res://assets/sprites/craft/icons/unknown.png"

static var _by_id: Dictionary = {}


static func get_recipe(id: StringName) -> Dictionary:
	if _by_id.is_empty():
		for r in RECIPES:
			_by_id[r.id] = r
	return _by_id.get(id, {})


static func for_station(station: StringName) -> Array[Dictionary]:
	var list: Array[Dictionary] = []
	for r in RECIPES:
		if r.station == station:
			list.append(r)
	return list


## The one item a recipe makes (&"" for upgrades and specials).
static func main_item(recipe: Dictionary) -> StringName:
	var makes: Dictionary = recipe.get("makes", {})
	return StringName(makes.keys()[0]) if makes.size() > 0 else &""


## Display name: the recipe's own, else its item's (the id if the item catalog does not know it).
static func display_name(recipe: Dictionary) -> String:
	if recipe.has("name"):
		return TranslationServer.translate(String(recipe.name))
	return item_name(main_item(recipe))


## An item's translated name; the id itself if the item catalog does not know it.
## (Not ItemCatalog.get_name(): called on the class, that name resolves to Object.get_name().)
static func item_name(id: StringName) -> String:
	return TranslationServer.translate(String(ItemCatalog.get_item(id).get("name", String(id))))


static func description(recipe: Dictionary) -> String:
	if recipe.has("desc"):
		return TranslationServer.translate(String(recipe.desc))
	return TranslationServer.translate(String(ItemCatalog.get_item(main_item(recipe)).get("desc", "")))


## An item's icon; the plain one if the catalog does not know the id or the file is missing.
static func item_icon(id: StringName) -> Texture2D:
	var path := String(ItemCatalog.get_item(id).get("icon", ""))
	if path != "" and ResourceLoader.exists(path):
		return load(path)
	return load(PLAIN_ICON)


static func icon(recipe: Dictionary) -> Texture2D:
	var path := String(recipe.get("icon", ""))
	if path != "" and ResourceLoader.exists(path):
		return load(path)
	return item_icon(main_item(recipe))
