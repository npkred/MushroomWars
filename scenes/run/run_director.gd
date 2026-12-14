extends Node
## v0.9 RUN: the run (Main/Run, scenes/run/run_director.tscn). A run lasts
## GameState.run_nights nights (GameConfig.RUN_NIGHTS) and has an ending:
##   * WIN by the Final Night: the last night is a blood moon (GameState.is_final_night()
##     makes is_blood_moon_night() true: MEGA BLUE + one more raid wave); see its dawn with
##     your Town Hall standing -> "HE MOVED OUT!".
##   * WIN by three strikes: his house flattened on RUN_STRIKES_TO_WIN different nights.
##   * LOSE: your Town Hall falls (Main's game_over, as before).
## A win: GameState.set_run_won() at once (the dawn autosave keeps it), Legacy.pay_run(),
## medals, then after RUN_VICTORY_DELAY_SEC the tree pauses and Events.run_won -> MetaOverlay
## shows the victory results: KEEP PLAYING (endless: keep_playing()) or title.
## KEEP PLAYING is ResultsScreen's (GameState.start_endless(), unpause, save).
## Also: the run badge (own CanvasLayer 3), the legacy stat mods + start perk pick
## (GameState.apply_run_start()), legacy points at game over, the cosmetics (cap paint,
## dawn fireworks; read live from Legacy). Gameplay numbers stay in GameState; this node
## only plays the rules.

const CAP_SHADER := preload("res://scenes/run/cap_paint.gdshader")
const BADGE_LAYER := 3

var badge: RunBadge
## A win is waiting for its victory screen (RUN_VICTORY_DELAY_SEC).
var victory_pending: bool = false
## Fireworks shown this session (tests).
var fireworks_shown: int = 0

var _layer: CanvasLayer


func _ready() -> void:
	add_to_group("run_director")
	GameState.apply_run_start()
	_layer = CanvasLayer.new()
	_layer.name = "RunLayer"
	_layer.layer = BADGE_LAYER
	add_child(_layer)
	badge = RunBadge.new()
	badge.name = "RunBadge"
	_layer.add_child(badge)
	Events.house_destroyed.connect(_on_house_destroyed)
	Events.day_started.connect(_on_day_started)
	Events.night_started.connect(_on_night_started)
	Events.boss_defeated.connect(_on_boss_defeated)
	Events.game_over.connect(_on_game_over)
	_apply_cap_paint.call_deferred()


# --- Rules --------------------------------------------------------------------------------

func _on_day_started(day: int) -> void:
	if TimeManager.resuming or GameState.is_game_over:
		return
	# The dawn after the Final Night with the Town Hall standing.
	if not GameState.run_won and day - 1 >= GameState.run_nights:
		win(&"final_night")
	if Legacy.is_cosmetic_on(&"fireworks"):
		show_fireworks()


func _on_night_started(night: int) -> void:
	if GameState.is_final_night(night) and not TimeManager.resuming:
		Events.sfx_cue.emit(&"run_final_night", Vector2.ZERO)


func _on_house_destroyed(team: int) -> void:
	if team != GameConfig.Team.BLUE or GameState.is_game_over:
		return
	if not GameState.add_run_strike(GameState.day_number):
		return
	var house := get_tree().get_first_node_in_group("blue_house") as Node2D
	Events.sfx_cue.emit(&"run_strike", house.global_position if house else Vector2.ZERO)
	if GameState.has_enough_strikes():
		Events.callout.emit("STRIKE THREE!", &"epic")
		win(&"strikes")
	else:
		Events.callout.emit(tr("STRIKE %d!") % GameState.run_strikes, &"epic")


func _on_boss_defeated() -> void:
	GameState.run_bosses += 1


## The feud is won (`how` = &"final_night" / &"strikes").
func win(how: StringName) -> void:
	if GameState.run_won or GameState.is_game_over:
		return
	GameState.set_run_won(how)
	Medals.bump("feud_wins")
	Medals.bump("final_nights" if how == &"final_night" else "strike_wins")
	Medals.record_best("best_grudge_won", GameState.run_grudge)
	Legacy.pay_run(false)
	# The last dawn save learns about the win (reloading it can't pay the win twice).
	SaveManager.patch_run()
	Arcade.save_records()
	Events.sfx_cue.emit(&"run_victory", Vector2.ZERO)
	victory_pending = true
	await Fx.node_timer(self, GameConfig.RUN_VICTORY_DELAY_SEC)
	if not victory_pending or GameState.is_game_over or not is_inside_tree():
		victory_pending = false
		return
	show_victory()


## Trailer / store shots only (tests/shots/v09_trailer.gd): the victory results as if the
## Final Night was survived. Pays no legacy points, bumps no medals, leaves the save alone.
## Not a coroutine on purpose: show_victory() pauses the tree, and a timer owned by this
## (pausable) node would never fire. The caller waits with its own pause-proof timer.
func trailer_victory() -> void:
	GameState.set_run_won(&"final_night")
	Events.sfx_cue.emit(&"run_victory", Vector2.ZERO)
	show_victory()


## Pauses the game and asks MetaOverlay for the victory results (Events.run_won).
func show_victory() -> void:
	victory_pending = false
	get_tree().paused = true
	Events.run_won.emit(GameState.run_won_by)


func _on_game_over(_reason: String) -> void:
	victory_pending = false
	if GameState.is_final_night_now():
		Medals.bump("final_night_losses")
	Legacy.pay_run(true)
	# PLAY AGAIN reloads the last dawn save: it must not pay the same nights again.
	SaveManager.patch_run(["legacy_paid"])


# --- Cosmetics ------------------------------------------------------------------------------

## Golden / purple cap (legacy cosmetics, read live from Legacy: looks only, so they
## are not part of the run's snapshot): a shader on the player's sprite.
func _apply_cap_paint() -> void:
	var paint := Color(0, 0, 0, 0)
	for id in GameConfig.LEGACY_EXCLUSIVE_COSMETICS:
		if Legacy.is_cosmetic_on(id):
			paint = GameState.get_legacy_unlock(id).get("value", paint)
	var player := get_tree().get_first_node_in_group("player")
	var sprite := player.get_node_or_null("Sprite2D") as Sprite2D if player else null
	if sprite == null or paint.a <= 0.0:
		return
	var mat := ShaderMaterial.new()
	mat.shader = CAP_SHADER
	mat.set_shader_parameter("paint", paint)
	sprite.material = mat


func show_fireworks() -> void:
	var hall := get_tree().get_first_node_in_group("red_house") as Node2D
	if hall == null or not is_instance_valid(hall.get_parent()):
		return
	fireworks_shown += 1
	DawnFireworks.launch(hall.get_parent(), hall.global_position + Vector2(0, -40),
		int(GameState.get_legacy_unlock(&"fireworks").get("value", 5)))
