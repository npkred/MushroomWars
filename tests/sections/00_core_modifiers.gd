extends RefCounted
## v0.6 core: Arcade stat modifiers, perks, buffs, XP, save v6.


func run(t) -> void:
	await t.new_game()
	var gs: Node = t.root.get_node("GameState")
	var arcade: Node = t.root.get_node("Arcade")
	var sm: Node = t.root.get_node("SaveManager")
	var player = t.get_first_node_in_group("player")

	var base_damage: int = gs.get_player_damage()
	t.check(arcade.modify(10.0, &"damage") == 10.0, "no perks = neutral modifiers")
	t.check(arcade.add_perk(&"angry_spores"), "add a perk")
	t.check(gs.get_player_damage() == roundi(base_damage * 1.15), "damage perk raises weapon damage")
	var hp_max: int = player.health.max_health
	arcade.add_perk(&"thicc_stem")
	await t.wait_frames(1)
	t.check(player.health.max_health == hp_max + 25, "max HP perk grows the player's health")
	arcade.add_buff(&"test_speed", {&"move_speed": [0.0, 2.0]}, 0.2)
	var fast: float = gs.get_player_speed()
	await t.wait_sec(0.35)
	t.check(not arcade.has_buff(&"test_speed") and gs.get_player_speed() < fast, "buffs run out")

	var level_before: int = arcade.level
	arcade.add_xp(arcade.get_xp_to_next())
	t.check(arcade.level == level_before + 1, "XP fills a level")

	t.check(sm.save_game(), "save v6")
	var saved: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(GameConfig.SAVE_PATH))
	t.check(int(saved.version) == GameConfig.SAVE_VERSION and saved.has("arcade"), "save has arcade data")
	arcade.reset()
	t.root.get_node("TimeManager").reset()
	t.check(sm.load_game(), "load v6")
	t.check(arcade.perk_count(&"thicc_stem") == 1 and arcade.level == level_before + 1, "perks + level restored")
	arcade.reset()
	sm.delete_save()
