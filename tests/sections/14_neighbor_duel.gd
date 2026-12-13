extends RefCounted
## v0.8 [DUEL]: the difficulty setting (multipliers per level, settings file, panel row,
## scripted runs stay on NORMAL and never write it) and the neighbor's duel tactics:
## the dodge roll's i-frames vs a shot and a swing, combos, the lunge (hits a standing
## player, misses one who stepped out of the lane), strafing, the spore bomb (hurts in
## the ring, not outside), his gun's lead, rage (once per life), EASY = no tricks,
## MEGA BLUE = no tricks. Every check restores NORMAL. Randomness is pinned with
## GameState.neighbor_dodge_chance_override; other tricks are made ready by hand
## (their cooldowns) so each check sees exactly one of them.

const ARENA := Vector2(260, 700)
## Neighbor.State values (no class names that use autoloads in tests).
const MARCH := 1
const CHASE := 3
const EASY := 0
const NORMAL := 1
const HARD := 2
const BRUTAL := 3

var gs: Node
var tm: Node
var events: Node
var player
var neighbor
var duel
var ysort: Node
var seen := {"tactics": [], "hurt": [], "explosions": [], "difficulty": []}


func run(t) -> void:
	await t.new_game()
	gs = t.root.get_node("GameState")
	tm = t.root.get_node("TimeManager")
	events = t.root.get_node("Events")
	player = t.get_first_node_in_group("player")
	neighbor = t.get_first_node_in_group("enemy")
	duel = neighbor.get_node("Duel")
	ysort = player.get_parent()
	var on_tactic := func(kind: StringName, _p: Vector2) -> void: seen.tactics.append(kind)
	var on_hurt := func(amount: int) -> void: seen.hurt.append(amount)
	var on_boom := func(_p: Vector2, r: float, team: int) -> void: seen.explosions.append([r, team])
	var on_diff := func(d: int) -> void: seen.difficulty.append(d)
	events.neighbor_tactic.connect(on_tactic)
	events.player_hurt.connect(on_hurt)
	events.explosion.connect(on_boom)
	events.difficulty_changed.connect(on_diff)

	_check_numbers(t)
	_check_settings(t)
	await _check_panel(t)
	tm.advance_phase()
	await t.wait_frames(2)
	t.check(tm.is_night(), "(night 1)")
	player.health.setup(5000)
	await _check_dodge(t)
	await _check_combo(t)
	await _check_lunge(t)
	await _check_strafe(t)
	await _check_bomb(t)
	await _check_gun_lead(t)
	_check_rage(t)
	await _check_easy(t)
	_check_boss(t)

	gs.set_difficulty(NORMAL)
	gs.neighbor_dodge_chance_override = -1.0
	gs.day_number = 1
	player.set_physics_process(true)
	neighbor.set_physics_process(true)
	events.neighbor_tactic.disconnect(on_tactic)
	events.player_hurt.disconnect(on_hurt)
	events.explosion.disconnect(on_boom)
	events.difficulty_changed.disconnect(on_diff)
	t.check(gs.difficulty == NORMAL, "difficulty back on NORMAL after the duel tests")


# --- Difficulty numbers ------------------------------------------------------------------

func _check_numbers(t) -> void:
	t.check(gs.difficulty == NORMAL, "scripted runs start on NORMAL")
	t.check(GameConfig.Difficulty.size() == 4 and GameConfig.DIFFICULTY_NAMES.size() == 4
		and GameConfig.DIFFICULTY_DESCRIPTIONS.size() == 4, "4 difficulties with names and descriptions")
	for table in [GameConfig.DIFFICULTY_ENEMY_HP_MULT, GameConfig.DIFFICULTY_ENEMY_DAMAGE_MULT, GameConfig.DIFFICULTY_REWARD_MULT,
			GameConfig.DUEL_WINDUP_MULT, GameConfig.DUEL_DODGE_CHANCE, GameConfig.DUEL_COMBO_HITS, GameConfig.DUEL_LUNGE_COOLDOWN,
			GameConfig.DUEL_LUNGE_WINDUP_SEC, GameConfig.DUEL_STRAFE, GameConfig.DUEL_BOMB_FROM_NIGHT, GameConfig.DUEL_BOMB_COOLDOWN,
			GameConfig.DUEL_GUN_FROM_NIGHT, GameConfig.DUEL_GUN_AIM_MULT, GameConfig.DUEL_GUN_LEAD, GameConfig.DUEL_RAGE]:
		if table.size() != 4:
			t.check(false, "every per-difficulty table has 4 values (%s)" % [table])
	t.check(gs.get_neighbor_max_hp() == GameConfig.NEIGHBOR_BASE_HP and gs.get_neighbor_damage() == GameConfig.NEIGHBOR_BASE_DAMAGE,
		"NORMAL night 1: the neighbor's base HP and damage")
	t.check(gs.get_neighbor_ko_reward() == GameConfig.NEIGHBOR_KO_REWARD_COINS, "NORMAL: base KO reward")
	var ok := true
	for d in 4:
		gs.difficulty = d
		var hp_mult: float = GameConfig.DIFFICULTY_ENEMY_HP_MULT[d]
		var dmg_mult: float = GameConfig.DIFFICULTY_ENEMY_DAMAGE_MULT[d]
		var pay: float = GameConfig.DIFFICULTY_REWARD_MULT[d]
		ok = ok and gs.get_neighbor_max_hp() == roundi(GameConfig.NEIGHBOR_BASE_HP * hp_mult)
		ok = ok and gs.get_neighbor_damage() == roundi(GameConfig.NEIGHBOR_BASE_DAMAGE * dmg_mult)
		ok = ok and gs.get_minion_max_hp() == roundi(GameConfig.MINION_BASE_HP * hp_mult)
		ok = ok and gs.get_minion_damage() == roundi(GameConfig.MINION_BASE_DAMAGE * dmg_mult)
		ok = ok and gs.get_raider_max_hp(&"grunt") == roundi(int(GameConfig.RAIDER_HP[&"grunt"]) * hp_mult)
		ok = ok and gs.get_raider_damage(&"bomber") == roundi(int(GameConfig.RAIDER_DAMAGE[&"bomber"]) * dmg_mult)
		ok = ok and gs.get_boss_max_hp() == roundi(GameConfig.BOSS_BASE_HP * GameConfig.BLOOD_MOON_ENEMY_HP_MULT * hp_mult)
		ok = ok and gs.get_boss_move_damage(GameConfig.BOSS_SLAM_DAMAGE) == roundi(GameConfig.BOSS_SLAM_DAMAGE * GameConfig.BLOOD_MOON_ENEMY_DAMAGE_MULT * dmg_mult)
		ok = ok and gs.get_neighbor_bomb_damage() == roundi(GameConfig.DUEL_BOMB_DAMAGE * dmg_mult)
		ok = ok and gs.get_neighbor_ko_reward() == roundi(GameConfig.NEIGHBOR_KO_REWARD_COINS * pay)
		ok = ok and gs.get_minion_ko_reward() == roundi(GameConfig.MINION_KO_REWARD_COINS * pay)
		ok = ok and gs.get_raider_ko_reward(&"shield") == roundi(int(GameConfig.RAIDER_KO_COINS[&"shield"]) * pay)
		ok = ok and gs.get_boss_reward() == roundi(GameConfig.BOSS_REWARD_COINS * pay)
		ok = ok and is_equal_approx(gs.get_neighbor_windup_sec(), GameConfig.NEIGHBOR_WINDUP_SEC * GameConfig.DUEL_WINDUP_MULT[d])
	t.check(ok, "every enemy stat and KO reward follows the difficulty multipliers")
	gs.difficulty = BRUTAL
	var brutal_hp: int = gs.get_neighbor_max_hp()
	gs.difficulty = EASY
	t.check(brutal_hp > GameConfig.NEIGHBOR_BASE_HP and gs.get_neighbor_max_hp() < GameConfig.NEIGHBOR_BASE_HP, "EASY < NORMAL < BRUTAL")
	# The gun: night 3 on EASY, night 2 on NORMAL and up (damage counts from that night).
	gs.day_number = 2
	t.check(not gs.neighbor_has_gun(), "EASY: no gun on night 2")
	gs.difficulty = NORMAL
	t.check(gs.neighbor_has_gun() and gs.get_neighbor_gun_damage() == GameConfig.NEIGHBOR_GUN_DAMAGE, "NORMAL: his gun from night 2")
	t.check(gs.neighbor_throws_bombs(), "NORMAL: spore bombs from night 2")
	gs.day_number = 1
	t.check(not gs.neighbor_throws_bombs(), "...not on night 1")
	gs.difficulty = HARD
	t.check(gs.get_neighbor_gun_aim_sec() < GameConfig.NEIGHBOR_GUN_AIM_SEC and gs.get_neighbor_gun_aim_sec() > GameConfig.GUNNER_AIM_LOCK_SEC,
		"HARD: shorter gun aim, the laser lock tell stays")
	# Blood moon stacks on top of the difficulty.
	gs.day_number = GameConfig.BLOOD_MOON_EVERY
	tm.phase = 1  # night
	var night_hp: int = GameConfig.NEIGHBOR_BASE_HP + GameConfig.NEIGHBOR_HP_PER_NIGHT * (gs.day_number - 1)
	var stacked: float = GameConfig.BLOOD_MOON_ENEMY_HP_MULT * GameConfig.DIFFICULTY_ENEMY_HP_MULT[HARD]
	t.check(gs.is_blood_moon() and gs.get_neighbor_max_hp() == roundi(night_hp * stacked),
		"blood moon x difficulty stack")
	t.check(gs.get_neighbor_ko_reward() == roundi(GameConfig.NEIGHBOR_KO_REWARD_COINS * GameConfig.BLOOD_MOON_REWARD_MULT * GameConfig.DIFFICULTY_REWARD_MULT[HARD]),
		"blood moon x difficulty rewards")
	tm.phase = 0
	gs.day_number = 1
	gs.difficulty = NORMAL


# --- Settings file -------------------------------------------------------------------------

func _check_settings(t) -> void:
	var real := ConfigFile.new()
	var had_file: bool = real.load(GameConfig.SETTINGS_PATH) == OK
	var before = real.get_value("gameplay", "difficulty", -1) if had_file else -1
	seen.difficulty.clear()
	gs.set_difficulty(HARD)
	t.check(gs.difficulty == HARD and seen.difficulty == [HARD], "set_difficulty() emits difficulty_changed")
	var after := ConfigFile.new()
	var has_now: bool = after.load(GameConfig.SETTINGS_PATH) == OK
	t.check(has_now == had_file and (not has_now or after.get_value("gameplay", "difficulty", -1) == before),
		"scripted runs never write the difficulty to settings.cfg")
	gs.reset()
	t.check(gs.difficulty == HARD, "a new game keeps the difficulty (global setting)")
	gs.set_difficulty(99)
	t.check(gs.difficulty == BRUTAL, "out-of-range levels are clamped")
	gs.set_difficulty(NORMAL)
	# The file format itself, on a scratch file next to an audio section.
	var path := "user://test_duel_settings.cfg"
	var cfg := ConfigFile.new()
	cfg.set_value("audio", "muted", true)
	cfg.save(path)
	t.check(gs.write_difficulty_setting(path, BRUTAL), "write [gameplay] difficulty")
	t.check(gs.read_difficulty_setting(path) == BRUTAL, "read it back")
	var check := ConfigFile.new()
	check.load(path)
	t.check(check.get_value("audio", "muted", false) == true, "other sections of settings.cfg survive")
	t.check(gs.read_difficulty_setting("user://no_such_settings.cfg") == NORMAL, "no file = NORMAL")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))


# --- Settings panel ---------------------------------------------------------------------------

func _check_panel(t) -> void:
	var hud: Node = t.current_scene.get_node("HUD")
	hud._toggle_pause()
	hud.get_node("%SettingsButton").pressed.emit()
	var panel: Node = hud._popup_layer.get_child(0) if hud._popup_layer else null
	t.check(panel != null and panel.difficulty_buttons.size() == 4, "the settings panel has a DIFFICULTY row with 4 buttons")
	if panel:
		await t.wait_frames(2)
		panel.difficulty_buttons[HARD].pressed.emit()
		t.check(gs.difficulty == HARD and panel.difficulty_label.text.begins_with("HARD"), "a button sets the difficulty + its description")
		t.check(panel.difficulty_buttons[HARD].modulate == Color.WHITE and panel.difficulty_buttons[EASY].modulate.a < 1.0,
			"the current difficulty is highlighted")
		panel.difficulty_buttons[NORMAL].pressed.emit()
		t.check(gs.difficulty == NORMAL, "back to NORMAL")
		var box: Control = panel.find_children("*", "PanelContainer", true, false)[0]
		t.check(box.size.y <= 1080.0 - 40.0, "the panel still fits on a 1080p screen (%d px)" % box.size.y)
		panel.close()
		await t.wait_frames(1)
	hud._toggle_pause()
	await t.wait_frames(1)


# --- Tactics -----------------------------------------------------------------------------

## Puts him at `pos` in `state`, every trick cooled down except what the check wants.
func _stage(pos: Vector2, state: int) -> void:
	neighbor.set_physics_process(false)
	duel.reset()
	neighbor._cancel_gun(false)
	if neighbor._windup > 0.0:
		neighbor._cancel_windup()
	neighbor._detour_time = 0.0
	neighbor._knockback = Vector2.ZERO
	neighbor.global_position = pos
	neighbor.state = state
	neighbor._chase_target = null
	neighbor._attack_cooldown = 99.0
	neighbor._gun_cooldown = 99.0
	duel._lunge_cooldown = 99.0
	duel._bomb_cooldown = 99.0
	duel._dodge_cooldown = 0.0
	duel._gap = 0.0
	neighbor.health.setup(gs.get_neighbor_max_hp())
	seen.tactics.clear()
	seen.hurt.clear()
	seen.explosions.clear()


func _place_player(pos: Vector2) -> void:
	player.global_position = pos
	player._knockback = Vector2.ZERO
	player.velocity = Vector2.ZERO
	player.aim = Vector2.RIGHT


func _check_dodge(t) -> void:
	gs.equip_weapon(&"fists")
	_place_player(ARENA)
	_stage(ARENA + Vector2(200, 0), CHASE)
	neighbor.set_physics_process(true)
	gs.neighbor_dodge_chance_override = -1.0
	t.check(gs.get_neighbor_dodge_chance() == 0.0, "no random dodges in scripted runs unless a test asks")
	gs.neighbor_dodge_chance_override = 1.0
	var hp: int = neighbor.health.current_health
	events.gun_fired.emit(&"pistol", player.global_position, GameConfig.Team.RED)
	t.check(neighbor.is_rolling() and neighbor.is_evading() and seen.tactics.has(&"dodge"), "a shot at him: he dodge-rolls (i-frames)")
	t.check(not Combat.try_hit(neighbor, 10, player) and neighbor.health.current_health == hp, "hits whiff during the roll")
	Bullet.spawn(ysort, player, neighbor.global_position + Vector2(-60, 0), Vector2.RIGHT, 10, GameConfig.Team.RED, {"speed": 2400.0, "range": 200.0})
	neighbor.take_damage(10, null)
	await t.wait_frames(3)
	t.check(neighbor.health.current_health == hp, "bullets fly through and direct hits miss while he rolls")
	await t.wait_sec(GameConfig.DUEL_DODGE_IFRAMES_SEC + 0.05)
	t.check(not neighbor.is_rolling() and not neighbor.is_evading(), "the roll ends")
	t.check(absf(neighbor.global_position.y - ARENA.y) > 40.0, "he rolled sideways out of the shot line")
	t.check(Combat.try_hit(neighbor, 10, player) and neighbor.health.current_health == hp - 10, "after the roll hits land again")
	events.gun_fired.emit(&"pistol", player.global_position, GameConfig.Team.RED)
	t.check(not neighbor.is_rolling(), "the dodge has a cooldown")
	# A shot that isn't aimed at him: no reason to roll.
	duel._dodge_cooldown = 0.0
	player.aim = Vector2.LEFT
	player._assist_target = null
	events.gun_fired.emit(&"pistol", player.global_position, GameConfig.Team.RED)
	t.check(not neighbor.is_rolling(), "a shot the other way: no roll")
	# A melee swing in reach.
	_stage(ARENA + Vector2(34, 0), CHASE)
	neighbor.set_physics_process(true)
	_place_player(ARENA)
	hp = neighbor.health.current_health
	await t.swing(player)
	t.check(seen.tactics.has(&"dodge") and neighbor.health.current_health == hp, "he rolls out of a melee swing in reach")
	await t.wait_sec(GameConfig.DUEL_DODGE_SEC + 0.1)
	gs.neighbor_dodge_chance_override = 0.0
	_stage(ARENA + Vector2(34, 0), CHASE)
	neighbor.set_physics_process(true)
	_place_player(ARENA)
	await t.physics_frame  # (the swing is a physics query: let his body settle there)
	await t.physics_frame
	hp = neighbor.health.current_health
	await t.swing(player)
	t.check(not seen.tactics.has(&"dodge") and neighbor.health.current_health < hp,
		"chance 0: no dodge, the swing lands (%d -> %d)" % [hp, neighbor.health.current_health])
	# His frozen brain (tests that park him) never reacts.
	gs.neighbor_dodge_chance_override = 1.0
	_stage(ARENA + Vector2(200, 0), CHASE)
	events.gun_fired.emit(&"pistol", player.global_position, GameConfig.Team.RED)
	t.check(not neighbor.is_rolling(), "a parked neighbor (physics off) doesn't dodge")
	gs.neighbor_dodge_chance_override = 0.0


func _check_combo(t) -> void:
	player.set_physics_process(false)
	_place_player(ARENA)
	for level in [NORMAL, HARD, EASY]:
		gs.difficulty = level
		_stage(ARENA + Vector2(36, 0), CHASE)
		neighbor.set_physics_process(true)
		neighbor._start_windup(player)
		await t.wait_sec(0.95)
		var want: int = GameConfig.DUEL_COMBO_HITS[level]
		t.check(seen.hurt.size() == want and seen.tactics.count(&"combo") == want - 1,
			"%s: a wound-up hit + combo = %d hits (%d)" % [GameConfig.DIFFICULTY_NAMES[level], want, seen.hurt.size()])
		t.check(seen.hurt.all(func(a: int) -> bool: return a == gs.get_neighbor_damage()), "combo hits deal his melee damage")
	gs.difficulty = NORMAL
	# Step out of reach after the first hit: the combo stops.
	_stage(ARENA + Vector2(36, 0), CHASE)
	neighbor.set_physics_process(true)
	neighbor._start_windup(player)
	for i in 60:
		await t.physics_frame
		if not seen.hurt.is_empty():
			break
	player.global_position = ARENA + Vector2(-200, 0)
	await t.wait_sec(0.5)
	t.check(seen.hurt.size() == 1, "out of reach after the first hit: the combo swing misses")
	player.set_physics_process(true)
	_place_player(ARENA)


func _check_lunge(t) -> void:
	gs.equip_weapon(&"fists")
	player.set_physics_process(false)
	_place_player(ARENA)
	_stage(ARENA + Vector2(170, 0), CHASE)
	duel._lunge_cooldown = 0.0
	neighbor.set_physics_process(true)
	var tele: Node = null
	var still := true
	for i in 30:
		await t.physics_frame
		if seen.tactics.has(&"lunge_windup"):
			tele = ysort.get_node_or_null("LungeTelegraph")
			break
	var windup_pos: Vector2 = neighbor.global_position
	t.check(seen.tactics.has(&"lunge_windup") and tele != null, "mid range: he crouches over a lunge lane (tell)")
	for i in 60:
		await t.physics_frame
		if seen.tactics.has(&"lunge"):
			break
		still = still and neighbor.global_position.distance_to(windup_pos) < 1.0
	t.check(still and seen.tactics.has(&"lunge"), "he holds still during the tell, then lunges")
	t.check(not is_instance_valid(tele) or tele.is_queued_for_deletion(), "the lane goes away when he dashes")
	await t.wait_sec(0.35)
	t.check(seen.hurt == [gs.get_neighbor_lunge_damage()], "the lunge hits a standing player (%s)" % [seen.hurt])
	t.check(neighbor.global_position.distance_to(player.global_position) < 70.0, "...and ends next to you")
	t.check(duel.move != 0, "he recovers after a lunge (a free-hit window)")
	await t.wait_sec(GameConfig.DUEL_LUNGE_RECOVER_SEC + 0.1)
	# Step out of the lane during the tell: it misses.
	_place_player(ARENA)
	_stage(ARENA + Vector2(170, 0), CHASE)
	duel._lunge_cooldown = 0.0
	neighbor.set_physics_process(true)
	for i in 30:
		await t.physics_frame
		if seen.tactics.has(&"lunge_windup"):
			break
	player.global_position = ARENA + Vector2(0, 140)
	await t.wait_sec(GameConfig.DUEL_LUNGE_WINDUP_SEC[NORMAL] + 0.4)
	t.check(seen.tactics.has(&"lunge") and seen.hurt.is_empty(), "step out of the lane during the tell: the lunge misses")
	player.set_physics_process(true)
	_place_player(ARENA)


func _check_strafe(t) -> void:
	if not gs.owns_weapon(&"pistol"):
		gs.owned_weapons.append(&"pistol")
	gs.equip_weapon(&"pistol")
	player.set_physics_process(false)
	_place_player(ARENA)
	_stage(ARENA + Vector2(250, 0), CHASE)
	neighbor._attack_cooldown = 5.0
	neighbor.set_physics_process(true)
	var max_off := 0.0
	for i in 40:
		await t.physics_frame
		max_off = maxf(max_off, absf(neighbor.global_position.y - ARENA.y))
	t.check(seen.tactics.has(&"strafe") and max_off > 12.0, "vs a gun: he zig-zags in (%d px)" % max_off)
	gs.equip_weapon(&"fists")
	_stage(ARENA + Vector2(250, 0), CHASE)
	neighbor._attack_cooldown = 5.0
	neighbor.set_physics_process(true)
	max_off = 0.0
	for i in 40:
		await t.physics_frame
		max_off = maxf(max_off, absf(neighbor.global_position.y - ARENA.y))
	t.check(not seen.tactics.has(&"strafe") and max_off < 4.0, "vs fists: straight at you")
	player.set_physics_process(true)
	_place_player(ARENA)


func _check_bomb(t) -> void:
	gs.day_number = 2
	player.set_physics_process(false)
	_place_player(ARENA)
	_stage(ARENA + Vector2(320, 0), MARCH)
	duel._bomb_cooldown = 0.0
	neighbor.set_physics_process(true)
	var bomb: Node = null
	for i in 40:
		await t.physics_frame
		if seen.tactics.has(&"bomb_throw"):
			bomb = ysort.get_node_or_null("SporeBomb")
			break
	t.check(bomb != null and bomb.global_position.distance_to(player.global_position) < 2.0, "night 2: he lobs a spore bomb at you")
	if bomb:
		t.check(bomb.get_node("Ring").visible and not bomb.is_landed(), "its ring marks the blast while it flies")
		neighbor.set_physics_process(false)
		for i in 120:
			await t.physics_frame
			if seen.tactics.has(&"bomb_blast"):
				break
		var blue_boom: bool = seen.explosions.any(func(e: Array) -> bool:
			return is_equal_approx(float(e[0]), GameConfig.DUEL_BOMB_RADIUS) and int(e[1]) == GameConfig.Team.BLUE)
		t.check(seen.tactics.has(&"bomb_blast") and blue_boom,
			"it blows up after the fuse (explosion, team BLUE)")
		t.check(seen.hurt == [gs.get_neighbor_bomb_damage()], "standing in the ring hurts (%s)" % [seen.hurt])
	# Run out of the ring: safe.
	_place_player(ARENA)
	_stage(ARENA + Vector2(320, 0), MARCH)
	duel._bomb_cooldown = 0.0
	neighbor.set_physics_process(true)
	for i in 40:
		await t.physics_frame
		if seen.tactics.has(&"bomb_throw"):
			break
	neighbor.set_physics_process(false)
	player.global_position = ARENA + Vector2(-(GameConfig.DUEL_BOMB_RADIUS + 50.0), 0)
	for i in 120:
		await t.physics_frame
		if seen.tactics.has(&"bomb_blast"):
			break
	t.check(seen.tactics.has(&"bomb_blast") and seen.hurt.is_empty(), "outside the ring: no damage")
	gs.day_number = 1
	player.set_physics_process(true)
	_place_player(ARENA)


func _check_gun_lead(t) -> void:
	gs.day_number = 2
	player.set_physics_process(false)
	_place_player(ARENA)
	player.velocity = Vector2(0, 200)
	for level in [EASY, HARD]:
		gs.difficulty = level
		_stage(ARENA + Vector2(300, 0), MARCH)
		var lead: Vector2 = duel.gun_lead(player)
		var want: Vector2 = player.velocity * (300.0 / GameConfig.NEIGHBOR_BULLET_SPEED) * GameConfig.DUEL_GUN_LEAD[level]
		t.check(lead.is_equal_approx(want), "%s: gun lead = your velocity x travel time x %.1f" % [GameConfig.DIFFICULTY_NAMES[level], GameConfig.DUEL_GUN_LEAD[level]])
	# HARD: the laser tracks the lead point.
	neighbor._gun_cooldown = 0.0
	neighbor.set_physics_process(true)
	for i in 6:
		await t.physics_frame
	t.check(neighbor.is_aiming_gun() and neighbor._gun_aim_point.y > player.global_position.y + 20.0, "HARD: he aims ahead of a moving target")
	neighbor.set_physics_process(false)
	neighbor._cancel_gun(false)
	player.velocity = Vector2.ZERO
	gs.difficulty = NORMAL
	gs.day_number = 1
	player.set_physics_process(true)


func _check_rage(t) -> void:
	_stage(ARENA + Vector2(300, 0), MARCH)
	var max_hp: int = neighbor.health.max_health
	neighbor.take_damage(int(max_hp * 0.3), null)
	t.check(not neighbor.is_enraged(), "no rage above %d%% HP" % roundi(GameConfig.DUEL_RAGE_AT * 100.0))
	neighbor.take_damage(int(max_hp * 0.35), null)
	t.check(neighbor.is_enraged() and seen.tactics.count(&"rage") == 1, "below %d%% HP he enrages" % roundi(GameConfig.DUEL_RAGE_AT * 100.0))
	t.check(neighbor.sprite.modulate == GameConfig.DUEL_RAGE_TINT and is_equal_approx(neighbor._speed(), GameConfig.NEIGHBOR_SPEED * GameConfig.DUEL_RAGE_SPEED_MULT),
		"enraged: red and faster")
	neighbor.take_damage(5, null)
	t.check(seen.tactics.count(&"rage") == 1, "rage triggers once per life")
	neighbor._reset_stats()
	t.check(not neighbor.is_enraged() and neighbor.sprite.modulate == Color.WHITE, "a new life (respawn / night) calms him down")


func _check_easy(t) -> void:
	gs.set_difficulty(EASY)
	gs.day_number = 3
	t.check(GameConfig.DUEL_DODGE_CHANCE[EASY] == 0.0 and gs.get_neighbor_combo_hits() == 1 and gs.get_neighbor_lunge_cooldown() == 0.0
		and not gs.neighbor_strafes() and not gs.neighbor_throws_bombs() and not gs.neighbor_can_enrage() and gs.get_neighbor_gun_lead() == 0.0,
		"EASY: every trick is off")
	gs.equip_weapon(&"pistol")
	player.set_physics_process(false)
	_place_player(ARENA)
	_stage(ARENA + Vector2(200, 0), CHASE)
	duel._lunge_cooldown = 0.0
	duel._bomb_cooldown = 0.0
	neighbor._attack_cooldown = 0.0
	neighbor._gun_cooldown = 99.0
	neighbor.set_physics_process(true)
	await t.wait_sec(1.2)
	t.check(not seen.tactics.has(&"lunge_windup") and not seen.tactics.has(&"bomb_throw") and not seen.tactics.has(&"strafe"),
		"EASY: no lunge, no bomb, no strafe (%s)" % [seen.tactics])
	neighbor.take_damage(int(neighbor.health.max_health * 0.7), null)
	t.check(not neighbor.is_enraged(), "EASY: no rage")
	gs.equip_weapon(&"fists")
	gs.set_difficulty(NORMAL)
	gs.day_number = 1
	player.set_physics_process(true)
	_place_player(ARENA)


func _check_boss(t) -> void:
	_stage(ARENA + Vector2(200, 0), CHASE)
	gs.day_number = GameConfig.BLOOD_MOON_EVERY
	gs.neighbor_dodge_chance_override = 1.0
	neighbor._maybe_hulk_out()
	t.check(neighbor.is_boss(), "(MEGA BLUE)")
	neighbor.set_physics_process(true)
	events.gun_fired.emit(&"pistol", player.global_position, GameConfig.Team.RED)
	t.check(not neighbor.is_rolling() and not neighbor.is_evading(), "MEGA BLUE never dodge-rolls (his brain fights)")
	neighbor.set_physics_process(false)
	neighbor._calm_down(false)
	neighbor._reset_stats()
	gs.neighbor_dodge_chance_override = 0.0
	gs.day_number = 1
