extends Node2D
## v0.7 F1 FUN (Main/Fun): makes the DAY as exciting as the night.
##
## Day events, planned every dawn (get_plan(day) is a pure function of the day,
## so Progress can ask "is there a goblin today?" before we run):
##   * SUPPLY DROPS (1-2 a day): a cargo plane's shadow sweeps over, a crate
##     parachutes down onto open grass near you. E or any hit opens it: coins,
##     wood, a power-up, an ammo crate or (rare) a free gun. Unopened crates
##     vanish at the next dawn.
##   * the LOOT GOBLIN (some days from GOBLIN_FROM_DAY): a golden thief mushroom
##     that sneaks around, runs and dodges, coughs up coins on every hit (by day:
##     he is an any-time target) and pays a jackpot when caught (KO kind
##     &"goblin"). He escapes with a laugh after GOBLIN_STAY_SEC or at dusk.
##   * the TARGET RANGE (a village building, scenes/fun/target_range/) keeps its
##     best score and its daily round count here (this node is saved: save_id "fun").
##
## Events: fun_event_started(kind, pos) / fun_event_ended(kind, success) with kind
## &"supply_drop", &"loot_goblin" or &"target_range"; sfx_cue for every sound;
## progress_made(&"crate" / &"goblin" / &"range_score").
##
## Tests: automatic events are OFF while Arcade.paused (scripted runs) unless an
## override is set; call spawn_supply_drop(pos) / spawn_goblin(pos) directly and
## pin the loot with loot_override.

const CRATE_SCRIPT := preload("res://scenes/fun/supply_drop/supply_crate.gd")
const PLANE_SCRIPT := preload("res://scenes/fun/supply_drop/plane_shadow.gd")
const GOBLIN_SCENE := preload("res://scenes/fun/loot_goblin/loot_goblin.tscn")

const LOOT_KINDS: Array[StringName] = [&"coins", &"wood", &"powerup", &"ammo", &"gun"]
const AMMO_BUFF := &"ammo_crate"

## Saved (SaveManager "saveable" group).
var save_id := "fun"

## --- Test pins (< 0 / empty = normal) ---
## Supply drops per day.
var drop_count_override: int = -1
## Chance of a goblin day (0..1).
var goblin_chance_override: float = -1.0
## Every crate gives this (&"coins", &"wood", &"powerup", &"ammo", &"gun").
var loot_override: StringName = &""
## false = never start events by itself (spawn_* still work).
var auto_events: bool = true

## Target Range bookkeeping (saved).
var range_best: int = 0
## Day of the last paid round and rounds played that day.
var range_day: int = 0
var range_rounds_today: int = 0

## Loot rolls (seed it in tests if needed).
var rng := RandomNumberGenerator.new()

var _fired: Dictionary = {}       # event key -> true (today)
var _plan_key: String = ""
var _plan: Dictionary = {}
var _goblin: Node2D = null


func _ready() -> void:
	add_to_group("fun_director")
	add_to_group("saveable")
	rng.randomize()
	Events.day_started.connect(_on_day_started)
	Events.night_started.connect(_on_night_started)


func _process(_delta: float) -> void:
	if not _auto_on() or not TimeManager.running or not TimeManager.is_day():
		return
	var player := _player()
	if player == null or player.get("current_interior") != null or _menu_open():
		return
	var p := TimeManager.get_phase_progress()
	var plan := get_plan(GameState.day_number)
	for i in plan.drops.size():
		var key := "drop%d" % i
		if not _fired.has(key) and p >= float(plan.drops[i]) and p < 0.9:
			_fired[key] = true
			spawn_supply_drop()
	if not _fired.has("goblin") and float(plan.goblin) >= 0.0 and p >= float(plan.goblin) and p < 0.75:
		_fired["goblin"] = true
		spawn_goblin()


func _auto_on() -> bool:
	if not auto_events:
		return false
	# Scripted runs (tests) pause the Arcade: no surprise crates unless asked for.
	return not Arcade.paused or drop_count_override >= 0 or goblin_chance_override >= 0.0


func _menu_open() -> bool:
	return get_tree().paused


func _player() -> Node2D:
	return get_tree().get_first_node_in_group("player") as Node2D


## Today's plan: {"drops": [day progress...], "goblin": day progress or -1}.
## Deterministic per day (and the overrides), so other systems can ask ahead.
func get_plan(day: int) -> Dictionary:
	var key := "%d/%d/%.3f" % [day, drop_count_override, goblin_chance_override]
	if key == _plan_key:
		return _plan
	var r := RandomNumberGenerator.new()
	r.seed = ("fun-day-%d" % day).hash()
	var count := drop_count_override
	if count < 0:
		count = GameConfig.SUPPLY_DROPS_PER_DAY.x if day <= 1 else r.randi_range(GameConfig.SUPPLY_DROPS_PER_DAY.x, GameConfig.SUPPLY_DROPS_PER_DAY.y)
	var drops: Array[float] = []
	for i in count:
		var base: float = GameConfig.SUPPLY_DROP_TIMES[mini(i, GameConfig.SUPPLY_DROP_TIMES.size() - 1)]
		drops.append(clampf(base + r.randf_range(-GameConfig.SUPPLY_DROP_JITTER, GameConfig.SUPPLY_DROP_JITTER) + 0.12 * maxi(0, i - 1), 0.03, 0.85))
	var chance := goblin_chance_override
	if chance < 0.0:
		chance = 0.0 if day < GameConfig.GOBLIN_FROM_DAY else (1.0 if day == GameConfig.GOBLIN_FROM_DAY else GameConfig.GOBLIN_DAY_CHANCE)
	var goblin := -1.0
	if r.randf() < chance:
		goblin = GameConfig.GOBLIN_APPEAR_AT + r.randf_range(-GameConfig.GOBLIN_APPEAR_JITTER, GameConfig.GOBLIN_APPEAR_JITTER)
	_plan_key = key
	_plan = {"drops": drops, "goblin": goblin}
	return _plan


func is_goblin_day(day: int) -> bool:
	return float(get_plan(day).goblin) >= 0.0


func get_drop_count(day: int) -> int:
	return get_plan(day).drops.size()


## The goblin running around right now (or null).
func get_goblin() -> Node2D:
	return _goblin if is_instance_valid(_goblin) and not _goblin.is_queued_for_deletion() else null


func get_crates() -> Array:
	return get_tree().get_nodes_in_group("supply_crate")


func _world() -> Node:
	var ysort := get_node_or_null("../Overworld/YSort")
	return ysort if ysort else get_parent()


# --- Supply drops -----------------------------------------------------------------

## Drops a crate at `world_position` (default: a free grass spot near the player).
## The plane's shadow crosses first; the crate lands SUPPLY_DROP_FALL_SEC later.
func spawn_supply_drop(world_position: Vector2 = Vector2.INF) -> Node2D:
	var pos := world_position if world_position != Vector2.INF else pick_drop_spot()
	var plane := PLANE_SCRIPT.new()
	plane.name = "PlaneShadow"
	add_child(plane)
	var lead := plane.fly_over(pos)
	var crate := CRATE_SCRIPT.new()
	crate.name = "SupplyCrate"
	crate.director = self
	crate.delay = lead
	_world().add_child(crate)
	crate.global_position = pos
	Events.sfx_cue.emit(&"plane_flyby", pos)
	Events.fun_event_started.emit(&"supply_drop", pos)
	Arcade.shout("SUPPLY DROP!", &"epic")
	Events.show_message.emit("Supply drop incoming! Open the crate with E (or just shoot it).")
	return crate


## A spot on open grass, in the walk area, away from buildings, 150-360 px from the player.
func pick_drop_spot(near: Vector2 = Vector2.INF) -> Vector2:
	var player := _player()
	var center := near
	if center == Vector2.INF:
		center = player.global_position if player else GameConfig.WALK_AREA.get_center()
	var area := GameConfig.WALK_AREA.grow_individual(-40.0, -30.0, -40.0, -30.0)
	for i in 48:
		var dist := rng.randf_range(GameConfig.SUPPLY_DROP_DISTANCE.x, GameConfig.SUPPLY_DROP_DISTANCE.y)
		var pos := center + Vector2.RIGHT.rotated(rng.randf() * TAU) * Vector2(dist, dist * 0.55)
		if area.has_point(pos) and _spot_is_free(pos, i < 32):
			return pos
	return Vector2(clampf(center.x + 160.0, area.position.x, area.end.x), clampf(center.y + 40.0, area.position.y, area.end.y))


func _spot_is_free(pos: Vector2, need_grass: bool) -> bool:
	if need_grass and not Terrain.is_open_grass(pos):
		return false
	var shape := CircleShape2D.new()
	shape.radius = 40.0
	var query := PhysicsShapeQueryParameters2D.new()
	query.shape = shape
	query.transform = Transform2D(0.0, pos + Vector2(0, -8))
	query.collision_mask = 1 | 8 | 16
	query.collide_with_areas = true
	return get_world_2d().direct_space_state.intersect_shape(query, 1).is_empty()


## Rolls what's in a crate (GameConfig.CRATE_LOOT_WEIGHTS).
func roll_loot() -> StringName:
	if loot_override != &"":
		return loot_override
	var total := 0
	for kind in LOOT_KINDS:
		total += int(GameConfig.CRATE_LOOT_WEIGHTS.get(kind, 0))
	var roll := rng.randi_range(1, maxi(1, total))
	for kind in LOOT_KINDS:
		roll -= int(GameConfig.CRATE_LOOT_WEIGHTS.get(kind, 0))
		if roll <= 0:
			return kind
	return &"coins"


## Guns a crate may give right now: not owned, unlocked by the Town Hall level.
func get_free_gun_options() -> Array[StringName]:
	var out: Array[StringName] = []
	for data in WeaponCatalog.all():
		if data.kind == WeaponData.Kind.GUN and not GameState.owns_weapon(data.id) and GameState.get_weapon_lock_problem(data.id) == "":
			out.append(data.id)
	return out


## Pays a crate's loot at `pos`. Returns what was given (a gun roll with no gun
## to give turns into a double coin jackpot: &"coins").
func give_loot(kind: StringName, pos: Vector2) -> StringName:
	var parent := _world()
	var top := pos + Vector2(0, -40)
	match kind:
		&"wood":
			var wood := GameState.get_crate_wood()
			# Straight into the pile: crate wood isn't "chopped" (goals, medals).
			GameState.wood += wood
			Events.wood_changed.emit(GameState.wood)
			Fx.burst(parent, top, &"wood", Color.WHITE, 1.4)
			Fx.float_text(parent, top, tr("+%d WOOD") % wood, Color(0.95, 0.75, 0.45))
		&"powerup":
			var mayhem := get_tree().get_first_node_in_group("mayhem")
			if mayhem == null:
				return give_loot(&"coins", pos)
			var exclude: Array = [] if TimeManager.is_night() else [&"spore_bomb"]
			var id: StringName = mayhem.pick_powerup(exclude)
			if id == &"spore_bomb" and not TimeManager.is_night():
				id = &"rage"
			mayhem.drop(id, pos + Vector2(0, 6), Vector2(rng.randf_range(-40.0, 40.0), 60.0))
			Fx.float_text(parent, top, "POWER-UP!", Color(1.0, 0.6, 0.95))
		&"ammo":
			var player := _player()
			if player and player.has_method("refill_ammo"):
				player.call("refill_ammo")
			Arcade.add_buff(AMMO_BUFF, {&"magazine": [0.0, GameConfig.CRATE_AMMO_MAGAZINE_MULT],
				&"reload": [0.0, GameConfig.CRATE_AMMO_RELOAD_MULT]}, GameConfig.CRATE_AMMO_BUFF_SEC)
			Fx.float_text(parent, top, "AMMO UP!", Color(1.0, 0.85, 0.35))
			Arcade.shout("LOCKED & LOADED!", &"crit")
		&"gun":
			var options := get_free_gun_options()
			if options.is_empty():
				return _give_coins(pos, 2, "JACKPOT!")
			var id: StringName = options[rng.randi_range(0, options.size() - 1)]
			var data := WeaponCatalog.get_by_id(id)
			# A gift: no coins change hands (and no fake "most coins" record).
			GameState.owned_weapons.append(id)
			Events.weapon_purchased.emit(id)
			GameState.equip_weapon(id)
			Fx.burst(parent, top, &"confetti", Color.WHITE, 1.5)
			Fx.float_text(parent, top, tr("FREE %s!") % tr(data.display_name).to_upper(), Color(1.0, 0.9, 0.4))
			Events.callout.emit("FREE GUN!!", &"epic")
		_:
			return _give_coins(pos, 1, "")
	return kind


func _give_coins(pos: Vector2, mult: int, shout: String) -> StringName:
	var coins := GameState.get_crate_coins() * mult
	GameState.add_coins(coins)
	Events.coin_burst.emit(pos + Vector2(0, -30), coins)
	Fx.float_text(_world(), pos + Vector2(0, -40), tr("+%d COINS") % coins, Color(1.0, 0.86, 0.3))
	if shout != "":
		Arcade.shout(shout, &"epic")
	return &"coins"


## A crate was opened (crate calls this): roll + pay. Returns the loot kind.
func open_crate(pos: Vector2) -> StringName:
	var loot := give_loot(roll_loot(), pos)
	Events.progress_made.emit(&"crate", 1)
	Events.fun_event_ended.emit(&"supply_drop", true)
	return loot


# --- Loot goblin --------------------------------------------------------------------

## Spawns the loot goblin (default: 300-420 px from the player, on open grass).
func spawn_goblin(world_position: Vector2 = Vector2.INF) -> Node2D:
	if get_goblin():
		return get_goblin()
	var pos := world_position
	if pos == Vector2.INF:
		var player := _player()
		var center := player.global_position if player else GameConfig.WALK_AREA.get_center()
		pos = pick_drop_spot(center)
		if player and pos.distance_to(center) < 240.0:
			pos = center + (pos - center).normalized() * 300.0
			pos = Vector2(clampf(pos.x, GameConfig.WALK_AREA.position.x + 40.0, GameConfig.WALK_AREA.end.x - 40.0),
				clampf(pos.y, GameConfig.WALK_AREA.position.y + 30.0, GameConfig.WALK_AREA.end.y - 30.0))
	_goblin = GOBLIN_SCENE.instantiate() as Node2D
	_goblin.name = "LootGoblin"
	_goblin.set("director", self)
	_world().add_child(_goblin)
	_goblin.global_position = pos
	_goblin.call("arrive")
	return _goblin


# --- Target Range -------------------------------------------------------------------

## &"paid" (first round today: pays coins), &"practice", or &"none" (done for today).
func get_range_round_kind() -> StringName:
	if range_day != GameState.day_number:
		return &"paid"
	if range_rounds_today <= GameConfig.RANGE_PRACTICE_ROUNDS:
		return &"practice"
	return &"none"


## A round started (the range calls this). Returns its kind.
func begin_range_round() -> StringName:
	var kind := get_range_round_kind()
	if range_day != GameState.day_number:
		range_day = GameState.day_number
		range_rounds_today = 0
	range_rounds_today += 1
	return kind


## A round ended with `score`: true = new record.
func record_range_score(score: int) -> bool:
	Events.progress_made.emit(&"range_score", maxi(0, score))
	if score > range_best:
		range_best = score
		return true
	return false


# --- Day / night --------------------------------------------------------------------

func _on_day_started(_day: int) -> void:
	_fired = {}
	if TimeManager.resuming:
		# Loaded mid-day: don't replay the morning's events at once.
		var plan := get_plan(GameState.day_number)
		var p := TimeManager.get_phase_progress()
		for i in plan.drops.size():
			if p > float(plan.drops[i]):
				_fired["drop%d" % i] = true
		if p > float(plan.goblin):
			_fired["goblin"] = true
		return
	for crate in get_crates():
		crate.call("vanish")


func _on_night_started(_day: int) -> void:
	var goblin := get_goblin()
	if goblin:
		goblin.call("escape")


# --- Save -----------------------------------------------------------------------------

func save_data() -> Dictionary:
	return {"range_best": range_best, "range_day": range_day, "range_rounds_today": range_rounds_today}


func load_data(data: Dictionary) -> void:
	range_best = maxi(0, int(data.get("range_best", 0)))
	range_day = int(data.get("range_day", 0))
	range_rounds_today = maxi(0, int(data.get("range_rounds_today", 0)))
