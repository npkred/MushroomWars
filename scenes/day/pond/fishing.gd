extends Area2D
## The fishing spot on the pond's dock (v0.10 DAY). An interactable (layer 16) like a tree.
##
## By day, stand on the dock (GameConfig.FISH_REACH) and press or hold E:
##   CAST   the bobber flies out (FISH_CAST_SEC)
##   WAIT   it floats until a fish bites (GameState.get_fish_bite_wait: perks, the rod)
##   BITE   the timing bar is up (FishingMeter, canvas layer 3): a marker sweeps the bar;
##          a fresh press of E strikes. Inside the zone = caught, inside its gold middle =
##          a BIG one, outside or too late (FISH_METER_SEC) = it got away
##   REEL   a short beat, then you can cast again (hold E to keep fishing)
## What bites is rolled at the bite from GameConfig.FISH_KINDS (weights). A catch pays on
## the spot: GameState.get_fish_coins(), float text, coin burst, Events.fish_caught,
## Medals ("fish_caught", "big_fish", + "boots_caught", "treasures_caught", "fish_kinds")
## and Events.progress_made(&"fish", 1) for every real fish.
## Walking away (FISH_LEASH), getting knocked out or nightfall brings the line in.
## Nothing here is saved except the catch log in GameState.get_extra(&"day")["fish_log"].
## Inert while the tutorial runs. Player 1 only (the co-op buddy can't fish).

enum Phase { IDLE, CAST, WAIT, BITE, REEL }

const METER := preload("res://scenes/day/pond/fishing_meter.gd")
## Where the bobber floats, from this node (left of the dock end, in open water).
const BOBBER_POS := Vector2(-58, -30)
const RARITY_COLORS := {
	&"common": Color(0.85, 0.95, 1.0), &"rare": Color(0.4, 0.75, 1.0), &"epic": Color(0.82, 0.5, 1.0),
	&"legendary": Color(1.0, 0.8, 0.25), &"junk": Color(0.75, 0.7, 0.62), &"treasure": Color(1.0, 0.85, 0.3),
}
const PHASE_NAMES := {Phase.IDLE: &"idle", Phase.CAST: &"cast", Phase.WAIT: &"wait", Phase.BITE: &"bite"}

## Tests pin the randomness: what bites, seconds until the bite, where the zone starts (0..1).
var kind_override: StringName = &""
var wait_override: float = -1.0
var zone_start_override: float = -1.0

var phase: Phase = Phase.IDLE
## What is on the line (a GameConfig.FISH_KINDS key) while the bar is up.
var kind: StringName = &""
## The timing bar, all as parts of the bar (0..1): the marker, where the zone starts, its width.
var marker: float = 0.0
var zone_start: float = 0.0
var zone_width: float = 0.3
var rng := RandomNumberGenerator.new()

var _t: float = 0.0
var _wait: float = 0.0
var _dir: float = 1.0
var _player: Node2D
var _cast_from := Vector2.ZERO
var _last_note_msec: int = -100000
var _meter: Control

@onready var bobber: Sprite2D = $Bobber
@onready var line: Line2D = $Line
@onready var rod: Line2D = $Rod


func _ready() -> void:
	add_to_group("fishing_spot")
	rng.randomize()
	var layer := CanvasLayer.new()
	layer.name = "FishingHud"
	layer.layer = 3
	add_child(layer)
	_meter = METER.new()
	_meter.name = "Meter"
	_meter.fishing = self
	layer.add_child(_meter)
	_show_tackle(false)


# --- Interactable ------------------------------------------------------------------

func get_interact_prompt() -> String:
	var player := get_tree().get_first_node_in_group("player") as Node2D
	if _tutorial_active() or player == null or not _in_reach(player):
		return ""
	match phase:
		Phase.IDLE:
			return "[E] Cast your line" if TimeManager.is_day() else "The fish don't bite at night"
		Phase.CAST, Phase.WAIT:
			return "Wait for a bite..."
		Phase.BITE:
			return "[E] Strike!"
	return ""


## While a line is out the spot stays your target, whatever else is near.
func get_interact_priority() -> int:
	return 0 if phase == Phase.IDLE else -5


## Holding E casts again after a catch; the strike needs a fresh press.
func can_repeat_interact() -> bool:
	return phase == Phase.IDLE and TimeManager.is_day()


func interact(player: Node) -> void:
	if not (player is Node2D) or _tutorial_active() or not _in_reach(player as Node2D):
		return
	match phase:
		Phase.IDLE:
			if TimeManager.is_day():
				cast(player as Node2D)
			else:
				_note(player as Node2D, tr("The fish don't bite at night"))
		Phase.BITE:
			strike()


func is_fishing() -> bool:
	return phase != Phase.IDLE


func get_rarity_color() -> Color:
	var info: Dictionary = GameConfig.FISH_KINDS.get(kind, {})
	return RARITY_COLORS.get(info.get("rarity", &"common"), Color.WHITE)


## 1 = the bar just came up, 0 = the fish is gone.
func get_time_left_ratio() -> float:
	return clampf(1.0 - _t / GameConfig.FISH_METER_SEC, 0.0, 1.0) if phase == Phase.BITE else 0.0


# --- The mini-game ------------------------------------------------------------------

## Throws the line out (day only; `player` must stand on the dock).
func cast(player: Node2D) -> void:
	if phase != Phase.IDLE or not TimeManager.is_day():
		return
	_player = player
	_cast_from = player.global_position
	_set_phase(Phase.CAST)
	if player.has_method("play_action"):
		player.play_action(&"swing", to_global(BOBBER_POS), GameConfig.FISH_CAST_SEC)
	_show_tackle(true)


## E on the timing bar: caught, BIG, or gone.
func strike() -> void:
	if phase != Phase.BITE:
		return
	var rel := (marker - zone_start) / maxf(zone_width, 0.001)
	if rel < 0.0 or rel > 1.0:
		_miss(tr("Missed! It got away"))
	else:
		_catch(absf(rel - 0.5) <= GameConfig.FISH_GOLD_PART * 0.5)


## Brings the line in without a catch.
func cancel() -> void:
	if phase == Phase.IDLE:
		return
	_show_tackle(false)
	_set_phase(Phase.IDLE)


## What bites next (weights in GameConfig.FISH_KINDS).
func roll_kind() -> StringName:
	if kind_override != &"":
		return kind_override
	var total := 0
	for k in GameConfig.FISH_KINDS:
		total += int(GameConfig.FISH_KINDS[k].weight)
	var roll := rng.randi_range(1, maxi(1, total))
	for k in GameConfig.FISH_KINDS:
		roll -= int(GameConfig.FISH_KINDS[k].weight)
		if roll <= 0:
			return k
	return &"minnow"


func _process(delta: float) -> void:
	if phase == Phase.IDLE:
		return
	if not _can_go_on():
		cancel()
		return
	_t += delta
	match phase:
		Phase.CAST:
			var k := clampf(_t / GameConfig.FISH_CAST_SEC, 0.0, 1.0)
			var from := to_local(_hand()) + Vector2(0, -20)
			bobber.position = from.lerp(BOBBER_POS, k) + Vector2(0, -46.0 * sin(k * PI))
			if k >= 1.0:
				_wait = wait_override if wait_override >= 0.0 else GameState.get_fish_bite_wait(rng.randf())
				_set_phase(Phase.WAIT)
				Events.sfx_cue.emit(&"fish_plop", bobber.global_position)
				Fx.burst(get_parent(), bobber.global_position, &"water", Color.WHITE, 0.6)
		Phase.WAIT:
			bobber.position = BOBBER_POS + Vector2(0, sin(_t * 3.2) * 1.2)
			if _t >= _wait:
				_bite()
		Phase.BITE:
			marker += _dir * GameState.get_fish_meter_speed(kind) * delta
			if marker >= 1.0:
				marker = 2.0 - marker
				_dir = -1.0
			elif marker <= 0.0:
				marker = -marker
				_dir = 1.0
			bobber.position = BOBBER_POS + Vector2(sin(_t * 31.0) * 1.5, 4.0 + sin(_t * 23.0) * 1.5)
			if _t >= GameConfig.FISH_METER_SEC:
				_miss(tr("Too slow! It got away"))
		Phase.REEL:
			if _t >= GameConfig.FISH_REEL_SEC:
				_set_phase(Phase.IDLE)
	_update_line()


func _bite() -> void:
	kind = roll_kind()
	zone_width = GameState.get_fish_zone(kind)
	var lo := GameConfig.FISH_ZONE_RANGE.x
	var hi := maxf(lo, GameConfig.FISH_ZONE_RANGE.y - zone_width)
	zone_start = clampf(zone_start_override, 0.0, 1.0 - zone_width) if zone_start_override >= 0.0 else rng.randf_range(lo, hi)
	marker = 0.0
	_dir = 1.0
	_set_phase(Phase.BITE)
	Events.sfx_cue.emit(&"fish_bite", bobber.global_position)
	Fx.burst(get_parent(), bobber.global_position, &"water")
	Fx.float_text(get_parent(), bobber.global_position + Vector2(0, -14), "!", Color(1, 0.9, 0.3))


func _catch(big: bool) -> void:
	var info: Dictionary = GameConfig.FISH_KINDS.get(kind, {})
	var rarity: StringName = info.get("rarity", &"common")
	var is_fish: bool = not (rarity in GameConfig.FISH_NOT_FISH)
	big = big and is_fish  # only fish come in BIG
	var coins := GameState.get_fish_coins(kind, big)
	var at := _player.global_position
	var world := _player.get_parent()
	GameState.add_coins(coins)
	Events.coin_burst.emit(at + Vector2(0, -20), coins)
	var text := (tr("BIG %s! +%d coins") if big else tr("%s! +%d coins")) % [tr(String(info.get("name", kind))), coins]
	Fx.float_text(world, at + Vector2(0, -46), text, RARITY_COLORS.get(rarity, Color.WHITE))
	Fx.burst(world, bobber.global_position, &"water")
	var shiny: bool = big or rarity in [&"legendary", &"treasure"]
	Fx.burst(world, at + Vector2(0, -20), &"golden" if shiny else &"coins")
	if shiny:
		Fx.shake(0.2)
	var cue: StringName = &"fish_big" if big else &"fish_catch"
	if rarity == &"junk":
		cue = &"fish_junk"
	elif rarity == &"treasure":
		cue = &"fish_treasure"
	Events.sfx_cue.emit(cue, at)
	# Lifetime counters (medals), the daily goal, this game's catch log.
	if is_fish:
		Medals.bump("fish_caught")
		if big:
			Medals.bump("big_fish")
		Events.progress_made.emit(&"fish", 1)
	elif rarity == &"junk":
		Medals.bump("boots_caught")
	else:
		Medals.bump("treasures_caught")
	var day_extra := GameState.get_extra(&"day")
	var fish_log: Dictionary = day_extra.get("fish_log", {}) if day_extra.get("fish_log") is Dictionary else {}
	fish_log[String(kind)] = int(fish_log.get(String(kind), 0)) + 1
	day_extra["fish_log"] = fish_log
	var kinds := 0
	for k in GameConfig.FISH_KINDS:
		if fish_log.has(String(k)) and not (GameConfig.FISH_KINDS[k].rarity in GameConfig.FISH_NOT_FISH):
			kinds += 1
	Medals.record_best("fish_kinds", kinds)
	if not Arcade.paused:
		Arcade.add_score(coins * GameConfig.FISH_SCORE_PER_COIN, at + Vector2(0, -40), &"fish")
		Arcade.add_xp(maxi(GameConfig.FISH_XP_MIN, coins / GameConfig.FISH_COINS_PER_XP))
		Arcade.add_heat(GameConfig.MULT_PER_FARM * 2.0)
	Events.fish_caught.emit(kind, coins, big, at)
	_show_tackle(false)
	_set_phase(Phase.REEL, &"catch")


func _miss(text: String) -> void:
	if is_instance_valid(_player):
		Fx.float_text(_player.get_parent(), _player.global_position + Vector2(0, -46), text, Color(0.85, 0.9, 1.0))
	Fx.burst(get_parent(), bobber.global_position, &"water", Color.WHITE, 0.6)
	Events.sfx_cue.emit(&"fish_miss", bobber.global_position)
	_show_tackle(false)
	_set_phase(Phase.REEL, &"miss")


func _set_phase(next: Phase, report: StringName = &"") -> void:
	phase = next
	_t = 0.0
	_meter.visible = next == Phase.BITE
	Events.fishing_changed.emit(report if report != &"" else PHASE_NAMES.get(next, &"idle"))


func _show_tackle(on: bool) -> void:
	bobber.visible = on
	line.visible = on
	rod.visible = on
	if not on:
		line.clear_points()
		rod.clear_points()


## The fishing line hangs from the rod tip to the bobber.
func _update_line() -> void:
	if not line.visible or not is_instance_valid(_player):
		return
	var hand := to_local(_hand())
	var side := -1.0 if BOBBER_POS.x < hand.x else 1.0
	var tip := hand + Vector2(side * 20.0, -30.0)
	rod.points = PackedVector2Array([hand, tip])
	var end := bobber.position + Vector2(0, -9)
	var pts := PackedVector2Array()
	for i in 9:
		var k := i / 8.0
		pts.append(tip.lerp(end, k) + Vector2(0, 10.0 * sin(k * PI)))
	line.points = pts


func _hand() -> Vector2:
	return _player.global_position + Vector2(0, -22) if is_instance_valid(_player) else global_position


func _in_reach(player: Node2D) -> bool:
	return player.global_position.distance_to(global_position) <= GameConfig.FISH_REACH


func _can_go_on() -> bool:
	if not is_instance_valid(_player) or not TimeManager.is_day() or _tutorial_active():
		return false
	if _player.has_method("is_knocked_out") and _player.is_knocked_out():
		return false
	return _player.global_position.distance_to(_cast_from) <= GameConfig.FISH_LEASH


func _tutorial_active() -> bool:
	var tutorial := get_tree().get_first_node_in_group("tutorial")
	return tutorial != null and tutorial.has_method("is_active") and tutorial.is_active()


func _note(player: Node2D, text: String) -> void:
	var now := Time.get_ticks_msec()
	if now - _last_note_msec < 1500:
		return
	_last_note_msec = now
	Fx.float_text(player.get_parent(), player.global_position + Vector2(0, -46), text, Color(0.8, 0.86, 1.0))
