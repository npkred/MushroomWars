extends Node
## Medals / achievements (autoload name: Medals), v0.6.
## Medals are GLOBAL: they survive new games and live in their own file
## (user://medals.json), not in the save.
##
## Contract: unlock(id), is_unlocked(id), persist (false in tests).
##
## How it works: gameplay never calls this. Medals listens to Events and keeps
## LIFETIME counters in `stats` (flowers harvested, KOs, best night survived...).
## Every medal in data/medals/medal_catalog.gd names a stat + target; when the
## stat reaches the target the medal unlocks (Events.medal_unlocked -> toast).
## UI-only things (poking the title logo, rage quitting) call bump(stat).
##
## File: {"version", "unlocked": {id: unix time}, "stats": {...}}. Unlocks are
## written at once; counters at most every SAVE_EVERY_SEC (and on game over / exit).

const PATH := "user://medals.json"
const VERSION := 1
const SAVE_EVERY_SEC := 12.0
## Written by the Arcade (stream B1): {"high_score", "best_level", "best_day"}. Read-only here.
const RECORDS_PATH := "user://arcade_records.json"

## false = never touch the disk (tests).
var persist: bool = true
## medal id (String) -> unix time it was unlocked
var unlocked: Dictionary = {}
## Lifetime counters (String -> int), plus "built": Array of building ids ever built.
var stats: Dictionary = {}
## Where the title screen / results read the arcade records (tests point it elsewhere).
var records_path: String = RECORDS_PATH

## Medal ids per stat, for quick threshold checks.
var _by_stat: Dictionary = {}
var _dirty: bool = false
var _save_timer: float = 0.0
## The night being played: flawless / pacifist bookkeeping.
var _night: Dictionary = {}
var _last_house_hp: int = -1
## Ticks (msec) of the last boss counted: a boss KO may arrive both as
## enemy_knocked_out(kind boss) and boss_defeated; count it once.
var _last_boss_msec: int = -100000
## v0.7 F1: who fired last (msec): your gun / melee vs. your village's guns
## (turrets, armed villagers). Decides "defense_kos" when the KO'd enemy has no
## `last_attacker` property to ask.
var _last_player_attack_msec: int = -100000
var _last_defense_shot_msec: int = -100000
const DEFENSE_KO_WINDOW_MSEC := 1200


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	for medal in MedalCatalog.all():
		if medal.has("stat"):
			var key := String(medal.stat)
			if not _by_stat.has(key):
				_by_stat[key] = []
			_by_stat[key].append(medal.id)
	_load()
	Events.progress_made.connect(_on_progress_made)
	Events.enemy_knocked_out.connect(_on_enemy_knocked_out)
	Events.boss_defeated.connect(_count_boss)
	Events.player_knocked_out.connect(func() -> void: bump("knocked_out"))
	Events.player_dodged.connect(func() -> void: bump("dodges"))
	Events.player_hurt.connect(_on_player_hurt)
	Events.player_hit_landed.connect(_on_player_hit_landed)
	Events.house_destroyed.connect(_on_house_destroyed)
	Events.house_health_changed.connect(_on_house_health_changed)
	Events.day_started.connect(_on_day_started)
	Events.night_started.connect(_on_night_started)
	Events.combo_changed.connect(func(count: int) -> void: record_best("best_combo", count))
	Events.goals_swept.connect(func(_bonus: int) -> void: bump("sweeps"))
	Events.level_up.connect(func(level: int) -> void: record_best("best_level", level))
	Events.perk_chosen.connect(func(_id: StringName) -> void: record_best("best_perks", Arcade.perks.size()))
	Events.score_changed.connect(func(score: int, _mult: float) -> void: record_best("best_score", score))
	Events.coins_changed.connect(func(amount: int) -> void: record_best("most_coins", amount))
	Events.building_built.connect(_on_building_built)
	Events.helper_hired.connect(_on_helper_hired)
	Events.weapon_purchased.connect(_on_weapon_purchased)
	Events.open_shop_requested.connect(func() -> void: bump("shop_visits"))
	Events.game_over.connect(func(_reason: String) -> void: flush())
	# v0.7 F1: guns, waves, villages, fun
	Events.gun_fired.connect(_on_gun_fired)
	Events.wave_cleared.connect(func(_wave: int, _total: int) -> void: bump("waves"))
	Events.all_waves_cleared.connect(func(_night: int, _bonus: int) -> void: bump("all_wave_nights"))
	Events.village_level_changed.connect(func(level: int, _upgraded: bool) -> void: record_best("best_village", level))
	Events.building_upgraded.connect(func(_site: String, _level: int) -> void: bump("building_upgrades"))
	Events.fun_event_ended.connect(_on_fun_event_ended)


func _process(delta: float) -> void:
	if not _dirty:
		return
	_save_timer += delta
	if _save_timer >= SAVE_EVERY_SEC:
		flush()


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST or what == NOTIFICATION_EXIT_TREE:
		flush()


# --- Contract -------------------------------------------------------------------

func is_unlocked(id: StringName) -> bool:
	return unlocked.has(String(id))


func unlock(id: StringName) -> void:
	if is_unlocked(id):
		return
	if MedalCatalog.get_medal(id).is_empty():
		push_warning("Unknown medal: %s" % id)
	unlocked[String(id)] = int(Time.get_unix_time_from_system())
	Events.medal_unlocked.emit(id)
	_check_completionist()
	_save()


# --- Counters -------------------------------------------------------------------

func get_stat(key: String) -> int:
	var value: Variant = stats.get(key, 0)
	return int(value) if typeof(value) in [TYPE_INT, TYPE_FLOAT] else 0


## Adds to a lifetime counter and unlocks what it reached.
func bump(key: String, amount: int = 1) -> void:
	if amount == 0:
		return
	stats[key] = get_stat(key) + amount
	_mark_dirty()
	_check_stat(key)


## Keeps the highest value seen (best combo, best night...).
func record_best(key: String, value: int) -> void:
	if value <= get_stat(key):
		return
	stats[key] = value
	_mark_dirty()
	_check_stat(key)


## (current, target) for a medal's progress bar; target 0 = no counter.
func get_progress(id: StringName) -> Vector2i:
	var medal := MedalCatalog.get_medal(id)
	if medal.is_empty() or not medal.has("stat"):
		if id == &"completionist":
			return Vector2i(_count_unlocked_except(&"completionist"), MedalCatalog.size() - 1)
		return Vector2i(1 if is_unlocked(id) else 0, 0)
	var target := MedalCatalog.get_target(medal)
	var current := get_stat(String(medal.stat))
	if is_unlocked(id):
		current = maxi(current, target)
	return Vector2i(mini(current, target), target)


## The locked, non-secret counted medals you are closest to (best ratio first):
## "SO CLOSE!" on the results screen.
func get_closest(count: int = 2) -> Array[StringName]:
	var scored: Array = []
	for medal in MedalCatalog.all():
		if is_unlocked(medal.id) or medal.get("secret", false):
			continue
		var p := get_progress(medal.id)
		if p.y > 1 and p.x > 0:
			scored.append([float(p.x) / p.y, medal.id])
	scored.sort_custom(func(a: Array, b: Array) -> bool: return a[0] > b[0])
	var out: Array[StringName] = []
	for entry in scored.slice(0, count):
		out.append(entry[1])
	return out


func get_unlocked_count() -> int:
	return MedalCatalog.all().filter(func(m: Dictionary) -> bool: return is_unlocked(m.id)).size()


## Completion in 0..1 over the whole catalog.
func get_completion() -> float:
	return float(get_unlocked_count()) / maxf(1.0, MedalCatalog.size())


func get_points() -> int:
	var total := 0
	for medal in MedalCatalog.all():
		if is_unlocked(medal.id):
			total += MedalCatalog.tier_points(medal.tier)
	return total


func get_max_points() -> int:
	var total := 0
	for medal in MedalCatalog.all():
		total += MedalCatalog.tier_points(medal.tier)
	return total


func get_tier_counts(tier: StringName) -> Vector2i:
	var have := 0
	var all := 0
	for medal in MedalCatalog.all():
		if medal.tier == tier:
			all += 1
			if is_unlocked(medal.id):
				have += 1
	return Vector2i(have, all)


## The arcade records (high score, best level, best day) or zeros.
func read_records() -> Dictionary:
	var out := {"high_score": 0, "best_level": 0, "best_day": 0}
	if records_path.is_empty() or not FileAccess.file_exists(records_path):
		return out
	var json := JSON.new()  # (instance parse: a broken file is no engine error)
	if json.parse(FileAccess.get_file_as_string(records_path)) != OK or typeof(json.data) != TYPE_DICTIONARY:
		return out
	var parsed: Dictionary = json.data
	for key in out:
		var value: Variant = parsed.get(key, 0)
		if typeof(value) in [TYPE_INT, TYPE_FLOAT]:
			out[key] = maxi(0, int(value))
	return out


## Forget everything in memory (tests; with persist on it also wipes the file).
func reset_all() -> void:
	unlocked = {}
	stats = {}
	_night = {}
	_last_house_hp = -1
	_last_boss_msec = -100000
	_dirty = false
	_save()


## Writes pending counters now (no-op when nothing changed or persist is off).
func flush() -> void:
	if _dirty:
		_save()


func _mark_dirty() -> void:
	if not _dirty:
		_dirty = true
		_save_timer = 0.0


func _check_stat(key: String) -> void:
	for id in _by_stat.get(key, []):
		if not is_unlocked(id) and get_stat(key) >= MedalCatalog.get_target(MedalCatalog.get_medal(id)):
			unlock(id)


func _count_unlocked_except(skip: StringName) -> int:
	var n := 0
	for medal in MedalCatalog.all():
		if medal.id != skip and is_unlocked(medal.id):
			n += 1
	return n


func _check_completionist() -> void:
	if not is_unlocked(&"completionist") and _count_unlocked_except(&"completionist") >= MedalCatalog.size() - 1:
		unlock(&"completionist")


# --- Event tracking ----------------------------------------------------------------

func _on_progress_made(kind: StringName, amount: int) -> void:
	match kind:
		&"harvest":
			bump("flowers", amount)
		&"golden":
			bump("golden", amount)
		&"wood":
			bump("wood", amount)
		&"steal":
			bump("stolen", amount)
		# v0.7 F1
		&"crate":
			bump("crates", amount)
		&"goblin":
			bump("goblins", amount)
		&"gun_ko":
			bump("gun_kos", amount)
		&"range_score":
			record_best("best_range", amount)
		&"range_oops":
			bump("range_oops", amount)


func _on_enemy_knocked_out(enemy: Node, _pos: Vector2, kind: StringName) -> void:
	bump("kos")
	if kind == &"boss":
		_count_boss()
	if kind != &"goblin" and _ko_by_defense(enemy):
		bump("defense_kos")


## v0.7 F1: was this KO done by your turrets / armed villagers? Asks the enemy's
## `last_attacker` (if its script keeps one), else: a village gun fired just
## before and you didn't.
func _ko_by_defense(enemy: Node) -> bool:
	if is_instance_valid(enemy):
		var who: Variant = enemy.get("last_attacker")
		if typeof(who) == TYPE_OBJECT and is_instance_valid(who) and who is Node:
			return (who as Node).is_in_group("red_defense") or (who as Node).is_in_group("red_helper")
	var now := Time.get_ticks_msec()
	return now - _last_defense_shot_msec <= DEFENSE_KO_WINDOW_MSEC and now - _last_player_attack_msec > DEFENSE_KO_WINDOW_MSEC


func _on_gun_fired(_weapon_id: StringName, from: Vector2, team: int) -> void:
	if team != GameConfig.Team.RED:
		return
	var player := get_tree().get_first_node_in_group("player") as Node2D
	if player and player.global_position.distance_to(from) < 8.0:
		_last_player_attack_msec = Time.get_ticks_msec()
	else:
		_last_defense_shot_msec = Time.get_ticks_msec()


func _on_fun_event_ended(kind: StringName, success: bool) -> void:
	if kind == &"loot_goblin" and not success:
		bump("goblin_escapes")


func _count_boss() -> void:
	var now := Time.get_ticks_msec()
	if now - _last_boss_msec > 3000:
		bump("bosses")
	_last_boss_msec = now


func _on_house_destroyed(team: int) -> void:
	if team == GameConfig.Team.BLUE:
		bump("raids")
	elif GameState.day_number < 3:
		bump("early_losses")


func _on_night_started(_day: int) -> void:
	# A night we joined halfway (loaded at night) can't be flawless or pacifist.
	_night = {"live": not TimeManager.resuming, "hurt": false, "house_hit": false, "hits": 0}


func _on_player_hurt(_amount: int) -> void:
	if not _night.is_empty():
		_night.hurt = true


func _on_player_hit_landed(target: Node, _damage: int, _crit: bool) -> void:
	if not _night.is_empty():
		_night.hits = int(_night.hits) + 1
	# v0.7 F1: a melee hit right next to you is yours (for defense_kos).
	var player := get_tree().get_first_node_in_group("player") as Node2D
	if player and is_instance_valid(target) and target is Node2D and (target as Node2D).global_position.distance_to(player.global_position) < 110.0:
		_last_player_attack_msec = Time.get_ticks_msec()


func _on_house_health_changed(team: int, current: int, _maximum: int) -> void:
	if team != GameConfig.Team.RED:
		return
	if not _night.is_empty() and _last_house_hp >= 0 and current < _last_house_hp:
		_night.house_hit = true
	_last_house_hp = current


func _on_day_started(day: int) -> void:
	if TimeManager.resuming:
		_night = {}
		return
	if day > 1:
		record_best("best_night", day - 1)
		if GameState.is_blood_moon_night(day - 1):
			bump("blood_moons")
	if not _night.is_empty() and _night.live:
		if not _night.hurt and not _night.house_hit:
			bump("flawless_nights")
		if int(_night.hits) == 0:
			bump("pacifist_nights")
	_night = {}


func _on_building_built(_site_id: String, building_id: StringName) -> void:
	var built: Array = stats.get("built", [])
	if not built.has(String(building_id)):
		built.append(String(building_id))
		stats["built"] = built
		_mark_dirty()
	record_best("building_kinds", built.size())
	record_best("most_helpers", GameState.get_helper_count())


func _on_helper_hired(team: int, _job: int) -> void:
	if team == GameConfig.Team.RED:
		record_best("most_helpers", GameState.get_helper_count())


func _on_weapon_purchased(_id: StringName) -> void:
	var owned := 0
	var guns := 0
	for data in WeaponCatalog.all():
		if GameState.owns_weapon(data.id):
			owned += 1
			if data.kind == WeaponData.Kind.GUN:
				guns += 1
	record_best("weapon_kinds", owned)
	record_best("guns_owned", guns)


# --- Disk ---------------------------------------------------------------------------

func _load() -> void:
	if not persist or not FileAccess.file_exists(PATH):
		return
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(PATH))
	if typeof(parsed) != TYPE_DICTIONARY:
		return
	var saved_unlocked: Variant = parsed.get("unlocked", {})
	if typeof(saved_unlocked) == TYPE_DICTIONARY:
		for id in saved_unlocked:
			var when: Variant = saved_unlocked[id]
			unlocked[String(id)] = int(when) if typeof(when) in [TYPE_INT, TYPE_FLOAT] else 0
	var saved_stats: Variant = parsed.get("stats", {})
	if typeof(saved_stats) == TYPE_DICTIONARY:
		for key in saved_stats:
			var value: Variant = saved_stats[key]
			if typeof(value) in [TYPE_INT, TYPE_FLOAT]:
				stats[String(key)] = int(value)
			elif typeof(value) == TYPE_ARRAY:
				stats[String(key)] = (value as Array).map(func(v: Variant) -> String: return String(v))


## Returns true if the file was written.
func _save() -> bool:
	_dirty = false
	_save_timer = 0.0
	if not persist:
		return false
	var file := FileAccess.open(PATH, FileAccess.WRITE)
	if file == null:
		return false
	file.store_string(JSON.stringify({"version": VERSION, "unlocked": unlocked, "stats": stats}, "\t"))
	return true
