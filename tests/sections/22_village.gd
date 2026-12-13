extends RefCounted
## v0.7 V1 village: the Town Hall (board, art per level), villagers moving into
## homes, tax at dawn, hut levels (workers, speed, guns), armed guards and the
## Armory's night militia shooting, lots that open with the village level,
## building damage/wreck/repair, the blue village growing and save/load.

var _cues: Array = []
var _shots: Array = []
var _population: Array = []
var _blue_levels: Array = []
var _menu_opened := false
var _build_menu_site := ""


func run(t) -> void:
	await t.new_game()
	var gs: Node = t.root.get_node("GameState")
	var tm: Node = t.root.get_node("TimeManager")
	var sm: Node = t.root.get_node("SaveManager")
	var ev: Node = t.root.get_node("Events")
	ev.sfx_cue.connect(func(kind: StringName, _at: Vector2) -> void: _cues.append(kind))
	ev.gun_fired.connect(func(id: StringName, _at: Vector2, team: int) -> void: _shots.append([id, team]))
	ev.population_changed.connect(func(team: int, count: int, cap: int) -> void: _population.append([team, count, cap]))
	ev.blue_village_level_changed.connect(func(level: int) -> void: _blue_levels.append(level))
	ev.open_town_menu_requested.connect(func() -> void: _menu_opened = true)
	ev.open_build_menu_requested.connect(func(site_id: String) -> void: _build_menu_site = site_id)
	var ysort: Node = t.root.get_node("Main/Overworld/YSort")
	var village = ysort.get_node("RedVillage")
	var player = t.get_first_node_in_group("player")
	await t.wait_frames(3)

	# --- Town Hall -------------------------------------------------------------------
	var board = ysort.get_node("TownHallBoard")
	t.check(board.get_interact_prompt().contains("Town Hall"), "Town Hall board prompt")
	board.interact(player)
	t.check(_menu_opened, "E at the Town Hall board opens the town menu")
	_close_menus(t)
	t.check(ysort.get_node("RedHouseDoor").prompt.contains("Town Hall"), "your house is the Town Hall")
	var hall = t.get_first_node_in_group("red_house")
	t.check(_tex(hall.sprite).ends_with("/hd/house_red.png"), "Town Hall Lv 1 art")

	# --- Villagers ---------------------------------------------------------------------
	var beds: int = GameConfig.TOWN_HALL_HOUSING[0]
	t.check(gs.get_population() == beds and village.villagers.size() == beds,
		"the Town Hall houses the first villagers")
	gs.coins = 100000
	gs.wood = 10000
	t.check(gs.build("VillageSite1", &"mushroom_home"), "build a Mushroom Home")
	await t.wait_frames(2)
	var home: BuildingData = BuildingCatalog.get_by_id(&"mushroom_home")
	t.check(gs.get_population() == beds + home.housing and village.villagers.size() == beds + home.housing,
		"villagers move into the new home")
	t.check(not _population.is_empty() and _population[-1] == [GameConfig.Team.RED, beds + home.housing,
		gs.get_population_capacity()], "population_changed(RED, count, capacity)")
	var names := {}
	var looks := {}
	for v in village.villagers:
		names[v.display_name] = true
		looks[v.look_id] = true
	t.check(names.size() == village.villagers.size() and looks.size() >= 3, "villagers have names and varied looks")
	t.check(village.villagers[0].is_in_group("villager") and not village.villagers[0].is_in_group("red_helper"),
		"by day villagers are civilians (not targets)")
	village.villagers[0].say("Hello!")
	t.check(village.villagers[0].is_talking(), "villagers talk (speech bubble)")
	t.check(ysort.get_node("VillageSite1").get_node("LevelPips").visible, "level stars under buildings")

	# --- Tax at dawn -------------------------------------------------------------------
	var coins_before: int = gs.coins
	var tax: int = gs.get_dawn_tax()
	t.check(tax == gs.get_population() * GameConfig.TAX_PER_VILLAGER[0], "tax = villagers x tax per villager")
	tm.advance_phase()
	await t.wait_frames(2)
	_cues.clear()
	tm.advance_phase()
	await t.wait_frames(2)
	t.check(gs.coins >= coins_before + tax and _cues.has(&"tax_collected"), "villagers pay tax at dawn")

	# --- Lots unlock with the village level --------------------------------------------
	var lot7 = ysort.get_node("VillageSite7")
	var def3 = ysort.get_node("DefenseSite3")
	t.check(not lot7.is_unlocked() and _tex(lot7.sprite).ends_with("lot_locked_2.png"), "locked lot is roped off (Lv 2)")
	t.check(_tex(def3.sprite).ends_with("lot_defense_locked_2.png"), "locked defense lot looks different")
	t.check(_tex(ysort.get_node("DefenseSite1").sprite).ends_with("lot_defense.png"), "empty defense lot art")
	_build_menu_site = ""
	lot7.interact(player)
	t.check(_build_menu_site == "", "a locked lot doesn't open the build menu")
	t.check(not lot7.accepts(BuildingCatalog.get_by_id(&"armory")), "locked lot takes no building")
	t.check(gs.upgrade_village() and gs.village_level == 2, "(Town Hall Lv 2)")
	await t.wait_frames(2)
	t.check(lot7.is_unlocked() and _tex(lot7.sprite).ends_with("/hd/build_site.png"), "Lv 2 opens the new lot")
	t.check(_tex(hall.sprite).ends_with("house_red_lv2.png"), "the Town Hall looks fancier at Lv 2")
	t.check(not ysort.get_node("VillageSite8").is_unlocked(), "Lv 3 lot still locked")
	lot7.interact(player)
	t.check(_build_menu_site == "VillageSite7", "an open lot opens the build menu")
	_close_menus(t)

	# --- Hut levels: more workers, faster, guards with guns -----------------------------
	var farm_site = ysort.get_node("VillageSite2")
	t.check(gs.build("VillageSite2", &"farmhand_hut"), "build a farmhand hut")
	await t.wait_frames(2)
	t.check(farm_site.helpers.size() == 1, "Lv 1 hut: one farmhand")
	t.check(gs.upgrade_building("VillageSite2"), "upgrade the farmhand hut")
	await t.wait_frames(2)
	t.check(farm_site.helpers.size() == 2, "Lv 2 hut: two farmhands")
	t.check(_tex(farm_site.sprite).ends_with("hut_farmhand_lv2.png"), "Lv 2 hut art")
	_build_menu_site = ""
	farm_site.interact(player)
	t.check(_build_menu_site == "VillageSite2", "E on a building opens its upgrade panel")
	_close_menus(t)
	t.check(gs.upgrade_village() and gs.upgrade_building("VillageSite2"), "(Town Hall Lv 3, hut Lv 3)")
	await t.wait_frames(2)
	t.check(farm_site.helper.work_speed > 1.0, "Lv 3 hut: faster workers")
	t.check(_tex(hall.sprite).ends_with("house_red_lv3.png"), "Town Hall Lv 3 art")

	var guard_site = ysort.get_node("VillageSite4")
	t.check(gs.build("VillageSite4", &"guard_hut"), "build a guard hut")
	await t.wait_frames(2)
	t.check(guard_site.helper.gun == null or not guard_site.helper.gun.is_armed(), "Lv 1 guards fight with spears")
	t.check(gs.upgrade_building("VillageSite4"), "upgrade the guard hut")
	await t.wait_frames(2)
	var guard = guard_site.helper
	t.check(guard.gun != null and guard.gun.id == &"pistol", "Lv 2 guards carry pistols")

	# --- Armory: the night militia --------------------------------------------------------
	t.check(gs.build("VillageSite7", &"armory"), "build the Armory on the new lot")
	await t.wait_frames(2)
	var armory: BuildingData = BuildingCatalog.get_by_id(&"armory")
	var militia_wanted: int = mini(armory.militia_per_level[0], village.villagers.size())
	t.check(village.get_militia().is_empty(), "no militia by day")

	# Night: armed guards and militia shoot raiders.
	var neighbor = t.get_first_node_in_group("enemy")
	neighbor.set_physics_process(false)
	tm.advance_phase()
	await t.wait_frames(3)
	var militia: Array = village.get_militia()
	t.check(militia.size() == militia_wanted and militia_wanted > 0, "the Armory arms %d villagers at night" % militia_wanted)
	t.check(militia.size() > 0 and militia[0].gun.id == &"pistol" and militia[0].is_in_group("red_helper"),
		"militia carry guns and join the fight")
	var post: Vector2 = hall.global_position + guard.post_offset
	guard.global_position = post
	neighbor.global_position = post + Vector2(170, 0)
	var hp_before: int = neighbor.health.current_health
	_shots.clear()
	await t.wait_sec(1.2)
	var red_pistol := false
	for s in _shots:
		if s[0] == &"pistol" and s[1] == GameConfig.Team.RED:
			red_pistol = true
	t.check(red_pistol, "armed villagers fire RED pistol bullets (gun_fired)")
	t.check(neighbor.health.current_health < hp_before, "villager bullets hurt raiders")
	neighbor.global_position = Vector2(1155, 736)

	# --- Damage, wreck and repair ------------------------------------------------------
	var max_hp: int = farm_site.get_max_hp()
	farm_site.take_damage(int(max_hp * 0.5))
	t.check(farm_site.hp_bar.visible and farm_site.get_damage_look() > 0.0, "damaged building: HP bar + cracks")
	farm_site.take_damage(max_hp)
	await t.wait_frames(2)
	t.check(farm_site.is_wrecked() and _tex(farm_site.sprite).ends_with("hut_farmhand_ruin.png")
		and not farm_site.is_in_group("red_building"), "0 HP: wrecked (ruin art)")
	_cues.clear()
	tm.advance_phase()
	await t.wait_frames(3)
	t.check(not farm_site.is_wrecked() and farm_site.hp == max_hp and _cues.has(&"hammer"), "repaired at dawn (hammer)")
	t.check(village.get_militia().is_empty() and (militia.is_empty() or not militia[0].is_in_group("red_helper")),
		"militia go home at dawn")

	# --- The blue village grows --------------------------------------------------------
	var camp = ysort.get_node("BlueCamp")
	var level_before: int = camp.level
	gs.day_number = 8
	_blue_levels.clear()
	tm.advance_phase()
	await t.wait_frames(2)
	tm.advance_phase()
	await t.wait_frames(3)
	t.check(camp.level == gs.get_blue_village_level() and camp.level > level_before and _blue_levels.has(camp.level),
		"the blue village grows with the days (Lv %d)" % camp.level)
	var decor_wanted := 0
	for child in camp.get_children():
		if child.name.begins_with("Lv") and int(String(child.name).substr(2, 1)) <= camp.level:
			decor_wanted += 1
	t.check(decor_wanted > 0 and camp.get_decor_visible().size() == decor_wanted, "bigger blue camp (decor per level)")
	t.check(camp.villagers.size() == gs.get_blue_villager_count() and camp.villagers.size() > 0, "blue villagers by day")
	var visible_huts := 0
	for hut in camp.get_children():
		if hut.name.begins_with("Hut") and hut.visible:
			visible_huts += 1
	t.check(visible_huts >= camp.minions.size(), "a blue hut for every minion")

	# --- Save / load ----------------------------------------------------------------------
	var population: int = gs.get_population()
	t.check(sm.save_game(), "(save)")
	gs.reset()
	tm.reset()
	t.check(sm.load_game(), "(load)")
	t.change_scene_to_file("res://scenes/main/main.tscn")
	await t.wait_frames(6)
	ysort = t.root.get_node("Main/Overworld/YSort")
	village = ysort.get_node("RedVillage")
	t.check(gs.village_level == 3 and gs.get_building_level("VillageSite2") == 3, "village + hut levels load")
	t.check(village.villagers.size() == population, "villagers come back after loading")
	t.check(ysort.get_node("VillageSite2").helpers.size() == 2, "hut workers come back after loading")
	t.check(ysort.get_node("VillageSite7").get_building().id == &"armory", "Armory on the Lv 2 lot loads")
	sm.delete_save()


## Menus opened by interact() pause the tree: close them again.
static func _close_menus(t) -> void:
	for menu_name in ["BuildMenu", "TownMenu"]:
		var menu = t.root.get_node_or_null("Main/" + menu_name)
		if menu and menu.has_method("close"):
			menu.close()
	t.paused = false


static func _tex(sprite: Sprite2D) -> String:
	return sprite.texture.resource_path if sprite and sprite.texture else ""
