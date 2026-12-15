class_name GrassField
extends MeshInstance2D
## Thousands of grass blades, seed stalks and wildflowers that stand up out of
## the Terrain, built once into a single mesh (one draw call). Positions are
## random but fixed (`seed`). A spot only gets grass on open meadow according
## to the terrain mask (Terrain.is_open_grass: no road, no packed soil, not
## the sky); farm plots are kept clear as well. The colours follow the same
## macro noise as the ground texture (lush hollows darker, sunny rises lighter).
## The mesh is built once per run and shared by later loads of the scene.
## The sway is assets/shaders/grass.gdshader (UV.y: 0 = tip, 1 = root;
## UV.x = a random phase per blade).

const GRASS_SHADER := preload("res://assets/shaders/grass.gdshader")
const NOISE := preload("res://assets/sprites/terrain/cloud_noise.png")
const FLOWER_COLORS: Array[Color] = [Color(1, 1, 0.96), Color(1, 0.86, 0.22), Color(1, 0.62, 0.78),
	Color(0.72, 0.56, 1.0), Color(0.55, 0.74, 1.0), Color(1, 1, 0.96), Color(1, 0.9, 0.35)]
## Blade colours: root (in shadow), middle, tip (sunlit).
const ROOT := Color(0.09, 0.16, 0.04)
const MID := Color(0.29, 0.52, 0.13)
const TIP := Color(0.58, 0.77, 0.27)
const DRY_TIP := Color(0.74, 0.68, 0.38)

@export var area: Rect2 = Rect2(-1440, 330, 3360, 1290)
@export var tuft_count: int = 19000
@export var stalk_count: int = 800
@export var flower_count: int = 1300
@export var seed: int = 7

static var _cache: Dictionary = {}

var _verts := PackedVector2Array()
var _colors := PackedColorArray()
var _uvs := PackedVector2Array()
var _index := PackedInt32Array()
var _noise: Image


func _ready() -> void:
	var mat := ShaderMaterial.new()
	mat.shader = GRASS_SHADER
	mat.set_shader_parameter("noise_tex", NOISE)
	material = mat
	_build.call_deferred()


func _process(_delta: float) -> void:
	# Fade into the distance exactly like the ground does.
	var terrain := get_tree().get_first_node_in_group("terrain") as CanvasItem
	var terrain_mat := terrain.material as ShaderMaterial if terrain else null
	if terrain_mat:
		(material as ShaderMaterial).set_shader_parameter("haze_color", terrain_mat.get_shader_parameter("haze_color"))


## Number of blades + flowers in the mesh (for tests).
func get_vertex_count() -> int:
	if mesh == null or mesh.get_surface_count() == 0:
		return 0
	return mesh.surface_get_array_len(0)


func _build() -> void:
	var blocked: Array[Rect2] = []
	for group in ["red_plot", "blue_plot"]:
		for plot in get_tree().get_nodes_in_group(group):
			blocked.append(Rect2(plot.global_position + Vector2(-108, -100), Vector2(216, 108)))
	var key := "%d/%d/%d/%d/%s/%s" % [seed, tuft_count, stalk_count, flower_count, area, blocked]
	if _cache.has(key):
		mesh = _cache[key]
		return
	_noise = NOISE.get_image()
	if _noise and _noise.is_compressed():
		_noise.decompress()

	var rng := RandomNumberGenerator.new()
	rng.seed = seed
	var total := tuft_count + stalk_count + flower_count
	for i in total:
		var p := Vector2(rng.randf_range(area.position.x, area.end.x), rng.randf_range(area.position.y, area.end.y))
		if not Terrain.is_open_grass(p) or _is_blocked(blocked, p):
			continue
		var lush := _lushness(p)
		var local := p - global_position
		var far := _far(p)
		if i < tuft_count:
			# Clumpy, thinner toward the horizon.
			var clump := _noise_at(p / 420.0 + Vector2(0.21, 0.67), 3)
			if rng.randf() > (0.25 + 0.95 * clump) * (1.0 - far * 0.55):
				continue
			_add_tuft(rng, local, lush, far)
		elif i < tuft_count + stalk_count:
			_add_stalk(rng, local, lush)
		else:
			_add_flower(rng, local, lush)

	var m := ArrayMesh.new()
	if _verts.size() > 0:
		var arrays := []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = _verts
		arrays[Mesh.ARRAY_COLOR] = _colors
		arrays[Mesh.ARRAY_TEX_UV] = _uvs
		arrays[Mesh.ARRAY_INDEX] = _index
		m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	_cache[key] = m
	mesh = m
	_verts = PackedVector2Array()
	_colors = PackedColorArray()
	_uvs = PackedVector2Array()
	_index = PackedInt32Array()


func _is_blocked(blocked: Array[Rect2], p: Vector2) -> bool:
	for r in blocked:
		if r.has_point(p):
			return true
	return false


## 0 = lush dark hollow .. 1 = sunny rise; same noise + scale as terrain.gdshader.
func _lushness(p: Vector2) -> float:
	if _noise == null:
		return 0.5
	var big := _noise_at(p / 2300.0, 0)
	var mid := _noise_at(p / 640.0 + Vector2(0.37, 0.11), 3)
	return smoothstep(0.25, 0.75, big * 0.7 + mid * 0.3)


func _noise_at(uv: Vector2, channel: int) -> float:
	var s := _noise.get_size()
	var x := posmod(int(uv.x * s.x), s.x)
	var y := posmod(int(uv.y * s.y), s.y)
	var c := _noise.get_pixel(x, y)
	return [c.r, c.g, c.b, c.a][channel]


## 0 near, 1 at the horizon (smaller, hazier blades far away).
func _far(p: Vector2) -> float:
	return clampf((600.0 - p.y) / 260.0, 0.0, 1.0)


## One blade: a curved, tapered strip (root pair, middle pair, tip) = 3 triangles.
func _blade(root: Vector2, h: float, lean: float, curl: float, w: float, col_root: Color,
		col_mid: Color, col_tip: Color, phase: float) -> void:
	var dir := Vector2(lean, -1.0).normalized()
	var side := Vector2(-dir.y, dir.x)
	var mid := root + dir * h * 0.55 + side * curl * h * 0.12
	var tip := root + dir * h + side * curl * h * 0.45 + Vector2(0, curl * curl * h * 0.12)
	var i0 := _verts.size()
	_verts.append_array([root - side * w, root + side * w, mid - side * w * 0.62, mid + side * w * 0.62, tip])
	# The lit (left) edge is a touch brighter.
	_colors.append_array([col_root.lightened(0.05), col_root, col_mid.lightened(0.08), col_mid, col_tip])
	_uvs.append_array([Vector2(phase, 1.0), Vector2(phase, 1.0), Vector2(phase, 0.45), Vector2(phase, 0.45),
		Vector2(phase, 0.0)])
	_index.append_array([i0, i0 + 1, i0 + 2, i0 + 1, i0 + 3, i0 + 2, i0 + 2, i0 + 3, i0 + 4])


func _add_tuft(rng: RandomNumberGenerator, p: Vector2, lush: float, far: float) -> void:
	var shade := lerpf(0.82, 1.1, lush)
	var hue := rng.randf_range(-0.04, 0.04)
	var size := lerpf(1.0, 0.4, far) * rng.randf_range(0.75, 1.25)
	var blades := rng.randi_range(5, 9)
	for j in blades:
		var x := p.x + rng.randf_range(-6.0, 6.0) * size
		var root := Vector2(x, p.y + rng.randf_range(-1.5, 1.5))
		var h := rng.randf_range(7.0, 17.0) * size
		var lean := rng.randf_range(-0.45, 0.45) + (x - p.x) * 0.04
		var curl := rng.randf_range(-1.0, 1.0)
		var w := rng.randf_range(0.7, 1.15) * lerpf(1.0, 0.7, far)
		var tip_col := TIP
		if rng.randf() < 0.12:
			tip_col = DRY_TIP
		var c_root := ROOT * shade
		var c_mid := _shift(MID * shade, hue)
		var c_tip := _shift(tip_col * lerpf(0.9, 1.08, lush), hue)
		c_root.a = 1.0
		c_mid.a = 1.0
		c_tip.a = 1.0
		_blade(root, h, lean, curl, w, c_root, c_mid, c_tip, rng.randf())


## A tall grass stalk with a seed head (timothy / foxtail look).
func _add_stalk(rng: RandomNumberGenerator, p: Vector2, lush: float) -> void:
	var h := rng.randf_range(16.0, 26.0)
	var lean := rng.randf_range(-0.25, 0.25)
	var phase := rng.randf()
	var stem := Color(0.36, 0.5, 0.18) * lerpf(0.85, 1.05, lush)
	stem.a = 1.0
	_blade(p, h, lean, rng.randf_range(-0.4, 0.4), 0.55, ROOT, stem, stem, phase)
	var top := p + Vector2(lean, -1.0).normalized() * h
	var head := Color(0.78, 0.72, 0.45) if rng.randf() < 0.6 else Color(0.62, 0.66, 0.36)
	# Seed head: a slim spindle of two triangles at the tip (sways like the tip).
	var i0 := _verts.size()
	var axis := Vector2(lean, -1.0).normalized()
	var s := Vector2(-axis.y, axis.x) * 1.3
	_verts.append_array([top + axis * 1.0, top - s - axis * 3.0, top + s - axis * 3.0, top - axis * 7.5])
	_colors.append_array([head.lightened(0.15), head.darkened(0.15), head, head.darkened(0.25)])
	_uvs.append_array([Vector2(phase, 0.0), Vector2(phase, 0.02), Vector2(phase, 0.02), Vector2(phase, 0.0)])
	_index.append_array([i0, i0 + 1, i0 + 2, i0 + 1, i0 + 3, i0 + 2])


func _add_flower(rng: RandomNumberGenerator, p: Vector2, lush: float) -> void:
	var h := rng.randf_range(8.0, 15.0)
	var lean := rng.randf_range(-0.2, 0.2)
	var phase := rng.randf()
	var stem := Color(0.24, 0.42, 0.12) * lerpf(0.85, 1.05, lush)
	stem.a = 1.0
	_blade(p, h, lean, rng.randf_range(-0.3, 0.3), 0.5, ROOT, stem, stem, phase)
	# A couple of leaves at the foot.
	_blade(p + Vector2(-1, 0), h * 0.4, -0.9, 0.3, 1.1, ROOT, MID, MID.lightened(0.1), phase)
	_blade(p + Vector2(1, 0), h * 0.35, 0.9, -0.3, 1.1, ROOT, MID, MID.lightened(0.1), phase)
	var center := p + Vector2(lean, -1.0).normalized() * h
	var petal := FLOWER_COLORS[rng.randi() % FLOWER_COLORS.size()]
	var r := rng.randf_range(2.2, 3.4)
	var petals := rng.randi_range(5, 6)
	var rot := rng.randf() * TAU
	var shadow := petal.darkened(0.35)
	var eye := Color(1.0, 0.76, 0.18) if petal.b > 0.5 or petal.r < 0.9 else Color(0.95, 0.55, 0.12)
	# Petals: a ring of little kites, lit from the upper left; squashed a bit
	# (seen from above at an angle). All at tip UV so the head sways as one.
	for k in petals:
		var a := rot + TAU * k / petals
		var d := Vector2(cos(a), sin(a) * 0.72)
		var sd := Vector2(-d.y, d.x) * 0.42 * r
		var lit := clampf(0.75 - d.x * 0.25 - d.y * 0.4, 0.45, 1.15)
		var c := shadow.lerp(petal, lit)
		var i0 := _verts.size()
		_verts.append_array([center + d * 0.3, center + d * r * 0.55 + sd, center + d * r * 0.55 - sd, center + d * r])
		_colors.append_array([c.darkened(0.2), c, c, c.lightened(0.1)])
		_uvs.append_array([Vector2(phase, 0.0), Vector2(phase, 0.0), Vector2(phase, 0.0), Vector2(phase, 0.0)])
		_index.append_array([i0, i0 + 1, i0 + 3, i0, i0 + 3, i0 + 2])
	# The eye (a small hexagon) with a highlight on the upper left.
	var i_c := _verts.size()
	_verts.append(center + Vector2(-0.3, -0.3))
	_colors.append(eye.lightened(0.35))
	_uvs.append(Vector2(phase, 0.0))
	for k in 6:
		var a2 := TAU * k / 6.0
		_verts.append(center + Vector2(cos(a2), sin(a2) * 0.8) * r * 0.36)
		_colors.append(eye.darkened(0.25 if sin(a2) > 0.2 else 0.0))
		_uvs.append(Vector2(phase, 0.0))
	for k in 6:
		_index.append_array([i_c, i_c + 1 + k, i_c + 1 + (k + 1) % 6])


func _shift(c: Color, hue: float) -> Color:
	return Color(clampf(c.r + hue, 0.0, 1.0), c.g, clampf(c.b - hue * 0.5, 0.0, 1.0), c.a)
