class_name GunFx
extends RefCounted
## v0.7 (G1 Guns): gun effects. Static and autoload-free like Fx, so anyone may
## call them (armed villagers, turrets, raiders):
##   GunFx.muzzle_flash(parent, muzzle_pos, dir, &"small" | &"big" | &"rocket", scale)
##   GunFx.impact(parent, pos, surface, dir, strength)   # sparks / splinters / dust
##   GunFx.smoke_puff(parent, pos, dir, amount)          # gun smoke, rocket back blast
##   GunFx.explosion(parent, pos, radius)                # fireball + smoke + light + ring + scorch
## GunWorldFx draws an explosion for EVERY Events.explosion, so emit the event
## instead of calling explosion() yourself.
## Art: tools/render_guns.py (assets/sprites/weapons/hd/fx/). Glowing parts use
## add_unshaded.tres (additive, ignores the night tint and lights).

const ADD := preload("res://scenes/combat/fx/add_unshaded.tres")
const UNSHADED := preload("res://scenes/combat/fx/unshaded.tres")
const TEX_FLASH := {
	&"small": preload("res://assets/sprites/weapons/hd/fx/flash_small.png"),
	&"big": preload("res://assets/sprites/weapons/hd/fx/flash_big.png"),
	&"rocket": preload("res://assets/sprites/weapons/hd/fx/flash_rocket.png"),
}
const FLASH_FRAMES := 3
const TEX_FIRE := preload("res://assets/sprites/weapons/hd/fx/explosion_fire.png")
const TEX_SMOKE := preload("res://assets/sprites/weapons/hd/fx/explosion_smoke.png")
const TEX_SCORCH := preload("res://assets/sprites/weapons/hd/fx/scorch.png")
const TEX_LIGHT := preload("res://assets/sprites/fx/light.png")
const TEX_SOFT := preload("res://assets/sprites/fx/soft_circle.png")
const TEX_PUFF := preload("res://assets/sprites/fx/puff.png")
const TEX_SPARK := preload("res://assets/sprites/fx/spark.png")
const TEX_DOT := preload("res://assets/sprites/fx/dot.png")
const TEX_PETAL := preload("res://assets/sprites/fx/petal.png")
## Explosion sheets: frames, frame size and the blast centre inside a frame
## (EXPLOSION_* in tools/render_guns.py).
const EXPLOSION_FRAMES := 12
const EXPLOSION_ANCHOR := Vector2(160, 250)
const EXPLOSION_SEC := 1.2
## Blast radius the explosion art is drawn for (rocket: 130 px), and how much
## bigger than 0.5 (2x art) it's shown at that radius.
const EXPLOSION_ART_RADIUS := 130.0
const EXPLOSION_ART_SCALE := 1.25

## Particle presets (like Fx.BURSTS): sprays go along `dir` (+ spread).
const SPRAYS := {
	&"sparks": {"tex": "spark", "amount": 7, "life": 0.22, "speed": [180.0, 420.0], "spread": 55.0,
		"scale": [0.25, 0.5], "colors": [Color(1, 1, 0.85), Color(1, 0.6, 0.2, 0)], "additive": true, "align": true, "damping": 600.0},
	&"spores": {"tex": "puff", "amount": 5, "life": 0.45, "speed": [40.0, 140.0], "spread": 70.0, "gravity": Vector2(0, -20),
		"scale": [0.1, 0.22], "colors": [Color(0.98, 0.95, 0.75, 0.9), Color(0.75, 0.95, 0.55, 0)], "damping": 200.0},
	&"splinters": {"tex": "petal", "amount": 6, "life": 0.6, "speed": [120.0, 260.0], "spread": 60.0, "gravity": Vector2(0, 600),
		"scale": [0.18, 0.32], "colors": [Color(0.82, 0.6, 0.36), Color(0.6, 0.42, 0.24, 0)], "spin": 900.0},
	&"dirt": {"tex": "dot", "amount": 6, "life": 0.45, "speed": [70.0, 170.0], "spread": 50.0, "gravity": Vector2(0, 560),
		"scale": [0.08, 0.16], "colors": [Color(0.5, 0.4, 0.28), Color(0.45, 0.36, 0.25, 0)]},
	&"dust": {"tex": "puff", "amount": 3, "life": 0.5, "speed": [20.0, 60.0], "spread": 90.0, "gravity": Vector2(0, -25),
		"scale": [0.14, 0.26], "colors": [Color(0.9, 0.84, 0.7, 0.7), Color(0.88, 0.82, 0.72, 0)], "damping": 80.0},
	&"smoke": {"tex": "puff", "amount": 6, "life": 0.8, "speed": [30.0, 110.0], "spread": 25.0, "gravity": Vector2(0, -40),
		"scale": [0.16, 0.36], "colors": [Color(0.86, 0.86, 0.84, 0.55), Color(0.7, 0.7, 0.72, 0)], "damping": 140.0},
}

static var _grow_curve: Curve
## Own cheap random stream for looks (never the global RNG, so tests that pin
## randomness stay pinned).
static var _rand_n: int = 0


## 0..1 from GunFx's own sequence (golden-ratio hash, good enough for looks).
static func rand01() -> float:
	_rand_n += 1
	var x := float((_rand_n * 2654435761) % 4294967296) / 4294967296.0
	return fposmod(x + float(_rand_n) * 0.6180339887, 1.0)


static func rand_range(from: float, to: float) -> float:
	return lerpf(from, to, rand01())


## A one-shot muzzle flash sprite (pointing along `dir`) for any shooter.
## (The player keeps its own flash node; this is for villagers, turrets, raiders.)
static func muzzle_flash(parent: Node, world_pos: Vector2, dir: Vector2, kind: StringName = &"small", size: float = 1.0) -> void:
	if not is_instance_valid(parent):
		return
	var s := Sprite2D.new()
	setup_flash_sprite(s, kind, int(rand01() * FLASH_FRAMES) % FLASH_FRAMES, size)
	s.z_as_relative = false
	s.z_index = Fx.FX_Z
	parent.add_child(s)
	s.global_position = world_pos
	s.rotation = dir.angle()
	var tween := s.create_tween()
	tween.tween_property(s, "modulate:a", 0.0, 0.07).set_delay(0.03)
	tween.tween_callback(s.queue_free)


## Configures a Sprite2D as a muzzle flash frame (muzzle at the node origin).
static func setup_flash_sprite(s: Sprite2D, kind: StringName, frame: int, size: float) -> void:
	var tex: Texture2D = TEX_FLASH.get(kind, TEX_FLASH[&"small"])
	s.texture = tex
	s.hframes = FLASH_FRAMES
	s.frame = clampi(frame, 0, FLASH_FRAMES - 1)
	s.centered = false
	s.offset = Vector2(-2.0, -tex.get_height() / 2.0)
	s.scale = Vector2.ONE * 0.5 * size
	s.material = ADD


## Bullet impact: surface &"flesh" | &"wood" | &"ground" | &"shield". `dir` = the
## bullet's flight direction (debris flies back toward the shooter).
## strength ~0.5 (pellets, SMG) .. 1.5 (rifle slug, crits).
static func impact(parent: Node, world_pos: Vector2, surface: StringName, dir: Vector2, strength: float = 1.0) -> void:
	if not is_instance_valid(parent):
		return
	var back := -dir if dir.length() > 0.01 else Vector2.UP
	match surface:
		&"flesh":
			spray(parent, world_pos, &"spores", back, strength)
			_flash(parent, world_pos, 18.0 * strength, Color(1, 0.95, 0.8, 0.8), 0.08)
		&"wood":
			spray(parent, world_pos, &"splinters", back, strength)
			spray(parent, world_pos, &"sparks", back, strength * 0.6)
			spray(parent, world_pos, &"dust", back, strength)
			_flash(parent, world_pos, 20.0 * strength, Color(1, 0.85, 0.5, 0.9), 0.07)
		&"shield":
			spray(parent, world_pos, &"sparks", back, strength * 1.6)
			_flash(parent, world_pos, 26.0 * strength, Color(0.8, 0.9, 1, 0.9), 0.09)
		_:
			spray(parent, world_pos, &"dirt", (back + Vector2.UP * 1.5).normalized(), strength)
			spray(parent, world_pos, &"dust", Vector2.UP, strength)


## Gun smoke drifting from a muzzle (shotgun, rifle) or a rocket's back blast.
static func smoke_puff(parent: Node, world_pos: Vector2, dir: Vector2, amount: float = 1.0) -> void:
	spray(parent, world_pos, &"smoke", dir, amount)


## The big one: fireball + smoke sheets, a light flash, a shock ring, debris,
## a scorch mark and screen shake. Drawn for every Events.explosion by GunWorldFx.
static func explosion(parent: Node, world_pos: Vector2, radius: float) -> void:
	if not is_instance_valid(parent):
		return
	var k := clampf(radius / EXPLOSION_ART_RADIUS, 0.35, 1.8)
	var smoke := _sheet_sprite(TEX_SMOKE, k)
	smoke.z_index = Fx.FX_Z - 1
	var fire := _sheet_sprite(TEX_FIRE, k)
	fire.material = UNSHADED
	fire.z_index = Fx.FX_Z
	parent.add_child(smoke)
	parent.add_child(fire)
	smoke.global_position = world_pos
	fire.global_position = world_pos
	var set_frame := func(v: float) -> void:
		var f := mini(EXPLOSION_FRAMES - 1, int(v))
		smoke.frame = f
		if is_instance_valid(fire):
			fire.frame = f
	var tween := smoke.create_tween()
	tween.tween_method(set_frame, 0.0, float(EXPLOSION_FRAMES), EXPLOSION_SEC)
	tween.tween_callback(fire.queue_free)
	tween.tween_callback(smoke.queue_free)
	# Light flash (one PointLight2D for half a second: mind the 16-lights limit).
	var light := PointLight2D.new()
	light.texture = TEX_LIGHT
	light.color = Color(1.0, 0.62, 0.3)
	light.texture_scale = 2.2 * k
	light.energy = 2.6
	parent.add_child(light)
	light.global_position = world_pos + Vector2(0, -30) * k
	var lt := light.create_tween()
	lt.tween_property(light, "energy", 0.0, 0.5).set_ease(Tween.EASE_IN)
	lt.tween_callback(light.queue_free)
	Fx.ground_ring(parent, world_pos, radius, Color(1.0, 0.62, 0.28), 0.38, 12.0 * k)
	Fx.burst(parent, world_pos + Vector2(0, -16), &"debris", Color.WHITE, k)
	Fx.burst(parent, world_pos + Vector2(0, -30), &"embers", Color.WHITE, 1.2 * k)
	_scorch(parent, world_pos, k)
	# Shake by distance to the camera; a quick white-orange screen flash for big ones.
	var falloff := 1.0
	var vp := parent.get_viewport()
	var cam := vp.get_camera_2d() if vp else null
	if cam:
		falloff = clampf(1.0 - cam.get_screen_center_position().distance_to(world_pos) / 900.0, 0.15, 1.0)
	Fx.shake(0.6 * k * falloff)
	if radius >= 90.0 and falloff > 0.5:
		Fx.flash(Color(1.0, 0.85, 0.6), 0.14 * falloff, 0.22)


static func _sheet_sprite(tex: Texture2D, k: float) -> Sprite2D:
	var s := Sprite2D.new()
	s.texture = tex
	s.hframes = EXPLOSION_FRAMES
	s.centered = false
	s.offset = -EXPLOSION_ANCHOR
	s.scale = Vector2.ONE * 0.5 * k * EXPLOSION_ART_SCALE
	s.z_as_relative = false
	return s


static func _scorch(parent: Node, world_pos: Vector2, k: float) -> void:
	var s := Sprite2D.new()
	s.texture = TEX_SCORCH
	s.z_as_relative = false
	s.z_index = -8
	s.scale = Vector2.ONE * 0.5 * k * 1.2
	s.rotation = rand_range(-0.15, 0.15)
	s.modulate.a = 0.0
	parent.add_child(s)
	s.global_position = world_pos
	var tween := s.create_tween()
	tween.tween_property(s, "modulate:a", 0.9, 0.12)
	tween.tween_property(s, "modulate:a", 0.0, 2.0).set_delay(GameConfig.GUN_SCORCH_SEC)
	tween.tween_callback(s.queue_free)


static func _flash(parent: Node, world_pos: Vector2, size: float, color: Color, seconds: float) -> void:
	var s := Sprite2D.new()
	s.texture = TEX_SOFT
	s.material = ADD
	s.z_as_relative = false
	s.z_index = Fx.FX_Z + 1
	s.modulate = color
	parent.add_child(s)
	s.global_position = world_pos
	var base := size / 64.0
	s.scale = Vector2.ONE * base * 0.4
	var tween := s.create_tween().set_parallel(true)
	tween.tween_property(s, "scale", Vector2.ONE * base, seconds).set_ease(Tween.EASE_OUT)
	tween.tween_property(s, "modulate:a", 0.0, seconds).set_ease(Tween.EASE_IN)
	tween.chain().tween_callback(s.queue_free)


## One-shot particle spray (SPRAYS preset) going along `dir`.
static func spray(parent: Node, world_pos: Vector2, kind: StringName, dir: Vector2, amount_scale: float = 1.0) -> void:
	if not is_instance_valid(parent) or not SPRAYS.has(kind):
		return
	var cfg: Dictionary = SPRAYS[kind]
	var p := CPUParticles2D.new()
	p.one_shot = true
	p.explosiveness = 0.95
	p.amount = maxi(1, roundi(cfg.amount * amount_scale))
	p.lifetime = cfg.life
	p.texture = _texture(cfg.tex)
	p.local_coords = false
	p.direction = dir.normalized() if dir.length() > 0.01 else Vector2.UP
	p.spread = cfg.spread
	p.gravity = cfg.get("gravity", Vector2.ZERO)
	p.initial_velocity_min = cfg.speed[0]
	p.initial_velocity_max = cfg.speed[1]
	p.scale_amount_min = cfg.scale[0]
	p.scale_amount_max = cfg.scale[1]
	p.damping_min = cfg.get("damping", 0.0) * 0.6
	p.damping_max = cfg.get("damping", 0.0)
	if cfg.has("spin"):
		p.angular_velocity_min = -float(cfg.spin)
		p.angular_velocity_max = float(cfg.spin)
		p.angle_min = 0.0
		p.angle_max = 360.0
	p.particle_flag_align_y = cfg.get("align", false)
	if kind == &"smoke" or kind == &"spores" or kind == &"dust":
		p.scale_amount_curve = _get_grow_curve()
	var grad := Gradient.new()
	grad.set_color(0, cfg.colors[0])
	grad.set_color(1, cfg.colors[1])
	p.color_ramp = grad
	if cfg.get("additive", false):
		p.material = ADD
	p.z_as_relative = false
	p.z_index = Fx.FX_Z
	parent.add_child(p)
	p.global_position = world_pos
	p.emitting = true
	p.finished.connect(p.queue_free)


static func _texture(id: String) -> Texture2D:
	match id:
		"spark": return TEX_SPARK
		"petal": return TEX_PETAL
		"puff": return TEX_PUFF
		"dot": return TEX_DOT
	return TEX_SOFT


## Puffs that grow as they fade (smoke).
static func _get_grow_curve() -> Curve:
	if _grow_curve == null:
		_grow_curve = Curve.new()
		_grow_curve.add_point(Vector2(0.0, 0.5))
		_grow_curve.add_point(Vector2(1.0, 1.0))
	return _grow_curve


## GunWorldFx calls this at exit so no Curve is left alive (ObjectDB leak warning).
static func clear_caches() -> void:
	_grow_curve = null
