extends Node2D
## The fishing pond (v0.10 DAY): solid water with a muddy bank, rocks, lily pads, a dock
## and cattails. Lives in the DAY slot (scenes/day/day_activities.tscn).
##
## Art: tools/render_v10_day.py (assets/sprites/day/hd/pond.png is flat on the ground at
## z -10, like the farm soil; the cattail clumps are y-sorted sprites that sway).
## Solid: `Body` (physics layer 4 = bit 8, like building footprints) is the water ellipse
## minus the dock, so you can walk out onto the planks. Emits Events.nav_changed once the
## footprint exists. Decor props that would stand in the water are hidden at runtime (the
## baked prop layout does not know the pond).
## Fishing itself: the `FishingSpot` child (fishing.gd).

const REEDS := [
	preload("res://assets/sprites/day/hd/reeds_a.png"),
	preload("res://assets/sprites/day/hd/reeds_b.png"),
]
const SWAY_SHADER := preload("res://assets/shaders/a2_prop_sway.gdshader")

## Half size of the solid water in px: a little inside the painted water (226 x 107).
const FOOTPRINT := Vector2(108, 48)
## The dock (pond-local px): this part of the footprint is cut away. Keep in sync with
## DOCK_* in tools/render_v10_day.py.
const DOCK_RECT := Rect2(0, 12, 40, 64)
## Decor props inside this half size (water + bank) are hidden.
const CLEAR := Vector2(134, 70)
## Cattail clumps on the bank: [x, y, texture index, flip_h] (pond-local px).
const REED_SPOTS := [
	[-96, -36, 0, false], [-58, -52, 1, true], [-12, -57, 0, true], [46, -55, 1, false],
	[90, -40, 0, false], [121, -6, 1, true], [-122, 4, 1, false], [-98, 40, 1, true], [94, 40, 0, true],
]

@onready var body: StaticBody2D = $Body
@onready var shape: CollisionPolygon2D = $Body/Shape


func _ready() -> void:
	add_to_group("pond")
	_build_footprint()
	_place_reeds()
	_hide_props_in_the_water()
	Events.nav_changed.emit.call_deferred()


## The water's centre in the world.
func get_center() -> Vector2:
	return global_position


func _build_footprint() -> void:
	var ellipse := PackedVector2Array()
	for i in 24:
		var a := TAU * i / 24.0
		ellipse.append(Vector2(cos(a) * FOOTPRINT.x, sin(a) * FOOTPRINT.y))
	var dock := PackedVector2Array([
		DOCK_RECT.position, Vector2(DOCK_RECT.end.x, DOCK_RECT.position.y),
		DOCK_RECT.end, Vector2(DOCK_RECT.position.x, DOCK_RECT.end.y),
	])
	var cut := Geometry2D.clip_polygons(ellipse, dock)
	shape.polygon = cut[0] if cut.size() == 1 else ellipse


func _place_reeds() -> void:
	var sway := ShaderMaterial.new()
	sway.shader = SWAY_SHADER
	sway.set_shader_parameter(&"strength", 5.0)
	sway.set_shader_parameter(&"anchor_v", 0.5)
	for r in REED_SPOTS:
		var s := Sprite2D.new()
		s.name = "Reeds_%d_%d" % [r[0], r[1]]
		s.texture = REEDS[r[2]]
		s.scale = Vector2(0.5, 0.5)
		s.flip_h = r[3]
		s.position = Vector2(r[0], r[1])
		s.material = sway
		add_child(s)


## The decor props (Overworld/YSort/Props) are built a frame after the world is ready.
func _hide_props_in_the_water() -> void:
	await get_tree().process_frame
	await get_tree().process_frame
	var ysort := get_parent().get_parent() if get_parent() else null
	var props := ysort.get_node_or_null("Props") if ysort else null
	if props == null:
		return
	for prop in props.get_children():
		if not (prop is Node2D) or prop.find_children("*", "StaticBody2D", true, false).size() > 0:
			continue
		var d: Vector2 = ((prop as Node2D).global_position - global_position) / CLEAR
		if d.length_squared() < 1.0:
			(prop as Node2D).visible = false
