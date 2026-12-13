class_name HowToPlay
extends Control
## "HOW TO PLAY": four illustrated steps (farm by day, fight by night, get
## stronger, arcade mayhem) and a strip of drawn keycaps for the controls.
## Used by the title screen and the pause menu. Esc / GOT IT closes it.

signal closed

const RED_SHROOM := preload("res://assets/sprites/characters/red_mushroom.png")
const BLUE_SHROOM := preload("res://assets/sprites/characters/blue_mushroom.png")
const RED_HOUSE := preload("res://assets/sprites/buildings/house_red.png")
const COIN := preload("res://assets/sprites/ui/icons/coin.png")
const FLOWER := preload("res://assets/sprites/ui/icons/flower.png")
const MOON := preload("res://assets/sprites/ui/icons/moon.png")
const SUN := preload("res://assets/sprites/ui/icons/sun.png")
const HEART := preload("res://assets/sprites/ui/icons/heart.png")

const STEPS := [
	{"title": "FARM BY DAY", "color": Color(1, 0.85, 0.35), "art": "farm",
		"text": "Plant seeds, water them, harvest the flowers and sell them at the shop for coins."},
	{"title": "FIGHT BY NIGHT", "color": Color(0.55, 0.7, 1.0), "art": "fight",
		"text": "Raiders come in waves. Aim with the mouse, click to shoot, R to reload. Then raid HIS house!"},
	{"title": "GROW YOUR TOWN", "color": Color(0.5, 1.0, 0.5), "art": "upgrade",
		"text": "Press T for the Town Hall. Each level unlocks new guns, buildings and lots. Build huts and defenses!"},
	{"title": "ARCADE MAYHEM", "color": Color(1, 0.55, 0.85), "art": "arcade",
		"text": "Combos multiply your score. Level up, pick a perk card, chase medals and the high score."},
]
const KEYS := [
	[["W", "A", "S", "D"], "Move"],
	[["MOUSE"], "Aim"],
	[["CLICK"], "Shoot"],
	[["SPACE"], "Attack"],
	[["R"], "Reload"],
	[["1-6"], "Weapons"],
	[["Q"], "Next weapon"],
	[["SHIFT"], "Roll"],
	[["E"], "Interact"],
	[["T"], "Town Hall"],
	[["ESC"], "Pause"],
	[["M"], "Mute"],
]

var _t: float = 0.0
var _arts: Array[Control] = []
var _ok: BouncyButton


static func create() -> HowToPlay:
	var screen := HowToPlay.new()
	screen.name = "HowToPlay"
	return screen


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	process_mode = Node.PROCESS_MODE_ALWAYS
	_build()
	modulate.a = 0.0
	create_tween().tween_property(self, "modulate:a", 1.0, 0.18)
	_ok.grab_focus.call_deferred()


func _process(delta: float) -> void:
	_t += delta
	for art in _arts:
		art.queue_redraw()
	queue_redraw()


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("pause") or event.is_action_pressed("ui_cancel"):
		close()
		get_viewport().set_input_as_handled()


func close() -> void:
	closed.emit()
	queue_free()


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Color(0.05, 0.04, 0.06, 0.94))


func _build() -> void:
	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(center)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 22)
	center.add_child(column)

	var title := MetaStyle.label("HOW TO PLAY", 84, MetaStyle.GOLD, true, 16)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	column.add_child(title)

	var steps := HBoxContainer.new()
	steps.add_theme_constant_override("separation", 22)
	steps.alignment = BoxContainer.ALIGNMENT_CENTER
	column.add_child(steps)
	for i in STEPS.size():
		steps.add_child(_make_step(i, STEPS[i]))

	var lose := MetaStyle.label("If your Town Hall gets flattened, it's GAME OVER. Every dawn the game saves.", 26, Color(1, 0.6, 0.55), false, 6)
	lose.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	column.add_child(lose)

	var keys_panel := PanelContainer.new()
	keys_panel.add_theme_stylebox_override("panel", MetaStyle.panel_box(Color(0.05, 0.03, 0.02), Color(0.14, 0.1, 0.08, 0.96), 22, 5))
	column.add_child(keys_panel)
	var keys := HFlowContainer.new()
	keys.add_theme_constant_override("h_separation", 34)
	keys.add_theme_constant_override("v_separation", 10)
	keys.alignment = FlowContainer.ALIGNMENT_CENTER
	keys.custom_minimum_size = Vector2(1640, 0)
	keys_panel.add_child(keys)
	for entry in KEYS:
		var group := HBoxContainer.new()
		group.add_theme_constant_override("separation", 6)
		for k in entry[0]:
			group.add_child(_make_key(k))
		var l := MetaStyle.label(entry[1], 26, MetaStyle.CREAM, false, 6)
		l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		group.add_child(l)
		keys.add_child(group)

	var bottom := HBoxContainer.new()
	bottom.alignment = BoxContainer.ALIGNMENT_CENTER
	column.add_child(bottom)
	_ok = MetaStyle.make_button("GOT IT!", MetaStyle.GREEN, 40, Vector2(320, 86))
	_ok.name = "BackButton"
	_ok.pressed.connect(close)
	bottom.add_child(_ok)


func _make_step(index: int, step: Dictionary) -> Control:
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", MetaStyle.panel_box((step.color as Color).darkened(0.35), Color(0.15, 0.11, 0.09, 0.97), 24, 5))
	panel.custom_minimum_size = Vector2(395, 470)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 8)
	panel.add_child(v)
	var head := MetaStyle.label("%d. %s" % [index + 1, step.title], 34, step.color, true, 9)
	head.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(head)
	var art := Control.new()
	art.custom_minimum_size = Vector2(340, 230)
	art.clip_contents = true
	var kind: String = step.art
	art.draw.connect(func() -> void: _draw_art(art, kind))
	_arts.append(art)
	v.add_child(art)
	var text := MetaStyle.label(step.text, 24, MetaStyle.CREAM, false, 5)
	text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	text.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	text.custom_minimum_size = Vector2(340, 0)
	v.add_child(text)
	return panel


func _make_key(key: String) -> Control:
	var cap := Control.new()
	var w := 54.0 if key.length() <= 2 else 26.0 + key.length() * 17.0
	cap.custom_minimum_size = Vector2(w, 58)
	cap.draw.connect(func() -> void:
		var r := Rect2(Vector2(0, 0), Vector2(w, 54))
		var base := StyleBoxFlat.new()
		base.bg_color = Color(0.62, 0.6, 0.58)
		base.border_color = MetaStyle.INK
		base.set_border_width_all(3)
		base.border_width_bottom = 9
		base.set_corner_radius_all(10)
		base.anti_aliasing = true
		cap.draw_style_box(base, r)
		var top := StyleBoxFlat.new()
		top.bg_color = Color(0.96, 0.94, 0.9)
		top.set_corner_radius_all(7)
		cap.draw_style_box(top, Rect2(Vector2(6, 5), Vector2(w - 12, 34)))
		var fs := 26 if key.length() <= 2 else 20
		var tw := MetaStyle.TITLE_FONT.get_string_size(key, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
		cap.draw_string(MetaStyle.TITLE_FONT, Vector2((w - tw) / 2.0, 22 + fs * 0.36), key, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(0.15, 0.1, 0.08)))
	return cap


# --- Little animated illustrations (drawn with game sprites + icons) -------------------

func _draw_art(art: Control, kind: String) -> void:
	var s := art.size
	var sky := Color(0.45, 0.72, 0.95) if kind != "fight" else Color(0.12, 0.14, 0.32)
	var sb := StyleBoxFlat.new()
	sb.bg_color = sky
	sb.set_corner_radius_all(16)
	art.draw_style_box(sb, Rect2(Vector2.ZERO, s))
	var ground := StyleBoxFlat.new()
	ground.bg_color = Color(0.35, 0.72, 0.3) if kind != "fight" else Color(0.16, 0.32, 0.2)
	ground.corner_radius_bottom_left = 16
	ground.corner_radius_bottom_right = 16
	art.draw_style_box(ground, Rect2(Vector2(0, s.y * 0.68), Vector2(s.x, s.y * 0.32)))
	var bob := absf(sin(_t * 4.0)) * 8.0
	match kind:
		"farm":
			art.draw_texture_rect(SUN, Rect2(Vector2(s.x - 74, 12), Vector2(56, 56)), false)
			_sprite(art, RED_SHROOM, Vector2(70, s.y * 0.82 - bob), 1.5)
			for i in 3:
				var grow := clampf(fmod(_t * 0.6 + i * 0.33, 1.0) * 1.4, 0.2, 1.0)
				var p := Vector2(150 + i * 60, s.y * 0.8)
				art.draw_texture_rect(FLOWER, Rect2(p - Vector2(22, 44) * grow, Vector2(44, 44) * grow), false)
			var coin_y := 60.0 + sin(_t * 3.0) * 10.0
			art.draw_texture_rect(COIN, Rect2(Vector2(s.x - 70, coin_y + 40), Vector2(48, 48)), false)
			_text(art, "+$$$", Vector2(s.x - 96, coin_y + 30), 26, MetaStyle.GOLD)
		"fight":
			art.draw_texture_rect(MOON, Rect2(Vector2(20, 14), Vector2(54, 54)), false)
			_sprite(art, RED_SHROOM, Vector2(110, s.y * 0.84 - bob), 1.6)
			_sprite(art, BLUE_SHROOM, Vector2(240, s.y * 0.84 - absf(sin(_t * 4.0 + 1.6)) * 8.0), -1.6)
			var gun := WeaponCatalog.get_by_id(&"pistol")
			if gun and gun.held_texture:
				var gs := gun.held_texture.get_size() * (70.0 / maxf(1.0, gun.held_texture.get_size().x))
				art.draw_texture_rect(gun.held_texture, Rect2(Vector2(128, s.y * 0.84 - bob - 70), gs), false)
			var shot := fmod(_t * 2.2, 1.0)
			var bx := lerpf(205.0, 300.0, shot)
			art.draw_line(Vector2(bx - 26, s.y * 0.84 - bob * 0.5 - 56), Vector2(bx, s.y * 0.84 - bob * 0.5 - 56), Color(1, 0.9, 0.4, 1.0 - shot), 5.0)
			var pop := 1.0 + 0.25 * absf(sin(_t * 6.0))
			_text(art, "BLAM!", Vector2(118, 70), int(40 * pop), Color(1, 0.85, 0.3), -0.15)
			_text(art, "WAVE 2/3", Vector2(s.x - 128, s.y - 12), 24, Color(1, 0.5, 0.45))
		"upgrade":
			_sprite(art, RED_HOUSE, Vector2(s.x * 0.36, s.y * 0.86), 0.95)
			var arrow_y := 40.0 - fmod(_t * 40.0, 40.0)
			for i in 2:
				var x := s.x * 0.72 + i * 44
				var pts := PackedVector2Array([Vector2(x, 80 + arrow_y), Vector2(x - 24, 112 + arrow_y), Vector2(x - 10, 112 + arrow_y),
						Vector2(x - 10, 150 + arrow_y), Vector2(x + 10, 150 + arrow_y), Vector2(x + 10, 112 + arrow_y), Vector2(x + 24, 112 + arrow_y)])
				art.draw_colored_polygon(pts, Color(0.45, 1, 0.4))
				var outline := pts.duplicate()
				outline.append(pts[0])
				art.draw_polyline(outline, MetaStyle.INK, 3.0)
			art.draw_texture_rect(HEART, Rect2(Vector2(s.x - 70, 18), Vector2(46, 46)), false)
		"arcade":
			var combo := 1 + int(_t * 4.0) % 25
			_text(art, "x%d COMBO!" % combo, Vector2(22, 54), 38, Color(1, 0.55, 0.85), sin(_t * 3.0) * 0.05)
			_text(art, "SCORE " + MetaStyle.thousands(int(_t * 731.0) % 100000), Vector2(22, 104), 34, MetaStyle.GOLD)
			for i in 4:
				var medal: Dictionary = [{"tier": &"bronze", "icon": &"bolt"}, {"tier": &"silver", "icon": &"boom"},
						{"tier": &"gold", "icon": &"star"}, {"tier": &"platinum", "icon": &"trophy"}][i]
				var tex := MedalCatalog.get_icon(medal)
				if tex:
					var y := s.y - 16.0 - absf(sin(_t * 3.0 + i)) * 12.0
					art.draw_texture_rect(tex, Rect2(Vector2(14 + i * 80, y - 76), Vector2(76, 76)), false)


func _sprite(art: Control, tex: Texture2D, feet: Vector2, scale_x: float) -> void:
	var sz := tex.get_size() * absf(scale_x)
	var rect := Rect2(feet - Vector2(sz.x / 2.0, sz.y), sz)
	if scale_x < 0.0:  # negative width = flipped, position stays the left edge
		rect.size.x = -sz.x
	art.draw_texture_rect(tex, rect, false)


func _text(art: Control, text: String, pos: Vector2, fs: int, color: Color, tilt: float = 0.0) -> void:
	art.draw_set_transform(pos, tilt, Vector2.ONE)
	art.draw_string_outline(MetaStyle.TITLE_FONT, Vector2.ZERO, text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, 10, MetaStyle.INK)
	art.draw_string(MetaStyle.TITLE_FONT, Vector2.ZERO, text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, color)
	art.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
