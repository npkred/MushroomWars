class_name FurniturePiece
extends Node2D
## v0.10 [HOME] one furniture piece standing in the red house. HomeRoom makes one for every
## piece you own; the data (art, fixed spot) comes from FurnitureCatalog.
##
## The node sits at HomeLayout.get_anchor(): the feet of a floor piece (so it y-sorts with
## you), the middle of a rug, the foot of the wall for a wall piece. Floor pieces are solid
## (physics layer 4, like buildings and the bed). Lamps glow like the fireplace does
## (stronger at night).

const GLOW_TEX := preload("res://assets/sprites/interiors/hd/glow.png")
## Draw order: rugs lie on the floor (under the sunbeam), wall pieces hang behind everything
## that stands in the room, glows are above the room's night shade (like Interior's Glow*).
const Z_RUG := -49
const Z_WALL := -40
const Z_GLOW := 41

var piece_id: StringName = &""
var data: Dictionary = {}
var sprite: Sprite2D
var body: StaticBody2D = null
var glow: Sprite2D = null

var _glow_alpha: float = 1.0
var _time: float = 0.0


static func make(id: StringName) -> FurniturePiece:
	var node := FurniturePiece.new()
	node.setup(id)
	return node


func setup(id: StringName) -> void:
	piece_id = id
	data = FurnitureCatalog.get_piece(id)
	name = "Piece_%s" % id
	position = HomeLayout.get_anchor(data)
	var tex := FurnitureCatalog.get_texture(data)
	var size := tex.get_size() if tex else Vector2.ZERO
	sprite = Sprite2D.new()
	sprite.name = "Sprite2D"
	sprite.texture = tex
	sprite.scale = Vector2(0.5, 0.5)
	match get_kind():
		&"rug":
			sprite.centered = true
			z_index = Z_RUG
		&"wall":
			sprite.centered = false
			sprite.offset = Vector2(-(size.x - FurnitureCatalog.WALL_ART_PAD) / 2.0,
					(float(data.get("wall_top", 0.0)) - GameConfig.HOME_WALL_LINE_Y) / sprite.scale.y)
			z_index = Z_WALL
		_:
			sprite.centered = false
			sprite.offset = Vector2(-size.x / 2.0, -(size.y - float(data.get("feet", 0.0))))
	add_child(sprite)
	if get_kind() == &"floor":
		_add_body()
	if data.has("glow"):
		_add_glow()
	_time = randf() * 10.0
	set_process(glow != null)


func _ready() -> void:
	_update_glow(0.0)


func get_kind() -> StringName:
	return data.get("kind", &"floor")


func is_solid() -> bool:
	return body != null


## A little squash when it is delivered.
func pop_in() -> void:
	var base := sprite.scale
	sprite.scale = base * Vector2(1.1, 0.8)
	var tw := create_tween()
	tw.tween_property(sprite, "scale", base, 0.25).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


func _process(delta: float) -> void:
	_update_glow(delta)


func _add_body() -> void:
	var size := HomeLayout.body_rect(data).size
	body = StaticBody2D.new()
	body.name = "Body"
	body.collision_layer = 8
	body.collision_mask = 0
	var rect := RectangleShape2D.new()
	rect.size = size
	var shape := CollisionShape2D.new()
	shape.shape = rect
	shape.position = Vector2(0, -size.y / 2.0)
	body.add_child(shape)
	add_child(body)


func _add_glow() -> void:
	var spec: Array = data.glow
	var color: Color = spec[1]
	glow = Sprite2D.new()
	glow.name = "Glow"
	glow.texture = GLOW_TEX
	var mat := CanvasItemMaterial.new()
	mat.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	glow.material = mat
	glow.z_as_relative = false
	glow.z_index = Z_GLOW
	# spec[0] = 2x px from the picture's top-left.
	glow.position = (sprite.offset + (spec[0] as Vector2)) * sprite.scale
	glow.scale = Vector2.ONE * float(spec[2])
	glow.modulate = color
	_glow_alpha = color.a
	add_child(glow)


## Like Interior's Glow* nodes: soft by day, strong at night, with a little flicker.
func _update_glow(delta: float) -> void:
	if glow == null:
		return
	_time += delta
	var dark := clampf(TimeManager.get_darkness(), 0.0, 1.0) if is_inside_tree() else 0.0
	var flicker := 0.88 + 0.08 * sin(_time * 6.1) + 0.04 * sin(_time * 15.7 + 0.7)
	glow.modulate.a = _glow_alpha * lerpf(Interior.GLOW_DAY, Interior.GLOW_NIGHT, dark) * flicker
