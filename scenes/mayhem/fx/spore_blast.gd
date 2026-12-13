extends Node2D
## Spore Bomb blast (v0.6, stream B3): a cartoon mushroom cloud. A white-hot
## flash, a stem of smoke rising, a rolling cap on top, spores raining down,
## a ring racing over the ground. Purely visual (Combat.blast() does the damage).

const PUFF := preload("res://assets/sprites/fx/puff.png")
const SOFT := preload("res://assets/sprites/fx/soft_circle.png")
const LIFE := 2.0
const STEM_PUFFS := 9
const CAP_PUFFS := 16

var radius: float = 230.0
var _t: float = 0.0
var _seed: Array[float] = []
var _glow_mat: CanvasItemMaterial
var _glow: Node2D


func _ready() -> void:
	z_index = 3
	for i in 64:
		_seed.append(randf())
	_glow = Node2D.new()
	_glow_mat = CanvasItemMaterial.new()
	_glow_mat.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	_glow.material = _glow_mat
	_glow.draw.connect(_draw_glow)
	add_child(_glow)
	MayhemFx.make_unshaded(self)
	var parent := get_parent()
	Fx.burst(parent, global_position + Vector2(0, -20), &"spores", Color.WHITE, 2.2)
	Fx.burst(parent, global_position, &"ground_dust", Color(0.8, 1.0, 0.7), 1.3)
	Fx.burst(parent, global_position + Vector2(0, -30), &"spores", Color(1.0, 0.8, 1.0), 1.2)
	Fx.ground_ring(parent, global_position, radius, Color(0.6, 1.0, 0.35, 0.9), 0.45, 16.0)
	Fx.ground_ring(parent, global_position, radius * 0.6, Color(1.0, 1.0, 0.7, 0.9), 0.3, 10.0)


func _process(delta: float) -> void:
	_t += delta
	modulate = MayhemFx.unlit(0.8)
	modulate.a = clampf((LIFE - _t) / 0.6, 0.0, 1.0)
	queue_redraw()
	_glow.queue_redraw()
	if _t >= LIFE:
		queue_free()


func _draw() -> void:
	var rise := 1.0 - pow(1.0 - clampf(_t / 0.7, 0.0, 1.0), 3.0)
	var top := -170.0 * rise
	var age := clampf(_t / LIFE, 0.0, 1.0)
	# Toxic green going spore-purple as it drifts.
	var smoke := Color(0.72, 1.0, 0.42).lerp(Color(0.78, 0.55, 0.95), age)
	var shade := smoke.darkened(0.22)
	# Puffs as [position, size, color]: drawn twice, an ink outline pass then
	# the fill, so the cloud matches the game's thick-outlined cartoon look.
	var puffs: Array = []
	# Fillers first (under the rings) so the rings' hollow middles don't show
	# the ink pass through.
	for x in [-0.5, 0.0, 0.5]:
		puffs.append([Vector2(x * (36.0 + 70.0 * rise), -8.0), (36.0 + 70.0 * rise) * 0.9, shade])
	for i in 12:
		var a := float(i) / 12.0 * TAU + _seed[i] * 0.4
		var r := 36.0 + 70.0 * rise
		var p := Vector2(cos(a) * r, sin(a) * r * 0.3 - 8.0)
		puffs.append([p, (54.0 + 26.0 * _seed[i + 7]) * (0.6 + 0.4 * rise), shade])
	for i in STEM_PUFFS:
		var k := float(i) / (STEM_PUFFS - 1)
		var p := Vector2(sin(_t * 4.0 + i) * 6.0, top * k)
		puffs.append([p, lerpf(54.0, 38.0, k) * (0.6 + 0.4 * rise), shade.lerp(smoke, k)])
	var cap_r := 35.0 + 80.0 * rise
	for x in [-0.5, 0.0, 0.5]:
		puffs.append([Vector2(x * cap_r, top - 20.0), cap_r * 0.9, smoke.lerp(shade, 0.3)])
	for i in CAP_PUFFS:
		var a := float(i) / CAP_PUFFS * TAU + _t * 1.6
		var p := Vector2(cos(a) * cap_r, top - 20.0 + sin(a) * cap_r * 0.42)
		var front := sin(a) * 0.5 + 0.5
		puffs.append([p, (56.0 + 26.0 * _seed[i + 20]) * (0.5 + 0.5 * rise), smoke.lerp(shade, 0.6 * front)])
	var crown := 70.0 * (0.5 + 0.5 * rise)
	puffs.append([Vector2(0, top - 40.0), crown * 2.0, smoke.lightened(0.15)])
	var ink := Color(0.06, 0.05, 0.08, 0.9)
	for puff in puffs:
		var size: float = puff[1] * 1.14
		draw_texture_rect(PUFF, Rect2(puff[0] - Vector2(size, size) * 0.5, Vector2(size, size)), false, ink)
	for puff in puffs:
		var size: float = puff[1]
		draw_texture_rect(PUFF, Rect2(puff[0] - Vector2(size, size) * 0.5, Vector2(size, size)), false, puff[2])
	# Highlights up-left on the cap.
	for i in 5:
		var a := float(i) / 5.0 * TAU + _t * 1.6
		var p := Vector2(cos(a) * cap_r * 0.6 - 12.0, top - 34.0 + sin(a) * cap_r * 0.25)
		var size := 30.0 * (0.5 + 0.5 * rise)
		draw_texture_rect(PUFF, Rect2(p - Vector2(size, size) * 0.5, Vector2(size, size)), false, Color(smoke.lightened(0.45), 0.55))
	# Spores drifting down out of the cap.
	for i in 22:
		var a := _seed[30 + i] * TAU
		var fall := fmod(_t * (24.0 + 30.0 * _seed[i]) + _seed[i + 40] * 120.0, 150.0)
		var p := Vector2(cos(a) * cap_r * (0.4 + 0.7 * _seed[i + 8]), top - 10.0 + fall * rise)
		var spore := Color(0.95, 0.45, 1.0) if i % 3 else Color(1.0, 1.0, 0.6)
		draw_circle(p, 2.5 + 2.0 * _seed[i + 12], Color(spore, 0.9 * (1.0 - fall / 150.0)))


func _draw_glow() -> void:
	# White-hot fireball at first, then a toxic green glow inside the cloud.
	var hot := clampf(1.0 - _t / 0.35, 0.0, 1.0)
	var rise := 1.0 - pow(1.0 - clampf(_t / 0.7, 0.0, 1.0), 3.0)
	var s := 120.0 + 260.0 * (1.0 - hot)
	_glow.draw_texture_rect(SOFT, Rect2(Vector2(-s, -s * 0.8 - 30.0), Vector2(s, s * 0.8) * 2.0), false, Color(1.0, 1.0, 0.85, hot))
	var g := clampf(1.0 - _t / LIFE, 0.0, 1.0)
	var cs := 140.0 * (0.5 + 0.5 * rise)
	_glow.draw_texture_rect(SOFT, Rect2(Vector2(-cs, -170.0 * rise - 40.0 - cs * 0.6), Vector2(cs * 2.0, cs * 1.2)), false, Color(0.5, 1.0, 0.3, 0.45 * g))
