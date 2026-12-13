class_name NightLight
extends PointLight2D
## A light that only shines in the dark (lantern, windows, lamp posts).
## Its energy follows TimeManager.get_darkness(), so it fades in at dusk and
## out at dawn. Optional flicker for flames. The light texture is a soft
## radial gradient (assets/sprites/fx/light.png); size it with texture_scale.

const LIGHT_TEXTURE := preload("res://assets/sprites/fx/light.png")

@export var base_energy: float = 1.0
## 0 = steady, 0.15 = candle-like.
@export var flicker: float = 0.0
## Also shine (dimly) in daylight.
@export var day_energy: float = 0.0

var _t: float = 0.0


func _ready() -> void:
	if texture == null:
		texture = LIGHT_TEXTURE
	_t = randf() * 10.0
	_update(0.0)


func _process(delta: float) -> void:
	_update(delta)


func _update(delta: float) -> void:
	_t += delta
	var dark := TimeManager.get_darkness()
	var e := lerpf(day_energy, base_energy, dark)
	if flicker > 0.0:
		e *= 1.0 + flicker * (sin(_t * 13.0) * 0.5 + sin(_t * 7.3) * 0.35 + sin(_t * 23.0) * 0.15)
	energy = e
	enabled = e > 0.01
