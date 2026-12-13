class_name Fx
extends RefCounted
## Reusable "juice": tweens, particle bursts, damage numbers, screen shake and
## hit-stop. Static helpers, no node needed.
##
## NOTE: keep this file free of autoload references (GameState, Audio, ...):
## tests name Fx (e.g. Fx.hit_stop_enabled = false) and test scripts compile
## before autoloads exist.

## Tests turn this off so time never slows down under them.
static var hit_stop_enabled: bool = true


## `await Fx.node_timer(self, 3.0)`: a one-shot Timer owned by `node`. Unlike
## get_tree().create_timer() it dies with the node and pauses with it, so a
## respawn never ticks behind the pause menu and nothing is left pending at exit.
static func node_timer(node: Node, seconds: float) -> Signal:
	var timer := Timer.new()
	timer.one_shot = true
	timer.wait_time = maxf(seconds, 0.001)
	timer.timeout.connect(timer.queue_free)
	node.add_child(timer)
	timer.start()
	return timer.timeout

const TITLE_FONT := preload("res://assets/fonts/LilitaOne-Regular.woff2")
const TEX_SOFT := preload("res://assets/sprites/fx/soft_circle.png")
const TEX_DOT := preload("res://assets/sprites/fx/dot.png")
const TEX_SPARK := preload("res://assets/sprites/fx/spark.png")
const TEX_PETAL := preload("res://assets/sprites/fx/petal.png")
const TEX_PUFF := preload("res://assets/sprites/fx/puff.png")
const TEX_TWINKLE := preload("res://assets/sprites/fx/twinkle.png")

## z of effects: above characters (y-sorted, z 0) and plants, below tags/text.
const FX_Z := 50
const TEXT_Z := 70

## Particle burst presets for burst(). Colors are gradients (start -> end).
## additive = glowing (blend add).
const BURSTS := {
	&"hit": {"tex": "spark", "amount": 10, "life": 0.3, "speed": [160.0, 340.0], "spread": 180.0,
		"scale": [0.35, 0.7], "colors": [Color(1, 1, 0.9), Color(1, 0.75, 0.3, 0)], "additive": true, "align": true, "damping": 500.0},
	&"crit": {"tex": "spark", "amount": 22, "life": 0.45, "speed": [260.0, 520.0], "spread": 180.0,
		"scale": [0.5, 1.0], "colors": [Color(1, 1, 1), Color(1, 0.45, 0.15, 0)], "additive": true, "align": true, "damping": 700.0},
	&"dust": {"tex": "puff", "amount": 7, "life": 0.55, "speed": [30.0, 90.0], "spread": 180.0, "gravity": Vector2(0, -30),
		"scale": [0.18, 0.34], "colors": [Color(0.92, 0.86, 0.72, 0.8), Color(0.9, 0.85, 0.75, 0)], "damping": 120.0},
	&"poof": {"tex": "puff", "amount": 16, "life": 0.7, "speed": [60.0, 180.0], "spread": 180.0, "gravity": Vector2(0, -40),
		"scale": [0.35, 0.7], "colors": [Color(1, 1, 1, 0.95), Color(0.85, 0.85, 0.95, 0)], "damping": 200.0},
	&"leaves": {"tex": "petal", "amount": 12, "life": 1.1, "speed": [80.0, 180.0], "spread": 70.0, "direction": Vector2.UP,
		"gravity": Vector2(0, 240), "scale": [0.35, 0.6], "colors": [Color(0.35, 0.75, 0.25), Color(0.25, 0.6, 0.2, 0)], "spin": 400.0},
	&"wood": {"tex": "petal", "amount": 8, "life": 0.7, "speed": [90.0, 200.0], "spread": 60.0, "direction": Vector2.UP,
		"gravity": Vector2(0, 520), "scale": [0.25, 0.45], "colors": [Color(0.8, 0.55, 0.3), Color(0.6, 0.4, 0.2, 0)], "spin": 600.0},
	&"petals": {"tex": "petal", "amount": 12, "life": 0.9, "speed": [70.0, 160.0], "spread": 80.0, "direction": Vector2.UP,
		"gravity": Vector2(0, 260), "scale": [0.3, 0.5], "colors": [Color(1, 0.35, 0.35), Color(1, 0.6, 0.6, 0)], "spin": 500.0},
	&"water": {"tex": "dot", "amount": 10, "life": 0.45, "speed": [60.0, 150.0], "spread": 60.0, "direction": Vector2.UP,
		"gravity": Vector2(0, 600), "scale": [0.12, 0.22], "colors": [Color(0.55, 0.8, 1.0), Color(0.4, 0.7, 1.0, 0)]},
	&"coins": {"tex": "dot", "amount": 10, "life": 0.8, "speed": [140.0, 260.0], "spread": 45.0, "direction": Vector2.UP,
		"gravity": Vector2(0, 700), "scale": [0.2, 0.32], "colors": [Color(1, 0.88, 0.3), Color(1, 0.75, 0.2, 0)]},
	&"golden": {"tex": "twinkle", "amount": 18, "life": 1.0, "speed": [40.0, 160.0], "spread": 180.0, "gravity": Vector2(0, -40),
		"scale": [0.35, 0.8], "colors": [Color(1, 0.95, 0.6), Color(1, 0.8, 0.2, 0)], "additive": true, "spin": 300.0, "damping": 80.0},
	&"sparkle": {"tex": "twinkle", "amount": 10, "life": 0.7, "speed": [30.0, 110.0], "spread": 180.0,
		"scale": [0.3, 0.6], "colors": [Color(1, 1, 1), Color(1, 0.95, 0.6, 0)], "additive": true, "spin": 200.0, "damping": 60.0},
	&"build": {"tex": "puff", "amount": 18, "life": 0.8, "speed": [80.0, 200.0], "spread": 90.0, "direction": Vector2.UP,
		"gravity": Vector2(0, 120), "scale": [0.3, 0.6], "colors": [Color(0.95, 0.88, 0.7, 0.9), Color(0.9, 0.85, 0.75, 0)], "damping": 140.0},
	# v0.6 (B3 mayhem)
	&"spores": {"tex": "puff", "amount": 22, "life": 1.1, "speed": [90.0, 300.0], "spread": 180.0, "gravity": Vector2(0, -25),
		"scale": [0.3, 0.75], "colors": [Color(0.75, 1.0, 0.45, 0.95), Color(0.55, 0.35, 0.8, 0)], "damping": 260.0},
	&"embers": {"tex": "spark", "amount": 14, "life": 0.55, "speed": [60.0, 170.0], "spread": 50.0, "direction": Vector2.UP,
		"gravity": Vector2(0, -120), "scale": [0.25, 0.5], "colors": [Color(1, 0.85, 0.4), Color(1, 0.2, 0.1, 0)], "additive": true, "align": true, "damping": 40.0},
	&"debris": {"tex": "petal", "amount": 16, "life": 0.8, "speed": [140.0, 330.0], "spread": 75.0, "direction": Vector2.UP,
		"gravity": Vector2(0, 900), "scale": [0.3, 0.6], "colors": [Color(0.55, 0.45, 0.35), Color(0.45, 0.38, 0.3, 0)], "spin": 720.0},
	&"ground_dust": {"tex": "puff", "amount": 26, "life": 0.75, "speed": [160.0, 380.0], "spread": 180.0, "gravity": Vector2(0, -20),
		"scale": [0.3, 0.65], "colors": [Color(0.85, 0.78, 0.66, 0.85), Color(0.8, 0.75, 0.7, 0)], "damping": 420.0},
	&"stars": {"tex": "twinkle", "amount": 14, "life": 0.8, "speed": [120.0, 300.0], "spread": 180.0, "gravity": Vector2(0, 260),
		"scale": [0.4, 0.8], "colors": [Color(1, 0.95, 0.5), Color(1, 0.7, 0.2, 0)], "additive": true, "spin": 500.0, "damping": 120.0},
	&"confetti": {"tex": "petal", "amount": 40, "life": 1.6, "speed": [200.0, 520.0], "spread": 70.0, "direction": Vector2.UP,
		"gravity": Vector2(0, 520), "scale": [0.3, 0.55], "colors": [Color(1, 1, 1), Color(1, 1, 1, 0)], "spin": 900.0, "damping": 60.0, "hue": true},
}

static var _shrink_curve: Curve


static func _tree() -> SceneTree:
	return Engine.get_main_loop() as SceneTree


static func _texture(id: String) -> Texture2D:
	match id:
		"spark": return TEX_SPARK
		"petal": return TEX_PETAL
		"puff": return TEX_PUFF
		"twinkle": return TEX_TWINKLE
		"dot": return TEX_DOT
	return TEX_SOFT


# --- Tweens ---------------------------------------------------------------------

## Flash a CanvasItem bright white when it is hit (uses self_modulate, so
## states set through modulate, like a grey destroyed house, survive).
static func hit_flash(item: CanvasItem) -> void:
	if not is_instance_valid(item):
		return
	var tween := item.create_tween()
	item.self_modulate = Color(2.4, 2.2, 2.2)
	tween.tween_property(item, "self_modulate", Color(1.3, 0.6, 0.6), 0.06)
	tween.tween_property(item, "self_modulate", Color.WHITE, 0.14)


## Quick squash-and-stretch "pop" (plants growing, buying, hitting...).
## Remembers the item's own scale, so scaled sprites (helpers) stay scaled.
static func pop(item: Node2D, strength: float = 0.15) -> void:
	if not is_instance_valid(item):
		return
	if not item.has_meta(&"base_scale"):
		item.set_meta(&"base_scale", item.scale)
	var base: Vector2 = item.get_meta(&"base_scale")
	var tween := item.create_tween()
	tween.tween_property(item, "scale", base * Vector2(1.0 + strength, 1.0 - strength), 0.07)
	tween.tween_property(item, "scale", base * Vector2(1.0 - strength * 0.5, 1.0 + strength * 0.5), 0.08)
	tween.tween_property(item, "scale", base, 0.1)


## A fading copy of `sprite` left behind (dodge rolls).
static func afterimage(sprite: Sprite2D, tint: Color = Color(1.0, 0.55, 0.45, 0.55)) -> void:
	if not is_instance_valid(sprite) or not sprite.is_inside_tree():
		return
	var ghost := Sprite2D.new()
	ghost.texture = sprite.texture
	ghost.centered = sprite.centered
	ghost.offset = sprite.offset
	ghost.flip_h = sprite.flip_h
	# Sprite sheets: keep the current frame instead of the whole sheet.
	ghost.hframes = sprite.hframes
	ghost.vframes = sprite.vframes
	ghost.frame = sprite.frame
	ghost.region_enabled = sprite.region_enabled
	ghost.region_rect = sprite.region_rect
	ghost.modulate = tint
	ghost.z_as_relative = false
	ghost.z_index = -1
	# Leave the ghost in the world, not on the (moving) body or its rig.
	var parent := sprite.get_parent().get_parent()
	while parent is CollisionObject2D:
		parent = parent.get_parent()
	if parent == null:
		return
	parent.add_child(ghost)
	ghost.global_transform = sprite.global_transform
	var tween := ghost.create_tween()
	tween.tween_property(ghost, "modulate:a", 0.0, 0.25)
	tween.tween_callback(ghost.queue_free)


# --- Particles -------------------------------------------------------------------

## One-shot particle burst at a world position. kind: see BURSTS.
static func burst(parent: Node, world_pos: Vector2, kind: StringName, tint: Color = Color.WHITE, amount_scale: float = 1.0) -> void:
	if not is_instance_valid(parent) or not BURSTS.has(kind):
		return
	var cfg: Dictionary = BURSTS[kind]
	var p := CPUParticles2D.new()
	p.one_shot = true
	p.explosiveness = 0.95
	p.amount = maxi(1, roundi(cfg.amount * amount_scale))
	p.lifetime = cfg.life
	p.texture = _texture(cfg.tex)
	p.local_coords = false
	p.direction = cfg.get("direction", Vector2.RIGHT)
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
	p.scale_amount_curve = _get_shrink_curve()
	var grad := Gradient.new()
	grad.set_color(0, cfg.colors[0] * tint)
	grad.set_color(1, cfg.colors[1] * tint)
	p.color_ramp = grad
	if cfg.get("hue", false):
		var hues := Gradient.new()
		hues.colors = PackedColorArray([Color(1, 0.3, 0.3), Color(1, 0.85, 0.2), Color(0.3, 0.9, 0.4), Color(0.3, 0.6, 1), Color(0.9, 0.4, 1)])
		hues.offsets = PackedFloat32Array([0.0, 0.25, 0.5, 0.75, 1.0])
		hues.interpolation_mode = Gradient.GRADIENT_INTERPOLATE_CONSTANT
		p.color_initial_ramp = hues
	if cfg.get("additive", false):
		var mat := CanvasItemMaterial.new()
		mat.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
		p.material = mat
	p.z_as_relative = false
	p.z_index = FX_Z
	parent.add_child(p)
	p.global_position = world_pos
	p.emitting = true
	p.finished.connect(p.queue_free)


static func _get_shrink_curve() -> Curve:
	if _shrink_curve == null:
		_shrink_curve = Curve.new()
		_shrink_curve.add_point(Vector2(0.0, 1.0))
		_shrink_curve.add_point(Vector2(0.7, 0.8))
		_shrink_curve.add_point(Vector2(1.0, 0.0))
	return _shrink_curve


# --- Floating text ------------------------------------------------------------------

## World-space label drawn at 2x and scaled down, so it stays crisp under the
## 2x camera zoom.
static func _world_label(parent: Node, text: String, size: int, color: Color, outline: int) -> Label:
	var label := Label.new()
	label.text = text
	label.z_as_relative = false
	label.z_index = TEXT_Z
	label.add_theme_font_override("font", TITLE_FONT)
	label.add_theme_font_size_override("font_size", size)
	label.add_theme_color_override("font_color", color)
	label.add_theme_color_override("font_outline_color", Color(0.06, 0.03, 0.02))
	label.add_theme_constant_override("outline_size", outline)
	label.add_theme_constant_override("shadow_offset_y", 0)
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.size = Vector2(320, size * 1.6)
	label.pivot_offset = label.size / 2.0
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(label)
	return label


## "+4 wood" style text that floats up from a world position and fades.
static func float_text(parent: Node, world_pos: Vector2, text: String, color: Color = Color.WHITE) -> void:
	if not is_instance_valid(parent):
		return
	var label := _world_label(parent, text, 30, color, 9)
	# Position first: set_global_position places the scaled transform's origin.
	label.global_position = world_pos + Vector2(0, -72) - label.size / 2.0
	label.scale = Vector2(0.25, 0.25)
	var tween := label.create_tween()
	tween.tween_property(label, "scale", Vector2(0.58, 0.58), 0.12).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tween.tween_property(label, "scale", Vector2(0.5, 0.5), 0.08)
	tween.parallel().tween_property(label, "position:y", label.position.y - 34.0, 1.0).set_ease(Tween.EASE_OUT)
	tween.parallel().tween_property(label, "modulate:a", 0.0, 0.5).set_delay(0.55)
	tween.tween_callback(label.queue_free)


## Damage number that pops out of whatever got hit. Crits are big and orange.
static func damage_number(parent: Node, world_pos: Vector2, amount: int, crit: bool = false, color: Color = Color(1, 0.97, 0.9)) -> void:
	if not is_instance_valid(parent):
		return
	var text := ("%d!" % amount) if crit else str(amount)
	var label := _world_label(parent, text, 52 if crit else 34, Color(1, 0.72, 0.18) if crit else color, 12 if crit else 9)
	var drift := Vector2(randf_range(-22.0, 22.0), 0.0)
	label.global_position = world_pos + Vector2(0, -78) - label.size / 2.0 + drift * 0.5
	label.scale = Vector2(0.2, 0.2)
	label.rotation = randf_range(-0.15, 0.15) if crit else 0.0
	var big := 0.8 if crit else 0.6
	var tween := label.create_tween()
	tween.tween_property(label, "scale", Vector2(big, big), 0.1).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tween.tween_property(label, "scale", Vector2(big, big) * 0.8, 0.12)
	tween.parallel().tween_property(label, "position", label.position + drift + Vector2(0, -38), 0.75).set_ease(Tween.EASE_OUT)
	tween.parallel().tween_property(label, "modulate:a", 0.0, 0.35).set_delay(0.45)
	tween.tween_callback(label.queue_free)


# --- Screen feel -----------------------------------------------------------------------

## Shakes the game camera (0..1 trauma; 0.2 = a bump, 0.6 = a big hit).
static func shake(amount: float) -> void:
	var tree := _tree()
	if tree == null:
		return
	var cam := tree.get_first_node_in_group(&"shake_camera")
	if cam and cam.has_method("add_trauma"):
		cam.add_trauma(amount)


## Freezes time for a split second so big hits feel heavy.
static func hit_stop(seconds: float) -> void:
	var tree := _tree()
	if not hit_stop_enabled or tree == null or tree.paused:
		return
	_hit_stop_end_ms = maxi(_hit_stop_end_ms, Time.get_ticks_msec() + roundi(seconds * 1000.0))
	_apply_time_scale()


# --- v0.6 (B3 mayhem): slow-mo + screen flash -------------------------------------------

## Real-time ends (Time.get_ticks_msec) of the running hit-stop / slow-mo. Both can
## overlap: time runs at the slowest of the active ones, and back at 1.0 after.
static var _hit_stop_end_ms: int = 0
static var _slow_end_ms: int = 0
static var _slow_scale: float = 1.0


## Slows time to `time_scale` for `seconds` of REAL time (big KOs). Off in tests
## (same switch as hit-stop) so they stay fast and deterministic.
static func slow_mo(time_scale: float, seconds: float) -> void:
	var tree := _tree()
	if not hit_stop_enabled or tree == null or tree.paused:
		return
	var now := Time.get_ticks_msec()
	_slow_scale = minf(time_scale, _slow_scale) if now < _slow_end_ms else time_scale
	_slow_end_ms = maxi(_slow_end_ms, now + roundi(seconds * 1000.0))
	_apply_time_scale()


## Sets Engine.time_scale from the running hit-stop / slow-mo and, while one is
## still running, checks again at the next end time. Timers count frame deltas,
## which can drift from the wall clock: re-checking until both ends have passed
## means time can never get stuck slowed down.
static func _apply_time_scale() -> void:
	var now := Time.get_ticks_msec()
	var time_scale := 1.0
	var next_end := 0
	if now < _slow_end_ms:
		time_scale = _slow_scale
		next_end = _slow_end_ms
	else:
		_slow_scale = 1.0
	if now < _hit_stop_end_ms:
		time_scale = minf(time_scale, 0.05)
		next_end = _hit_stop_end_ms if next_end == 0 else mini(next_end, _hit_stop_end_ms)
	Engine.time_scale = time_scale
	var tree := _tree()
	if next_end > 0 and tree != null:
		var wait := maxf(float(next_end - now) / 1000.0, 0.005)
		tree.create_timer(wait, true, false, true).timeout.connect(_apply_time_scale)


## Flashes the whole screen (strength = peak alpha 0..1). Needs a node in group
## "screen_flash" with flash(color, strength, seconds) (the Mayhem director has one).
static func flash(color: Color = Color.WHITE, strength: float = 0.5, seconds: float = 0.3) -> void:
	var tree := _tree()
	if tree == null:
		return
	var node := tree.get_first_node_in_group(&"screen_flash")
	if node and node.has_method("flash"):
		node.flash(color, strength, seconds)


## A glowing ring that grows and fades on the ground (impacts, pickups).
## Drawn flat like the ground (y squashed). z under characters unless `on_top`.
static func ground_ring(parent: Node, world_pos: Vector2, radius: float, color: Color, seconds: float = 0.35, width: float = 10.0, on_top: bool = false) -> void:
	if not is_instance_valid(parent):
		return
	var ring := _GroundRing.new()
	ring.color = color
	ring.width = width
	ring.z_as_relative = false
	ring.z_index = FX_Z if on_top else -6
	var mat := CanvasItemMaterial.new()
	mat.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	ring.material = mat
	parent.add_child(ring)
	ring.global_position = world_pos
	var tween := ring.create_tween()
	tween.tween_property(ring, "radius", radius, seconds).from(radius * 0.15).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tween.parallel().tween_property(ring, "modulate:a", 0.0, seconds).from(1.0).set_ease(Tween.EASE_IN)
	tween.tween_callback(ring.queue_free)


class _GroundRing extends Node2D:
	var radius: float = 10.0:
		set(v):
			radius = v
			queue_redraw()
	var color: Color = Color.WHITE
	var width: float = 10.0

	func _draw() -> void:
		draw_set_transform(Vector2.ZERO, 0.0, Vector2(1.0, 0.55))
		draw_arc(Vector2.ZERO, radius, 0.0, TAU, 48, color, width, true)
		draw_arc(Vector2.ZERO, radius, 0.0, TAU, 48, Color(color, color.a * 0.35), width * 2.4, true)
