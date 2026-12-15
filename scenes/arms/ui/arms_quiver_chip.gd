class_name ArmsQuiverChip
extends Control
## v0.10 [ARMS]: the quiver on the HUD's weapon card. The card (WeaponCard, a file nobody
## edits) keeps the last Events.ammo_changed per weapon but only draws ammo for guns; for
## everything else it paints an infinity sign. This chip is a child the ArmsField hangs on
## that card: while a bow is in hand it covers the sign with the arrows left, the arrow
## pips, the "making arrows" bar and a "press R" nudge when the quiver is empty.
## It reads the same event the card stores, so it shows exactly what the card was told.
## (Merge note: if WeaponCard.is_gun() ever learns to draw any weapon whose ammo size is
## above zero, delete this file and the _attach_chip() call in arms_field.gd.)

const ARROW_ICON := "res://assets/sprites/weapons/hd/arrow.png"
const WELL := Color(0.24, 0.18, 0.14)
const CARD_H := 112.0
const WIDTH := 104.0

var arrows: int = 0
var capacity: int = 0
var crafting: bool = false

var _weapon: WeaponData = null
var _t: float = 0.0
var _kick: float = 0.0
var _icon: Texture2D = null


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_icon = BuildingArt.load_tex(ARROW_ICON)
	Events.ammo_changed.connect(_on_ammo_changed)
	Events.weapon_equipped.connect(func(_id: StringName) -> void: _refresh())
	_refresh()


func _refresh() -> void:
	_weapon = GameState.get_equipped_weapon()
	visible = ArmsQuiver.is_bow(_weapon)
	if visible:
		arrows = GameState.get_arrows()
		capacity = GameState.get_arrow_capacity()
	queue_redraw()


func _on_ammo_changed(id: StringName, in_magazine: int, magazine_size: int, is_reloading: bool) -> void:
	_weapon = GameState.get_equipped_weapon()
	if not ArmsQuiver.is_bow(_weapon) or id != _weapon.id or magazine_size <= 0:
		_refresh()
		return
	if in_magazine < arrows:
		_kick = 1.0
	arrows = in_magazine
	capacity = magazine_size
	crafting = is_reloading
	visible = true
	queue_redraw()


func _process(delta: float) -> void:
	if not visible:
		return
	_t += delta
	_kick = maxf(0.0, _kick - delta * 8.0)
	queue_redraw()


func _draw() -> void:
	if capacity <= 0:
		return
	var card := get_parent() as Control
	# (The card bobs up when you swap weapons: ride along.)
	var pop: float = float(card.get(&"_pop")) if card and card.get(&"_pop") != null else 0.0
	var top := size.y - CARD_H - 6.0 * sin(pop * PI)
	var well := Rect2(Vector2(size.x - WIDTH - 10.0, top + 10.0), Vector2(WIDTH, CARD_H - 20.0))
	draw_style_box(UiKit.box(WELL, 16), well)
	var empty := arrows <= 0
	var low := arrows <= maxi(1, capacity / 4)
	var color := Color.WHITE
	if empty:
		color = UiKit.DENY
	elif low:
		color = Color(1, 0.75, 0.3)
	if _icon:
		draw_texture_rect(_icon, UiKit.fit_rect(_icon, Rect2(well.position + Vector2(6, 8), Vector2(40, 22)), 1.0), false)
	UiKit.text(self, UiKit.TITLE_FONT, Vector2(well.end.x - 44, well.position.y + 28), "/ %d" % capacity, 18, Color(1, 1, 1, 0.6), 5)
	var sc := 1.0 + 0.18 * _kick
	draw_set_transform(Vector2(well.get_center().x, well.position.y + 56), 0.0, Vector2(sc, sc))
	UiKit.text(self, UiKit.TITLE_FONT, Vector2(-well.size.x / 2.0, 6), str(arrows), 40, color, 9, HORIZONTAL_ALIGNMENT_CENTER, well.size.x)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	var strip := Rect2(Vector2(well.position.x + 8, well.end.y - 22), Vector2(well.size.x - 16, 12))
	if crafting:
		var quiver := ArmsQuiver.find(self)
		var p := quiver.get_craft_progress() if quiver else 0.0
		UiKit.draw_bar(self, strip.grow_individual(0, 2, 0, 2), p, Color(0.85, 0.65, 0.35), -1.0, 0.0, 4)
	elif empty:
		var blink := 0.55 + 0.45 * sin(_t * 10.0)
		var text := tr("NO WOOD") if GameState.wood < 1 else tr("PRESS %s!") % Controls.prompt(&"reload")
		UiKit.draw_pill(self, strip.get_center(), text, 14, Color(UiKit.DENY, blink), Color.WHITE, Vector2(7, 2))
	else:
		var gap := 2.0
		var w := (strip.size.x - gap * (capacity - 1)) / capacity
		if w >= 1.5:
			for i in capacity:
				var pr := Rect2(Vector2(strip.position.x + i * (w + gap), strip.position.y), Vector2(w, strip.size.y))
				draw_rect(pr, Color(0.95, 0.82, 0.5) if i < arrows else Color(1, 1, 1, 0.12))
		else:
			UiKit.draw_bar(self, strip, float(arrows) / capacity, Color(0.95, 0.82, 0.5))
