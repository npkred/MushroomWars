class_name P2Banner
extends CanvasLayer
## v0.9 [VS]: the two messages of the joining flow, above everything but the door fade
## (layer 19, runs while the game is paused):
##   join   a pulsing pill on the right edge: "PLAYER 2: press A on a controller"
##          (while a co-op / versus session has no player 2 yet)
##   alert  a big centred card over a dim screen: a controller got unplugged
##          ("reconnect it ...") while the game is paused.
## Main/Players decides when; this only draws (UiKit, like the menus).

var _join_text: String = ""
var _join_sub: String = ""
var _alert_title: String = ""
var _alert_text: String = ""
var _t: float = 0.0
var _join: Control
var _alert: Control


func _ready() -> void:
	name = "P2Banner"
	layer = 19
	process_mode = Node.PROCESS_MODE_ALWAYS
	_join = Control.new()
	_join.name = "Join"
	_join.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_join.set_anchors_preset(Control.PRESET_FULL_RECT)
	_join.draw.connect(_draw_join)
	add_child(_join)
	_alert = Control.new()
	_alert.name = "Alert"
	_alert.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_alert.set_anchors_preset(Control.PRESET_FULL_RECT)
	_alert.draw.connect(_draw_alert)
	add_child(_alert)
	_join.visible = false
	_alert.visible = false


func show_join(text: String, sub: String) -> void:
	_join_text = text
	_join_sub = sub
	_join.visible = true


func hide_join() -> void:
	_join.visible = false


func is_join_shown() -> bool:
	return _join.visible


func show_alert(title: String, text: String) -> void:
	_alert_title = title
	_alert_text = text
	_alert.visible = true


func hide_alert() -> void:
	_alert.visible = false


func is_alert_shown() -> bool:
	return _alert.visible


func get_alert_title() -> String:
	return _alert_title


func _process(delta: float) -> void:
	_t += delta
	if _join.visible:
		_join.queue_redraw()
	if _alert.visible:
		_alert.queue_redraw()


func _draw_join() -> void:
	var screen := _join.size
	var pulse := 0.5 + 0.5 * sin(_t * 4.0)
	var fs := 30
	var w := maxf(UiKit.TITLE_FONT.get_string_size(_join_text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x,
		UiKit.BODY_FONT.get_string_size(_join_sub, HORIZONTAL_ALIGNMENT_LEFT, -1, 20).x) + 56.0
	var r := Rect2(Vector2(screen.x - w - 24.0, screen.y * 0.58), Vector2(w, 88))
	var accent := GameConfig.P2_BLUE_TAG_COLOR if GameState.session_mode == &"versus" else GameConfig.P2_TAG_COLOR
	_join.draw_style_box(UiKit.box(Color(0.1, 0.07, 0.055, 0.88), 22, accent.lerp(Color.WHITE, pulse * 0.4), 5), r)
	UiKit.text(_join, UiKit.TITLE_FONT, r.position + Vector2(28, 40), _join_text, fs, accent, 6)
	UiKit.text(_join, UiKit.BODY_FONT, r.position + Vector2(28, 72), _join_sub, 20, UiKit.CREAM)


func _draw_alert() -> void:
	var screen := _alert.size
	_alert.draw_rect(Rect2(Vector2.ZERO, screen), Color(0, 0, 0, 0.55))
	var r := Rect2(screen * 0.5 - Vector2(470, 120), Vector2(940, 240))
	_alert.draw_style_box(UiKit.box(UiKit.PANEL_BG, 26, UiKit.GOLD.darkened(0.3), 6), r)
	UiKit.text(_alert, UiKit.TITLE_FONT, Vector2(r.position.x, r.position.y + 86), _alert_title, 52, UiKit.DENY, 8,
		HORIZONTAL_ALIGNMENT_CENTER, r.size.x)
	var lines := _alert_text.split("\n")
	for i in lines.size():
		UiKit.text(_alert, UiKit.BODY_FONT, Vector2(r.position.x, r.position.y + 140 + i * 36), lines[i], 26, UiKit.CREAM, 0,
			HORIZONTAL_ALIGNMENT_CENTER, r.size.x)
