@tool
class_name BuildingArt
extends RefCounted
## Helpers for the pre-rendered HD art made by tools/render_buildings.py:
## - `<dir>/hd/<name>.png`: 2x sprite shown at scale 0.5, anchored bottom-centre
##   (the bottom row is the node origin).
## - `<name>_glow.png`: night glow, same canvas as the sprite (NightGlow).
## - `<name>_shadow.png`: ground shadow centred on the node origin (GroundShadow).

const SCALE := 0.5


## res://a/b/house_red.png -> res://a/b/hd/house_red.png (unchanged if already HD).
static func hd_path(path: String) -> String:
	if path.is_empty() or path.get_base_dir().ends_with("/hd"):
		return path
	return path.get_base_dir().path_join("hd").path_join(path.get_file())


## house_red.png + "_dmg1" -> house_red_dmg1.png
static func variant(path: String, suffix: String) -> String:
	return path.get_basename() + suffix + "." + path.get_extension()


static func load_tex(path: String) -> Texture2D:
	if path.is_empty() or not ResourceLoader.exists(path):
		return null
	return load(path) as Texture2D


## Shows `tex` bottom-centre anchored (HD art is 2x: scale 0.5). Keeps Fx.pop's base scale in sync.
static func place(sprite: Sprite2D, tex: Texture2D, art_scale: float = SCALE) -> void:
	sprite.texture = tex
	sprite.centered = false
	sprite.scale = Vector2(art_scale, art_scale)
	if sprite.has_meta(&"base_scale"):
		sprite.set_meta(&"base_scale", sprite.scale)
	if tex:
		var size := tex.get_size()
		sprite.offset = Vector2(-floorf(size.x / 2.0), -size.y)


## The glow overlay hangs under the sprite with the same offset.
static func place_glow(glow: Sprite2D, sprite: Sprite2D, tex: Texture2D) -> void:
	if glow == null:
		return
	glow.texture = tex
	glow.centered = false
	glow.offset = sprite.offset
	if "lit" in glow:
		glow.lit = tex != null  # NightGlow manages its own visibility
	else:
		glow.visible = tex != null


static func place_shadow(shadow: Sprite2D, tex: Texture2D) -> void:
	if shadow == null:
		return
	shadow.texture = tex
	shadow.centered = true
	shadow.scale = Vector2(SCALE, SCALE)
	shadow.visible = tex != null
