extends RefCounted
## v0.7 [V2 DEFENSES]: tower defenses on the DefenseSite lots. Data + lot rules,
## the Spore Turret (only at night, hits raiders, levels, wrecked = silent, range
## ring), the Puffball Mortar (shell, whistle, splash), the Spike Barricade
## (blocks, spikes, thorns, damaged/rubble looks) and the Tesla Shroom (chain zap).
## Raiders here are frozen blue minions; the neighbor is parked far away.

const HELPER_SCENE := "res://scenes/characters/helper/helper.tscn"
const DEFENSES: Array[StringName] = [&"spore_turret", &"barricade", &"mortar", &"tesla_shroom"]


func run(t) -> void:
	await t.new_game()
	var gs: Node = t.root.get_node("GameState")
	var tm: Node = t.root.get_node("TimeManager")
	var events: Node = t.root.get_node("Events")
	var lot1 = _site(t, "DefenseSite1")
	var lot2 = _site(t, "DefenseSite2")
	var village_lot = _site(t, "VillageSite1")
	t.check(lot1 != null and lot2 != null and village_lot != null, "defense lots exist")
	if lot1 == null or lot2 == null or village_lot == null:
		return

	# --- Data and lot rules -------------------------------------------------------
	var unlocks := []
	for id in DEFENSES:
		var data: BuildingData = BuildingCatalog.get_by_id(id)
		t.check(data != null and data.lot_kind == &"defense" and data.category == &"defense"
			and ResourceLoader.exists(data.scene_path) and data.max_level == 3, "%s: defense data + scene" % id)
		if data:
			unlocks.append(data.unlock_village_level)
			t.check(lot1.accepts(data) and not village_lot.accepts(data), "%s: only on defense lots" % id)
			t.check(gs.get_build_problem(id).begins_with("Needs Town Hall") == (data.unlock_village_level > 1),
				"%s: unlocks at Town Hall Lv %d" % [id, data.unlock_village_level])
	t.check(unlocks == [1, 2, 3, 4], "defenses unlock over village levels 1-4")
	t.check(gs.get_defense_stat(&"spore_turret", &"damage", 2) > gs.get_defense_stat(&"spore_turret", &"damage", 1)
		and gs.get_defense_stat(&"mortar", &"range", 3) > gs.get_defense_stat(&"mortar", &"range", 1),
		"defense stats grow with the level")

	# --- Spore Turret ---------------------------------------------------------------
	_park_enemies(t)
	gs.coins = 100000
	gs.wood = 10000
	var cues := []
	var guns := []
	var booms := []
	var on_cue := func(kind: StringName, _pos: Vector2) -> void: cues.append(kind)
	var on_gun := func(id: StringName, _pos: Vector2, team: int) -> void: guns.append([id, team])
	var on_boom := func(_pos: Vector2, _radius: float, _team: int) -> void: booms.append(1)
	events.sfx_cue.connect(on_cue)
	events.gun_fired.connect(on_gun)
	events.explosion.connect(on_boom)
	t.check(gs.build(lot1.site_id, &"spore_turret"), "build a Spore Turret")
	await t.wait_frames(2)
	var turret = lot1.building_scene
	t.check(turret != null and turret.has_method("set_level") and turret.level == 1, "the turret scene stands on the lot")
	t.check(&"turret_build" in cues, "building a defense cues turret_build")
	t.check(_tex(lot1.sprite).ends_with("defenses/hd/spore_turret.png") and lot1.shadow.visible, "lot shows the turret base + shadow")
	t.check(turret.get_node("Head").texture != null and turret.get_node("Head").hframes == 24, "turret head: 24 rotation frames")

	var minion = _spawn_minion(t, lot1.global_position + Vector2(190, 50))
	await t.wait_sec(0.6)
	t.check(turret.shots_fired == 0, "turrets don't fire by day")
	tm.advance_phase()
	await t.wait_frames(2)
	var hp0: int = minion.health.current_health
	await t.wait_sec(1.6)
	t.check(turret.target == minion or minion.is_knocked_out(), "the turret picks the raider in range")
	t.check(turret.shots_fired >= 3, "the turret fires bursts at night (%d rounds)" % turret.shots_fired)
	t.check(guns.has([&"turret_mg", GameConfig.Team.RED]), "turret rounds emit gun_fired(turret_mg, RED)")
	t.check(minion.is_knocked_out() or minion.health.current_health < hp0, "turret rounds hurt raiders")

	var player = t.get_first_node_in_group("player")
	player.global_position = lot1.global_position + Vector2(0, 70)
	await t.wait_sec(0.4)
	t.check(turret.ring_alpha() > 0.5, "range ring shows when you stand close at night")

	# Levels.
	var ring1: float = turret.ring_radius
	t.check(gs.upgrade_village() and gs.upgrade_building(lot1.site_id), "upgrade the turret to Lv 2")
	await t.wait_frames(1)
	t.check(turret.level == 2 and turret.ring_radius > ring1, "Lv 2 reaches further")
	t.check(_tex(lot1.sprite).ends_with("spore_turret_l2.png") and _tex(turret.get_node("Head")).ends_with("turret_head_l2.png"),
		"Lv 2 art (base + twin-barrel head)")

	# Wrecked = silent.
	lot1.take_damage(lot1.hp + 10)
	t.check(lot1.is_wrecked(), "(turret wrecked)")
	if minion.is_knocked_out():
		minion = _spawn_minion(t, lot1.global_position + Vector2(190, 50))
	var shots: int = turret.shots_fired
	await t.wait_sec(1.0)
	t.check(turret.shots_fired == shots, "a wrecked turret stays silent")

	# --- Puffball Mortar (lot 2) ------------------------------------------------------
	t.check(gs.upgrade_village() and gs.village_level == 3, "(Town Hall Lv 3)")
	t.check(gs.build(lot2.site_id, &"mortar"), "build a Puffball Mortar")
	await t.wait_frames(2)
	var mortar = lot2.building_scene
	t.check(mortar != null and mortar.get_node("Tube").hframes == 16, "mortar tube: 16 rotation frames")
	var far = _spawn_minion(t, lot2.global_position + Vector2(260, -30))
	var near = _spawn_minion(t, lot2.global_position + Vector2(285, -10))
	var far_hp: int = far.health.current_health
	var near_hp: int = near.health.current_health
	await t.wait_sec(2.6)
	t.check(mortar.shells_fired >= 1 and guns.has([&"mortar", GameConfig.Team.RED]), "the mortar lobs a shell (gun_fired mortar)")
	t.check(&"mortar_whistle" in cues, "shells whistle before they land")
	t.check(booms.size() >= 1, "shells explode (Events.explosion)")
	t.check((far.is_knocked_out() or far.health.current_health < far_hp) and (near.is_knocked_out() or near.health.current_health < near_hp),
		"one shell hurts a whole group (splash)")
	var close = _spawn_minion(t, lot2.global_position + Vector2(30, 20))
	var fired: int = mortar.shells_fired
	far.visible = false
	near.visible = false
	await t.wait_sec(1.0)
	t.check(mortar.target != close, "the mortar can't shoot what stands right next to it")
	close.visible = false
	events.sfx_cue.disconnect(on_cue)
	events.gun_fired.disconnect(on_gun)
	events.explosion.disconnect(on_boom)

	# --- Spike Barricade + Tesla Shroom (new game, lots empty again) -------------------
	await t.new_game()
	gs = t.root.get_node("GameState")
	tm = t.root.get_node("TimeManager")
	events = t.root.get_node("Events")
	lot1 = _site(t, "DefenseSite1")
	lot2 = _site(t, "DefenseSite2")
	player = t.get_first_node_in_group("player")
	_park_enemies(t)
	gs.coins = 100000
	gs.wood = 10000
	for i in 3:
		gs.upgrade_village()
	t.check(gs.village_level == 4, "(Town Hall Lv 4)")
	var probe: Vector2 = lot1.global_position + Vector2(0, 34)
	t.check(not player.test_move(Transform2D(0.0, probe), Vector2(0, -70)), "an empty lot doesn't block")
	t.check(gs.build(lot1.site_id, &"barricade"), "build a Spike Barricade")
	await t.wait_frames(3)
	var wall = lot1.building_scene
	t.check(player.test_move(Transform2D(0.0, probe), Vector2(0, -70)), "the barricade blocks the way")
	var pressing = _spawn_minion(t, lot1.global_position + Vector2(20, 10))
	var pressing_hp: int = pressing.health.current_health
	tm.advance_phase()
	await t.wait_frames(2)
	await t.wait_sec(1.0)
	t.check(wall.spike_hits >= 1 and pressing.health.current_health < pressing_hp, "spikes hurt raiders pressing against the wall")
	var cues2 := []
	var on_cue2 := func(kind: StringName, _pos: Vector2) -> void: cues2.append(kind)
	events.sfx_cue.connect(on_cue2)
	var thorns: int = wall.thorn_hits
	lot1.take_damage(int(lot1.get_max_hp() * 0.6), pressing)
	await t.wait_frames(2)
	t.check(wall.thorn_hits == thorns + 1 and &"barricade_hit" in cues2, "hitting the wall pricks the attacker (thorns + barricade_hit)")
	t.check(_tex(lot1.sprite).ends_with("barricade_dmg.png"), "a battered wall looks battered")
	lot1.take_damage(lot1.hp)
	await t.wait_frames(2)
	t.check(lot1.is_wrecked() and _tex(lot1.sprite).ends_with("barricade_wreck.png"), "a wrecked wall is rubble")
	t.check(not player.test_move(Transform2D(0.0, probe), Vector2(0, -70)), "rubble doesn't block")
	pressing.visible = false

	# Build menu helper: a range preview ring on the empty lot.
	var previews = load("res://scenes/village/defenses/range_preview.gd")
	var preview = previews.show_on(lot2, &"tesla_shroom", 1)
	t.check(preview != null and is_equal_approx(preview.radius, gs.get_defense_stat(&"tesla_shroom", &"range", 1)),
		"range preview ring on an empty lot (build menu)")
	t.check(previews.show_on(lot2, &"barricade") == null, "no range ring for the barricade")
	preview = previews.show_on(lot2, &"mortar", 3)
	t.check(preview != null and preview.min_radius > 0.0, "mortar preview shows its dead zone")
	events.menu_visibility_changed.emit(false)
	await t.wait_frames(2)
	t.check(not is_instance_valid(preview), "the preview goes away when the menu closes")

	# Tesla Shroom on lot 2: a chain zap through two raiders.
	t.check(gs.build(lot2.site_id, &"tesla_shroom"), "build a Tesla Shroom")
	await t.wait_frames(2)
	var tesla = lot2.building_scene
	var first = _spawn_minion(t, lot2.global_position + Vector2(170, 20))
	var second = _spawn_minion(t, lot2.global_position + Vector2(260, 40))
	var first_hp: int = first.health.current_health
	var second_hp: int = second.health.current_health
	await t.wait_sec(0.5)
	t.check(tesla.zaps >= 1 and &"tesla_zap" in cues2, "the Tesla Shroom zaps (tesla_zap)")
	t.check(tesla.last_chain.size() == 2 and first.health.current_health < first_hp and second.health.current_health < second_hp,
		"the zap chains to the next raider")

	# Dawn: the wall is repaired and blocks again; nothing fires by day.
	tm.advance_phase()
	await t.wait_frames(3)
	t.check(not lot1.is_wrecked() and _tex(lot1.sprite).ends_with("defenses/hd/barricade.png"), "the wall is rebuilt at dawn")
	t.check(player.test_move(Transform2D(0.0, probe), Vector2(0, -70)), "the rebuilt wall blocks again")
	var zaps: int = tesla.zaps
	await t.wait_sec(1.0)
	t.check(tesla.zaps == zaps, "no zaps by day")
	events.sfx_cue.disconnect(on_cue2)


func _site(t, site_name: String):
	for site in t.root.get_tree().get_nodes_in_group("build_site"):
		if String(site.name) == site_name:
			return site
	return null


func _tex(sprite) -> String:
	return sprite.texture.resource_path if sprite and sprite.texture else ""


## The neighbor (and anything else blue) waits far away, frozen.
func _park_enemies(t) -> void:
	for enemy in t.root.get_tree().get_nodes_in_group("enemy"):
		enemy.set_physics_process(false)
		enemy.global_position = Vector2(1850, 260)


## A frozen blue minion standing at `at`.
func _spawn_minion(t, at: Vector2):
	var minion = (load(HELPER_SCENE) as PackedScene).instantiate()
	minion.setup(GameConfig.Team.BLUE, GameConfig.HelperJob.MINION, at, 0)
	_site(t, "DefenseSite1").get_parent().add_child(minion)
	minion.set_physics_process(false)
	return minion
