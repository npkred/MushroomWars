extends RefCounted
## v0.10 SAVE: three save slots (independent files, the last slot remembered in a
## settings file, slot 1 = GameConfig.SAVE_PATH), the slot cards on the title screen, and
## a mid-night save + load that restores the player (indoors too), the neighbor,
## MEGA BLUE's HP, the raid wave that was running and the HP of buildings, defenses and
## both houses. Waves are switched on for the load by un-pausing the Arcade for a moment.

const SLOT_SETTINGS := "user://test_save_slots.cfg"
const TITLE := "res://scenes/ui/title_screen/title_screen.tscn"
const MAIN := "res://scenes/main/main.tscn"


func run(t) -> void:
	var gs: Node = t.root.get_node("GameState")
	var sm: Node = t.root.get_node("SaveManager")
	_clean(sm)
	await _slots(t, gs, sm)
	await _slot_cards(t, gs, sm)
	await _mid_night(t, gs, sm)
	_clean(sm)


func _clean(sm: Node) -> void:
	for slot in range(1, GameConfig.SAVE_SLOTS + 1):
		sm.delete_save(slot)
	if FileAccess.file_exists(SLOT_SETTINGS):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(SLOT_SETTINGS))
	sm.settings_path = ""
	sm.current_slot = 1
	sm.clear_pending()


# --- Slots ---------------------------------------------------------------------------

func _slots(t, gs: Node, sm: Node) -> void:
	t.check(GameConfig.SAVE_SLOTS == 3 and sm.current_slot == 1 and sm.settings_path == "",
		"three slots; scripted runs start on slot 1 and remember nothing")
	t.check(sm.slot_path(1) == GameConfig.SAVE_PATH and sm.slot_path() == GameConfig.SAVE_PATH
		and sm.slot_path(2) != sm.slot_path(1) and sm.slot_path(3) != sm.slot_path(2), "slot 1 is the old save file")
	t.check(GameConfig.SAVE_VERSION == 11 and int(sm._migrate({"version": 10})["version"]) == 11
		and int(sm._migrate({"version": 1})["version"]) == 11, "save format v11; older saves migrate")
	# A settings file of our own, with another feature's section in it.
	var cfg := ConfigFile.new()
	cfg.set_value("audio", "master", 0.5)
	cfg.save(SLOT_SETTINGS)
	sm.settings_path = SLOT_SETTINGS

	await t.new_game()
	gs.coins = 111
	t.check(sm.save_game() and sm.has_save(1) and not sm.has_save(2), "saving on slot 1 writes only slot 1")
	sm.set_slot(2)
	gs.coins = 222
	gs.day_number = 3
	t.check(sm.save_game() and sm.has_save(2) and not sm.has_save(3), "saving on slot 2 writes slot 2")
	t.check(sm.peek_save(1).coins == 111 and sm.peek_save(2).coins == 222 and sm.peek_save(2).day == 3
		and sm.peek_save(1).day == 1 and sm.peek_save(2).slot == 2 and sm.peek_save(3).is_empty(), "each slot keeps its own run")
	t.check(sm.used_slots() == [1, 2] and sm.first_empty_slot() == 3 and sm.has_any_save(), "used and empty slots")
	cfg = ConfigFile.new()
	cfg.load(SLOT_SETTINGS)
	t.check(sm.read_slot_setting(SLOT_SETTINGS) == 2 and is_equal_approx(float(cfg.get_value("audio", "master", 0.0)), 0.5),
		"the last slot is remembered in the settings file (other sections stay)")

	# The run's patch and a load only touch the current slot.
	var slot1_text := FileAccess.get_file_as_string(sm.slot_path(1))
	gs.run_strikes = 2
	t.check(sm.patch_run() and FileAccess.get_file_as_string(sm.slot_path(1)) == slot1_text
		and sm.peek_save(2).strikes == 2 and sm.peek_save(1).strikes == 0, "patch_run patches the current slot only")
	sm.set_slot(1)
	t.check(sm.load_game() and gs.coins == 111 and gs.day_number == 1, "loading slot 1 brings slot 1's run back")
	sm.set_slot(2)
	t.check(sm.load_game() and gs.coins == 222 and gs.day_number == 3, "loading slot 2 brings slot 2's run back")
	sm.clear_pending()

	# An empty current slot: the title falls back to the slot saved last.
	sm.set_slot(3)
	t.check(not sm.has_save() and sm.use_best_slot() in [1, 2] and sm.has_save() and sm.read_slot_setting(SLOT_SETTINGS) == sm.current_slot,
		"an empty slot falls back to a slot with a run")
	sm.delete_save(2)
	t.check(not sm.has_save(2) and sm.has_save(1) and sm.use_best_slot() == 1, "deleting a slot leaves the others alone")


# --- The slot cards on the title screen ----------------------------------------------

func _slot_cards(t, gs: Node, sm: Node) -> void:
	# Slot 1: day 1 with 111 coins (from above). Slot 3: a won run on day 14.
	await t.new_game()
	sm.set_slot(3)
	gs.coins = 333
	gs.day_number = 14
	gs.run_won = true
	t.check(sm.save_game(), "a second run on slot 3")
	sm.set_slot(1)
	t.change_scene_to_file(TITLE)
	await t.wait_frames(3)
	var title = t.current_scene
	t.check(title.has_save and title.play_button.text == "CONTINUE" and title.play_button.subtitle.contains("111")
		and title.new_game_button.visible and title.new_game_button.text == "SAVE SLOTS", "title: CONTINUE for the current slot + SAVE SLOTS")
	title.open_slots()
	await t.wait_frames(3)
	var panel = title.slots_panel
	t.check(panel != null and panel.cards.size() == 3, "SAVE SLOTS opens a card per slot")
	if panel == null:
		return
	t.check(panel.cards[0].used and not panel.cards[1].used and panel.cards[2].used
		and panel.cards[2].info.won and panel.cards[2].info.coins == 333, "cards show which slots hold a run")
	var focus: Control = t.root.gui_get_focus_owner()
	t.check(focus != null and panel.is_ancestor_of(focus), "the panel takes the focus (keyboard / gamepad)")
	# Delete asks first: KEEP IT leaves the file, DELETE removes it.
	panel.ask_delete(3)
	await t.wait_frames(2)
	t.check(panel.confirm != null and sm.has_save(3), "DELETE asks first")
	focus = t.root.gui_get_focus_owner()
	t.check(focus != null and focus.name == "KeepButton", "the question starts on the safe answer")
	panel.answer(false)
	await t.wait_frames(2)
	t.check(panel.confirm == null and sm.has_save(3), "KEEP IT keeps the run")
	panel.ask_delete(3)
	await t.wait_frames(2)
	panel.answer(true)
	await t.wait_frames(2)
	t.check(not sm.has_save(3) and sm.has_save(1) and not panel.cards[2].used, "DELETE removes only that slot")
	# NEW RUN on an empty slot opens the new-run panel for that slot.
	panel.pick_new_run(2)
	await t.wait_frames(3)
	t.check(title.slots_panel == null and title.new_run_panel != null and sm.current_slot == 1,
		"NEW RUN on an empty slot opens the NEW RUN panel (the slot changes at START)")
	if title.new_run_panel:
		title.new_run_panel.start()
	await t.wait_frames(2)
	t.check(sm.current_slot == 2 and sm.read_slot_setting(SLOT_SETTINGS) == 2, "START takes the picked slot")
	await t.wait_sec(0.5)
	await t.wait_frames(4)
	t.check(t.current_scene.name == "Main" and gs.coins != 111, "the new run starts in the world")
	t.check(sm.save_game() and sm.has_save(2) and sm.peek_save(1).coins == 111, "its saves go to slot 2; slot 1 is untouched")
	# CONTINUE on a card loads that slot.
	t.change_scene_to_file(TITLE)
	await t.wait_frames(3)
	title = t.current_scene
	t.check(title.play_button.subtitle.begins_with("Slot 2"), "CONTINUE names the slot when several are in use")
	title.open_slots()
	await t.wait_frames(3)
	title.slots_panel.pick_continue(1)
	await t.wait_sec(0.5)
	await t.wait_frames(4)
	t.check(t.current_scene.name == "Main" and sm.current_slot == 1 and gs.coins == 111, "CONTINUE on a card loads that slot")
	sm.delete_save(2)
	sm.set_slot(1)


# --- Mid-night save and load ---------------------------------------------------------

func _mid_night(t, gs: Node, sm: Node) -> void:
	var tm: Node = t.root.get_node("TimeManager")
	var arcade: Node = t.root.get_node("Arcade")
	var events: Node = t.root.get_node("Events")
	sm.settings_path = ""
	sm.current_slot = 1
	await t.new_game()
	gs.coins = 100000
	gs.wood = 10000
	gs.village_level = 2
	t.check(gs.build("VillageSite1", &"farmhand_hut") and gs.build("DefenseSite1", &"spore_turret")
		and gs.build("DefenseSite2", &"barricade"), "a hut and two defenses")
	await t.wait_frames(2)
	gs.day_number = GameConfig.BLOOD_MOON_EVERY  # tonight: blood moon = MEGA BLUE
	var waves = t.current_scene.get_node("Waves")
	waves.enabled_override = 1
	waves.timing_scale = 0.02
	tm.advance_phase()
	await t.wait_frames(2)
	var ysort = t.current_scene.get_node("Overworld/YSort")
	var player = t.get_first_node_in_group("player")
	var neighbor = t.get_first_node_in_group("enemy")
	neighbor.set_physics_process(false)
	t.check(tm.is_night() and neighbor.boss != null and waves.get_total_waves() >= 2, "a blood-moon night with waves and MEGA BLUE")

	# Wave 1 runs in and is beaten, wave 2 starts.
	for i in 900:
		if waves.is_wave_cleared(1) and waves.current_wave >= 2:
			break
		for raider in waves.get_alive().duplicate():
			if raider.wave == 1:
				raider.vanish()
		await t.wait_frames(1)
	t.check(waves.current_wave == 2 and waves.is_wave_cleared(1) and not waves.is_wave_cleared(2), "wave 1 beaten, wave 2 running")
	for raider in waves.get_alive().duplicate():
		raider.set_physics_process(false)

	# Everybody somewhere special, with some damage.
	var room = ysort.get_node("ShopInterior")
	var spot: Vector2 = room.get_walk_rect().get_center() + Vector2(30, 10)
	player.enter_area(room, spot)
	player.health.take_damage(7)
	neighbor.global_position = Vector2(1500, 800)
	var boss_max: int = neighbor.health.max_health
	neighbor.health.take_damage(int(boss_max * 0.5))
	var boss_hp: int = neighbor.health.current_health
	var summons: int = neighbor.boss._summons_done
	var hut = ysort.get_node("VillageSite1")
	var turret = ysort.get_node("DefenseSite1")
	var wall = ysort.get_node("DefenseSite2")
	hut.take_damage(5)
	turret.take_damage(9)
	wall.take_damage(99999)
	var red_house = t.get_first_node_in_group("red_house")
	var blue_house = t.get_first_node_in_group("blue_house")
	red_house.take_damage(13)
	blue_house.take_damage(17)
	var saved := {"hp": player.health.current_health, "hut": hut.hp, "turret": turret.hp,
		"red": red_house.health.current_health, "blue": blue_house.health.current_health}
	t.check(boss_hp < boss_max and summons >= 1 and wall.is_wrecked() and hut.hp < hut.get_max_hp()
		and saved.hp < player.health.max_health, "damage dealt before the save")
	t.check(sm.save_game(), "save in the middle of the night")
	var nodes: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(GameConfig.SAVE_PATH)).nodes
	t.check(nodes.has("player") and nodes.has("neighbor") and nodes.has("waves") and nodes.has("site_VillageSite1")
		and nodes.has("site_DefenseSite2") and not nodes.has("site_VillageSite2") and nodes.neighbor.has("boss")
		and int(nodes.waves.wave) == 2, "the save holds the player, the neighbor + boss, the wave and the hurt buildings")

	# Load it (the Arcade un-paused for a moment so the new world's waves are on).
	var started := []
	var on_wave := func(w: int, _total: int, count: int) -> void: started.append([w, count])
	events.wave_started.connect(on_wave)
	gs.reset()
	tm.reset()
	t.check(sm.load_game(), "load the mid-night save")
	arcade.paused = false
	t.change_scene_to_file(MAIN)
	await t.wait_frames(4)
	arcade.paused = true
	ysort = t.current_scene.get_node("Overworld/YSort")
	player = t.get_first_node_in_group("player")
	neighbor = t.get_first_node_in_group("enemy")
	neighbor.set_physics_process(false)
	waves = t.current_scene.get_node("Waves")
	waves.enabled_override = 1
	hut = ysort.get_node("VillageSite1")
	turret = ysort.get_node("DefenseSite1")
	wall = ysort.get_node("DefenseSite2")
	red_house = t.get_first_node_in_group("red_house")
	blue_house = t.get_first_node_in_group("blue_house")
	t.check(tm.is_night() and gs.day_number == GameConfig.BLOOD_MOON_EVERY, "back in the same night")
	t.check(player.current_interior != null and player.current_interior.name == "ShopInterior"
		and player.global_position.distance_to(spot) < 4.0, "the player is back in the shop, where he stood")
	t.check(player.camera.limit_left == int(player.current_interior.get_bounds().position.x)
		and not player.get_node("Lantern").visible, "the camera is set up for the room")
	t.check(player.health.current_health == saved.hp, "the player's HP is back")
	t.check(neighbor.boss != null and neighbor.health.current_health == boss_hp and neighbor.health.max_health == boss_max,
		"MEGA BLUE is back with the HP he had (not full)")
	t.check(neighbor.boss._summons_done == summons and neighbor.boss._pending_summons >= 0, "his summons are not called twice")
	t.check(neighbor.global_position.distance_to(Vector2(1500, 800)) < 30.0, "the neighbor stands where he stood")
	t.check(hut.hp == saved.hut and turret.hp == saved.turret and not hut.is_wrecked(), "building and defense HP are back")
	t.check(wall.is_wrecked() and wall.hp == 0 and not wall.is_in_group("red_building") and wall.body.collision_layer == 0,
		"a wrecked defense is still wrecked")
	t.check(hut.hp_bar.visible and hut.is_in_group("red_building"), "a hurt building shows its HP bar")
	t.check(red_house.health.current_health == saved.red and blue_house.health.current_health == saved.blue, "both houses keep their HP")
	t.check(waves.is_active() and waves.current_wave == 1 and waves.is_wave_cleared(1) and not waves.is_wave_cleared(2)
		and waves.get_alive().is_empty(), "the raid goes on after wave 1 (not from the start)")
	t.check(waves._next_wave_in > 0.0 and waves._next_wave_in <= GameConfig.SAVE_WAVE_RESUME_DELAY_SEC, "wave 2 comes again after a short delay")
	waves.timing_scale = 0.02
	waves._next_wave_in = 0.01
	for i in 300:
		if waves.current_wave >= 2:
			break
		await t.wait_frames(1)
	t.check(waves.current_wave == 2 and started.size() >= 1 and started[-1][0] == 2, "wave 2 starts again")
	events.wave_started.disconnect(on_wave)
	for raider in waves.get_alive().duplicate():
		raider.vanish()

	# A beaten boss stays beaten, a knocked-out neighbor starts from home.
	waves.enabled_override = 0
	neighbor.health.take_damage(999999)
	await t.wait_frames(2)
	t.check(neighbor.is_knocked_out() and neighbor.boss == null, "MEGA BLUE knocked out")
	t.check(sm.save_game(), "save with the boss beaten")
	gs.reset()
	tm.reset()
	t.check(sm.load_game(), "load it")
	t.change_scene_to_file(MAIN)
	await t.wait_frames(4)
	neighbor = t.get_first_node_in_group("enemy")
	t.check(tm.is_night() and neighbor.boss == null and not neighbor.is_knocked_out()
		and neighbor.health.current_health == neighbor.health.max_health, "a beaten MEGA BLUE does not come back that night")

	# A day save: the player's place is kept too, buildings are whole.
	await t.new_game()
	player = t.get_first_node_in_group("player")
	player.global_position = Vector2(300, 700)
	t.check(sm.save_game(), "save by day")
	t.check(sm.load_game(), "load the day save")
	t.change_scene_to_file(MAIN)
	await t.wait_frames(4)
	player = t.get_first_node_in_group("player")
	t.check(tm.is_day() and player.current_interior == null and player.global_position.distance_to(Vector2(300, 700)) < 4.0,
		"a day save keeps the player's place")
	sm.delete_save()
