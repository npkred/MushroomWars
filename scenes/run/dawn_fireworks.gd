class_name DawnFireworks
extends Node2D
## v0.9 RUN cosmetic (legacy "Dawn Fireworks"): a few rockets whistle up over your Town
## Hall and pop into coloured sparks. Spawned by Main/Run at a dawn you survived (and at
## the victory). World node, unshaded (glows through the dawn tint), frees itself.

const COLORS: Array[Color] = [Color(1, 0.35, 0.3), Color(1, 0.85, 0.25), Color(0.4, 0.9, 1.0),
	Color(0.6, 1.0, 0.45), Color(0.95, 0.5, 1.0)]

var rockets: int = 5
var _rng := RandomNumberGenerator.new()


## Fireworks over `world_pos` (the Town Hall's feet) in `parent` (the YSort).
static func launch(parent: Node, world_pos: Vector2, count: int = 5) -> DawnFireworks:
	var fw := DawnFireworks.new()
	fw.name = "DawnFireworks"
	fw.rockets = count
	parent.add_child(fw)
	fw.global_position = world_pos
	return fw


func _ready() -> void:
	z_as_relative = false
	z_index = 60
	_rng.seed = hash(GameState.day_number * 7919 + rockets)
	_show()


func _show() -> void:
	for i in rockets:
		_rocket(i)
		await Fx.node_timer(self, 0.32 + _rng.randf() * 0.25)
	await Fx.node_timer(self, 2.2)
	queue_free()


func _rocket(i: int) -> void:
	var color := COLORS[(i + GameState.day_number) % COLORS.size()]
	# Low pops (just over the cap) so the 2x camera sees them from the yard.
	var start := Vector2(_rng.randf_range(-150, 150), -30)
	var top := start + Vector2(_rng.randf_range(-50, 50), -_rng.randf_range(150, 240))
	var spark := Sprite2D.new()
	spark.texture = Fx.TEX_SOFT
	spark.scale = Vector2.ONE * 0.3
	spark.modulate = color.lightened(0.3)
	spark.position = start
	add_child(spark)
	MayhemFx.make_unshaded(spark)
	var tween := spark.create_tween()
	tween.tween_property(spark, "position", top, 0.55).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tween.tween_callback(_pop.bind(top, color))
	tween.tween_callback(spark.queue_free)


func _pop(pos: Vector2, color: Color) -> void:
	# Big saturated stars (normal blend: they must read against the bright dawn grass).
	var p := CPUParticles2D.new()
	p.texture = Fx.TEX_SOFT
	p.amount = 40
	p.lifetime = 1.4
	p.one_shot = true
	p.explosiveness = 1.0
	p.spread = 180.0
	p.gravity = Vector2(0, 80)
	p.initial_velocity_min = 110.0
	p.initial_velocity_max = 210.0
	p.damping_min = 70.0
	p.damping_max = 100.0
	p.scale_amount_min = 0.12
	p.scale_amount_max = 0.24
	var fade := Gradient.new()
	fade.offsets = PackedFloat32Array([0.0, 0.15, 0.7, 1.0])
	fade.colors = PackedColorArray([Color.WHITE, color.lightened(0.15), color, Color(color, 0.0)])
	p.color_ramp = fade
	p.position = pos
	add_child(p)
	MayhemFx.make_unshaded(p)
	p.emitting = true
	MayhemFx.impact_flash(self, global_position + pos, 90.0, color)
	Events.sfx_cue.emit(&"run_firework", global_position + pos)
