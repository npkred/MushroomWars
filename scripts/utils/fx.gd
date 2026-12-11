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
