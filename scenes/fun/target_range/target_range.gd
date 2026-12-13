extends Node2D
## v0.7 F1: the TARGET RANGE (BuildingData.scene_path of data/buildings/target_range.tres).
## BuildSite adds this on top of its lot when the range is built and calls
## setup(site) + set_level(level).
##
## The BuildSite sprite is the booth (backdrop, posts, awning, sign); this scene
## adds the two pop-up lanes, the middle ledge and the front counter as layers
## drawn from the same pre-rendered canvas (tools/render_fun.py), so targets
## really pop up from behind the ledge / the counter:
##     booth (BuildSite) -> BackLane -> Ledge -> FrontLane -> Counter
##
## Play: E at the counter (by day) -> 3-2-1 -> a GameState.get_range_round_sec()
## round of pop-up targets (any-time targets: shoot them with a gun or the bow).
## Hits score (bulls more), hit streaks raise a multiplier (x2, x3), the red
## villager cut-out costs points. The first round of a day pays coins
## (GameState.get_range_coins), then RANGE_PRACTICE_ROUNDS practice rounds.
## The best score is kept by FunDirector (saved). Cues: range_start, target_pop,
## target_hit, range_end.

const TARGET_SCRIPT := preload("res://scenes/fun/target_range/range_target.gd")
const INTERACT_PROXY := preload("res://scenes/fun/common/interact_proxy.gd")
const TEX_LEDGE := preload("res://assets/sprites/fun/hd/target_range_ledge.png")
const TEX_COUNTER := preload("res://assets/sprites/fun/hd/target_range_counter.png")
const FONT := preload("res://assets/fonts/LilitaOne-Regular.woff2")

## Lane geometry (from tools/render_fun.py): picture centre y, hit-line y.
const LANES := {
	&"front": {"disc": -66.0, "body": -18.0},
	&"back": {"disc": -101.5, "body": -32.0},
}
## Targets slide within +- this (world px) of the centre.
const LANE_HALF := 72.0
## Centre of the scoreboard (over the "TARGET RANGE" sign on the awning).
const BOARD_CENTER := Vector2(0, -161)
const KIND_HALF_WIDTH := {&"bullseye": 18.0, &"blue": 24.0, &"friend": 24.0, &"gold": 14.0}
const KIND_SPEED := {&"bullseye": Vector2(35, 75), &"blue": Vector2(45, 85), &"friend": Vector2(40, 70), &"gold": Vector2(140, 175)}
const HIT_TEXTS := {&"bullseye": ["NICE!", "BULLSEYE!"], &"blue": ["BONK!", "HEADSHOT!"], &"gold": ["GOLD!", "GOLD!"], &"friend": ["OOPS!", "OOPS!"]}

enum State { IDLE, COUNTDOWN, PLAYING, RESULT }

var site: Node = null
var level: int = 1
var state: State = State.IDLE
var round_kind: StringName = &"paid"
var score: int = 0
var hits: int = 0
var shots: int = 0
var streak: int = 0
var best_streak: int = 0
var time_left: float = 0.0
## Coins paid for the last round.
var last_coins: int = 0
var last_record: bool = false
## Pop-up rolls (seed it in tests).
var rng := RandomNumberGenerator.new()
## Tests: false = no automatic pop-ups (spawn_target() still works).
var auto_spawn: bool = true

var back_lane: Node2D
var front_lane: Node2D
var ledge: Sprite2D
var counter: Sprite2D
var board: Label
var big: Label
var _proxy: Area2D
var _spawn_wait: float = 0.0
var _local_best: int = 0
var _big_tween: Tween


func _ready() -> void:
	rng.randomize()
	back_lane = Node2D.new()
	back_lane.name = "BackLane"
	add_child(back_lane)
	ledge = Sprite2D.new()
	ledge.name = "Ledge"
	BuildingArt.place(ledge, TEX_LEDGE)
	add_child(ledge)
	front_lane = Node2D.new()
	front_lane.name = "FrontLane"
	add_child(front_lane)
	counter = Sprite2D.new()
	counter.name = "Counter"
	BuildingArt.place(counter, TEX_COUNTER)
	add_child(counter)
	_proxy = INTERACT_PROXY.make(self, 44.0, Vector2(0, 10), -1)
	add_child(_proxy)
	# (Labels scale around their centre: position = centre - size / 2.)
	# The scoreboard covers the "TARGET RANGE" sign while a round runs.
	board = _make_label(18, Color(1.0, 0.93, 0.7), Vector2(380, 58))
	var plate := StyleBoxFlat.new()
	plate.bg_color = Color(0.13, 0.06, 0.05, 0.96)
	plate.border_color = Color(1.0, 0.78, 0.3)
	plate.set_border_width_all(5)
	plate.set_corner_radius_all(14)
	board.add_theme_stylebox_override("normal", plate)
	board.position = BOARD_CENTER - board.size / 2.0
	board.visible = false
	big = _make_label(64, Color(1.0, 0.86, 0.3))
	big.position = Vector2(0, -80) - big.size / 2.0
	big.visible = false
	Events.gun_fired.connect(_on_gun_fired)
	Events.night_started.connect(_on_night_started)


## World text: drawn at 2x and scaled 0.5 (crisp under the 2x camera).
func _make_label(font_size: int, color: Color, box := Vector2.ZERO) -> Label:
	var label := Label.new()
	label.add_theme_font_override("font", FONT)
	label.add_theme_font_size_override("font_size", font_size * 2)
	label.add_theme_color_override("font_color", color)
	label.add_theme_color_override("font_outline_color", Color(0.07, 0.03, 0.02))
	label.add_theme_constant_override("outline_size", 14)
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.size = box if box != Vector2.ZERO else Vector2(640, font_size * 2.6)
	label.scale = Vector2(0.5, 0.5)
	label.pivot_offset = label.size / 2.0
	label.z_as_relative = false
	label.z_index = 60
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(label)
	return label


## BuildSite hands itself over. Bullets fly over the counter: the site's solid
## footprint moves to the world layer (still blocks walking, not shots).
func setup(p_site: Node) -> void:
	site = p_site
	_fix_site_body()


func set_level(p_level: int) -> void:
	level = maxi(1, p_level)
	_fix_site_body()


func _fix_site_body() -> void:
	var site_body := site.get("body") as CollisionObject2D if site else null
	if site_body:
		site_body.collision_layer = 1


func _director() -> Node:
	return get_tree().get_first_node_in_group("fun_director") if is_inside_tree() else null


func get_best() -> int:
	var director := _director()
	return int(director.range_best) if director else _local_best


func get_round_kind() -> StringName:
	var director := _director()
	return director.get_range_round_kind() if director else &"paid"


# --- Interaction -------------------------------------------------------------------------

func interact(_player: Node) -> void:
	if state == State.IDLE:
		start_round()


func get_interact_prompt() -> String:
	if site and site.has_method("is_wrecked") and site.is_wrecked():
		return "Target Range (wrecked: fixed at dawn)"
	if not TimeManager.is_day():
		return "Target Range (opens at dawn)"
	match state:
		State.COUNTDOWN, State.PLAYING:
			return "Shoot the targets! (aim up at the booth)"
		State.RESULT:
			return "Target Range: score %d" % score
	if _best_ranged_weapon() == &"":
		return "Target Range: bring a gun or a bow (shop)"
	match get_round_kind():
		&"paid":
			return "[E] Target Range: play! (up to %d coins, best %d)" % [GameConfig.RANGE_COINS_MAX, get_best()]
		&"practice":
			return "[E] Target Range: practice round (best %d)" % get_best()
	return "Target Range: come back tomorrow! (best %d)" % get_best()


func set_highlighted(on: bool) -> void:
	if counter:
		counter.self_modulate = Color(1.12, 1.12, 1.0) if on else Color.WHITE


## The best gun you own (by price), else the bow; &"" if you have neither.
func _best_ranged_weapon() -> StringName:
	var best: StringName = &""
	var best_cost := -1
	for data in WeaponCatalog.all():
		if data.kind == WeaponData.Kind.MELEE or not GameState.owns_weapon(data.id):
			continue
		var cost := data.cost + (100000 if data.kind == WeaponData.Kind.GUN else 0)
		if cost > best_cost:
			best_cost = cost
			best = data.id
	return best


# --- A round ------------------------------------------------------------------------------

## Starts a round (3-2-1 first unless countdown = false). False if it can't now.
func start_round(countdown: bool = true) -> bool:
	if state != State.IDLE or not TimeManager.is_day():
		return false
	if site and site.has_method("is_wrecked") and site.is_wrecked():
		return false
	var director := _director()
	var kind := get_round_kind()
	if kind == &"none":
		Events.show_message.emit("The Target Range is closed for today. Come back tomorrow!")
		return false
	round_kind = director.begin_range_round() if director else &"paid"
	# Holding a stick? Grab your best gun (or the bow).
	var weapon := GameState.get_equipped_weapon()
	if weapon.kind == WeaponData.Kind.MELEE:
		var ranged := _best_ranged_weapon()
		if ranged != &"":
			GameState.equip_weapon(ranged)
	score = 0
	hits = 0
	shots = 0
	streak = 0
	best_streak = 0
	last_coins = 0
	last_record = false
	time_left = GameState.get_range_round_sec(level)
	_clear_targets()
	Events.fun_event_started.emit(&"target_range", global_position)
	if round_kind == &"practice":
		Events.show_message.emit("Practice round: no coins, but the record counts!")
	if countdown:
		state = State.COUNTDOWN
		_run_countdown()
	else:
		_go()
	return true


func _run_countdown() -> void:
	var step := GameConfig.RANGE_COUNTDOWN_SEC / 3.0
	for text in ["3", "2", "1"]:
		_show_big(text, Color(1.0, 0.93, 0.7))
		Events.sfx_cue.emit(&"target_pop", global_position + Vector2(0, -90))
		await Fx.node_timer(self, step)
		if state != State.COUNTDOWN:
			return
	_go()


func _go() -> void:
	state = State.PLAYING
	_spawn_wait = 0.2
	_show_big("GO!", Color(0.6, 1.0, 0.5))
	Events.sfx_cue.emit(&"range_start", global_position)
	_update_board()
	board.visible = true


func _show_big(text: String, color: Color, hold: float = 0.6) -> void:
	big.text = text
	big.add_theme_color_override("font_color", color)
	big.visible = true
	big.modulate.a = 1.0
	big.scale = Vector2(0.2, 0.2)
	if _big_tween:
		_big_tween.kill()
	_big_tween = big.create_tween()
	_big_tween.tween_property(big, "scale", Vector2(0.6, 0.6), 0.14).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_big_tween.tween_property(big, "scale", Vector2(0.5, 0.5), 0.08)
	_big_tween.tween_interval(hold)
	_big_tween.tween_property(big, "modulate:a", 0.0, 0.25)
	_big_tween.tween_callback(func() -> void: big.visible = false)


func _process(delta: float) -> void:
	if state != State.PLAYING:
		return
	time_left -= delta
	if auto_spawn:
		_spawn_wait -= delta
		if _spawn_wait <= 0.0 and get_target_count() < GameConfig.RANGE_MAX_TARGETS:
			_spawn_wait = rng.randf_range(GameConfig.RANGE_SPAWN_EVERY.x, GameConfig.RANGE_SPAWN_EVERY.y)
			spawn_random_target()
	_update_board()
	if time_left <= 0.0:
		end_round()


func get_target_count() -> int:
	var n := 0
	for target in get_targets():
		if int(target.get("state")) != 2:  # not DOWN
			n += 1
	return n


func spawn_random_target() -> Node2D:
	var total := 0
	for k in GameConfig.RANGE_TARGET_WEIGHTS:
		total += int(GameConfig.RANGE_TARGET_WEIGHTS[k])
	var roll := rng.randi_range(1, maxi(1, total))
	var kind: StringName = &"bullseye"
	for k in GameConfig.RANGE_TARGET_WEIGHTS:
		roll -= int(GameConfig.RANGE_TARGET_WEIGHTS[k])
		if roll <= 0:
			kind = k
			break
	var lane: StringName = &"back" if _lane_count(back_lane) < _lane_count(front_lane) else &"front"
	if rng.randf() < 0.3:
		lane = &"front" if lane == &"back" else &"back"
	if kind == &"gold":
		lane = &"back"
	return spawn_target(lane, kind)


## Pops a target up (x = NAN: random spot). Returns it.
func spawn_target(lane: StringName, kind: StringName, x: float = NAN) -> Node2D:
	var info: Dictionary = LANES.get(lane, LANES[&"front"])
	var limit := LANE_HALF - float(KIND_HALF_WIDTH.get(kind, 18.0))
	var spd: Vector2 = KIND_SPEED.get(kind, Vector2(40, 70))
	var speed := rng.randf_range(spd.x, spd.y) * (1.0 if rng.randf() < 0.5 else -1.0)
	var up := rng.randf_range(GameConfig.RANGE_TARGET_UP_SEC.x, GameConfig.RANGE_TARGET_UP_SEC.y)
	if kind == &"gold":
		up *= 0.6
	var target: Node2D = TARGET_SCRIPT.new()
	target.setup(self, kind, lane, float(info.disc), float(info.body), speed, up, limit)
	var lane_node := back_lane if lane == &"back" else front_lane
	target.position.x = _free_x(lane_node, limit) if is_nan(x) else clampf(x, -limit, limit)
	lane_node.add_child(target)
	return target


## Targets standing in a lane (not the hit bursts that live there too).
func _lane_count(lane_node: Node2D) -> int:
	var n := 0
	for child in lane_node.get_children():
		if child.has_method("register_hit") and int(child.get("state")) != 2:
			n += 1
	return n


## A random x in the lane, as far as possible from the targets already up there.
func _free_x(lane_node: Node2D, limit: float) -> float:
	var best_x := rng.randf_range(-limit, limit)
	var best_gap := -1.0
	for i in 6:
		var x := rng.randf_range(-limit, limit) if i > 0 else best_x
		var gap := INF
		for child in lane_node.get_children():
			if child.has_method("register_hit") and int(child.get("state")) != 2:
				gap = minf(gap, absf((child as Node2D).position.x - x))
		if gap > best_gap:
			best_gap = gap
			best_x = x
		if gap >= 44.0:
			break
	return best_x


## A target was hit (the target calls this).
func on_target_hit(target: Node2D, bull: bool) -> void:
	var kind: StringName = target.kind
	var pts: Vector2i = GameConfig.RANGE_POINTS.get(kind, Vector2i(10, 10))
	var base := pts.y if bull else pts.x
	var gained := base
	var color := Color(1.0, 0.93, 0.7)
	if base > 0:
		hits += 1
		streak += 1
		best_streak = maxi(best_streak, streak)
		gained = base * get_multiplier()
		if bull or kind == &"gold":
			color = Color(1.0, 0.8, 0.25)
	else:
		streak = 0
		color = Color(1.0, 0.45, 0.4)
		Events.progress_made.emit(&"range_oops", 1)
	score = maxi(0, score + gained)
	var texts: Array = HIT_TEXTS.get(kind, ["NICE!", "NICE!"])
	var label: String = texts[1] if bull else texts[0]
	var at: Vector2 = target.get_disc_position()
	Fx.float_text(get_parent(), at + Vector2(0, 56), "%s %+d" % [label, gained], color)
	if bull and base > 0:
		Fx.burst(get_parent(), at, &"stars", Color.WHITE, 0.6)
	Events.sfx_cue.emit(&"target_hit", at)
	_update_board()


## x1, then +1 every RANGE_STREAK_STEP good hits in a row (max RANGE_STREAK_MAX).
func get_multiplier() -> int:
	return mini(GameConfig.RANGE_STREAK_MAX, 1 + maxi(0, streak - 1) / GameConfig.RANGE_STREAK_STEP)


func _update_board() -> void:
	var mult := get_multiplier()
	var secs := ceili(maxf(0.0, time_left))
	board.text = "%d PTS  %s%ds" % [score, ("x%d  " % mult) if mult > 1 else "", secs]
	board.add_theme_color_override("font_color", Color(1.0, 0.45, 0.35) if secs <= 5 else Color(1.0, 0.93, 0.7))


func _on_gun_fired(_weapon_id: StringName, from: Vector2, team: int) -> void:
	if state != State.PLAYING or team != GameConfig.Team.RED:
		return
	var player := get_tree().get_first_node_in_group("player") as Node2D
	if player and player.global_position.distance_to(from) < 8.0:
		shots += 1


## Ends the round now: pays (first round of the day), keeps the record.
func end_round() -> void:
	if state != State.PLAYING and state != State.COUNTDOWN:
		return
	state = State.RESULT
	board.visible = false
	_clear_targets()
	var director := _director()
	if round_kind == &"paid":
		last_coins = GameState.get_range_coins(score)
		if last_coins > 0:
			GameState.add_coins(last_coins)
			Events.coin_burst.emit(global_position + Vector2(0, -60), last_coins)
	if director:
		last_record = director.record_range_score(score)
	else:
		Events.progress_made.emit(&"range_score", score)
		last_record = score > _local_best
		_local_best = maxi(_local_best, score)
	Events.sfx_cue.emit(&"range_end", global_position)
	Events.fun_event_ended.emit(&"target_range", last_record)
	var line := "SCORE %d!" % score
	_show_big(line, Color(1.0, 0.86, 0.3), 2.4)
	var details: Array[String] = []
	if shots >= hits and shots > 0:
		details.append("%d%% hits" % roundi(100.0 * hits / shots))
	if best_streak >= GameConfig.RANGE_STREAK_STEP:
		details.append("streak %d" % best_streak)
	details.append("+%d coins" % last_coins if round_kind == &"paid" else "practice")
	Events.show_message.emit("Target Range: %d points (%s)." % [score, ", ".join(details)])
	if last_record and score > 0:
		Events.callout.emit("NEW RECORD!", &"epic")
		Fx.burst(get_parent(), global_position + Vector2(0, -120), &"confetti", Color.WHITE, 1.4)
	await Fx.node_timer(self, 3.0)
	if state == State.RESULT:
		state = State.IDLE


func is_playing() -> bool:
	return state == State.PLAYING or state == State.COUNTDOWN


func _clear_targets() -> void:
	for target in get_targets():
		target.drop()


func _on_night_started(_day: int) -> void:
	if is_playing():
		end_round()


func get_targets() -> Array:
	var out: Array = []
	for lane in [back_lane, front_lane]:
		for target in lane.get_children():
			# (hit bursts live in the lanes too)
			if target.has_method("register_hit") and not target.is_queued_for_deletion():
				out.append(target)
	return out
