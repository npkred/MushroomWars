extends CanvasLayer
## Meta overlay (v0.6, stream B2), CanvasLayer 6 in main.tscn:
##   * medal toasts: Events.medal_unlocked -> "MEDAL GET!" cards, queued, one at
##     a time at the bottom right (above the arcade XP bar along the bottom edge)
##   * the results screen at game over: waits for Events.game_results_ready
##     (from the Arcade); if none arrives within RESULTS_WAIT_SEC of
##     Events.game_over it builds the results itself (fallback) from
##     Arcade / GameState / Progress. Real results arriving later replace them.
## Also counts this run's knockouts and medals (for the fallback + results).
## v0.9 RUN: the VICTORY results (Events.run_won from Main/Run: the tree is paused) and
## the run + legacy keys on every results dict (_add_run_info()).

const RESULTS_WAIT_SEC := 0.45
const TOAST_HOLD_SEC := 3.6
## Holds shrink when several medals pop at once.
const TOAST_HOLD_BUSY_SEC := 2.2
const TOAST_HOLD_RUSH_SEC := 1.3
const TOAST_MARGIN := Vector2(26, 92)
const TOAST_MARGIN_RESULTS_TOP := 26.0

## Medal ids waiting for their toast.
var toast_queue: Array[StringName] = []
var current_toast: MedalToast
## Medals unlocked since this world loaded (= this run).
var run_medals: Array[StringName] = []
var run_kos: int = 0
var results_screen: ResultsScreen
var results_shown: bool = false

var _toast_root: Control
var _game_over_reason: String = ""
var _received_results: Dictionary = {}
var _waiting_for_results: bool = false


func _ready() -> void:
	add_to_group("meta_overlay")
	add_to_group("results_screen_host")
	_toast_root = Control.new()
	_toast_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_toast_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_toast_root)
	Events.medal_unlocked.connect(_on_medal_unlocked)
	Events.enemy_knocked_out.connect(func(_e: Node, _p: Vector2, _k: StringName) -> void: run_kos += 1)
	Events.game_over.connect(_on_game_over)
	Events.game_results_ready.connect(_on_game_results_ready)
	Events.run_won.connect(_on_run_won)


# --- Toasts ---------------------------------------------------------------------------

func _on_medal_unlocked(id: StringName) -> void:
	if not run_medals.has(id):
		run_medals.append(id)
	toast_queue.append(id)
	if current_toast == null:
		_next_toast()


func _next_toast() -> void:
	if toast_queue.is_empty():
		current_toast = null
		return
	var id: StringName = toast_queue.pop_front()
	var toast := MedalToast.new()
	toast.position = _toast_home()
	_toast_root.add_child(toast)
	current_toast = toast
	toast.finished.connect(_on_toast_finished)
	var hold := TOAST_HOLD_SEC
	if toast_queue.size() >= 3:
		hold = TOAST_HOLD_RUSH_SEC
	elif not toast_queue.is_empty():
		hold = TOAST_HOLD_BUSY_SEC
	toast.setup(id, hold)


## Bottom-right normally; top-right while the results screen is up (its buttons sit at
## the bottom).
func _toast_home() -> Vector2:
	var view := _toast_root.get_viewport_rect().size
	var home := view - MedalToast.SIZE - TOAST_MARGIN
	if results_screen != null and results_screen.visible:
		home.y = TOAST_MARGIN_RESULTS_TOP
	return home


## The results screen just came up: lift a toast that is already showing.
func _lift_current_toast() -> void:
	if is_instance_valid(current_toast):
		current_toast.position.y = _toast_home().y


func _on_toast_finished() -> void:
	current_toast = null
	_next_toast.call_deferred()


# --- Results ----------------------------------------------------------------------------

func _on_game_over(reason: String) -> void:
	_game_over_reason = reason
	if not _received_results.is_empty():
		_show_results.call_deferred()
		return
	_waiting_for_results = true
	get_tree().create_timer(RESULTS_WAIT_SEC, true).timeout.connect(func() -> void:
		if _waiting_for_results and not results_shown:
			_show_results())


func _on_game_results_ready(results: Dictionary) -> void:
	_received_results = results
	if results_shown:
		results_screen.update_results(_merged_results())
	else:
		_show_results.call_deferred()


func _show_results() -> void:
	if results_shown:
		return
	results_shown = true
	_waiting_for_results = false
	_ensure_results_screen()
	results_screen.show_results(_merged_results(), _game_over_reason, run_medals.duplicate())
	_lift_current_toast()


func _ensure_results_screen() -> void:
	if results_screen == null:
		results_screen = ResultsScreen.new()
		results_screen.name = "ResultsScreen"
		add_child(results_screen)
		# Toasts stay on top of the results.
		move_child(_toast_root, -1)


## v0.9 RUN: the feud is won (the tree is paused). KEEP PLAYING hides the screen again;
## a later game over (endless) shows the normal results on the same screen.
func _on_run_won(how: StringName) -> void:
	_ensure_results_screen()
	var data := build_fallback_results()
	data.erase("fallback")
	var arcade := Arcade.get_results()
	for key in arcade:
		data[key] = arcade[key]
	data["victory"] = true
	data["won_by"] = String(how)
	_add_run_info(data)
	results_screen.show_results(data, "", run_medals.duplicate())
	_lift_current_toast()


## The Arcade's results over the locally built ones (so any missing key still has a value).
func _merged_results() -> Dictionary:
	var out := build_fallback_results()
	if not _received_results.is_empty():
		out.erase("fallback")
		for key in _received_results:
			out[key] = _received_results[key]
	_add_run_info(out)
	return out


## v0.9 RUN: the run's keys (strikes, grudge, nights to win, endless) and what it paid
## in legacy points (Legacy.last_award, set by Main/Run before the results show).
static func _add_run_info(out: Dictionary) -> void:
	out["strikes"] = GameState.run_strikes
	out["grudge"] = GameState.run_grudge
	out["run_nights"] = GameState.run_nights
	out["endless"] = GameState.run_won
	out["session_mode"] = String(GameState.session_mode)
	var award: Dictionary = Legacy.last_award
	out["legacy_points"] = int(award.get("points", 0))
	out["legacy_total"] = int(award.get("total", Legacy.points))
	out["legacy_breakdown"] = award.get("breakdown", [])
	out["grudge_unlocked"] = int(award.get("grudge_unlocked", -1))


## Results from what the autoloads know (used when the Arcade sends none).
func build_fallback_results() -> Dictionary:
	var records := Medals.read_records()
	var score: int = Arcade.score
	var high := int(records.high_score)
	return {
		"score": score,
		"high_score": maxi(high, score),
		"new_high_score": score > 0 and score > high,
		"level": Arcade.level,
		"day": GameState.day_number,
		"nights_survived": maxi(0, GameState.day_number - 1),
		"kos": run_kos,
		"best_combo": int(Progress.records.get("best_combo", 0)),
		"perks": Arcade.perks.size(),
		"fallback": true,
	}
