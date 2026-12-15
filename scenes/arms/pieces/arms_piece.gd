class_name ArmsPiece
extends Area2D
## v0.10 [ARMS]: one build-mode piece standing in the world (base of the wall, the spike
## trap and the mine). Made by the ArmsField from a saved row of
## GameState.get_extra(&"arms")["pieces"]:
##   {"k": kind, "x": .., "y": .., "t": 0/1 (turned), "hp": .. (walls), "u": .. (uses left)}
## The piece keeps that row (`entry`) and writes its own state into it, so a save always
## has the current HP / uses without a save hook.
##
## Its origin is the bottom-centre of the footprint (ArmsCatalog.rect_at), like every
## world sprite, so it y-sorts with characters.
##
## E on a piece picks it up again (the usual `interactable` contract); you get back
## GameState.get_arms_refund(): the price times what is left of the piece. A piece ranks
## last in the player's interact ranking, so it never steals the E of a crop, a door or a lot.

const HIGHLIGHT := Color(1.18, 1.16, 0.96)

var kind: StringName = &""
var turned: bool = false
var entry: Dictionary = {}
var field: ArmsField = null
var sprite: Sprite2D = null
var shadow: Sprite2D = null
## Placed just now by the player (false = restored from a save).
var fresh: bool = false

var _gone: bool = false


## Called by the ArmsField before the piece enters the tree.
func setup(p_field: ArmsField, p_entry: Dictionary, p_fresh: bool) -> void:
	field = p_field
	entry = p_entry
	fresh = p_fresh
	kind = StringName(str(entry.get("k", "")))
	turned = int(entry.get("t", 0)) != 0 and ArmsCatalog.can_turn(kind)
	position = Vector2(float(entry.get("x", 0.0)), float(entry.get("y", 0.0)))
	collision_layer = 16
	collision_mask = 0
	monitoring = false
	add_to_group(&"interactable")
	add_to_group(&"arms_piece")
	var size := ArmsCatalog.size_of(kind, turned)
	var touch := CollisionShape2D.new()
	touch.name = "Touch"
	var circle := CircleShape2D.new()
	circle.radius = 8.0
	touch.shape = circle
	touch.position = Vector2(0, -size.y * 0.5)
	add_child(touch)
	shadow = GroundShadow.new()
	shadow.name = "Shadow"
	add_child(shadow)
	BuildingArt.place_shadow(shadow, ArmsCatalog.texture(kind, turned, "_shadow"))
	# (The shadow art is centred on the footprint centre, not on the front edge.)
	shadow.position = Vector2(0, -size.y * 0.5)
	sprite = Sprite2D.new()
	sprite.name = "Sprite2D"
	add_child(sprite)
	BuildingArt.place(sprite, ArmsCatalog.texture(kind, turned))
	_setup()


func _ready() -> void:
	if fresh:
		Fx.pop(sprite, 0.22)
		Fx.burst(fx_parent(), get_center(), &"dust", Color.WHITE, 0.7)


## Hook for the pieces (groups, own nodes, state from `entry`).
func _setup() -> void:
	pass


## 1 = like new .. 0 = nothing left (HP of a wall, charges of a trap).
func get_left_share() -> float:
	return 1.0


# --- Facts -----------------------------------------------------------------------------

func get_rect() -> Rect2:
	return ArmsCatalog.rect_at(kind, global_position, turned)


## Centre of the footprint (where traps measure from and effects appear).
func get_center() -> Vector2:
	return global_position + Vector2(0, -ArmsCatalog.size_of(kind, turned).y * 0.5)


func is_solid() -> bool:
	return ArmsCatalog.is_solid(kind)


func is_gone() -> bool:
	return _gone


func get_display_name() -> String:
	return ArmsCatalog.display_name(kind)


func get_refund() -> Vector2i:
	return GameState.get_arms_refund(kind, get_left_share())


## Where effects go (the y-sorted field).
func fx_parent() -> Node:
	return field if is_instance_valid(field) else get_parent()


## An enemy this piece may catch or hurt right now (night, visible, standing).
func is_valid_victim(body: Node2D) -> bool:
	if body == null or not is_instance_valid(body) or not body.is_inside_tree() or not body.visible:
		return false
	if body.has_method("is_knocked_out") and body.call("is_knocked_out"):
		return false
	return Combat.can_hit_now(body, self)


## Valid enemies whose feet are within `radius` (ground px) of the footprint centre.
func victims_within(radius: float) -> Array[Node2D]:
	var out: Array[Node2D] = []
	var center := get_center()
	for node in get_tree().get_nodes_in_group(&"enemy"):
		var body := node as Node2D
		if body == null or not is_valid_victim(body):
			continue
		if MayhemFx.ground_distance(center, body.global_position, GameConfig.DEFENSE_GROUND_SQUASH) <= radius:
			out.append(body)
	return out


# --- E: pick up ------------------------------------------------------------------------

## Last in the ranking (crops and doors rank 0-1): a piece never takes their E.
func get_interact_priority() -> int:
	return 2


func get_interact_prompt() -> String:
	return "" if _gone else tr("[E] Pick up %s") % tr(get_display_name())


func interact(player: Node) -> void:
	if not _gone and is_instance_valid(field):
		field.pick_up(self, player)


func set_highlighted(on: bool) -> void:
	if sprite:
		sprite.self_modulate = HIGHLIGHT if on else Color.WHITE


## Called by the ArmsField when the piece leaves the world.
func mark_gone() -> void:
	_gone = true
	remove_from_group(&"interactable")
	collision_layer = 0
