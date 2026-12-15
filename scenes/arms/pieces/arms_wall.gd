class_name ArmsWall
extends ArmsPiece
## v0.10 [ARMS]: a log wall segment you place anywhere free on your side (build mode).
## Solid: a StaticBody2D child "Body" with the footprint on physics layer 4 (bit 8), like
## the Spike Barricade, so everyone walks around it and bullets of both sides stop at it.
## It has health: the blue side may hurt it (group `red_defense`, Combat.try_hit_red), so
## raiders pick it like any defense in their way, and blue walkers that are no raiders
## (the neighbor, his minions, MEGA BLUE) wear it down while they stand against it, so
## nothing can be walled off for good. At 0 HP it breaks and is gone (the place under the
## piece cap is free again). Walls still standing at dawn are whole again.
## Group `arms_wall`. Emits Events.nav_changed when its footprint appears and when it goes.

const BAR_SIZE := Vector2(30, 4)

var hp: int = 0
var body: StaticBody2D = null
## Hits taken / of those, shoves by non-raiders (tests read these).
var hits_taken: int = 0
var shove_hits: int = 0

var _bar: Node2D = null
var _shove_left: float = 0.0


func _setup() -> void:
	add_to_group(&"arms_wall")
	add_to_group(&"red_defense")
	add_to_group(&"nav_breakable")  # Nav routes "through" a wall at a high cost (attackers come to it)
	hp = clampi(int(entry.get("hp", get_max_hp())), 1, get_max_hp())
	var size := ArmsCatalog.size_of(kind, turned)
	body = StaticBody2D.new()
	body.name = "Body"
	body.collision_layer = 8
	body.collision_mask = 0
	var shape_node := CollisionShape2D.new()
	var rect := RectangleShape2D.new()
	rect.size = size
	shape_node.shape = rect
	shape_node.position = Vector2(0, -size.y * 0.5)
	body.add_child(shape_node)
	add_child(body)
	_bar = Node2D.new()
	_bar.name = "Bar"
	_bar.z_index = 5
	_bar.material = MayhemFx.unshaded_material(false)
	_bar.draw.connect(_draw_bar)
	add_child(_bar)


func _ready() -> void:
	super()
	_shove_left = GameConfig.ARMS_WALL_SHOVE_TICK
	Events.day_started.connect(_on_day_started)
	Events.nav_changed.emit()


func get_max_hp() -> int:
	return maxi(1, int(GameState.get_arms_stat(&"wall", &"hp")))


func get_left_share() -> float:
	return float(hp) / float(get_max_hp())


## Raiders, enemy bullets and blasts hurt walls (Combat.try_hit_red).
func take_damage(amount: int, _attacker: Node = null) -> void:
	if _gone or amount <= 0:
		return
	hits_taken += 1
	hp = maxi(0, hp - amount)
	entry["hp"] = hp
	_bar.queue_redraw()
	Fx.hit_flash(sprite)
	var center := get_center()
	Fx.burst(fx_parent(), center + Vector2(randf_range(-12.0, 12.0), -14.0), &"wood", Color.WHITE, 0.6)
	Events.sfx_cue.emit(&"barricade_hit", center)
	if hp > 0:
		return
	Fx.burst(fx_parent(), center + Vector2(0, -12), &"debris", Color.WHITE, 0.9)
	Fx.burst(fx_parent(), center, &"dust", Color.WHITE, 1.0)
	Events.sfx_cue.emit(&"arms_wall_break", center)
	if is_instance_valid(field):
		field.remove_piece(self)


func mark_gone() -> void:
	super()
	body.collision_layer = 0
	remove_from_group(&"red_defense")
	remove_from_group(&"arms_wall")
	Events.nav_changed.emit()


## Dawn (not while a save is resuming): what still stands is put right for free.
func _on_day_started(_day: int) -> void:
	if TimeManager.resuming or _gone or hp >= get_max_hp():
		return
	hp = get_max_hp()
	entry["hp"] = hp
	_bar.queue_redraw()
	Fx.burst(fx_parent(), get_center() + Vector2(0, -10), &"sparkle", Color.WHITE, 0.5)


## Blue walkers that are no raiders wear the wall down while they stand against it.
func _physics_process(delta: float) -> void:
	if _gone:
		return
	_shove_left -= delta
	if _shove_left > 0.0:
		return
	_shove_left = GameConfig.ARMS_WALL_SHOVE_TICK
	if not TimeManager.is_night():
		return
	var rect := get_rect()
	for node in get_tree().get_nodes_in_group(&"enemy"):
		var walker := node as CharacterBody2D
		if walker == null or walker.is_in_group(&"raider") or not is_valid_victim(walker):
			continue
		if ArmsCatalog.rect_distance(rect, walker.global_position) > GameConfig.ARMS_WALL_SHOVE_DIST:
			continue
		shove_hits += 1
		var boss := walker.has_method("is_boss") and bool(walker.call("is_boss"))
		take_damage(GameState.get_wall_shove_damage(boss), walker)
		if _gone:
			return


## A small health bar over a damaged wall.
func _draw_bar() -> void:
	if _gone or hp >= get_max_hp():
		return
	var top := -(sprite.texture.get_size().y * sprite.scale.y if sprite.texture else 30.0) - 8.0
	var origin := Vector2(-BAR_SIZE.x * 0.5, top)
	_bar.draw_rect(Rect2(origin - Vector2.ONE, BAR_SIZE + Vector2(2, 2)), Color(0.05, 0.03, 0.02, 0.85))
	var share := get_left_share()
	_bar.draw_rect(Rect2(origin, Vector2(BAR_SIZE.x * share, BAR_SIZE.y)), Color(0.4, 0.85, 0.3) if share >= 0.5 else Color(1.0, 0.6, 0.25))
