extends Node2D
## v0.7 F1: one pop-up target of the Target Range. It flips up from behind the
## counter (front lane) or the ledge (back lane), slides along its lane, and
## flips down when hit or when its time is up.
##
## Hit shapes live at "feet level" (bullets and arrows travel along the ground
## line, see Bullet): the node sits on that line (lane "body" y), the picture is
## drawn up at the lane's disc height. A small bull body in front of the main
## one catches centred shots. Kinds: &"bullseye", &"blue" (neighbor cut-out),
## &"friend" (red villager: don't shoot!), &"gold" (small, fast, 50 points).

const BULL_SCRIPT := preload("res://scenes/fun/target_range/range_bull.gd")
const TEX_DIR := "res://assets/sprites/fun/hd/target_%s%s.png"
## Stick length (world px): disc / board centre above the stick base.
const STICK := 42.0
## Hit-shape widths per kind (main body, bull).
const WIDTHS := {&"bullseye": Vector2(30, 8), &"blue": Vector2(36, 10), &"friend": Vector2(36, 10), &"gold": Vector2(22, 22)}

enum State { POPPING, UP, DOWN }

var kind: StringName = &"bullseye"
var lane: StringName = &"front"
var speed: float = 50.0
var up_left: float = 2.5
## Half the slide range (the lane's half width minus half this target).
var limit: float = 60.0
var range_node: Node = null
var state: State = State.POPPING
var bull_hit: bool = false

var visual: Node2D
var sprite: Sprite2D
var body: StaticBody2D
var bull: StaticBody2D
var _disc_lift: float = 60.0
static var _tex_cache: Dictionary = {}


## disc_y / body_y: the lane's picture and hit-line heights (relative to the range).
func setup(p_range: Node, p_kind: StringName, p_lane: StringName, disc_y: float, body_y: float, p_speed: float, p_up: float, p_limit: float) -> void:
	range_node = p_range
	kind = p_kind
	lane = p_lane
	speed = p_speed
	up_left = p_up
	limit = p_limit
	position.y = body_y
	_disc_lift = body_y - disc_y


func _ready() -> void:
	add_to_group("range_target")
	visual = Node2D.new()
	visual.position = Vector2(0, -_disc_lift + STICK)
	visual.scale = Vector2(1.0, 0.05)
	add_child(visual)
	sprite = Sprite2D.new()
	BuildingArt.place(sprite, _tex(""))
	visual.add_child(sprite)
	var w: Vector2 = WIDTHS.get(kind, Vector2(30, 8))
	body = _make_body(Vector2(w.x, 6.0), Vector2.ZERO)
	add_child(body)
	bull = BULL_SCRIPT.new()
	bull.target = self
	bull.extra_height = _disc_lift - 21.0
	_add_shape(bull, Vector2(w.y, 4.0), Vector2(0, 0))
	bull.position = Vector2(0, 5.0)
	add_child(bull)
	_set_hittable(false)
	var tween := visual.create_tween()
	tween.tween_property(visual, "scale:y", 1.0, 0.2).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tween.tween_callback(_on_up)
	Events.sfx_cue.emit(&"target_pop", global_position + Vector2(0, -_disc_lift))


func _tex(suffix: String) -> Texture2D:
	var path := TEX_DIR % [kind, suffix]
	if not _tex_cache.has(path):
		_tex_cache[path] = load(path)
	return _tex_cache[path]


func _exit_tree() -> void:
	if get_tree() and get_tree().get_nodes_in_group("range_target").size() <= 1:
		_tex_cache.clear()


func _make_body(size: Vector2, at: Vector2) -> StaticBody2D:
	var b := StaticBody2D.new()
	_add_shape(b, size, at)
	return b


func _add_shape(b: CollisionObject2D, size: Vector2, at: Vector2) -> void:
	b.collision_layer = 0
	b.collision_mask = 0
	var shape := CollisionShape2D.new()
	var rect := RectangleShape2D.new()
	rect.size = size
	shape.shape = rect
	shape.position = at
	b.add_child(shape)


func _set_hittable(on: bool) -> void:
	for b in [body, bull]:
		if b:
			b.collision_layer = 4 if on else 0
	for node in [self, bull]:
		if node:
			if on:
				node.add_to_group(Combat.ANY_TIME_GROUP)
			else:
				node.remove_from_group(Combat.ANY_TIME_GROUP)


func _on_up() -> void:
	if state == State.POPPING:
		state = State.UP
		_set_hittable(true)


## Shows it fully up at once (tests).
func pop_now() -> void:
	visual.scale.y = 1.0
	_on_up()


func is_up() -> bool:
	return state == State.UP


func _process(delta: float) -> void:
	if state == State.DOWN:
		return
	position.x += speed * delta
	if absf(position.x) > limit:
		position.x = clampf(position.x, -limit, limit)
		speed = -speed
	if state == State.UP:
		up_left -= delta
		if up_left <= 0.0:
			drop()


## Combat (main body): a hit.
func take_damage(_amount: int, _attacker: Node = null) -> void:
	register_hit(false)


func get_extra_height() -> float:
	return _disc_lift - 26.0


## bull = the centre was hit.
func register_hit(p_bull: bool) -> void:
	if state != State.UP:
		return
	bull_hit = p_bull
	_set_hittable(false)
	state = State.DOWN
	BuildingArt.place(sprite, _tex("_hit"))
	if is_instance_valid(range_node):
		range_node.call("on_target_hit", self, p_bull)
	_flip_down(0.12)


## Time's up (or the round ended): flips down without scoring.
func drop() -> void:
	if state == State.DOWN:
		return
	state = State.DOWN
	_set_hittable(false)
	_flip_down(0.0)


func _flip_down(delay: float) -> void:
	var tween := visual.create_tween()
	if delay > 0.0:
		tween.tween_property(visual, "rotation", 0.12 if randf() < 0.5 else -0.12, delay)
	tween.tween_property(visual, "scale:y", 0.0, 0.18).set_ease(Tween.EASE_IN)
	tween.tween_callback(queue_free)


## Where the picture's centre is (world).
func get_disc_position() -> Vector2:
	return global_position + Vector2(0, -_disc_lift)
