class_name GrassField
extends MeshInstance2D
## Thousands of swaying grass tufts and little wildflowers, built once into a
## single mesh (one draw call). Positions are random but fixed (`seed`); a spot
## only gets grass if the ground picture is green there, so roads, ink lines
## and the sky stay clean. Farm plots are kept clear.
## The sway is assets/shaders/grass.gdshader (UV.y: 0 = blade tip, 1 = root).

const GRASS_SHADER := preload("res://assets/shaders/grass.gdshader")
const FLOWER_COLORS: Array[Color] = [Color(1, 1, 0.95), Color(1, 0.9, 0.3), Color(1, 0.6, 0.75),
	Color(0.75, 0.6, 1.0), Color(0.6, 0.85, 1.0)]

## The ground pictures to read colours from.
@export var ground_sprites: Array[Sprite2D] = []
@export var area: Rect2 = Rect2(-1440, 360, 3360, 720)
@export var tuft_count: int = 3400
@export var flower_count: int = 420
@export var seed: int = 7

var _verts := PackedVector2Array()
var _colors := PackedColorArray()
var _uvs := PackedVector2Array()


func _ready() -> void:
	var mat := ShaderMaterial.new()
	mat.shader = GRASS_SHADER
	material = mat
	_build.call_deferred()


func _build() -> void:
	var sources := []
	for sprite in ground_sprites:
		if sprite and sprite.texture:
			var img := sprite.texture.get_image()
			if img:
				if img.is_compressed():
					img.decompress()
				sources.append({"img": img, "rect": Rect2(sprite.global_position, img.get_size())})
	var blocked: Array[Rect2] = []
	for group in ["red_plot", "blue_plot"]:
		for plot in get_tree().get_nodes_in_group(group):
			blocked.append(Rect2(plot.global_position + Vector2(-112, -64), Vector2(224, 112)))

	var rng := RandomNumberGenerator.new()
	rng.seed = seed
	for i in tuft_count + flower_count:
		var p := Vector2(rng.randf_range(area.position.x, area.end.x), rng.randf_range(area.position.y, area.end.y))
		var c := _ground_color(sources, p)
		if not _is_grass(c) or _is_blocked(blocked, p):
			continue
		if i < tuft_count:
			_add_tuft(rng, p - global_position, c)
		else:
			_add_flower(rng, p - global_position, c)

	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = _verts
	arrays[Mesh.ARRAY_COLOR] = _colors
	arrays[Mesh.ARRAY_TEX_UV] = _uvs
	var m := ArrayMesh.new()
	if _verts.size() > 0:
		m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	mesh = m


func _ground_color(sources: Array, p: Vector2) -> Color:
	for s in sources:
		if s.rect.has_point(p):
			var local := Vector2i(p - s.rect.position)
			return s.img.get_pixelv(local)
	return Color(0, 0, 0, 0)


func _is_grass(c: Color) -> bool:
	return c.a > 0.9 and c.g - maxf(c.r, c.b) > 0.25


func _is_blocked(blocked: Array[Rect2], p: Vector2) -> bool:
	for r in blocked:
		if r.has_point(p):
			return true
	return false


func _tri(a: Vector2, b: Vector2, tip: Vector2, base_col: Color, tip_col: Color) -> void:
	_verts.append_array([a, b, tip])
	_colors.append_array([base_col, base_col, tip_col])
	_uvs.append_array([Vector2(0, 1), Vector2(1, 1), Vector2(0.5, 0)])


func _add_tuft(rng: RandomNumberGenerator, p: Vector2, ground: Color) -> void:
	var base_col := ground.darkened(0.42)
	var tip_col := ground.lightened(0.18).lerp(Color(0.95, 1.0, 0.5), 0.15)
	for j in rng.randi_range(3, 5):
		var x := p.x + rng.randf_range(-5.0, 5.0)
		var h := rng.randf_range(6.0, 14.0)
		var lean := rng.randf_range(-3.5, 3.5)
		var w := rng.randf_range(1.2, 2.0)
		_tri(Vector2(x - w, p.y), Vector2(x + w, p.y), Vector2(x + lean, p.y - h), base_col, tip_col)


func _add_flower(rng: RandomNumberGenerator, p: Vector2, ground: Color) -> void:
	var h := rng.randf_range(7.0, 13.0)
	var lean := rng.randf_range(-2.0, 2.0)
	var stem := ground.darkened(0.35)
	_tri(Vector2(p.x - 0.9, p.y), Vector2(p.x + 0.9, p.y), Vector2(p.x + lean, p.y - h), stem, stem)
	var center := Vector2(p.x + lean, p.y - h)
	var petal := FLOWER_COLORS[rng.randi() % FLOWER_COLORS.size()]
	var r := rng.randf_range(2.2, 3.4)
	var outline := Color(0.1, 0.07, 0.06)
	# A dark rim, the petals, then the yellow middle (tip UV so they sway).
	for ring in [[r + 0.9, outline], [r, petal], [r * 0.38, Color(1.0, 0.78, 0.2)]]:
		var rad: float = ring[0]
		var col: Color = ring[1]
		for k in 6:
			var a0 := TAU * k / 6.0
			var a1 := TAU * (k + 1) / 6.0
			_verts.append_array([center, center + Vector2(cos(a0), sin(a0)) * rad, center + Vector2(cos(a1), sin(a1)) * rad])
			_colors.append_array([col, col, col])
			_uvs.append_array([Vector2(0.5, 0), Vector2(0.5, 0), Vector2(0.5, 0)])
