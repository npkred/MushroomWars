extends RefCounted
## v0.12 SKILL: the skill catalog (8 skills, 24 choices of 2), the level math, xp from the
## Events bus (off in scripted runs, player-only kinds, every contract kind of the brief),
## level bonuses (stat mods + hooks), techniques (pending, choose once, mods, every special
## effect with pinned rolls), the save round trip, the skills screen + chip, the new goals'
## availability and a medal for every v0.12 stat.

const CONTRACT_KINDS := ["weather_day", "craft", "cook", "eat", "mine", "creature", "explore", "equip", "loot",
	"gift", "friend", "story", "ranch", "pet"]
const CONTRACT_STATS := ["seasons_seen", "storms_survived", "items_crafted", "meals_cooked", "rocks_mined",
	"creatures_beaten", "mine_depth", "relics_found", "gear_found", "rare_gear_found", "gifts_given",
	"friends_made", "story_chapters", "products_collected", "animals_owned", "skill_levels"]
const KNOWN_STATS := ["damage", "attack_cooldown", "max_hp", "dodge_cooldown", "knockback", "crit_chance",
	"crit_damage", "golden_chance", "move_speed", "growth", "defense_damage", "trap_damage", "arrow_capacity",
	"fish_zone", "fish_bite_time", "forage_reward", "quest_reward"]


func run(t) -> void:
	var gs: Node = t.root.get_node("GameState")
	var events: Node = t.root.get_node("Events")
	var arcade: Node = t.root.get_node("Arcade")
	var medals: Node = t.root.get_node("Medals")
	var progress: Node = t.root.get_node("Progress")
	var catalog = load("res://data/skills/skill_catalog.gd")
	await t.new_game()
	var main: Node = t.root.get_node("Main")
	var director = main.get_node("Skills")
	var effects = director.effects
	var screen = director.screen
	var chip = director.chip
	var player = t.get_first_node_in_group("player")

	# --- Catalog -------------------------------------------------------------------------------
	var skills: Array = catalog.ids()
	t.check(skills.size() == 8 and skills.has(&"farming") and skills.has(&"charm"), "eight skills")
	var ids := {}
	var catalog_ok := true
	for tech in catalog.TECHNIQUES:
		ids[tech.id] = true
		if String(tech.name) == "" or String(tech.text) == "" or not (tech.has("mods") or tech.get("special", false)):
			catalog_ok = false
		for stat in tech.get("mods", {}):
			if not (String(stat) in KNOWN_STATS):
				catalog_ok = false
	var choices_ok := true
	for skill in skills:
		for level in GameConfig.SKILL_TECH_LEVELS:
			if catalog.get_choices(skill, level).size() != 2:
				choices_ok = false
	t.check(ids.size() == catalog.TECHNIQUES.size() and ids.size() == 48 and catalog_ok, "48 techniques, unique, each does something")
	t.check(choices_ok, "every skill offers 2 techniques at levels 3, 6 and 10")
	var total := 0
	for need in GameConfig.SKILL_XP_TABLE:
		total += need
	t.check(GameConfig.SKILL_XP_TABLE.size() == GameConfig.SKILL_MAX_LEVEL - 1 and catalog.xp_for_level(GameConfig.SKILL_MAX_LEVEL) == total,
		"the xp table reaches the top level")
	t.check(catalog.level_for_xp(0) == 1 and catalog.level_for_xp(14) == 1 and catalog.level_for_xp(15) == 2
		and catalog.level_for_xp(total) == 10 and catalog.level_for_xp(total * 3) == 10, "levels from xp")
	t.check(catalog.level_progress(20) == Vector2i(5, 30) and catalog.level_progress(total) == Vector2i.ZERO, "progress inside a level")
	var kinds_ok := true
	for kind in CONTRACT_KINDS:
		if not GameConfig.SKILL_XP_SOURCES.has(StringName(kind)) or not catalog.has_skill(GameConfig.SKILL_XP_SOURCES[StringName(kind)][0]):
			kinds_ok = false
	t.check(kinds_ok, "every progress kind of the v0.12 streams feeds a skill")

	# --- A new game: nothing saved, nothing earned in scripted runs -----------------------------
	t.check(director.is_in_group("skills_director") and not director.is_live(), "skills are off in scripted runs")
	events.progress_made.emit(&"fish", 3)
	events.player_hit_landed.emit(player, 5, false)
	chip.refresh()
	screen._refresh()
	t.check(not gs.extras.has("skill") and gs.get_skill_xp(&"fishing") == 0, "nothing earned, nothing written")
	t.check(gs.get_skill_level(&"farming") == 1 and gs.get_skill_level(&"nonsense") == 1 and gs.has_method("get_skill_level"),
		"GameState.get_skill_level() starts at 1")
	t.check(gs.get_skill_level_mods().is_empty() and not arcade.has_state(&"skill_levels") and chip.text == "", "level 1: no bonus, no chip")

	# --- Xp from the bus --------------------------------------------------------------------------
	director.enabled_override = true
	director.roll_override = 1.0  # no lucky rolls until we ask for them
	var ups: Array = []
	var on_up := func(skill: StringName, level: int) -> void: ups.append([skill, level])
	events.skill_level_up.connect(on_up)
	var levels_before: int = medals.get_stat("skill_levels")
	events.progress_made.emit(&"fish", 1)
	t.check(gs.get_skill_xp(&"fishing") == 16 and gs.get_skill_level(&"fishing") == 2 and ups == [[&"fishing", 2]], "a catch: 16 fishing xp, level 2")
	t.check(medals.get_stat("skill_levels") == levels_before + 1 and medals.get_stat("best_skill_level") >= 2, "level-ups count for the medals")
	events.fish_caught.emit(&"perch", 5, true, Vector2.ZERO)
	t.check(gs.get_skill_xp(&"fishing") == 16 + GameConfig.SKILL_XP_BIG_FISH, "a BIG catch counts extra")
	events.progress_made.emit(&"plant", 1)
	await t.wait_frames(2)
	t.check(gs.get_skill_xp(&"farming") == 0, "planting by helpers earns nothing (the player is not busy)")
	player.play_action(&"plant", player.global_position, 0.3)
	events.progress_made.emit(&"plant", 1)
	events.progress_made.emit(&"harvest", 2)
	await t.wait_frames(2)
	t.check(gs.get_skill_xp(&"farming") == 3, "your own planting and harvesting do")
	await t.wait_sec(0.4)
	director.player_check = false
	events.progress_made.emit(&"sell", 55)
	events.progress_made.emit(&"sell", 55)
	t.check(gs.get_skill_xp(&"charm") == 11, "selling: a tenth of a point per coin, fractions carried")
	events.progress_made.emit(&"sell", 5000)
	t.check(gs.get_skill_xp(&"charm") == 36, "one report is capped")
	events.player_hit_landed.emit(player, 5, false)
	t.check(gs.get_skill_xp(&"combat") == GameConfig.SKILL_XP_HIT, "a hit is combat xp")
	events.building_built.emit("VillageSite1", &"hut")
	t.check(gs.get_skill_xp(&"woodcraft") == 15, "building is woodcraft xp")
	for kind in ["mine", "cook", "ranch", "gift"]:
		events.progress_made.emit(StringName(kind), 1)
	await t.wait_frames(2)
	t.check(gs.get_skill_xp(&"mining") == 6 and gs.get_skill_xp(&"cooking") == 12 and gs.get_skill_xp(&"husbandry") == 8
		and gs.get_skill_xp(&"charm") == 46, "mining, cooking, husbandry and charm earn from the other streams' reports")

	# --- Level bonuses ------------------------------------------------------------------------------
	director.add_xp(&"combat", catalog.xp_for_level(5))
	t.check(gs.get_skill_level(&"combat") == 5 and is_equal_approx(arcade.modify(100.0, &"damage"), 108.0), "combat level 5: +8% damage")
	director.add_xp(&"farming", catalog.xp_for_level(4))
	t.check(is_equal_approx(arcade.modify(1.0, &"growth"), 1.06), "farming level 4: +6% growth")
	t.check(director.bonus_text(&"combat").contains("8%"), "the bonus text carries the number")
	var base_reward: int = 100
	director.add_xp(&"charm", catalog.xp_for_level(3))
	t.check(gs.get_quest_reward(base_reward) == 106 and is_equal_approx(gs.get_skill_sale_bonus(), 0.02), "charm level 3: quests +6%, sales +2%")
	var coins: int = gs.coins
	events.progress_made.emit(&"sell", 200)
	t.check(gs.coins > coins and gs.coins == coins + roundi(200 * gs.get_skill_sale_bonus()), "the sale tip is paid")

	# --- Techniques: pending, choosing ------------------------------------------------------------------
	var pending: Array = director.get_pending()
	t.check(pending.size() == 3 and director.has_pending(&"combat") and not director.has_pending(&"fishing"), "level 3 skills wait for a choice")
	chip.refresh()
	t.check(chip.text.contains("3"), "the chip counts the waiting choices")
	t.check(director.get_choice_problem(&"second_wind") != "" and not director.choose(&"second_wind"), "a level 6 technique is locked at level 5")
	var hp_before: int = gs.get_player_max_hp()
	var chosen: Array = []
	var on_chosen := func(skill: StringName, id: StringName) -> void: chosen.append([skill, id])
	events.technique_chosen.connect(on_chosen)
	t.check(director.choose(&"thick_cap") and gs.has_technique(&"thick_cap") and chosen == [[&"combat", &"thick_cap"]], "Thick Cap is learned")
	t.check(gs.get_player_max_hp() == hp_before + 25 and player.health.max_health == hp_before + 25, "+25 max health, on the player too")
	t.check(not director.choose(&"sharp_eye") and not gs.has_technique(&"sharp_eye") and not director.has_pending(&"combat"),
		"the other option is gone for the run")
	t.check(medals.get_stat("best_techniques") >= 1, "techniques count for the medal")

	# --- Technique effects (rolls pinned to succeed) ----------------------------------------------------------
	director.roll_override = 0.0
	for skill in skills:
		director.add_xp(skill, total)
	t.check(gs.get_skill_level(&"mining") == 10 and director.get_pending().size() == 8 * 3 - 1, "everything at level 10: 23 choices wait")
	for id in [&"green_thumb", &"morning_dew", &"golden_touch", &"second_wind", &"finisher", &"lumberjack", &"trapper",
			&"scrap_saver", &"steady_hand", &"fish_market", &"trophy_hunter", &"stone_mason", &"gem_eye", &"mother_lode",
			&"hearty_meals", &"second_helping", &"full_belly", &"full_baskets", &"market_stall", &"golden_fleece",
			&"haggler", &"regift", &"folk_hero"]:
		director.choose(id)
	t.check(director.get_pending().is_empty() and gs.get_techniques().size() == 24, "24 techniques learned, nothing pending")
	t.check(is_equal_approx(arcade.modify(2.0, &"crit_damage"), 2.5) and is_equal_approx(arcade.modify(1.0, &"trap_damage"), 1.4),
		"technique stat mods stack into the Arcade")
	# Farming
	t.check(is_equal_approx(gs.get_golden_chance(), GameConfig.GOLDEN_FLOWER_CHANCE + 0.06) or gs.golden_chance_override >= 0.0,
		"Green Thumb raises the golden chance")
	coins = gs.coins
	events.golden_flower_harvested.emit(Vector2.ZERO, 12)
	t.check(gs.coins == coins + 12, "Golden Touch: golden flowers pay double")
	# Woodcraft
	var wood: int = gs.wood
	var wood_xp: int = gs.get_skill_xp(&"woodcraft")
	gs.add_wood(6)
	t.check(gs.wood == wood + 6 + GameConfig.SKILL_LUMBERJACK_WOOD + 1, "Lumberjack +2 and the level's bonus log")
	gs.add_wood(-20)
	await t.wait_frames(2)
	t.check(gs.wood == wood + 9 - 20 + 5 and gs.get_skill_xp(&"woodcraft") == wood_xp, "Scrap Saver: a quarter of spent wood comes back")
	# Fishing
	coins = gs.coins
	events.fish_caught.emit(&"perch", 10, true, Vector2.ZERO)
	t.check(gs.coins == coins + 15, "Fish Market +50% and Trophy Hunter +100% on a BIG catch")
	# Combat
	player.health.take_damage(40)
	var hp: int = player.health.current_health
	effects.on_player_ko()
	t.check(player.health.current_health == hp + GameConfig.SKILL_SECOND_WIND_HEAL, "Second Wind heals on a knockout")
	# Mining
	director.state()["rocks"] = GameConfig.SKILL_MOTHER_LODE_EVERY - 1
	events.progress_made.emit(&"mine", 1)
	t.check(gs.get_item_count(&"stone") == 2 and gs.get_item_count(&"crystal") == 2, "a rock: Stone Mason + level stone, Gem Eye + Mother Lode crystals")
	# Cooking
	gs.add_item(&"meal_stew", 1)
	events.progress_made.emit(&"cook", 1)
	await t.wait_frames(2)
	t.check(gs.get_item_count(&"meal_stew") == 2, "Second Helping: a second portion of what was cooked")
	hp = player.health.current_health
	var max_hp: int = player.health.max_health
	events.progress_made.emit(&"eat", 1)
	t.check(player.health.max_health == max_hp + GameConfig.SKILL_FULL_BELLY_MAX_HP, "Full Belly: +30 max health")
	t.check(player.health.current_health >= hp + 18 + GameConfig.SKILL_HEARTY_MEALS_HEAL, "eating heals (level + Hearty Meals)")
	# Husbandry
	coins = gs.coins
	gs.add_item(&"honey", 1)
	events.progress_made.emit(&"ranch", 1)
	await t.wait_frames(2)
	t.check(gs.coins == coins + 9 + 5 + 12 and gs.get_item_count(&"honey") == 2, "a product: level coins + Market Stall + Golden Fleece, and Full Baskets doubles it")
	# Charm
	gs.add_item(&"gift_test", 1)
	gs.take_item(&"gift_test", 1)
	events.progress_made.emit(&"gift", 1)
	await t.wait_frames(2)
	t.check(gs.get_item_count(&"gift_test") == 1, "Regifter: the gift comes back")
	coins = gs.coins
	events.progress_made.emit(&"friend", 1)
	t.check(gs.coins == coins + GameConfig.SKILL_FOLK_HERO_COINS, "Folk Hero: a new friend pays")
	# Dawn: Morning Dew (and Full Belly ends)
	var plot = t.get_nodes_in_group("red_plot")[0]
	plot.spots[0].plant()
	plot.spots[1].plant()
	effects._on_day_started(2)
	t.check(plot.spots[0].water > 0.0 and plot.spots[1].water > 0.0, "Morning Dew waters what is growing at dawn")
	gs.day_number += 1
	director.apply_mods()
	t.check(player.health.max_health == max_hp, "Full Belly ends with the day")
	gs.day_number -= 1

	# --- Save round trip, then a reset ---------------------------------------------------------------------
	var saved: Dictionary = JSON.parse_string(JSON.stringify(gs.to_save_dict()))
	gs.from_save_dict(saved)
	director.sync()
	t.check(gs.get_skill_level(&"combat") == 10 and gs.has_technique(&"thick_cap") and gs.get_techniques().size() == 24
		and is_equal_approx(arcade.modify(2.0, &"crit_damage"), 2.5), "levels, picks and mods survive a save")
	director.enabled_override = false
	director.roll_override = -1.0
	director.player_check = true
	events.skill_level_up.disconnect(on_up)
	events.technique_chosen.disconnect(on_chosen)

	# --- Bulk Sower, the screen and the chip in a fresh game -------------------------------------------------
	await t.new_game()
	main = t.root.get_node("Main")
	director = main.get_node("Skills")
	screen = director.screen
	chip = director.chip
	player = t.get_first_node_in_group("player")
	t.check(gs.get_skill_level(&"combat") == 1 and not arcade.has_state(&"skill_techniques") and not gs.extras.has("skill"), "a new game starts from level 1")
	director.enabled_override = true
	director.add_xp(&"farming", catalog.xp_for_level(3))
	screen._unhandled_input(_action(&"open_skills"))
	t.check(screen.is_open() and t.paused and screen.selected == &"farming", "L opens the skills screen on the skill with a choice")
	t.check(screen.buttons.size() == 8 + 6 and screen.buttons.has("skill_mining") and screen.buttons.has("tech_bulk_sower"), "8 skills and the picked skill's 6 techniques")
	await t.wait_frames(2)
	var focus: Control = t.root.gui_get_focus_owner()
	t.check(focus != null and String(focus.name) == "skill_farming", "the pad focus starts on the picked skill")
	screen._on_card(&"master_gardener")
	t.check(screen.armed == &"" and not gs.has_technique(&"master_gardener"), "a locked card does nothing")
	screen._on_card(&"bulk_sower")
	t.check(screen.armed == &"bulk_sower" and not gs.has_technique(&"bulk_sower"), "the first press arms the card")
	screen._on_card(&"bulk_sower")
	t.check(gs.has_technique(&"bulk_sower") and screen.buttons["tech_bulk_sower"].kind == &"chosen"
		and screen.buttons["tech_green_thumb"].kind == &"passed", "the second press learns it")
	screen._select(&"combat")
	t.check(screen.selected == &"combat" and screen.buttons.has("tech_thick_cap"), "picking another skill shows its techniques")
	screen._unhandled_input(_action(&"open_skills"))
	t.check(not screen.is_open() and not t.paused and t.root.gui_get_focus_owner() == null, "L closes it and lets go of the focus")
	chip.refresh()
	t.check(chip.text == "", "no chip when nothing waits")
	# Bulk Sower: one seed by hand plants the whole field.
	plot = t.get_nodes_in_group("red_plot")[0]
	gs.coins = 100
	player.global_position = plot.spots[0].global_position + Vector2(24, 0)
	plot.spots[0].interact(player)
	await t.wait_frames(3)
	var seeded := 0
	for spot in plot.spots:
		if spot.stage == 1:
			seeded += 1
	t.check(seeded == plot.spots.size() and gs.coins == 100 - plot.spots.size() * GameConfig.SEED_COST, "Bulk Sower plants the whole field and pays every seed")
	await t.wait_sec(GameConfig.PLANT_SEC + 0.1)
	director.add_xp(&"farming", catalog.xp_for_level(6))
	director.choose(&"fat_blooms")
	director.player_check = false
	director.roll_override = 0.0
	var flowers: int = gs.flowers
	events.progress_made.emit(&"harvest", 2)
	t.check(gs.flowers == flowers + 1, "Fat Blooms: +1 flower")
	director.roll_override = -1.0
	director.player_check = true
	director.enabled_override = false

	# --- Goals and medals -----------------------------------------------------------------------------------
	var goals_ok := true
	var goal_kinds := {}
	for g in GoalCatalog.DAY_GOALS + GoalCatalog.NIGHT_GOALS:
		goal_kinds[String(g.kind)] = g
		var made: Dictionary = GoalCatalog.make_goal(g, 6)
		if int(made.target) < 1 or int(made.reward) < 1 or String(made.text).contains("%d"):
			goals_ok = false
	for kind in ["skill_up", "mine", "creature", "craft", "cook", "eat", "ranch", "pet", "gift", "loot"]:
		if not goal_kinds.has(kind) or String(goal_kinds[kind].get("needs", "")) == "":
			goals_ok = false
	t.check(goals_ok, "the v0.12 goals exist and each needs its feature")
	t.check(progress._is_available(goal_kinds["skill_up"], 5), "the skill goal is offered (skills are in)")
	t.check(not progress._is_available(goal_kinds["ranch"], 5), "the ranch goal waits until you have a ranch")
	gs.get_extra(&"ranch")["pen"] = 1
	t.check(progress._is_available(goal_kinds["ranch"], 5), "...then it is offered")
	gs.extras.erase("ranch")
	var wild: Node = main.get_node("Overworld/YSort/Wild")
	t.check(progress._is_available(goal_kinds["mine"], 5) == (wild.get_script() != null), "the mining goal follows the Wild slot")
	var by_stat := {}
	for medal in MedalCatalog.all():
		by_stat[String(medal.get("stat", ""))] = true
	var stats_ok := true
	for stat in CONTRACT_STATS + ["best_techniques", "best_skill_level"]:
		if not by_stat.has(stat):
			stats_ok = false
	t.check(stats_ok, "a medal for every v0.12 stat")
	t.check(MedalCatalog.get_medal(&"perks_5").stat == "best_techniques" and not by_stat.has("best_perks"), "Perk Hoarder became a technique medal")
	medals.bump("rocks_mined", 25)
	t.check(medals.is_unlocked(&"rocks_25"), "a v0.12 medal unlocks from its counter")


func _action(action: StringName) -> InputEventAction:
	var ev := InputEventAction.new()
	ev.action = action
	ev.pressed = true
	return ev
