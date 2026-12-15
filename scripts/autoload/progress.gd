extends Node
## Daily goals, combos, the night report and records (autoload name: Progress).
##
## Gameplay only REPORTS what happened:
##   Events.progress_made(kind, amount)        (plant, harvest, neighbor_ko, ...)
##   Events.player_hit_landed(target, dmg, crit)  (every hit of your attacks)
## Progress turns that into:
##   * daily goals: GameConfig.GOALS_PER_DAY picked every dawn from
##     data/goals/goal_catalog.gd; each pays coins; all of them = a sweep bonus
##   * the combo counter: your hits less than COMBO_WINDOW_SEC apart.
##     Every COMBO_COIN_EVERY hits pays COMBO_COINS.
##   * the night report at dawn: up to 3 stars (survived / house held /
##     fought back), each worth GameState.get_night_star_coins(night)
##   * records: best combo, golden flowers, nights survived
##
## Saved by SaveManager next to GameState (to_save_dict / from_save_dict).
## New game: call reset() after GameState.reset().
##
## v0.7 F1: more goal kinds (see goal_catalog.gd). Progress works some out itself:
##   gun_hit  = your hit on an enemy right after you fired your equipped gun
##   gun_ko   = an enemy you hit with a gun KO'd soon after (also re-emitted as
##              Events.progress_made(&"gun_ko", 1) for Medals)
##   wave / all_waves (wave_cleared / all_waves_cleared), build (building_built +
##   building_upgraded), village_up (village_level_changed with upgraded = true).

var goals: Array[Dictionary] = []
## The all-goals bonus was paid today.
var swept: bool = false
var records: Dictionary = {}
## Current combo (0 = none).
var combo: int = 0
## Tests set this so goal / combo / star rewards don't change coin counts
## they check. Nothing is counted or paid while paused.
var paused: bool = false

var _combo_timer: float = 0.0
var _tracking_night: bool = false
var _night: Dictionary = {}
var _last_house_hp: int = -1
## v0.7 F1: msec of your last gun shot; enemy instance id -> msec of your last gun hit on it.
var _last_gun_shot_msec: int = -100000
var _gun_hits: Dictionary = {}

## A gun hit counts if it lands this soon after you fired; a KO this soon after a gun hit.
const GUN_HIT_WINDOW_MSEC := 900
const GUN_KO_WINDOW_MSEC := 2500


func _ready() -> void:
	Events.progress_made.connect(_on_progress_made)
	Events.player_hit_landed.connect(_on_player_hit_landed)
	Events.day_started.connect(_on_day_started)
	Events.night_started.connect(_on_night_started)
	Events.house_health_changed.connect(_on_house_health_changed)
	Events.house_destroyed.connect(_on_house_destroyed)
	# v0.7 F1
	Events.gun_fired.connect(_on_gun_fired)
	Events.enemy_knocked_out.connect(_on_enemy_knocked_out)
	Events.wave_cleared.connect(func(_wave: int, _total: int) -> void: _on_progress_made(&"wave", 1))
	Events.all_waves_cleared.connect(func(_night: int, _bonus: int) -> void: _on_progress_made(&"all_waves", 1))
	Events.building_built.connect(func(_site: String, _id: StringName) -> void: _on_progress_made(&"build", 1))
	Events.building_upgraded.connect(func(_site: String, _level: int) -> void: _on_progress_made(&"build", 1))
	Events.village_level_changed.connect(_on_village_level_changed)
	reset()


## Brand-new game: fresh records and day-1 goals.
func reset() -> void:
	records = {"best_combo": 0, "golden_flowers": 0, "nights_survived": 0}
	combo = 0
	_combo_timer = 0.0
	_tracking_night = false
	_night = {}
	_last_house_hp = -1
	roll_goals(GameState.day_number)


func _process(delta: float) -> void:
	if combo > 0:
		_combo_timer -= delta
		if _combo_timer <= 0.0:
			combo = 0
			Events.combo_changed.emit(0)


# --- Goals --------------------------------------------------------------------

## Picks the goals for `day` (the previous day's unfinished goals are dropped).
func roll_goals(day: int) -> void:
	goals = []
	swept = false
	var day_pool := GoalCatalog.DAY_GOALS.filter(func(t: Dictionary) -> bool: return _is_available(t, day))
	var night_pool := GoalCatalog.NIGHT_GOALS.filter(func(t: Dictionary) -> bool: return _is_available(t, day))
	day_pool.shuffle()
	night_pool.shuffle()
	for i in mini(GameConfig.GOALS_PER_DAY - 1, day_pool.size()):
		goals.append(GoalCatalog.make_goal(day_pool[i], day))
	if not night_pool.is_empty():
		goals.append(GoalCatalog.make_goal(night_pool[0], day, true))
	Events.goals_changed.emit()


func _is_available(template: Dictionary, day: int) -> bool:
	if day < int(template.get("from_day", 1)):
		return false
	match String(template.get("needs", "")):
		"minions":
			return GameState.get_neighbor_helper_count() > 0
		"drops":
			var fun := _fun_director()
			return fun != null and fun.call("get_drop_count", day) > 0
		"goblin":
			var fun := _fun_director()
			return fun != null and fun.call("is_goblin_day", day)
		"range":
			return GameState.count_buildings(&"target_range") > 0
		"gun":
			return _owns_a_gun()
		"waves":
			return _waves_active()
		"village_up":
			return not GameState.is_village_maxed()
		"blue_village":  # v0.10: something of his must stand to be wrecked
			return not get_tree().get_nodes_in_group(&"blue_building").is_empty()
		# v0.11 [SKILL]: the v0.12 goals are only offered when their thing is in the game.
		"wild":
			return _slot_live("Overworld/YSort/Wild")
		"craft":
			return not get_tree().get_nodes_in_group(&"workstation").is_empty()
		"ranch":  # the player has started a ranch (its saved state exists)
			return GameState.extras.get("ranch") is Dictionary and not GameState.extras.ranch.is_empty()
		"folk":
			return not get_tree().get_nodes_in_group(&"gift_target").is_empty()
		"gear":
			return _slot_live("Gear")
		"skills":
			return not get_tree().get_nodes_in_group(&"skills_director").is_empty()
	return true


## v0.11 [SKILL]: a v0.12 slot scene of the running game has a script (its stream is in).
func _slot_live(path: String) -> bool:
	var main := get_tree().current_scene if is_inside_tree() else null
	var slot := main.get_node_or_null(path) if main else null
	return slot != null and slot.get_script() != null


func _fun_director() -> Node:
	return get_tree().get_first_node_in_group("fun_director") if is_inside_tree() else null


func _owns_a_gun() -> bool:
	for data in WeaponCatalog.all():
		if data.kind == WeaponData.Kind.GUN and GameState.owns_weapon(data.id):
			return true
	return false


## The raid-wave director (Main/Waves, G2) has a real script (not the v0.7 stub).
func _waves_active() -> bool:
	var main := get_tree().current_scene if is_inside_tree() else null
	var waves := main.get_node_or_null("Waves") if main else null
	if waves == null or waves.get_script() == null:
		return false
	return not (waves.get_script() as Script).get_script_method_list().is_empty()


func get_done_count() -> int:
	return goals.filter(func(g: Dictionary) -> bool: return g.done).size()


func _on_progress_made(kind: StringName, amount: int) -> void:
	if paused:
		return
	if _tracking_night:
		_night[String(kind)] = _night.get(String(kind), 0) + amount
	if kind == &"golden":
		records.golden_flowers += amount
	var changed := false
	for goal in goals:
		if goal.done or goal.kind != String(kind):
			continue
		goal.count = maxi(goal.count, amount) if goal.best else goal.count + amount
		changed = true
		if goal.count >= goal.target:
			_complete(goal)
	if changed:
		Events.goals_changed.emit()


func _complete(goal: Dictionary) -> void:
	goal.done = true
	goal.count = goal.target
	GameState.add_coins(goal.reward)
	Events.goal_completed.emit(GoalCatalog.display_text(goal), goal.reward)
	if not swept and get_done_count() == goals.size():
		swept = true
		var bonus := GameState.get_goal_sweep_bonus()
		GameState.add_coins(bonus)
		Events.goals_swept.emit(bonus)


# --- Combat: combos -----------------------------------------------------------

func _on_player_hit_landed(target: Node, damage: int, crit: bool) -> void:
	if paused:
		return
	combo += 1
	_combo_timer = GameConfig.COMBO_WINDOW_SEC
	if combo % GameConfig.COMBO_COIN_EVERY == 0:
		GameState.add_coins(GameConfig.COMBO_COINS)
	Events.combo_changed.emit(combo)
	if combo > int(records.best_combo):
		records.best_combo = combo
	if _tracking_night:
		_night.damage = int(_night.get("damage", 0)) + damage
		_night.best_combo = maxi(int(_night.get("best_combo", 0)), combo)
	_on_progress_made(&"combo", combo)
	if crit:
		_on_progress_made(&"crit", 1)
	if is_instance_valid(target) and target.is_in_group("blue_house"):
		_on_progress_made(&"raid_damage", damage)
	# v0.7 F1: a hit right after your gun fired is a gun hit.
	if is_instance_valid(target) and target.is_in_group("enemy") \
			and Time.get_ticks_msec() - _last_gun_shot_msec <= GUN_HIT_WINDOW_MSEC \
			and GameState.get_equipped_weapon().kind == WeaponData.Kind.GUN:
		_gun_hits[target.get_instance_id()] = Time.get_ticks_msec()
		_on_progress_made(&"gun_hit", 1)


# --- v0.7 F1: guns, waves, village ------------------------------------------------

func _on_gun_fired(_weapon_id: StringName, from: Vector2, team: int) -> void:
	if paused or team != GameConfig.Team.RED:
		return
	if Combat.is_player_shot(get_tree(), from):
		_last_gun_shot_msec = Time.get_ticks_msec()


func _on_enemy_knocked_out(enemy: Node, _pos: Vector2, _kind: StringName) -> void:
	if paused or not is_instance_valid(enemy):
		return
	var id := enemy.get_instance_id()
	if _gun_hits.has(id):
		var when: int = _gun_hits[id]
		_gun_hits.erase(id)
		if Time.get_ticks_msec() - when <= GUN_KO_WINDOW_MSEC:
			Events.progress_made.emit(&"gun_ko", 1)


func _on_village_level_changed(_level: int, upgraded: bool) -> void:
	if upgraded:
		_on_progress_made(&"village_up", 1)


# --- Night report ----------------------------------------------------------------

func _on_night_started(day: int) -> void:
	_tracking_night = true
	_night = {"night": day, "damage": 0, "best_combo": 0, "house_loss": 0, "house_max": 0,
		"raided": false, "coins_at_dusk": GameState.coins}


func _on_house_health_changed(team: int, current: int, maximum: int) -> void:
	if team != GameConfig.Team.RED:
		return
	if _tracking_night and _last_house_hp >= 0 and current < _last_house_hp:
		_night.house_loss = int(_night.get("house_loss", 0)) + _last_house_hp - current
	if _tracking_night:
		_night.house_max = maximum
	_last_house_hp = current


func _on_house_destroyed(team: int) -> void:
	if team == GameConfig.Team.BLUE and _tracking_night:
		_night.raided = true


func _on_day_started(day: int) -> void:
	_gun_hits = {}
	if TimeManager.resuming:
		return
	if _tracking_night and not paused:
		_finish_night()
	roll_goals(day)


## Scores the night that just ended, pays the stars and announces the report.
func _finish_night() -> void:
	_tracking_night = false
	var night := int(_night.get("night", GameState.day_number - 1))
	var house_max := maxi(1, int(_night.get("house_max", GameState.get_red_house_max_hp())))
	var kos := int(_night.get("neighbor_ko", 0)) + int(_night.get("minion_ko", 0))
	var stars := [
		true,
		float(_night.get("house_loss", 0)) < house_max * GameConfig.NIGHT_STAR_MAX_HOUSE_LOSS,
		int(_night.get("neighbor_ko", 0)) > 0 or bool(_night.get("raided", false)),
	]
	var star_count := stars.count(true)
	var coins := star_count * GameState.get_night_star_coins(night)
	var earned := GameState.coins - int(_night.get("coins_at_dusk", GameState.coins))
	GameState.add_coins(coins)
	records.nights_survived += 1
	Events.night_report_ready.emit({
		"night": night,
		"stars": stars,
		"star_count": star_count,
		"coins": coins,
		"earned_at_night": maxi(0, earned),
		"damage": int(_night.get("damage", 0)),
		"kos": kos,
		"house_loss": int(_night.get("house_loss", 0)),
		"best_combo": int(_night.get("best_combo", 0)),
		"record_combo": int(_night.get("best_combo", 0)) > 0 and int(_night.get("best_combo", 0)) >= int(records.best_combo),
		"blood_moon": GameState.is_blood_moon_night(night),
	})


# --- Save / load -------------------------------------------------------------

func to_save_dict() -> Dictionary:
	return {"goals": goals.duplicate(true), "swept": swept, "records": records.duplicate()}


func from_save_dict(data: Dictionary) -> void:
	combo = 0
	_tracking_night = false
	_night = {}
	_last_house_hp = -1
	records = {"best_combo": 0, "golden_flowers": 0, "nights_survived": 0}
	var saved_records: Dictionary = data.get("records", {})
	for key in records:
		records[key] = int(saved_records.get(key, 0))
	goals = []
	for g in data.get("goals", []):
		if g is Dictionary and g.has("kind") and g.has("target"):
			goals.append({
				"kind": String(g.kind), "text": String(g.get("text", g.kind)),
				"target": maxi(1, int(g.target)), "count": int(g.get("count", 0)),
				"reward": int(g.get("reward", 0)), "best": bool(g.get("best", false)),
				"night": bool(g.get("night", false)), "done": bool(g.get("done", false)),
			})
	swept = bool(data.get("swept", false))
	if goals.is_empty():
		roll_goals(GameState.day_number)
	else:
		Events.goals_changed.emit()
