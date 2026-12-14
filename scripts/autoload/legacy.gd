extends Node
## Meta progression between runs (autoload name: Legacy), v0.9 RUN stream.
##
## Everything here belongs to the PLAYER, not to one run: it lives in its own global
## file (GameConfig.LEGACY_PATH = user://legacy.json, like medals.json), survives New
## Game and is never part of the save.
##   * LEGACY POINTS: every finished run pays some (points_for_run(): nights survived,
##     your KOs, strikes, MEGA BLUEs, a win bonus that grows with the grudge level),
##     paid by Main/Run through pay_run() at the victory and at the game over.
##   * UNLOCKS (GameConfig.LEGACY_UNLOCKS): bought with points on the title screen's
##     LEGACY screen. A new run takes a snapshot of the gameplay ones (get_run_unlocks()
##     -> GameState.prepare_run()); their EFFECTS are applied only by GameState.
##     Cosmetics (looks only) are read live by Main/Run and can be switched off (one cap
##     colour at a time).
##   * GRUDGE LADDER: grudge_unlocked = the highest grudge level you may pick; winning
##     at level N unlocks N + 1 (record_win()).
##
## Scripted runs (tests, shots: `godot -s`) never read or write the file (persist = false,
## like Arcade.persist), so they start with 0 points, no unlocks, grudge 0 only.
##
## File: {"version", "points", "earned_total", "unlocked": [ids], "cosmetics_off": [ids],
##        "grudge_unlocked", "best_grudge_won", "runs", "wins", "last_grudge"}

const VERSION := 1

## false = never touch the disk (scripted runs; tests may turn it on with a temp `path`).
var persist: bool = true
var path: String = GameConfig.LEGACY_PATH

var points: int = 0
## Every point ever earned (for the stats line).
var earned_total: int = 0
var unlocked: Array[StringName] = []
## Owned cosmetics the player switched off.
var cosmetics_off: Array[StringName] = []
## Highest grudge level that can be picked (0..GRUDGE_MAX).
var grudge_unlocked: int = 0
## Highest grudge level won at (-1 = never won).
var best_grudge_won: int = -1
var runs: int = 0
var wins: int = 0
## The grudge level picked last (the new-run panel starts there).
var last_grudge: int = 0
## The last pay_run(): {points, total, breakdown: [[text, points]...], grudge_unlocked
## (-1 = none new), won}. The results screen reads it.
var last_award: Dictionary = {}
## The results screen's NEW RUN asks the title screen to open the new-run panel.
var open_new_run_panel: bool = false


func _ready() -> void:
	persist = not _is_scripted_run()
	load_file()


static func _is_scripted_run() -> bool:
	var loop := Engine.get_main_loop()
	return loop != null and loop.get_script() != null


# --- Unlocks ---------------------------------------------------------------------------

func is_unlocked(id: StringName) -> bool:
	return unlocked.has(id)


func get_cost(id: StringName) -> int:
	return int(GameState.get_legacy_unlock(id).get("cost", 0))


## Why `id` can't be bought ("" = it can).
func get_buy_problem(id: StringName) -> String:
	var unlock := GameState.get_legacy_unlock(id)
	if unlock.is_empty():
		return "Unknown unlock"
	if is_unlocked(id):
		return "Owned"
	if points < int(unlock.cost):
		return tr("Need %d more points") % (int(unlock.cost) - points)
	return ""


func buy(id: StringName) -> bool:
	if get_buy_problem(id) != "":
		return false
	points -= get_cost(id)
	unlocked.append(id)
	if is_cosmetic(id):
		_switch_off_rivals(id)
	Medals.record_best("legacy_unlocks", unlocked.size())
	_changed()
	return true


static func is_cosmetic(id: StringName) -> bool:
	return GameState.get_legacy_unlock(id).get("kind", &"") == &"cosmetic"


func is_cosmetic_on(id: StringName) -> bool:
	return is_unlocked(id) and not cosmetics_off.has(id)


## Switch an owned cosmetic on/off (one cap colour at a time).
func set_cosmetic(id: StringName, on: bool) -> void:
	if not is_unlocked(id) or not is_cosmetic(id) or is_cosmetic_on(id) == on:
		return
	if on:
		cosmetics_off.erase(id)
		_switch_off_rivals(id)
	else:
		cosmetics_off.append(id)
	_changed()


func _switch_off_rivals(id: StringName) -> void:
	if not id in GameConfig.LEGACY_EXCLUSIVE_COSMETICS:
		return
	for other in GameConfig.LEGACY_EXCLUSIVE_COSMETICS:
		if other != id and is_unlocked(other) and not cosmetics_off.has(other):
			cosmetics_off.append(other)


## What a new run starts with: every owned gameplay unlock (GameState.prepare_run()).
## Cosmetics are looks only: Main/Run reads them live (is_cosmetic_on()).
func get_run_unlocks() -> Array[StringName]:
	var out: Array[StringName] = []
	for unlock in GameConfig.LEGACY_UNLOCKS:
		var id: StringName = unlock.id
		if is_unlocked(id) and not is_cosmetic(id):
			out.append(id)
	return out


## Owned cosmetics that are switched on.
func get_active_cosmetics() -> Array[StringName]:
	var out: Array[StringName] = []
	for unlock in GameConfig.LEGACY_UNLOCKS:
		if is_cosmetic(unlock.id) and is_cosmetic_on(unlock.id):
			out.append(unlock.id)
	return out


func get_unlocked_count() -> int:
	return unlocked.size()


# --- Grudge ladder -----------------------------------------------------------------------

func can_pick_grudge(level: int) -> bool:
	return level >= 0 and level <= grudge_unlocked


func remember_grudge(level: int) -> void:
	level = clampi(level, 0, grudge_unlocked)
	if level != last_grudge:
		last_grudge = level
		_changed()


# --- Points --------------------------------------------------------------------------------

## Legacy points a run is worth: {points, breakdown: [[text, points]...]}.
## kos = your knockouts, bosses = MEGA BLUEs beaten, reward_mult = difficulty multiplier.
static func points_for_run(nights: int, kos: int, strikes: int, bosses: int, won: bool,
		grudge: int, reward_mult: float = 1.0) -> Dictionary:
	var parts: Array = []
	if nights > 0:
		parts.append([String(TranslationServer.translate("Nights survived x%d")) % nights, nights * GameConfig.LEGACY_POINTS_PER_NIGHT])
	var ko_points := kos / GameConfig.LEGACY_KOS_PER_POINT
	if ko_points > 0:
		parts.append([String(TranslationServer.translate("Knockouts (%d)")) % kos, ko_points])
	if strikes > 0:
		parts.append([String(TranslationServer.translate("Strikes x%d")) % strikes, strikes * GameConfig.LEGACY_POINTS_PER_STRIKE])
	if bosses > 0:
		parts.append([String(TranslationServer.translate("MEGA BLUE beaten x%d")) % bosses, bosses * GameConfig.LEGACY_POINTS_PER_BOSS])
	if won:
		parts.append([String(TranslationServer.translate("Feud won (grudge %d)")) % grudge if grudge > 0 else "Feud won",
			GameConfig.LEGACY_WIN_POINTS + GameConfig.LEGACY_WIN_POINTS_PER_GRUDGE * grudge])
	var total := 0
	for part in parts:
		total += int(part[1])
	if not is_equal_approx(reward_mult, 1.0) and total > 0:
		var scaled := roundi(total * reward_mult)
		parts.append([String(TranslationServer.translate("Difficulty x%s")) % str(snappedf(reward_mult, 0.01)), scaled - total])
		total = scaled
	return {"points": maxi(0, total), "breakdown": parts}


## The run in GameState is worth this many points in total (paid or not).
func points_for_current_run() -> Dictionary:
	return points_for_run(maxi(0, GameState.day_number - 1), Arcade.kos, GameState.run_strikes,
		GameState.run_bosses, GameState.run_won, GameState.run_grudge, GameState.get_difficulty_reward_mult())


## Pays what the current run earned and hasn't been paid yet (GameState.run_legacy_paid):
## at the victory (finished = false) and at the game over (finished = true). A won run is
## paid at its win, so an endless game over only pays the nights and KOs since. The win
## itself is counted once (record_win(): the next grudge level). Returns last_award.
func pay_run(finished: bool) -> Dictionary:
	var already_paid := GameState.run_legacy_paid
	# A won run was paid (more than 0: the win bonus alone is >= 16) at its win.
	var win_counted := GameState.run_won and already_paid > 0
	var worth := points_for_current_run()
	var due := maxi(0, int(worth.points) - already_paid)
	GameState.run_legacy_paid += due
	points += due
	earned_total += due
	var new_grudge := -1
	if GameState.run_won and not win_counted:
		new_grudge = record_win(GameState.run_grudge)
		runs += 1
	elif finished and not GameState.run_won:
		runs += 1
	last_award = {"points": due, "total": points, "breakdown": worth.breakdown, "run_points": int(worth.points),
		"grudge_unlocked": new_grudge, "won": GameState.run_won, "grudge": GameState.run_grudge}
	_changed()
	return last_award


## A win at `grudge`: counts it and unlocks the next level. Returns the level this win
## unlocked (-1 = nothing new).
func record_win(grudge: int) -> int:
	wins += 1
	best_grudge_won = maxi(best_grudge_won, grudge)
	var next := mini(grudge + 1, GameConfig.GRUDGE_MAX)
	if next > grudge_unlocked:
		grudge_unlocked = next
		return next
	return -1


func add_points(amount: int) -> void:
	points = maxi(0, points + amount)
	earned_total += maxi(0, amount)
	_changed()


# --- File ------------------------------------------------------------------------------------

## Forget everything (tests). With persist on it also deletes the file.
func reset_all() -> void:
	points = 0
	earned_total = 0
	unlocked = []
	cosmetics_off = []
	grudge_unlocked = 0
	best_grudge_won = -1
	runs = 0
	wins = 0
	last_grudge = 0
	last_award = {}
	open_new_run_panel = false
	if persist and FileAccess.file_exists(path):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	Events.legacy_changed.emit(points)


func to_dict() -> Dictionary:
	return {
		"version": VERSION,
		"points": points,
		"earned_total": earned_total,
		"unlocked": unlocked.map(func(id: StringName) -> String: return String(id)),
		"cosmetics_off": cosmetics_off.map(func(id: StringName) -> String: return String(id)),
		"grudge_unlocked": grudge_unlocked,
		"best_grudge_won": best_grudge_won,
		"runs": runs,
		"wins": wins,
		"last_grudge": last_grudge,
	}


## Reads a dictionary in the file's format (unknown ids are dropped, numbers clamped).
func from_dict(data: Dictionary) -> void:
	points = maxi(0, int(data.get("points", 0)))
	earned_total = maxi(points, int(data.get("earned_total", points)))
	unlocked = []
	for id in data.get("unlocked", []):
		var sid := StringName(str(id))
		if not GameState.get_legacy_unlock(sid).is_empty() and not unlocked.has(sid):
			unlocked.append(sid)
	cosmetics_off = []
	for id in data.get("cosmetics_off", []):
		var sid := StringName(str(id))
		if is_unlocked(sid) and not cosmetics_off.has(sid):
			cosmetics_off.append(sid)
	grudge_unlocked = clampi(int(data.get("grudge_unlocked", 0)), 0, GameConfig.GRUDGE_MAX)
	best_grudge_won = clampi(int(data.get("best_grudge_won", -1)), -1, GameConfig.GRUDGE_MAX)
	runs = maxi(0, int(data.get("runs", 0)))
	wins = maxi(0, int(data.get("wins", 0)))
	last_grudge = clampi(int(data.get("last_grudge", 0)), 0, grudge_unlocked)


func load_file() -> void:
	if not persist or not FileAccess.file_exists(path):
		return
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	if typeof(parsed) == TYPE_DICTIONARY:
		from_dict(parsed)


func save_file() -> void:
	if not persist:
		return
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file:
		file.store_string(JSON.stringify(to_dict(), "\t"))


func _changed() -> void:
	save_file()
	Events.legacy_changed.emit(points)
