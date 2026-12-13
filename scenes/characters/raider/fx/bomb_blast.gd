extends Node2D
## v0.7 (G2): a cartoon bomb explosion (bombers, dropped bombs). A white-hot
## flash, a ball of ink-outlined fire puffs that bulges out and rises, turning
## to dark smoke, flying debris and embers, a shock ring racing over the ground
## and a scorch mark that stays a few seconds. Purely visual: the damage is done
## by whoever spawned it (Raider.blast_red_side / Combat.blast).
## Sits on the ground point inside Overworld/YSort (y-sorts with everything).

const PUFF := preload("res://assets/sprites/fx/puff.png")
const SOFT := preload("res://assets/sprites/fx/soft_circle.png")
const LIFE := 1.5
const FIRE_PUFFS := 16
const DEBRIS := 10

## Blast radius (px): the fireball and rings scale with it.
var radius: float = 95.0
var _t: float = 0.0
var _seed: Array[float] = []
var _glow: Node2D


func _ready() -> void:
	z_index = 3
	for i in 96:
		_seed.append(randf())
	_glow = Node2D.new()
	_glow.material = MayhemFx.unshaded_material(true)
	_glow.draw.connect(_draw_glow)
	add_child(_glow)
	MayhemFx.make_unshaded(self)
	var parent := get_parent()
	var at := global_position
	_add_scorch(parent, at)
	Fx.burst(parent, at + Vector2(0, -24), &"debris", Color.WHITE, 1.6)
	Fx.burst(parent, at + Vector2(0, -30), &"embers", Color(1.0, 0.7, 0.3), 2.0)
	Fx.burst(parent, at, &"ground_dust", Color(0.85, 0.75, 0.6), 1.6)
	Fx.ground_ring(parent, at, radius * 1.1, Color(1.0, 0.75, 0.35, 0.95), 0.4, 14.0)
	Fx.ground_ring(parent, at, radius * 0.65, Color(1.0, 1.0, 0.8, 0.9), 0.26, 9.0)
	MayhemFx.impact_flash(parent, at + Vector2(0, -30), radius * 2.6, Color(1.0, 0.9, 0.7), 0.3)
	Fx.shake(0.65)


## A dark blot on the ground under the blast (fades out after a few seconds).
func _add_scorch(parent: Node, at: Vector2) -> void:
	var scorch := Node2D.new()
	scorch.name = "Scorch"
	scorch.z_index = -8
	scorch.z_as_relative = false
	var r := radius * 0.55
	var seeds := _seed.slice(60, 72)
	scorch.draw.connect(func() -> void:
		scorch.draw_set_transform(Vector2.ZERO, 0.0, Vector2(1.0, 0.45))
		scorch.draw_texture_rect(SOFT, Rect2(Vector2(-r, -r) * 1.3, Vector2(r, r) * 2.6), false, Color(0.05, 0.03, 0.02, 0.55))
		for i in seeds.size():
			var a: float = float(i) / seeds.size() * TAU
			var p: Vector2 = Vector2.from_angle(a) * r * (0.55 + 0.45 * float(seeds[i]))
			var s: float = r * (0.35 + 0.3 * float(seeds[(i + 3) % seeds.size()]))
			scorch.draw_texture_rect(SOFT, Rect2(p - Vector2(s, s) * 0.5, Vector2(s, s)), false, Color(0.06, 0.04, 0.03, 0.5)))
	parent.add_child(scorch)
	scorch.global_position = at
	var tween := scorch.create_tween()
	tween.tween_interval(3.5)
	tween.tween_property(scorch, "modulate:a", 0.0, 2.0)
	tween.tween_callback(scorch.queue_free)


func _process(delta: float) -> void:
	_t += delta
	modulate = MayhemFx.unlit(0.9)
	modulate.a = clampf((LIFE - _t) / 0.5, 0.0, 1.0)
	queue_redraw()
	_glow.queue_redraw()
	if _t >= LIFE:
		queue_free()


func _draw() -> void:
	var grow := 1.0 - pow(1.0 - clampf(_t / 0.22, 0.0, 1.0), 3.0)
	var age := clampf(_t / LIFE, 0.0, 1.0)
	var rise := -46.0 * age - 28.0
	var ball := radius * 0.8 * (0.35 + 0.65 * grow)
	# Puffs as [position, size, color]; drawn twice (ink outline pass, then fill)
	# like the other cartoon clouds in the game.
	var puffs: Array = []
	# Smoke: a column rising out of the fireball as it burns out.
	var smoke_k := clampf((_t - 0.15) / 0.5, 0.0, 1.0)
	if smoke_k > 0.0:
		for i in 9:
			var a := float(i) / 9.0 * TAU + _seed[i] * 0.6
			var p := Vector2(cos(a) * ball * 0.7, sin(a) * ball * 0.4 + rise - 26.0 * smoke_k - 10.0)
			var c := Color(0.2, 0.18, 0.2).lerp(Color(0.36, 0.34, 0.37), _seed[i + 9])
			puffs.append([p, ball * (0.75 + 0.35 * _seed[i + 18]) * smoke_k, c])
		for i in 5:
			var k := float(i + 1) / 5.0
			var p := Vector2(sin(_t * 3.0 + i) * 8.0, rise - ball * 0.5 - radius * 1.1 * k * smoke_k)
			puffs.append([p, ball * lerpf(0.75, 0.5, k) * smoke_k, Color(0.27, 0.25, 0.28).lerp(Color(0.4, 0.38, 0.4), k)])
	# The fireball: hot centre, puffs around it, colours cooling with age.
	for i in FIRE_PUFFS:
		var a := float(i) / FIRE_PUFFS * TAU + _seed[i + 27] * 0.5
		var out := ball * (0.55 + 0.35 * _seed[i + 43])
		var p := Vector2(cos(a) * out, sin(a) * out * 0.62 + rise)
		var heat := clampf(1.0 - age * 1.6 - _seed[i + 59] * 0.25, 0.0, 1.0)
		puffs.append([p, ball * (0.62 + 0.3 * _seed[i + 75]) * (1.0 - 0.35 * age), _fire(heat)])
	puffs.append([Vector2(0, rise), ball * 1.3 * (1.0 - 0.3 * age), _fire(clampf(1.2 - age * 1.5, 0.0, 1.0))])
	var ink := Color(0.07, 0.04, 0.03, 0.92)
	for puff in puffs:
		var size: float = puff[1] * 1.14
		draw_texture_rect(PUFF, Rect2(puff[0] - Vector2(size, size) * 0.5, Vector2(size, size)), false, ink)
	for puff in puffs:
		var size: float = puff[1]
		draw_texture_rect(PUFF, Rect2(puff[0] - Vector2(size, size) * 0.5, Vector2(size, size)), false, puff[2])
	# Hot highlights up-left.
	var hot := clampf(1.0 - age * 1.8, 0.0, 1.0)
	if hot > 0.0:
		for i in 4:
			var p := Vector2(-ball * 0.25 + (_seed[i + 80] - 0.5) * ball * 0.5, rise - ball * 0.2 + (_seed[i + 84] - 0.5) * ball * 0.3)
			var size := ball * 0.4
			draw_texture_rect(PUFF, Rect2(p - Vector2(size, size) * 0.5, Vector2(size, size)), false, Color(1.0, 1.0, 0.85, 0.7 * hot))
	# Debris chunks (planks, dirt) flying out and falling back.
	for i in DEBRIS:
		var a := lerpf(-PI * 0.92, -PI * 0.08, _seed[78 + i])
		var speed := radius * (2.6 + 2.2 * _seed[(i * 7) % 60])
		var v := Vector2.from_angle(a) * speed
		var tt := minf(_t, 1.1)
		var p := Vector2(v.x * tt, -20.0 + v.y * tt + 0.5 * 980.0 * tt * tt)
		if p.y > 6.0:
			p.y = 6.0
		var fade := clampf((LIFE - _t) / 0.5, 0.0, 1.0)
		var size := 3.0 + 3.5 * _seed[(i * 11) % 60]
		var rot := _t * (8.0 + 10.0 * _seed[(i * 5) % 60]) * (1.0 if i % 2 == 0 else -1.0)
		draw_set_transform(p, rot)
		draw_rect(Rect2(Vector2(-size, -size * 0.6) - Vector2(1.5, 1.5), Vector2(size * 2.0, size * 1.2) + Vector2(3, 3)), Color(ink, fade))
		var chunk := Color(0.45, 0.3, 0.18) if i % 3 else Color(0.32, 0.3, 0.3)
		draw_rect(Rect2(Vector2(-size, -size * 0.6), Vector2(size * 2.0, size * 1.2)), Color(chunk, fade))
	draw_set_transform(Vector2.ZERO)


## White-hot -> yellow -> orange -> red -> soot, by heat 1 -> 0.
func _fire(heat: float) -> Color:
	if heat > 0.75:
		return Color(1.0, 0.97, 0.78).lerp(Color(1.0, 0.86, 0.3), (1.0 - heat) / 0.25)
	if heat > 0.45:
		return Color(1.0, 0.86, 0.3).lerp(Color(1.0, 0.5, 0.12), (0.75 - heat) / 0.3)
	if heat > 0.15:
		return Color(1.0, 0.5, 0.12).lerp(Color(0.78, 0.2, 0.08), (0.45 - heat) / 0.3)
	return Color(0.78, 0.2, 0.08).lerp(Color(0.25, 0.2, 0.2), (0.15 - heat) / 0.15)


func _draw_glow() -> void:
	var hot := clampf(1.0 - _t / 0.4, 0.0, 1.0)
	var s := radius * (1.4 + 1.2 * (1.0 - hot))
	_glow.draw_texture_rect(SOFT, Rect2(Vector2(-s, -s * 0.7 - 30.0), Vector2(s, s * 0.7) * 2.0), false, Color(1.0, 0.75, 0.4, 0.75 * hot))
	var g := clampf(1.0 - _t / LIFE, 0.0, 1.0)
	var gs := radius * 0.9
	_glow.draw_texture_rect(SOFT, Rect2(Vector2(-gs, -gs * 0.6 - 40.0 * (_t / LIFE) - 26.0), Vector2(gs * 2.0, gs * 1.2)), false, Color(1.0, 0.45, 0.15, 0.5 * g))
