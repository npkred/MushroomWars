extends RefCounted
## v0.6 B3 Mayhem: KO launch ragdolls, coin flights, power-ups, MEGA BLUE.
## Deterministic: drops are forced with the director's overrides, boss moves
## with BossBrain.force_move(), no hit-stop / slow-mo (Fx.hit_stop_enabled off).


func _find(parent: Node, method: String) -> Array:
	return parent.get_children().filter(func(n: Node) -> bool: return n.has_method(method))


func run(t) -> void:
	await t.new_game()
	var gs: Node = t.root.get_node("GameState")
	var tm: Node = t.root.get_node("TimeManager")
	var events: Node = t.root.get_node("Events")
	var arcade: Node = t.root.get_node("Arcade")
	var mayhem = t.current_scene.get_node("Mayhem")
	var ysort = t.current_scene.get_node("Overworld/YSort")
	var player = t.get_first_node_in_group("player")
	var neighbor = t.get_first_node_in_group("enemy")
	var seen := {"powerups": [], "boss_spawned": 0, "boss_defeated": 0, "dodged": 0}
	events.powerup_collected.connect(func(id: StringName) -> void: seen.powerups.append(id))
	events.boss_spawned.connect(func(_b: Node) -> void: seen.boss_spawned += 1)
	events.boss_defeated.connect(func() -> void: seen.boss_defeated += 1)
	events.player_dodged.connect(func() -> void: seen.dodged += 1)

	# --- KO launch + forced power-up drop + magnet pickup + coin flights ---------
	tm.advance_phase()
	await t.wait_frames(2)
	mayhem.drop_chance_override = 1.0
	mayhem.drop_kind_override = &"rage"
	player.global_position = neighbor.global_position + Vector2(-30, 0)
	player.aim = Vector2.RIGHT
	await t.physics_frame
	await t.physics_frame
	neighbor.health.current_health = 5
	var coins_before: int = gs.coins
	var base_damage: int = gs.get_player_damage()
	await t.swing(player)
	t.check(neighbor.is_knocked_out() and not neighbor.visible, "KO hides the neighbor's body")
	t.check(gs.coins == coins_before + GameConfig.NEIGHBOR_KO_REWARD_COINS, "KO reward still paid right away")
	var ragdolls := _find(ysort, "is_flying")
	t.check(ragdolls.size() == 1, "a KO launches a ragdoll copy")
	var flyers: int = mayhem.get_coin_flyer_count()
	t.check(flyers > 0, "coin_burst spawns coin flyers (%d)" % flyers)
	t.check(t.get_nodes_in_group("powerup").size() == 1, "a forced power-up drops at night")
	var ko_x: float = neighbor.global_position.x
	await t.wait_sec(0.3)
	if ragdolls.size() == 1 and is_instance_valid(ragdolls[0]):
		t.check(ragdolls[0].global_position.x > ko_x + 40.0, "the ragdoll flies the way the hit went")
	var landed_before: int = mayhem.coins_landed
	await t.wait_sec(1.6)
	t.check(_find(ysort, "is_flying").is_empty(), "the ragdoll poofs")
	t.check(mayhem.get_coin_flyer_count() == 0 and mayhem.coins_landed >= flyers, "coins reach the HUD and free themselves")
	var chip = t.current_scene.get_node("HUD").get_node("%CoinsChip")
	t.check(chip.get_global_rect().grow(6.0).has_point(mayhem.last_coin_target), "coins land on the coin counter")
	t.check(seen.powerups.has(&"rage") and arcade.has_buff(&"rage_shroom"), "walking near a power-up magnets + collects it")
	t.check(gs.get_player_damage() == roundi(base_damage * GameConfig.RAGE_DAMAGE_MULT), "Rage Shroom raises damage")
	t.check(player.get_node_or_null("MayhemBuff_rage_shroom") != null, "Rage aura on the player")

	# Heal Cap + Speedy Spores (applied directly).
	arcade.clear_buffs()
	player.health.take_damage(60)
	var hp_hurt: int = player.health.current_health
	mayhem.apply_powerup(&"heal", player)
	t.check(player.health.current_health == hp_hurt + roundi(player.health.max_health * GameConfig.HEAL_CAP_FRACTION), "Heal Cap heals")
	var speed: float = gs.get_player_speed()
	mayhem.apply_powerup(&"speedy", player)
	t.check(is_equal_approx(gs.get_player_speed(), speed * GameConfig.SPEEDY_MOVE_MULT), "Speedy Spores speed you up")
	arcade.clear_buffs()

	# Respawn (fast-forward the respawn timer).
	Engine.time_scale = 8.0
	for i in 400:
		await t.physics_frame
		if neighbor.visible:
			break
	Engine.time_scale = 1.0
	t.check(neighbor.visible and not neighbor.is_knocked_out(), "the neighbor respawns after the KO")

	# Spore Bomb: walk into it next to him.
	neighbor.global_position = Vector2(700, 700)
	player.global_position = Vector2(600, 700)
	await t.physics_frame
	var n_hp: int = neighbor.health.current_health
	mayhem.drop(&"spore_bomb", player.global_position + Vector2(8, 0))
	for i in 90:
		await t.physics_frame
		if seen.powerups.has(&"spore_bomb"):
			break
	var bomb_damage: int = GameConfig.SPORE_BOMB_DAMAGE + GameConfig.SPORE_BOMB_DAMAGE_PER_NIGHT * (gs.day_number - 1)
	t.check(neighbor.health.current_health == n_hp - bomb_damage, "Spore Bomb hurts nearby enemies at night")
	t.check(neighbor._knockback.length() > 100.0 or neighbor.global_position.x > 740.0, "Spore Bomb knocks them back")
	mayhem.drop_chance_override = -1.0
	mayhem.drop_kind_override = &""
	for p in t.get_nodes_in_group("powerup"):
		p.queue_free()

	# --- MEGA BLUE ---------------------------------------------------------------
	tm.advance_phase()
	await t.wait_frames(2)
	gs.day_number = GameConfig.BLOOD_MOON_EVERY
	tm.advance_phase()
	await t.wait_frames(2)
	var boss_hp := roundi((GameConfig.BOSS_BASE_HP + GameConfig.BOSS_HP_PER_NIGHT * (gs.day_number - 1)) * GameConfig.BLOOD_MOON_ENEMY_HP_MULT)
	t.check(gs.is_blood_moon() and neighbor.is_boss() and seen.boss_spawned == 1, "the neighbor hulks out into MEGA BLUE on a blood moon")
	t.check(neighbor.health.max_health == boss_hp and neighbor.health.current_health == boss_hp, "boss HP = config x blood moon (%d)" % boss_hp)
	t.check(mayhem.boss_bar.visible, "boss health bar shows")
	var brain = neighbor.boss
	# Slam vs a standing player.
	neighbor.global_position = Vector2(800, 700)
	neighbor._knockback = Vector2.ZERO
	player.global_position = Vector2(660, 700)
	player.health.heal_full()
	var hp_full: int = player.health.current_health
	brain.force_move(&"slam")
	await t.wait_sec(GameConfig.BOSS_SLAM_WINDUP_SEC + 0.5)
	t.check(player.health.current_health == hp_full - brain.get_move_damage(GameConfig.BOSS_SLAM_DAMAGE), "slam shockwave hurts a standing player")
	# Slam vs a rolling player: roll through the ring as it comes.
	player.health.heal_full()
	player.global_position = Vector2(660, 700)
	player.aim = Vector2.RIGHT
	await t.wait_sec(0.5)  # his recovery
	brain.force_move(&"slam")
	var old_waves := _find(ysort, "has_hit")
	var wave = null
	for i in 120:
		await t.physics_frame
		for w in _find(ysort, "has_hit"):
			if not old_waves.has(w):
				wave = w
		if wave:
			break
	player.dodge()
	await t.wait_sec(0.35)
	t.check(wave != null and player.health.current_health == player.health.max_health and seen.dodged >= 1, "rolling through the shockwave dodges it")
	await t.wait_sec(0.5)
	# Dawn: back to normal.
	tm.advance_phase()
	await t.wait_frames(2)
	t.check(not neighbor.is_boss() and neighbor.health.max_health == gs.get_neighbor_max_hp(), "MEGA BLUE shrinks back at dawn")
	t.check(neighbor.sprite.visible, "the normal sprite is back")

	# Boss KO: reward + boss_defeated + big launch.
	gs.day_number = GameConfig.BLOOD_MOON_EVERY * 2
	tm.advance_phase()
	await t.wait_frames(2)
	t.check(neighbor.is_boss(), "MEGA BLUE again on the next blood moon")
	var coins_b: int = gs.coins
	neighbor.take_damage(999999, player)
	await t.wait_frames(1)
	t.check(seen.boss_defeated == 1, "boss KO emits boss_defeated")
	t.check(gs.coins == coins_b + GameConfig.BOSS_REWARD_COINS * GameConfig.BLOOD_MOON_REWARD_MULT, "boss KO pays BOSS_REWARD_COINS x blood moon")
	t.check(not neighbor.is_boss() and _find(ysort, "is_flying").size() == 1, "the boss ragdoll flies, the neighbor is normal again")
	t.check(t.get_nodes_in_group("powerup").is_empty(), "no random drops in tests")
	tm.advance_phase()
	await t.wait_frames(2)
	Engine.time_scale = 1.0
