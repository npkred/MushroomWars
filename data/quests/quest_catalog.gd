class_name QuestCatalog
extends RefCounted
## v0.10 TOWN: what the town offers. Quest templates (the quest board), trinkets (quest
## rewards with a small run-long bonus) and the tinkerer's wares. Numbers that are not
## per-row live in GameConfig ("THE TOWN"); the rules live in TownDirector.
##
## Quest template fields:
##   id        unique name (saved with the quest)
##   kind      what gameplay reports through Events.progress_made(kind, amount);
##             a delivery names the goods instead: "flowers" / "wood"
##   deliver   true = you bring the goods to the board (they are taken) instead of counting
##   text      shown on the board and in the tracker; %d = the target
##   who       the townsperson asking (flavour)
##   base, per_day, max   target = min(max, round(base + per_day * (day - 1)))
##   reward, reward_per_day   coins = reward + reward_per_day * (day - 1)
##   per_unit  deliveries: + this many coins per unit (flowers: x the normal flower price)
##   night     true = a night job (the board shows a moon)
##   from_day  first day it can be offered (default 1)
##   needs     optional: "minions" = the neighbor has helpers
##
## Kinds from other v0.10 streams (DAY: fish, forage; ARMS: trap; RAID: defend_field,
## wreck_blue) count 1 per event. If one of those features is cut, delete its row here.

const QUESTS := [
	# --- by day ---
	{"id": "harvest", "kind": "harvest", "text": "Harvest %d flowers", "who": "Granny Morel",
		"base": 20, "per_day": 6, "max": 140, "reward": 26, "reward_per_day": 7},
	{"id": "sell", "kind": "sell", "text": "Earn %d coins selling flowers", "who": "The mayor",
		"base": 70, "per_day": 28, "max": 700, "reward": 26, "reward_per_day": 7},
	{"id": "plant", "kind": "plant", "text": "Plant %d seeds", "who": "Old Truffle",
		"base": 16, "per_day": 4, "max": 72, "reward": 22, "reward_per_day": 6},
	{"id": "wood", "kind": "wood", "text": "Chop %d wood", "who": "The carpenter",
		"base": 12, "per_day": 3, "max": 48, "reward": 26, "reward_per_day": 6, "from_day": 2},
	{"id": "golden", "kind": "golden", "text": "Harvest %d golden flowers", "who": "The jeweller",
		"base": 1, "per_day": 0.34, "max": 4, "reward": 30, "reward_per_day": 7, "from_day": 2},
	{"id": "fish", "kind": "fish", "text": "Catch %d fish", "who": "The cook",
		"base": 3, "per_day": 0.5, "max": 9, "reward": 28, "reward_per_day": 7},
	{"id": "forage", "kind": "forage", "text": "Forage %d times", "who": "The herbalist",
		"base": 3, "per_day": 0.5, "max": 9, "reward": 26, "reward_per_day": 6},
	# --- deliveries (handed in at the board) ---
	{"id": "bring_flowers", "kind": "flowers", "deliver": true, "text": "Bring %d flowers", "who": "The florist",
		"base": 10, "per_day": 5, "max": 90, "reward": 12, "reward_per_day": 3, "per_unit": 1.2},
	{"id": "bring_wood", "kind": "wood", "deliver": true, "text": "Bring %d wood", "who": "The carpenter",
		"base": 8, "per_day": 2, "max": 30, "reward": 14, "reward_per_day": 4, "per_unit": 4.0, "from_day": 2},
	# --- by night ---
	{"id": "neighbor_ko", "kind": "neighbor_ko", "text": "Knock out the neighbor %d times", "who": "The innkeeper",
		"base": 1, "per_day": 0.34, "max": 4, "reward": 30, "reward_per_day": 8, "night": true},
	{"id": "raider_ko", "kind": "raider_ko", "text": "Knock out %d raiders", "who": "The night watch",
		"base": 5, "per_day": 2, "max": 36, "reward": 28, "reward_per_day": 8, "night": true},
	{"id": "minion_ko", "kind": "minion_ko", "text": "Knock out %d minions", "who": "The night watch",
		"base": 3, "per_day": 0.5, "max": 10, "reward": 28, "reward_per_day": 7, "night": true, "needs": "minions"},
	{"id": "raid_damage", "kind": "raid_damage", "text": "Deal %d damage to his house", "who": "The mayor",
		"base": 100, "per_day": 35, "max": 700, "reward": 28, "reward_per_day": 8, "night": true},
	{"id": "wave", "kind": "wave", "text": "Clear %d raid waves", "who": "The night watch",
		"base": 2, "per_day": 0.5, "max": 8, "reward": 30, "reward_per_day": 8, "night": true},
	{"id": "steal", "kind": "steal", "text": "Steal %d flowers from his field", "who": "A shady mushroom",
		"base": 4, "per_day": 1, "max": 18, "reward": 28, "reward_per_day": 7, "night": true},
	{"id": "defend_field", "kind": "defend_field", "text": "Stop %d flower thieves", "who": "Old Truffle",
		"base": 2, "per_day": 0.5, "max": 8, "reward": 30, "reward_per_day": 8, "night": true, "from_day": 2},
	{"id": "trap", "kind": "trap", "text": "Catch %d enemies in traps", "who": "The tinkerer",
		"base": 2, "per_day": 0.5, "max": 8, "reward": 30, "reward_per_day": 8, "night": true, "from_day": 3},
	{"id": "wreck_blue", "kind": "wreck_blue", "text": "Wreck %d of his buildings", "who": "The mayor",
		"base": 1, "per_day": 0.25, "max": 3, "reward": 36, "reward_per_day": 9, "night": true, "from_day": 3},
]

## Trinkets: quest rewards you keep for the whole run. mods = Arcade stat mods
## {stat: [add, mult]} (TownDirector stacks them as one Arcade state, "town_trinkets").
const TRINKETS := {
	"lucky_clover": {"name": "Lucky Clover", "text": "+3% critical hit chance",
		"mods": {&"crit_chance": [0.03, 1.0]}, "color": Color(0.45, 0.85, 0.35)},
	"snail_shell": {"name": "Snail Shell Charm", "text": "+12 max health",
		"mods": {&"max_hp": [12.0, 1.0]}, "color": Color(0.9, 0.62, 0.42)},
	"swift_feather": {"name": "Swift Feather", "text": "You walk 4% faster",
		"mods": {&"move_speed": [0.0, 1.04]}, "color": Color(0.55, 0.8, 1.0)},
	"dew_drop": {"name": "Morning Dew Drop", "text": "Flowers grow 8% faster",
		"mods": {&"growth": [0.0, 1.08]}, "color": Color(0.4, 0.75, 0.95)},
	"golden_bee": {"name": "Golden Bee", "text": "+3% golden flower chance",
		"mods": {&"golden_chance": [0.03, 1.0]}, "color": Color(1.0, 0.8, 0.25)},
	"whetstone": {"name": "Old Whetstone", "text": "+6% damage",
		"mods": {&"damage": [0.0, 1.06]}, "color": Color(0.75, 0.75, 0.8)},
	"magnet_stone": {"name": "Magnet Stone", "text": "Coins fly to you from further away",
		"mods": {&"magnet_radius": [30.0, 1.0]}, "color": Color(0.9, 0.35, 0.4)},
	"merchant_scale": {"name": "Merchant's Scale", "text": "Quests pay 20% more",
		"mods": {&"quest_reward": [0.0, 1.2]}, "color": Color(0.8, 0.6, 1.0)},
}

## The tinkerer's wares (prices: GameConfig.TINKER_PRICES, effects: TownDirector).
const WARES := [
	{"id": &"repair_kit", "name": "Repair Kit", "icon": "res://assets/sprites/ui/hd/up_walls.png",
		"text": "Kept until your Town Hall drops below half: then it patches it up.", "when": "WHEN NEEDED"},
	{"id": &"guard", "name": "Hired Guard", "icon": "res://assets/sprites/tools/hd/spear.png",
		"text": "A tough mercenary guards your Town Hall tonight.", "when": "TONIGHT"},
	{"id": &"fertilizer", "name": "Sack of Fertilizer", "icon": "res://assets/sprites/ui/hd/up_fertilizer.png",
		"text": "All your flowers grow much faster until dusk.", "when": "TODAY"},
	{"id": &"stew", "name": "Spicy Spore Stew", "icon": "res://assets/sprites/ui/hd/up_muscles.png",
		"text": "You hit harder for the whole night.", "when": "TONIGHT"},
]


static func get_template(id: String) -> Dictionary:
	for q: Dictionary in QUESTS:
		if q.id == id:
			return q
	return {}


static func get_ware(id: StringName) -> Dictionary:
	for w: Dictionary in WARES:
		if w.id == id:
			return w
	return {}


static func get_trinket(id: String) -> Dictionary:
	return TRINKETS.get(id, {})


## Templates that can be offered on `day` (`skip` = template ids already taken).
static func eligible(day: int, has_minions: bool, skip: Array = []) -> Array:
	var out: Array = []
	for q: Dictionary in QUESTS:
		if q.id in skip or int(q.get("from_day", 1)) > day:
			continue
		if q.get("needs", "") == "minions" and not has_minions:
			continue
		out.append(q)
	return out


## A quest (what TownDirector stores and saves: JSON-safe) made from a template for `day`.
## reward_kind: "coins", "wood" or a trinket id (then the target is harder).
static func make_quest(template: Dictionary, day: int, reward_kind: String, flower_price: int) -> Dictionary:
	var target := float(template.base) + float(template.per_day) * (day - 1)
	var is_trinket := reward_kind != "coins" and reward_kind != "wood"
	if is_trinket:
		target *= GameConfig.QUEST_TRINKET_TARGET_MULT
	var goal := mini(int(template.get("max", 999)) * (2 if is_trinket else 1), maxi(1, roundi(target)))
	var coins := int(template.reward) + int(template.reward_per_day) * (day - 1)
	if template.get("deliver", false):
		var unit := float(template.get("per_unit", 0.0))
		coins += roundi(goal * unit * (flower_price if template.kind == "flowers" else 1))
	var reward := {}
	if is_trinket:
		reward = {"trinket": reward_kind}
	elif reward_kind == "wood":
		reward = {"wood": maxi(3, roundi(coins * GameConfig.QUEST_WOOD_PER_COIN))}
	else:
		reward = {"coins": coins}
	return {
		"id": String(template.id), "kind": String(template.kind),
		"deliver": bool(template.get("deliver", false)),
		"template": String(template.text), "who": String(template.get("who", "")),
		"target": goal, "count": 0, "night": bool(template.get("night", false)),
		"reward": reward, "day": day,
	}


## The quest's line in the current language ("Harvest 26 flowers").
static func display_text(quest: Dictionary) -> String:
	var t := String(TranslationServer.translate(String(quest.get("template", ""))))
	return t % int(quest.get("target", 0)) if t.contains("%d") else t


## "Granny Morel" in the current language ("" = nobody named).
static func who_text(quest: Dictionary) -> String:
	var who := String(quest.get("who", ""))
	return String(TranslationServer.translate(who)) if who != "" else ""


## What the quest pays, with perks counted: {"kind": "coins" / "wood" / "trinket",
## "amount": n, "id": trinket id}.
static func reward_info(quest: Dictionary, scale: Callable) -> Dictionary:
	var reward: Dictionary = quest.get("reward", {})
	if reward.has("trinket"):
		return {"kind": "trinket", "amount": 1, "id": String(reward.trinket)}
	if reward.has("wood"):
		return {"kind": "wood", "amount": int(scale.call(int(reward.wood))), "id": ""}
	return {"kind": "coins", "amount": int(scale.call(int(reward.get("coins", 0)))), "id": ""}


## One Arcade state dictionary for all the trinkets in `ids`.
static func trinket_mods(ids: Array) -> Dictionary:
	var mods := {}
	for id in ids:
		var t := get_trinket(String(id))
		for stat: StringName in t.get("mods", {}):
			var m: Array = mods.get(stat, [0.0, 1.0])
			var add: Array = t.mods[stat]
			mods[stat] = [float(m[0]) + float(add[0]), float(m[1]) * float(add[1])]
	return mods
