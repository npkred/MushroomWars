extends Node
## Store platform glue (autoload name: Platform). v0.9 [PAD]: Steam through GodotSteam,
## but ONLY when it is installed (the GDExtension registers a "Steam" singleton) and
## GameConfig.STEAM_APP_ID is set. GodotSteam is never a hard dependency: every call
## below goes through Engine.get_singleton("Steam") + call(), so the game compiles and
## runs the same without it (itch.io, the editor, tests). How to install it, the App ID,
## achievements upload and cloud paths: docs/STEAM.md.
##
## What it does when Steam is on:
##   - medals -> achievements (Events.medal_unlocked; API name = medal id, see
##     achievement_id()); medals unlocked before Steam was added are synced at start.
##   - best run score -> leaderboard GameConfig.STEAM_LEADERBOARD (Events.game_results_ready).
##   - rich presence every GameConfig.STEAM_PRESENCE_SEC (menu / day N / night N / co-op /
##     versus / blood moon; tokens listed in PRESENCE_TOKENS and docs/STEAM.md).
##   - the Steam overlay pauses the game (Steam guideline), like a pad disconnect does.
##   - is_steam_deck() for Deck-only tweaks (Controls shows pad prompts from the start).
##
## Contract (keep these names):
##   is_steam() -> bool
##   unlock_achievement(id: StringName) -> void
##   submit_score(board: StringName, score: int) -> void
##   has_store_page() -> bool, open_store_page() -> void   (GameConfig.STORE_URL)
##
## Tests: scripted runs never start Steam. use_backend(fake) plugs in any Object (methods
## it lacks are skipped) and every Steam call is logged in `calls` as [method, args...].

## Rich presence "steam_display" tokens (localization file in docs/STEAM.md).
const PRESENCE_TOKENS: Array[String] = ["#Menu", "#Day", "#Night", "#BloodMoon", "#CoopDay",
		"#CoopNight", "#Versus"]
## Steamworks enums used for the leaderboard (ELeaderboardSortMethod / DisplayType).
const SORT_DESCENDING := 2
const DISPLAY_NUMERIC := 1

## The Steam singleton (or a test fake); null = no Steam, every call is a no-op.
var backend: Object = null
## Every Steam call made, newest last: [method, args...] (tests read this).
var calls: Array = []
## Why Steam is off ("" when it is on): "no app id", "GodotSteam not installed", ...
var status := "not started"

var _boards := {}            # leaderboard name -> handle
var _pending_scores := {}    # leaderboard name -> best score waiting for its handle
var _presence := {}          # last rich presence sent (key -> value)
var _presence_wait := 0.0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	Events.medal_unlocked.connect(_on_medal_unlocked)
	Events.game_results_ready.connect(_on_game_results)
	if Engine.get_main_loop().get_script() != null:
		status = "scripted run"
		return
	_start_steam()


func _process(delta: float) -> void:
	if backend == null:
		return
	_call(&"run_callbacks", [], false)
	_presence_wait -= delta
	if _presence_wait <= 0.0:
		_presence_wait = GameConfig.STEAM_PRESENCE_SEC
		update_presence()


# --- contract --------------------------------------------------------------------------

func is_steam() -> bool:
	return backend != null


## Unlocks the Steam achievement of a medal (or any achievement API name).
func unlock_achievement(id: StringName) -> void:
	if backend == null or String(id) == "":
		return
	_call(&"setAchievement", [String(id)])
	_call(&"storeStats", [])


## Sends a score to a leaderboard (Steam keeps the best one). Finds the board first.
func submit_score(board: StringName, score: int) -> void:
	if backend == null or score <= 0:
		return
	var key := String(board)
	if _boards.has(key):
		_call(&"uploadLeaderboardScore", [score, true, PackedInt32Array(), int(_boards[key])])
		return
	var first_ask := not _pending_scores.has(key)
	_pending_scores[key] = maxi(score, int(_pending_scores.get(key, 0)))
	if first_ask:
		_call(&"findOrCreateLeaderboard", [key, SORT_DESCENDING, DISPLAY_NUMERIC])


func has_store_page() -> bool:
	return GameConfig.STORE_URL != "" or (backend != null and GameConfig.STEAM_APP_ID > 0)


func open_store_page() -> void:
	if backend != null and GameConfig.STEAM_APP_ID > 0:
		_call(&"activateGameOverlayToStore", [GameConfig.STEAM_APP_ID, 0])
	elif GameConfig.STORE_URL != "":
		OS.shell_open(GameConfig.STORE_URL)


# --- extras ----------------------------------------------------------------------------

## Steam achievement API name of a medal: the medal id itself (tools/export_achievements.py
## writes the same names into marketing/steam/achievements/achievements.csv).
static func achievement_id(medal_id: StringName) -> String:
	return String(medal_id)


## True on a Steam Deck (Steam sets SteamDeck=1 for games it starts there).
func is_steam_deck() -> bool:
	if OS.get_environment("SteamDeck") == "1":
		return true
	return backend != null and bool(_call(&"isSteamRunningOnSteamDeck", [], false))


## Plugs in a Steam backend without starting Steam (tests pass a fake; null = off).
func use_backend(fake: Object) -> void:
	backend = fake
	status = "" if fake != null else "off"
	calls.clear()
	_boards.clear()
	_pending_scores.clear()
	_presence.clear()


## What rich presence should say right now: {"steam_display": token, "day": "N", "status": text}.
func presence_state() -> Dictionary:
	var tree := get_tree()
	if tree == null or tree.get_first_node_in_group("player") == null or not TimeManager.running:
		return {"steam_display": "#Menu", "day": "", "status": "In the menu"}
	var day := str(GameState.day_number)
	var night := TimeManager.is_night()
	var token := "#Night" if night else "#Day"
	var text := ("Night %s: defending the village" if night else "Day %s: farming") % day
	match GameState.session_mode:
		&"versus":
			token = "#Versus"
			text = tr("Day %s: red vs blue (local versus)") % day
		&"coop":
			token = "#CoopNight" if night else "#CoopDay"
			text += " (local co-op)"
	if night and GameState.session_mode != &"versus" and GameState.is_blood_moon_night(GameState.day_number):
		token = "#BloodMoon"
		text = tr("Night %s: BLOOD MOON") % day
	return {"steam_display": token, "day": day, "status": text}


## Sends rich presence keys that changed since last time.
func update_presence() -> void:
	if backend == null:
		return
	var state := presence_state()
	for key in state:
		if _presence.get(key) != state[key]:
			_presence[key] = state[key]
			_call(&"setRichPresence", [key, state[key]])


# --- Steam start-up ----------------------------------------------------------------------

func _start_steam() -> void:
	if GameConfig.STEAM_APP_ID <= 0:
		status = "no app id (GameConfig.STEAM_APP_ID = 0)"
		return
	if not ClassDB.class_exists("Steam") or not Engine.has_singleton("Steam"):
		status = "GodotSteam not installed"
		return
	var steam: Object = Engine.get_singleton("Steam")
	var id := str(GameConfig.STEAM_APP_ID)
	# Steam reads the App ID from these (works for every GodotSteam version's init call).
	OS.set_environment("SteamAppId", id)
	OS.set_environment("SteamGameId", id)
	var result: Variant = null
	if steam.has_method("steamInitEx"):
		result = steam.call("steamInitEx")
	elif steam.has_method("steamInit"):
		result = steam.call("steamInit")
	var ok := false
	if result is Dictionary:
		ok = int(result.get("status", -1)) == 0
		status = "" if ok else tr("Steam init failed: %s") % result.get("verbal", result)
	else:
		ok = bool(result)
		status = "" if ok else "Steam init failed (is Steam running?)"
	if not ok:
		push_warning("Platform: %s" % status)
		return
	backend = steam
	_connect_steam_signal(&"overlay_toggled", _on_overlay_toggled)
	_connect_steam_signal(&"leaderboard_find_result", _on_leaderboard_found)
	_sync_medals()
	update_presence()


## Connects a GodotSteam signal, keeping only the first `keep` arguments (they grew
## between GodotSteam versions).
func _connect_steam_signal(signal_name: StringName, method: Callable) -> void:
	if backend == null or not backend.has_signal(signal_name):
		return
	var keep := method.get_argument_count()
	var count := keep
	for info in backend.get_signal_list():
		if info["name"] == signal_name:
			count = (info["args"] as Array).size()
	backend.connect(signal_name, method.unbind(count - keep) if count > keep else method)


## Medals unlocked before Steam (or before this build) become achievements too.
func _sync_medals() -> void:
	var any := false
	for medal_id in Medals.unlocked:
		_call(&"setAchievement", [achievement_id(medal_id)])
		any = true
	if any:
		_call(&"storeStats", [])


## Calls a Steam method if the backend has it; logged in `calls` when `log_it`.
func _call(method: StringName, args: Array, log_it := true) -> Variant:
	if backend == null:
		return null
	if log_it:
		calls.append([method] + args)
	if not backend.has_method(method):
		return null
	return backend.callv(method, args)


# --- events --------------------------------------------------------------------------------

func _on_medal_unlocked(medal_id: StringName) -> void:
	unlock_achievement(StringName(achievement_id(medal_id)))


func _on_game_results(results: Dictionary) -> void:
	submit_score(StringName(GameConfig.STEAM_LEADERBOARD), int(results.get("score", 0)))


func _on_leaderboard_found(handle: int, found: int) -> void:
	if found == 0 or handle == 0:
		return
	# GodotSteam only says which handle came back: it answers the oldest open request.
	for key in _pending_scores:
		if not _boards.has(key):
			_boards[key] = handle
			_call(&"uploadLeaderboardScore", [int(_pending_scores[key]), true, PackedInt32Array(), handle])
			_pending_scores.erase(key)
			return


## Steam guideline: the overlay pauses the game (only mid-game, never on top of a menu).
func _on_overlay_toggled(active: bool) -> void:
	if not active or get_tree().paused or Controls.menus_active():
		return
	if get_tree().get_first_node_in_group("player") != null:
		Controls.send_action(&"pause")
