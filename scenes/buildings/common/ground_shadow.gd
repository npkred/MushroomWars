class_name GroundShadow
extends Sprite2D
## Soft contact + sun shadow under a pre-rendered building/tree/lamp
## (`<name>_shadow.png`, centred on the node origin, 2x art shown at 0.5).
## Drawn under everything that stands on the ground (z_index), and lighter at
## night (no sun then, only the contact darkening stays).

const Z := -3

@export var night_alpha: float = 0.6


func _ready() -> void:
	z_index = Z
	centered = true
	_update()


func _process(_delta: float) -> void:
	_update()


func _update() -> void:
	self_modulate.a = lerpf(1.0, night_alpha, TimeManager.get_darkness())
