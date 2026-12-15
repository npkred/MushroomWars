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
##
## v0.10 (PATH): at runtime the ground is cut into tiles (GameConfig.TERRAIN_TILE mask
## texels each). This sprite shows the first tile, child sprites the others: the same
## texture and material, each with its own region, so the picture is the same. A light
## counts toward the 16-lights-per-item limit of every canvas item it touches; as one big
## sprite the ground ran out of lights in a grown village (lamps + windows + hut lights).

const MASK_PATH := "res://assets/sprites/terrain/terrain_mask.png"
## World position of the mask's top-left texel and world px per texel
## (keep in sync with tools/render_terrain.py MASK_ORIGIN / MASK_SCALE).
const MASK_ORIGIN := Vector2(-1440, 320)
const MASK_SCALE := 2.0

static var _mask: Image


func _ready() -> void:
	add_to_group("terrain")
	_make_tiles()
	_update()


func _process(_delta: float) -> void:
	_update()


func _exit_tree() -> void:
	# Drop the cached mask Image so nothing is left alive at exit.
	_mask = null


## Cuts the ground into tiles (see the header). The shader works in world space and
## reads the mask with the full-texture UV a region sprite gets, so nothing else changes.
func _make_tiles() -> void:
	if texture == null or region_enabled or centered:
		return
	var size := Vector2i(texture.get_size())
	var tile: Vector2i = GameConfig.TERRAIN_TILE
	if tile.x <= 0 or tile.y <= 0 or (tile.x >= size.x and tile.y >= size.y):
		return
	region_enabled = true
	region_rect = Rect2(0, 0, mini(tile.x, size.x), mini(tile.y, size.y))
	for y in range(0, size.y, tile.y):
		for x in range(0, size.x, tile.x):
			if x == 0 and y == 0:
				continue  # this sprite
			var part := Sprite2D.new()
			part.name = "Tile_%d_%d" % [x / tile.x, y / tile.y]
			part.texture = texture
			part.material = material
			part.centered = false
			part.offset = offset
			part.region_enabled = true
			part.region_rect = Rect2(x, y, mini(tile.x, size.x - x), mini(tile.y, size.y - y))
			part.position = Vector2(x, y)
			add_child(part)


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
