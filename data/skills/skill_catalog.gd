class_name SkillCatalog
extends RefCounted
## v0.12 SKILL: the eight skills and their techniques (data only; the rules are in
## scenes/skills/skills_director.gd, the numbers in GameConfig "SKILL").
##
## A skill has levels 1..GameConfig.SKILL_MAX_LEVEL and earns xp from what you do
## (GameConfig.SKILL_XP_SOURCES). Every level gives the fixed bonus in "bonus"
## (GameState.get_skill_level_mods() / SkillEffects), and levels 3, 6 and 10 let you
## pick ONE of two techniques (kept for the run).
##
## Skill fields:   id, name, desc (what it is), earn (what gives xp), bonus (text with one
##                 %s = the amount at your level), color
## Technique fields: id (never rename: saved), skill, level, name, text (what it does, with
##                 the real numbers), mods ({stat: [add, mult]}, Arcade's format) and / or
##                 special = true (SkillEffects does it; the numbers are in GameConfig)

const SKILLS: Array[Dictionary] = [
	{"id": &"farming", "name": "Farming", "color": Color(0.5, 0.9, 0.35),
		"desc": "Planting, watering and picking flowers with your own hands.",
		"earn": "Plant, water and harvest yourself. Golden flowers count extra.",
		"bonus": "Flowers grow %s faster."},
	{"id": &"combat", "name": "Combat", "color": Color(1.0, 0.42, 0.36),
		"desc": "Fighting the neighbor, his raiders and whatever crawls out at night.",
		"earn": "Land hits, knock enemies out, dodge attacks, clear raid waves.",
		"bonus": "Your weapons deal %s more damage."},
	{"id": &"woodcraft", "name": "Woodcraft", "color": Color(0.85, 0.62, 0.36),
		"desc": "Felling trees and turning wood into a village.",
		"earn": "Chop trees, build and upgrade buildings, craft at the workbench.",
		"bonus": "%s chance of +1 wood from a tree you fell."},
	{"id": &"fishing", "name": "Fishing", "color": Color(0.4, 0.75, 1.0),
		"desc": "Patience, a steady hand and a pond full of fish.",
		"earn": "Catch fish at the pond. BIG catches count extra.",
		"bonus": "The catch zone is %s wider and fish bite that much sooner."},
	{"id": &"mining", "name": "Mining", "color": Color(0.72, 0.74, 0.82),
		"desc": "Breaking rocks in the meadow and going down the mine.",
		"earn": "Mine rocks and ore veins, explore new mine floors and ruins.",
		"bonus": "%s chance of +1 stone from a rock you mine."},
	{"id": &"cooking", "name": "Cooking", "color": Color(1.0, 0.7, 0.3),
		"desc": "Finding ingredients and making meals worth eating.",
		"earn": "Forage wild plants, cook at the pot, eat your meals.",
		"bonus": "Eating a meal heals %s health."},
	{"id": &"husbandry", "name": "Husbandry", "color": Color(1.0, 0.8, 0.5),
		"desc": "Keeping the animals of your ranch happy.",
		"earn": "Collect what your animals make and pet them.",
		"bonus": "+%s coins for every product you collect."},
	{"id": &"charm", "name": "Charm", "color": Color(1.0, 0.55, 0.8),
		"desc": "Getting along with the folk of the valley, and getting a better price.",
		"earn": "Sell flowers, finish quests, give gifts, make friends.",
		"bonus": "Flower sales tip %s extra; quest rewards three times that."},
]

const TECHNIQUES: Array[Dictionary] = [
	# --- Farming ---------------------------------------------------------------------
	{"id": &"green_thumb", "skill": &"farming", "level": 3, "name": "Green Thumb",
		"text": "+6% chance that a flower blooms golden.", "mods": {&"golden_chance": [0.06, 1.0]}},
	{"id": &"bulk_sower", "skill": &"farming", "level": 3, "name": "Bulk Sower",
		"text": "Planting one seed plants the whole field. You pay for every seed.", "special": true},
	{"id": &"morning_dew", "skill": &"farming", "level": 6, "name": "Morning Dew",
		"text": "Every dawn your growing plants start the day watered.", "special": true},
	{"id": &"fat_blooms", "skill": &"farming", "level": 6, "name": "Fat Blooms",
		"text": "25% chance of +1 flower each time you harvest.", "special": true},
	{"id": &"master_gardener", "skill": &"farming", "level": 10, "name": "Master Gardener",
		"text": "Flowers grow 25% faster.", "mods": {&"growth": [0.0, 1.25]}},
	{"id": &"golden_touch", "skill": &"farming", "level": 10, "name": "Golden Touch",
		"text": "Golden flowers pay double.", "special": true},
	# --- Combat ----------------------------------------------------------------------
	{"id": &"sharp_eye", "skill": &"combat", "level": 3, "name": "Sharp Eye",
		"text": "+8% critical hit chance.", "mods": {&"crit_chance": [0.08, 1.0]}},
	{"id": &"thick_cap", "skill": &"combat", "level": 3, "name": "Thick Cap",
		"text": "+25 max health.", "mods": {&"max_hp": [25.0, 1.0]}},
	{"id": &"second_wind", "skill": &"combat", "level": 6, "name": "Second Wind",
		"text": "Each enemy you knock out heals 6 health.", "special": true},
	{"id": &"heavy_hands", "skill": &"combat", "level": 6, "name": "Heavy Hands",
		"text": "+40% knockback and +10% damage.", "mods": {&"knockback": [0.0, 1.4], &"damage": [0.0, 1.1]}},
	{"id": &"finisher", "skill": &"combat", "level": 10, "name": "Finisher",
		"text": "Critical hits deal 2.5x damage instead of 2x.", "mods": {&"crit_damage": [0.5, 1.0]}},
	{"id": &"quick_roll", "skill": &"combat", "level": 10, "name": "Quick Roll",
		"text": "Your dodge roll is ready 35% sooner and you move 8% faster.",
		"mods": {&"dodge_cooldown": [0.0, 0.65], &"move_speed": [0.0, 1.08]}},
	# --- Woodcraft -------------------------------------------------------------------
	{"id": &"lumberjack", "skill": &"woodcraft", "level": 3, "name": "Lumberjack",
		"text": "+2 wood from every tree you fell.", "special": true},
	{"id": &"fletcher", "skill": &"woodcraft", "level": 3, "name": "Fletcher",
		"text": "Your quiver holds 50% more arrows.", "mods": {&"arrow_capacity": [0.0, 1.5]}},
	{"id": &"trapper", "skill": &"woodcraft", "level": 6, "name": "Trapper",
		"text": "Your traps deal 40% more damage.", "mods": {&"trap_damage": [0.0, 1.4]}},
	{"id": &"gunsmith", "skill": &"woodcraft", "level": 6, "name": "Gunsmith",
		"text": "Turrets and armed villagers deal 15% more damage.", "mods": {&"defense_damage": [0.0, 1.15]}},
	{"id": &"timber_baron", "skill": &"woodcraft", "level": 10, "name": "Timber Baron",
		"text": "+10 wood every dawn.", "special": true},
	{"id": &"scrap_saver", "skill": &"woodcraft", "level": 10, "name": "Scrap Saver",
		"text": "You get back 25% of the wood you spend.", "special": true},
	# --- Fishing ---------------------------------------------------------------------
	{"id": &"steady_hand", "skill": &"fishing", "level": 3, "name": "Steady Hand",
		"text": "The catch zone is 20% wider.", "mods": {&"fish_zone": [0.0, 1.2]}},
	{"id": &"quick_bite", "skill": &"fishing", "level": 3, "name": "Quick Bite",
		"text": "Fish bite 30% sooner.", "mods": {&"fish_bite_time": [0.0, 0.7]}},
	{"id": &"fish_market", "skill": &"fishing", "level": 6, "name": "Fish Market",
		"text": "Every catch pays 50% more coins.", "special": true},
	{"id": &"fish_supper", "skill": &"fishing", "level": 6, "name": "Fish Supper",
		"text": "Every fish you catch heals 10 health.", "special": true},
	{"id": &"trophy_hunter", "skill": &"fishing", "level": 10, "name": "Trophy Hunter",
		"text": "BIG catches pay double.", "special": true},
	{"id": &"old_salt", "skill": &"fishing", "level": 10, "name": "Old Salt",
		"text": "Fish bite 40% sooner and the catch zone is 15% wider.",
		"mods": {&"fish_bite_time": [0.0, 0.6], &"fish_zone": [0.0, 1.15]}},
	# --- Mining ----------------------------------------------------------------------
	{"id": &"stone_mason", "skill": &"mining", "level": 3, "name": "Stone Mason",
		"text": "+1 stone from every rock you mine.", "special": true},
	{"id": &"prospector", "skill": &"mining", "level": 3, "name": "Prospector",
		"text": "25% chance of +1 ore from every rock you mine.", "special": true},
	{"id": &"gem_eye", "skill": &"mining", "level": 6, "name": "Gem Eye",
		"text": "6% chance of a crystal from every rock you mine.", "special": true},
	{"id": &"tunnel_rat", "skill": &"mining", "level": 6, "name": "Tunnel Rat",
		"text": "You move 10% faster.", "mods": {&"move_speed": [0.0, 1.1]}},
	{"id": &"mother_lode", "skill": &"mining", "level": 10, "name": "Mother Lode",
		"text": "Every 10th rock you mine gives a crystal.", "special": true},
	{"id": &"monster_hunter", "skill": &"mining", "level": 10, "name": "Monster Hunter",
		"text": "Every creature you beat pays 8 coins and drops +1 bug shell.", "special": true},
	# --- Cooking ---------------------------------------------------------------------
	{"id": &"forager", "skill": &"cooking", "level": 3, "name": "Forager",
		"text": "Forage spots give 30% more.", "mods": {&"forage_reward": [0.0, 1.3]}},
	{"id": &"hearty_meals", "skill": &"cooking", "level": 3, "name": "Hearty Meals",
		"text": "Eating a meal heals 15 more health.", "special": true},
	{"id": &"second_helping", "skill": &"cooking", "level": 6, "name": "Second Helping",
		"text": "25% chance that you cook a second portion for free.", "special": true},
	{"id": &"well_fed", "skill": &"cooking", "level": 6, "name": "Well Fed",
		"text": "After a meal: +10% damage and move speed for 40 seconds.", "special": true},
	{"id": &"feast_master", "skill": &"cooking", "level": 10, "name": "Feast Master",
		"text": "Eating a meal heals you fully.", "special": true},
	{"id": &"full_belly", "skill": &"cooking", "level": 10, "name": "Full Belly",
		"text": "Eating a meal gives +30 max health until the next dawn.", "special": true},
	# --- Husbandry -------------------------------------------------------------------
	{"id": &"full_baskets", "skill": &"husbandry", "level": 3, "name": "Full Baskets",
		"text": "20% chance of a second product when you collect one.", "special": true},
	{"id": &"animal_friend", "skill": &"husbandry", "level": 3, "name": "Animal Friend",
		"text": "Petting an animal heals 4 health and pays 2 coins.", "special": true},
	{"id": &"market_stall", "skill": &"husbandry", "level": 6, "name": "Market Stall",
		"text": "+5 coins for every product you collect.", "special": true},
	{"id": &"thick_hide", "skill": &"husbandry", "level": 6, "name": "Thick Hide",
		"text": "+20 max health.", "mods": {&"max_hp": [20.0, 1.0]}},
	{"id": &"prize_animals", "skill": &"husbandry", "level": 10, "name": "Prize Animals",
		"text": "35% chance of a second product when you collect one.", "special": true},
	{"id": &"golden_fleece", "skill": &"husbandry", "level": 10, "name": "Golden Fleece",
		"text": "+12 coins for every product you collect.", "special": true},
	# --- Charm -----------------------------------------------------------------------
	{"id": &"haggler", "skill": &"charm", "level": 3, "name": "Haggler",
		"text": "Flower sales pay 10% more.", "special": true},
	{"id": &"favorite", "skill": &"charm", "level": 3, "name": "Town Favorite",
		"text": "Quest rewards are 25% bigger.", "mods": {&"quest_reward": [0.0, 1.25]}},
	{"id": &"regift", "skill": &"charm", "level": 6, "name": "Regifter",
		"text": "30% chance that a gift you give is not used up.", "special": true},
	{"id": &"tip_jar", "skill": &"charm", "level": 6, "name": "Tip Jar",
		"text": "Every dawn each of your villagers tips you 2 coins.", "special": true},
	{"id": &"silver_tongue", "skill": &"charm", "level": 10, "name": "Silver Tongue",
		"text": "Flower sales pay 20% more.", "special": true},
	{"id": &"folk_hero", "skill": &"charm", "level": 10, "name": "Folk Hero",
		"text": "Quest rewards are 50% bigger and every new friend pays 50 coins.",
		"mods": {&"quest_reward": [0.0, 1.5]}, "special": true},
]

static var _skills: Dictionary = {}
static var _techs: Dictionary = {}


static func _index() -> void:
	if not _skills.is_empty():
		return
	for s in SKILLS:
		_skills[s.id] = s
	for t in TECHNIQUES:
		_techs[t.id] = t


static func ids() -> Array[StringName]:
	var out: Array[StringName] = []
	for s in SKILLS:
		out.append(s.id)
	return out


static func has_skill(id: StringName) -> bool:
	_index()
	return _skills.has(id)


static func get_skill(id: StringName) -> Dictionary:
	_index()
	return _skills.get(id, {})


static func get_technique(id: StringName) -> Dictionary:
	_index()
	return _techs.get(id, {})


## The two options of a skill at a technique level ([] if that level has none).
static func get_choices(skill: StringName, level: int) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for t in TECHNIQUES:
		if t.skill == skill and int(t.level) == level:
			out.append(t)
	return out


## The key a pick is saved under ("farming_3").
static func slot_key(skill: StringName, level: int) -> String:
	return "%s_%d" % [skill, level]


# --- Level math -----------------------------------------------------------------------

## Total xp needed to BE at `level` (level 1 = 0).
static func xp_for_level(level: int) -> int:
	var total := 0
	for i in clampi(level - 1, 0, GameConfig.SKILL_XP_TABLE.size()):
		total += GameConfig.SKILL_XP_TABLE[i]
	return total


static func level_for_xp(xp: int) -> int:
	var level := 1
	var left := xp
	for need in GameConfig.SKILL_XP_TABLE:
		if left < need or level >= GameConfig.SKILL_MAX_LEVEL:
			break
		left -= need
		level += 1
	return level


## (xp into the current level, xp the level needs); (0, 0) at the top level.
static func level_progress(xp: int) -> Vector2i:
	var level := level_for_xp(xp)
	if level >= GameConfig.SKILL_MAX_LEVEL:
		return Vector2i.ZERO
	return Vector2i(xp - xp_for_level(level), GameConfig.SKILL_XP_TABLE[level - 1])


## The next level (after `level`) that unlocks a technique; 0 = none left.
static func next_technique_level(level: int) -> int:
	for l in GameConfig.SKILL_TECH_LEVELS:
		if l > level:
			return l
	return 0
