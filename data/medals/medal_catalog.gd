class_name MedalCatalog
extends RefCounted
## Every medal (v0.6). Medals are global: they survive new games and live in
## user://medals.json (see scripts/autoload/medals.gd), not in the save.
##
## Fields (one medal per line: tools/make_medal_art.py reads tier + icon from here):
##   id      StringName, never rename (key in medals.json)
##   name    shown on the toast and the medals screen
##   desc    how to get it
##   tier    &"bronze", &"silver", &"gold", &"platinum"
##   icon    picture embossed on the badge: assets/sprites/ui/medals/<tier>_<icon>.png
##   stat    lifetime counter in Medals.stats that unlocks it (see medals.gd)
##   target  unlock when stats[stat] >= target. 0 + "dynamic" = computed (get_target):
##           "weapons", "buildings", "guns", "fish" (v0.10: the fish kinds of the pond)
##   secret  true = shows "???" until unlocked; `hint` is shown instead of desc
##
## Medals with a stat + target > 1 get a progress bar on the medals screen.

const TIERS: Array[StringName] = [&"bronze", &"silver", &"gold", &"platinum"]

## Display info per tier. points = "medal points" shown on the medals screen.
const TIER_INFO := {
	&"bronze": {"name": "BRONZE", "color": Color(0.9, 0.58, 0.32), "dark": Color(0.36, 0.18, 0.08), "points": 5},
	&"silver": {"name": "SILVER", "color": Color(0.84, 0.88, 0.95), "dark": Color(0.26, 0.3, 0.38), "points": 10},
	&"gold": {"name": "GOLD", "color": Color(1.0, 0.8, 0.25), "dark": Color(0.42, 0.26, 0.02), "points": 25},
	&"platinum": {"name": "PLATINUM", "color": Color(0.7, 0.95, 1.0), "dark": Color(0.14, 0.26, 0.4), "points": 50},
}

const ICON_DIR := "res://assets/sprites/ui/medals/"

const MEDALS: Array[Dictionary] = [
	# --- Farm ------------------------------------------------------------------
	{"id": &"first_harvest", "name": "Green Thumb", "desc": "Harvest your first flower.", "tier": &"bronze", "icon": &"flower", "stat": "flowers", "target": 1},
	{"id": &"flowers_100", "name": "Flower Power", "desc": "Harvest 100 flowers.", "tier": &"silver", "icon": &"flower", "stat": "flowers", "target": 100},
	{"id": &"flowers_1000", "name": "Petal to the Metal", "desc": "Harvest 1,000 flowers.", "tier": &"gold", "icon": &"flower", "stat": "flowers", "target": 1000},
	{"id": &"golden_10", "name": "Midas Shroom", "desc": "Harvest 10 golden flowers.", "tier": &"silver", "icon": &"sun", "stat": "golden", "target": 10},
	{"id": &"wood_100", "name": "Lumbershroom", "desc": "Chop 100 wood.", "tier": &"bronze", "icon": &"tree", "stat": "wood", "target": 100},
	{"id": &"coins_1000", "name": "Deep Pockets", "desc": "Hold 1,000 coins at once.", "tier": &"silver", "icon": &"coins", "stat": "most_coins", "target": 1000},
	{"id": &"sweep", "name": "Overachiever", "desc": "Finish every daily goal in one day.", "tier": &"bronze", "icon": &"check", "stat": "sweeps", "target": 1},
	# --- Fight -----------------------------------------------------------------
	{"id": &"first_ko", "name": "BONK!", "desc": "Knock out an enemy.", "tier": &"bronze", "icon": &"boom", "stat": "kos", "target": 1},
	{"id": &"kos_25", "name": "Bruiser", "desc": "Knock out 25 enemies.", "tier": &"silver", "icon": &"boom", "stat": "kos", "target": 25},
	{"id": &"kos_100", "name": "Shroom Destroyer", "desc": "Knock out 100 enemies.", "tier": &"gold", "icon": &"boom", "stat": "kos", "target": 100},
	{"id": &"combo_10", "name": "Combo Starter", "desc": "Land a 10-hit combo.", "tier": &"bronze", "icon": &"bolt", "stat": "best_combo", "target": 10},
	{"id": &"combo_25", "name": "Combo Crusher", "desc": "Land a 25-hit combo.", "tier": &"silver", "icon": &"bolt", "stat": "best_combo", "target": 25},
	{"id": &"combo_50", "name": "Combo Machine", "desc": "Land a 50-hit combo.", "tier": &"gold", "icon": &"bolt", "stat": "best_combo", "target": 50},
	{"id": &"dodge_25", "name": "Untouchable", "desc": "Dodge 25 attacks with a roll.", "tier": &"silver", "icon": &"dodge", "stat": "dodges", "target": 25},
	{"id": &"raid", "name": "Home Wrecker", "desc": "Flatten the neighbor's house.", "tier": &"silver", "icon": &"house", "stat": "raids", "target": 1},
	{"id": &"boss", "name": "MEGA BRUISED", "desc": "Defeat MEGA BLUE under a blood moon.", "tier": &"gold", "icon": &"crown", "stat": "bosses", "target": 1},
	{"id": &"flawless", "name": "Flawless Night", "desc": "Not a scratch on you or your house all night.", "tier": &"gold", "icon": &"shield", "stat": "flawless_nights", "target": 1},
	{"id": &"all_weapons", "name": "Armed to the Caps", "desc": "Own every weapon in one game.", "tier": &"silver", "icon": &"sword", "stat": "weapon_kinds", "target": 0, "dynamic": "weapons"},
	# --- Survive ---------------------------------------------------------------
	{"id": &"night_3", "name": "Night Owl", "desc": "Survive 3 nights in one game.", "tier": &"bronze", "icon": &"moon", "stat": "best_night", "target": 3},
	{"id": &"night_5", "name": "Insomniac", "desc": "Survive 5 nights in one game.", "tier": &"silver", "icon": &"moon", "stat": "best_night", "target": 5},
	{"id": &"night_10", "name": "Unflattenable", "desc": "Survive 10 nights in one game.", "tier": &"gold", "icon": &"moon", "stat": "best_night", "target": 10},
	{"id": &"night_20", "name": "Eternal Spore", "desc": "Survive 20 nights in one game.", "tier": &"platinum", "icon": &"moon", "stat": "best_night", "target": 20},
	{"id": &"blood_moon", "name": "Once in a Blood Moon", "desc": "Survive a blood moon night.", "tier": &"silver", "icon": &"bloodmoon", "stat": "blood_moons", "target": 1},
	# --- Arcade ----------------------------------------------------------------
	{"id": &"level_5", "name": "Getting Spore-ious", "desc": "Reach level 5.", "tier": &"bronze", "icon": &"star", "stat": "best_level", "target": 5},
	{"id": &"level_10", "name": "Spore Lord", "desc": "Reach level 10.", "tier": &"silver", "icon": &"star", "stat": "best_level", "target": 10},
	{"id": &"level_20", "name": "Mycelium Master", "desc": "Reach level 20.", "tier": &"gold", "icon": &"star", "stat": "best_level", "target": 20},
	# v0.12 SKILL: was "Perk Hoarder" (perk cards are off); the id stays (it is the key in medals.json).
	{"id": &"perks_5", "name": "Bag of Tricks", "desc": "Learn 5 skill techniques in one game.", "tier": &"silver", "icon": &"cards", "stat": "best_techniques", "target": 5},
	{"id": &"score_10k", "name": "High Roller", "desc": "Score 10,000 points in one game.", "tier": &"gold", "icon": &"trophy", "stat": "best_score", "target": 10000},
	{"id": &"score_50k", "name": "Arcade Legend", "desc": "Score 50,000 points in one game.", "tier": &"platinum", "icon": &"trophy", "stat": "best_score", "target": 50000},
	# --- Village ---------------------------------------------------------------
	{"id": &"helpers_3", "name": "Middle Management", "desc": "Have 3 helpers working for you.", "tier": &"bronze", "icon": &"mushroom", "stat": "most_helpers", "target": 3},
	{"id": &"build_all", "name": "Town Planner", "desc": "Build every kind of village building.", "tier": &"gold", "icon": &"hammer", "stat": "building_kinds", "target": 0, "dynamic": "buildings"},
	# --- v0.7 F1: guns, waves, villages, fun -----------------------------------------
	{"id": &"first_gun", "name": "Lock and Load", "desc": "Get your first gun.", "tier": &"bronze", "icon": &"gun", "stat": "guns_owned", "target": 1},
	{"id": &"all_guns", "name": "Walking Armory", "desc": "Own every gun in one game.", "tier": &"gold", "icon": &"gun", "stat": "guns_owned", "target": 0, "dynamic": "guns"},
	{"id": &"gun_kos_100", "name": "Trigger Happy", "desc": "Knock out 100 enemies with guns.", "tier": &"silver", "icon": &"gun", "stat": "gun_kos", "target": 100},
	{"id": &"defense_kos_25", "name": "Set It and Forget It", "desc": "Your turrets and armed villagers knock out 25 enemies.", "tier": &"silver", "icon": &"turret", "stat": "defense_kos", "target": 25},
	{"id": &"all_waves", "name": "Wave Breaker", "desc": "Clear every raid wave of a night.", "tier": &"silver", "icon": &"waves", "stat": "all_wave_nights", "target": 1},
	{"id": &"waves_25", "name": "Breakwater", "desc": "Clear 25 raid waves.", "tier": &"gold", "icon": &"waves", "stat": "waves", "target": 25},
	{"id": &"village_3", "name": "Mushroom Town", "desc": "Raise your Town Hall to level 3.", "tier": &"silver", "icon": &"castle", "stat": "best_village", "target": 3},
	{"id": &"village_5", "name": "Shroom Metropolis", "desc": "Raise your Town Hall to level 5.", "tier": &"gold", "icon": &"castle", "stat": "best_village", "target": 5},
	{"id": &"upgrades_10", "name": "Fixer Upper", "desc": "Upgrade village buildings 10 times.", "tier": &"bronze", "icon": &"castle", "stat": "building_upgrades", "target": 10},
	{"id": &"goblin_1", "name": "Goblin Hunter", "desc": "Catch a loot goblin.", "tier": &"bronze", "icon": &"goblin", "stat": "goblins", "target": 1},
	{"id": &"goblin_10", "name": "Goblin Wrangler", "desc": "Catch 10 loot goblins.", "tier": &"gold", "icon": &"goblin", "stat": "goblins", "target": 10},
	{"id": &"crates_10", "name": "Care Package", "desc": "Open 10 supply crates.", "tier": &"bronze", "icon": &"crate", "stat": "crates", "target": 10},
	{"id": &"crates_50", "name": "Crate Expectations", "desc": "Open 50 supply crates.", "tier": &"silver", "icon": &"crate", "stat": "crates", "target": 50},
	{"id": &"range_300", "name": "Sharpshooter", "desc": "Score 300 in one Target Range round.", "tier": &"silver", "icon": &"target", "stat": "best_range", "target": 300},
	{"id": &"range_600", "name": "Deadeye", "desc": "Score 600 in one Target Range round.", "tier": &"gold", "icon": &"target", "stat": "best_range", "target": 600},
	# --- Secret --------------------------------------------------------------------
	{"id": &"trolled", "name": "Faceplant", "desc": "Get knocked out. Happens to the best of us.", "tier": &"bronze", "icon": &"troll", "stat": "knocked_out", "target": 1, "secret": true, "hint": "Everybody falls down sometimes."},
	{"id": &"u_mad", "name": "Seeing Stars", "desc": "Get knocked out 10 times.", "tier": &"silver", "icon": &"rage", "stat": "knocked_out", "target": 10, "secret": true, "hint": "Fall down. A lot."},
	{"id": &"rage_quit", "name": "Rage Quit", "desc": "Quit to the title in the middle of a night.", "tier": &"bronze", "icon": &"door", "stat": "rage_quits", "target": 1, "secret": true, "hint": "Sometimes the best move is leaving."},
	{"id": &"logo_masher", "name": "Button Masher", "desc": "Poke the title logo 10 times.", "tier": &"bronze", "icon": &"cursor", "stat": "logo_pokes", "target": 10, "secret": true, "hint": "Some letters like being poked."},
	{"id": &"any_percent", "name": "Speedrun Any%", "desc": "Lose your house before night 3.", "tier": &"bronze", "icon": &"hourglass", "stat": "early_losses", "target": 1, "secret": true, "hint": "Losing fast is still fast."},
	{"id": &"thief", "name": "Five-Finger Discount", "desc": "Steal 50 of the neighbor's flowers.", "tier": &"silver", "icon": &"sack", "stat": "stolen", "target": 50, "secret": true, "hint": "His flowers look tasty at night."},
	{"id": &"pacifist", "name": "Conscientious Objector", "desc": "Survive a night without landing a single hit.", "tier": &"bronze", "icon": &"heart", "stat": "pacifist_nights", "target": 1, "secret": true, "hint": "Violence is optional. Sometimes."},
	{"id": &"window_shopper", "name": "Just Looking", "desc": "Visit the shopkeeper 25 times.", "tier": &"bronze", "icon": &"eye", "stat": "shop_visits", "target": 25, "secret": true, "hint": "Browse. Browse a lot."},
	{"id": &"goblin_escapes", "name": "Slippery Customers", "desc": "Let 3 loot goblins get away.", "tier": &"bronze", "icon": &"goblin", "stat": "goblin_escapes", "target": 3, "secret": true, "hint": "Some thieves are just too fast."},
	{"id": &"friendly_fire", "name": "Not That One!", "desc": "Shoot the friendly cut-out at the Target Range.", "tier": &"bronze", "icon": &"target", "stat": "range_oops", "target": 1, "secret": true, "hint": "Read the targets before you shoot."},
	# --- The big one -------------------------------------------------------------
	{"id": &"completionist", "name": "Fungus Maximus", "desc": "Unlock every other medal.", "tier": &"platinum", "icon": &"gem"},
	# --- v0.9 RUN: win the feud, grudge levels, legacy (bumped by Main/Run and Legacy) ---
	{"id": &"feud_won", "name": "Moving Day", "desc": "Win the feud: he moves out.", "tier": &"gold", "icon": &"trophy", "stat": "feud_wins", "target": 1},
	{"id": &"final_night", "name": "Last Shroom Standing", "desc": "See the dawn after the Final Night with your Town Hall standing.", "tier": &"gold", "icon": &"moon", "stat": "final_nights", "target": 1},
	{"id": &"three_strikes", "name": "Three Strikes", "desc": "Win by flattening his house on 3 different nights.", "tier": &"silver", "icon": &"house", "stat": "strike_wins", "target": 1},
	{"id": &"wins_5", "name": "Serial Evictor", "desc": "Win the feud 5 times.", "tier": &"gold", "icon": &"castle", "stat": "feud_wins", "target": 5},
	{"id": &"grudge_3", "name": "Holding a Grudge", "desc": "Win the feud at grudge level 3 or higher.", "tier": &"silver", "icon": &"rage", "stat": "best_grudge_won", "target": 3},
	{"id": &"grudge_6", "name": "Bad Blood", "desc": "Win the feud at grudge level 6 or higher.", "tier": &"gold", "icon": &"crown", "stat": "best_grudge_won", "target": 6},
	{"id": &"grudge_10", "name": "Feud for Life", "desc": "Win the feud at grudge level 10.", "tier": &"platinum", "icon": &"trophy", "stat": "best_grudge_won", "target": 10},
	{"id": &"legacy_5", "name": "Family Heirlooms", "desc": "Own 5 legacy unlocks.", "tier": &"silver", "icon": &"coins", "stat": "legacy_unlocks", "target": 5},
	{"id": &"so_close", "name": "So Close!", "desc": "Lose your Town Hall on the Final Night.", "tier": &"bronze", "icon": &"hourglass", "stat": "final_night_losses", "target": 1, "secret": true, "hint": "Fall at the very last hurdle."},
	# --- v0.10: more to do, more to defend. The stats come from the v0.10 streams (the brief's
	# table; docs/swarm/v10-day.md lists which stream bumps what). ---
	# Day: the pond and foraging (scenes/day)
	{"id": &"first_fish", "name": "Gone Fishin'", "desc": "Catch your first fish.", "tier": &"bronze", "icon": &"fish", "stat": "fish_caught", "target": 1},
	{"id": &"fish_50", "name": "Pond Shark", "desc": "Catch 50 fish.", "tier": &"silver", "icon": &"fish", "stat": "fish_caught", "target": 50},
	{"id": &"big_fish_10", "name": "It Was THIS Big", "desc": "Land 10 BIG fish: strike in the gold zone.", "tier": &"gold", "icon": &"fish", "stat": "big_fish", "target": 10},
	{"id": &"fish_kinds", "name": "Pond Professor", "desc": "Catch every kind of fish in one game.", "tier": &"gold", "icon": &"trophy", "stat": "fish_kinds", "target": 0, "dynamic": "fish"},
	{"id": &"treasure", "name": "Finders Keepers", "desc": "Fish up a sunken treasure.", "tier": &"silver", "icon": &"gem", "stat": "treasures_caught", "target": 1},
	{"id": &"old_boots", "name": "Soggy Footwear", "desc": "Fish up 5 old boots.", "tier": &"bronze", "icon": &"boot", "stat": "boots_caught", "target": 5, "secret": true, "hint": "Not everything in the pond swims."},
	{"id": &"forage_10", "name": "Snack Scout", "desc": "Pick 10 forage spots.", "tier": &"bronze", "icon": &"basket", "stat": "forage_found", "target": 10},
	{"id": &"forage_150", "name": "Lives Off the Land", "desc": "Pick 150 forage spots.", "tier": &"gold", "icon": &"basket", "stat": "forage_found", "target": 150},
	{"id": &"truffles_5", "name": "Truffle Pig", "desc": "Dig up 5 truffles.", "tier": &"silver", "icon": &"basket", "stat": "truffles_found", "target": 5},
	# Farm: flower kinds, the well, sprinklers
	{"id": &"rare_flowers_50", "name": "Flower Snob", "desc": "Harvest 50 flowers that are not daisies.", "tier": &"silver", "icon": &"flower", "stat": "rare_flowers", "target": 50},
	{"id": &"well_25", "name": "Well, Well, Well", "desc": "Refill your watering can 25 times.", "tier": &"bronze", "icon": &"drop", "stat": "well_refills", "target": 25},
	{"id": &"sprinkler_200", "name": "Lazy Gardener", "desc": "Let your sprinklers water 200 plants.", "tier": &"silver", "icon": &"drop", "stat": "sprinkler_waters", "target": 200},
	# Home: furniture, the storage chest
	{"id": &"furniture_8", "name": "Interior Decorator", "desc": "Buy 8 pieces of furniture.", "tier": &"silver", "icon": &"house", "stat": "furniture_bought", "target": 8},
	{"id": &"chest_200", "name": "Flower Hoarder", "desc": "Put 200 flowers in your storage chest.", "tier": &"bronze", "icon": &"sack", "stat": "chest_flowers_stored", "target": 200},
	# Raid: thieves in your fields, his village as a target
	{"id": &"thieves_20", "name": "Stop, Thief!", "desc": "Stop 20 flower thieves.", "tier": &"silver", "icon": &"shield", "stat": "thieves_stopped", "target": 20},
	{"id": &"wreck_15", "name": "Urban Renewal", "desc": "Wreck 15 buildings in his village.", "tier": &"gold", "icon": &"hammer", "stat": "blue_buildings_wrecked", "target": 15},
	# Rival: ambushes indoors, the new bosses
	{"id": &"ambush_3", "name": "Nice Try, Neighbor", "desc": "Win 3 of his indoor ambushes.", "tier": &"silver", "icon": &"door", "stat": "ambushes_won", "target": 3},
	{"id": &"new_bosses_3", "name": "Boss Collector", "desc": "Beat 3 of the new blood moon bosses.", "tier": &"gold", "icon": &"bloodmoon", "stat": "new_bosses_beaten", "target": 3},
	# Arms: traps, walls, the guard snail, arrows
	{"id": &"traps_50", "name": "It's a Trap!", "desc": "Catch 50 enemies in your traps.", "tier": &"silver", "icon": &"trap", "stat": "traps_sprung", "target": 50},
	{"id": &"walls_30", "name": "Great Wall of Shroom", "desc": "Place 30 wall pieces.", "tier": &"bronze", "icon": &"castle", "stat": "walls_placed", "target": 30},
	{"id": &"snail_25", "name": "Slow and Deadly", "desc": "Your guard snail knocks out 25 enemies.", "tier": &"gold", "icon": &"snail", "stat": "snail_kos", "target": 25},
	{"id": &"arrows_200", "name": "Fletcher", "desc": "Whittle 200 arrows.", "tier": &"bronze", "icon": &"target", "stat": "arrows_crafted", "target": 200},
	# Town: quests, the shops behind the sign
	{"id": &"quests_15", "name": "Local Hero", "desc": "Finish 15 quests for the town.", "tier": &"gold", "icon": &"check", "stat": "quests_done", "target": 15},
	{"id": &"town_buys_10", "name": "Big Spender", "desc": "Buy 10 things in town.", "tier": &"bronze", "icon": &"coins", "stat": "town_purchases", "target": 10},
	# --- v0.12: a deeper game. The stats come from the v0.12 streams (the brief's table in
	# docs/swarm/BRIEF_v11.md; docs/swarm/v11-skill.md lists which stream bumps what). ---
	# Skill: levels and techniques (scenes/skills)
	{"id": &"skill_levels_10", "name": "Quick Learner", "desc": "Gain 10 skill levels.", "tier": &"bronze", "icon": &"book", "stat": "skill_levels", "target": 10},
	{"id": &"skill_levels_100", "name": "Lifelong Learner", "desc": "Gain 100 skill levels.", "tier": &"gold", "icon": &"book", "stat": "skill_levels", "target": 100},
	{"id": &"skill_max", "name": "Master of One", "desc": "Reach level 10 in a skill.", "tier": &"gold", "icon": &"star", "stat": "best_skill_level", "target": 10},
	{"id": &"techniques_12", "name": "Jack of All Trades", "desc": "Learn 12 skill techniques in one game.", "tier": &"platinum", "icon": &"cards", "stat": "best_techniques", "target": 12},
	# Season: the calendar and the weather
	{"id": &"seasons_4", "name": "Four Seasons", "desc": "Live through 4 seasons.", "tier": &"bronze", "icon": &"sun", "stat": "seasons_seen", "target": 4},
	{"id": &"seasons_20", "name": "Old Almanac", "desc": "Live through 20 seasons.", "tier": &"silver", "icon": &"hourglass", "stat": "seasons_seen", "target": 20},
	{"id": &"storms_5", "name": "Storm Chaser", "desc": "Get through 5 storms.", "tier": &"silver", "icon": &"bolt", "stat": "storms_survived", "target": 5},
	# Craft: the workbench and the cooking pot
	{"id": &"crafted_10", "name": "Handy", "desc": "Craft 10 things.", "tier": &"bronze", "icon": &"hammer", "stat": "items_crafted", "target": 10},
	{"id": &"crafted_100", "name": "Workshop Wizard", "desc": "Craft 100 things.", "tier": &"gold", "icon": &"hammer", "stat": "items_crafted", "target": 100},
	{"id": &"meals_10", "name": "Home Cooking", "desc": "Cook 10 meals.", "tier": &"bronze", "icon": &"pot", "stat": "meals_cooked", "target": 10},
	{"id": &"meals_75", "name": "Head Chef", "desc": "Cook 75 meals.", "tier": &"gold", "icon": &"pot", "stat": "meals_cooked", "target": 75},
	# Wild: rocks, creatures, the mine, the ruins
	{"id": &"rocks_25", "name": "Rock Solid", "desc": "Mine 25 rocks.", "tier": &"bronze", "icon": &"pickaxe", "stat": "rocks_mined", "target": 25},
	{"id": &"rocks_300", "name": "Quarry Master", "desc": "Mine 300 rocks.", "tier": &"gold", "icon": &"pickaxe", "stat": "rocks_mined", "target": 300},
	{"id": &"creatures_20", "name": "Pest Control", "desc": "Beat 20 meadow creatures.", "tier": &"bronze", "icon": &"bug", "stat": "creatures_beaten", "target": 20},
	{"id": &"creatures_150", "name": "Top of the Food Chain", "desc": "Beat 150 meadow creatures.", "tier": &"gold", "icon": &"bug", "stat": "creatures_beaten", "target": 150},
	{"id": &"depth_5", "name": "Going Down", "desc": "Go down 5 floors of the mine.", "tier": &"silver", "icon": &"pickaxe", "stat": "mine_depth", "target": 5},
	{"id": &"depth_30", "name": "Bottom Dweller", "desc": "Go down 30 floors of the mine.", "tier": &"gold", "icon": &"gem", "stat": "mine_depth", "target": 30},
	{"id": &"relics_3", "name": "Dig Site", "desc": "Dig up 3 relics.", "tier": &"silver", "icon": &"trophy", "stat": "relics_found", "target": 3},
	# Gear: loot and equipment
	{"id": &"gear_10", "name": "Dressed to Kill", "desc": "Find 10 pieces of gear.", "tier": &"bronze", "icon": &"shield", "stat": "gear_found", "target": 10},
	{"id": &"rare_gear_5", "name": "Shiny!", "desc": "Find 5 pieces of rare or better gear.", "tier": &"silver", "icon": &"gem", "stat": "rare_gear_found", "target": 5},
	{"id": &"rare_gear_25", "name": "Treasure Hunter", "desc": "Find 25 pieces of rare or better gear.", "tier": &"gold", "icon": &"crown", "stat": "rare_gear_found", "target": 25},
	# Folk: gifts, friends, the feud's story
	{"id": &"gifts_10", "name": "Thoughtful", "desc": "Give 10 gifts.", "tier": &"bronze", "icon": &"gift", "stat": "gifts_given", "target": 10},
	{"id": &"gifts_60", "name": "Spore Santa", "desc": "Give 60 gifts.", "tier": &"gold", "icon": &"gift", "stat": "gifts_given", "target": 60},
	{"id": &"friends_3", "name": "The Good Kind of Neighbor", "desc": "Make 3 friends.", "tier": &"silver", "icon": &"heart", "stat": "friends_made", "target": 3},
	{"id": &"friends_12", "name": "Everybody's Buddy", "desc": "Make 12 friends.", "tier": &"gold", "icon": &"heart", "stat": "friends_made", "target": 12},
	{"id": &"story_6", "name": "The Whole Story", "desc": "Unlock 6 chapters of the feud's story.", "tier": &"gold", "icon": &"book", "stat": "story_chapters", "target": 6},
	# Ranch: animals and what they make
	{"id": &"products_20", "name": "Farm Fresh", "desc": "Collect 20 animal products.", "tier": &"bronze", "icon": &"paw", "stat": "products_collected", "target": 20},
	{"id": &"products_250", "name": "Ranch Tycoon", "desc": "Collect 250 animal products.", "tier": &"gold", "icon": &"paw", "stat": "products_collected", "target": 250},
	{"id": &"animals_4", "name": "Petting Zoo", "desc": "Own 4 animals.", "tier": &"silver", "icon": &"paw", "stat": "animals_owned", "target": 4},
]

static var _by_id: Dictionary = {}
## path -> Texture2D (kept alive: a texture loaded inside a draw call and then
## dropped would be freed before it is rendered).
static var _icons: Dictionary = {}


static func all() -> Array[Dictionary]:
	return MEDALS


static func get_medal(id: StringName) -> Dictionary:
	if _by_id.is_empty():
		for medal in MEDALS:
			_by_id[medal.id] = medal
	return _by_id.get(StringName(id), {})


static func size() -> int:
	return MEDALS.size()


## Unlock threshold for a medal (0 = event only / no counter).
static func get_target(medal: Dictionary) -> int:
	match String(medal.get("dynamic", "")):
		"weapons":
			return WeaponCatalog.all().size()
		"buildings":
			return BuildingCatalog.all().size()
		"guns":
			return WeaponCatalog.all().filter(func(w: WeaponData) -> bool: return w.kind == WeaponData.Kind.GUN).size()
		"fish":  # v0.10: every real fish in the pond (no boot, no treasure)
			return GameConfig.FISH_KINDS.values().filter(func(f: Dictionary) -> bool: return not (f.rarity in GameConfig.FISH_NOT_FISH)).size()
	return int(medal.get("target", 0))


static func tier_color(tier: StringName) -> Color:
	return TIER_INFO.get(tier, TIER_INFO[&"bronze"]).color


static func tier_name(tier: StringName) -> String:
	return TIER_INFO.get(tier, TIER_INFO[&"bronze"]).name


static func tier_points(tier: StringName) -> int:
	return int(TIER_INFO.get(tier, TIER_INFO[&"bronze"]).points)


## The badge picture, or null if the art tool has not made it (MedalBadge then draws one).
static func get_icon(medal: Dictionary) -> Texture2D:
	var path := "%s%s_%s.png" % [ICON_DIR, medal.get("tier", &"bronze"), medal.get("icon", &"star")]
	if not _icons.has(path):
		_icons[path] = load(path) as Texture2D if ResourceLoader.exists(path) else null
	return _icons[path]
