class_name MayhemFx
extends RefCounted
## Small shared helpers for the Mayhem effects (v0.6, stream B3). Autoload-free.

static var _tint_node: CanvasModulate
static var _unshaded: CanvasItemMaterial
static var _unshaded_add: CanvasItemMaterial


## The world is multiplied by Main's NightTint (dark blue at night, red on a
## blood moon) and lit by PointLight2Ds. Glowing effects (telegraphs, shockwaves,
## power-ups, auras) must stay readable in the dark, so they are made *unshaded*
## with make_unshaded(): in Godot 4 an unshaded canvas item skips both the
## CanvasModulate and the lights (no blown-out whites next to a lantern).
## Then modulate = unlit(strength) puts a little night back in:
## strength 1 = fully lit like daytime, 0 = as dark as the world around it.
static func unlit(strength: float = 1.0) -> Color:
	if not is_instance_valid(_tint_node):
		_tint_node = null
		var tree := Engine.get_main_loop() as SceneTree
		if tree and tree.current_scene:
			_tint_node = tree.current_scene.get_node_or_null("NightTint") as CanvasModulate
	if _tint_node == null:
		return Color.WHITE
	var tint := _tint_node.color
	tint.a = 1.0
	return Color.WHITE.lerp(tint, clampf(1.0 - strength, 0.0, 1.0))


## Shared unshaded materials (normal and additive blending).
static func unshaded_material(additive: bool = false) -> CanvasItemMaterial:
	var mat: CanvasItemMaterial = _unshaded_add if additive else _unshaded
	if mat == null:
		mat = CanvasItemMaterial.new()
		mat.light_mode = CanvasItemMaterial.LIGHT_MODE_UNSHADED
		if additive:
			mat.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
			_unshaded_add = mat
		else:
			_unshaded = mat
	return mat


## Makes a canvas item and everything below it ignore NightTint and lights
## (keeps additive blending; ShaderMaterials are left alone).
static func make_unshaded(root: Node) -> void:
	var stack: Array[Node] = [root]
	while not stack.is_empty():
		var node: Node = stack.pop_back()
		stack.append_array(node.get_children())
		var item := node as CanvasItem
		if item == null or item.use_parent_material:
			continue
		if item.material == null:
			item.material = unshaded_material(false)
		elif item.material is CanvasItemMaterial:
			var old := item.material as CanvasItemMaterial
			if old.light_mode == CanvasItemMaterial.LIGHT_MODE_UNSHADED:
				continue
			if old.blend_mode == CanvasItemMaterial.BLEND_MODE_ADD or old.blend_mode == CanvasItemMaterial.BLEND_MODE_MIX:
				item.material = unshaded_material(old.blend_mode == CanvasItemMaterial.BLEND_MODE_ADD)
			else:
				var copy := old.duplicate() as CanvasItemMaterial
				copy.light_mode = CanvasItemMaterial.LIGHT_MODE_UNSHADED
				item.material = copy


## Distance on the ground plane: y counts 1/BOSS_GROUND_SQUASH (ground ellipses
## are drawn that flat), so "inside the ring" matches what you see.
static func ground_distance(a: Vector2, b: Vector2, squash: float = 0.6) -> float:
	return Vector2(b.x - a.x, (b.y - a.y) / squash).length()


## A dashed ellipse ring (drawn in a canvas item's _draw, already squashed).
static func draw_dashed_ring(item: CanvasItem, radius: float, color: Color, width: float, dashes: int = 28, phase: float = 0.0) -> void:
	var step := TAU / dashes
	for i in dashes:
		var a := i * step + phase
		item.draw_arc(Vector2.ZERO, radius, a, a + step * 0.55, 6, color, width, true)


## A quick white-hot flash that blooms and fades (KO impacts, pickups).
static func impact_flash(parent: Node, world_pos: Vector2, size: float, color: Color = Color.WHITE, seconds: float = 0.22) -> void:
	if not is_instance_valid(parent):
		return
	var s := Sprite2D.new()
	s.texture = preload("res://assets/sprites/fx/soft_circle.png")
	s.material = unshaded_material(true)
	s.z_as_relative = false
	s.z_index = 55
	s.modulate = color * unlit(0.8)
	parent.add_child(s)
	s.global_position = world_pos
	var base := size / 64.0
	s.scale = Vector2.ONE * base * 0.3
	var tween := s.create_tween().set_parallel(true)
	tween.tween_property(s, "scale", Vector2.ONE * base, seconds).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tween.tween_property(s, "modulate:a", 0.0, seconds).set_ease(Tween.EASE_IN)
	tween.chain().tween_callback(s.queue_free)
