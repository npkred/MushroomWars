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


func _ready() -> void:
	Events.progress_made.connect(_on_progress_made)
	Events.player_hit_landed.connect(_on_player_hit_landed)
	Events.day_started.connect(_on_day_started)
	Events.night_started.connect(_on_night_started)
	Events.house_health_changed.connect(_on_house_health_changed)
	Events.house_destroyed.connect(_on_house_destroyed)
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
	if template.get("needs", "") == "minions" and GameState.get_neighbor_helper_count() == 0:
		return false
	return true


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
	Events.goal_completed.emit(goal.text, goal.reward)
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
