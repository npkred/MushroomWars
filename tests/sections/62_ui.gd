extends RefCounted
## v0.7 U1 UI: the shop (tabs, buying, a locked gun says no, equipping, upgrades),
## the build menu (cards filtered by lot, building, the upgrade panel), the Town Hall
## menu (opens from its event, upgrades the village, lists unlocks), the HUD widgets
## (ammo + reload, hotbar, wave badge, village chips, building alerts), the settings
## panel (volume sliders, mute) and menu_visibility_changed for every menu.
## No class names that use autoloads here (see smoke_test.gd).


func run(t) -> void:
	var events: Node = t.root.get_node("Events")
	var gs: Node = t.root.get_node("GameState")
	var audio: Node = t.root.get_node("Audio")
	await t.new_game()
	var main: Node = t.current_scene
	var vis: Array = []
	var on_vis := func(open: bool) -> void: vis.append(open)
	events.menu_visibility_changed.connect(on_vis)

	print("  shop")
	var shop: Node = main.get_node("ShopMenu")
	gs.coins = 500
	gs.village_level = 1
	events.open_shop_requested.emit()
	await t.wait_frames(2)
	t.check(shop.visible and t.paused, "the shop opens and pauses the game")
	t.check(vis == [true], "opening a menu emits menu_visibility_changed(true)")
	t.check(shop.get_card(&"pistol") != null and shop.get_card(&"sword") == null, "the Guns tab shows gun cards only")
	var rifle = shop.get_card(&"rifle")
	t.check(rifle != null and rifle.get_state() == &"locked" and String(rifle.spec.get("lock", "")).contains("3"),
			"a gun above the Town Hall level is locked (TOWN HALL LV 3)")
	var coins := int(gs.coins)
	shop._on_card_pressed(rifle)
	t.check(not gs.owns_weapon(&"rifle") and gs.coins == coins, "pressing a locked gun buys nothing")
	var pistol_cost: int = WeaponCatalog.get_by_id(&"pistol").cost
	shop._on_card_pressed(shop.get_card(&"pistol"))
	t.check(gs.owns_weapon(&"pistol") and gs.coins == coins - pistol_cost and gs.equipped_weapon == &"pistol",
			"buying a gun pays for it and puts it in your hands")
	t.check(shop.get_card(&"pistol").get_state() == &"equipped", "the card shows IN HAND")
	gs.coins = 0
	shop._refresh()
	var shotgun = shop.get_card(&"shotgun")
	shop._on_card_pressed(shotgun)
	t.check(not gs.owns_weapon(&"shotgun"), "not enough coins: no gun")
	shop.select_tab(&"melee")
	t.check(shop.get_card(&"sword") != null and shop.get_card(&"pistol") == null, "tabs switch the cards")
	shop._on_card_pressed(shop.get_card(&"fists"))
	t.check(gs.equipped_weapon == &"fists", "an owned weapon's card equips it")
	shop.select_tab(&"farm")
	gs.coins = 500
	shop._refresh()
	var level: int = gs.get_upgrade_level(&"farm_fertilizer")
	shop._on_card_pressed(shop.get_card(&"farm_fertilizer"))
	t.check(gs.get_upgrade_level(&"farm_fertilizer") == level + 1, "upgrade cards buy the next level")
	shop.select_tab(&"town")
	t.check(shop.get_card(&"town_hall") != null, "the Town tab has the Town Hall")
	shop.close()
	t.check(not shop.visible and not t.paused and vis.back() == false, "closing unpauses and emits menu_visibility_changed(false)")

	print("  build menu")
	var bmenu: Node = main.get_node("BuildMenu")
	gs.coins = 500
	gs.wood = 100
	events.open_build_menu_requested.emit("VillageSite1")
	await t.wait_frames(2)
	t.check(bmenu.visible and t.paused and bmenu.mode == &"build", "an empty lot opens the build cards")
	var offered: Array = bmenu.get_offered_ids()
	t.check(offered.has(&"guard_hut") and offered.has(&"woodcutter_hut"), "a village lot offers the huts")
	var all_fit := true
	for id in offered:
		all_fit = all_fit and BuildingCatalog.get_by_id(id).lot_kind == &"village"
	t.check(all_fit, "only village buildings on a village lot")
	bmenu.close()
	events.open_build_menu_requested.emit("DefenseSite1")
	await t.wait_frames(2)
	var defense: Array = bmenu.get_offered_ids()
	var only_defense := not defense.has(&"guard_hut")
	for id in defense:
		only_defense = only_defense and BuildingCatalog.get_by_id(id).lot_kind == &"defense"
	t.check(bmenu.visible and only_defense, "a defense lot offers defenses only")
	bmenu.close()
	events.open_build_menu_requested.emit("VillageSite1")
	await t.wait_frames(2)
	var wood := int(gs.wood)
	bmenu._on_card_pressed(bmenu.get_card(&"guard_hut"))
	t.check(gs.get_building_at("VillageSite1") != null and gs.wood == wood - 10, "a card builds the hut and pays wood too")
	await t.wait_sec(GameConfig.U1_BUILT_CLOSE_SEC + 0.3)
	t.check(not bmenu.visible and not t.paused, "the menu closes itself after BUILT!")
	var hut: BuildingData = BuildingCatalog.get_by_id(&"guard_hut")
	var old_max: int = hut.max_level
	var old_costs: Array[int] = hut.level_coin_costs
	var old_wood: Array[int] = hut.level_wood_costs
	hut.max_level = 3
	hut.level_coin_costs = [10, 20] as Array[int]
	hut.level_wood_costs = [2, 4] as Array[int]
	gs.village_level = 2
	events.open_build_menu_requested.emit("VillageSite1")
	await t.wait_frames(2)
	t.check(bmenu.visible and bmenu.mode == &"upgrade", "a built lot opens the upgrade panel")
	coins = int(gs.coins)
	bmenu._on_upgrade_pressed()
	t.check(gs.get_building_level("VillageSite1") == 2 and gs.coins == coins - 10, "UPGRADE raises the building level")
	bmenu._on_upgrade_pressed()
	t.check(gs.get_building_level("VillageSite1") == 2, "it can't outgrow the Town Hall")
	t.check(bmenu.upgrade_button.text.contains("3"), "the button offers the next level")
	bmenu.close()
	hut.max_level = old_max
	hut.level_coin_costs = old_costs
	hut.level_wood_costs = old_wood

	print("  town menu")
	var town: Node = main.get_node("TownMenu")
	vis.clear()
	events.open_town_menu_requested.emit()
	await t.wait_frames(2)
	t.check(town.visible and t.paused and vis == [true], "the Town Hall menu opens from its event")
	var unlocks: Array = town.get_unlocks(3)
	t.check(unlocks.any(func(u: Dictionary) -> bool: return u.name == WeaponCatalog.get_by_id(&"rifle").display_name),
			"it lists the guns the next level unlocks")
	gs.coins = 0
	town._refresh()
	town._on_upgrade_pressed()
	t.check(gs.village_level == 2, "no coins: no upgrade")
	var cost: Vector2i = gs.get_village_upgrade_cost()
	gs.coins = cost.x + 5
	gs.wood = cost.y + 5
	town._refresh()
	town._on_upgrade_pressed()
	t.check(gs.village_level == 3 and gs.coins == 5 and gs.wood == 5, "UPGRADE grows the village and pays")
	var key := InputEventAction.new()
	key.action = &"open_town"
	key.pressed = true
	town._unhandled_input(key)
	t.check(not town.visible and not t.paused and vis.back() == false, "T closes it again")
	town._unhandled_input(key)
	t.check(town.visible, "T opens it")
	town.close()

	print("  hud")
	var hud: Node = main.get_node("HUD")
	var card: Node = hud.get_node("%WeaponCard")
	gs.owned_weapons.append(&"shotgun")
	gs.equip_weapon(&"shotgun")
	await t.wait_frames(1)
	t.check(card.weapon != null and card.weapon.id == &"shotgun", "the weapon card follows the equipped gun")
	var want_slots: Array = []
	for id in WeaponCatalog.SLOTS:
		if gs.owns_weapon(id):
			want_slots.append(id)
	t.check(card.slots.map(func(w): return w.id) == want_slots and card.slots.size() <= 6, "the hotbar shows the owned guns in key order (max 6)")
	gs.equip_weapon(&"fists")
	await t.wait_frames(1)
	t.check(card.slots.size() == want_slots.size() + 1 and card.slots[-1].id == &"fists", "plus the melee weapon in your hand")
	gs.equip_weapon(&"shotgun")
	await t.wait_frames(1)
	events.ammo_changed.emit(&"shotgun", 2, 6, false)
	t.check(card.get_ammo(&"shotgun") == Vector2i(2, 6), "ammo_changed updates the ammo count")
	events.reload_started.emit(&"shotgun", 1.5)
	t.check(card.reloading and card.reload_sec == 1.5, "reload_started shows the reload bar")
	events.reload_finished.emit(&"shotgun")
	t.check(not card.reloading, "reload_finished hides it")
	var badge: Node = hud.get_node("%WaveBadge")
	t.check(not badge.visible, "no wave badge by day")
	events.wave_started.emit(1, 3, 4)
	events.enemy_knocked_out.emit(null, Vector2.ZERO, &"raider")
	t.check(badge.visible and badge.wave == 1 and badge.total == 3 and badge.left == 3, "wave_started shows WAVE 1/3; raider KOs count down")
	events.wave_cleared.emit(1, 3)
	t.check(badge.cleared == 1 and badge.flash_text.contains("CLEARED"), "wave_cleared flashes WAVE CLEARED")
	events.day_started.emit(gs.day_number)
	t.check(not badge.visible, "dawn hides the wave badge")
	events.village_level_changed.emit(4, true)
	t.check(hud.get_node("%VillageChip")._label.text == "LV 4", "village_level_changed updates the LV chip")
	events.population_changed.emit(0, 3, 6)
	var pop_chip: Node = hud.get_node("%PopulationChip")
	t.check(pop_chip.visible and pop_chip._label.text == "3/6", "population_changed shows the villagers chip")
	events.building_wrecked.emit("VillageSite1")
	var last: Node = hud.toast_box.get_child(hud.toast_box.get_child_count() - 1)
	t.check((last.get_child(0) as Label).text.contains("WRECKED"), "a wrecked building pops an alert")

	print("  pause + settings")
	vis.clear()
	hud._toggle_pause()
	t.check(t.paused and vis == [true], "pausing emits menu_visibility_changed(true)")
	hud.get_node("%SettingsButton").pressed.emit()
	var panel: Node = hud._popup_layer.get_child(0) if hud._popup_layer else null
	t.check(panel != null and panel.name == "SettingsPanel", "SETTINGS opens the settings panel")
	if panel:
		await t.wait_frames(1)
		var before: float = audio.get_volume(&"music")
		var was_muted: bool = audio.muted
		panel.set_volume(&"music", 0.25)
		t.check(is_equal_approx(audio.get_volume(&"music"), 0.25), "the music slider sets the music volume")
		panel.mute_button.pressed.emit()
		t.check(audio.muted != was_muted, "the sound button toggles mute")
		panel.mute_button.pressed.emit()
		panel.set_volume(&"music", before)
		t.check(is_equal_approx(audio.get_volume(&"music"), before) and audio.muted == was_muted, "settings restored")
		panel.close()
		await t.wait_frames(1)
	t.check(hud._popup_layer == null and t.paused, "BACK returns to the pause menu")
	hud._toggle_pause()
	t.check(not t.paused and vis.back() == false, "resuming emits menu_visibility_changed(false)")
	events.menu_visibility_changed.disconnect(on_vis)
