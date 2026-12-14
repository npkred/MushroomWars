extends Node
## Playtest kit (autoload name: Playtest), v0.9 SHIP. The balance numbers have never
## met a real player: this writes down what happens in every session so we can tune.
##
## ON in debug builds (editor, `--export-debug`) and in builds with the custom feature
## "playtest" (the "* Playtest" export presets); OFF in release builds and in scripted
## runs (tests, shot tours) unless a test sets `enabled = true`.
##
##  * One JSON log per session (each time the world loads: new game, continue, play
##    again) in GameConfig.PLAYTEST_DIR (user://playtest/run_<stamp>.json): build, mode,
##    difficulty, grudge level, then per day and per night: coins / wood earned and
##    spent, purchases (with cost), damage taken, KOs by kind, your knock-outs and their
##    likely cause, Town Hall HP (lowest, at dawn), raid waves (started / cleared),
##    stars, menu time; plus game over, where and how the session ended, F8 notes and a
##    short timeline. Rewritten at every dawn and dusk, every PLAYTEST_AUTOSAVE_SEC, at
##    game over and when the session ends, so a crash loses little ("ended": false).
##  * F8 = the feedback box (a note + "how fun is it right now" 1-5) on any screen,
##    saved as feedback_<stamp>.json next to the logs and inside the open log.
##  * tools/playtest_report.py merges a folder of logs into a markdown report.
##
## Main/Demo (scenes/ship/demo_gate.gd) opens and closes the session; everything else
## is Events listening (gameplay never calls this). Others may add a timeline line with
## `Playtest.note("text")` (no-op when off).

const FEEDBACK_BOX := preload("res://scenes/ship/feedback_box.gd")

## Logging on? (tests may flip it; see the header).
var enabled: bool = false
## Where logs and notes go (tests point it at their own folder).
var log_dir: String = GameConfig.PLAYTEST_DIR
## The open session's log ({} = none) and its file.
var session: Dictionary = {}
var session_path: String = ""
## The last session's file, also after it ended (tests, the F8 box).
var last_session_path: String = ""
## The F8 box (created on first use).
var feedback_box: CanvasLayer

var _play_sec: float = 0.0
var _since_write: float = 0.0
var _start_msec: int = 0
var _phase: Dictionary = {}
var _coins: int = 0
var _wood: int = 0
var _spend_frame: int = -1
var _spent_coins: int = 0
var _spent_wood: int = 0
var _menu_since_msec: int = -1
var _menu_kind: String = ""
var _menu_hint: String = ""
var _menu_hint_frame: int = -1
var _next_is_continue: bool = false
var _house_hp: int = -1
var _house_max: int = -1
var _blue_blast_msec: int = -100000
var _blue_blast_pos: Vector2 = Vector2.INF
var _blue_blast_radius: float = 0.0
var _last_tactic: StringName = &""
var _last_tactic_msec: int = -100000


func _ready() -> void:
	# The F8 box and the menu clock must work while the game is paused.
	process_mode = Node.PROCESS_MODE_ALWAYS
	enabled = should_enable()
	Events.game_loaded.connect(func() -> void: _next_is_continue = true)
	Events.day_started.connect(_on_phase_started.bind(&"day"))
	Events.night_started.connect(_on_phase_started.bind(&"night"))
	Events.coins_changed.connect(_on_coins_changed)
	Events.wood_changed.connect(_on_wood_changed)
	Events.upgrade_purchased.connect(func(id: StringName, level: int) -> void:
		_purchase.call_deferred("upgrade", String(id), level))
	Events.weapon_purchased.connect(func(id: StringName) -> void:
		_purchase.call_deferred("weapon", String(id), 1))
	Events.building_built.connect(func(site: String, id: StringName) -> void:
		_purchase.call_deferred("build", "%s@%s" % [id, site], 1))
	Events.building_upgraded.connect(func(site: String, level: int) -> void:
		_purchase.call_deferred("building_level", "%s@%s" % [GameState.village.get(site, &""), site], level))
	Events.village_level_changed.connect(func(level: int, upgraded: bool) -> void:
		if upgraded:
			_purchase.call_deferred("town_hall", "town_hall", level))
	Events.player_hurt.connect(_on_player_hurt)
	Events.player_knocked_out.connect(_on_player_knocked_out)
	Events.enemy_knocked_out.connect(_on_enemy_knocked_out)
	Events.house_health_changed.connect(_on_house_health_changed)
	Events.house_destroyed.connect(_on_house_destroyed)
	Events.building_wrecked.connect(func(site: String) -> void:
		_bump("buildings_wrecked")
		note("building wrecked: %s" % site))  # i18n-skip
	Events.wave_started.connect(_on_wave_started)
	Events.wave_cleared.connect(_on_wave_cleared)
	Events.all_waves_cleared.connect(func(_night: int, bonus: int) -> void:
		if not _phase.is_empty():
			_phase["all_waves_cleared"] = true
			_phase["waves_bonus"] = bonus
		note("all waves cleared (+%d)" % bonus))  # i18n-skip
	Events.night_report_ready.connect(_on_night_report)
	Events.progress_made.connect(_on_progress_made)
	Events.menu_visibility_changed.connect(_on_menu_visibility_changed)
	Events.open_shop_requested.connect(_hint_menu.bind("shop"))
	Events.open_build_menu_requested.connect(func(_site: String) -> void: _hint_menu("build"))
	Events.open_town_menu_requested.connect(_hint_menu.bind("town"))
	Events.game_over.connect(_on_game_over)
	Events.medal_unlocked.connect(func(id: StringName) -> void:
		_count_session("medals")
		note("medal %s" % id))  # i18n-skip
	Events.level_up.connect(func(level: int) -> void: note("level up -> %d" % level))  # i18n-skip
	Events.perk_chosen.connect(func(id: StringName) -> void: note("perk %s" % id))  # i18n-skip
	Events.boss_spawned.connect(func(_b: Node) -> void: note("MEGA BLUE appears"))  # i18n-skip
	Events.boss_defeated.connect(func() -> void: note("MEGA BLUE defeated"))  # i18n-skip
	Events.explosion.connect(_on_explosion)
	Events.neighbor_tactic.connect(func(kind: StringName, _p: Vector2) -> void:
		_last_tactic = kind
		_last_tactic_msec = Time.get_ticks_msec())
	Events.session_mode_changed.connect(func(mode: StringName) -> void:
		if not session.is_empty():
			session["mode"] = String(mode)
			note("mode -> %s" % mode))  # i18n-skip
	Events.local_player_joined.connect(func(p: int, d: int) -> void: note("player %d joined (pad %d)" % [p, d]))  # i18n-skip
	Events.local_player_left.connect(func(p: int) -> void: note("player %d left" % p))  # i18n-skip
	Events.demo_ended.connect(func(nights: int) -> void:
		if not session.is_empty():
			session["demo_ended"] = true
		note("demo ended after %d nights" % nights)  # i18n-skip
		write_now())


## The default for this build: debug or "playtest" builds, never scripted runs.
static func should_enable() -> bool:
	var loop := Engine.get_main_loop()
	var scripted := loop != null and loop.get_script() != null
	return (OS.is_debug_build() or OS.has_feature("playtest")) and not scripted


func _process(delta: float) -> void:
	if session.is_empty() or get_tree().paused:
		return
	_play_sec += delta
	_since_write += delta
	if _since_write >= GameConfig.PLAYTEST_AUTOSAVE_SEC:
		write_now()


func _input(event: InputEvent) -> void:
	var key := event as InputEventKey
	if key and key.pressed and not key.echo and key.keycode == KEY_F8 and enabled:
		toggle_feedback()
		get_viewport().set_input_as_handled()


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST:
		end_session("closed_window")
	elif what == NOTIFICATION_EXIT_TREE:
		end_session("quit")


# --- Session ------------------------------------------------------------------------

## Opens a log for the world that just loaded (Main/Demo calls it). No-op when off.
func begin_session() -> void:
	var continued := _next_is_continue
	_next_is_continue = false  # a load only counts for the world right after it
	if not enabled:
		return
	if not session.is_empty():
		end_session("restarted")
	_play_sec = 0.0
	_since_write = 0.0
	_start_msec = Time.get_ticks_msec()
	_phase = {}
	_coins = GameState.coins
	_wood = GameState.wood
	_spend_frame = -1
	_menu_since_msec = -1
	_house_hp = -1
	_house_max = -1
	var house := get_tree().get_first_node_in_group("red_house")
	if house and house.get("health"):
		_house_hp = int(house.health.current_health)
		_house_max = int(house.health.max_health)
	var stamp := Time.get_datetime_string_from_system().replace("-", "").replace(":", "").replace("T", "-")
	var id := "%s-%04d" % [stamp, randi() % 10000]
	var window := DisplayServer.window_get_size()
	session = {
		"log_version": GameConfig.PLAYTEST_LOG_VERSION,
		"game": GameConfig.GAME_TITLE,
		"version": str(ProjectSettings.get_setting("application/config/version", "0")),
		"session_id": id,
		"started_at": Time.get_datetime_string_from_system(),
		"ended_at": "",
		"ended": false,
		"build": {
			"debug": OS.is_debug_build(),
			"demo": OS.has_feature("demo"),
			"playtest": OS.has_feature("playtest"),
			"os": OS.get_name(),
			"locale": OS.get_locale(),
			"window": "%dx%d" % [window.x, window.y],
			"steam": Platform.is_steam(),
		},
		"tester": tester_id(),
		"started_as": "continue" if continued else "new",
		"start_day": GameState.day_number,
		"start_phase": "day" if TimeManager.is_day() else "night",
		"mode": String(GameState.session_mode),
		"difficulty": GameState.difficulty,
		"difficulty_name": GameState.get_difficulty_name(),
		"grudge": soft_int(GameState, ["run_grudge", "grudge_level", "grudge"], 0),
		"phases": [],
		"purchases": [],
		"deaths": [],
		"waves": [],
		"feedback": [],
		"game_over": {},
		"demo_ended": false,
		"totals": {},
		"end": {},
		"timeline": [],
	}
	session_path = log_dir.path_join("run_%s.json" % id)
	last_session_path = session_path
	note("session start (%s, day %d)" % [session.started_as, GameState.day_number])  # i18n-skip
	write_now()


## Closes the open log. reason: left_world (title, new game, quit button), game_over,
## demo_end, closed_window, quit, restarted... First call wins; no-op without a session.
func end_session(reason: String) -> void:
	if session.is_empty():
		return
	if reason == "left_world" and bool(session.get("demo_ended", false)):
		reason = "demo_end"
	elif reason == "left_world" and not (session.get("game_over", {}) as Dictionary).is_empty():
		reason = "game_over"
	note("session end: %s" % reason)  # i18n-skip
	_close_menu_clock()
	_close_phase()
	var player := get_tree().get_first_node_in_group("player") as Node2D
	var interior: Node = player.get("current_interior") if player else null
	session["ended"] = true
	session["ended_at"] = Time.get_datetime_string_from_system()
	session["end"] = {
		"reason": reason,
		"day": GameState.day_number,
		"phase": "day" if TimeManager.is_day() else "night",
		"phase_time_left": snappedf(TimeManager.time_left, 0.1),
		"position": [roundi(player.global_position.x), roundi(player.global_position.y)] if player else [],
		"interior": str(interior.name) if interior else "",
		"coins": GameState.coins,
		"wood": GameState.wood,
		"village_level": GameState.village_level,
		"score": Arcade.score,
		"level": Arcade.level,
	}
	write_now()
	session = {}
	session_path = ""


## An anonymous id for this computer (random, made once, kept in the log folder): the
## report counts testers with it. No names, no hardware ids.
func tester_id() -> String:
	var path := log_dir.path_join("tester_id.txt")
	if FileAccess.file_exists(path):
		var known := FileAccess.get_file_as_string(path).strip_edges()
		if known != "":
			return known
	var id := "%08x" % (randi() & 0x7fffffff)
	DirAccess.make_dir_recursive_absolute(log_dir)
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f:
		f.store_string(id)
		f.close()
	return id


func is_active() -> bool:
	return not session.is_empty()


## A free-form timeline line (anyone may call it; no-op when there is no session).
func note(text: String) -> void:
	if session.is_empty():
		return
	var timeline: Array = session.timeline
	timeline.append([snappedf(_play_sec, 0.1), _phase_label(), text])
	while timeline.size() > GameConfig.PLAYTEST_MAX_TIMELINE:
		timeline.pop_front()


## Writes the open log to disk now. Returns false when off / on error.
func write_now() -> bool:
	_since_write = 0.0
	if session.is_empty() or session_path == "":
		return false
	session["play_sec"] = snappedf(_play_sec, 0.1)
	session["real_sec"] = snappedf((Time.get_ticks_msec() - _start_msec) / 1000.0, 0.1)
	session["totals"] = _totals()
	var phases: Array = session.phases.duplicate(true)
	if not _phase.is_empty():
		phases.append(_finished_copy(_phase))
	var out := session.duplicate(true)
	out["phases"] = phases
	return _write_json(session_path, out)


# --- Phases -------------------------------------------------------------------------

func _on_phase_started(day: int, kind: StringName) -> void:
	if session.is_empty():
		return
	var resuming := TimeManager.resuming
	if kind == &"day" and not resuming and not _phase.is_empty() and _phase.kind == "night":
		_phase["town_hall_hp_at_dawn"] = [_house_hp, _house_max]
		note("dawn: Town Hall %d/%d" % [_house_hp, _house_max])  # i18n-skip
	_close_phase()
	_phase = {
		"kind": String(kind),
		"n": day,
		# true = picked up mid-phase from a save (a new game's first day is not "resumed")
		"resumed": resuming and session.get("started_as", "") == "continue",
		"start_sec": snappedf(_play_sec, 0.1),
		"coins_at_start": GameState.coins,
		"wood_at_start": GameState.wood,
		"village_level": GameState.village_level,
		"blood_moon": kind == &"night" and GameState.is_blood_moon(),
		"coins_earned": 0, "coins_spent": 0, "wood_earned": 0, "wood_spent": 0,
		"purchases": 0, "damage_taken": 0, "player_kos": 0, "kos": {},
		"town_hall_damage": 0, "town_hall_min": _house_hp, "town_hall_max": _house_max,
		"buildings_wrecked": 0, "waves_started": 0, "waves_cleared": 0,
		"all_waves_cleared": false, "menu_sec": 0.0, "progress": {},
	}
	if not resuming:
		note("%s %d begins" % [kind, day])  # i18n-skip
	write_now()


func _close_phase() -> void:
	if _phase.is_empty():
		return
	(session.phases as Array).append(_finished_copy(_phase))
	_phase = {}


## The phase record as it stands now (+ length and end values).
func _finished_copy(phase: Dictionary) -> Dictionary:
	var out := phase.duplicate(true)
	out["sec"] = snappedf(_play_sec - float(phase.start_sec), 0.1)
	out["coins_at_end"] = GameState.coins
	out["town_hall_hp_end"] = _house_hp
	out["menu_sec"] = snappedf(float(phase.menu_sec), 0.01)
	return out


func _phase_label() -> String:
	if _phase.is_empty():
		return "-"
	return "%s %d" % [_phase.kind, int(_phase.n)]


func _bump(key: String, amount: Variant = 1) -> void:
	if _phase.is_empty():
		return
	_phase[key] = _phase.get(key, 0) + amount


func _count_session(key: String) -> void:
	if session.is_empty():
		return
	session[key] = int(session.get(key, 0)) + 1


# --- Economy ------------------------------------------------------------------------

func _on_coins_changed(amount: int) -> void:
	var delta := amount - _coins
	_coins = amount
	if session.is_empty() or delta == 0:
		return
	if delta > 0:
		_bump("coins_earned", delta)
	else:
		_bump("coins_spent", -delta)
		_mark_spend(-delta, 0)


func _on_wood_changed(amount: int) -> void:
	var delta := amount - _wood
	_wood = amount
	if session.is_empty() or delta == 0:
		return
	if delta > 0:
		_bump("wood_earned", delta)
	else:
		_bump("wood_spent", -delta)
		_mark_spend(0, -delta)


## Spending in this frame is the cost of the purchase announced in the same frame.
func _mark_spend(coins: int, wood: int) -> void:
	var frame := Engine.get_process_frames()
	if frame != _spend_frame:
		_spend_frame = frame
		_spent_coins = 0
		_spent_wood = 0
	_spent_coins += coins
	_spent_wood += wood


func _purchase(kind: String, id: String, level: int) -> void:
	if session.is_empty():
		return
	var same_frame := _spend_frame == Engine.get_process_frames()
	var coins := _spent_coins if same_frame else 0
	var wood := _spent_wood if same_frame else 0
	if same_frame:  # one spend pays for one purchase
		_spent_coins = 0
		_spent_wood = 0
	(session.purchases as Array).append({
		"t": snappedf(_play_sec, 0.1), "phase": _phase_label(), "day": GameState.day_number,
		"kind": kind, "id": id, "level": level, "coins": coins, "wood": wood,
	})
	_bump("purchases")
	note("bought %s %s%s (%dc %dw)" % [kind, id, (" lv%d" % level) if level > 1 else "", coins, wood])  # i18n-skip


func _on_progress_made(kind: StringName, amount: int) -> void:
	if _phase.is_empty():
		return
	var progress: Dictionary = _phase.progress
	progress[String(kind)] = int(progress.get(String(kind), 0)) + amount


# --- Fights -------------------------------------------------------------------------

func _on_player_hurt(amount: int) -> void:
	_bump("damage_taken", amount)


func _on_player_knocked_out() -> void:
	if session.is_empty():
		return
	_bump("player_kos")
	var cause := guess_cause()
	(session.deaths as Array).append({
		"t": snappedf(_play_sec, 0.1), "phase": _phase_label(), "day": GameState.day_number,
		"cause": cause, "position": _player_position(),
	})
	note("you were knocked out (%s)" % cause)  # i18n-skip


func _on_enemy_knocked_out(enemy: Node, _pos: Vector2, kind: StringName) -> void:
	if _phase.is_empty():
		return
	var key := String(kind)
	if kind == &"raider" and is_instance_valid(enemy) and enemy.get("kind") != null:
		key = "raider_%s" % enemy.get("kind")
	var kos: Dictionary = _phase.kos
	kos[key] = int(kos.get(key, 0)) + 1


func _on_explosion(pos: Vector2, radius: float, team: int) -> void:
	if team == GameConfig.Team.BLUE:
		_blue_blast_msec = Time.get_ticks_msec()
		_blue_blast_pos = pos
		_blue_blast_radius = radius


## What most likely knocked you out: a blue blast that just went off around you, else
## the nearest enemy (neighbor / mega_blue / raider_<kind> / minion / goblin...).
func guess_cause() -> String:
	var player := get_tree().get_first_node_in_group("player") as Node2D
	if player == null:
		return "unknown"
	var now := Time.get_ticks_msec()
	var memory := int(GameConfig.PLAYTEST_BLAST_MEMORY_SEC * 1000.0)
	if now - _blue_blast_msec <= memory and _blue_blast_pos != Vector2.INF \
			and player.global_position.distance_to(_blue_blast_pos) <= _blue_blast_radius + 60.0:
		if _last_tactic == &"bomb_blast" and now - _last_tactic_msec <= memory:
			return "spore_bomb"
		return "explosion"
	var best: Node2D = null
	var best_d := GameConfig.PLAYTEST_CAUSE_RADIUS
	for e in get_tree().get_nodes_in_group("enemy"):
		var n := e as Node2D
		if n == null or not is_instance_valid(n):
			continue
		var d := n.global_position.distance_to(player.global_position)
		if d < best_d:
			best_d = d
			best = n
	return describe_enemy(best) if best else "unknown"


static func describe_enemy(enemy: Node) -> String:
	if enemy == null:
		return "unknown"
	if enemy.has_method("is_boss") and enemy.is_boss():
		return "mega_blue"
	if enemy.is_in_group("raider"):
		return "raider_%s" % enemy.get("kind")
	if enemy.is_in_group("minion"):
		return "minion"
	if enemy.is_in_group("loot_goblin"):
		return "goblin"
	if enemy.has_method("is_boss"):
		return "neighbor"
	return str(enemy.name).to_snake_case()


func _on_house_health_changed(team: int, current: int, maximum: int) -> void:
	if team != GameConfig.Team.RED:
		return
	var before := _house_hp
	_house_hp = current
	_house_max = maximum
	if _phase.is_empty():
		return
	if before >= 0 and current < before:
		_bump("town_hall_damage", before - current)
	_phase["town_hall_min"] = current if int(_phase.get("town_hall_min", -1)) < 0 else mini(int(_phase.town_hall_min), current)
	_phase["town_hall_max"] = maximum


func _on_house_destroyed(team: int) -> void:
	if team == GameConfig.Team.BLUE:
		_bump("blue_house_flattened")
		note("you flattened his house")  # i18n-skip


func _on_wave_started(wave: int, total: int, enemies: int) -> void:
	if session.is_empty():
		return
	_bump("waves_started")
	(session.waves as Array).append({
		"night": GameState.day_number, "wave": wave, "total": total, "enemies": enemies,
		"start_sec": snappedf(_play_sec, 0.1), "cleared": false, "clear_sec": -1.0,
		"blood_moon": GameState.is_blood_moon(),
	})
	note("wave %d/%d (%d raiders)" % [wave, total, enemies])  # i18n-skip


func _on_wave_cleared(wave: int, total: int) -> void:
	if session.is_empty():
		return
	_bump("waves_cleared")
	var waves: Array = session.waves
	for i in range(waves.size() - 1, -1, -1):
		var w: Dictionary = waves[i]
		if int(w.night) == GameState.day_number and int(w.wave) == wave and not w.cleared:
			w["cleared"] = true
			w["clear_sec"] = snappedf(_play_sec - float(w.start_sec), 0.1)
			break
	note("wave %d/%d cleared" % [wave, total])  # i18n-skip


func _on_night_report(report: Dictionary) -> void:
	# Comes at dawn, after the night record was closed: attach it to that night.
	var phases: Array = session.get("phases", [])
	for i in range(phases.size() - 1, -1, -1):
		var p: Dictionary = phases[i]
		if p.kind == "night" and int(p.n) == int(report.get("night", -1)):
			p["stars"] = int(report.get("star_count", 0))
			break


func _on_game_over(reason: String) -> void:
	if session.is_empty():
		return
	session["game_over"] = {"reason": reason, "day": GameState.day_number,
		"t": snappedf(_play_sec, 0.1), "phase": _phase_label()}
	note("GAME OVER: %s" % reason)  # i18n-skip
	write_now()


# --- Menus --------------------------------------------------------------------------

func _hint_menu(kind: String) -> void:
	_menu_hint = kind
	_menu_hint_frame = Engine.get_process_frames()


func _on_menu_visibility_changed(open: bool) -> void:
	if session.is_empty():
		return
	if open:
		if _menu_since_msec < 0:
			_menu_since_msec = Time.get_ticks_msec()
			_menu_kind = _menu_hint if _menu_hint_frame == Engine.get_process_frames() else _visible_menu()
			var menus: Dictionary = session.get("menus", {})
			menus[_menu_kind] = int(menus.get(_menu_kind, 0)) + 1
			session["menus"] = menus
	else:
		_close_menu_clock()


func _close_menu_clock() -> void:
	if _menu_since_msec < 0:
		return
	var sec := (Time.get_ticks_msec() - _menu_since_msec) / 1000.0
	_menu_since_msec = -1
	if session.is_empty():
		return
	session["menu_sec"] = snappedf(float(session.get("menu_sec", 0.0)) + sec, 0.01)
	var by_kind: Dictionary = session.get("menu_sec_by_kind", {})
	by_kind[_menu_kind] = snappedf(float(by_kind.get(_menu_kind, 0.0)) + sec, 0.01)
	session["menu_sec_by_kind"] = by_kind
	_bump("menu_sec", sec)


## Which menu just opened (T key, E on a lot...): the first visible GameMenu, else pause.
func _visible_menu() -> String:
	var scene := get_tree().current_scene
	if scene:
		for menu_name in ["ShopMenu", "BuildMenu", "TownMenu"]:
			var layer := scene.get_node_or_null(menu_name) as CanvasLayer
			if layer and layer.visible:
				return menu_name.trim_suffix("Menu").to_lower()  # i18n-skip
	return "pause"


# --- Feedback (F8) ------------------------------------------------------------------

func toggle_feedback() -> void:
	if feedback_box and feedback_box.visible:
		feedback_box.close()
	else:
		open_feedback()


func open_feedback() -> CanvasLayer:
	if feedback_box == null:
		feedback_box = FEEDBACK_BOX.new()
		feedback_box.name = "FeedbackBox"
		add_child(feedback_box)
		feedback_box.submitted.connect(save_feedback)
	feedback_box.open()
	return feedback_box


## Saves a note (+ fun 1-5, 0 = not given) next to the logs and into the open log.
## Returns the note's file path ("" on error).
func save_feedback(text: String, fun: int) -> String:
	var stamp := Time.get_datetime_string_from_system().replace("-", "").replace(":", "").replace("T", "-")
	var note_data := {
		"saved_at": Time.get_datetime_string_from_system(),
		"session_id": session.get("session_id", ""),
		"version": str(ProjectSettings.get_setting("application/config/version", "0")),
		"demo": OS.has_feature("demo"),
		"text": text.strip_edges(),
		"fun": clampi(fun, 0, 5),
		"context": _context(),
	}
	var path := log_dir.path_join("feedback_%s-%04d.json" % [stamp, randi() % 10000])
	if not _write_json(path, note_data):
		return ""
	if not session.is_empty():
		(session.feedback as Array).append(note_data)
		note("F8 feedback (fun %d)" % note_data.fun)  # i18n-skip
		write_now()
	return path


## Where the player is right now (for notes).
func _context() -> Dictionary:
	var scene := get_tree().current_scene
	var ctx := {"screen": str(scene.name) if scene else ""}
	if TimeManager.running:
		ctx["day"] = GameState.day_number
		ctx["phase"] = "day" if TimeManager.is_day() else "night"
		ctx["phase_time_left"] = snappedf(TimeManager.time_left, 0.1)
		ctx["coins"] = GameState.coins
		ctx["village_level"] = GameState.village_level
		ctx["position"] = _player_position()
	return ctx


# --- Helpers ------------------------------------------------------------------------

func _totals() -> Dictionary:
	var all: Array = session.phases.duplicate()
	if not _phase.is_empty():
		all.append(_phase)
	var t := {"coins_earned": 0, "coins_spent": 0, "wood_earned": 0, "wood_spent": 0,
		"damage_taken": 0, "player_kos": 0, "kos": 0, "waves_started": 0, "waves_cleared": 0,
		"purchases": 0, "nights_played": 0, "days_played": 0}
	for p: Dictionary in all:
		for key in ["coins_earned", "coins_spent", "wood_earned", "wood_spent", "damage_taken",
				"player_kos", "waves_started", "waves_cleared", "purchases"]:
			t[key] += int(p.get(key, 0))
		for k in p.get("kos", {}):
			t.kos += int(p.kos[k])
		t["nights_played" if p.kind == "night" else "days_played"] += 1
	t["menu_sec"] = snappedf(float(session.get("menu_sec", 0.0)), 0.01)
	t["medals"] = int(session.get("medals", 0))
	t["feedback_notes"] = (session.feedback as Array).size()
	return t


func _player_position() -> Array:
	var player := get_tree().get_first_node_in_group("player") as Node2D
	return [roundi(player.global_position.x), roundi(player.global_position.y)] if player else []


func _write_json(path: String, data: Dictionary) -> bool:
	DirAccess.make_dir_recursive_absolute(path.get_base_dir())
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f == null:
		push_warning("Playtest: can't write %s (%s)" % [path, error_string(FileAccess.get_open_error())])
		return false
	f.store_string(JSON.stringify(data, "\t"))
	f.close()
	return true


## An int property of `obj` under the first of `names` that exists (other streams'
## fields we don't own, e.g. the grudge level), else `fallback`.
static func soft_int(obj: Object, names: Array, fallback: int) -> int:
	if obj == null:
		return fallback
	for n in names:
		var v: Variant = obj.get(n)
		if v != null and (typeof(v) == TYPE_INT or typeof(v) == TYPE_FLOAT):
			return int(v)
	return fallback
