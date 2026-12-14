extends CharacterBody2D
## v0.7 F1: the LOOT GOBLIN. A golden thief mushroom with a bandit mask and a
## sack of YOUR coins. He sneaks around near you, runs (zig-zag) when you come
## close, dodges sideways when you attack nearby, and coughs up coins on every
## hit. Catch him (KO, kind &"goblin") for the jackpot; after GOBLIN_STAY_SEC
## (or at dusk) he laughs at you and vanishes.
## By day he is an any-time target (Combat.ANY_TIME_GROUP): every weapon works.
## Not in the "enemy" group (raids, waves and night logic ignore him).

## Tests: >= 0 replaces GOBLIN_DODGE_CHANCE.
var dodge_chance_override: float = -1.0
## Seconds before he escapes.
var time_left: float = GameConfig.GOBLIN_STAY_SEC
var director: Node = null
## KO launch (read by the Mayhem ragdoll).
var ko_direction: Vector2 = Vector2.RIGHT
var ko_power: float = GameConfig.KNOCKBACK

@onready var sprite: Sprite2D = $Sprite2D
@onready var look: CharacterLook = $CharacterLook
@onready var health: Node = $HealthComponent
@onready var health_bar: ProgressBar = $HealthBar

var _day: int = 1
var _knocked_out: bool = false
var _escaping: bool = false
var _t: float = 0.0
var _wander_target: Vector2 = Vector2.INF
var _wander_wait: float = 0.0
var _dodge_left: float = 0.0
var _dodge_dir: Vector2 = Vector2.ZERO
var _dodge_cooldown: float = 0.0
var _panic: float = 0.0
var _knock: Vector2 = Vector2.ZERO
var _sparkle: float = 0.0
var _after: float = 0.0
var _taunt: float = 4.0

const TAUNTS: Array[String] = ["HEHEHE", "CATCH ME!", "TOO SLOW!", "MY COINS!", "NYAH NYAH", "MINE NOW!"]


func _ready() -> void:
	add_to_group(Combat.ANY_TIME_GROUP)
	add_to_group("loot_goblin")
	_day = GameState.day_number
	health.setup(GameState.get_goblin_hp(_day))
	health.health_changed.connect(_on_health_changed)
	_on_health_changed(health.current_health, health.max_health)
	Events.gun_fired.connect(_on_gun_fired)


## Called by FunDirector right after it is placed: poof + announce.
func arrive() -> void:
	var parent := get_parent()
	Fx.burst(parent, global_position + Vector2(0, -20), &"poof", Color(1.0, 0.9, 0.5), 1.4)
	Fx.burst(parent, global_position + Vector2(0, -30), &"golden", Color.WHITE, 1.2)
	look.force_pose(CharacterLook.Pose.WINDUP, 0.9)
	Events.sfx_cue.emit(&"goblin_laugh", global_position)
	Events.fun_event_started.emit(&"loot_goblin", global_position)
	Events.callout.emit("LOOT GOBLIN!", &"epic")
	Events.show_message.emit("A loot goblin stole a sack of coins! Hit him to make him pay - before he escapes!")


func is_knocked_out() -> bool:
	return _knocked_out


func is_escaping() -> bool:
	return _escaping


func get_extra_height() -> float:
	return 0.0


func _physics_process(delta: float) -> void:
	if _knocked_out or _escaping:
		velocity = Vector2.ZERO
		return
	_t += delta
	time_left -= delta
	_dodge_cooldown -= delta
	_panic = maxf(0.0, _panic - delta)
	if time_left <= 0.0:
		escape()
		return
	var player := get_tree().get_first_node_in_group("player") as Node2D
	var want := Vector2.ZERO
	var speed := GameConfig.GOBLIN_SNEAK_SPEED
	if _dodge_left > 0.0:
		_dodge_left -= delta
		want = _dodge_dir
		speed = GameConfig.GOBLIN_DODGE_SPEED
		_after -= delta
		if _after <= 0.0:
			_after = 0.05
			Fx.afterimage(sprite, Color(1.0, 0.85, 0.3, 0.55))
	elif player and (player.global_position.distance_to(global_position) < GameConfig.GOBLIN_SCARE_DISTANCE or _panic > 0.0):
		# Run! Away from you, zig-zagging, and away from the walk-area edges.
		var away := (global_position - player.global_position).normalized()
		var side := away.orthogonal() * sin(_t * 5.5) * 0.85
		want = (away + side + _edge_push() * 1.6).normalized()
		speed = GameConfig.GOBLIN_FLEE_SPEED * (1.15 if _panic > 0.0 else 1.0)
		if player.global_position.distance_to(global_position) < 70.0 and _dodge_cooldown <= 0.0:
			_try_dodge(player.global_position)
	else:
		want = _wander(delta, player)
	velocity = want * speed + _knock
	_knock = _knock.move_toward(Vector2.ZERO, 1400.0 * delta)
	move_and_slide()
	_clamp_to_walk_area()
	if absf(velocity.x) > 5.0:
		sprite.flip_h = velocity.x < 0.0
	_sparkle -= delta
	if _sparkle <= 0.0:
		_sparkle = 0.22
		Fx.burst(get_parent(), global_position + Vector2(randf_range(-10.0, 10.0), -18.0), &"sparkle", Color(1.0, 0.85, 0.35), 0.25)
	_taunt -= delta
	if _taunt <= 0.0:
		_taunt = randf_range(4.5, 7.0)
		Fx.float_text(get_parent(), global_position + Vector2(0, 10), TAUNTS.pick_random(), Color(1.0, 0.86, 0.35))
		Events.sfx_cue.emit(&"goblin_laugh", global_position)


## Sneaking: little hops between spots around the player (he wants to be seen).
func _wander(delta: float, player: Node2D) -> Vector2:
	_wander_wait -= delta
	if _wander_target == Vector2.INF or global_position.distance_to(_wander_target) < 12.0:
		if _wander_wait > 0.0:
			return Vector2.ZERO
		_wander_wait = randf_range(0.4, 1.1)
		var center := player.global_position if player else global_position
		var dir := Vector2.RIGHT.rotated(randf() * TAU)
		_wander_target = center + dir * Vector2(randf_range(320.0, 430.0), randf_range(120.0, 180.0))
		var area := GameConfig.WALK_AREA.grow(-30.0)
		_wander_target = Vector2(clampf(_wander_target.x, area.position.x, area.end.x), clampf(_wander_target.y, area.position.y, area.end.y))
	return (_wander_target - global_position).normalized()


func _edge_push() -> Vector2:
	var area := GameConfig.WALK_AREA
	var p := global_position
	var push := Vector2.ZERO
	var margin := 90.0
	push.x += clampf((area.position.x + margin - p.x) / margin, 0.0, 1.0)
	push.x -= clampf((p.x - (area.end.x - margin)) / margin, 0.0, 1.0)
	push.y += clampf((area.position.y + margin * 0.6 - p.y) / (margin * 0.6), 0.0, 1.0)
	push.y -= clampf((p.y - (area.end.y - margin * 0.6)) / (margin * 0.6), 0.0, 1.0)
	return push


func _clamp_to_walk_area() -> void:
	var area := GameConfig.WALK_AREA
	global_position = Vector2(clampf(global_position.x, area.position.x, area.end.x), clampf(global_position.y, area.position.y, area.end.y))


## You fired nearby: maybe sidestep.
func _on_gun_fired(_weapon_id: StringName, from: Vector2, team: int) -> void:
	if team != GameConfig.Team.RED or _knocked_out or _escaping or _dodge_cooldown > 0.0:
		return
	if from.distance_to(global_position) < 520.0:
		_try_dodge(from)


func _try_dodge(from: Vector2) -> void:
	var chance := dodge_chance_override if dodge_chance_override >= 0.0 else GameConfig.GOBLIN_DODGE_CHANCE
	_dodge_cooldown = GameConfig.GOBLIN_DODGE_COOLDOWN * 0.5
	if randf() >= chance:
		return
	_dodge_cooldown = GameConfig.GOBLIN_DODGE_COOLDOWN
	var away := (global_position - from).normalized()
	_dodge_dir = away.orthogonal() * (1.0 if randf() < 0.5 else -1.0)
	_dodge_dir = (_dodge_dir + _edge_push()).normalized()
	_dodge_left = GameConfig.GOBLIN_DODGE_SEC
	Fx.float_text(get_parent(), global_position + Vector2(0, 16), "WHOOSH", Color(1.0, 0.95, 0.7))


# --- Getting hit ----------------------------------------------------------------------

func note_hit(push: Vector2, power: float) -> void:
	ko_direction = push
	ko_power = power


func apply_knockback(force: Vector2) -> void:
	_knock = force * 0.6


## Every hit pays: coins fly out of his sack.
func take_damage(amount: int, attacker: Node = null) -> void:
	if _knocked_out or _escaping:
		return
	if attacker == null or attacker.is_in_group("player"):
		Arcade.credit(self)
	var coins := GameState.get_goblin_hit_coins(_day)
	GameState.add_coins(coins)
	var at := global_position + Vector2(0, -30)
	Events.coin_burst.emit(at, coins)
	Events.sfx_cue.emit(&"goblin_coin", global_position)
	Fx.float_text(get_parent(), global_position + Vector2(18, 8), "+%d" % coins, Color(1.0, 0.86, 0.3))
	Fx.hit_flash(sprite)
	_panic = 1.2
	health.take_damage(amount)
	if health.is_dead():
		_knock_out()


func _on_health_changed(current: int, maximum: int) -> void:
	if health_bar:
		health_bar.value = float(current) / maxf(1.0, float(maximum))


func _knock_out() -> void:
	if _knocked_out:
		return
	_knocked_out = true
	var pos := global_position
	var parent := get_parent()
	var jackpot := GameState.get_goblin_jackpot(_day)
	GameState.add_coins(jackpot)
	Events.coin_burst.emit(pos + Vector2(0, -30), jackpot)
	Events.sfx_cue.emit(&"goblin_coin", pos)
	Fx.burst(parent, pos + Vector2(0, -30), &"golden", Color.WHITE, 2.0)
	Fx.burst(parent, pos + Vector2(0, -30), &"coins", Color.WHITE, 1.6)
	Fx.float_text(parent, pos + Vector2(0, -12), tr("JACKPOT +%d") % jackpot, Color(1.0, 0.86, 0.3))
	Events.callout.emit("GOBLIN GOT!", &"epic")
	health_bar.visible = false
	# Mayhem launches a ragdoll copy of the sprite: emit while still visible.
	Events.enemy_knocked_out.emit(self, pos, &"goblin")
	Events.progress_made.emit(&"goblin", 1)
	Events.fun_event_ended.emit(&"loot_goblin", true)
	_leave(0.05)


## Time's up (or dusk): a laugh, a poof, gone.
func escape() -> void:
	if _knocked_out or _escaping:
		return
	_escaping = true
	velocity = Vector2.ZERO
	remove_from_group(Combat.ANY_TIME_GROUP)
	collision_layer = 0
	look.force_pose(CharacterLook.Pose.WINDUP, 2.0)
	Events.sfx_cue.emit(&"goblin_laugh", global_position)
	Fx.float_text(get_parent(), global_position + Vector2(0, 4), "SO LONG!", Color(1.0, 0.86, 0.35))
	Events.callout.emit(["SO LONG!", "TOO SLOW!", "BYE-BYE!"].pick_random(), &"troll")
	await Fx.node_timer(self, 1.0)
	if not is_inside_tree():
		return
	Fx.burst(get_parent(), global_position + Vector2(0, -20), &"poof", Color(1.0, 0.9, 0.5), 1.6)
	Fx.burst(get_parent(), global_position + Vector2(0, -30), &"sparkle", Color(1.0, 0.85, 0.35), 1.2)
	Events.fun_event_ended.emit(&"loot_goblin", false)
	_leave(0.0)


func _leave(wait: float) -> void:
	remove_from_group(Combat.ANY_TIME_GROUP)
	remove_from_group("loot_goblin")
	collision_layer = 0
	if wait > 0.0:
		await Fx.node_timer(self, wait)
	visible = false
	set_physics_process(false)
	queue_free()
