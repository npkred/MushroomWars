class_name Fx
extends RefCounted
## Small reusable juice effects (tweens). Static helpers, no node needed.


## Flash a CanvasItem red when it is hit.
static func hit_flash(item: CanvasItem) -> void:
	if not is_instance_valid(item):
		return
	var tween := item.create_tween()
	item.modulate = Color(1.0, 0.35, 0.35)
	tween.tween_property(item, "modulate", Color.WHITE, 0.2)


## Quick squash-and-stretch "pop" (used when plants grow, buying, etc.).
static func pop(item: Node2D, strength: float = 0.15) -> void:
	if not is_instance_valid(item):
		return
	var tween := item.create_tween()
	tween.tween_property(item, "scale", Vector2(1.0 + strength, 1.0 - strength), 0.08)
	tween.tween_property(item, "scale", Vector2(1.0 - strength * 0.5, 1.0 + strength * 0.5), 0.08)
	tween.tween_property(item, "scale", Vector2.ONE, 0.1)


## "+4 wood" style text that floats up from a world position and fades.
static func float_text(parent: Node, world_pos: Vector2, text: String, color: Color = Color.WHITE) -> void:
	if not is_instance_valid(parent):
		return
	var label := Label.new()
	label.text = text
	label.z_as_relative = false
	label.z_index = 70
	label.add_theme_font_size_override("font_size", 14)
	label.add_theme_color_override("font_color", color)
	label.add_theme_color_override("font_outline_color", Color.BLACK)
	label.add_theme_constant_override("outline_size", 4)
	parent.add_child(label)
	label.global_position = world_pos + Vector2(-20, -70)
	var tween := label.create_tween()
	tween.set_parallel(true)
	tween.tween_property(label, "global_position:y", label.global_position.y - 30.0, 1.0)
	tween.tween_property(label, "modulate:a", 0.0, 1.0).set_delay(0.4)
	tween.chain().tween_callback(label.queue_free)
