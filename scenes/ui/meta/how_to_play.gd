class_name HowToPlay
extends Control
## "HOW TO PLAY": four pages of illustrated cards (BASICS, WIN THE FEUD, TWO PLAYERS)
## and a CONTROLS page with keyboard + gamepad buttons. Used by the title screen and
## the pause menu. Tabs: click / focus them, or Q / E, LB / RB. Esc / B / GOT IT closes.
## [ONB] v0.9 onboarding stream: pages, gamepad caps (TutorialBubble.make_cap).

signal closed

const RED_SHROOM := preload("res://assets/sprites/characters/red_mushroom.png")
const BLUE_SHROOM := preload("res://assets/sprites/characters/blue_mushroom.png")
const RED_HOUSE := preload("res://assets/sprites/buildings/house_red.png")
const BLUE_HOUSE := preload("res://assets/sprites/buildings/house_blue.png")
const COIN := preload("res://assets/sprites/ui/icons/coin.png")
const FLOWER := preload("res://assets/sprites/ui/icons/flower.png")
const MOON := preload("res://assets/sprites/ui/icons/moon.png")
const SUN := preload("res://assets/sprites/ui/icons/sun.png")
const HEART := preload("res://assets/sprites/ui/icons/heart.png")
const STAR := preload("res://assets/sprites/ui/icons/star.png")
const SKULL := preload("res://assets/sprites/ui/icons/skull.png")
## Read for RUN_NIGHTS without a hard compile-time dependency on the run stream's constant.
const CONFIG_PATH := "res://data/game_config.gd"
## Player 2's cap colour in co-op (the buddy).
const BUDDY_TINT := Color(1, 0.72, 0.3)

const PAGES := [
	{"tab": "BASICS", "color": Color(1, 0.74, 0.16),
		"footer": "If your Town Hall gets flattened, it's GAME OVER. Every dawn the game saves."},
	{"tab": "WIN THE FEUD", "color": Color(0.92, 0.32, 0.25),
		"footer": "LOSE: your Town Hall falls. Difficulty (EASY..BRUTAL) is in the settings, the grudge level is per run."},
	{"tab": "TWO PLAYERS", "color": Color(0.27, 0.56, 0.98),
		"footer": "Player 1: keyboard + mouse or a controller. Player 2 needs a controller."},
	{"tab": "CONTROLS", "color": Color(0.36, 0.78, 0.26),
		"footer": "Plug in a controller any time: the button hints switch by themselves."},
]
const STEPS := [
	{"title": "FARM BY DAY", "color": Color(1, 0.85, 0.35), "art": "farm",
		"text": "Plant seeds, water them, harvest the flowers and sell them at the shop for coins."},
	{"title": "FIGHT BY NIGHT", "color": Color(0.55, 0.7, 1.0), "art": "fight",
		"text": "Raiders come in waves. Aim with the mouse, click to shoot, R to reload. Then raid HIS house!"},
	{"title": "GROW YOUR TOWN", "color": Color(0.5, 1.0, 0.5), "art": "upgrade",
		"text": "Press T for the Town Hall. Each level unlocks new guns, buildings and lots. Build huts and defenses!"},
	{"title": "ARCADE MAYHEM", "color": Color(1, 0.55, 0.85), "art": "arcade",
		"text": "Combos multiply your score. Level up for a full heal and coins, chase medals and the high score."},
]
const WIN_STEPS := [
	{"title": "FINAL NIGHT", "color": Color(1, 0.45, 0.4), "art": "final",
		"text": "A run lasts about {nights} nights. The last one is a blood-moon finale with MEGA BLUE. See the dawn with your Town Hall standing: HE MOVED OUT!"},
	{"title": "THREE STRIKES", "color": Color(1, 0.7, 0.3), "art": "strikes",
		"text": "Flatten his house on 3 different nights and you win early. Raid him after his waves!"},
	{"title": "GRUDGE LEVELS", "color": Color(0.75, 0.55, 1.0), "art": "grudge",
		"text": "Pick a grudge level 0-10 when you start a run. Win at level N to unlock N+1. Every level adds one nasty twist."},
	{"title": "LEGACY", "color": Color(1, 0.85, 0.35), "art": "legacy",
		"text": "Every run earns legacy points (nights, KOs, a win bonus). Spend them on the LEGACY screen for permanent unlocks."},
]
const DUO_STEPS := [
	{"title": "CO-OP", "color": Color(1, 0.72, 0.3), "art": "coop",
		"text": "Player 2 is your buddy, a yellow-cap mushroom: farms, chops, shoots and gets back up at the Town Hall."},
	{"title": "VERSUS", "color": Color(0.55, 0.7, 1.0), "art": "versus",
		"text": "Player 2 IS the blue neighbor. Raid your friend's farm tonight! If the red Town Hall falls, blue wins."},
	{"title": "JOIN IN", "color": Color(0.5, 1.0, 0.5), "art": "join",
		"text": "Pick CO-OP or VERSUS when you start a new run, then player 2 presses A on a controller."},
	{"title": "REMOTE PLAY", "color": Color(1, 0.55, 0.85), "art": "remote",
		"text": "On Steam, Remote Play Together works too: your online friend shows up as a controller."},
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
const PAD_KEYS := [
	[["L-stick"], "Move"],
	[["R-stick"], "Aim"],
	[["RT", "X"], "Attack / shoot"],
	[["A"], "Interact"],
	[["B", "LT"], "Roll"],
	[["Y"], "Reload"],
	[["RB"], "Next weapon"],
	[["BACK"], "Town Hall"],
	[["START"], "Pause"],
	[["LB"], "Spore bomb (versus P2)"],
]

var page: int = 0
var _nights: int = 10
var _t: float = 0.0
var _arts: Array[Control] = []
var _ok: BouncyButton
var _tabs: Array[BouncyButton] = []
var _pages: Array[Control] = []
var _footer: Label
var _prev_cap: HBoxContainer
var _next_cap: HBoxContainer

## Card backgrounds that aren't plain day / night.
const SKIES := {
	"final": Color(0.32, 0.06, 0.08),
	"grudge": Color(0.24, 0.14, 0.36),
	"legacy": Color(0.36, 0.24, 0.1),
	"join": Color(0.14, 0.26, 0.2),
	"remote": Color(0.3, 0.12, 0.3),
}


static func create() -> HowToPlay:
	var screen := HowToPlay.new()
	screen.name = "HowToPlay"
	return screen


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	process_mode = Node.PROCESS_MODE_ALWAYS
	_build()
	show_page(0)
	Events.input_device_changed.connect(func(_player: int, _pad: bool) -> void: _refresh_tab_caps())
	modulate.a = 0.0
	create_tween().tween_property(self, "modulate:a", 1.0, 0.18)
	_ok.grab_focus.call_deferred()


func _process(delta: float) -> void:
	_t += delta
	for art in _arts:
		if art.is_visible_in_tree():
			art.queue_redraw()


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("pause") or event.is_action_pressed("ui_cancel"):
		close()
		get_viewport().set_input_as_handled()
		return
	var step := 0
	if event is InputEventKey and event.pressed and not event.echo:
		if event.keycode == KEY_Q or event.keycode == KEY_PAGEUP:
			step = -1
		elif event.keycode == KEY_E or event.keycode == KEY_PAGEDOWN:
			step = 1
	elif event is InputEventJoypadButton and event.pressed:
		if event.button_index == JOY_BUTTON_LEFT_SHOULDER:
			step = -1
		elif event.button_index == JOY_BUTTON_RIGHT_SHOULDER:
			step = 1
	if step != 0:
		show_page(wrapi(page + step, 0, PAGES.size()), true)
		get_viewport().set_input_as_handled()


func close() -> void:
	closed.emit()
	queue_free()


## Switches the page (0 BASICS, 1 WIN THE FEUD, 2 TWO PLAYERS, 3 CONTROLS).
func show_page(index: int, sound: bool = false) -> void:
	page = clampi(index, 0, PAGES.size() - 1)
	for i in _pages.size():
		_pages[i].visible = i == page
	for i in _tabs.size():
		var on := i == page
		MetaStyle.style_button(_tabs[i], (PAGES[i].color as Color) if on else MetaStyle.WOOD.darkened(0.25), 30 if on else 26, 18)
		_tabs[i].modulate = Color.WHITE if on else Color(0.85, 0.82, 0.78)
	if _footer:
		_footer.text = PAGES[page].footer
		_footer.add_theme_color_override("font_color", (PAGES[page].color as Color).lightened(0.35))
	if sound:
		UiKit.cue(&"ui_tab")


func get_page_count() -> int:
	return PAGES.size()


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Color(0.05, 0.04, 0.06, 0.94))


func _build() -> void:
	_nights = _run_nights()
	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(center)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 20)
	center.add_child(column)

	var title := MetaStyle.label("HOW TO PLAY", 80, MetaStyle.GOLD, true, 16)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	column.add_child(title)

	var tab_row := HBoxContainer.new()
	tab_row.name = "Tabs"
	tab_row.alignment = BoxContainer.ALIGNMENT_CENTER
	tab_row.add_theme_constant_override("separation", 16)
	column.add_child(tab_row)
	_prev_cap = HBoxContainer.new()
	tab_row.add_child(_prev_cap)
	for i in PAGES.size():
		var tab := MetaStyle.make_button(PAGES[i].tab, MetaStyle.WOOD, 28, Vector2(250, 70))
		tab.name = "Tab%d" % i
		tab.pressed.connect(show_page.bind(i, true))
		tab.focus_entered.connect(func() -> void:
			if page != i:
				show_page(i, true))
		tab_row.add_child(tab)
		_tabs.append(tab)
	_next_cap = HBoxContainer.new()
	tab_row.add_child(_next_cap)
	_refresh_tab_caps()

	var stack := Control.new()
	stack.custom_minimum_size = Vector2(1680, 520)
	column.add_child(stack)
	for list in [STEPS, WIN_STEPS, DUO_STEPS]:
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 22)
		row.alignment = BoxContainer.ALIGNMENT_CENTER
		row.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		stack.add_child(row)
		for i in list.size():
			row.add_child(_make_step(i, list[i]))
		_pages.append(row)
	var controls := _make_controls_page()
	controls.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	stack.add_child(controls)
	_pages.append(controls)

	_footer = MetaStyle.label("", 26, Color(1, 0.6, 0.55), false, 6)
	_footer.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	column.add_child(_footer)

	var bottom := HBoxContainer.new()
	bottom.alignment = BoxContainer.ALIGNMENT_CENTER
	column.add_child(bottom)
	_ok = MetaStyle.make_button("GOT IT!", MetaStyle.GREEN, 40, Vector2(320, 86))
	_ok.name = "BackButton"
	_ok.pressed.connect(close)
	bottom.add_child(_ok)
	# Pad / arrow keys: up from GOT IT lands on the current tab.
	_ok.focus_neighbor_top = _ok.get_path_to(_tabs[0])
	for tab in _tabs:
		tab.focus_neighbor_bottom = tab.get_path_to(_ok)
	_ok.focus_entered.connect(func() -> void: _ok.focus_neighbor_top = _ok.get_path_to(_tabs[page]))


## "Q / E" or "LB / RB" next to the tabs, whichever the player used last.
func _refresh_tab_caps() -> void:
	if _prev_cap == null:
		return
	var pad := Controls.using_pad(1)
	for pair in [[_prev_cap, "LB" if pad else "Q"], [_next_cap, "RB" if pad else "E"]]:
		var box: HBoxContainer = pair[0]
		for c in box.get_children():
			c.queue_free()
		var cap := TutorialBubble.make_cap(pair[1], pad)
		cap.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		box.add_child(cap)


func _make_step(index: int, step: Dictionary) -> Control:
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", MetaStyle.panel_box((step.color as Color).darkened(0.35), Color(0.15, 0.11, 0.09, 0.97), 24, 5))
	panel.custom_minimum_size = Vector2(395, 490)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 8)
	panel.add_child(v)
	var head := MetaStyle.label("%d. %s" % [index + 1, tr(step.title)], 34, step.color, true, 9)
	head.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(head)
	var art := Control.new()
	art.custom_minimum_size = Vector2(340, 230)
	art.clip_contents = true
	var kind: String = step.art
	art.draw.connect(func() -> void: _draw_art(art, kind))
	_arts.append(art)
	v.add_child(art)
	var text := MetaStyle.label((step.text as String).format({"nights": _nights}), 24, MetaStyle.CREAM, false, 5)
	text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	text.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	text.custom_minimum_size = Vector2(340, 0)
	v.add_child(text)
	return panel


## Nights in a run (RUN stream's GameConfig.RUN_NIGHTS; 10 until it exists).
static func _run_nights() -> int:
	var config: Script = load(CONFIG_PATH)
	return int(config.get_script_constant_map().get("RUN_NIGHTS", 10)) if config else 10


func _make_controls_page() -> Control:
	var row := HBoxContainer.new()
	row.name = "ControlsPage"
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 30)
	row.add_child(_make_controls_panel("KEYBOARD + MOUSE", MetaStyle.GOLD, KEYS, false))
	row.add_child(_make_controls_panel("GAMEPAD", Color(0.5, 1.0, 0.5), PAD_KEYS, true))
	return row


func _make_controls_panel(title: String, color: Color, keys: Array, pad: bool) -> Control:
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", MetaStyle.panel_box(color.darkened(0.45), Color(0.12, 0.09, 0.07, 0.97), 24, 5))
	panel.custom_minimum_size = Vector2(810, 510)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 14)
	panel.add_child(v)
	var head := MetaStyle.label(title, 38, color, true, 9)
	head.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(head)
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 40)
	grid.add_theme_constant_override("v_separation", 12)
	v.add_child(grid)
	for entry in keys:
		var group := HBoxContainer.new()
		group.add_theme_constant_override("separation", 6)
		group.custom_minimum_size = Vector2(350, 58)
		for k in entry[0]:
			var cap := TutorialBubble.make_cap(k, true) if pad else _make_key(k)
			cap.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			group.add_child(cap)
		var l := MetaStyle.label(entry[1], 25, MetaStyle.CREAM, false, 6)
		l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		l.size_flags_vertical = Control.SIZE_FILL
		group.add_child(l)
		grid.add_child(group)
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
	var night := kind in ["fight", "strikes", "versus"]
	var sky: Color = SKIES.get(kind, Color(0.12, 0.14, 0.32) if night else Color(0.45, 0.72, 0.95))
	var sb := StyleBoxFlat.new()
	sb.bg_color = sky
	sb.set_corner_radius_all(16)
	art.draw_style_box(sb, Rect2(Vector2.ZERO, s))
	var ground := StyleBoxFlat.new()
	ground.bg_color = Color(0.16, 0.32, 0.2) if night or kind == "final" else Color(0.35, 0.72, 0.3)
	if kind in ["join", "remote", "grudge", "legacy"]:
		ground.bg_color = sky.darkened(0.3)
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
			_text(art, tr("x%d COMBO!") % combo, Vector2(22, 54), 38, Color(1, 0.55, 0.85), sin(_t * 3.0) * 0.05)
			_text(art, "SCORE " + MetaStyle.thousands(int(_t * 731.0) % 100000), Vector2(22, 104), 34, MetaStyle.GOLD)
			for i in 4:
				var medal: Dictionary = [{"tier": &"bronze", "icon": &"bolt"}, {"tier": &"silver", "icon": &"boom"},
						{"tier": &"gold", "icon": &"star"}, {"tier": &"platinum", "icon": &"trophy"}][i]
				var tex := MedalCatalog.get_icon(medal)
				if tex:
					var y := s.y - 16.0 - absf(sin(_t * 3.0 + i)) * 12.0
					art.draw_texture_rect(tex, Rect2(Vector2(14 + i * 80, y - 76), Vector2(76, 76)), false)

		"final":
			var glow := 0.6 + 0.4 * absf(sin(_t * 2.0))
			art.draw_circle(Vector2(s.x - 70, 62), 42.0, Color(1, 0.25, 0.2, 0.35 * glow))
			art.draw_circle(Vector2(s.x - 70, 62), 32.0, Color(0.95, 0.22, 0.18))
			_sprite(art, RED_SHROOM, Vector2(70, s.y * 0.86 - bob), 1.3)
			var mega_scale := 2.6 + 0.08 * sin(_t * 3.0)
			_sprite(art, BLUE_SHROOM, Vector2(220, s.y * 0.92), -mega_scale, Color(0.75, 0.85, 1.25))
			_text(art, tr("NIGHT %d/%d") % [_nights, _nights], Vector2(14, 34), 26, Color(1, 0.6, 0.5))
			var pop := 1.0 + 0.15 * absf(sin(_t * 5.0))
			_text(art, "MEGA BLUE!", Vector2(150, s.y - 14), int(30 * pop), Color(0.6, 0.8, 1.0), -0.08)
		"strikes":
			art.draw_texture_rect(MOON, Rect2(Vector2(14, 12), Vector2(48, 48)), false)
			var strikes := int(_t * 1.2) % 4
			var shake := Vector2(sin(_t * 40.0), 0) * (3.0 if strikes > 0 and fmod(_t * 1.2, 1.0) < 0.25 else 0.0)
			_sprite(art, BLUE_HOUSE, Vector2(s.x * 0.62, s.y * 0.9) + shake, 0.55)
			for i in 3:
				var c := Vector2(s.x - 168 + i * 56, 36)
				art.draw_circle(c, 22.0, Color(0.2, 0.08, 0.08))
				art.draw_arc(c, 22.0, 0.0, TAU, 28, MetaStyle.INK, 3.0, true)
				if i < strikes:
					art.draw_line(c + Vector2(-11, -11), c + Vector2(11, 11), Color(1, 0.35, 0.25), 6.0, true)
					art.draw_line(c + Vector2(11, -11), c + Vector2(-11, 11), Color(1, 0.35, 0.25), 6.0, true)
			_sprite(art, RED_SHROOM, Vector2(56, s.y * 0.88 - bob), 1.3)
			if strikes == 3:
				_text(art, "YOU WIN!", Vector2(100, 120), 40, MetaStyle.GOLD, -0.1)
		"grudge":
			var level := int(_t * 1.5) % 11
			for i in 11:
				var h := 16.0 + i * 15.0
				var r := Rect2(Vector2(16 + i * 29, s.y - 16 - h), Vector2(24, h))
				var col := Color(0.75, 0.55, 1.0) if i <= level else Color(0.34, 0.26, 0.44)
				art.draw_rect(r, col)
				art.draw_rect(r, MetaStyle.INK, false, 2.0)
			var top := Vector2(16 + level * 29 + 12, s.y - 16 - (16.0 + level * 15.0))
			art.draw_texture_rect(SKULL, Rect2(top - Vector2(20, 46), Vector2(40, 40)), false)
			_text(art, tr("GRUDGE %d") % level, Vector2(18, 40), 32, Color(0.85, 0.7, 1.0))
		"legacy":
			for i in 6:
				var k := fmod(_t * 0.5 + i / 6.0, 1.0)
				var p := Vector2(40 + i * 52, s.y - 20 - k * 170)
				var a := 1.0 - k
				art.draw_texture_rect(STAR, Rect2(p - Vector2(18, 18), Vector2(36, 36)), false, Color(1, 1, 1, a))
			var pts := 50 * (1 + int(_t * 2.0) % 9)
			_text(art, "+%d" % pts, Vector2(20, 64), 44, MetaStyle.GOLD)
			_text(art, "LEGACY", Vector2(20, 112), 30, Color(1, 0.92, 0.65))
			var pulse := 1.0 + 0.12 * absf(sin(_t * 4.0))
			_text(art, "UNLOCKED!", Vector2(150, s.y - 30), int(30 * pulse), Color(0.5, 1, 0.45), -0.08)
		"coop":
			art.draw_texture_rect(SUN, Rect2(Vector2(s.x - 70, 12), Vector2(52, 52)), false)
			_sprite(art, RED_SHROOM, Vector2(95, s.y * 0.84 - bob), 1.5)
			_sprite(art, RED_SHROOM, Vector2(225, s.y * 0.84 - absf(sin(_t * 4.0 + 1.3)) * 8.0), -1.5, BUDDY_TINT)
			_tag(art, "P1", Vector2(95, 34), Color(1, 0.45, 0.4))
			_tag(art, "P2", Vector2(225, 34), BUDDY_TINT)
			art.draw_texture_rect(HEART, Rect2(Vector2(140, 60 - bob * 0.5), Vector2(40, 40)), false)
		"versus":
			art.draw_texture_rect(MOON, Rect2(Vector2(s.x / 2.0 - 24, 10), Vector2(48, 48)), false)
			_sprite(art, RED_SHROOM, Vector2(80, s.y * 0.86 - bob), 1.5)
			_sprite(art, BLUE_SHROOM, Vector2(260, s.y * 0.86 - absf(sin(_t * 4.0 + 1.6)) * 8.0), -1.5)
			_tag(art, "P1", Vector2(80, 40), Color(1, 0.45, 0.4))
			_tag(art, "P2", Vector2(260, 40), Color(0.55, 0.7, 1.0))
			var vs_pop := 1.0 + 0.2 * absf(sin(_t * 5.0))
			_text(art, "VS", Vector2(s.x / 2.0 - 28 * vs_pop, s.y * 0.6), int(56 * vs_pop), Color(1, 0.85, 0.3), -0.1)
		"join":
			_draw_pad(art, Vector2(s.x / 2.0, s.y * 0.56), 1.25, true)
			var blink := fmod(_t, 1.0) < 0.6
			if blink:
				_text(art, "PRESS A", Vector2(s.x / 2.0 - 70, 46), 36, Color(0.5, 1, 0.45))
			_tag(art, "P2", Vector2(s.x / 2.0, s.y - 18), BUDDY_TINT)
		"remote":
			_draw_pad(art, Vector2(80, s.y * 0.64), 0.75, false)
			_draw_pad(art, Vector2(s.x - 80, s.y * 0.64), 0.75, true)
			for i in 6:
				var k := fmod(_t * 0.8 + i / 6.0, 1.0)
				var p := Vector2(lerpf(130.0, s.x - 130.0, k), s.y * 0.5 - sin(k * PI) * 70.0)
				art.draw_circle(p, 6.0, Color(1, 0.7, 0.95, 1.0 - absf(k - 0.5)))
			_text(art, "ONLINE!", Vector2(s.x / 2.0 - 62, 48), 34, Color(1, 0.6, 0.9))


func _sprite(art: Control, tex: Texture2D, feet: Vector2, scale_x: float, tint: Color = Color.WHITE) -> void:
	var sz := tex.get_size() * absf(scale_x)
	var rect := Rect2(feet - Vector2(sz.x / 2.0, sz.y), sz)
	if scale_x < 0.0:  # negative width = flipped, position stays the left edge
		rect.size.x = -sz.x
	art.draw_texture_rect(tex, rect, false, tint)


## "P1" / "P2" name tag centred on `pos`.
func _tag(art: Control, text: String, pos: Vector2, color: Color) -> void:
	var r := Rect2(pos - Vector2(26, 18), Vector2(52, 34))
	var sb := StyleBoxFlat.new()
	sb.bg_color = color
	sb.border_color = MetaStyle.INK
	sb.set_border_width_all(3)
	sb.set_corner_radius_all(10)
	art.draw_style_box(sb, r)
	var tw := MetaStyle.TITLE_FONT.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, 24).x
	art.draw_string(MetaStyle.TITLE_FONT, Vector2(pos.x - tw / 2.0, pos.y + 9), text, HORIZONTAL_ALIGNMENT_LEFT, -1, 24, MetaStyle.INK)


## A little controller drawing; `pulse` makes the A button throb.
func _draw_pad(art: Control, c: Vector2, k: float, pulse: bool) -> void:
	var body := Color(0.2, 0.2, 0.24)
	art.draw_circle(c + Vector2(-58, 22) * k, 34.0 * k, body)
	art.draw_circle(c + Vector2(58, 22) * k, 34.0 * k, body)
	var sb := StyleBoxFlat.new()
	sb.bg_color = body
	sb.set_corner_radius_all(int(36 * k))
	art.draw_style_box(sb, Rect2(c - Vector2(92, 40) * k, Vector2(184, 80) * k))
	art.draw_circle(c + Vector2(-44, -6) * k, 14.0 * k, Color(0.42, 0.42, 0.48))
	art.draw_circle(c + Vector2(18, 16) * k, 12.0 * k, Color(0.42, 0.42, 0.48))
	var a_scale := (1.0 + 0.3 * absf(sin(_t * 5.0))) if pulse else 1.0
	var buttons := [[Vector2(52, 10), Color(0.35, 0.8, 0.3), a_scale], [Vector2(70, -8), Color(0.9, 0.3, 0.25), 1.0],
			[Vector2(34, -8), Color(0.3, 0.55, 1.0), 1.0], [Vector2(52, -26), Color(1, 0.8, 0.2), 1.0]]
	for b in buttons:
		art.draw_circle(c + (b[0] as Vector2) * k, 8.0 * k * float(b[2]), b[1])


func _text(art: Control, text: String, pos: Vector2, fs: int, color: Color, tilt: float = 0.0) -> void:
	text = tr(text)
	art.draw_set_transform(pos, tilt, Vector2.ONE)
	art.draw_string_outline(MetaStyle.TITLE_FONT, Vector2.ZERO, text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, 10, MetaStyle.INK)
	art.draw_string(MetaStyle.TITLE_FONT, Vector2.ZERO, text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, color)
	art.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
