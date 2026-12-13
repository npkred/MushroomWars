extends RefCounted
## v0.9 ID (identity art): the co-op buddy's sheet and portrait, the branding files
## (app icon, boot splash) wired into project.godot, the code-drawn logo spelling
## GameConfig's title, and no rage-comic meme lines left in the text the ID stream owns.
## No class names that use autoloads here (see smoke_test.gd).

const HD := "res://assets/sprites/characters/hd/"
const BRANDING := "res://assets/branding/"
## Meme phrases the v0.9 rename got rid of (compared in upper case).
const MEME_WORDS: Array[String] = ["LOL", "U MAD", "PROBLEM?", "OWNED", "REKT", "TROLOLO", "EPIC FAIL",
	"EPIC WIN", "GODLIKE", "WASTED", "BRB", "NO HOUSE 4 U", "RAGE QUIT?", "MASSACRE", "SMURF",
	"TOADY", "SCROOGE", "C-C-C", "CAN'T TOUCH THIS", "GOBLIN MODE", "COMBO BREAKER"]


func run(t) -> void:
	# --- The buddy (co-op player 2) -------------------------------------------------------
	t.check(&"buddy" in CharacterLook.CHARACTERS, "CharacterLook knows the buddy sheet")
	var buddy: Texture2D = load(HD + "buddy.png")
	var player: Texture2D = load(HD + "player.png")
	t.check(buddy != null and buddy.get_size() == player.get_size(),
		"buddy sheet has the player's frame layout (%s)" % [buddy.get_size() if buddy else "missing"])
	t.check(buddy != null and buddy.get_size() == Vector2(CharacterLook.FRAME_SIZE.x * 11, CharacterLook.FRAME_SIZE.y),
		"buddy sheet = 11 frames of 160x144")
	t.check(CharacterLook.load_frames(&"buddy").size() == 11, "buddy frames load")
	t.check(_differs(buddy, player), "buddy is not a copy of the hero")
	var p_buddy: Texture2D = load(HD + "portrait_buddy.png")
	var p_player: Texture2D = load(HD + "portrait_player.png")
	t.check(p_buddy != null and p_player != null and p_buddy.get_size() == p_player.get_size(),
		"buddy portrait matches the other portraits")
	# A CharacterLook set to the buddy drives a sprite with the buddy sheet.
	var body := Node2D.new()
	var sprite := Sprite2D.new()
	sprite.name = "Sprite2D"
	body.add_child(sprite)
	var look := CharacterLook.new()
	look.character = &"buddy"
	body.add_child(look)
	t.root.add_child(body)
	await t.wait_frames(2)
	var atlas := sprite.texture as AtlasTexture
	t.check(look.get_character() == &"buddy" and atlas != null and atlas.atlas == buddy and sprite.hframes == 1,
		"a CharacterLook set to buddy shows a buddy frame")
	body.queue_free()
	await t.wait_frames(1)

	# --- Branding ----------------------------------------------------------------------------
	var icon_path := str(ProjectSettings.get_setting("application/config/icon"))
	t.check(icon_path == BRANDING + "icon.png", "project icon = assets/branding/icon.png")
	var icon: Texture2D = load(icon_path)
	t.check(icon != null and icon.get_size() == Vector2(1024, 1024), "app icon is 1024x1024")
	var icon_256: Texture2D = load(BRANDING + "icon_256.png")
	t.check(icon_256 != null and icon_256.get_size() == Vector2(256, 256), "256 px icon for small uses")
	t.check(_ico_sizes(BRANDING + "icon.ico") >= 6, "icon.ico holds the Windows sizes (16..256)")
	var splash_path := str(ProjectSettings.get_setting("application/boot_splash/image"))
	var splash: Texture2D = load(splash_path) if splash_path != "" else null
	t.check(splash_path == BRANDING + "splash.png" and splash != null and splash.get_size() == Vector2(1920, 1080),
		"boot splash = assets/branding/splash.png (1920x1080)")
	var bg: Color = ProjectSettings.get_setting("application/boot_splash/bg_color", Color.BLACK)
	var corner: Color = splash.get_image().get_pixel(0, 0) if splash else Color.BLACK
	t.check(_close(bg, corner, 0.05), "splash background colour matches the splash edge")

	# --- Logo ---------------------------------------------------------------------------------
	var logo := TitleLogo.new()
	t.check(logo.text_top == GameConfig.GAME_TITLE_TOP and logo.text_bottom == GameConfig.GAME_TITLE_BOTTOM,
		"the code-drawn logo spells GameConfig's title")
	t.check(logo.show_caps and logo.show_fence, "logo has its mushroom caps and the fence")
	logo.free()
	var title_scene := FileAccess.get_file_as_string("res://scenes/ui/title_screen/title_screen.tscn")
	t.check(not title_scene.contains("text_top") and not title_scene.contains("text_bottom"),
		"the title scene does not override the logo text")

	# --- No meme lines in owned text --------------------------------------------------------
	var arcade: Node = t.root.get_node("Arcade")
	var lines: Array = []
	lines.append_array(arcade.DODGE_TEXTS)
	lines.append_array(arcade.MULTI_KO_TEXTS)
	lines.append_array(arcade.RAID_TEXTS)
	lines.append_array(arcade.FAIL_TEXTS)
	lines.append_array(arcade.MULT_MILESTONE_TEXTS)
	for pair in arcade.NEIGHBOR_KO_TEXTS:
		lines.append(pair[0])
	var goblin: Script = load("res://scenes/fun/loot_goblin/loot_goblin.gd")
	lines.append_array(goblin.get_script_constant_map().get("TAUNTS", []))
	var village: Script = load("res://scenes/village/villager/village_lines.gd")
	var vconst := village.get_script_constant_map()
	lines.append_array(vconst.get("RED_NAMES", []))
	lines.append_array(vconst.get("BLUE_NAMES", []))
	for m in _medal_list():
		lines.append(str(m.get("name", "")))
	var hits: Array = []
	for line in lines:
		for w in MEME_WORDS:
			if str(line).to_upper().contains(w):
				hits.append(line)
	t.check(lines.size() > 40 and hits.is_empty(), "no meme lines in callouts, taunts, names, medals %s" % [hits])
	# Ids never change (save keys, Steam achievement ids).
	var ids: Array = _medal_list().map(func(m: Dictionary) -> StringName: return m.get("id", &""))
	t.check(&"trolled" in ids and &"u_mad" in ids and &"goblin_escapes" in ids, "renamed medals keep their ids")


## True when two sheets differ in at least a few sampled pixels (cap colour).
func _differs(a: Texture2D, b: Texture2D) -> bool:
	if a == null or b == null:
		return false
	var ia := a.get_image()
	var ib := b.get_image()
	var diff := 0
	for x in range(40, 120, 8):
		for y in range(10, 60, 5):
			if not _close(ia.get_pixel(x, y), ib.get_pixel(x, y), 0.08):
				diff += 1
	return diff > 10


func _close(a: Color, b: Color, tol: float) -> bool:
	return absf(a.r - b.r) <= tol and absf(a.g - b.g) <= tol and absf(a.b - b.b) <= tol


## Number of images in an .ico (header: reserved 0, type 1, count).
func _ico_sizes(path: String) -> int:
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		return 0
	var reserved := f.get_16()
	var kind := f.get_16()
	var count := f.get_16()
	return count if reserved == 0 and kind == 1 else 0


func _medal_list() -> Array:
	var catalog: Script = load("res://data/medals/medal_catalog.gd")
	return catalog.get_script_constant_map().get("MEDALS", [])
