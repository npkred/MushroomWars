class_name GearCatalog
extends RefCounted
## v0.11 [GEAR] Every piece of equipment. A piece is also a bag item (data/items/items_gear.gd
## lists PIECES as its ITEMS), so the keys of an item (id, name, desc, icon, kind, price) are
## here too, plus:
##   slot     &"head" / &"body" / &"hand" / &"charm"   (GameConfig.GEAR_SLOTS)
##   rarity   &"common" / &"rare" / &"epic" / &"legendary"
##   mods     {stat: [add, mult]} while worn (Arcade state "gear_<slot>"; x the upgrade level
##            through GameState.get_gear_mods()). Stats: the Arcade.modify names + &"armor".
##   effect   legendary pieces only: a unique effect the GearDirector runs (EFFECT_TEXT).
##   craft    true = made at CRAFT's workbench, never dropped by enemies.
## Numbers of the effects live in GameConfig (GEAR_*).

const ICON_DIR := "res://assets/sprites/gear/hd/"
const PLAIN_ICON := "res://assets/sprites/gear/hd/unknown_item.png"

const PIECES: Array[Dictionary] = [
	# --- head ---
	{"id": &"gear_straw_hat", "name": "Straw Hat", "slot": &"head", "rarity": &"common", "kind": &"gear", "price": 12,
		"icon": "res://assets/sprites/gear/hd/straw_hat.png", "desc": "Keeps the sun off. Flowers like a calm gardener.",
		"mods": {&"growth": [0.0, 1.08]}},
	{"id": &"gear_acorn_helmet", "name": "Acorn Helmet", "slot": &"head", "rarity": &"common", "kind": &"gear", "price": 12,
		"icon": "res://assets/sprites/gear/hd/acorn_helmet.png", "desc": "Half an acorn. A whole lot of bonk protection.",
		"mods": {&"max_hp": [10.0, 1.0]}},
	{"id": &"gear_miner_lamp", "name": "Miner's Lamp", "slot": &"head", "rarity": &"rare", "kind": &"gear", "price": 35,
		"icon": "res://assets/sprites/gear/hd/miner_lamp.png", "desc": "You see every coin, and every weak spot.",
		"mods": {&"magnet_radius": [40.0, 1.0], &"crit_chance": [0.04, 1.0]}},
	{"id": &"gear_feather_cap", "name": "Feather Cap", "slot": &"head", "rarity": &"rare", "kind": &"gear", "price": 35,
		"icon": "res://assets/sprites/gear/hd/feather_cap.png", "desc": "Light on the head, light on the feet.",
		"mods": {&"move_speed": [0.0, 1.08], &"dodge_cooldown": [0.0, 0.9]}},
	{"id": &"gear_war_bucket", "name": "War Bucket", "slot": &"head", "rarity": &"epic", "kind": &"gear", "price": 90,
		"icon": "res://assets/sprites/gear/hd/war_bucket.png", "desc": "It was a bucket. Now it is a statement.",
		"mods": {&"max_hp": [25.0, 1.0], &"armor": [0.1, 1.0], &"knockback": [0.0, 1.15]}},
	{"id": &"gear_spore_crown", "name": "Sporeking Crown", "slot": &"head", "rarity": &"legendary", "kind": &"gear", "price": 220,
		"icon": "res://assets/sprites/gear/hd/spore_crown.png", "desc": "The old kings of the meadow wore it to every feud.",
		"mods": {&"max_hp": [20.0, 1.0], &"crit_chance": [0.08, 1.0], &"xp_gain": [0.0, 1.15]}, "effect": &"crown_heal"},
	# --- body ---
	{"id": &"gear_patched_vest", "name": "Patched Vest", "slot": &"body", "rarity": &"common", "kind": &"gear", "price": 12,
		"icon": "res://assets/sprites/gear/hd/patched_vest.png", "desc": "More patch than vest by now.",
		"mods": {&"max_hp": [8.0, 1.0]}},
	{"id": &"gear_leaf_cloak", "name": "Leaf Cloak", "slot": &"body", "rarity": &"common", "kind": &"gear", "price": 12,
		"icon": "res://assets/sprites/gear/hd/leaf_cloak.png", "desc": "Rustles nicely when you run.",
		"mods": {&"move_speed": [0.0, 1.05]}},
	{"id": &"gear_shell_armor", "name": "Shell Armor", "slot": &"body", "rarity": &"rare", "kind": &"gear", "price": 35,
		"icon": "res://assets/sprites/gear/hd/shell_armor.png", "desc": "Beetle shells, laced tight. Made at the workbench.",
		"mods": {&"armor": [0.15, 1.0], &"max_hp": [10.0, 1.0]}, "craft": true},
	{"id": &"gear_padded_coat", "name": "Padded Coat", "slot": &"body", "rarity": &"rare", "kind": &"gear", "price": 35,
		"icon": "res://assets/sprites/gear/hd/padded_coat.png", "desc": "Soft enough to roll in all night.",
		"mods": {&"armor": [0.1, 1.0], &"dodge_cooldown": [0.0, 0.88]}},
	{"id": &"gear_beetle_plate", "name": "Beetle Plate", "slot": &"body", "rarity": &"epic", "kind": &"gear", "price": 90,
		"icon": "res://assets/sprites/gear/hd/beetle_plate.png", "desc": "Heavy. Very heavy. Very safe.",
		"mods": {&"armor": [0.22, 1.0], &"max_hp": [20.0, 1.0], &"move_speed": [0.0, 0.96]}},
	{"id": &"gear_bramble_mail", "name": "Bramble Mail", "slot": &"body", "rarity": &"legendary", "kind": &"gear", "price": 220,
		"icon": "res://assets/sprites/gear/hd/bramble_mail.png", "desc": "Hugging you is a mistake they make once.",
		"mods": {&"armor": [0.2, 1.0], &"max_hp": [25.0, 1.0]}, "effect": &"thorns"},
	# --- hand ---
	{"id": &"gear_wood_shield", "name": "Wood Shield", "slot": &"hand", "rarity": &"common", "kind": &"gear", "price": 12,
		"icon": "res://assets/sprites/gear/hd/wood_shield.png", "desc": "A barrel lid with a strap. Made at the workbench.",
		"mods": {&"armor": [0.08, 1.0], &"knockback": [0.0, 1.1]}, "craft": true},
	{"id": &"gear_garden_gloves", "name": "Garden Gloves", "slot": &"hand", "rarity": &"common", "kind": &"gear", "price": 12,
		"icon": "res://assets/sprites/gear/hd/garden_gloves.png", "desc": "Green thumbs, both of them.",
		"mods": {&"growth": [0.0, 1.06], &"golden_chance": [0.02, 1.0]}},
	{"id": &"gear_ore_blade", "name": "Ore Blade", "slot": &"hand", "rarity": &"rare", "kind": &"gear", "price": 35,
		"icon": "res://assets/sprites/gear/hd/ore_blade.png", "desc": "A whetstone edge for whatever you swing. Made at the workbench.",
		"mods": {&"damage": [0.0, 1.12], &"crit_damage": [0.2, 1.0]}, "craft": true},
	{"id": &"gear_quick_grip", "name": "Quick Grip", "slot": &"hand", "rarity": &"rare", "kind": &"gear", "price": 35,
		"icon": "res://assets/sprites/gear/hd/quick_grip.png", "desc": "Sticky tape. Swing, shoot and reload faster.",
		"mods": {&"attack_cooldown": [0.0, 0.9], &"reload": [0.0, 0.88]}},
	{"id": &"gear_bandolier", "name": "Bandolier", "slot": &"hand", "rarity": &"epic", "kind": &"gear", "price": 90,
		"icon": "res://assets/sprites/gear/hd/bandolier.png", "desc": "Pockets. So many pockets.",
		"mods": {&"magazine": [0.0, 1.3], &"reload": [0.0, 0.8], &"damage": [0.0, 1.06]}},
	{"id": &"gear_moonfang", "name": "Moonfang", "slot": &"hand", "rarity": &"legendary", "kind": &"gear", "price": 220,
		"icon": "res://assets/sprites/gear/hd/moonfang.png", "desc": "A tooth of something that only came out at night.",
		"mods": {&"damage": [0.0, 1.12], &"crit_chance": [0.08, 1.0]}, "effect": &"moon"},
	# --- charm ---
	{"id": &"gear_lucky_pebble", "name": "Lucky Pebble", "slot": &"charm", "rarity": &"common", "kind": &"gear", "price": 12,
		"icon": "res://assets/sprites/gear/hd/lucky_pebble.png", "desc": "It has a hole in it. That is how you know.",
		"mods": {&"crit_chance": [0.03, 1.0]}},
	{"id": &"gear_bee_pin", "name": "Bee Pin", "slot": &"charm", "rarity": &"common", "kind": &"gear", "price": 12,
		"icon": "res://assets/sprites/gear/hd/bee_pin.png", "desc": "The bees approve of your flowers.",
		"mods": {&"golden_chance": [0.03, 1.0]}},
	{"id": &"gear_coin_magnet", "name": "Coin Magnet", "slot": &"charm", "rarity": &"rare", "kind": &"gear", "price": 35,
		"icon": "res://assets/sprites/gear/hd/coin_magnet.png", "desc": "Loot comes to you. Crates pay better.",
		"mods": {&"magnet_radius": [70.0, 1.0], &"crate_coins": [0.0, 1.25]}},
	{"id": &"gear_scholar_monocle", "name": "Scholar's Monocle", "slot": &"charm", "rarity": &"rare", "kind": &"gear", "price": 35,
		"icon": "res://assets/sprites/gear/hd/scholar_monocle.png", "desc": "You learn from every bonk you hand out.",
		"mods": {&"xp_gain": [0.0, 1.15], &"score_gain": [0.0, 1.1]}},
	{"id": &"gear_crystal_charm", "name": "Crystal Charm", "slot": &"charm", "rarity": &"epic", "kind": &"gear", "price": 90,
		"icon": "res://assets/sprites/gear/hd/crystal_charm.png", "desc": "It hums when a weak spot is near. Made at the workbench.",
		"mods": {&"crit_chance": [0.07, 1.0], &"crit_damage": [0.3, 1.0], &"magnet_radius": [30.0, 1.0]}, "craft": true},
	{"id": &"gear_lucky_clover", "name": "Lucky Clover", "slot": &"charm", "rarity": &"legendary", "kind": &"gear", "price": 220,
		"icon": "res://assets/sprites/gear/hd/lucky_clover.png", "desc": "Four leaves. The goblin cries when he sees it.",
		"mods": {&"golden_chance": [0.06, 1.0], &"goblin_coins": [0.0, 1.5], &"crit_chance": [0.05, 1.0]}, "effect": &"clover"},
]

## What a legendary effect does (shown in the bag; the numbers are GameConfig's).
const EFFECT_TEXT := {
	&"crown_heal": "Every knock-out heals you.",
	&"thorns": "When you are hit, thorns burst around you.",
	&"moon": "Even more damage at night.",
	&"clover": "Every knock-out pays extra coins.",
}

## Stat -> [caption, shown as percent?, lower is better?]
const STAT_INFO := {
	&"damage": ["Damage", true, false], &"crit_chance": ["Crit chance", true, false],
	&"crit_damage": ["Crit damage", true, false], &"attack_cooldown": ["Attack cooldown", true, true],
	&"move_speed": ["Move speed", true, false], &"max_hp": ["Max health", false, false],
	&"dodge_cooldown": ["Dodge cooldown", true, true], &"knockback": ["Knockback", true, false],
	&"growth": ["Flower growth", true, false], &"golden_chance": ["Golden flower chance", true, false],
	&"magnet_radius": ["Pickup reach", false, false], &"magazine": ["Magazine size", true, false],
	&"reload": ["Reload time", true, true], &"crate_coins": ["Crate coins", true, false],
	&"goblin_coins": ["Goblin coins", true, false], &"xp_gain": ["XP", true, false],
	&"score_gain": ["Score", true, false], &"armor": ["Armor", true, false],
}

static var _by_id: Dictionary = {}


static func _load() -> void:
	if _by_id.is_empty():
		for piece in PIECES:
			_by_id[StringName(piece.id)] = piece


## The piece's dictionary ({} if `id` is not gear).
static func get_piece(id: StringName) -> Dictionary:
	_load()
	return _by_id.get(id, {})


static func is_gear(id: StringName) -> bool:
	_load()
	return _by_id.has(id)


static func slot_of(id: StringName) -> StringName:
	return StringName(get_piece(id).get("slot", &""))


static func rarity_of(id: StringName) -> StringName:
	return StringName(get_piece(id).get("rarity", &"common"))


static func rarity_index(id: StringName) -> int:
	return maxi(0, GameConfig.GEAR_RARITIES.find(rarity_of(id)))


static func rarity_color(rarity: StringName) -> Color:
	return GameConfig.GEAR_RARITY_COLORS.get(rarity, Color.WHITE)


## Ids of one rarity that enemies may drop (not the crafted ones).
static func droppable(rarity: StringName) -> Array[StringName]:
	var out: Array[StringName] = []
	for piece in PIECES:
		if piece.rarity == rarity and not piece.get("craft", false):
			out.append(StringName(piece.id))
	return out


static func by_slot(slot: StringName) -> Array[StringName]:
	var out: Array[StringName] = []
	for piece in PIECES:
		if piece.slot == slot:
			out.append(StringName(piece.id))
	return out


## An item's translated name (the id if nobody listed it). Same as ItemCatalog.get_name(), which
## cannot be called everywhere: a script class also has Resource.get_name() (no arguments).
static func item_name(id: StringName) -> String:
	return TranslationServer.translate(String(ItemCatalog.get_item(id).get("name", String(id))))


## Readable lines for a mods dictionary: "+10 Max health", "+8% Damage", "-10% Reload time".
static func stat_lines(mods: Dictionary) -> PackedStringArray:
	var out := PackedStringArray()
	for stat in mods:
		var info: Array = STAT_INFO.get(stat, [String(stat), true, false])
		var caption := TranslationServer.translate(String(info[0]))
		var add := float(mods[stat][0])
		var mult := float(mods[stat][1])
		if not is_equal_approx(mult, 1.0):
			out.append("%+d%% %s" % [roundi((mult - 1.0) * 100.0), caption])
		if not is_zero_approx(add):
			if info[1]:
				out.append("%+d%% %s" % [roundi(add * 100.0), caption])
			else:
				out.append("%+d %s" % [roundi(add), caption])
	return out


## True if a higher number of this stat is the good direction.
static func is_good(stat: StringName, add: float, mult: float) -> bool:
	var lower: bool = STAT_INFO.get(stat, ["", true, false])[2]
	var up := add > 0.0 or mult > 1.0
	return up != lower
