class_name NightGlow
extends Sprite2D
## Lit windows, lanterns and glowing caps on top of a pre-rendered sprite
## (`<name>_glow.png` from tools/render_buildings.py, same canvas as the sprite).
## Drawn additively and unshaded; fades in with TimeManager.get_darkness() and
## cancels the night CanvasModulate so the light keeps its warm colour.
## Hang it under the Sprite2D it belongs to (same offset, scale inherited), so
## pops and wobbles move it too, while hit flashes (self_modulate) don't.

## Brightness in full daylight (0 = invisible by day).
@export var day_alpha: float = 0.0
@export var strength: float = 1.0
## 0 = steady, 0.15 = candle-like.
@export var flicker: float = 0.0
## Switched off by its owner (house destroyed, hut not built...).
@export var lit: bool = true

static var _additive: CanvasItemMaterial = null
static var _tint_ref: WeakRef = null
static var _tint_retry_frame: int = -1000

var _t: float = 0.0


func _ready() -> void:
	if _additive == null:
		_additive = CanvasItemMaterial.new()
		_additive.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
		_additive.light_mode = CanvasItemMaterial.LIGHT_MODE_UNSHADED
	material = _additive
	_t = float(hash(get_path())) * 0.001
	_update(0.0)


func _process(delta: float) -> void:
	_update(delta)


func _update(delta: float) -> void:
	_t += delta
	var a := lerpf(day_alpha, 1.0, TimeManager.get_darkness()) * strength if lit else 0.0
	if flicker > 0.0 and a > 0.0:
		a *= 1.0 + flicker * (sin(_t * 11.0) * 0.55 + sin(_t * 6.7) * 0.3 + sin(_t * 23.0) * 0.15)
	visible = a > 0.01
	if not visible:
		return
	var tint := canvas_tint(self)
	modulate = Color(1.0 / maxf(tint.r, 0.2), 1.0 / maxf(tint.g, 0.2), 1.0 / maxf(tint.b, 0.2), clampf(a, 0.0, 1.0))


## Colour of the CanvasModulate (night tint) above `from`, WHITE if there is none.
static func canvas_tint(from: Node) -> Color:
	var cm: CanvasModulate = _tint_ref.get_ref() as CanvasModulate if _tint_ref else null
	if cm == null or not cm.is_inside_tree():
		cm = null
		var frame := Engine.get_process_frames()
		if frame - _tint_retry_frame < 30:
			return Color.WHITE
		_tint_retry_frame = frame
		var n := from.get_parent()
		while n != null and cm == null:
			for c in n.get_children():
				if c is CanvasModulate:
					cm = c
					break
			n = n.get_parent()
		_tint_ref = weakref(cm) if cm else null
	if cm == null or not cm.visible:
		return Color.WHITE
	return cm.color
