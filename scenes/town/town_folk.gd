class_name TownFolk
extends CharacterBody2D
## v0.10 TOWN: a townsperson strolling along the street. Looks: a red villager sheet with
## the cap in another colour (town_cap.gdshader), driven by CharacterLook + BodyAnimator
## like every other mushroom. Walks to random spots of the street, stands about, and
## chats when you press E (a line of small talk, a tip, or a rumour about tomorrow's
## flower price: the rumour is always true). Built in code: TownFolk.make().

const CAP_SHADER := preload("res://scenes/town/town_cap.gdshader")
const LOOK_SCRIPT := preload("res://scripts/components/character_look.gd")
const BODY_SCRIPT := preload("res://scripts/components/body_animator.gd")
## [name, villager sheet, cap hue shift, cap brightness].
const PEOPLE := [
	["Pip", &"villager_red_1", 0.30, 0.95],
	["Dotty", &"villager_red_3", 0.78, 1.1],
	["Bram", &"villager_red_5", 0.12, 1.15],
	["Moss", &"villager_red_2", 0.52, 1.0],
	["Nettle", &"villager_red_4", 0.66, 1.05],
	["Old Cap", &"villager_red_6", 0.42, 0.9],
]
const SMALL_TALK := [
	"Lovely day for a stroll, isn't it?",
	"They say the blue one cheats at cards.",
	"The tinkerer can fix anything. Even your Town Hall!",
	"Take a job from the quest board. The pay is good!",
	"The fortune teller reads the moon. Spooky stuff.",
	"Mind the bell: the gate closes at dusk.",
	"Check the market board before you sell your flowers.",
]
const RUMOUR_UP := "I hear flowers will fetch more tomorrow."
const RUMOUR_DOWN := "They say flower prices will drop tomorrow."
const RUMOUR_SAME := "The market looks steady for tomorrow."
## The street strip they keep to (inside the walk rect, clear of the stalls).
const TOP_MARGIN := 34.0
const SIDE_MARGIN := 60.0
const TALK_SEC := 2.6


## The E-to-talk area (an interactable needs to be an Area2D).
class TalkArea extends Area2D:
	func _ready() -> void:
		add_to_group("interactable")

	func get_interact_prompt() -> String:
		return "[E] Chat"

	func get_interact_priority() -> float:
		return 2.0  # boards, stalls and the way home win

	func interact(player: Node) -> void:
		(get_parent() as TownFolk).chat(player as Node2D)


var display_name: String = ""
var sprite: Sprite2D
## The last thing said (tests).
var last_line: String = ""
var chats: int = 0

var _street: Rect2
var _target: Vector2
var _pause: float = 0.0
var _stuck: float = 0.0
var _rng := RandomNumberGenerator.new()
var _line_index: int = 0


## `walk` = the street's walk rect in world coordinates, `origin` = the room's top-left.
static func make(index: int, walk: Rect2, origin: Vector2) -> TownFolk:
	var who: Array = PEOPLE[index % PEOPLE.size()]
	var folk := TownFolk.new()
	folk.name = "Folk" + String(who[0]).replace(" ", "")
	folk.display_name = String(who[0])
	folk.collision_layer = 0
	folk.collision_mask = 8
	folk.motion_mode = CharacterBody2D.MOTION_MODE_FLOATING
	folk._street = Rect2(walk.position + Vector2(SIDE_MARGIN, TOP_MARGIN), walk.size - Vector2(SIDE_MARGIN * 2.0, TOP_MARGIN + 8.0))
	folk._rng.seed = 9173 + index * 7717
	folk._line_index = index * 3

	folk.sprite = Sprite2D.new()
	folk.sprite.name = "Sprite2D"
	folk.sprite.centered = false
	var mat := ShaderMaterial.new()
	mat.shader = CAP_SHADER
	mat.set_shader_parameter(&"hue_shift", float(who[2]))
	mat.set_shader_parameter(&"value_gain", float(who[3]))
	folk.sprite.material = mat
	var body := BODY_SCRIPT.new() as BodyAnimator
	body.name = "BodyAnimator"
	body.target = folk.sprite
	body.shadow_size = Vector2(13, 4)
	body.bob_height = 3.0
	folk.add_child(body)
	folk.add_child(folk.sprite)
	var look := LOOK_SCRIPT.new() as CharacterLook
	look.name = "CharacterLook"
	look.character = who[1]
	look.sprite = folk.sprite
	look.display_scale = 0.7
	folk.add_child(look)

	var feet := CollisionShape2D.new()
	var circle := CircleShape2D.new()
	circle.radius = 7.0
	feet.shape = circle
	feet.position = Vector2(0, -5)
	folk.add_child(feet)

	var talk := TalkArea.new()
	talk.name = "Talk"
	talk.collision_layer = 16
	talk.collision_mask = 0
	talk.monitoring = false
	var reach := CollisionShape2D.new()
	var reach_shape := CircleShape2D.new()
	reach_shape.radius = 26.0
	reach.shape = reach_shape
	reach.position = Vector2(0, -16)
	talk.add_child(reach)
	folk.add_child(talk)

	folk.position = folk._random_spot() - origin
	return folk


func _ready() -> void:
	add_to_group("town_folk")
	_target = global_position
	_pause = _rng.randf_range(0.2, 2.5)


func _random_spot() -> Vector2:
	return _street.position + Vector2(_rng.randf() * _street.size.x, _rng.randf() * _street.size.y)


func _physics_process(delta: float) -> void:
	if _pause > 0.0:
		_pause -= delta
		velocity = Vector2.ZERO
		if _pause <= 0.0:
			_target = _random_spot()
			_stuck = 0.0
		return
	var to_target := _target - global_position
	if to_target.length() < 6.0 or _stuck > 0.7:
		velocity = Vector2.ZERO
		_pause = _rng.randf_range(GameConfig.TOWN_FOLK_PAUSE_SEC.x, GameConfig.TOWN_FOLK_PAUSE_SEC.y)
		return
	velocity = to_target.normalized() * GameConfig.TOWN_FOLK_SPEED
	if absf(to_target.x) > 2.0:
		sprite.flip_h = to_target.x < 0.0
	var before := global_position
	move_and_slide()
	if global_position.distance_to(before) < GameConfig.TOWN_FOLK_SPEED * delta * 0.4:
		_stuck += delta
	global_position = global_position.clamp(_street.position, _street.end)


## Stops, turns to `who` and says something.
func chat(who: Node2D) -> void:
	_pause = maxf(_pause, TALK_SEC)
	velocity = Vector2.ZERO
	if who and absf(who.global_position.x - global_position.x) > 2.0:
		sprite.flip_h = who.global_position.x < global_position.x
	last_line = _next_line()
	chats += 1
	Fx.pop(sprite, 0.06)
	Events.sfx_cue.emit(&"town_chatter", global_position)
	Events.show_message.emit("%s: \"%s\"" % [tr(display_name), tr(last_line)])


## Every third line is the rumour about tomorrow's market (when the market is on).
func _next_line() -> String:
	_line_index += 1
	if _line_index % 3 == 0 and GameState.is_market_active():
		var today := GameState.get_flower_price()
		var tomorrow := GameState.get_flower_price_on(GameState.day_number + 1)
		if tomorrow > today:
			return RUMOUR_UP
		return RUMOUR_DOWN if tomorrow < today else RUMOUR_SAME
	return SMALL_TALK[_line_index % SMALL_TALK.size()]
