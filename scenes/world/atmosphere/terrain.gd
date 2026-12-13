class_name Terrain
extends Sprite2D
## The overworld ground (stream A4, v0.6). One Sprite2D whose texture is the
## splat mask (assets/sprites/terrain/terrain_mask.png, 2 world px per texel,
## covering x -1440..1920, y 320..1080) drawn with assets/shaders/terrain.gdshader,
## which blends tileable grass / dirt / cobble / packed-soil textures in world
## space. Replaces the sketch backgrounds (the sketch PNGs stay in the repo:
## tools/render_terrain.py derives the road and the horizon from them).
##
## Other scripts can ask the mask what is where (GrassField, prop scatter):
##   Terrain.sample(world_pos)  -> Color(road, across_road, soil, ground)
##   Terrain.is_open_grass(world_pos) -> no road, no packed soil, not sky

const MASK_PATH := "res://assets/sprites/terrain/terrain_mask.png"
## World position of the mask's top-left texel and world px per texel
## (keep in sync with tools/render_terrain.py MASK_ORIGIN / MASK_SCALE).
const MASK_ORIGIN := Vector2(-1440, 320)
const MASK_SCALE := 2.0

static var _mask: Image


func _ready() -> void:
	add_to_group("terrain")
	_update()


func _process(_delta: float) -> void:
	_update()


func _exit_tree() -> void:
	# Drop the cached mask Image so nothing is left alive at exit.
	_mask = null


func _update() -> void:
	var mat := material as ShaderMaterial
	if mat == null:
		return
	mat.set_shader_parameter("darkness", WorldMood.darkness())
	# The far meadow fades into the sky's horizon colour. The world tint
	# (CanvasModulate) is applied after this shader, so divide it out.
	var tint := WorldMood.tint()
	var haze := Atmosphere.horizon_color()
	mat.set_shader_parameter("haze_color", Vector3(
		clampf(haze.r / maxf(tint.r, 0.05), 0.0, 1.0),
		clampf(haze.g / maxf(tint.g, 0.05), 0.0, 1.0),
		clampf(haze.b / maxf(tint.b, 0.05), 0.0, 1.0)))


## The splat mask as an Image (loaded once, shared).
static func get_mask() -> Image:
	if _mask == null:
		var tex := load(MASK_PATH) as Texture2D
		if tex:
			_mask = tex.get_image()
			if _mask and _mask.is_compressed():
				_mask.decompress()
	return _mask


## Mask at a world position: r = road, g = across the road (0..1 encoded),
## b = packed soil, a = ground (0 = sky). Transparent outside the mask.
static func sample(world_pos: Vector2) -> Color:
	var img := get_mask()
	if img == null:
		return Color(0, 0, 0, 0)
	var p := Vector2i(((world_pos - MASK_ORIGIN) / MASK_SCALE).floor())
	if p.x < 0 or p.y < 0 or p.x >= img.get_width() or p.y >= img.get_height():
		return Color(0, 0, 0, 0)
	return img.get_pixelv(p)


## True on plain meadow (no road, no packed soil, below the horizon).
static func is_open_grass(world_pos: Vector2) -> bool:
	var c := sample(world_pos)
	return c.a > 0.95 and c.r < 0.04 and c.b < 0.06
