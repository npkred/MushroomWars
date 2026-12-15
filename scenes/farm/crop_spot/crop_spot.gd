class_name CropSpot
extends Area2D
## One planting spot inside a FarmPlot. Planted, watered and harvested one at
## a time.
##
## EMPTY --plant--> SEEDED -> SPROUT -> GROWING -> BUDDING -> BLOOMING --harvest--> EMPTY
## A plant only grows while it has water (GameConfig.WATER_LASTS_SEC of growth
## per watering) and only in daylight. Thirsty plants show a bobbing water drop.
##
## Owned by a team: RED spots are yours. BLUE spots belong to the neighbor (his
## AI farms them); you can only steal his blooming flowers at night.
##
## Feedback (v0.4): when you stand near the plot every growing plant shows a
## water meter; the plant you are aiming at shows a tag with its stage and
## growth; watering plays a short pour (drops fall, the meter fills up).
## You can top up a plant before it runs dry (below WATER_TOPUP_BELOW).
##
## v0.5: your plants sometimes bloom GOLDEN (GameState.get_golden_chance()):
## they sparkle and pay bonus coins when harvested. Plants sway in the wind.
## Planting / watering / harvesting your spots reports Events.progress_made.
##
## v0.6 look (pre-rendered by tools/render_props.py, 2x art shown at scale 0.5):
## every spot has its own sprites, anchored at the spot centre:
##   Hill        planting hill (dry), shown while something is planted
##   Wet         wet soil patch + wet hill, cut from the wet soil render so it lines
##               up with the plot; its alpha follows the water meter
##   PlantSprite one picture per stage (seeds, sprout, leafy, buds, bloom), red for
##               your plots, blue for the neighbor's, metallic gold for golden blooms.
##               PLANT_VARIANTS looks per stage, picked per spot.
##
## v0.10 [FARM] flower kinds (data/flowers/flower_catalog.gd): `kind` is what grows here
## (saved; a missing kind = the daisy, the old flower). A kind brings its own seed cost,
## seconds per stage, thirst and yield, and maybe a twist: the Moonbell only grows at
## night, the Thornrose pricks whoever tramples or steals it (trample() / steal_bloom(),
## the `by` argument; a thief its thorns knock out takes nothing). Art per kind and stage:
## plant_<kind>_<stage>_<variant>.png (tools/render_v10_farm.py); pictures can differ in
## size, the stem base always sits PLANT_BASE_PX above the bottom-centre.
## The player (and the co-op buddy) plant GameState.get_selected_seed() and pour from the
## watering can (GameState.use_can_water()); helpers, villagers, the sprinkler and the
## splash of the Big Watering Can don't use the can. Blue spots only grow daisies.

enum Stage { EMPTY, SEEDED, SPROUT, GROWING, BUDDING, BLOOMING }

## Pre-rendered art (tools/render_props.py). Plants: plant_<colour>_<stage>_<variant>.png.
const ART_DIR := "res://assets/sprites/farm/hd/"
const PLANT_VARIANTS := 3
const HILL_TEXTURE := preload("res://assets/sprites/farm/hd/hill_dry.png")
## Wet patch alpha: right after watering / just before it runs dry.
const WET_ALPHA_FULL := 1.0
const WET_ALPHA_LOW := 0.55
const DROP_COLOR := Color(0.3, 0.6, 1.0)
const HIGHLIGHT_COLOR := Color(1.0, 0.95, 0.4, 0.9)
const METER_BG := Color(0, 0, 0, 0.55)
const GROW_COLOR := Color(0.45, 0.9, 0.35)
const THIRSTY_COLOR := Color(1.0, 0.35, 0.3)
## Watering is allowed once the water meter is below this fraction.
const WATER_TOPUP_BELOW := 0.6
const FLOWER_TEXT_COLOR := Color(1.0, 0.6, 0.65)
## Every plant picture keeps its stem base this many texture px above its bottom-centre.
const PLANT_BASE_PX := 10.0
## Seconds between two "the can is empty" messages (holding E must not spam them).
const CAN_EMPTY_MESSAGE_SEC := 1.5

@onready var plant_pivot: Node2D = $PlantPivot
@onready var plant_sprite: Sprite2D = $PlantPivot/PlantSprite
@onready var overlay: Node2D = $Overlay
@onready var hill_sprite: Sprite2D = $Hill
@onready var wet_sprite: Sprite2D = $Wet

var team: int = GameConfig.Team.RED
var index: int = 0
var stage: Stage = Stage.EMPTY
## Growth seconds done in the current stage.
var progress: float = 0.0
## Growth seconds of water left. 0 = thirsty.
var water: float = 0.0

## The FarmPlot this spot belongs to (set in setup()).
var plot: Node = null
## Show the water meter (FarmPlot turns it on when the player is near).
var show_details: bool = false
## The helper currently walking here to work this spot (so two don't pick it).
var claimed_by: Node = null
## This bloom is a golden flower (bonus coins). Saved.
var golden: bool = false
## v0.10: the flower kind growing here (FlowerCatalog id). Saved; set by plant().
var kind: StringName = FlowerCatalog.DEFAULT

var _highlighted: bool = false
var _time: float = 0.0
var _splash: float = 0.0
## 1 -> 0 while water is being poured (drops falling, meter filling).
var _pour: float = 0.0
var _water_before_pour: float = 0.0
## Draws the info tag above everything (characters included), unlike Overlay.
var _tag: Node2D
## Sparkles + glow while golden (created on demand).
var _golden_fx: Node2D
## Which of the PLANT_VARIANTS looks this spot uses.
var _variant: int = 0
## Shown alpha of the wet patch (eases toward the water meter).
var _wet_alpha: float = 0.0
## The kind's numbers, cached by _set_kind() (asked every frame while it grows).
var _stage_sec: float = GameConfig.GROWTH_STAGE_SEC
var _water_sec: float = GameConfig.WATER_LASTS_SEC
var _night_only: bool = false
## Soft glow of a night flower (Moonbell), made on demand.
var _night_fx: NightGlow
## The plant picture's height against the daisy's (taller plants: higher drop and tag).
var _tall: float = 1.0

## Loaded plant textures, shared by every spot ("red_3_1" -> Texture2D).
static var _textures: Dictionary = {}
## Engine time (msec) of the last "the can is empty" message.
static var _can_empty_said_msec: int = -100000


func _ready() -> void:
	add_to_group("interactable")
	overlay.draw.connect(_draw_overlay)
	_tag = Node2D.new()
	_tag.name = "InfoTag"
	_tag.z_as_relative = false
	_tag.z_index = 60
	add_child(_tag)
	_tag.draw.connect(_draw_info_tag)


## Called by FarmPlot right after creating the spot. The wet patch is cut from
## the (mirrored) wet soil render at this spot, so it lines up with the plot.
func setup(p_plot: Node, p_team: int, p_index: int, mirrored: bool) -> void:
	plot = p_plot
	team = p_team
	index = p_index
	# Different looks side by side; mirrored plots are not flipped (the light
	# always comes from the upper left), they just use other variants.
	var origin: Vector2 = (p_plot as Node2D).global_position if p_plot is Node2D else Vector2.ZERO
	_variant = (index * 2 + int(absf(origin.x) / 10.0) + (1 if mirrored else 0)) % PLANT_VARIANTS
	hill_sprite.texture = HILL_TEXTURE
	wet_sprite.texture = load("%swet%s_%d.png" % [ART_DIR, "_mirrored" if mirrored else "", index])
	_refresh_visual(false)
	_update_wet(0.0, true)


## The plant texture for a colour ("red", "blue", "gold") or a flower kind ("marigold"...),
## stage 1..5 and variant.
static func get_plant_texture(colour: String, p_stage: int, variant: int) -> Texture2D:
	return _texture("%s_%d_%d" % [colour, p_stage, variant])


## v0.10: the picture of a RED plant of `p_kind` (golden blooms have their own per kind).
static func get_kind_texture(p_kind: StringName, p_stage: int, variant: int, p_golden: bool = false) -> Texture2D:
	if p_golden and p_stage == Stage.BLOOMING:
		if FlowerCatalog.get_art_name(p_kind) == "red":
			return get_plant_texture("gold", p_stage, variant)
		return _texture("gold_%s_%d" % [p_kind, variant])
	return get_plant_texture(FlowerCatalog.get_art_name(p_kind), p_stage, variant)


static func _texture(key: String) -> Texture2D:
	if not _textures.has(key):
		_textures[key] = load("%splant_%s.png" % [ART_DIR, key])
	return _textures[key]


func _process(delta: float) -> void:
	_time += delta
	if _pour > 0.0:
		_pour = maxf(0.0, _pour - delta / GameConfig.WATERING_SEC)
		if _pour == 0.0:
			_splash = 1.0
	elif _splash > 0.0:
		_splash = maxf(0.0, _splash - delta * 2.5)
	if is_growing() and water > 0.0 and can_grow_now():
		water = maxf(0.0, water - delta * GameState.get_weather_dry_mult())  # v0.11 [SEASON]: heat dries, rain keeps wet
		progress += delta * GameState.get_growth_multiplier() * GameState.get_season_growth(kind)  # v0.11 [SEASON]
		if progress >= _stage_sec:
			progress = 0.0
			stage = (stage + 1) as Stage
			if stage == Stage.BLOOMING:
				_on_bloomed()
			_refresh_visual(true)
		if water == 0.0:
			queue_redraw()
	if is_thirsty() or _highlighted or _splash > 0.0 or _pour > 0.0 or (show_details and is_growing()):
		overlay.queue_redraw()
	if _highlighted:
		_tag.queue_redraw()
	# Sway in the wind (taller plants sway more).
	if stage >= Stage.SPROUT:
		var amount := 0.025 * float(stage)
		plant_pivot.skew = sin(_time * 1.9 + index * 1.3 + global_position.x * 0.013) * amount
	if _golden_fx:
		_golden_fx.modulate.a = 0.75 + 0.25 * sin(_time * 4.0)
	_update_wet(delta, false)


# --- State queries --------------------------------------------------------------

func is_growing() -> bool:
	return stage != Stage.EMPTY and stage != Stage.BLOOMING


func is_thirsty() -> bool:
	return is_growing() and water <= 0.0


## The plant grows (and drinks) right now: by day, the night flowers (Moonbell) by night.
func can_grow_now() -> bool:
	if _night_only:
		return TimeManager.is_night()
	return TimeManager.is_day() or GameConfig.GROWS_AT_NIGHT


## Water can be added (empty enough to be worth it).
func can_water() -> bool:
	return is_growing() and water < _water_sec * WATER_TOPUP_BELOW


## Seconds per growth stage / growth seconds per watering of the kind growing here.
func get_stage_sec() -> float:
	return _stage_sec


func get_water_sec() -> float:
	return _water_sec


## True if the owner has something to do here (neighbor AI and helpers).
func needs_work() -> bool:
	return stage == Stage.EMPTY or stage == Stage.BLOOMING or is_thirsty()


## Something useful to do for the player right now (E would plant, water or
## harvest). Used to pick which spot E targets and for hold-E repeating.
func has_player_action() -> bool:
	if team != GameConfig.Team.RED:
		return stage == Stage.BLOOMING and TimeManager.is_night()
	if stage == Stage.EMPTY:
		return GameState.coins >= GameState.get_seed_cost()
	return stage == Stage.BLOOMING or (can_water() and GameState.has_can_water())


## Lower = E prefers this one. Thirsty and ready plants come first.
func get_interact_priority() -> int:
	return 0 if has_player_action() else 1


## Holding E keeps going while there is something to do.
func can_repeat_interact() -> bool:
	return has_player_action()


func get_stage_name() -> String:
	return Stage.keys()[stage].capitalize()


# --- Actions (no cost checks; callers handle coins) -----------------------------

## `p_kind`: a FlowerCatalog id ("" or unknown = the daisy; blue spots always grow daisies).
func plant(p_kind: StringName = &"") -> void:
	_set_kind(p_kind if team == GameConfig.Team.RED else FlowerCatalog.DEFAULT)
	stage = Stage.SEEDED
	progress = 0.0
	water = 0.0
	_set_golden(false)
	_refresh_visual(true)
	Fx.burst(_fx_parent(), global_position, &"dust", Color(0.75, 0.6, 0.45), 0.5)
	if team == GameConfig.Team.RED:
		Events.progress_made.emit(&"plant", 1)


func water_plant() -> void:
	_water_before_pour = water
	water = _water_sec
	_pour = 1.0
	queue_redraw()
	if team == GameConfig.Team.RED:
		Events.progress_made.emit(&"water", 1)


## Empties the spot. Returns how many flowers it gave (0 if not blooming).
## A golden bloom also pays GameState.get_golden_coins() right away.
func harvest() -> int:
	if stage != Stage.BLOOMING:
		return 0
	var picked := kind
	stage = Stage.EMPTY
	progress = 0.0
	water = 0.0
	_set_kind(FlowerCatalog.DEFAULT)
	_refresh_visual(true)
	var parent := _fx_parent()
	Fx.burst(parent, global_position + Vector2(0, -16), &"petals", Color(0.6, 0.75, 1.0) if team != GameConfig.Team.RED else _petal_color(picked))
	if team != GameConfig.Team.RED:
		return GameConfig.FLOWERS_PER_SPOT
	var amount := GameState.roll_flower_harvest(picked)
	Events.progress_made.emit(&"harvest", amount)
	if picked != FlowerCatalog.DEFAULT:
		Medals.bump("rare_flowers")
	if golden:
		_set_golden(false)
		var coins := GameState.get_golden_coins()
		GameState.add_coins(coins)
		Events.coin_burst.emit(global_position + Vector2(0, -20), coins)
		Fx.burst(parent, global_position + Vector2(0, -20), &"golden")
		Fx.burst(parent, global_position + Vector2(0, -20), &"coins")
		Fx.float_text(parent, global_position + Vector2(0, -20), tr("GOLDEN! +%d coins") % coins, Color(1, 0.85, 0.3))
		Fx.shake(0.2)
		Events.progress_made.emit(&"golden", 1)
		Events.golden_flower_harvested.emit(global_position, coins)
	return amount


# --- v0.10 [CORE] contract for raiders and thieves (lead groundwork; FARM owns this file
# and may change what happens inside, never the names or the return values) -------------

## Something stomped on this spot: whatever grows here is lost. Returns true if a plant died.
## (A Thornrose pricks `by` first; if that knocks it out the plant lives: false.)
func trample(by: Node = null) -> bool:
	if stage == Stage.EMPTY:
		return false
	if _prick(by):
		return false
	stage = Stage.EMPTY
	progress = 0.0
	water = 0.0
	claimed_by = null
	_set_kind(FlowerCatalog.DEFAULT)
	_set_golden(false)
	_refresh_visual(true)
	Fx.burst(_fx_parent(), global_position, &"dust", Color(0.75, 0.6, 0.45), 0.5)
	Events.crop_trampled.emit(global_position, team)
	return true


## A thief picks this bloom (no coins, no goals, no golden bonus). Returns the flowers
## taken (the kind's yield); 0 = nothing to steal here, or a Thornrose knocked the thief out.
func steal_bloom(by: Node = null) -> int:
	if stage != Stage.BLOOMING:
		return 0
	if _prick(by):
		return 0
	var amount := FlowerCatalog.get_yield(kind)
	stage = Stage.EMPTY
	progress = 0.0
	water = 0.0
	claimed_by = null
	_set_kind(FlowerCatalog.DEFAULT)
	_set_golden(false)
	_refresh_visual(true)
	Fx.burst(_fx_parent(), global_position + Vector2(0, -16), &"petals", Color(0.6, 0.75, 1.0))
	Events.crop_stolen.emit(global_position, team, amount)
	return amount


# --- v0.10 [FARM] flower kinds ---------------------------------------------------------

## Sets what grows here and caches the kind's numbers (unknown = the daisy).
func _set_kind(p_kind: StringName) -> void:
	kind = p_kind if FlowerCatalog.has_kind(p_kind) else FlowerCatalog.DEFAULT
	_stage_sec = GameState.get_flower_stage_sec(kind)
	_water_sec = GameState.get_flower_water_sec(kind)
	_night_only = FlowerCatalog.is_night_only(kind)


## True if this plant has thorns that prick right now (a Thornrose that has grown some).
func has_thorns() -> bool:
	return team == GameConfig.Team.RED and stage >= Stage.GROWING and FlowerCatalog.has_thorns(kind)


## A Thornrose hurts whoever tramples or steals it: one hit by Combat's rules (enemies,
## at night). Returns true if that knocked `by` out, so the plant is left alone.
func _prick(by: Node) -> bool:
	if by == null or not is_instance_valid(by) or not has_thorns():
		return false
	var target := Combat.target_of(by)
	if not Combat.try_hit_defense(target, GameState.get_flower_thorn_damage(), self, global_position, GameConfig.FLOWER_THORN_KNOCKBACK):
		return false
	Events.sfx_cue.emit(&"thorn_prick", global_position)
	Fx.burst(_fx_parent(), global_position + Vector2(0, -18), &"leaves", Color(0.45, 0.75, 0.4), 0.6)
	Fx.pop(plant_pivot, 0.18)
	return target.has_method("is_knocked_out") and bool(target.call("is_knocked_out"))


## The kind a helper or villager plants here: the one the player planted last on this
## field (FarmPlot.seed_kind), the daisy if that is not unlocked.
func get_helper_seed() -> StringName:
	if team != GameConfig.Team.RED or plot == null or not plot.has_method("get_seed_kind"):
		return FlowerCatalog.DEFAULT
	var seed_kind: StringName = plot.get_seed_kind()
	return seed_kind if GameState.get_flower_lock_problem(seed_kind) == "" else FlowerCatalog.DEFAULT


func _petal_color(p_kind: StringName) -> Color:
	return Color.WHITE if p_kind == FlowerCatalog.DEFAULT else FlowerCatalog.get_color(p_kind).lerp(Color.WHITE, 0.35)


## "The can is empty": a message and a click, not more often than CAN_EMPTY_MESSAGE_SEC.
func _say_can_empty() -> void:
	var now := Time.get_ticks_msec()
	if now - _can_empty_said_msec < int(CAN_EMPTY_MESSAGE_SEC * 1000.0):
		return
	_can_empty_said_msec = now
	Events.show_message.emit("The watering can is empty! Fill it up at the well.")
	Events.sfx_cue.emit(&"can_empty", global_position)


func _on_bloomed() -> void:
	if team == GameConfig.Team.RED and randf() < GameState.get_golden_chance():
		_set_golden(true)
		Fx.burst(_fx_parent(), global_position + Vector2(0, -20), &"sparkle", Color(1, 0.9, 0.4))


func _set_golden(on: bool) -> void:
	golden = on
	_apply_plant_texture()
	if on and _golden_fx == null:
		_golden_fx = _make_golden_fx()
		add_child(_golden_fx)
	elif not on and _golden_fx:
		_golden_fx.queue_free()
		_golden_fx = null


## A soft additive glow plus a few twinkles drifting up.
func _make_golden_fx() -> Node2D:
	var root := Node2D.new()
	root.name = "GoldenFx"
	root.position = Vector2(0, -24)
	var add_mat := CanvasItemMaterial.new()
	add_mat.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	var glow := Sprite2D.new()
	glow.texture = Fx.TEX_SOFT
	glow.material = add_mat
	glow.modulate = Color(1, 0.8, 0.3, 0.5)
	glow.scale = Vector2(1.3, 1.1)
	root.add_child(glow)
	var sparkles := CPUParticles2D.new()
	sparkles.amount = 5
	sparkles.lifetime = 1.4
	sparkles.texture = Fx.TEX_TWINKLE
	sparkles.material = add_mat
	sparkles.emission_shape = CPUParticles2D.EMISSION_SHAPE_RECTANGLE
	sparkles.emission_rect_extents = Vector2(18, 12)
	sparkles.direction = Vector2.UP
	sparkles.spread = 20.0
	sparkles.gravity = Vector2.ZERO
	sparkles.initial_velocity_min = 8.0
	sparkles.initial_velocity_max = 20.0
	sparkles.scale_amount_min = 0.2
	sparkles.scale_amount_max = 0.4
	sparkles.angular_velocity_min = -180.0
	sparkles.angular_velocity_max = 180.0
	var grad := Gradient.new()
	grad.offsets = PackedFloat32Array([0.0, 0.3, 1.0])
	grad.colors = PackedColorArray([Color(1, 0.95, 0.6, 0.0), Color(1, 0.95, 0.6, 1.0), Color(1, 0.8, 0.3, 0.0)])
	sparkles.color_ramp = grad
	root.add_child(sparkles)
	return root


func _fx_parent() -> Node:
	return plot.get_parent() if plot and plot.get_parent() else get_parent()


## A farmhand helper works this spot like the player would (pays for seeds).
## Returns false if there was nothing it could do.
func work_as_helper() -> bool:
	if stage == Stage.EMPTY:
		# The field's kind; if the coins don't reach, a daisy goes in instead.
		var seed_kind := get_helper_seed()
		if not GameState.try_spend(GameState.get_seed_cost(seed_kind)):
			if seed_kind == FlowerCatalog.DEFAULT or not GameState.try_spend(GameConfig.SEED_COST):
				return false
			seed_kind = FlowerCatalog.DEFAULT
		plant(seed_kind)
		water_plant()
	elif stage == Stage.BLOOMING:
		GameState.add_flowers(harvest())
	elif can_water():
		water_plant()
	else:
		return false
	return true


## The neighbor AI's one-button farming.
func do_work() -> void:
	if stage == Stage.EMPTY:
		plant()
		water_plant()
	elif stage == Stage.BLOOMING:
		harvest()
	elif is_thirsty():
		water_plant()


# --- Player interaction ---------------------------------------------------------

func get_interact_prompt() -> String:
	if team != GameConfig.Team.RED:
		if stage == Stage.BLOOMING:
			return "[E] Steal blue flowers!" if TimeManager.is_night() else "Neighbor's flowers (steal them at night!)"
		return "Neighbor's garden"
	match stage:
		Stage.EMPTY:
			return _plant_prompt()
		Stage.BLOOMING:
			return "[E] Harvest flowers"
	if is_thirsty():
		if not GameState.has_can_water():
			return "The watering can is empty! Fill it up at the well."
		return tr("[E] Water plant (%s) - hold E to water them all") % get_stage_name()
	var pct := int(progress / _stage_sec * 100.0)
	var note := ""
	if not can_grow_now():
		note = tr("  (sleeping until night)") if _night_only else "  (sleeping until morning)"
	if can_water() and not GameState.has_can_water():
		return tr("%s %d%%  -  the watering can is empty%s") % [get_stage_name(), pct, note]
	if can_water():
		return tr("[E] Top up water (%ds left)  -  %s %d%%%s") % [ceili(water), get_stage_name(), pct, note]
	return tr("%s %d%%  -  water for %ds more%s") % [get_stage_name(), pct, ceili(water), note]


## "[E] Plant ..." for the selected seed (the daisy keeps the old text).
func _plant_prompt() -> String:
	var seed_kind := GameState.get_selected_seed()
	var text := tr("[E] Plant a seed (%d coin)") % GameConfig.SEED_COST
	if seed_kind != FlowerCatalog.DEFAULT:
		text = tr("[E] Plant %s (%d coins)") % [tr(FlowerCatalog.get_display_name(seed_kind)), GameState.get_seed_cost(seed_kind)]
	if GameState.get_unlocked_flowers().size() > 1:
		text += tr("  -  [G] next seed")
	return text


func interact(player: Node) -> void:
	if team != GameConfig.Team.RED:
		_interact_with_neighbor_spot(player)
		return
	if stage == Stage.EMPTY:
		var seed_kind := GameState.get_selected_seed()
		if GameState.try_spend(GameState.get_seed_cost(seed_kind)):
			plant(seed_kind)
			if plot and plot.has_method("set_seed_kind"):
				plot.set_seed_kind(seed_kind)
			_play_player_action(player, &"plant", GameConfig.PLANT_SEC)
		else:
			Events.show_message.emit("Not enough coins for seeds!")
	elif stage == Stage.BLOOMING:
		var text_color := FLOWER_TEXT_COLOR if kind == FlowerCatalog.DEFAULT else FlowerCatalog.get_color(kind)
		var amount := harvest()
		GameState.add_flowers(amount)
		Fx.float_text(_fx_parent(), global_position, tr("+%d flowers") % amount, text_color)
		_play_player_action(player, &"harvest", GameConfig.HARVEST_SEC)
	elif can_water():
		if not GameState.use_can_water():
			_say_can_empty()
			return
		water_plant()
		Fx.burst(_fx_parent(), global_position + Vector2(0, -8), &"water")
		if plot and plot.has_method("splash_water"):
			plot.splash_water(self, GameState.get_watering_radius())
		_play_player_action(player, &"water", GameConfig.WATERING_SEC)


func _play_player_action(player: Node, kind: StringName, seconds: float) -> void:
	if player and player.has_method("play_action"):
		player.play_action(kind, global_position, seconds)


func _interact_with_neighbor_spot(player: Node) -> void:
	if stage == Stage.BLOOMING and TimeManager.is_night():
		var amount := harvest()
		GameState.add_flowers(amount)
		Events.progress_made.emit(&"steal", amount)
		Fx.float_text(_fx_parent(), global_position, tr("Stole %d!") % amount, Color(0.6, 0.75, 1.0))
		Events.show_message.emit(tr("Stole %d blue flowers! They sell just as well.") % amount)
		_play_player_action(player, &"harvest", GameConfig.HARVEST_SEC)
	elif stage == Stage.BLOOMING:
		Events.show_message.emit("Not in daylight! He'd see you. Come back at night.")


func set_highlighted(on: bool) -> void:
	_highlighted = on
	overlay.queue_redraw()
	_tag.queue_redraw()


# --- Drawing --------------------------------------------------------------------

func _refresh_visual(animate: bool) -> void:
	plant_sprite.visible = stage != Stage.EMPTY
	hill_sprite.visible = stage != Stage.EMPTY
	_apply_plant_texture()
	_update_night_fx()
	if stage != Stage.EMPTY and animate:
		Fx.pop(plant_pivot, 0.12)
	queue_redraw()
	overlay.queue_redraw()


## Picks the picture for the current stage (golden blooms get the gold one).
func _apply_plant_texture() -> void:
	if stage == Stage.EMPTY:
		return
	if team == GameConfig.Team.RED:
		plant_sprite.texture = get_kind_texture(kind, int(stage), _variant, golden)
	else:
		plant_sprite.texture = get_plant_texture("blue", int(stage), _variant)
	# Pictures differ in size per kind: keep the stem base on the spot.
	var size := plant_sprite.texture.get_size()
	plant_sprite.offset = Vector2(-size.x / 2.0, PLANT_BASE_PX - size.y)
	_tall = maxf(1.0, (size.y - PLANT_BASE_PX) / 90.0)


## A night flower (Moonbell) glows softly in the dark once it has leaves.
func _update_night_fx() -> void:
	var wanted := _night_only and stage >= Stage.GROWING
	if wanted and _night_fx == null:
		_night_fx = NightGlow.new()
		_night_fx.name = "NightFx"
		_night_fx.texture = Fx.TEX_SOFT
		_night_fx.self_modulate = Color(0.55, 0.8, 1.0)
		_night_fx.strength = 0.5
		_night_fx.flicker = 0.06
		plant_pivot.add_child(_night_fx)
	elif not wanted and _night_fx:
		_night_fx.queue_free()
		_night_fx = null
	if _night_fx:
		var grown := float(stage - Stage.GROWING) / 2.0
		_night_fx.position = Vector2(0, lerpf(-14.0, -30.0, grown))
		_night_fx.scale = Vector2.ONE * lerpf(0.7, 1.25, grown)


## The plant texture's colour name, for tests ("red", "blue", "gold"; v0.10: the kind's
## name for the new flowers, "gold" for their golden blooms too).
func get_plant_colour() -> String:
	if plant_sprite.texture == null:
		return ""
	return plant_sprite.texture.resource_path.get_file().get_slice("_", 1)


## Wet soil under the plant: fades in while water is poured, then dries out
## slowly as the water meter drops (WET_ALPHA_FULL -> WET_ALPHA_LOW -> gone).
func _update_wet(delta: float, instant: bool) -> void:
	var target := 0.0
	if water > 0.0 or _pour > 0.0:
		var frac := _water_fraction()
		target = lerpf(WET_ALPHA_LOW, WET_ALPHA_FULL, frac) if frac > 0.0 else 0.0
	if instant:
		_wet_alpha = target
	else:
		_wet_alpha = move_toward(_wet_alpha, target, delta * 2.5)
	wet_sprite.visible = _wet_alpha > 0.005
	wet_sprite.modulate.a = _wet_alpha


## True while the soil under this plant looks wet (tests, helpers).
func looks_wet() -> bool:
	return wet_sprite.visible and wet_sprite.modulate.a > 0.1


## Highlight ring, thirsty drop, pour, splash, water meter and info tag
## (drawn above the plants).
func _draw_overlay() -> void:
	if _pour > 0.0:
		_draw_pour()
	if show_details and is_growing():
		_draw_water_meter()
	if _highlighted:
		overlay.draw_set_transform(Vector2.ZERO, 0.0, Vector2(1.0, 0.45))
		overlay.draw_arc(Vector2.ZERO, 26.0, 0.0, TAU, 32, HIGHLIGHT_COLOR, 3.0)
		overlay.draw_set_transform(Vector2.ZERO)
	if _splash > 0.0:
		overlay.draw_set_transform(Vector2.ZERO, 0.0, Vector2(1.0, 0.45))
		overlay.draw_arc(Vector2.ZERO, 12.0 + 22.0 * (1.0 - _splash), 0.0, TAU, 24, Color(DROP_COLOR, _splash), 3.0)
		overlay.draw_set_transform(Vector2.ZERO)
	if is_thirsty():
		var top := Vector2(0, -14.0 - 7.0 * float(stage) * _tall + sin(_time * 4.0) * 3.0)
		overlay.draw_colored_polygon(PackedVector2Array([top + Vector2(0, -9), top + Vector2(-5, 0), top + Vector2(5, 0)]), DROP_COLOR)
		overlay.draw_circle(top, 5.0, DROP_COLOR)
		overlay.draw_arc(top, 5.0, 0.0, PI, 8, Color.BLACK, 1.5)


# --- Save --------------------------------------------------------------------

## "kind" is only written for the new flowers: a missing kind = the daisy.
func save_data() -> Dictionary:
	var data := {"stage": int(stage), "progress": progress, "water": water, "golden": golden}
	if kind != FlowerCatalog.DEFAULT and stage != Stage.EMPTY:
		data["kind"] = String(kind)
	return data


func load_data(data: Dictionary) -> void:
	stage = clampi(int(data.get("stage", 0)), 0, Stage.BLOOMING) as Stage
	var saved_kind := FlowerCatalog.clean_id(data.get("kind", FlowerCatalog.DEFAULT))
	_set_kind(saved_kind if team == GameConfig.Team.RED and stage != Stage.EMPTY else FlowerCatalog.DEFAULT)
	progress = float(data.get("progress", 0.0))
	water = float(data.get("water", 0.0))
	_set_golden(bool(data.get("golden", false)) and stage == Stage.BLOOMING and team == GameConfig.Team.RED)
	_refresh_visual(false)
	_update_wet(0.0, true)


## Drops falling from the watering can onto the plant.
func _draw_pour() -> void:
	var t := 1.0 - _pour
	for i in 6:
		var phase := fmod(t * 3.0 + i / 6.0, 1.0)
		var p := Vector2(sin(i * 2.3) * 7.0, lerpf(-46.0, -4.0, phase))
		overlay.draw_circle(p, 2.2, Color(DROP_COLOR, 0.9))


func _water_fraction() -> float:
	var shown := water
	if _pour > 0.0:
		shown = lerpf(_water_before_pour, water, 1.0 - _pour)
	return clampf(shown / _water_sec, 0.0, 1.0)


## Small bar under the plant: how much water is left.
func _draw_water_meter() -> void:
	var rect := Rect2(-13, 7, 26, 5)
	overlay.draw_rect(rect.grow(1.0), METER_BG)
	overlay.draw_rect(Rect2(rect.position, Vector2(rect.size.x * _water_fraction(), rect.size.y)), DROP_COLOR)
	if is_thirsty() and fmod(_time, 0.8) < 0.5:
		overlay.draw_rect(rect.grow(1.5), THIRSTY_COLOR, false, 1.5)


## Tag above the plant you are aiming at: stage, growth bar, water bar.
## Drawn at 2x and scaled down so the text stays crisp under the 2x camera.
func _draw_info_tag() -> void:
	if not _highlighted or team != GameConfig.Team.RED or stage == Stage.EMPTY:
		return
	var font := Fx.TITLE_FONT
	_tag.draw_set_transform(Vector2.ZERO, 0.0, Vector2(0.5, 0.5))
	var box := Rect2(-96, -190, 192, 70) if is_growing() else Rect2(-96, -172, 192, 52)
	# Tall plants (Sunflower): the tag sits above the head.
	box.position.y -= (_tall - 1.0) * 100.0 * float(stage) / float(Stage.BLOOMING)
	_tag.draw_style_box(_tag_style(), box)
	var title := tr("GOLDEN BLOOM" if golden else get_stage_name())
	if kind != FlowerCatalog.DEFAULT and not golden:
		title = tr(FlowerCatalog.get_display_name(kind))
	if is_growing():
		title += "  %d/4" % int(stage)
	var title_color := Color(1, 0.85, 0.3) if golden else Color(1, 0.98, 0.92)
	_tag.draw_string(font, box.position + Vector2(10, 24), title, HORIZONTAL_ALIGNMENT_LEFT, box.size.x - 20, 20, title_color)
	var bar_w := box.size.x - 20
	var growth := 1.0 if stage == Stage.BLOOMING else progress / _stage_sec
	_draw_bar(Rect2(box.position + Vector2(10, 32), Vector2(bar_w, 10)), growth, GROW_COLOR)
	if is_growing():
		_draw_bar(Rect2(box.position + Vector2(10, 50), Vector2(bar_w, 10)), _water_fraction(), DROP_COLOR)


func _draw_bar(rect: Rect2, fraction: float, color: Color) -> void:
	_tag.draw_rect(rect.grow(2.0), Color(0.04, 0.02, 0.02))
	_tag.draw_rect(rect, METER_BG)
	if fraction > 0.0:
		_tag.draw_rect(Rect2(rect.position, Vector2(rect.size.x * clampf(fraction, 0.0, 1.0), rect.size.y)), color)


static var _tag_box: StyleBoxFlat

static func _tag_style() -> StyleBoxFlat:
	if _tag_box == null:
		_tag_box = StyleBoxFlat.new()
		_tag_box.bg_color = Color(0.12, 0.08, 0.06, 0.88)
		_tag_box.border_color = Color(0.04, 0.02, 0.02)
		_tag_box.set_border_width_all(4)
		_tag_box.set_corner_radius_all(14)
	return _tag_box
