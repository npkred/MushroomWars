class_name FolkUi
extends RefCounted
## v0.12 FOLK: small builders shared by the talk menu and the journal (labels, cards,
## hearts, portraits cut from the character sheets).

const SHEET_DIR := "res://assets/sprites/characters/hd/"
const CARD := Color(0.2, 0.15, 0.12, 0.96)
const CARD_DARK := Color(0.15, 0.11, 0.1, 0.96)
const PAPER := Color(0.93, 0.88, 0.74)
const PAPER_INK := Color(0.2, 0.13, 0.08)
const HEART_ON := Color(1.0, 0.36, 0.42)
const HEART_OFF := Color(0.3, 0.24, 0.24, 0.9)
const REACTION_COLORS := {&"loved": Color(1.0, 0.5, 0.6), &"liked": Color(0.6, 1.0, 0.5),
	&"neutral": Color(0.86, 0.84, 0.76), &"disliked": Color(0.72, 0.6, 0.9)}
const REACTION_WORDS := {&"loved": "loves it", &"liked": "likes it", &"neutral": "shrugs", &"disliked": "hates it"}


static func label(s: String, font_size: int, color: Color = UiKit.CREAM, title: bool = true) -> Label:
	var l := MetaStyle.label(s, font_size, color, title)
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	return l


static func wrapped(s: String, font_size: int, color: Color = UiKit.CREAM, title: bool = false) -> Label:
	var l := label(s, font_size, color, title)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return l


static func card(tint: Color = CARD) -> PanelContainer:
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", UiKit.sub_panel(tint, 20))
	return p


static func vbox(sep: int = 8) -> VBoxContainer:
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", sep)
	return v


static func hbox(sep: int = 12) -> HBoxContainer:
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", sep)
	return h


static func icon(tex: Texture2D, px: float, tint: Color = Color.WHITE) -> TextureRect:
	var t := TextureRect.new()
	t.texture = tex
	t.custom_minimum_size = Vector2(px, px)
	t.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	t.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	t.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	t.mouse_filter = Control.MOUSE_FILTER_IGNORE
	t.modulate = tint
	return t


## Five hearts, `hearts` of them red.
static func hearts_row(hearts: int, px: float = 34.0) -> HBoxContainer:
	var row := hbox(4)
	for i in 5:
		row.add_child(icon(UiKit.HEART, px, HEART_ON if i < hearts else HEART_OFF))
	return row


## The first frame of a character sheet as a picture.
static func portrait(sheet: StringName, px: Vector2) -> TextureRect:
	var atlas := AtlasTexture.new()
	atlas.atlas = load(SHEET_DIR + String(sheet) + ".png")
	atlas.region = Rect2(Vector2(18, 4), Vector2(124, 138))
	var t := TextureRect.new()
	t.texture = atlas
	t.custom_minimum_size = px
	t.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	t.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	t.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return t


## "Flowers x6" / "Honey x3": what a cost or reward dictionary says, translated.
static func goods_text(goods: Dictionary) -> String:
	var parts: PackedStringArray = []
	for what: String in goods:
		parts.append("%s x%d" % [FolkCatalog.item_name(StringName(what)), int(goods[what])])
	return ", ".join(parts)
