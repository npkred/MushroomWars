class_name RanchCatalog
extends RefCounted
## v0.11 [RANCH] How the ranch animals look and what they are called. The numbers (cost,
## product, treat, speed) are in GameConfig.RANCH_KINDS; the rules in GameState ("RANCH").
## Art: tools/render_v11_ranch.py (assets/sprites/ranch/hd/).

const ART_DIR := "res://assets/sprites/ranch/hd/"
## kind -> name, plural, the sprite prefix ("" = it lives in a hive), a line for the menu.
const LOOKS := {
	&"bee": {"name": "Bee Hive", "art": "", "icon": "hive", "text": "Makes honey. More when your fields are in bloom."},
	&"ladybug": {"name": "Ladybug", "art": "ladybug", "icon": "ladybug_a", "text": "Lays spotted eggs. Quick and easy to please."},
	&"snail": {"name": "Silk Snail", "art": "snail", "icon": "snail_a", "text": "Spins snail silk. Slow, calm, loves fiber."},
	&"beetle": {"name": "Dairy Beetle", "art": "beetle", "icon": "beetle_a", "text": "Gives beetle milk, the best seller. Loves berries."},
}
## What the treat is called in a sentence.
const TREAT_NAMES := {&"flowers": "flowers", &"herb": "herbs", &"fiber": "fiber", &"berry": "berries"}

static var _cache: Dictionary = {}


static func texture(file: String) -> Texture2D:
	if not _cache.has(file):
		_cache[file] = load(ART_DIR + file + ".png")
	return _cache[file]


## Engine quits with "ObjectDB instances leaked" if static caches keep resources: RanchArea drops it.
static func drop_cache() -> void:
	_cache.clear()


static func kind_name(kind: StringName) -> String:
	return TranslationServer.translate(String(LOOKS.get(kind, {}).get("name", String(kind))))


static func icon(kind: StringName) -> Texture2D:
	return texture(String(LOOKS.get(kind, {}).get("icon", "hive")))


static func product_icon(item: StringName) -> Texture2D:
	return texture("item_" + String(item))


## An item's translated name. (Not ItemCatalog.get_name(): called on the class, that name
## resolves to Resource.get_name() of the script and fails.)
static func item_name(id: StringName) -> String:
	return TranslationServer.translate(String(ItemCatalog.get_item(id).get("name", String(id))))


static func treat_name(kind: StringName) -> String:
	var treat: StringName = GameConfig.RANCH_KINDS.get(kind, {}).get("treat", &"flowers")
	return TranslationServer.translate(String(TREAT_NAMES.get(treat, String(treat))))


## A word and a colour for a mood 0..100.
static func mood_word(mood: int) -> String:
	if mood >= GameConfig.RANCH_MOOD_PRIME:
		return "OVERJOYED"
	if mood >= GameConfig.RANCH_MOOD_HAPPY:
		return "HAPPY"
	if mood >= GameConfig.RANCH_MOOD_SAD:
		return "FINE"
	return "SAD"


static func mood_color(mood: int) -> Color:
	if mood >= GameConfig.RANCH_MOOD_PRIME:
		return Color(1.0, 0.82, 0.3)
	if mood >= GameConfig.RANCH_MOOD_HAPPY:
		return Color(0.55, 1.0, 0.45)
	if mood >= GameConfig.RANCH_MOOD_SAD:
		return Color(0.95, 0.9, 0.75)
	return Color(1.0, 0.45, 0.38)
