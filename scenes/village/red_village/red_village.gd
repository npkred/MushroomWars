class_name RedVillage
extends Node2D
## v0.7 (V1): your village's people. Keeps one Villager per bed
## (GameState.get_population(): Town Hall beds + Mushroom Homes), collects their
## tax at dawn, arms the militia at night (Armory), makes them chat and cheer.
##
## Villagers are not saved: they come back from GameState (same name and look per
## bed slot). New ones walk in from the west edge when beds are added.
## Emits Events.population_changed(Team.RED, count, capacity).
##
## Lives in Overworld/YSort (villagers are added next to it, so they y-sort).

const VILLAGER_SCENE := preload("res://scenes/village/villager/villager.tscn")
const LOOKS: Array[StringName] = [&"villager_red_1", &"villager_red_2", &"villager_red_3", &"villager_red_4",
	&"villager_red_5", &"villager_red_6"]
## Newcomers walk in from here (the west edge of the road).
const ARRIVE_FROM := Vector2(-1395, 862)
## Places villagers like to hang around (besides buildings), world positions.
const PLAZA_SPOTS: Array[Vector2] = [Vector2(-830, 745), Vector2(-1080, 745), Vector2(-560, 790), Vector2(-300, 890),
	Vector2(40, 880), Vector2(250, 900), Vector2(560, 880), Vector2(-1300, 740), Vector2(-450, 900)]
## A chatter sound at most this often (seconds).
const CHATTER_CUE_GAP := 3.0

@export var town_hall_path: NodePath = ^"../RedHouse"

var villagers: Array[Villager] = []
## v0.8 tests: -1 = automatic (villagers don't take day jobs while Arcade.paused,
## i.e. in scripted runs), 0 = off, 1 = on.
var jobs_enabled_override: int = -1
var _rng := RandomNumberGenerator.new()
var _chat_timer: float = 3.0
var _cue_cooldown: float = 0.0
var _arrivals: Array[Villager] = []


func _ready() -> void:
	add_to_group("red_village")
	_rng.seed = 7311
	Events.building_built.connect(_on_building_built)
	Events.building_upgraded.connect(_on_building_upgraded)
	Events.village_level_changed.connect(_on_village_level_changed)
	Events.day_started.connect(_on_day_started)
	Events.night_started.connect(_on_night_started)
	Events.game_loaded.connect(func() -> void: sync_population(false))
	Events.building_wrecked.connect(_on_building_wrecked)
	Events.building_repaired.connect(func(_site: String) -> void: _assign_militia())
	Events.wave_cleared.connect(func(_w: int, _t: int) -> void: _militia_shout())
	Events.all_waves_cleared.connect(func(_n: int, _b: int) -> void: cheer_all(VillageLines.MILITIA_LINES))
	Events.villager_jobs_changed.connect(func(_f: int, _w: int) -> void: _assign_jobs())
	sync_population.call_deferred(false)


func get_town_hall() -> Node2D:
	return get_node_or_null(town_hall_path) as Node2D


func get_count() -> int:
	return villagers.size()


# --- Population ----------------------------------------------------------------------

## Matches the villagers to the beds. announce = newcomers walk in from the west.
## v0.8: newcomers get a day job (GameState.fit_villager_jobs()), then every
## villager gets its job (_assign_jobs: the first slots farm, the next chop wood).
func sync_population(announce: bool) -> void:
	if not is_inside_tree():
		return
	var want := GameState.get_population()
	var added := 0
	while villagers.size() < want:
		_spawn(villagers.size(), announce)
		added += 1
	while villagers.size() > want:
		var v: Villager = villagers.pop_back()
		if is_instance_valid(v):
			Fx.burst(get_parent(), v.global_position + Vector2(0, -16), &"poof", Color.WHITE, 0.5)
			v.queue_free()
	for v in villagers:
		v.home_position = _home_for(v.slot)
	if announce and added > 0:
		var names: Array[String] = []
		for i in range(villagers.size() - added, villagers.size()):
			names.append(villagers[i].display_name)
		if added == 1:
			Events.show_message.emit(tr("%s moved into your village!") % names[0])
		else:
			Events.show_message.emit(tr("%d new villagers moved in: %s!") % [added, ", ".join(names)])
	if TimeManager.is_night():
		_assign_militia()
	GameState.fit_villager_jobs()
	_assign_jobs()
	Events.population_changed.emit(GameConfig.Team.RED, villagers.size(), GameState.get_population_capacity())


func _spawn(slot: int, announce: bool) -> void:
	var v := VILLAGER_SCENE.instantiate() as Villager
	var names := VillageLines.RED_NAMES
	var vname := names[(slot * 7 + 3) % names.size()]
	if slot >= names.size():
		vname += " Jr."
	var look: StringName = LOOKS[(slot * 5 + 1) % LOOKS.size()]
	var size := lerpf(GameConfig.VILLAGER_SCALE.x, GameConfig.VILLAGER_SCALE.y, fposmod(slot * 0.618 + 0.3, 1.0))
	var home := _home_for(slot)
	v.setup(GameConfig.Team.RED, slot, vname, look, home, size)
	v.village = self
	if announce:
		# Newcomers walk in along the road from the west edge, in a little queue.
		var n := _arrivals.size()
		v.position = (ARRIVE_FROM + Vector2(-14.0 * (n % 4), 16.0 * (n % 3) - 10.0)).clamp(
			GameConfig.WALK_AREA.position, GameConfig.WALK_AREA.end)
	else:
		v.position = home + Vector2(_rng.randf_range(-60, 60), _rng.randf_range(6, 40))
	get_parent().add_child(v)
	villagers.append(v)
	if announce:
		_arrivals.append(v)
		v.state = Villager.State.WANDER
		v._goal = home + Vector2(_rng.randf_range(-40, 40), 30)
		v._timer = 40.0
		v.say(VillageLines.MOVE_IN_LINES[_rng.randi() % VillageLines.MOVE_IN_LINES.size()], 3.0)
		_forget_arrival(v)


func _forget_arrival(v: Villager) -> void:
	await Fx.node_timer(self, 8.0)
	_arrivals.erase(v)


## Where villager `slot` sleeps: the Town Hall's beds first, then each home's.
func _home_for(slot: int) -> Vector2:
	var hall := get_town_hall()
	var beds := GameState.get_town_hall_housing()
	if slot < beds or hall == null:
		return (hall.global_position if hall else Vector2(462, 842)) + Vector2(-40 + 26 * (slot % 4), 18)
	var left := slot - beds
	for site in _sites():
		var data: BuildingData = site.get_building()
		if data == null or data.housing <= 0:
			continue
		var n: int = data.housing * site.get_level()
		if left < n:
			return site.global_position + Vector2(-20 + 20 * (left % 3), 20)
		left -= n
	return hall.global_position + Vector2(0, 20)


func _sites() -> Array:
	return get_tree().get_nodes_in_group("build_site")


## A place for `v` to walk to: near a building, a plaza or its home.
func random_spot(v: Villager) -> Vector2:
	var roll := _rng.randf()
	var spot: Vector2
	if roll < 0.25:
		spot = v.home_position
	elif roll < 0.65:
		var built: Array = []
		for site in _sites():
			if site.get_building() != null:
				built.append(site)
		var hall := get_town_hall()
		if built.is_empty() or (_rng.randf() < 0.3 and hall):
			spot = hall.global_position + Vector2(_rng.randf_range(-120, 140), 40) if hall else v.home_position
		else:
			spot = (built[_rng.randi() % built.size()] as Node2D).global_position + Vector2(0, 30)
	else:
		spot = PLAZA_SPOTS[_rng.randi() % PLAZA_SPOTS.size()]
	spot += Vector2(_rng.randf_range(-50, 50), _rng.randf_range(-10, 24))
	return spot.clamp(GameConfig.WALK_AREA.position, GameConfig.WALK_AREA.end)


# --- Day jobs (v0.8) ----------------------------------------------------------------

## Gives every villager its day job from GameState.villager_jobs (by slot).
func _assign_jobs() -> void:
	var farm := GameState.get_villager_job_count(&"farm")
	var wood := GameState.get_villager_job_count(&"wood")
	for i in villagers.size():
		var v := villagers[i]
		if is_instance_valid(v):
			v.set_job(&"farm" if i < farm else (&"wood" if i < farm + wood else &""))


## Do villagers go to work right now? (Off in tests unless jobs_enabled_override = 1.)
func jobs_enabled() -> bool:
	if jobs_enabled_override >= 0:
		return jobs_enabled_override == 1
	return not Arcade.paused


## Villagers on `job` (&"farm", &"wood", &"" = free).
func get_workers(job: StringName) -> Array[Villager]:
	var list: Array[Villager] = []
	for v in villagers:
		if is_instance_valid(v) and v.job == job:
			list.append(v)
	return list


# --- Day / night ---------------------------------------------------------------------

func _on_day_started(_day: int) -> void:
	for v in villagers:
		if is_instance_valid(v):
			v.set_militia(&"", v.militia_post)
			v.begin_day()
	if not TimeManager.resuming:
		collect_tax()


## Dawn: every villager pays GameState.get_tax_per_villager(), buildings pay
## their dawn income (market stall Lv 2+). Returns the coins collected.
func collect_tax() -> int:
	var tax := GameState.get_dawn_tax()
	if tax <= 0:
		return 0
	GameState.add_coins(tax)
	var hall := get_town_hall()
	var at := hall.global_position + Vector2(0, -120) if hall else Vector2.ZERO
	Events.coin_burst.emit(at, tax)
	Events.sfx_cue.emit(&"tax_collected", at)
	Events.show_message.emit(tr("Tax day! %d villagers paid %d coins.") % [villagers.size(), tax])
	if hall:
		Fx.float_text(get_parent(), at, tr("+%d tax") % tax, Color(1.0, 0.86, 0.3))
	var speakers := 0
	for v in villagers:
		if speakers >= GameConfig.VILLAGER_MAX_BUBBLES:
			break
		if is_instance_valid(v) and v.visible and _rng.randf() < 0.5:
			v.say(VillageLines.TAX_LINES[_rng.randi() % VillageLines.TAX_LINES.size()])
			speakers += 1
	return tax


func _on_night_started(_day: int) -> void:
	_assign_militia()
	for v in villagers:
		if is_instance_valid(v):
			v.on_night_started()


## The Armory's gun and how many villagers carry one tonight.
func _assign_militia() -> void:
	var count := 0
	var gun: StringName = &""
	var best_level := 0
	for site in _sites():
		var data: BuildingData = site.get_building()
		if data == null or data.militia_per_level.is_empty() or not site.is_working():
			continue
		count += int(BuildingData.at_level(data.militia_per_level, site.get_level(), 0))
		if site.get_level() > best_level:
			best_level = site.get_level()
			gun = GameState.get_building_gun(site.site_id)
	count = mini(count, villagers.size())
	var hall := get_town_hall()
	var center := hall.global_position if hall else Vector2(462, 842)
	var posts := GameConfig.MILITIA_POSTS
	for i in villagers.size():
		var v := villagers[i]
		if not is_instance_valid(v):
			continue
		var post := center + posts[i % posts.size()] + Vector2(12.0 * (i / posts.size()), 10.0 * (i / posts.size()))
		v.set_militia(gun if i < count and TimeManager.is_night() else &"", post)


func get_militia() -> Array[Villager]:
	var list: Array[Villager] = []
	for v in villagers:
		if is_instance_valid(v) and v.is_militia():
			list.append(v)
	return list


func _militia_shout() -> void:
	var shouted := 0
	for v in get_militia():
		if shouted >= 2:
			break
		if v.visible and not v.is_knocked_out():
			v.say(VillageLines.MILITIA_LINES[_rng.randi() % VillageLines.MILITIA_LINES.size()], 1.6)
			shouted += 1


# --- Reactions -----------------------------------------------------------------------

func _on_building_built(site_id: String, _building_id: StringName) -> void:
	sync_population(true)
	_cheer_near(site_id, VillageLines.BUILD_LINES)


func _on_building_upgraded(site_id: String, _level: int) -> void:
	sync_population(true)
	_cheer_near(site_id, VillageLines.CHEER_LINES)
	if TimeManager.is_night():
		_assign_militia()


func _on_village_level_changed(_level: int, upgraded: bool) -> void:
	sync_population(upgraded)
	if upgraded:
		var hall := get_town_hall()
		Events.sfx_cue.emit(&"village_upgrade", hall.global_position if hall else Vector2.ZERO)
		cheer_all(VillageLines.CHEER_LINES)


func _on_building_wrecked(site_id: String) -> void:
	_assign_militia()
	var site := get_parent().get_node_or_null(site_id) as Node2D
	if site == null:
		return
	for v in villagers:
		if is_instance_valid(v) and v.visible and v.global_position.distance_to(site.global_position) < 260.0:
			v.say(VillageLines.HURT_BUILDING_LINES[_rng.randi() % VillageLines.HURT_BUILDING_LINES.size()], 1.6)
			return


## Everybody who is awake jumps for joy; a few of them shout one of `lines`.
func cheer_all(lines: Array) -> void:
	var said := 0
	for v in villagers:
		if not is_instance_valid(v):
			continue
		var line := ""
		if said < GameConfig.VILLAGER_MAX_BUBBLES and _rng.randf() < 0.45:
			line = lines[_rng.randi() % lines.size()]
			said += 1
		v.cheer(line)
	if not villagers.is_empty():
		var hall := get_town_hall()
		Events.sfx_cue.emit(&"villager_cheer", hall.global_position if hall else Vector2.ZERO)


func _cheer_near(site_id: String, lines: Array) -> void:
	var site := get_parent().get_node_or_null(site_id) as Node2D
	if site == null:
		return
	var said := 0
	var cheered := 0
	for v in villagers:
		if not is_instance_valid(v) or v.global_position.distance_to(site.global_position) > 420.0:
			continue
		var line := ""
		if said < 2 and _rng.randf() < 0.6:
			line = lines[_rng.randi() % lines.size()]
			said += 1
		v.cheer(line)
		cheered += 1
	if cheered > 0:
		Events.sfx_cue.emit(&"villager_cheer", site.global_position)


# --- Chatter -------------------------------------------------------------------------

func _process(delta: float) -> void:
	_cue_cooldown = maxf(0.0, _cue_cooldown - delta)
	_chat_timer -= delta
	if _chat_timer > 0.0:
		return
	var crowd := maxf(1.0, villagers.size() / 4.0)
	_chat_timer = _rng.randf_range(GameConfig.VILLAGER_CHAT_SEC.x, GameConfig.VILLAGER_CHAT_SEC.y) / crowd
	if TimeManager.is_day():
		_try_chat()


static func count_talking(tree: SceneTree) -> int:
	var n := 0
	for v in tree.get_nodes_in_group("villager"):
		if (v as Villager).is_talking():
			n += 1
	return n


func _try_chat() -> void:
	if villagers.is_empty() or count_talking(get_tree()) >= GameConfig.VILLAGER_MAX_BUBBLES:
		return
	var player := get_tree().get_first_node_in_group("player") as Node2D
	if player == null or ("current_interior" in player and player.current_interior != null):
		return
	var near: Array[Villager] = []
	for v in villagers:
		if is_instance_valid(v) and v.can_chat() and v.global_position.distance_to(player.global_position) < GameConfig.VILLAGER_CHAT_RANGE:
			near.append(v)
	if near.is_empty():
		return
	var a: Villager = near[_rng.randi() % near.size()]
	# Close to the Mayor (you)? Say hi.
	if a.global_position.distance_to(player.global_position) < 90.0 and _rng.randf() < 0.6:
		a.say(VillageLines.GREET_LINES[_rng.randi() % VillageLines.GREET_LINES.size()])
		_chatter_cue(a.global_position)
		return
	var b: Villager = null
	var best := 170.0
	for v in near:
		if v != a and v.global_position.distance_to(a.global_position) < best:
			b = v
			best = v.global_position.distance_to(a.global_position)
	if b:
		_pair_chat(a, b)
	elif _rng.randf() < 0.6:
		a.say(VillageLines.DAY_LINES[_rng.randi() % VillageLines.DAY_LINES.size()])
		_chatter_cue(a.global_position)


func _pair_chat(a: Villager, b: Villager) -> void:
	var chat: Array = VillageLines.CHATS[_rng.randi() % VillageLines.CHATS.size()]
	var gap := 1.4 + String(chat[0]).length() * 0.035
	var total := gap + GameConfig.VILLAGER_BUBBLE_SEC + 1.2
	a.start_chat(b, total)
	b.start_chat(a, total)
	a.say(chat[0], gap + 0.6)
	_chatter_cue(a.global_position)
	await Fx.node_timer(self, gap)
	if is_instance_valid(b) and b.is_busy_talking():
		b.say(chat[1])


func _chatter_cue(at: Vector2) -> void:
	if _cue_cooldown > 0.0:
		return
	_cue_cooldown = CHATTER_CUE_GAP
	Events.sfx_cue.emit(&"villager_chatter", at)
