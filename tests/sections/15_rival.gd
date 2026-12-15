extends RefCounted
## v0.10 [RIVAL]: the neighbor's purse (income, caps, the dawn purchase and its message),
## his schemes (trample trip with a tell, following you through a door, the ambush in his
## house, Flower Snack, Twin Bombs, hired thugs), the versus rule (no schemes while
## player 2 drives him) and the bosses (MEGA BLUE's new moves, MEGA MOLD, boss_kind).
## Main/Rival is off in scripted runs: the checks start schemes by hand or switch it on
## with enabled_override. Everything is put back at the end.

const ARENA := Vector2(260, 700)
## Far from everything (the player waits here while the neighbor schemes).
const FAR := Vector2(-900, 700)
## Neighbor.State values (no class names that use autoloads in tests).
const MARCH := 1
const CHASE := 3
const EASY := 0
const NORMAL := 1
const HARD := 2
const BRUTAL := 3
## CropSpot.Stage.EMPTY
const EMPTY := 0

var gs: Node
var tm: Node
var events: Node
var medals: Node
var arcade: Node
var player
var neighbor
var duel
var schemes
var director
var ysort: Node
var seen := {"schemes": [], "hurt": [], "messages": [], "bought": [], "trampled": [], "tactics": [],
	"callouts": [], "cues": [], "explosions": []}
var _hooks: Array = []


## Stands in for player 2's NeighborPilot (versus).
class PilotStub extends Node:
	func is_enabled() -> bool:
		return true

	func drive(_delta: float) -> bool:
		return true


func run(t) -> void:
	await _begin(t)
	_check_numbers(t)
	_check_purse(t)
	t.check(not director.is_enabled(), "Main/Rival is off in scripted runs")
	tm.advance_phase()
	await t.wait_frames(3)
	t.check(tm.is_night() and gs.get_rival_coins() == 0 and director.thugs.is_empty() and director.trample_trips_left == 0
		and not director.ambush_planned, "night 1, director off: no pocket money, no thugs, no plans")
	player.health.setup(5000)
	player.set_physics_process(false)
	await _check_trample(t)
	await _check_door(t)
	await _check_director_door(t)
	await _check_versus(t)
	await _check_snack(t)
	await _check_twin_bombs(t)
	await _check_dawn_purchase(t)
	await _check_night_two(t)
	_end()
	await _check_bosses(t)
	_end()


func _begin(t) -> void:
	await t.new_game()
	gs = t.root.get_node("GameState")
	tm = t.root.get_node("TimeManager")
	events = t.root.get_node("Events")
	medals = t.root.get_node("Medals")
	arcade = t.root.get_node("Arcade")
	player = t.get_first_node_in_group("player")
	neighbor = t.get_first_node_in_group("enemy")
	duel = neighbor.get_node("Duel")
	schemes = neighbor.schemes
	director = t.current_scene.get_node("Rival")
	ysort = player.get_parent()
	for key in seen:
		seen[key].clear()
	_hook(events.rival_scheme, func(kind: StringName, _p: Vector2) -> void: seen.schemes.append(kind))
	_hook(events.player_hurt, func(amount: int) -> void: seen.hurt.append(amount))
	_hook(events.show_message, func(text: String) -> void: seen.messages.append(text))
	_hook(events.rival_upgrade_bought, func(id: StringName, level: int) -> void: seen.bought.append([id, level]))
	_hook(events.crop_trampled, func(_p: Vector2, team: int) -> void: seen.trampled.append(team))
	_hook(events.neighbor_tactic, func(kind: StringName, p: Vector2) -> void: seen.tactics.append([kind, p]))
	_hook(events.callout, func(text: String, _style: StringName) -> void: seen.callouts.append(text))
	_hook(events.mayhem_cue, func(kind: StringName, _p: Vector2) -> void: seen.cues.append(kind))
	_hook(events.explosion, func(_p: Vector2, r: float, team: int) -> void: seen.explosions.append([r, team]))


func _hook(sig: Signal, fn: Callable) -> void:
	sig.connect(fn)
	_hooks.append([sig, fn])


## Everything back the way other sections expect it.
func _end() -> void:
	for hook in _hooks:
		(hook[0] as Signal).disconnect(hook[1])
	_hooks.clear()
	Engine.time_scale = 1.0
	gs.set_difficulty(NORMAL)
	gs.neighbor_dodge_chance_override = -1.0
	gs.rival_boss_kind_override = &""
	gs.rival_boss_moves_override = -1
	gs.get_extra(&"rival").clear()
	gs.day_number = 1
	arcade.paused = true
	if is_instance_valid(director):
		director.enabled_override = -1
		director.ambush_chance_override = -1.0
		director.announce_delay_override = -1.0
	if is_instance_valid(player):
		player.set_physics_process(true)
	if is_instance_valid(neighbor):
		neighbor.pilot = null
		neighbor.set_physics_process(true)


func _physics(t, frames: int) -> void:
	for i in frames:
		await t.physics_frame


## Waits (physics frames) until `cond` is true, at most `max_sec`.
func _until(t, cond: Callable, max_sec: float) -> bool:
	for i in int(max_sec * 60.0):
		if cond.call():
			return true
		await t.physics_frame
	return cond.call()


## The neighbor, frozen, at `pos` in `state` with every trick of his on a long cooldown.
func _stage(pos: Vector2, state: int) -> void:
	neighbor.set_physics_process(false)
	schemes.cancel()
	duel.reset()
	neighbor._cancel_gun(false)
	if neighbor._windup > 0.0:
		neighbor._cancel_windup()
	neighbor._detour_time = 0.0
	neighbor._knockback = Vector2.ZERO
	neighbor.velocity = Vector2.ZERO
	neighbor.global_position = pos
	neighbor.state = state
	neighbor._chase_target = null
	neighbor._attack_cooldown = 99.0
	neighbor._gun_cooldown = 99.0
	duel._lunge_cooldown = 99.0
	duel._bomb_cooldown = 99.0
	duel._gap = 0.0
	neighbor.health.setup(gs.get_neighbor_max_hp())
	for key in ["schemes", "hurt", "messages", "trampled", "tactics", "callouts", "explosions"]:
		seen[key].clear()


func _place_player(pos: Vector2) -> void:
	if player.current_interior != null:
		player.enter_area(null, pos)
	player.global_position = pos
	player._knockback = Vector2.ZERO
	player.velocity = Vector2.ZERO
	player.aim = Vector2.RIGHT


func _said(part: String) -> bool:
	return seen.messages.any(func(text: String) -> bool: return text.contains(part))


# --- Numbers -------------------------------------------------------------------------------

func _check_numbers(t) -> void:
	var tables_ok := true
	for table in [GameConfig.RIVAL_TRAMPLE_TRIPS, GameConfig.RIVAL_TRAMPLE_SPOTS, GameConfig.RIVAL_HIDE_PATIENCE_SEC,
			GameConfig.RIVAL_AMBUSH_CHANCE, GameConfig.RIVAL_BUYS_PER_DAWN]:
		tables_ok = tables_ok and table.size() == 4
	t.check(tables_ok, "every per-difficulty [RIVAL] table has 4 values")
	var defs_ok: bool = GameConfig.RIVAL_UPGRADE_ORDER.size() == GameConfig.RIVAL_UPGRADES.size()
	for id in GameConfig.RIVAL_UPGRADE_ORDER:
		var def: Dictionary = GameConfig.RIVAL_UPGRADES.get(id, {})
		defs_ok = defs_ok and def.has_all(["name", "text", "max", "cost", "cost_step", "value"]) and int(def.get("max", 0)) > 0
	t.check(defs_ok and GameConfig.RIVAL_UPGRADES.size() >= 4, "his shopping list: %d upgrades, each with name, text, max, cost" % GameConfig.RIVAL_UPGRADES.size())
	t.check(gs.get_rival_coins() == 0 and gs.get_rival_upgrade_count() == 0 and is_equal_approx(gs.get_rival_hp_mult(), 1.0)
		and is_equal_approx(gs.get_rival_damage_mult(), 1.0) and is_equal_approx(gs.get_neighbor_speed(), GameConfig.NEIGHBOR_SPEED)
		and gs.get_rival_thugs() == 0 and gs.get_rival_tricks().is_empty(),
		"a new run: empty purse, nothing bought, the v0.9 numbers")
	t.check(gs.get_neighbor_trample_trips() == 0 and is_equal_approx(gs.get_ambush_chance(), 0.0), "night 1: no trampling, no ambush yet")
	gs.day_number = GameConfig.RIVAL_TRAMPLE_FROM_NIGHT
	var want: int = GameConfig.RIVAL_TRAMPLE_TRIPS[NORMAL] if GameConfig.NEIGHBOR_TRAMPLES_FLOWERS else 0
	t.check(GameConfig.NEIGHBOR_TRAMPLES_FLOWERS and gs.get_neighbor_trample_trips() == want and want >= 1
		and gs.get_neighbor_trample_spots() == GameConfig.RIVAL_TRAMPLE_SPOTS[NORMAL],
		"GameConfig.NEIGHBOR_TRAMPLES_FLOWERS is on: from night %d he makes %d trip(s) of %d plants a night" % [
			GameConfig.RIVAL_TRAMPLE_FROM_NIGHT, want, GameConfig.RIVAL_TRAMPLE_SPOTS[NORMAL]])
	gs.difficulty = EASY
	t.check(gs.get_neighbor_trample_trips() == 0 and is_equal_approx(gs.get_ambush_chance(), 0.0)
		and gs.get_rival_tricks_available().size() == 1, "EASY: no trampling, no ambush, no Twin Bombs to buy")
	gs.difficulty = BRUTAL
	t.check(gs.get_neighbor_trample_trips() == GameConfig.RIVAL_TRAMPLE_TRIPS[BRUTAL] and gs.get_rival_buys_per_dawn() == GameConfig.RIVAL_BUYS_PER_DAWN[BRUTAL]
		and gs.get_neighbor_hide_patience() < GameConfig.RIVAL_HIDE_PATIENCE_SEC[NORMAL], "BRUTAL: more trips, more shopping, less patience")
	gs.difficulty = NORMAL
	gs.day_number = GameConfig.BLOOD_MOON_EVERY
	t.check(is_equal_approx(gs.get_ambush_chance(), 0.0), "no ambush under a blood moon")
	gs.day_number = 1


func _check_purse(t) -> void:
	var cap: int = gs.get_rival_income_cap()
	t.check(is_equal_approx(gs.rival_earn(10.0, &"pocket"), 10.0) and gs.get_rival_coins() == 10, "rival_earn(): coins into his purse")
	t.check(is_equal_approx(gs.rival_earn(1000.0, &"damage"), float(GameConfig.RIVAL_DAMAGE_INCOME_CAP)), "damage income is capped per night")
	gs.rival_earn(1000.0, &"stolen")
	t.check(gs.get_rival_coins() == cap and is_equal_approx(gs.get_rival_income_total(), float(cap))
		and is_equal_approx(gs.rival_earn(5.0, &"farm"), 0.0), "the night's income is capped (%d coins on night 1)" % cap)
	t.check(gs.get_rival_income_cap(5) > cap, "the cap grows with the nights")
	var lost: int = gs.rival_lose_share(GameConfig.RIVAL_KO_LOSS)
	t.check(lost == floori(cap * GameConfig.RIVAL_KO_LOSS) and gs.get_rival_coins() == cap - lost, "a KO costs him a share of his purse (-%d)" % lost)
	# What he buys: the first thing he can afford in the order, after the last one bought.
	var rival: Dictionary = gs.get_extra(&"rival")
	rival["coins"] = 0.0
	t.check(gs.get_rival_next_purchase() == &"" and not gs.rival_buy(&"toughness"), "too poor: he buys nothing")
	var tough_cost: int = gs.get_rival_upgrade_cost(&"toughness")
	rival["coins"] = float(tough_cost)
	t.check(gs.get_rival_next_purchase() == &"toughness", "he can afford %d coins: Thick Cap is next" % tough_cost)
	var hp_before: int = gs.get_neighbor_max_hp()
	t.check(gs.rival_buy(&"toughness") and gs.get_rival_coins() == 0 and gs.get_rival_level(&"toughness") == 1, "rival_buy(): pays, one level up")
	t.check(gs.get_neighbor_max_hp() == roundi(hp_before * (1.0 + float(GameConfig.RIVAL_UPGRADES[&"toughness"].value))),
		"Thick Cap goes through GameState.get_neighbor_max_hp() (%d -> %d)" % [hp_before, gs.get_neighbor_max_hp()])
	t.check(gs.get_rival_upgrade_cost(&"toughness") == tough_cost + int(GameConfig.RIVAL_UPGRADES[&"toughness"].cost_step), "the next level costs more")
	rival["coins"] = 500.0
	t.check(gs.get_rival_next_purchase() == &"strength", "with a full purse he goes on down his list")
	var dmg_before: int = gs.get_neighbor_damage()
	gs.rival_buy(&"strength")
	gs.rival_buy(&"speed")
	t.check(gs.get_neighbor_damage() == roundi(dmg_before * (1.0 + float(GameConfig.RIVAL_UPGRADES[&"strength"].value)))
		and is_equal_approx(gs.get_neighbor_speed(), GameConfig.NEIGHBOR_SPEED * (1.0 + float(GameConfig.RIVAL_UPGRADES[&"speed"].value))),
		"Heavy Fists and Quick Feet go through GameState too")
	gs.difficulty = HARD
	t.check(gs.get_neighbor_max_hp() == roundi(GameConfig.NEIGHBOR_BASE_HP * GameConfig.DIFFICULTY_ENEMY_HP_MULT[HARD] * gs.get_rival_hp_mult()),
		"difficulty multiplies on top of what he bought")
	gs.difficulty = NORMAL
	for i in 10:
		gs.rival_buy(&"toughness")
	t.check(gs.get_rival_level(&"toughness") == int(GameConfig.RIVAL_UPGRADES[&"toughness"].max) and gs.get_rival_upgrade_cost(&"toughness") == -1,
		"an upgrade stops at its max level")
	gs.rival_buy(&"trick")
	t.check(gs.rival_has_trick(&"snack") and not gs.rival_has_trick(&"twin_bombs")
		and gs.get_rival_upgrade_name(&"trick", 1) == "Flower Snack", "his first Dirty Trick is the Flower Snack")
	t.check(gs.get_rival_purchases().size() == gs.get_rival_upgrade_count() and gs.get_rival_purchases()[0].get("id") == "toughness",
		"what he bought is kept (get_rival_purchases)")
	rival.clear()
	t.check(gs.get_rival_coins() == 0 and gs.get_rival_upgrade_count() == 0, "(purse reset)")


# --- Trample ---------------------------------------------------------------------------------

func _check_trample(t) -> void:
	var plot = t.get_first_node_in_group("red_plot")
	var spots: Array = plot.spots
	for i in 3:
		spots[i].plant()
	_place_player(FAR)
	_stage(spots[0].global_position + Vector2(0, -90), MARCH)
	neighbor.set_physics_process(true)
	t.check(schemes.can_start() and schemes.start_trample(2) and schemes.is_busy() and seen.schemes.has(&"trample_trip"),
		"start_trample(): he sets off for your field")
	var ok: bool = await _until(t, func() -> bool: return schemes.get_scheme_name() == "TRAMPLE_STOMP", 5.0)
	var target = schemes._spot
	t.check(ok and target != null and neighbor.global_position.distance_to(target.global_position) < 12.0, "he walks up to a plant")
	t.check(ok and ysort.get_node_or_null("StompTell") != null and seen.schemes.has(&"trample_windup") and target.stage != EMPTY,
		"the tell: a ring on the plant, which still stands")
	await t.wait_sec(GameConfig.RIVAL_TRAMPLE_TELL_SEC * 0.5)
	t.check(neighbor.sprite.position.y < -8.0 and target.stage != EMPTY, "the tell: he hops up over it")
	ok = await _until(t, func() -> bool: return seen.schemes.has(&"trample"), GameConfig.RIVAL_TRAMPLE_TELL_SEC + 0.5)
	t.check(ok and target.stage == EMPTY and seen.trampled == [GameConfig.Team.RED] and schemes.trampled_tonight == 1,
		"STOMP: the plant is flat (CropSpot.trample, crop_trampled)")
	# The second plant: a hit calls the trip off.
	ok = await _until(t, func() -> bool: return schemes.get_scheme_name() == "TRAMPLE_STOMP", 5.0)
	var second = schemes._spot
	t.check(ok and second != null and second != target, "he goes for the next plant")
	neighbor.take_damage(5, player)
	t.check(not schemes.is_busy() and seen.schemes.has(&"trample_over") and neighbor.state == CHASE and neighbor._chase_target == player,
		"a hit calls the trip off: he turns on you")
	await t.wait_frames(2)
	t.check(ysort.get_node_or_null("StompTell") == null, "the ring is gone")
	await t.wait_sec(GameConfig.RIVAL_TRAMPLE_TELL_SEC + 0.2)
	t.check(second != null and second.stage != EMPTY and schemes.trampled_tonight == 1, "the plant you saved still stands")
	# The limit: a trip of one plant ends by itself.
	_stage(spots[1].global_position + Vector2(0, -90), MARCH)
	neighbor.set_physics_process(true)
	schemes.start_trample(1)
	ok = await _until(t, func() -> bool: return seen.schemes.has(&"trample_over"), 6.0)
	var left := 0
	for i in 3:
		if spots[i].stage != EMPTY:
			left += 1
	t.check(ok and not schemes.is_busy() and schemes.trampled_tonight == 2 and left == 1, "a trip stops at its limit (1 plant, %d left)" % left)
	for i in 3:
		spots[i].trample(null)
	_stage(ARENA, MARCH)
	neighbor.set_physics_process(true)
	t.check(schemes.can_start() and not schemes.start_trample(), "nothing grows on your fields: no trip")


# --- Doors -------------------------------------------------------------------------------------

func _check_door(t) -> void:
	var room = ysort.get_node("RedHouseInterior")
	var out: Vector2 = room.get_exit_position()
	_stage(out + Vector2(110, -6), MARCH)
	player.enter_area(room, room.get_entry_position() + Vector2(-100, -60))
	neighbor.set_physics_process(true)
	t.check(schemes.follow_into(room, 0.5) and schemes.get_scheme_name() == "DOOR_WALK", "follow_into(): he heads for the door of your house")
	var ok: bool = await _until(t, func() -> bool: return seen.schemes.has(&"door_knock"), 5.0)
	await t.wait_frames(2)
	t.check(ok and neighbor.current_interior == null and room.get_node_or_null("DoorKnock") != null and _said("at the door"),
		"the tell: he bangs on the door first (the door shakes, a message)")
	ok = await _until(t, func() -> bool: return seen.schemes.has(&"door_burst"), 1.5)
	t.check(ok and neighbor.current_interior == room and schemes.get_scheme_name() == "INDOORS"
		and room.get_walk_rect().grow(2.0).has_point(neighbor.global_position), "then he bursts in: he is in the room with you")
	neighbor._attack_cooldown = 0.0
	ok = await _until(t, func() -> bool: return not seen.hurt.is_empty(), 6.0)
	t.check(ok and room.get_walk_rect().grow(2.0).has_point(neighbor.global_position), "he fights you in there (%s)" % [seen.hurt])
	t.check(not schemes.follow_into(room) and not schemes.start_trample(), "no second scheme while he is indoors")
	# You leave: he follows you out.
	player.enter_area(null, out + Vector2(-140, -4))
	ok = await _until(t, func() -> bool: return seen.schemes.has(&"door_leave"), GameConfig.RIVAL_DOOR_FOLLOW_OUT_SEC + 1.0)
	t.check(ok and neighbor.current_interior == null and not schemes.is_busy() and neighbor.global_position.distance_to(out) < 40.0
		and neighbor.state == CHASE, "you leave: he comes out after you")
	# You come back out while he is still on his way: never mind.
	_stage(out + Vector2(160, -6), MARCH)
	player.enter_area(room, room.get_entry_position())
	neighbor.set_physics_process(true)
	t.check(schemes.follow_into(room, 0.5), "(on his way again)")
	player.enter_area(null, FAR)
	await _physics(t, 3)
	t.check(not schemes.is_busy() and neighbor.current_interior == null, "you came back out before he got there: he drops it")


## Main/Rival sends him after you by itself (he saw you go in), and he waits at the door
## while a menu is open.
func _check_director_door(t) -> void:
	var room = ysort.get_node("ShopInterior")
	var out: Vector2 = room.get_exit_position()
	director.enabled_override = 1
	_place_player(out + Vector2(0, -4))
	_stage(out + Vector2(120, -4), MARCH)
	neighbor.set_physics_process(true)
	await _physics(t, 3)
	player.enter_area(room, room.get_entry_position() + Vector2(0, -80))
	var ok: bool = await _until(t, func() -> bool: return schemes.get_scheme_name() in ["DOOR_WALK", "DOOR_KNOCK"], 1.0)
	t.check(ok, "the director: he saw you go into the shop and comes after you at once")
	ok = await _until(t, func() -> bool: return seen.schemes.has(&"door_knock"), 5.0)
	events.menu_visibility_changed.emit(true)
	await t.wait_sec(GameConfig.RIVAL_DOOR_KNOCK_SEC + 0.5)
	t.check(ok and neighbor.current_interior == null and schemes.get_scheme_name() == "DOOR_KNOCK", "a menu is open: he waits at the door")
	events.menu_visibility_changed.emit(false)
	ok = await _until(t, func() -> bool: return seen.schemes.has(&"door_burst"), 1.5)
	t.check(ok and neighbor.current_interior == room, "the menu closes: in he comes")
	player.enter_area(null, FAR)
	ok = await _until(t, func() -> bool: return seen.schemes.has(&"door_leave"), GameConfig.RIVAL_DOOR_FOLLOW_OUT_SEC + 1.0)
	t.check(ok and neighbor.current_interior == null, "and out again when you leave")
	director.enabled_override = -1


# --- Versus ----------------------------------------------------------------------------------

func _check_versus(t) -> void:
	var plot = t.get_first_node_in_group("red_plot")
	plot.spots[0].plant()
	_place_player(FAR)
	_stage(plot.spots[0].global_position + Vector2(0, -200), MARCH)
	neighbor.set_physics_process(true)
	t.check(schemes.start_trample(1), "(a trip is on)")
	var stub := PilotStub.new()
	neighbor.pilot = stub
	await t.physics_frame
	await t.physics_frame
	t.check(neighbor.is_piloted() and not schemes.is_busy(), "versus: player 2 takes over and the scheme is called off")
	t.check(not schemes.can_start() and not schemes.start_trample(1) and not schemes.follow_into(ysort.get_node("RedHouseInterior"))
		and not schemes.start_lurk(ysort.get_node("BlueHouseInterior"), 5.0), "versus: no AI schemes while he is piloted")
	neighbor.pilot = null
	stub.free()
	plot.spots[0].trample(null)


# --- His tricks ----------------------------------------------------------------------------------

func _check_snack(t) -> void:
	gs.get_extra(&"rival")["levels"] = {"trick": 1}
	_place_player(FAR)
	_stage(ARENA, MARCH)
	schemes.on_respawned()
	neighbor.set_physics_process(true)
	var max_hp: int = neighbor.health.max_health
	neighbor.take_damage(int(max_hp * 0.7), null)
	var hurt_hp: int = neighbor.health.current_health
	var ok: bool = await _until(t, func() -> bool: return seen.schemes.has(&"snack_start"), 1.5)
	t.check(ok and schemes.get_scheme_name() == "SNACK" and neighbor.health.current_health == hurt_hp,
		"Flower Snack: badly hurt, he stops to munch (the tell)")
	ok = await _until(t, func() -> bool: return seen.schemes.has(&"snack"), GameConfig.RIVAL_SNACK_SEC + 0.5)
	t.check(ok and neighbor.health.current_health == hurt_hp + gs.get_rival_snack_heal(max_hp) and not schemes.is_busy(),
		"left alone he heals %d HP" % gs.get_rival_snack_heal(max_hp))
	neighbor.take_damage(neighbor.health.current_health - int(max_hp * 0.3), null)
	await t.wait_sec(0.4)
	t.check(seen.schemes.count(&"snack_start") == 1, "one snack per life")
	# A new life, and this time you hit him while he munches.
	schemes.on_respawned()
	ok = await _until(t, func() -> bool: return seen.schemes.count(&"snack_start") == 2, 1.5)
	var hp: int = neighbor.health.current_health
	neighbor.take_damage(1, player)
	await t.wait_sec(GameConfig.RIVAL_SNACK_SEC + 0.3)
	t.check(ok and neighbor.health.current_health == hp - 1 and seen.schemes.count(&"snack") == 1, "a hit stops the snack: no heal")
	gs.get_extra(&"rival").clear()
	_stage(ARENA, MARCH)
	neighbor._reset_stats()


func _check_twin_bombs(t) -> void:
	gs.day_number = 2
	gs.get_extra(&"rival")["levels"] = {"trick": 2}
	t.check(gs.rival_has_trick(&"twin_bombs"), "(he bought Twin Bombs)")
	_place_player(ARENA)
	_stage(ARENA + Vector2(320, 0), MARCH)
	duel._bomb_cooldown = 0.0
	neighbor.set_physics_process(true)
	var throws := func() -> Array:
		return seen.tactics.filter(func(e: Array) -> bool: return e[0] == &"bomb_throw")
	var ok: bool = await _until(t, func() -> bool: return throws.call().size() == 2, 3.0)
	neighbor.set_physics_process(false)
	var thrown: Array = throws.call()
	t.check(ok and seen.schemes.count(&"twin_bomb") == 1, "Twin Bombs: a second bomb right after the first")
	if thrown.size() == 2:
		var apart: float = (thrown[0][1] as Vector2).distance_to(thrown[1][1])
		t.check(apart >= GameConfig.RIVAL_TWIN_BOMB_SPREAD - 1.0, "it lands where you would run to (%d px from the first)" % roundi(apart))
	ok = await _until(t, func() -> bool: return seen.explosions.size() == 2, 3.0)
	t.check(ok and seen.hurt == [gs.get_neighbor_bomb_damage()], "each has its ring: standing in the first hurts once (%s)" % [seen.hurt])
	await t.wait_frames(3)
	gs.get_extra(&"rival").clear()
	gs.day_number = 1
	_stage(ARENA, MARCH)


# --- Dawn: he goes shopping -----------------------------------------------------------------------

func _check_dawn_purchase(t) -> void:
	_place_player(FAR)
	_stage(ARENA, MARCH)
	neighbor.set_physics_process(true)
	director.enabled_override = 1
	director.announce_delay_override = 0.0
	var rival: Dictionary = gs.get_extra(&"rival")
	rival.clear()
	var cost: int = int(GameConfig.RIVAL_UPGRADES[&"toughness"].cost)
	rival["coins"] = float(cost + 1)
	var hp_plain: int = gs.get_neighbor_max_hp()
	tm.advance_phase()
	await t.wait_frames(3)
	t.check(tm.is_day() and gs.day_number == 2, "(dawn of day 2)")
	t.check(seen.bought.size() == 1 and seen.bought[0][0] == &"toughness" and seen.bought[0][1] == 1,
		"at dawn he buys one upgrade (rival_upgrade_bought: %s)" % [seen.bought])
	t.check(gs.get_rival_level(&"toughness") == 1 and gs.get_rival_coins() == 1 and gs.get_rival_upgrade_count() == 1, "one a dawn, paid from his purse")
	t.check(director.last_announcement.contains("Thick Cap") and director.last_announcement.contains("+8% health")
		and seen.messages.has(director.last_announcement), "the player is told what he bought: \"%s\"" % director.last_announcement)
	t.check(gs.get_neighbor_max_hp() > hp_plain, "and he is tougher for it")
	t.check(gs.get_rival_purchases().size() == 1 and int(gs.get_rival_purchases()[0].get("day", 0)) == 2, "the purchase is in the save extras")


# --- Night 2 with the director on: pocket money, thugs, the ambush, a trample trip ----------------

func _check_night_two(t) -> void:
	var rival: Dictionary = gs.get_extra(&"rival")
	rival["levels"]["minions"] = 1
	director.ambush_chance_override = 1.0
	var coins: int = gs.get_rival_coins()
	for key in ["schemes", "hurt", "messages", "callouts"]:
		seen[key].clear()
	tm.advance_phase()
	await t.wait_frames(3)
	t.check(tm.is_night() and gs.get_rival_coins() == coins + gs.get_rival_allowance()
		and is_equal_approx(float(gs.get_rival_income().get("pocket", 0.0)), float(gs.get_rival_allowance())),
		"nightfall: pocket money (+%d)" % gs.get_rival_allowance())
	t.check(director.thugs.size() == 1 and seen.schemes.has(&"thugs") and is_instance_valid(director.thugs[0])
		and director.thugs[0].is_in_group("enemy"), "Hired Thugs: one extra minion at his side tonight")
	t.check(director.trample_trips_left == gs.get_neighbor_trample_trips() and director.trample_trips_left >= 1, "a trample trip is planned")
	rival["levels"].erase("minions")
	director._spawn_thugs()
	t.check(director.thugs.is_empty(), "(thugs sent home)")

	# The ambush (chance pinned to 1): he slips into his own house.
	var room = ysort.get_node("BlueHouseInterior")
	var door = ysort.get_node("BlueHouseDoor")
	var out: Vector2 = room.get_exit_position()
	neighbor.global_position = out + Vector2(110, -6)
	var ok: bool = await _until(t, func() -> bool: return seen.schemes.has(&"lurk"), 6.0)
	t.check(ok and schemes.is_hidden() and not neighbor.visible and neighbor.current_interior == room and schemes.get_scheme_name() == "LURK",
		"ambush night: he slips into his own house and hides")
	t.check(_said("very quiet") and String(door.get_interact_prompt()).contains("too quiet"), "you are told, and his door says so")
	var hp: int = neighbor.health.current_health
	neighbor.take_damage(50, player)
	t.check(neighbor.health.current_health == hp, "hidden: nothing to hit")
	player.enter_area(room, room.get_entry_position())
	await t.wait_sec(0.5)
	t.check(schemes.get_scheme_name() == "LURK" and room.get_node_or_null("AmbushTell") == null, "you step in: he waits for you to come closer")
	t.check(neighbor.global_position.distance_to(room.global_position + GameConfig.RIVAL_AMBUSH_HIDING_SPOT) < 2.0, "(he is at his hiding place)")
	player.global_position = neighbor.global_position + Vector2(100, 78)
	ok = await _until(t, func() -> bool: return seen.schemes.has(&"ambush_tell"), 0.5)
	await t.wait_frames(2)
	t.check(ok and schemes.get_scheme_name() == "AMBUSH_TELL" and room.get_node_or_null("AmbushTell") != null and schemes.is_hidden()
		and not seen.schemes.has(&"ambush"), "the tell: his hiding place rattles before he jumps")
	ok = await _until(t, func() -> bool: return seen.schemes.has(&"ambush"), GameConfig.RIVAL_AMBUSH_TELL_SEC + 0.5)
	var ring = ysort.get_node_or_null("PounceTell")
	t.check(ok and schemes.get_scheme_name() == "POUNCE" and neighbor.visible and schemes.ambush_fight and seen.callouts.has("AMBUSH!"),
		"AMBUSH: he jumps out")
	t.check(ring != null and ring.global_position.distance_to(player.global_position) < 2.0, "a ring marks where he lands")
	t.check(not String(door.get_interact_prompt()).contains("too quiet"), "(his door's prompt is back to normal)")
	seen.hurt.clear()
	ok = await _until(t, func() -> bool: return schemes.get_scheme_name() == "INDOORS", GameConfig.RIVAL_POUNCE_SEC + 0.5)
	t.check(ok and seen.hurt == [gs.get_neighbor_lunge_damage()], "standing in the ring hurts (%s)" % [seen.hurt])
	# Win the fight his ambush started.
	var won: int = medals.get_stat("ambushes_won")
	var my_coins: int = gs.coins
	var purse: int = gs.get_rival_coins()
	neighbor.take_damage(999999, player)
	await t.wait_frames(2)
	t.check(neighbor.is_knocked_out() and medals.get_stat("ambushes_won") == won + 1 and seen.schemes.has(&"ambush_won"),
		"knock him out in that fight: an ambush won (Medals \"ambushes_won\")")
	t.check(gs.coins == my_coins + gs.get_neighbor_ko_reward() + gs.get_ambush_win_coins() and _said("Ambush beaten"), "with a bonus on top of the KO coins")
	t.check(gs.get_rival_coins() == purse - floori(purse * GameConfig.RIVAL_KO_LOSS) and seen.schemes.has(&"purse_lost"), "and the KO empties part of his purse")
	t.check(neighbor.current_interior == null and not schemes.is_busy() and not schemes.is_hidden(), "(scheme over)")

	# He comes back; later that night the director sends him to your flowers.
	_place_player(FAR)
	var plot = t.get_first_node_in_group("red_plot")
	plot.spots[0].plant()
	seen.messages.clear()
	seen.schemes.clear()
	Engine.time_scale = 8.0
	for i in 600:
		await t.physics_frame
		if neighbor.visible:
			break
	Engine.time_scale = 1.0
	t.check(neighbor.visible and not neighbor.is_knocked_out(), "(he respawned)")
	tm.time_left = tm.get_phase_length() * (1.0 - GameConfig.RIVAL_TRAMPLE_AT[0] - 0.05)
	ok = await _until(t, func() -> bool: return seen.schemes.has(&"trample_trip"), 2.0)
	t.check(ok and _said("going for your flowers") and director.trample_trips_left == gs.get_neighbor_trample_trips() - 1,
		"the director: a third of the night gone, he sets off to stomp your flowers (with a warning)")
	neighbor.take_damage(1, player)
	await t.wait_frames(2)
	t.check(not schemes.is_busy(), "(and a hit sends him packing)")
	plot.spots[0].trample(null)
	director.enabled_override = -1
	director.ambush_chance_override = -1.0
	director.announce_delay_override = -1.0


# --- Bosses ----------------------------------------------------------------------------------------

func _check_bosses(t) -> void:
	await _begin(t)
	var mayhem = t.current_scene.get_node("Mayhem")
	var moon: int = GameConfig.BLOOD_MOON_EVERY
	# Which boss, which moves: the calendar of the real game (GameState.is_rival_live()).
	t.check(gs.get_boss_kind_for(moon) == &"mega_blue" and gs.get_boss_extra_move_count_for(moon) == 0, "first blood moon: MEGA BLUE as you know him")
	t.check(gs.get_boss_kind_for(moon * 2) == &"mega_mold" and gs.get_boss_extra_move_count_for(moon * 2) == 1,
		"second blood moon: the variant MEGA MOLD, and the boss has learned a move")
	t.check(gs.get_boss_kind_for(gs.run_nights) == &"mega_blue" and gs.get_boss_extra_move_count_for(gs.run_nights) == 2,
		"Final Night: MEGA BLUE with both new moves")
	t.check(gs.get_boss_kind(moon * 2) == &"mega_blue" and gs.get_boss_extra_moves(moon * 2).is_empty(), "tests: always plain MEGA BLUE")
	arcade.paused = false
	t.check(not gs.is_rival_live() and not director.is_enabled() and gs.get_boss_kind(moon * 2) == &"mega_blue"
		and gs.get_boss_extra_moves(moon * 2).is_empty(), "scripted runs with the arcade layer on (shots, the trailer): his plans and the calendar stay off")
	arcade.paused = true
	gs.rival_boss_moves_override = 2
	var both: Array = gs.get_boss_extra_moves(moon)
	t.check(both.size() == 2 and both[0] == &"leap" and both[1] == &"barrage" and gs.get_boss_new_move(moon) == &"barrage",
		"rival_boss_moves_override: the leap first, then the barrage")
	gs.rival_boss_moves_override = -1
	gs.rival_boss_kind_override = &"mega_mold"
	t.check(gs.get_boss_kind(moon) == &"mega_mold" and gs.get_boss_name(&"mega_mold") == "MEGA MOLD", "rival_boss_kind_override picks the kind")
	gs.rival_boss_kind_override = &""

	gs.day_number = moon
	gs.rival_boss_moves_override = 1
	tm.advance_phase()
	await t.wait_frames(2)
	var brain = neighbor.boss
	t.check(neighbor.is_boss() and brain.boss_kind == &"mega_blue" and brain.extra_moves.size() == 1 and brain.extra_moves[0] == &"leap"
		and brain.is_new_boss(), "MEGA BLUE with a learned move (BossBrain.boss_kind, extra_moves)")
	player.health.setup(5000)
	player.set_physics_process(false)
	var leap_damage: int = brain.get_move_damage(GameConfig.BOSS_LEAP_DAMAGE)

	# LEAP: the ring follows you, locks, and you step out.
	neighbor.global_position = Vector2(900, 700)
	neighbor._knockback = Vector2.ZERO
	_place_player(Vector2(600, 700))
	seen.hurt.clear()
	brain.force_move(&"leap")
	var ok: bool = await _until(t, func() -> bool: return brain.get_move_name() == "LEAP_WINDUP", 3.0)
	var ring = ysort.get_node_or_null("LeapTelegraph")
	t.check(ok and ring != null and ring.global_position.distance_to(player.global_position) < 2.0, "LEAP: a ring on you is the tell")
	await t.wait_sec(0.2)
	player.global_position = Vector2(600, 640)
	await t.physics_frame
	await t.physics_frame
	t.check(ring != null and is_instance_valid(ring) and ring.global_position.distance_to(Vector2(600, 640)) < 2.0, "the ring follows you at first")
	await t.wait_sec(GameConfig.BOSS_LEAP_WINDUP_SEC * GameConfig.BOSS_LEAP_LOCK_AT)
	player.global_position = Vector2(360, 640)
	ok = await _until(t, func() -> bool: return seen.cues.has(&"leap"), GameConfig.BOSS_LEAP_WINDUP_SEC + GameConfig.BOSS_LEAP_AIR_SEC + 0.5)
	neighbor.set_physics_process(false)
	t.check(ok and neighbor.global_position.distance_to(Vector2(600, 640)) < 4.0 and seen.hurt.is_empty(),
		"then it locks: he lands on it, and you stepped out in time")
	# ...and a leap on a standing player.
	_place_player(neighbor.global_position + Vector2(-300, 0))
	seen.hurt.clear()
	seen.cues.clear()
	neighbor.set_physics_process(true)
	brain.force_move(&"leap")
	ok = await _until(t, func() -> bool: return seen.cues.has(&"leap"), 4.0)
	neighbor.set_physics_process(false)
	t.check(ok and seen.hurt == [leap_damage], "standing in the ring: the landing hurts (%s, want %d)" % [seen.hurt, leap_damage])

	# BARRAGE: a volley of spore bombs, each with its ring.
	_place_player(neighbor.global_position + Vector2(-320, 0))
	seen.hurt.clear()
	seen.cues.clear()
	seen.explosions.clear()
	neighbor.set_physics_process(true)
	brain.force_move(&"barrage")
	ok = await _until(t, func() -> bool: return seen.cues.has(&"barrage_windup"), 3.0)
	t.check(ok and brain.get_move_name() == "BARRAGE_WINDUP" and not seen.cues.has(&"barrage"), "BARRAGE: he leans back and shouts first (the tell)")
	ok = await _until(t, func() -> bool: return seen.cues.count(&"barrage") == GameConfig.BOSS_BARRAGE_BOMBS, 3.0)
	neighbor.set_physics_process(false)
	var bombs: Array = ysort.get_children().filter(func(n: Node) -> bool: return n.has_method("is_landed"))
	t.check(ok and bombs.size() == GameConfig.BOSS_BARRAGE_BOMBS, "he lobs %d spore bombs (%d in the air)" % [GameConfig.BOSS_BARRAGE_BOMBS, bombs.size()])
	t.check(not bombs.is_empty() and bombs.all(func(b: Node) -> bool: return b.get_node("Ring").visible), "every bomb draws its blast ring")
	ok = await _until(t, func() -> bool: return seen.explosions.size() == GameConfig.BOSS_BARRAGE_BOMBS, 4.0)
	t.check(ok and seen.hurt.has(brain.get_move_damage(GameConfig.BOSS_BARRAGE_DAMAGE)), "the one thrown at you hurts if you stand still (%s)" % [seen.hurt])

	# MEGA MOLD: set boss_kind (what a loaded save does) and the look and moves follow.
	brain.boss_kind = &"mega_mold"
	await t.wait_frames(3)
	t.check(brain.boss_kind == &"mega_mold" and brain.extra_moves.has(&"barrage") and brain.is_new_boss(), "boss_kind = mega_mold: he knows the barrage")
	t.check(String(brain._sheet).get_file() == "boss_mega_mold.png" and brain.look.texture != null
		and String(brain.look.texture.resource_path).get_file() == "boss_mega_mold.png", "MEGA MOLD has his own sheet")
	t.check(is_equal_approx(brain._kind_speed_mult(), GameConfig.MOLD_SPEED_MULT) and is_equal_approx(brain._kind_cooldown_mult(), GameConfig.MOLD_MOVE_COOLDOWN_MULT),
		"slower on his feet, quicker with his moves")
	t.check(String(mayhem.boss_bar._name.text).contains("MEGA MOLD"), "the boss bar shows his name")
	brain.boss_kind = &"nonsense"
	t.check(brain.boss_kind == &"mega_blue", "an unknown kind falls back to MEGA BLUE")
	brain.boss_kind = &"mega_mold"
	var beaten: int = medals.get_stat("new_bosses_beaten")
	seen.messages.clear()
	neighbor.set_physics_process(true)
	neighbor.take_damage(999999, player)
	await t.wait_frames(2)
	t.check(neighbor.is_knocked_out() and not neighbor.is_boss() and medals.get_stat("new_bosses_beaten") == beaten + 1,
		"beating a new boss bumps Medals \"new_bosses_beaten\"")
	t.check(_said("MEGA MOLD is down") and String(mayhem.boss_bar._name.text).contains("MEGA MOLD"), "the message and the DEFEATED bar name him")
