extends CanvasLayer
## Full-screen overlay between the world and the HUD (assets/shaders/vignette.gdshader):
## soft dark corners (stronger at night), a red pulse when you get hurt and a
## red rim under the blood moon.

const VIGNETTE_SHADER := preload("res://assets/shaders/vignette.gdshader")
const DAY_STRENGTH := 0.18
const NIGHT_STRENGTH := 0.45

var _mat: ShaderMaterial
var _hurt: float = 0.0


func _ready() -> void:
	layer = 2
	var rect := ColorRect.new()
	rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_mat = ShaderMaterial.new()
	_mat.shader = VIGNETTE_SHADER
	rect.material = _mat
	add_child(rect)
	Events.player_hurt.connect(func(_a: int) -> void: _hurt = 1.0)


func _process(delta: float) -> void:
	_hurt = maxf(0.0, _hurt - delta * 2.2)
	var dark := TimeManager.get_darkness()
	var player = get_tree().get_first_node_in_group("player")
	if player and player.current_interior:
		dark = 0.3
	_mat.set_shader_parameter("strength", lerpf(DAY_STRENGTH, NIGHT_STRENGTH, dark))
	_mat.set_shader_parameter("hurt", _hurt * _hurt)
	_mat.set_shader_parameter("blood", 1.0 if GameState.is_blood_moon() else 0.0)
