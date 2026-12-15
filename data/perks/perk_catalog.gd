class_name PerkCatalog
extends RefCounted
## Level-up perks (v0.6). On every level-up the Arcade offers a few of these as
## cards (weighted by rarity, maxed ones skipped); the one you pick stays for
## the rest of the run (saved in the "arcade" part of the save).
##
## Fields:
##   id        StringName, never rename (save key)
##   name      card title
##   text      card description (per stack)
##   rarity    &"common", &"rare", &"epic", &"legendary"
##   max       how many times it can be picked (stacks)
##   icon      what the card draws (scenes/ui/arcade/perk_icon.gd: ICONS)
##   mods      {stat: [add, mult]} applied per stack through Arcade.modify()
##             Game stats: see Arcade.STATS (GameState applies them).
##             Arcade stats: see Arcade.ARCADE_STATS (score_gain, xp_gain,
##             mult_gain: the Arcade applies them itself).
##   special   true = it also DOES something; the effect lives in
##             data/perks/perk_effects.gd (PerkEffects), keyed by the id and
##             scaled by Arcade.perk_count(id). Numbers: GameConfig [B1 ARCADE].
##
## Ids used by tests: thicc_stem, angry_spores, zoomies (keep their effects).
##
## v0.10: "mods" may also use the stats in V10_STATS. Each one is applied by the derived
## stat of the stream that owns the feature (docs/swarm/v10-day.md lists who needs what).

const RARITIES: Array[StringName] = [&"common", &"rare", &"epic", &"legendary"]

## v0.10 perk stats that are not in Arcade.STATS (the game applies them through
## Arcade.modify(base, stat) in GameState): the names of the v0.10 brief, plus "fish_zone".
##   can_capacity (pours in the watering can), sprinkler_speed (higher = faster),
##   fish_bite_time (seconds until a bite: lower = sooner), fish_zone (width of the catch
##   zone on the fishing bar), forage_reward (x what a forage spot gives),
##   chest_capacity (flowers in the storage chest), trap_damage, arrow_capacity (arrows in
##   the quiver), quest_reward (x what a town quest pays).
const V10_STATS: Array[StringName] = [
	&"can_capacity", &"sprinkler_speed", &"fish_bite_time", &"fish_zone", &"forage_reward",
	&"chest_capacity", &"trap_damage", &"arrow_capacity", &"quest_reward",
]

const PERKS: Array[Dictionary] = [
	# --- Common ---------------------------------------------------------------
	{"id": &"thicc_stem", "name": "Thicc Stem", "text": "+25 max HP", "rarity": &"common", "max": 5,
		"icon": &"heart", "mods": {&"max_hp": [25.0, 1.0]}},
	{"id": &"angry_spores", "name": "Angry Spores", "text": "+15% damage", "rarity": &"common", "max": 5,
		"icon": &"fist", "mods": {&"damage": [0.0, 1.15]}},
	{"id": &"zoomies", "name": "Zoomies", "text": "+12% move speed", "rarity": &"common", "max": 3,
		"icon": &"boot", "mods": {&"move_speed": [0.0, 1.12]}},
	{"id": &"eagle_eye", "name": "Eagle Eye", "text": "+6% critical hit chance", "rarity": &"common", "max": 5,
		"icon": &"crosshair", "mods": {&"crit_chance": [0.06, 1.0]}},
	{"id": &"quick_hands", "name": "Quick Hands", "text": "Attack 10% faster", "rarity": &"common", "max": 4,
		"icon": &"clock", "mods": {&"attack_cooldown": [0.0, 0.9]}},
	{"id": &"bouncy_cap", "name": "Bouncy Cap", "text": "+35% knockback: send them flying", "rarity": &"common", "max": 3,
		"icon": &"spring", "mods": {&"knockback": [0.0, 1.35]}},
	{"id": &"spore_mist", "name": "Spore Mist", "text": "Your plants grow 15% faster", "rarity": &"common", "max": 4,
		"icon": &"sprout", "mods": {&"growth": [0.0, 1.15]}},
	{"id": &"sticky_fingers", "name": "Sticky Fingers", "text": "Pick-ups fly to you from 60 px further", "rarity": &"common", "max": 3,
		"icon": &"magnet", "mods": {&"magnet_radius": [60.0, 1.0]}},
	{"id": &"roll_model", "name": "Roll Model", "text": "Dodge roll recharges 20% faster", "rarity": &"common", "max": 3,
		"icon": &"roll", "mods": {&"dodge_cooldown": [0.0, 0.8]}},
	{"id": &"spiky_cap", "name": "Spiky Cap", "text": "Enemies that hit you take 60% of your damage back", "rarity": &"common", "max": 3,
		"icon": &"spikes", "mods": {}, "special": true},
	{"id": &"snack_break", "name": "Snack Break", "text": "Every knock-out heals you 8 HP", "rarity": &"common", "max": 4,
		"icon": &"drumstick", "mods": {}, "special": true},
	{"id": &"haggler", "name": "Haggler", "text": "+15% coins when you sell flowers", "rarity": &"common", "max": 4,
		"icon": &"coin", "mods": {}, "special": true},
	{"id": &"lumberjack", "name": "Lumberjack", "text": "+1 extra wood every time you get wood", "rarity": &"common", "max": 3,
		"icon": &"axe", "mods": {}, "special": true},
	{"id": &"hype_man", "name": "Hype Man", "text": "Your multiplier waits 2 s longer and drains 35% slower", "rarity": &"common", "max": 3,
		"icon": &"megaphone", "mods": {}, "special": true},
	{"id": &"big_brain", "name": "Big Brain", "text": "+20% XP from everything", "rarity": &"common", "max": 4,
		"icon": &"brain", "mods": {&"xp_gain": [0.0, 1.2]}},
	# v0.10 (more to do by day)
	{"id": &"bottomless_can", "name": "Bottomless Can", "text": "Your watering can holds 4 more pours", "rarity": &"common", "max": 3,
		"icon": &"drop", "mods": {&"can_capacity": [4.0, 1.0]}},
	{"id": &"smelly_bait", "name": "Smelly Bait", "text": "Fish bite 25% sooner", "rarity": &"common", "max": 3,
		"icon": &"magnet", "mods": {&"fish_bite_time": [0.0, 0.75]}},
	{"id": &"truffle_nose", "name": "Truffle Nose", "text": "+30% from everything you forage", "rarity": &"common", "max": 3,
		"icon": &"clover", "mods": {&"forage_reward": [0.0, 1.3]}},
	{"id": &"hoarder", "name": "Hoarder", "text": "Your storage chest holds 20 more flowers", "rarity": &"common", "max": 3,
		"icon": &"piggy", "mods": {&"chest_capacity": [20.0, 1.0]}},
	{"id": &"deep_quiver", "name": "Deep Quiver", "text": "Your quiver holds 6 more arrows", "rarity": &"common", "max": 3,
		"icon": &"crosshair", "mods": {&"arrow_capacity": [6.0, 1.0]}},
	{"id": &"fish_fry", "name": "Fish Fry", "text": "Every fish you catch heals 12 HP", "rarity": &"common", "max": 3,
		"icon": &"drumstick", "mods": {}, "special": true},
	{"id": &"pack_rat", "name": "Pack Rat", "text": "Every forage spot also gives 2 wood", "rarity": &"common", "max": 3,
		"icon": &"axe", "mods": {}, "special": true},

	# --- Rare ----------------------------------------------------------------
	{"id": &"haymaker", "name": "Haymaker", "text": "Critical hits do +50% more damage", "rarity": &"rare", "max": 3,
		"icon": &"impact", "mods": {&"crit_damage": [0.5, 1.0]}},
	{"id": &"golden_thumb", "name": "Golden Thumb", "text": "+7% chance your flowers bloom golden", "rarity": &"rare", "max": 3,
		"icon": &"flower_gold", "mods": {&"golden_chance": [0.07, 1.0]}},
	{"id": &"green_thumb", "name": "Green Thumb", "text": "+1 flower from every harvest", "rarity": &"rare", "max": 3,
		"icon": &"flower", "mods": {}, "special": true},
	{"id": &"vampire_cap", "name": "Vampire Cap", "text": "Heal 8% of the damage you deal", "rarity": &"rare", "max": 3,
		"icon": &"fang", "mods": {}, "special": true},
	{"id": &"cha_ching", "name": "Cha-Ching Crits", "text": "Every critical hit drops 2 coins", "rarity": &"rare", "max": 3,
		"icon": &"coins", "mods": {}, "special": true},
	{"id": &"tank_mode", "name": "Tank Mode", "text": "+60 max HP, but 8% slower", "rarity": &"rare", "max": 2,
		"icon": &"shield", "mods": {&"max_hp": [60.0, 1.0], &"move_speed": [0.0, 0.92]}},
	{"id": &"adrenaline", "name": "Adrenaline", "text": "Dodging an attack: +40% damage and speed for 3 s", "rarity": &"rare", "max": 2,
		"icon": &"bolt_red", "mods": {}, "special": true},
	{"id": &"piggy_bank", "name": "Piggy Bank", "text": "Every dawn: +10% interest on your coins (max 25)", "rarity": &"rare", "max": 3,
		"icon": &"piggy", "mods": {}, "special": true},
	{"id": &"rolling_thunder", "name": "Rolling Thunder", "text": "Rolling through enemies hits them (70% damage)", "rarity": &"rare", "max": 3,
		"icon": &"tornado", "mods": {}, "special": true},
	{"id": &"show_off", "name": "Show Off", "text": "+20% score from everything", "rarity": &"rare", "max": 3,
		"icon": &"star", "mods": {&"score_gain": [0.0, 1.2]}},
	{"id": &"plot_armor", "name": "Plot Armor", "text": "Getting hurt only costs 25% of your multiplier", "rarity": &"rare", "max": 1,
		"icon": &"armor", "mods": {}, "special": true},
	{"id": &"combo_crazy", "name": "Combo Crazy", "text": "Your multiplier builds 30% faster", "rarity": &"rare", "max": 3,
		"icon": &"flame", "mods": {&"mult_gain": [0.0, 1.3]}},
	# v0.10
	{"id": &"rain_dance", "name": "Rain Dance", "text": "Your sprinklers water 30% faster", "rarity": &"rare", "max": 2,
		"icon": &"tornado", "mods": {&"sprinkler_speed": [0.0, 1.3]}},
	{"id": &"nasty_surprise", "name": "Nasty Surprise", "text": "Your traps hit 30% harder", "rarity": &"rare", "max": 3,
		"icon": &"spikes", "mods": {&"trap_damage": [0.0, 1.3]}},
	{"id": &"town_darling", "name": "Town Darling", "text": "Quests pay 25% more", "rarity": &"rare", "max": 3,
		"icon": &"star", "mods": {&"quest_reward": [0.0, 1.25]}},
	{"id": &"golden_hook", "name": "Golden Hook", "text": "BIG catches pay 50% more coins", "rarity": &"rare", "max": 2,
		"icon": &"coins", "mods": {}, "special": true},
	{"id": &"early_bird", "name": "Early Bird", "text": "+8% move speed, and your plants grow 10% faster", "rarity": &"rare", "max": 2,
		"icon": &"sprout", "mods": {&"move_speed": [0.0, 1.08], &"growth": [0.0, 1.1]}},
	{"id": &"heavy_hitter", "name": "Heavy Hitter", "text": "+25% damage, but you attack 10% slower", "rarity": &"rare", "max": 2,
		"icon": &"impact", "mods": {&"damage": [0.0, 1.25], &"attack_cooldown": [0.0, 1.1]}},

	# --- Epic ----------------------------------------------------------------
	{"id": &"kaboom_spores", "name": "Kaboom Spores", "text": "Knock-outs EXPLODE: blast and fling enemies nearby", "rarity": &"epic", "max": 3,
		"icon": &"bomb", "mods": {}, "special": true},
	{"id": &"zap_cap", "name": "Zap Cap", "text": "Hits chain a spark to another enemy (40% damage)", "rarity": &"epic", "max": 3,
		"icon": &"bolt", "mods": {}, "special": true},
	{"id": &"sprinkler_hat", "name": "Sprinkler Hat", "text": "Waters thirsty plants around you, all by itself", "rarity": &"epic", "max": 2,
		"icon": &"drop", "mods": {}, "special": true},
	{"id": &"glass_cannon", "name": "Glass Cannon", "text": "+50% damage, but -30% max HP", "rarity": &"epic", "max": 1,
		"icon": &"diamond", "mods": {&"damage": [0.0, 1.5], &"max_hp": [0.0, 0.7]}},
	{"id": &"berserker", "name": "Berserker", "text": "Below 40% HP: +40% damage, attack 25% faster", "rarity": &"epic", "max": 1,
		"icon": &"rage", "mods": {}, "special": true},
	{"id": &"lucky_clover", "name": "Lucky Clover", "text": "Level-ups offer 1 more card. +3% crits", "rarity": &"epic", "max": 1,
		"icon": &"clover", "mods": {&"crit_chance": [0.03, 1.0]}, "special": true},
	{"id": &"clout", "name": "Clout", "text": "Your multiplier never drops below x1.5", "rarity": &"epic", "max": 2,
		"icon": &"sunglasses", "mods": {}, "special": true},
	# v0.10
	{"id": &"steady_hands", "name": "Steady Hands", "text": "The catch zone on the fishing bar is 35% wider", "rarity": &"epic", "max": 2,
		"icon": &"clock", "mods": {&"fish_zone": [0.0, 1.35]}},

	# --- Legendary -------------------------------------------------------------
	{"id": &"rage_quit", "name": "Rage Quit", "text": "Getting knocked out NUKES enemies around you. Keep your multiplier", "rarity": &"legendary", "max": 1,
		"icon": &"skull", "mods": {}, "special": true},
	{"id": &"mushroom_royalty", "name": "Mushroom Royalty", "text": "+20% damage, speed and max HP, +5% crits, +25% score", "rarity": &"legendary", "max": 1,
		"icon": &"crown", "mods": {&"damage": [0.0, 1.2], &"move_speed": [0.0, 1.2], &"max_hp": [0.0, 1.2],
			&"crit_chance": [0.05, 1.0], &"score_gain": [0.0, 1.25]}},
	{"id": &"spore_lord", "name": "Spore Lord", "text": "15% of your hits set off a spore blast", "rarity": &"legendary", "max": 1,
		"icon": &"mushroom_cloud", "mods": {}, "special": true},
]

## Card colors per rarity (border/glow, dark fill).
const RARITY_COLORS := {
	&"common": Color(0.78, 0.86, 0.8),
	&"rare": Color(0.3, 0.68, 1.0),
	&"epic": Color(0.78, 0.38, 1.0),
	&"legendary": Color(1.0, 0.72, 0.15),
}


static func get_perk(id: StringName) -> Dictionary:
	for perk in PERKS:
		if perk.id == id:
			return perk
	return {}


static func all() -> Array[Dictionary]:
	return PERKS


static func get_rarity_color(rarity: StringName) -> Color:
	return RARITY_COLORS.get(rarity, Color.WHITE)
