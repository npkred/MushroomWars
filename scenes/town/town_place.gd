class_name TownPlace
extends Area2D
## v0.10 TOWN: a place in the town street you can use with E (market board, quest board,
## the tinkerer's stall, the fortune teller's tent). Built by TownArea: the pre-rendered
## sprite (bottom-centre anchored), its ground shadow, an optional night glow, a solid
## footprint, and a bouncing "!" when the quest board has news. E opens its page of the
## TownBoard menu.

const MARK_COLOR := Color(1.0, 0.86, 0.25)

var kind: StringName = &""
var prompt: String = ""
var sprite: Sprite2D

var _mark: Label
var _t: float = 0.0


## Call before add_child().
func setup(p_kind: StringName, p_prompt: String, texture: Texture2D, shadow: Texture2D, glow: Texture2D,
		footprint: Vector2) -> void:
	kind = p_kind
	prompt = p_prompt
	collision_layer = 16
	collision_mask = 0
	monitoring = false
	var size := texture.get_size()
	if shadow:
		var sh := GroundShadow.new()
		sh.name = "Shadow"
		sh.texture = shadow
		sh.scale = Vector2(0.5, 0.5)
		add_child(sh)
	sprite = Sprite2D.new()
	sprite.name = "Sprite2D"
	sprite.texture = texture
	sprite.scale = Vector2(0.5, 0.5)
	sprite.centered = false
	sprite.offset = Vector2(-size.x / 2.0, -size.y)
	add_child(sprite)
	if glow:
		var g := NightGlow.new()
		g.name = "Glow"
		g.texture = glow
		g.centered = false
		g.offset = sprite.offset
		g.day_alpha = 0.55
		g.flicker = 0.12
		sprite.add_child(g)
	# Where E works: in front of it and a little to the sides.
	var reach := CollisionShape2D.new()
	var reach_shape := RectangleShape2D.new()
	reach_shape.size = Vector2(footprint.x + 36.0, 92.0)
	reach.shape = reach_shape
	reach.position = Vector2(0, -4)
	add_child(reach)
	# Solid base.
	var body := StaticBody2D.new()
	body.name = "Footprint"
	body.collision_layer = 8
	body.collision_mask = 0
	var solid := CollisionShape2D.new()
	var solid_shape := RectangleShape2D.new()
	solid_shape.size = footprint
	solid.shape = solid_shape
	solid.position = Vector2(0, -footprint.y / 2.0 - 5.0)
	body.add_child(solid)
	add_child(body)
	if kind == &"quests":
		_mark = Label.new()
		_mark.name = "Mark"
		_mark.text = "!"
		_mark.add_theme_font_override("font", MetaStyle.TITLE_FONT)
		_mark.add_theme_font_size_override("font_size", 76)
		_mark.add_theme_color_override("font_color", MARK_COLOR)
		_mark.add_theme_color_override("font_outline_color", MetaStyle.INK)
		_mark.add_theme_constant_override("outline_size", 16)
		_mark.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		_mark.size = Vector2(80, 100)
		_mark.scale = Vector2(0.5, 0.5)
		_mark.position = Vector2(-20, -size.y / 2.0 - 46.0)
		_mark.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_mark.z_index = 5
		_mark.visible = false
		add_child(_mark)


func _ready() -> void:
	add_to_group("interactable")
	add_to_group("town_place")


func _process(delta: float) -> void:
	if _mark == null:
		return
	_t += delta
	var director := get_tree().get_first_node_in_group("town_director") as TownDirector
	_mark.visible = director != null and TimeManager.is_day() and director.has_news()
	if _mark.visible:
		_mark.position.y = -sprite.texture.get_size().y / 2.0 - 46.0 - absf(sin(_t * 4.0)) * 7.0


func get_interact_prompt() -> String:
	return prompt


func interact(_player: Node) -> void:
	var area := get_parent() as TownArea
	if area:
		area.open_place(kind)


func set_highlighted(on: bool) -> void:
	if sprite == null:
		return
	sprite.modulate = Color(1.12, 1.1, 1.02) if on else Color.WHITE
	if on:
		Fx.pop(sprite, 0.035)
