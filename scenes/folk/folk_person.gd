class_name FolkPerson
extends CharacterBody2D
## v0.12 FOLK: one of the six named folk (FolkCatalog) walking about the village. Built in
## code by FolkPlaces (FolkPerson.make()): its own sheet through CharacterLook, a
## BodyAnimator, an E-to-talk area, a name tag and a "!" when there is something to hear.
## Groups: "folk_person" and the cross-stream "gift_target" (receive_gift(item_id) -> bool).
## Routine: home bench -> morning spot -> afternoon spot by the clock, the festival ground
## on festival days, indoors at night (hidden, nobody can hurt them). They walk with Nav.
## In scripted runs (FolkDirector.is_live() false) they stay on their bench.

const LOOK_SCRIPT := preload("res://scripts/components/character_look.gd")
const BODY_SCRIPT := preload("res://scripts/components/body_animator.gd")
const MARK_COLOR := Color(1.0, 0.86, 0.25)
const ARRIVE := 7.0


class TalkArea extends Area2D:
	func _ready() -> void:
		add_to_group("interactable")

	func get_interact_prompt() -> String:
		var who := get_parent() as FolkPerson
		return tr("[E] Talk to %s") % tr(who.display_name)

	func get_interact_priority() -> float:
		return 2.0  # plants, doors, signs and stations win

	func interact(player: Node) -> void:
		(get_parent() as FolkPerson).talk(player as Node2D)

	func set_highlighted(on: bool) -> void:
		(get_parent() as FolkPerson).set_highlighted(on)


var folk_id: StringName = &""
var display_name: String = ""
var sprite: Sprite2D
var director: FolkDirector
## Where it is heading (tests).
var goal: Vector2 = Vector2.ZERO

var _def: Dictionary = {}
var _talk_area: TalkArea
var _mark: Label
var _tag: Label
var _t: float = 0.0
var _pause: float = 0.0
var _check: float = 0.0
var _indoors: bool = false


static func make(id: StringName) -> FolkPerson:
	var def := FolkCatalog.get_folk(id)
	var folk := FolkPerson.new()
	folk.name = "Folk" + String(id).capitalize()
	folk.folk_id = id
	folk._def = def
	folk.display_name = def.name
	folk.collision_layer = 0
	folk.collision_mask = 0
	folk.motion_mode = CharacterBody2D.MOTION_MODE_FLOATING
	folk.position = def.home

	folk.sprite = Sprite2D.new()
	folk.sprite.name = "Sprite2D"
	folk.sprite.centered = false
	var body := BODY_SCRIPT.new() as BodyAnimator
	body.name = "BodyAnimator"
	body.target = folk.sprite
	body.shadow_size = Vector2(14, 4.5)
	body.bob_height = 3.0
	folk.add_child(body)
	folk.add_child(folk.sprite)
	var look := LOOK_SCRIPT.new() as CharacterLook
	look.name = "CharacterLook"
	look.character = def.sheet
	look.sprite = folk.sprite
	look.display_scale = 0.8
	folk.add_child(look)

	var talk_area := TalkArea.new()
	talk_area.name = "Talk"
	talk_area.collision_layer = 16
	talk_area.collision_mask = 0
	talk_area.monitoring = false
	var reach := CollisionShape2D.new()
	var reach_shape := CircleShape2D.new()
	reach_shape.radius = 28.0
	reach.shape = reach_shape
	reach.position = Vector2(0, -16)
	talk_area.add_child(reach)
	folk.add_child(talk_area)
	folk._talk_area = talk_area

	folk._tag = _world_label(def.name, 22, Color(def.color).lightened(0.35), 8)
	folk._tag.name = "NameTag"
	folk._tag.size = Vector2(280, 30)
	folk._tag.position = Vector2(-70, -74)
	folk._tag.visible = false
	folk.add_child(folk._tag)
	folk._mark = _world_label("!", 64, MARK_COLOR, 14)
	folk._mark.name = "Mark"
	folk._mark.size = Vector2(80, 84)
	folk._mark.position = Vector2(-20, -104)
	folk._mark.visible = false
	folk.add_child(folk._mark)
	return folk


## World text: 2x font at scale 0.5 (crisp under the 2x camera).
static func _world_label(s: String, font_size: int, color: Color, outline: int) -> Label:
	var l := Label.new()
	l.text = s
	l.add_theme_font_override("font", MetaStyle.TITLE_FONT)
	l.add_theme_font_size_override("font_size", font_size)
	l.add_theme_color_override("font_color", color)
	l.add_theme_color_override("font_outline_color", MetaStyle.INK)
	l.add_theme_constant_override("outline_size", outline)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.scale = Vector2(0.5, 0.5)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	l.z_index = 5
	return l


func _ready() -> void:
	add_to_group("folk_person")
	add_to_group("gift_target")
	goal = global_position
	_refresh_presence()


func _director() -> FolkDirector:
	if director == null and is_inside_tree():
		director = get_tree().get_first_node_in_group("folk_director") as FolkDirector
	return director


## Cross-stream contract: hand this person an item from the bag. True if they took it.
func receive_gift(item_id: StringName) -> bool:
	var d := _director()
	return d != null and d.give_gift(folk_id, item_id) != &""


## E: stop, face the player, open the talk menu.
func talk(who: Node2D) -> void:
	var d := _director()
	if d == null or _indoors or not d.can_open_menu():
		return
	_pause = 1.5
	velocity = Vector2.ZERO
	if who and absf(who.global_position.x - global_position.x) > 2.0:
		sprite.flip_h = who.global_position.x < global_position.x
	Fx.pop(sprite, 0.06)
	d.talk_menu.open_person(folk_id)


func set_highlighted(on: bool) -> void:
	_tag.visible = on
	sprite.modulate = Color(1.12, 1.1, 1.02) if on else Color.WHITE


func is_indoors() -> bool:
	return _indoors


## Where the routine wants them right now.
func get_routine_spot() -> Vector2:
	var d := _director()
	if d == null or not d.is_live():
		return _def.home
	if d.is_festival_on():
		return GameConfig.FOLK_FESTIVAL_POS + FolkCatalog.FESTIVAL_SPOTS[FolkCatalog.index_of(folk_id)]
	if not TimeManager.is_day():
		return _def.home
	var progress := TimeManager.get_phase_progress()
	if progress < 0.12:
		return _def.home
	return _def.morning if progress < GameConfig.FOLK_AFTERNOON_AT else _def.afternoon


## Night and the tutorial's first day: indoors (hidden, no talking). Dawn: back on the bench.
func _refresh_presence() -> void:
	var d := _director()
	var hide_now := not TimeManager.is_day() or (d != null and d.tutorial_active())
	if hide_now == _indoors and visible != hide_now:
		return
	if _indoors and not hide_now:
		global_position = _def.home
		goal = _def.home
	_indoors = hide_now
	visible = not hide_now
	_talk_area.collision_layer = 0 if hide_now else 16
	if hide_now:
		velocity = Vector2.ZERO


func _process(delta: float) -> void:
	_t += delta
	_check -= delta
	if _check <= 0.0:
		_check = 0.4
		_refresh_presence()
		var d := _director()
		_mark.visible = visible and d != null and (d.pending_chapter_for(folk_id) > 0 or d.can_deliver_request(folk_id))
	if _mark.visible:
		_mark.position.y = -104.0 - absf(sin(_t * 4.0)) * 5.0


func _physics_process(delta: float) -> void:
	if _indoors:
		return
	if _pause > 0.0:
		_pause -= delta
		velocity = Vector2.ZERO
		return
	goal = get_routine_spot()
	var to_goal := goal - global_position
	if to_goal.length() <= ARRIVE:
		velocity = Vector2.ZERO
		return
	var point: Vector2 = Nav.next_point_for(self, goal)
	var step := point - global_position
	if step.length() < 1.0:
		step = to_goal
	velocity = step.normalized() * GameConfig.FOLK_WALK_SPEED
	if absf(velocity.x) > 4.0:
		sprite.flip_h = velocity.x < 0.0
	global_position += velocity * delta
