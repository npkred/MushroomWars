class_name MedalToast
extends Control
## "MEDAL GET!" card: slides in at the bottom right, the badge spins in with a
## flash and sparkles, a shine sweeps across, then it slides out again.
## MetaOverlay queues them (one at a time) and positions them.
## v0.9 [ONB]: while `MedalToast.held` is true (a tutorial instruction is on screen) a
## new toast waits hidden and slides in once it is false again; the queue behind it waits.

signal finished

## Set every frame by Main/Tutorial: true = "don't show a new medal toast yet".
static var held: bool = false

const SIZE := Vector2(520, 136)
const TWINKLE := preload("res://assets/sprites/fx/twinkle.png")

var medal_id: StringName
var _medal: Dictionary
var _badge: MedalBadge
var _shine: float = -1.0
var _tier_col: Color
## > 0: waiting for `held` to clear before the slide-in (the hold time to use then).
var _waiting_hold: float = -1.0


func setup(id: StringName, hold_sec: float) -> void:
	medal_id = id
	_medal = MedalCatalog.get_medal(id)
	if _medal.is_empty():
		_medal = {"id": id, "name": String(id).capitalize(), "desc": "", "tier": &"bronze", "icon": &"star"}
	_tier_col = MedalCatalog.tier_color(_medal.tier)
	custom_minimum_size = SIZE
	size = SIZE
	pivot_offset = SIZE / 2.0
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	clip_contents = false
	_build()
	if held:
		_waiting_hold = hold_sec
		modulate.a = 0.0
		return
	_animate(hold_sec)


func _process(_delta: float) -> void:
	if _waiting_hold > 0.0 and not held:
		var hold := _waiting_hold
		_waiting_hold = -1.0
		_animate(hold)


func is_waiting() -> bool:
	return _waiting_hold > 0.0


func _build() -> void:
	_badge = MedalBadge.new()
	_badge.position = Vector2(14, 12)
	_badge.size = Vector2(112, 112)
	_badge.pivot_offset = _badge.size / 2.0
	_badge.setup(_medal, false, true)
	add_child(_badge)

	var text_x := 138.0
	var get_label := MetaStyle.label("MEDAL GET!", 24, MetaStyle.GOLD, true, 7)
	get_label.position = Vector2(text_x, 10)
	add_child(get_label)
	var tier_label := MetaStyle.label("%s  +%d" % [MedalCatalog.tier_name(_medal.tier), MedalCatalog.tier_points(_medal.tier)], 20, _tier_col, true, 6)
	tier_label.position = Vector2(text_x, 13)
	tier_label.size = Vector2(SIZE.x - text_x - 20, 30)
	tier_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	add_child(tier_label)
	var name_label := MetaStyle.label(String(_medal.name), 34, Color.WHITE, true, 8)
	name_label.position = Vector2(text_x, 38)
	name_label.size = Vector2(SIZE.x - text_x - 16, 44)
	name_label.clip_text = true
	name_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	add_child(name_label)
	var desc_label := MetaStyle.label(String(_medal.get("desc", "")), 19, Color(1, 0.94, 0.84, 0.9), false, 5)
	desc_label.position = Vector2(text_x, 84)
	desc_label.size = Vector2(SIZE.x - text_x - 16, 44)
	desc_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	desc_label.max_lines_visible = 2
	desc_label.add_theme_constant_override("line_spacing", -4)
	add_child(desc_label)


func _animate(hold_sec: float) -> void:
	modulate.a = 0.0
	var home := position
	position.x += SIZE.x + 80.0
	_badge.scale = Vector2.ZERO
	_badge.rotation = -PI
	var tween := create_tween()
	tween.set_parallel(true)
	tween.tween_property(self, "modulate:a", 1.0, 0.12)
	tween.tween_property(self, "position:x", home.x, 0.42).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tween.chain().tween_callback(_badge_pop)
	tween.tween_property(_badge, "scale", Vector2(1.3, 1.3), 0.18).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tween.tween_property(_badge, "rotation", 0.0, 0.32).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tween.chain().tween_property(_badge, "scale", Vector2.ONE, 0.18).set_trans(Tween.TRANS_SINE)
	tween.chain().tween_method(_set_shine, 0.0, 1.0, 0.6)
	tween.chain().tween_interval(maxf(0.4, hold_sec - 1.0))
	tween.chain().tween_property(self, "position:x", home.x + SIZE.x + 80.0, 0.32).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_IN)
	tween.parallel().tween_property(self, "modulate:a", 0.0, 0.32)
	tween.chain().tween_callback(func() -> void:
		finished.emit()
		queue_free())


func _badge_pop() -> void:
	_badge.flash = 1.0
	var flash := create_tween()
	flash.tween_property(_badge, "flash", 0.0, 0.35)
	flash.tween_callback(_badge.queue_redraw)
	_sparkles()


func _set_shine(v: float) -> void:
	_shine = v
	_badge.queue_redraw()
	queue_redraw()


func _sparkles() -> void:
	var p := CPUParticles2D.new()
	p.position = _badge.position + _badge.size / 2.0
	p.texture = TWINKLE
	p.amount = 16
	p.lifetime = 0.8
	p.one_shot = true
	p.explosiveness = 0.95
	p.emission_shape = CPUParticles2D.EMISSION_SHAPE_SPHERE
	p.emission_sphere_radius = 30.0
	p.direction = Vector2(0, -1)
	p.spread = 180.0
	p.gravity = Vector2(0, 120)
	p.initial_velocity_min = 120.0
	p.initial_velocity_max = 260.0
	p.scale_amount_min = 0.25
	p.scale_amount_max = 0.6
	p.angular_velocity_min = -300.0
	p.angular_velocity_max = 300.0
	var grad := Gradient.new()
	grad.colors = PackedColorArray([Color(1, 1, 0.9, 1), Color(_tier_col, 1), Color(_tier_col, 0)])
	grad.offsets = PackedFloat32Array([0.0, 0.5, 1.0])
	p.color_ramp = grad
	var mat := CanvasItemMaterial.new()
	mat.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	p.material = mat
	add_child(p)
	p.emitting = true
	get_tree().create_timer(1.2, true).timeout.connect(p.queue_free)


func _draw() -> void:
	var rect := Rect2(Vector2.ZERO, SIZE)
	draw_style_box(MetaStyle.panel_box(_tier_col.darkened(0.15), Color(0.12, 0.08, 0.07, 0.96), 24, 5), rect)
	# Inner tier stripe behind the badge.
	var stripe := StyleBoxFlat.new()
	stripe.bg_color = Color(_tier_col.darkened(0.55), 0.85)
	stripe.set_corner_radius_all(18)
	stripe.anti_aliasing = true
	draw_style_box(stripe, Rect2(Vector2(8, 8), Vector2(124, SIZE.y - 16)))
	if _shine >= 0.0 and _shine < 1.0:
		var x := lerpf(20.0, SIZE.x - 70.0, _shine)
		var pts := PackedVector2Array([Vector2(x, 6), Vector2(x + 46, 6), Vector2(x + 6, SIZE.y - 6), Vector2(x - 40, SIZE.y - 6)])
		draw_colored_polygon(pts, Color(1, 1, 1, 0.16 * sin(_shine * PI)))
