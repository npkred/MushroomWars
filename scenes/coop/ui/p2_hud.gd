class_name P2Hud
extends CanvasLayer
## v0.9 [VS]: player 2's HUD panel (bottom-right, over player 2's half of the split
## screen): "P2" badge + who they play, health bar, weapon + ammo / reload (co-op
## buddy) or gun / bomb / dodge readiness (versus neighbor), the thing in reach with
## player 2's button ("[A] Water plant"), the respawn countdown, and in versus the
## score line (P1 vs P2). Layer 3 like the HUD; drawn in code (UiKit), polled every
## frame. Main/Players sets `target` (the Buddy, or the Neighbor) and `mode`.
## (Name tags over the heads are NameTag nodes on the characters.)

const PANEL_SIZE := Vector2(470, 176)
## Right / bottom margin (above the HUD's level badge in the bottom-right corner).
const MARGIN := Vector2(22, 112)
const BADGE_COLORS := {&"coop": GameConfig.P2_TAG_COLOR, &"versus": GameConfig.P2_BLUE_TAG_COLOR}

## Player 2's character (Buddy, or the Neighbor in versus).
var target: Node2D = null
## &"coop" or &"versus".
var mode: StringName = &"coop"
var p1_points: int = 0
var p2_points: int = 0

var panel: Control
var _hp: int = 0
var _hp_max: int = 1
var _hp_shown: float = 1.0
var _flash: float = 0.0
var _t: float = 0.0


func _ready() -> void:
	name = "P2Hud"
	layer = 3
	panel = Control.new()
	panel.name = "P2Panel"
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.anchor_left = 1.0
	panel.anchor_top = 1.0
	panel.anchor_right = 1.0
	panel.anchor_bottom = 1.0
	panel.offset_left = -PANEL_SIZE.x - MARGIN.x
	panel.offset_top = -PANEL_SIZE.y - MARGIN.y
	panel.offset_right = -MARGIN.x
	panel.offset_bottom = -MARGIN.y
	panel.draw.connect(_draw_panel)
	add_child(panel)
	Events.p2_health_changed.connect(_on_p2_health_changed)
	Events.versus_score_changed.connect(func(p1: int, p2: int) -> void:
		p1_points = p1
		p2_points = p2)
	visible = false


func show_for(p_target: Node2D, p_mode: StringName) -> void:
	target = p_target
	mode = p_mode
	var health := target.get_node_or_null(^"HealthComponent") as HealthComponent if target else null
	if health:
		_hp = health.current_health
		_hp_max = health.max_health
		_hp_shown = float(_hp) / float(maxi(1, _hp_max))
	visible = target != null


func hide_panel() -> void:
	target = null
	visible = false


func _on_p2_health_changed(current: int, maximum: int) -> void:
	if current < _hp:
		_flash = 1.0
	_hp = current
	_hp_max = maxi(1, maximum)


func _process(delta: float) -> void:
	if not visible:
		return
	_t += delta
	_flash = maxf(0.0, _flash - delta * 3.0)
	if mode == &"versus" and is_instance_valid(target):
		# The neighbor has no P2 signal of his own: read his health.
		var health := target.get_node_or_null(^"HealthComponent") as HealthComponent
		if health and (health.current_health != _hp or health.max_health != _hp_max):
			_on_p2_health_changed(health.current_health, health.max_health)
	_hp_shown = move_toward(_hp_shown, float(_hp) / float(_hp_max), delta * 1.5)
	panel.queue_redraw()


## Lines shown right now (tests read them): [title, line 2, line 3, prompt].
func get_lines() -> PackedStringArray:
	var lines := PackedStringArray()
	lines.append("P2  " + ("BLUE NEIGHBOR" if mode == &"versus" else "BUDDY"))
	lines.append("%d / %d" % [_hp, _hp_max])
	lines.append(_status_line())
	lines.append(_prompt_line())
	return lines


func _status_line() -> String:
	if not is_instance_valid(target):
		return ""
	if target.has_method(&"is_knocked_out") and target.call(&"is_knocked_out"):
		if target.has_method(&"get_respawn_left"):
			return tr("KNOCKED OUT - back in %d s") % ceili(float(target.call(&"get_respawn_left")))
		return "KNOCKED OUT - back soon"
	if mode == &"versus":
		var pilot = target.get(&"pilot")
		return pilot.get_status() if pilot != null and pilot.has_method(&"get_status") else ""
	var weapon: WeaponData = target.call(&"get_weapon")
	if weapon == null:
		return ""
	if weapon.kind != WeaponData.Kind.GUN:
		return weapon.display_name
	if target.call(&"is_reloading"):
		return tr("%s  reloading...") % tr(weapon.display_name)
	return "%s  %d / %d" % [tr(weapon.display_name), int(target.call(&"get_ammo")), GameState.get_magazine_size(weapon)]


func _prompt_line() -> String:
	if mode == &"versus":
		return tr("P1 %d  :  %d P2") % [p1_points, p2_points]
	if is_instance_valid(target) and target.has_method(&"get_prompt"):
		return str(target.call(&"get_prompt"))
	return ""


func _draw_panel() -> void:
	var r := Rect2(Vector2.ZERO, PANEL_SIZE)
	var accent: Color = BADGE_COLORS.get(mode, GameConfig.P2_TAG_COLOR)
	panel.draw_style_box(UiKit.box(Color(0.1, 0.07, 0.055, 0.9), 18, UiKit.INK, 4), r)
	var lines := get_lines()
	# Badge + name.
	UiKit.draw_pill(panel, Vector2(44, 32), "P2", 30, accent)
	UiKit.text(panel, UiKit.TITLE_FONT, Vector2(84, 46), lines[0].substr(4), 28, accent)
	# Health bar (flashes when hit).
	var bar := Rect2(20, 64, PANEL_SIZE.x - 150, 26)
	var fill := Color(0.95, 0.35, 0.3) if mode == &"versus" else Color(1.0, 0.74, 0.24)
	if _flash > 0.0:
		fill = fill.lerp(Color.WHITE, _flash * 0.7)
	UiKit.draw_bar(panel, bar, _hp_shown, fill)
	UiKit.text(panel, UiKit.BODY_FONT, Vector2(bar.end.x + 12, bar.position.y + 21), lines[1], 22, UiKit.CREAM)
	_line(Vector2(20, 122), lines[2], 24, UiKit.CREAM)
	_line(Vector2(20, 158), lines[3], 24, accent.lightened(0.25))


## One line of text that fits the panel: smaller font first, then cut with "...".
func _line(pos: Vector2, s: String, font_size: int, color: Color) -> void:
	if s == "":
		return
	var max_w := PANEL_SIZE.x - 40.0
	var size := UiKit.fit_size(UiKit.BODY_FONT, s, font_size, max_w, 18)
	while s.length() > 4 and UiKit.BODY_FONT.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x > max_w:
		s = s.substr(0, s.length() - 4).strip_edges() + "..."
	UiKit.text(panel, UiKit.BODY_FONT, pos, s, size, color)
