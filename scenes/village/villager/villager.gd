class_name Villager
extends CharacterBody2D
## v0.7 (V1): a mushroom who lives in a village. Spawned (not saved) by its
## village (RedVillage / BlueCamp), which also gives it its name, look, home and
## the places it likes to walk to. Same look per home slot every time, so a
## loaded game has the same villagers.
##
## Day: wanders between the village's spots, idles, chats in pairs (speech
## bubbles, see VillageLines), cheers when the village grows. Night: walks home
## and sleeps, unless the Armory armed it: then it is MILITIA, stands at a post
## near the Town Hall and shoots raiders (VillageGun, RED bullets). Militia are
## in the `red_helper` group at night (raiders and bullets can hurt them) and
## are knocked out until dawn when beaten.
##
## Movement is the cheap steering the helpers use. Civilians collide only with
## buildings (mask 8) and are on no layer, so nobody bumps into them.

enum State { WANDER, IDLE, CHAT, CHEER, HOME, SLEEP, MILITIA, KO }

const BUBBLE_FONT := preload("res://assets/fonts/Fredoka-SemiBold.woff2")
const DETOUR_SEC := 0.6
## Bubble text size (drawn at 2x and scaled 0.5, like all world text).
const BUBBLE_FONT_SIZE := 22
const BUBBLE_MAX_WIDTH := 300.0

@onready var sprite: Sprite2D = $Sprite2D
@onready var look: CharacterLook = $CharacterLook
@onready var tool_pivot: Node2D = $ToolPivot
@onready var gun_sprite: Sprite2D = $ToolPivot/GunSprite
@onready var health: HealthComponent = $HealthComponent
@onready var feet: CollisionShape2D = $CollisionShape2D

var team: int = GameConfig.Team.RED
var display_name: String = "Villager"
var look_id: StringName = &"villager_red_1"
## Index in its village (stable: the same villager for the same slot).
var slot: int = 0
var home_position: Vector2
## The village that owns it (RedVillage / BlueCamp): random_spot(), on_villager_*.
var village: Node = null
var state: State = State.IDLE
var militia_post: Vector2 = Vector2.ZERO
var gun: VillageGun = null
## Mirrors the gun cooldown (CharacterLook reads a rising _cooldown as a shot).
var _cooldown: float = 0.0
var _goal: Vector2
var _timer: float = 0.0
var _detour: float = 0.0
var _knockback: Vector2 = Vector2.ZERO
var _chat_partner: Villager = null
var _bubble: Node2D = null
var _bubble_label: Label = null
var _bubble_tween: Tween = null
var _size: float = 0.7


## Call before add_child(). `size` = display scale of the sheet.
func setup(p_team: int, p_slot: int, p_name: String, p_look: StringName, home: Vector2, p_size: float) -> void:
	team = p_team
	slot = p_slot
	display_name = p_name
	look_id = p_look
	home_position = home
	position = home
	_size = p_size


func _ready() -> void:
	add_to_group("villager")
	add_to_group("red_villager" if team == GameConfig.Team.RED else "blue_villager")
	look.display_scale = _size
	look.set_character(look_id)
	gun_sprite.visible = false
	health.setup(GameConfig.VILLAGER_HP)
	health.died.connect(_on_died)
	_make_bubble()
	_timer = randf_range(0.2, 2.0)
	_goal = global_position
	if TimeManager.is_night():
		_begin_night()


func is_knocked_out() -> bool:
	return state == State.KO


func is_asleep() -> bool:
	return state == State.SLEEP


func is_militia() -> bool:
	return gun != null and gun.is_armed()


## Talking right now (or walking with someone to talk)?
func is_busy_talking() -> bool:
	return state == State.CHAT


func can_chat() -> bool:
	return state in [State.IDLE, State.WANDER] and visible and TimeManager.is_day()


func _physics_process(delta: float) -> void:
	if GameState.is_game_over:
		return
	if _knockback.length() > 10.0:
		velocity = _knockback
		move_and_slide()
		_clamp()
		_knockback = _knockback.lerp(Vector2.ZERO, minf(1.0, GameConfig.KNOCKBACK_DECAY * delta))
		return
	if gun:
		gun.tick(delta)
		_cooldown = gun.get_cooldown()
	_timer -= delta
	match state:
		State.WANDER:
			if _move_to(_goal, GameConfig.VILLAGER_SPEED, 10.0) or _timer <= 0.0:
				_start_idle()
		State.IDLE:
			velocity = Vector2.ZERO
			if _timer <= 0.0:
				_start_wander()
		State.CHAT:
			velocity = Vector2.ZERO
			if is_instance_valid(_chat_partner):
				_face(_chat_partner.global_position)
			if _timer <= 0.0:
				_end_chat()
		State.CHEER:
			velocity = Vector2.ZERO
			if _timer <= 0.0:
				_start_idle()
		State.HOME:
			if _move_to(home_position, GameConfig.VILLAGER_SPEED * 1.25, 10.0):
				_set_sleeping(true)
		State.SLEEP:
			velocity = Vector2.ZERO
		State.MILITIA:
			_militia(delta)
		State.KO:
			velocity = Vector2.ZERO


# --- Day ---------------------------------------------------------------------------

func _start_wander() -> void:
	state = State.WANDER
	_goal = village.call(&"random_spot", self) if village and village.has_method(&"random_spot") else home_position
	_timer = 14.0


func _start_idle() -> void:
	state = State.IDLE
	velocity = Vector2.ZERO
	_timer = randf_range(GameConfig.VILLAGER_IDLE_SEC.x, GameConfig.VILLAGER_IDLE_SEC.y)


## Starts a little talk with `partner` (the village pairs them up and picks the lines).
func start_chat(partner: Villager, seconds: float) -> void:
	state = State.CHAT
	_chat_partner = partner
	_timer = seconds
	velocity = Vector2.ZERO


func _end_chat() -> void:
	_chat_partner = null
	_start_idle()


## Jumps for joy for a moment (village upgrades, new buildings, waves beaten).
func cheer(line: String = "") -> void:
	if not visible or state in [State.KO, State.SLEEP, State.HOME]:
		return
	if state == State.MILITIA and TimeManager.is_night():
		if line != "":
			say(line)
		return
	state = State.CHEER
	_timer = GameConfig.VILLAGER_CHEER_SEC * randf_range(0.8, 1.25)
	look.force_pose(CharacterLook.Pose.WINDUP, _timer)
	var tween := create_tween()
	var hop := -10.0 * _size
	tween.tween_property(sprite, "position:y", hop, 0.16).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_QUAD)
	tween.tween_property(sprite, "position:y", 0.0, 0.16).set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_QUAD)
	tween.tween_property(sprite, "position:y", hop * 0.6, 0.14).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_QUAD)
	tween.tween_property(sprite, "position:y", 0.0, 0.14).set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_QUAD)
	if line != "":
		say(line)


# --- Speech bubble -----------------------------------------------------------------

func _make_bubble() -> void:
	_bubble = Node2D.new()
	_bubble.name = "Bubble"
	_bubble.scale = Vector2(0.5, 0.5)
	_bubble.z_index = 40
	_bubble.visible = false
	add_child(_bubble)
	var panel := StyleBoxFlat.new()
	panel.bg_color = Color(1.0, 0.98, 0.92, 0.96)
	panel.set_corner_radius_all(14)
	panel.set_border_width_all(3)
	panel.border_color = Color(0.1, 0.06, 0.04)
	panel.content_margin_left = 14
	panel.content_margin_right = 14
	panel.content_margin_top = 6
	panel.content_margin_bottom = 8
	_bubble_label = Label.new()
	_bubble_label.add_theme_stylebox_override(&"normal", panel)
	_bubble_label.add_theme_font_override(&"font", BUBBLE_FONT)
	_bubble_label.add_theme_font_size_override(&"font_size", BUBBLE_FONT_SIZE)
	_bubble_label.add_theme_color_override(&"font_color", Color(0.12, 0.08, 0.06))
	# The game theme gives every Label a thick dark outline + shadow: not on paper.
	_bubble_label.add_theme_constant_override(&"outline_size", 0)
	_bubble_label.add_theme_color_override(&"font_shadow_color", Color(0, 0, 0, 0))
	_bubble_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_bubble_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_bubble.add_child(_bubble_label)
	var tail := Polygon2D.new()
	tail.polygon = PackedVector2Array([Vector2(-10, -3), Vector2(10, -3), Vector2(-2, 14)])
	tail.color = Color(1.0, 0.98, 0.92, 0.96)
	_bubble.add_child(tail)
	var tail_line := Line2D.new()
	tail_line.points = PackedVector2Array([Vector2(-10, -1), Vector2(-2, 14), Vector2(10, -1)])
	tail_line.width = 3.0
	tail_line.default_color = Color(0.1, 0.06, 0.04)
	_bubble.add_child(tail_line)


## Shows `text` in a speech bubble over the head for VILLAGER_BUBBLE_SEC.
func say(text: String, seconds: float = -1.0) -> void:
	if _bubble_label == null or not visible:
		return
	if seconds <= 0.0:
		seconds = GameConfig.VILLAGER_BUBBLE_SEC + text.length() * 0.03
	_bubble_label.text = text
	_bubble_label.autowrap_mode = TextServer.AUTOWRAP_OFF
	_bubble_label.custom_minimum_size = Vector2.ZERO
	_bubble_label.size = Vector2.ZERO
	var width := BUBBLE_FONT.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, BUBBLE_FONT_SIZE).x + 28.0
	if width > BUBBLE_MAX_WIDTH:
		_bubble_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_bubble_label.custom_minimum_size.x = BUBBLE_MAX_WIDTH
	_bubble_label.reset_size()
	var size := _bubble_label.get_combined_minimum_size()
	if width > BUBBLE_MAX_WIDTH:
		# A wrapping Label reports a one-line minimum height until it is laid out:
		# measure the wrapped text, or the label grows down over the bubble's tail.
		var text_h := BUBBLE_FONT.get_multiline_string_size(text, HORIZONTAL_ALIGNMENT_CENTER,
			BUBBLE_MAX_WIDTH - 28.0, BUBBLE_FONT_SIZE).y
		size.y = maxf(size.y, text_h + 14.0)
	_bubble_label.size = size
	_bubble_label.position = Vector2(-size.x * 0.5, -size.y - 1.0)
	_bubble.position = Vector2(0, -150.0 * _size * 0.5 - 14.0)
	_bubble.visible = true
	_bubble.modulate.a = 1.0
	_bubble.scale = Vector2(0.35, 0.35)
	if _bubble_tween:
		_bubble_tween.kill()
	_bubble_tween = create_tween()
	_bubble_tween.tween_property(_bubble, "scale", Vector2(0.5, 0.5), 0.14).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_bubble_tween.tween_interval(seconds)
	_bubble_tween.tween_property(_bubble, "modulate:a", 0.0, 0.3)
	_bubble_tween.tween_callback(func() -> void: _bubble.visible = false)


func is_talking() -> bool:
	return _bubble != null and _bubble.visible


func hush() -> void:
	if _bubble_tween:
		_bubble_tween.kill()
	if _bubble:
		_bubble.visible = false


# --- Night -------------------------------------------------------------------------

## The village arms (gun id) or disarms (&"") this villager for tonight.
func set_militia(gun_id: StringName, post: Vector2) -> void:
	militia_post = post
	if gun_id == &"":
		gun = null
		gun_sprite.visible = false
		_leave_fight()
		return
	gun = VillageGun.new(gun_id)
	var tex := VillageGun.texture(gun_id)
	gun_sprite.texture = tex
	if tex:
		gun_sprite.scale = Vector2.ONE * 0.22
		gun_sprite.offset = Vector2(-4, -tex.get_height() * 0.5)
	gun_sprite.visible = TimeManager.is_night()
	if TimeManager.is_night() and state != State.KO:
		_join_fight()


func _begin_night() -> void:
	hush()
	_chat_partner = null
	if is_militia():
		_join_fight()
	elif state != State.SLEEP:
		state = State.HOME


func begin_day() -> void:
	_leave_fight()
	if state == State.KO:
		health.heal_full()
		feet.set_deferred("disabled", false)
	_set_sleeping(false)
	visible = true
	sprite.modulate = Color.WHITE
	_start_idle()
	_timer = randf_range(0.1, 2.5)


func on_night_started() -> void:
	if state == State.KO:
		return
	health.heal_full()
	_begin_night()


func _join_fight() -> void:
	_set_sleeping(false)
	state = State.MILITIA
	gun_sprite.visible = true
	add_to_group("red_helper" if team == GameConfig.Team.RED else "enemy")
	collision_layer = 2 if team == GameConfig.Team.RED else 4
	# Living far from the post (a home in the west village): the militia gathers
	# in the Town Hall and comes out of its door ready to fight.
	if global_position.distance_to(militia_post) > GameConfig.MILITIA_RALLY_DISTANCE \
			and village and village.has_method("get_town_hall"):
		var hall := village.call("get_town_hall") as Node2D
		if hall:
			global_position = hall.global_position + Vector2(randf_range(-26, 26), randf_range(12, 28))
			Fx.burst(get_parent(), global_position + Vector2(0, -14), &"poof", Color.WHITE, 0.4)


func _leave_fight() -> void:
	if is_in_group("red_helper"):
		remove_from_group("red_helper")
	if is_in_group("enemy") and team == GameConfig.Team.RED:
		remove_from_group("enemy")
	collision_layer = 0
	gun_sprite.visible = false
	if state == State.MILITIA:
		state = State.IDLE


func _set_sleeping(on: bool) -> void:
	if on:
		state = State.SLEEP
		hush()
	visible = not on
	feet.set_deferred("disabled", on)


func _militia(_delta: float) -> void:
	if gun == null:
		state = State.HOME
		return
	var enemy := _nearest_enemy(GameConfig.VILLAGER_GUN_AGGRO)
	if enemy == null:
		_move_to(militia_post, GameConfig.VILLAGER_SPEED * 1.3, 8.0)
		if velocity == Vector2.ZERO and _timer <= 0.0:
			_timer = 0.6
			_face(militia_post + Vector2(200, 0))
		return
	var d := global_position.distance_to(enemy.global_position)
	if d > gun.get_range() * 0.9:
		_move_to(enemy.global_position, GameConfig.VILLAGER_SPEED * 1.3, gun.get_range() * 0.8)
		return
	if d < GameConfig.VILLAGER_GUN_KEEP_AWAY:
		_move_to(global_position + (global_position - enemy.global_position).normalized() * 40.0, GameConfig.VILLAGER_SPEED, 4.0)
	else:
		velocity = Vector2.ZERO
	_face(enemy.global_position)
	if gun.can_fire():
		gun.fire(self, get_parent(), enemy)
		_cooldown = gun.get_cooldown()
		var tween := create_tween()
		tween.tween_property(gun_sprite, "position:x", -4.0, 0.04)
		tween.tween_property(gun_sprite, "position:x", 0.0, 0.1)


## Closest raider (enemy group) within `radius` of the post or of us.
func _nearest_enemy(radius: float) -> Node2D:
	var best: Node2D = null
	var best_d := radius
	for node: Node2D in get_tree().get_nodes_in_group("enemy"):
		if not node.visible or node == self:
			continue
		if node.has_method("is_knocked_out") and node.call("is_knocked_out"):
			continue
		var d := minf(global_position.distance_to(node.global_position), militia_post.distance_to(node.global_position) + 40.0)
		if d <= best_d:
			best = node
			best_d = d
	return best


# --- Getting hurt (militia only: civilians are never in a target group) --------------

func take_damage(amount: int, attacker: Node = null) -> void:
	if state == State.KO or not visible:
		return
	health.take_damage(amount)
	Fx.hit_flash(sprite)
	if attacker is Node2D:
		apply_knockback((global_position - (attacker as Node2D).global_position).normalized() * GameConfig.KNOCKBACK * 0.5)


func apply_knockback(push: Vector2) -> void:
	if state == State.KO or not visible:
		return
	_knockback += push


func note_hit(_direction: Vector2, _power: float) -> void:
	pass


func _on_died() -> void:
	state = State.KO
	_leave_fight()
	state = State.KO
	hush()
	Fx.burst(get_parent(), global_position + Vector2(0, -16), &"poof", Color.WHITE, 0.6)
	Events.show_message.emit("%s got knocked out! Back on their feet at dawn." % display_name)
	await Fx.node_timer(self, 0.6)
	if state == State.KO:
		visible = false
		feet.set_deferred("disabled", true)


# --- Movement & looks ----------------------------------------------------------------

func _move_to(target: Vector2, speed: float, stop_distance: float = 8.0) -> bool:
	var to_target := target - global_position
	if to_target.length() <= stop_distance:
		velocity = Vector2.ZERO
		return true
	var dir := to_target.normalized()
	if _detour > 0.0:
		_detour -= get_physics_process_delta_time()
		dir = (dir + Vector2(0, -1.5)).normalized()
	velocity = dir * speed
	_face(target)
	var before := global_position
	move_and_slide()
	if get_slide_collision_count() > 0 \
			and global_position.distance_to(before) < speed * get_physics_process_delta_time() * 0.5:
		_detour = DETOUR_SEC
	_clamp()
	return false


func _clamp() -> void:
	global_position = global_position.clamp(GameConfig.WALK_AREA.position, GameConfig.WALK_AREA.end)


func _face(point: Vector2) -> void:
	var dx := point.x - global_position.x
	if absf(dx) > 2.0:
		var left := dx < 0
		sprite.flip_h = left
		tool_pivot.scale.x = -1.0 if left else 1.0
