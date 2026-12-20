class_name FlowerCatalog
extends RefCounted
## v0.10 [FARM] The flower kinds you can plant. ONE line per kind: this is the place to
## balance them. Flowers stay one counter (GameState.flowers): kinds differ in what a
## seed costs, how long and how thirsty the plant is and how many flowers it gives,
## never in a second currency.
##
##   seed_cost  coins per seed
##   stage_sec  seconds per growth stage (4 stages from seed to bloom)
##   water_sec  growth seconds one watering lasts ("thirst": less = more pours)
##   yield      flowers per harvest, before Bigger Harvest (GameState.roll_flower_harvest())
##   unlock     Seed Catalog level that unlocks it (GameConfig.SEED_CATALOG_UPGRADE; 0 = from the start)
##   twist      the one-line pitch (HUD chip, shop text)
##   night_only grows (and drinks) only at night
##   thorns     hurts whoever tramples or steals it (CropSpot.trample / steal_bloom)
##   color      UI colour of the kind (chip, float texts, petals)
##
## The daisy is the old flower: its numbers stay in GameConfig (SEED_COST, GROWTH_STAGE_SEC,
## WATER_LASTS_SEC, FLOWERS_PER_SPOT) and it keeps the old art (plant_red_*). The other
## kinds are drawn by tools/render_v10_farm.py: plant_<kind>_<stage>_<variant>.png,
## plant_gold_<kind>_<variant>.png and seed_<kind>.png in assets/sprites/farm/hd/.
## A new kind = a row here + its name in ORDER + its art in the tool (KINDS there).

const DEFAULT := &"daisy"
## Unlock and cycle order (the HUD chip walks through the unlocked ones in this order).
const ORDER: Array[StringName] = [&"daisy", &"marigold", &"sunflower", &"thornrose", &"moonbell"]

const KINDS := {
	&"daisy": {"name": "Daisy", "seed_cost": GameConfig.SEED_COST, "stage_sec": GameConfig.GROWTH_STAGE_SEC,
		"water_sec": GameConfig.WATER_LASTS_SEC, "yield": GameConfig.FLOWERS_PER_SPOT, "unlock": 0,
		"twist": "The trusty all-rounder.", "color": Color(1.0, 0.6, 0.65)},
	&"marigold": {"name": "Marigold", "seed_cost": 2, "stage_sec": 3.0, "water_sec": 14.0, "yield": 2, "unlock": 1,
		"twist": "Quick: one watering is enough.", "color": Color(1.0, 0.62, 0.15)},
	&"sunflower": {"name": "Sunflower", "seed_cost": 4, "stage_sec": 8.0, "water_sec": 11.0, "yield": 5, "unlock": 2,
		"twist": "Slow and thirsty, huge harvest.", "color": Color(1.0, 0.85, 0.2)},
	&"thornrose": {"name": "Thornrose", "seed_cost": 3, "stage_sec": 6.0, "water_sec": 12.0, "yield": 4, "unlock": 3,
		"twist": "Thorns hurt tramplers and thieves.", "thorns": true, "color": Color(1.0, 0.35, 0.55)},
	&"moonbell": {"name": "Moonbell", "seed_cost": 3, "stage_sec": 6.0, "water_sec": 30.0, "yield": 4, "unlock": 4,
		"twist": "Grows at night, on one watering.", "night_only": true, "color": Color(0.7, 0.85, 1.0)},
}

const ART_DIR := "res://assets/sprites/farm/hd/"


static func has_kind(id: StringName) -> bool:
	return KINDS.has(id)


## The row of `id` (the daisy's for an unknown id, so old or odd saves still grow something).
static func get_kind(id: StringName) -> Dictionary:
	return KINDS[id] if KINDS.has(id) else KINDS[DEFAULT]


## A saved / asked-for id made safe: unknown or empty = the daisy.
static func clean_id(id: Variant) -> StringName:
	var kind := StringName(str(id)) if id != null else DEFAULT
	return kind if KINDS.has(kind) else DEFAULT


## The English name (it is the translation key: tr() it where it is shown).
static func get_display_name(id: StringName) -> String:
	return str(get_kind(id)["name"])


static func get_seed_cost(id: StringName) -> int:
	return int(get_kind(id)["seed_cost"])


static func get_stage_sec(id: StringName) -> float:
	return float(get_kind(id)["stage_sec"]) * get_pace(id)


static func get_water_sec(id: StringName) -> float:
	return float(get_kind(id)["water_sec"]) * get_pace(id)


## v0.13.1: the table's seconds are for the old 70 s day; this stretches them to today's.
static func get_pace(id: StringName) -> float:
	return GameConfig.FARM_PACE_NIGHT if bool(get_kind(id).get("night_only", false)) else GameConfig.FARM_PACE


static func get_yield(id: StringName) -> int:
	return int(get_kind(id)["yield"])


static func get_unlock_level(id: StringName) -> int:
	return int(get_kind(id)["unlock"])


static func get_twist(id: StringName) -> String:
	return str(get_kind(id)["twist"])


static func is_night_only(id: StringName) -> bool:
	return bool(get_kind(id).get("night_only", false))


static func has_thorns(id: StringName) -> bool:
	return bool(get_kind(id).get("thorns", false))


static func get_color(id: StringName) -> Color:
	return get_kind(id)["color"]


## Seconds from seed to bloom with no upgrades (4 stages).
static func get_grow_sec(id: StringName) -> float:
	return get_stage_sec(id) * 4.0


## Pours one plant needs from seed to bloom when you water it only when it is dry.
static func get_pours_needed(id: StringName) -> int:
	return maxi(1, ceili(get_grow_sec(id) / get_water_sec(id)))


## The seed packet picture of a kind (HUD chip; 96 px, shown smaller).
static func get_icon_path(id: StringName) -> String:
	return "%sseed_%s.png" % [ART_DIR, id if KINDS.has(id) else DEFAULT]


## The plant picture name part for a RED plant of this kind: plant_<this>_<stage>_<variant>.
## (The daisy keeps the old red art.)
static func get_art_name(id: StringName) -> String:
	return "red" if id == DEFAULT or not KINDS.has(id) else String(id)
