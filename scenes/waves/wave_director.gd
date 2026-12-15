class_name WaveDirector
extends Node2D
## v0.7 (G2 Waves): Main/Waves. Every night the blue village sends raid waves.
##
## night_started -> tonight's plan: GameState.get_wave_count(night) waves of
## GameState.get_wave_size(night, wave, blue_level) raiders each, mixed from the
## kinds unlocked by tonight (GameConfig.RAIDER_UNLOCK_NIGHT / RAIDER_WEIGHT /
## RAIDER_MAX_PER_WAVE). The mix is seeded by night + wave, so a night always
## plays the same. A kind's first night puts one in the first wave (+ a tip).
##
## Each wave: a war horn (sfx_cue wave_horn) + callout WAVE_WARNING_SEC before,
## then wave_started(wave, total, count) and the raiders run in from the east
## edge one by one (WAVE_SPAWN_GAP_SEC). Never more than WAVE_MAX_ALIVE in the
## world (WAVE_MAX_ALIVE_BOSS while MEGA BLUE stands): the rest wait their turn.
## A wave is cleared once all its raiders are gone (knocked out or blown up):
## wave_cleared + coins (GameState.get_wave_clear_coins). The next wave comes
## WAVE_BREATHER_SEC after a clear, or when its time slot runs out (the night
## is shared out evenly). Every wave cleared before dawn: all_waves_cleared +
## GameState.get_all_waves_bonus(). At dawn leftover raiders run home.
##
## Tests: enabled_override (-1 auto = off while Arcade.paused, 0 off, 1 on),
## timing_scale (shrinks every delay), start_night(n), spawn_raider(kind, ...).

const RAIDER_SCENE := preload("res://scenes/characters/raider/raider.tscn")
## Shown the first night a raider kind joins the raids.
const KIND_TIPS := {
	&"grunt": "Raiders from the blue village! Protect your villagers and buildings.",
	&"gunner": "GUNNERS! A laser shows where they shoot: step aside or roll through the blue bullets.",
	&"bomber": "BOMBERS! They run at your buildings and blow up. Knock them out first!",
	&"shield": "SHIELD RAIDERS! Bullets bounce off the front: hit them up close or from behind.",
}
## Spawn order inside a wave: the front line first, bombers last.
const KIND_ORDER := {&"shield": 0.0, &"grunt": 0.5, &"gunner": 1.5, &"bomber": 2.2}

## -1 = automatic (off while Arcade.paused, i.e. in tests), 0 = off, 1 = on.
var enabled_override: int = -1
## Tests: multiplies every delay (first wave, warning, spawn gap, breather, slot).
var timing_scale: float = 1.0

## Tonight: one Array of raider kinds per wave.
var plan: Array = []
var night: int = 0
## The wave that started last (1-based; 0 = none yet tonight).
var current_wave: int = 0

var _active: bool = false
## Raiders waiting to run in: [{kind, wave}].
var _queue: Array = []
## wave -> raiders of it not gone yet (queued + in the world).
var _left: Dictionary = {}
var _cleared: Dictionary = {}
var _alive: Array = []
var _next_wave_in: float = -1.0
var _warning_in: float = -1.0
var _spawn_in: float = 0.0
var _slot: float = 20.0
var _boss_up: bool = false
var _blue_level: int = 1
var _last_gone_pos: Vector2 = Vector2.ZERO
var _rng := RandomNumberGenerator.new()


func _ready() -> void:
	Events.night_started.connect(_on_night_started)
	Events.day_started.connect(_on_day_started)
	Events.boss_spawned.connect(func(_boss: Node) -> void: _boss_up = true)
	Events.boss_defeated.connect(func() -> void: _boss_up = false)
	Events.blue_village_level_changed.connect(func(level: int) -> void: _blue_level = maxi(1, level))
	Events.game_over.connect(func(_reason: String) -> void: _stop())


func is_enabled() -> bool:
	if enabled_override >= 0:
		return enabled_override == 1
	return not Arcade.paused


func is_active() -> bool:
	return _active


func get_total_waves() -> int:
	return plan.size()


## Raiders in the world right now.
func get_alive() -> Array:
	_alive = _alive.filter(func(r) -> bool: return is_instance_valid(r) and not r.is_queued_for_deletion())
	return _alive


func get_queue_size() -> int:
	return _queue.size()


func is_wave_cleared(wave: int) -> bool:
	return _cleared.has(wave)


## How many raiders may be in the world at once right now.
func get_max_alive() -> int:
	return GameConfig.WAVE_MAX_ALIVE_BOSS if _boss_up else GameConfig.WAVE_MAX_ALIVE


# --- Plan ----------------------------------------------------------------------

## Tonight's waves: an Array (one per wave) of raider kinds in spawn order.
func make_plan(p_night: int, blue_level: int = 1) -> Array:
	var waves: Array = []
	var unlocked: Array[StringName] = []
	for kind: StringName in GameConfig.RAIDER_UNLOCK_NIGHT:
		if int(GameConfig.RAIDER_UNLOCK_NIGHT[kind]) <= p_night:
			unlocked.append(kind)
	var rng := RandomNumberGenerator.new()
	for w in range(1, GameState.get_wave_count(p_night) + 1):
		rng.seed = hash(p_night * 1000 + w)
		var size := GameState.get_wave_size(p_night, w, blue_level)
		var counts := {}
		var kinds: Array[StringName] = []
		# A brand-new kind shows up in the first wave of its first night.
		if w == 1:
			for kind in unlocked:
				if int(GameConfig.RAIDER_UNLOCK_NIGHT[kind]) == p_night and kind != &"grunt" and kinds.size() < size:
					kinds.append(kind)
					counts[kind] = 1
		while kinds.size() < size:
			var kind := _pick_kind(unlocked, counts, rng)
			kinds.append(kind)
			counts[kind] = int(counts.get(kind, 0)) + 1
		# Front line first (shields, grunts), then gunners, bombers last-ish.
		var keyed: Array = []
		for kind in kinds:
			keyed.append([float(KIND_ORDER.get(kind, 1.0)) + rng.randf() * 1.2, kind])
		keyed.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
		var ordered: Array[StringName] = []
		for entry in keyed:
			ordered.append(entry[1])
		waves.append(ordered)
	return waves


func _pick_kind(unlocked: Array[StringName], counts: Dictionary, rng: RandomNumberGenerator) -> StringName:
	var total := 0.0
	var options: Array[StringName] = []
	for kind in unlocked:
		if int(counts.get(kind, 0)) < int(GameConfig.RAIDER_MAX_PER_WAVE.get(kind, 99)):
			options.append(kind)
			total += float(GameConfig.RAIDER_WEIGHT.get(kind, 1.0))
	if options.is_empty():
		return &"grunt"
	var roll := rng.randf() * total
	for kind in options:
		roll -= float(GameConfig.RAIDER_WEIGHT.get(kind, 1.0))
		if roll <= 0.0:
			return kind
	return options[-1]


# --- Night flow ----------------------------------------------------------------

func _on_night_started(day: int) -> void:
	if is_enabled():
		start_night(day)


## Plans tonight's waves and starts the countdown to the first one.
func start_night(p_night: int) -> void:
	_clear_queue()
	night = p_night
	_blue_level = maxi(1, GameState.get_blue_village_level())
	plan = make_plan(night, _blue_level)
	RaidRules.weaken_plan(plan, night)  # v0.10 [RAID]: his wrecked huts send fewer raiders
	current_wave = 0
	_left.clear()
	_cleared.clear()
	_active = not plan.is_empty()
	var boss_night := GameState.is_blood_moon_night(night)
	var first := GameConfig.WAVE_FIRST_DELAY_BOSS_SEC if boss_night else GameConfig.WAVE_FIRST_DELAY_SEC
	var length := TimeManager.time_left if TimeManager.is_night() else GameConfig.NIGHT_LENGTH_SEC
	_slot = maxf(GameConfig.WAVE_MIN_SEC, (length - first - GameConfig.WAVE_END_MARGIN_SEC) / maxf(1.0, plan.size()))
	_next_wave_in = first * timing_scale
	_warning_in = -1.0
	_spawn_in = 0.0


func _process(delta: float) -> void:
	if not _active or GameState.is_game_over:
		return
	if _next_wave_in >= 0.0:
		_next_wave_in -= delta
		if _next_wave_in < 0.0:
			_warn_next_wave()
	if _warning_in >= 0.0:
		_warning_in -= delta
		if _warning_in < 0.0:
			_start_wave()
	_spawn_in -= delta
	if not _queue.is_empty() and _spawn_in <= 0.0 and get_alive().size() < get_max_alive():
		_spawn_in = GameConfig.WAVE_SPAWN_GAP_SEC * timing_scale
		var entry: Dictionary = _queue.pop_front()
		spawn_raider(entry.kind, entry.wave)


## The horn sounds; the wave runs in WAVE_WARNING_SEC later.
func _warn_next_wave() -> void:
	_next_wave_in = -1.0
	var wave := current_wave + 1
	if wave > plan.size():
		return
	Events.sfx_cue.emit(&"wave_horn", Vector2(GameConfig.RAIDER_SPAWN_X, 720.0))
	var last := wave == plan.size() and plan.size() > 1
	Events.callout.emit("FINAL WAVE!" if last else tr("WAVE %d!") % wave, &"ko")
	_warning_in = GameConfig.WAVE_WARNING_SEC * timing_scale


func _start_wave() -> void:
	_warning_in = -1.0
	current_wave += 1
	var wave := current_wave
	var kinds: Array = plan[wave - 1]
	for kind in kinds:
		_queue.append({"kind": kind, "wave": wave})
	_left[wave] = kinds.size()
	_spawn_in = minf(_spawn_in, 0.0)
	Events.wave_started.emit(wave, plan.size(), kinds.size())
	var tip := _new_kind_tip(kinds)
	if tip != "":
		Events.show_message.emit(tip)
	else:
		Events.show_message.emit(tr("Wave %d of %d: %d raiders from the east!") % [wave, plan.size(), kinds.size()])
	if wave < plan.size():
		_next_wave_in = _slot * timing_scale


## The tip for a kind that raids for the first time tonight (first wave only).
func _new_kind_tip(kinds: Array) -> String:
	if current_wave != 1:
		return ""
	for kind: StringName in [&"shield", &"bomber", &"gunner", &"grunt"]:
		if kind in kinds and int(GameConfig.RAIDER_UNLOCK_NIGHT.get(kind, 0)) == night:
			return KIND_TIPS[kind]
	return ""


## Puts a raider into the world (east edge by default). wave 0 = not counted.
func spawn_raider(kind: StringName, wave: int = 0, at: Vector2 = Vector2.INF) -> Node2D:
	var raider := RAIDER_SCENE.instantiate() as Raider
	raider.setup(kind, wave)
	if at == Vector2.INF:
		_rng.seed = hash(night * 7919 + wave * 101 + get_alive().size() * 13 + _queue.size())
		at = Vector2(GameConfig.RAIDER_SPAWN_X + _rng.randf_range(0.0, 30.0),
			_rng.randf_range(GameConfig.RAIDER_SPAWN_Y_MIN, GameConfig.RAIDER_SPAWN_Y_MAX))
	raider.position = at
	raider.gone.connect(_on_raider_gone)
	_world().add_child(raider)
	_alive.append(raider)
	RaidRules.brief_raider(raider, self)  # v0.10 [RAID]: some go for your fields first
	Events.sfx_cue.emit(&"raider_spawn", at)
	return raider


func _on_raider_gone(raider: Node, world_position: Vector2) -> void:
	_alive.erase(raider)
	_last_gone_pos = world_position
	if not _active or not TimeManager.is_night():
		return
	var wave: int = raider.get("wave")
	if wave <= 0 or not _left.has(wave):
		return
	_left[wave] = int(_left[wave]) - 1
	if int(_left[wave]) <= 0 and not _cleared.has(wave):
		_wave_cleared(wave)


func _wave_cleared(wave: int) -> void:
	_cleared[wave] = true
	var coins := GameState.get_wave_clear_coins(night)
	GameState.add_coins(coins)
	Events.coin_burst.emit(_last_gone_pos + Vector2(0, -30), coins)
	Events.wave_cleared.emit(wave, plan.size())
	Events.progress_made.emit(&"wave_cleared", 1)
	if _cleared.size() >= plan.size():
		_all_cleared()
		return
	Events.callout.emit("WAVE CLEARED!", &"hit")
	Events.show_message.emit(tr("Wave %d cleared! +%d coins") % [wave, coins])
	# Beat the current wave fast = the next one comes sooner.
	if wave == current_wave and current_wave < plan.size():
		var breather := GameConfig.WAVE_BREATHER_SEC * timing_scale
		_next_wave_in = breather if _next_wave_in < 0.0 else minf(_next_wave_in, breather)


func _all_cleared() -> void:
	_active = false
	var bonus := GameState.get_all_waves_bonus(night)
	GameState.add_coins(bonus)
	var player := get_tree().get_first_node_in_group("player") as Node2D
	var at := player.global_position if player else _last_gone_pos
	Events.coin_burst.emit(at + Vector2(0, -40), bonus)
	Events.all_waves_cleared.emit(night, bonus)
	Events.progress_made.emit(&"all_waves_cleared", 1)
	Events.callout.emit("VILLAGE DEFENDED!", &"epic")
	Events.show_message.emit(tr("All %d waves beaten! Village bonus +%d coins") % [plan.size(), bonus])


func _on_day_started(_day: int) -> void:
	_stop()
	_boss_up = false
	for raider in get_alive():
		if raider.has_method("flee"):
			raider.flee()


func _stop() -> void:
	_active = false
	_clear_queue()
	_next_wave_in = -1.0
	_warning_in = -1.0


func _clear_queue() -> void:
	_queue.clear()


## Where raiders go: Overworld/YSort (they y-sort with everything).
func _world() -> Node:
	var ysort := get_node_or_null("../Overworld/YSort")
	return ysort if ysort else get_parent()


# --- v0.10 [SAVE] mid-night saves (docs/SAVE_SYSTEM.md). Appended block: keep it last. ---

var save_id := "waves"


func _enter_tree() -> void:
	add_to_group("saveable")


## Tonight's wave number and which waves are beaten. Nothing by day or with no raid on.
func save_data() -> Dictionary:
	if not TimeManager.is_night() or night != GameState.day_number or plan.is_empty():
		return {}
	return {"night": night, "wave": current_wave, "cleared": _cleared.keys(), "active": _active}


## Late pass (the resumed night_started planned the night from wave 1 again): go back to
## the wave that was running. A wave that was not beaten yet starts over in full after
## GameConfig.SAVE_WAVE_RESUME_DELAY_SEC; beaten waves stay beaten (no second payout).
func load_data_late(data: Dictionary) -> void:
	if not is_enabled() or not TimeManager.is_night() or plan.is_empty() \
			or int(data.get("night", -1)) != GameState.day_number:
		return
	var wave := clampi(int(data.get("wave", 0)), 0, plan.size())
	_cleared.clear()
	for w in data.get("cleared", []):
		if int(w) >= 1 and int(w) <= plan.size():
			_cleared[int(w)] = true
	_left.clear()
	_clear_queue()
	_warning_in = -1.0
	if _cleared.size() >= plan.size() or not bool(data.get("active", true)):
		current_wave = plan.size()
		_active = false
		_next_wave_in = -1.0
		return
	# The wave that was running (or the next one, when it was beaten already) comes again.
	# Its raiders are gone with the old world, so are the stragglers of earlier waves:
	# those waves count as beaten (without their coins).
	current_wave = wave if _cleared.has(wave) else maxi(0, wave - 1)
	for w in range(1, current_wave + 1):
		_cleared[w] = true
	_active = true
	if wave > 0:
		_next_wave_in = GameConfig.SAVE_WAVE_RESUME_DELAY_SEC * timing_scale
