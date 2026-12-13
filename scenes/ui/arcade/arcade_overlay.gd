extends CanvasLayer
## Arcade overlay (v0.6, stream B1), CanvasLayer 4 in main.tscn:
##   * ScorePanel  top-right under the HUD health bars: rolling score,
##                 multiplier badge (heat colours + hold ring), best score
##   * XpBar       thin bar along the bottom edge + level badge bottom-right
##   * ScorePops   "+1,000" pops pinned to world positions
##   * Callouts    huge tilted comic text ("SPLAT!", "U MAD?")
##   * PerkCards   the LEVEL UP! pick-a-perk screen (pauses the game)
## Only listens to Events and reads the Arcade autoload. process_mode ALWAYS
## (set in the .tscn) so it animates while the game is paused.

const ScorePanel := preload("res://scenes/ui/arcade/score_panel.gd")
const XpBar := preload("res://scenes/ui/arcade/xp_bar.gd")
const ScorePops := preload("res://scenes/ui/arcade/score_pops.gd")
const Callouts := preload("res://scenes/ui/arcade/callout_layer.gd")
const PerkCards := preload("res://scenes/ui/arcade/perk_cards.gd")
const THEME := preload("res://scenes/ui/game_theme.tres")

var root: Control
var score_panel: Control
var xp_bar: Control
var pops: Control
var callouts: Control
var perk_cards: Control

var _last_score: int = 0
var _mult_before_hurt: float = 1.0


func _ready() -> void:
	root = Control.new()
	root.name = "Root"
	root.theme = THEME
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(root)

	pops = _full_rect(ScorePops.new(), "ScorePops")
	callouts = _full_rect(Callouts.new(), "Callouts")

	score_panel = ScorePanel.new()
	score_panel.name = "ScorePanel"
	root.add_child(score_panel)
	score_panel.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	score_panel.offset_left = -370.0
	score_panel.offset_right = -20.0
	score_panel.offset_top = 170.0
	score_panel.offset_bottom = 300.0

	xp_bar = XpBar.new()
	xp_bar.name = "XpBar"
	root.add_child(xp_bar)
	xp_bar.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	xp_bar.offset_left = 0.0
	xp_bar.offset_right = 0.0
	xp_bar.offset_top = -100.0
	xp_bar.offset_bottom = 0.0

	perk_cards = _full_rect(PerkCards.new(), "PerkCards")

	_last_score = Arcade.score
	Events.score_changed.connect(_on_score_changed)
	Events.score_popped.connect(_on_score_popped)
	Events.xp_changed.connect(func(xp: int, to_next: int, level: int) -> void: xp_bar.set_values(xp, to_next, level))
	Events.level_up.connect(func(_level: int) -> void: xp_bar.on_level_up())
	Events.callout.connect(callouts.show_callout)
	Events.perk_choice_requested.connect(perk_cards.queue_choices)
	Events.player_hurt.connect(_on_player_hurt)
	Events.goal_completed.connect(func(_t: String, _r: int) -> void: score_panel.tag_ticker(&"goal"))
	Events.goals_swept.connect(func(_b: int) -> void: score_panel.tag_ticker(&"sweep"))
	Events.night_report_ready.connect(func(_r: Dictionary) -> void: score_panel.tag_ticker(&"stars"))
	# A pick that was waiting when this scene loaded (e.g. a loaded save).
	if not Arcade.current_offer.is_empty():
		perk_cards.queue_choices(Arcade.current_offer)


func _full_rect(control: Control, node_name: String) -> Control:
	control.name = node_name
	root.add_child(control)
	control.set_anchors_preset(Control.PRESET_FULL_RECT)
	control.offset_left = 0.0
	control.offset_top = 0.0
	control.offset_right = 0.0
	control.offset_bottom = 0.0
	return control


func _process(_delta: float) -> void:
	# Remember the multiplier every frame: player_hurt arrives after the
	# Arcade already cut it, and the panel shows how much you lost.
	_mult_before_hurt = Arcade.multiplier


func _on_score_changed(score: int, mult: float) -> void:
	score_panel.on_score_changed(score, mult)
	if score > _last_score:
		score_panel.add_ticker(score - _last_score)
	_last_score = score


func _on_score_popped(points: int, world_position: Vector2, reason: StringName) -> void:
	pops.add_pop(points, world_position, reason)
	score_panel.tag_ticker(reason)


func _on_player_hurt(_amount: int) -> void:
	score_panel.on_player_hurt(_mult_before_hurt, Arcade.multiplier)
	_mult_before_hurt = Arcade.multiplier
