class_name SeasonDirector
extends Node
## v0.12 [SEASON] Seasons and weather (the `Main/Season` slot).
##
## The RULES are numbers in GameState ("v0.11 [SEASON]" section: get_weather(), get_forecast(),
## get_season_growth(), get_weather_dry_mult(), get_season_price_factor(), the raid / turret /
## speed factors) fed by GameConfig tables. This node does what needs a node:
##   * announces the day's weather and a new season at dawn (Events.weather_changed /
##     season_changed, a banner, a tip + tomorrow's forecast, the SEASON goals and medals),
##   * the look: a multiply tint over the world (its own CanvasLayer 2, never the HUD, no
##     CanvasModulate), ground and tree tints, screen particles (pollen, leaves, snow, rain),
##     the fog's sight circle, puddles and snow patches on the ground,
##   * rain: a pass over the fields every GameConfig.RAIN_PASS_SEC (thirsty spots get water,
##     the can one pour); storm: lightning (LightningStrike: a tell, then damage to whoever
##     stands there); snow: the pond freezes, everyone outdoors is slower,
##   * the HUD chip (SeasonChip) on its own CanvasLayer 3.
##
## Off in scripted runs: GameState.is_season_live() is false there (clear weather, x1.0,
## no chip, no tint) unless a test sets GameState.season_enabled_override = 1 (and usually
## weather_override). After changing an override call refresh().

const ART := "res://assets/sprites/season/hd/"
const TEX_LEAF := preload("res://assets/sprites/season/hd/p_leaf.png")
const TEX_SNOW := preload("res://assets/sprites/season/hd/p_snow.png")
const TEX_POLLEN := preload("res://assets/sprites/season/hd/p_pollen.png")
const TEX_RAIN := preload("res://assets/sprites/season/hd/p_rain.png")
const TEX_PUDDLE := preload("res://assets/sprites/season/hd/puddle.png")
const TEX_SNOW_PATCH := preload("res://assets/sprites/season/hd/snow_patch.png")
const FOG_SHADER := preload("res://scenes/season/fog.gdshader")
const FOG_NOISE := preload("res://assets/sprites/terrain/cloud_noise.png")
const MODS_ID := &"season_weather"
## Seconds the look takes to blend to a new season / weather.
const BLEND_SEC := 2.0
const TIP_DELAY_SEC := 3.0

## What is applied now (tests read these).
var season: StringName = &"spring"
var weather: StringName = &"clear"
var live: bool = false
var pond_frozen: bool = false
## Tests: false = no automatic lightning (strike_at() still works).
var lightning_enabled: bool = true
var strikes: int = 0

var chip: SeasonChip
var _sky: CanvasLayer
var _tint: ColorRect
var _veil: ColorRect
var _fog: ColorRect
var _fog_mat: ShaderMaterial
var _fog_strength: float = 0.0
var _particles: Dictionary = {}
var _decor: Node2D
var _puddles: Array[Sprite2D] = []
var _snow: Array[Sprite2D] = []
var _puddle_alpha: float = 0.0
var _snow_alpha: float = 0.0
var _ground_tint: Color = Color.WHITE
var _tree_tint: Color = Color.WHITE
var _rain_in: float = 0.0
var _bolt_in: float = 3.0
var _tree_in: float = 0.0
var _slowed: bool = false
var _started: bool = false
var _rng := RandomNumberGenerator.new()


func _ready() -> void:
	add_to_group("season_director")
	_rng.randomize()
	_build_sky()
	var hud_layer := CanvasLayer.new()
	hud_layer.name = "SeasonHudLayer"
	hud_layer.layer = 3
	add_child(hud_layer)
	chip = SeasonChip.new()
	chip.name = "SeasonChip"
	hud_layer.add_child(chip)
	Events.day_started.connect(_on_day_started)
	get_tree().node_added.connect(_on_node_added)


func _exit_tree() -> void:
	Arcade.set_state_mods(MODS_ID, {})


# --- Dawn ------------------------------------------------------------------------

func _on_day_started(day: int) -> void:
	var old_season := season
	refresh(true)
	if TimeManager.resuming or not live:
		return
	# Yesterday's weather is behind you: the SEASON goal kind and medal.
	var before := GameState.get_weather(day - 1) if day > 1 else &"clear"
	if before != &"clear":
		Events.progress_made.emit(&"weather_day", 1)
	if before == &"storm":
		Medals.bump("storms_survived")
	if season != old_season and day > 1:
		Medals.bump("seasons_seen")
		Events.sfx_cue.emit(&"season_turn", Vector2.ZERO)
		Events.banner_requested.emit(tr(GameConfig.SEASON_NAMES[season]).to_upper(),
			tr(GameConfig.SEASON_BLURB[season]), GameConfig.SEASON_COLORS[season])
	_say_weather.call_deferred()


## The dawn tip: today's weather (if it matters) and tomorrow's forecast.
func _say_weather() -> void:
	await Fx.node_timer(self, TIP_DELAY_SEC)
	if not live or TimeManager.is_night():
		return
	var text := get_weather_text()
	if text != "":
		Events.show_message.emit(text)


func get_weather_text() -> String:
	var tip: String = GameConfig.WEATHER_TIPS.get(weather, "")
	var next := GameState.get_forecast()
	var parts: PackedStringArray = []
	if tip != "":
		parts.append(tr(tip))
	if next != weather and next != &"clear" or tip != "":
		parts.append(tr("Tomorrow: %s.") % tr(GameConfig.WEATHER_NAMES[next]))
	return " ".join(parts)


## Reads the season and the weather from GameState and applies what changed. Called at
## every dawn (also after a load) and by _process when an override flips.
func refresh(dawn: bool = false) -> void:
	var was_weather := weather
	var was_season := season
	var was_live := live
	live = GameState.is_season_live()
	season = GameState.get_season()
	weather = GameState.get_weather()
	var first := not _started
	_started = true
	if season != was_season or live != was_live or first:
		Events.season_changed.emit(season)
	if weather != was_weather or live != was_live or first or dawn:
		Events.weather_changed.emit(weather)
		_rain_in = 0.0
		_bolt_in = _rng.randf_range(GameConfig.LIGHTNING_EVERY_SEC.x, GameConfig.LIGHTNING_EVERY_SEC.y)
		if is_wet() and not is_wet(was_weather):
			Events.sfx_cue.emit(&"weather_rain", Vector2.ZERO)
	_set_pond_frozen(GameState.is_pond_frozen())
	_tree_in = 0.0


func is_wet(kind: StringName = &"") -> bool:
	if kind == &"":
		kind = weather
	return kind == &"rain" or kind == &"storm"


# --- Every frame -----------------------------------------------------------------

func _process(delta: float) -> void:
	if live != GameState.is_season_live() or weather != GameState.get_weather() or season != GameState.get_season():
		refresh()
	var player := get_tree().get_first_node_in_group("player") as Node2D
	var indoors: bool = player != null and player.get("current_interior") != null
	_update_speed(indoors)
	_update_look(delta, player, indoors)
	if not live:
		return
	if is_wet():
		_rain_in -= delta
		if _rain_in <= 0.0:
			_rain_in = GameConfig.RAIN_PASS_SEC
			rain_pass()
	if weather == &"storm" and lightning_enabled and not indoors and player != null:
		_bolt_in -= delta
		if _bolt_in <= 0.0:
			_bolt_in = _rng.randf_range(GameConfig.LIGHTNING_EVERY_SEC.x, GameConfig.LIGHTNING_EVERY_SEC.y)
			strike_at(_pick_strike_point(player))


## Snow: the player is slower outdoors (state mods; the neighbor and the raiders get the
## same factor through GameState.get_weather_speed_mult()).
func _update_speed(indoors: bool) -> void:
	var mult := GameState.get_weather_speed_mult()
	var slow := mult != 1.0 and not indoors
	if slow == _slowed:
		return
	_slowed = slow
	Arcade.set_state_mods(MODS_ID, {&"move_speed": [0.0, mult]} if slow else {})


func _on_node_added(node: Node) -> void:
	if node is CharacterBody2D and GameState.get_weather_speed_mult() != 1.0:
		_slow_raider.call_deferred(node)


func _slow_raider(node: Node) -> void:
	if is_instance_valid(node) and node.is_in_group("raider") and "speed" in node:
		node.speed *= GameState.get_weather_speed_mult()


# --- Rain ------------------------------------------------------------------------

## One pass of rain: every thirsty outdoor spot (yours and his) is watered, the can gets a
## pour. Returns how many spots it watered.
func rain_pass() -> int:
	var count := 0
	for group in [&"red_plot", &"blue_plot"]:
		for plot in get_tree().get_nodes_in_group(group):
			if plot.has_method("is_unlocked") and not plot.is_unlocked():
				continue
			for spot in plot.spots:
				if spot.is_growing() and spot.water < spot.get_water_sec() * 0.5:
					spot.water = spot.get_water_sec()
					spot.queue_redraw()
					count += 1
	GameState.refill_watering_can(1)
	return count


# --- Lightning -------------------------------------------------------------------

func _pick_strike_point(player: Node2D) -> Vector2:
	var roll := _rng.randf()
	if roll < GameConfig.LIGHTNING_AT_PLAYER:
		return player.global_position
	if roll < GameConfig.LIGHTNING_AT_PLAYER + GameConfig.LIGHTNING_AT_ENEMY and TimeManager.is_night():
		var foes: Array = []
		for node in get_tree().get_nodes_in_group("enemy"):
			var foe := node as Node2D
			if foe != null and foe.is_visible_in_tree() and GameConfig.WALK_AREA.has_point(foe.global_position):
				foes.append(foe)
		if not foes.is_empty():
			return (foes[_rng.randi() % foes.size()] as Node2D).global_position \
				+ Vector2(_rng.randf_range(-30.0, 30.0), _rng.randf_range(-20.0, 20.0))
	var at := player.global_position + Vector2(_rng.randf_range(-420.0, 420.0), _rng.randf_range(-220.0, 220.0))
	var area: Rect2 = GameConfig.WALK_AREA
	return at.clamp(area.position, area.end)


## A lightning strike at a world point: the tell now, the bolt after `tell_sec`.
func strike_at(at: Vector2, tell_sec: float = -1.0) -> LightningStrike:
	var strike := LightningStrike.new()
	if tell_sec >= 0.0:
		strike.tell_sec = tell_sec
	strike.position = at
	var player := get_tree().get_first_node_in_group("player") as Node2D
	var parent: Node = player.get_parent() if player != null else get_tree().current_scene
	parent.add_child(strike)
	strikes += 1
	return strike


# --- Snow: the pond ----------------------------------------------------------------

func _set_pond_frozen(frozen: bool) -> void:
	if frozen == pond_frozen:
		return
	pond_frozen = frozen
	for spot in get_tree().get_nodes_in_group("fishing_spot"):
		if frozen:
			if spot.has_method("cancel"):
				spot.cancel()
			spot.set_meta(&"season_was_interactable", spot.is_in_group("interactable"))
			spot.remove_from_group("interactable")
		elif spot.get_meta(&"season_was_interactable", false):
			spot.add_to_group("interactable")
	for pond in get_tree().get_nodes_in_group("pond"):
		var ice := pond.get_node_or_null("SeasonIce")
		if frozen and ice == null:
			pond.add_child(_make_ice())
		elif not frozen and ice != null:
			ice.queue_free()


func _make_ice() -> Node2D:
	var ice := Polygon2D.new()
	ice.name = "SeasonIce"
	var points := PackedVector2Array()
	for i in 28:
		var a := TAU * i / 28.0
		points.append(Vector2(cos(a) * 104.0, sin(a) * 45.0))
	ice.polygon = points
	ice.color = Color(0.86, 0.94, 1.0, 0.72)
	ice.z_index = -9
	return ice


# --- The look --------------------------------------------------------------------

func _build_sky() -> void:
	_sky = CanvasLayer.new()
	_sky.name = "SeasonSky"
	_sky.layer = 2
	add_child(_sky)
	_tint = ColorRect.new()
	_tint.name = "Tint"
	_tint.set_anchors_preset(Control.PRESET_FULL_RECT)
	_tint.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var mul := CanvasItemMaterial.new()
	mul.blend_mode = CanvasItemMaterial.BLEND_MODE_MUL
	_tint.material = mul
	_tint.color = Color.WHITE
	_tint.visible = false
	_sky.add_child(_tint)
	_veil = ColorRect.new()
	_veil.name = "Veil"
	_veil.set_anchors_preset(Control.PRESET_FULL_RECT)
	_veil.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_veil.color = Color(1, 1, 1, 0)
	_veil.visible = false
	_sky.add_child(_veil)
	_particles[&"pollen"] = _make_particles(&"pollen", TEX_POLLEN, 26, 11.0, Vector2(-0.6, 0.25), Vector2(30, 70),
		Vector2(0.8, 1.6), Color(1.0, 0.95, 0.55, 0.65), 0.0)
	_particles[&"leaf"] = _make_particles(&"leaf", TEX_LEAF, 20, 10.0, Vector2(-1.0, 0.55), Vector2(120, 230),
		Vector2(0.7, 1.3), Color(1.0, 0.6, 0.2, 0.95), 220.0)
	_particles[&"flurry"] = _make_particles(&"flurry", TEX_SNOW, 40, 11.0, Vector2(-0.25, 1.0), Vector2(70, 130),
		Vector2(0.5, 1.0), Color(1, 1, 1, 0.8), 40.0)
	_particles[&"snow"] = _make_particles(&"snow", TEX_SNOW, 220, 9.0, Vector2(-0.3, 1.0), Vector2(110, 200),
		Vector2(0.6, 1.4), Color(1, 1, 1, 0.92), 60.0)
	_particles[&"rain"] = _make_particles(&"rain", TEX_RAIN, 260, 0.9, Vector2(-0.22, 1.0), Vector2(1500, 1900),
		Vector2(1.4, 2.4), Color(0.8, 0.88, 1.0, 0.7), 0.0, true)
	_particles[&"storm"] = _make_particles(&"storm", TEX_RAIN, 480, 0.75, Vector2(-0.4, 1.0), Vector2(1900, 2400),
		Vector2(1.6, 2.8), Color(0.8, 0.88, 1.0, 0.8), 0.0, true)
	_fog = ColorRect.new()
	_fog.name = "Fog"
	_fog.set_anchors_preset(Control.PRESET_FULL_RECT)
	_fog.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_fog_mat = ShaderMaterial.new()
	_fog_mat.shader = FOG_SHADER
	_fog_mat.set_shader_parameter("noise_tex", FOG_NOISE)
	_fog_mat.set_shader_parameter("fog_color", GameConfig.FOG_COLOR)
	_fog_mat.set_shader_parameter("sight", GameConfig.FOG_SIGHT)
	_fog.material = _fog_mat
	_fog.visible = false
	_sky.add_child(_fog)


## Screen-space particles falling across the whole view (emitted along the top and the
## right edge, since everything drifts left).
func _make_particles(p_name: StringName, tex: Texture2D, amount: int, life: float, dir: Vector2, speed: Vector2,
		scale_range: Vector2, color: Color, spin: float, align: bool = false) -> CPUParticles2D:
	var p := CPUParticles2D.new()
	p.name = String(p_name).capitalize()
	p.texture = tex
	p.amount = amount
	p.lifetime = life
	p.preprocess = life
	p.emission_shape = CPUParticles2D.EMISSION_SHAPE_RECTANGLE
	p.emission_rect_extents = Vector2(1500, 620) if life > 2.0 else Vector2(1400, 20)
	p.position = Vector2(1100, 400) if life > 2.0 else Vector2(1100, -60)
	p.direction = dir.normalized()
	p.spread = 4.0 if align else 18.0
	p.gravity = Vector2.ZERO
	p.initial_velocity_min = speed.x
	p.initial_velocity_max = speed.y
	p.angular_velocity_min = -spin
	p.angular_velocity_max = spin
	p.angle_min = 0.0 if align else -180.0
	p.angle_max = 0.0 if align else 180.0
	p.particle_flag_align_y = align
	p.scale_amount_min = scale_range.x * 0.5
	p.scale_amount_max = scale_range.y * 0.5
	p.color = color
	if life > 2.0:
		# Fade in and out, so nothing pops inside the view.
		var ramp := Gradient.new()
		ramp.offsets = PackedFloat32Array([0.0, 0.12, 0.85, 1.0])
		ramp.colors = PackedColorArray([Color(1, 1, 1, 0), Color.WHITE, Color.WHITE, Color(1, 1, 1, 0)])
		p.color_ramp = ramp
	p.emitting = false
	p.visible = false
	_sky.add_child(p)
	return p


## Which particle sets fall now.
func get_active_particles() -> Array[StringName]:
	var list: Array[StringName] = []
	if not live:
		return list
	match weather:
		&"rain": list.append(&"rain")
		&"storm": list.append(&"storm")
		&"snow": list.append(&"snow")
	if list.is_empty() and weather != &"fog":
		match season:
			&"spring": list.append(&"pollen")
			&"autumn": list.append(&"leaf")
			&"winter": list.append(&"flurry")
	return list


## The colour multiplied over the world now (white = nothing).
func get_screen_tint() -> Color:
	if not live:
		return Color.WHITE
	var tint: Color = (GameConfig.SEASON_LOOK[season] as Array)[0]
	tint *= GameConfig.WEATHER_TINT.get(weather, Color.WHITE) as Color
	var dark := TimeManager.get_darkness()
	if season == &"winter":
		var light := lerpf(GameConfig.WINTER_DAY_LIGHT, 1.0, dark)
		tint = Color(tint.r * light, tint.g * light, tint.b * light)
	# The night has its own tint: the season only leans on it.
	return tint.lerp(Color.WHITE, dark * 0.5)


func _update_look(delta: float, player: Node2D, indoors: bool) -> void:
	var k := clampf(delta / BLEND_SEC * 3.0, 0.0, 1.0)
	var outdoors := live and not indoors
	var target := get_screen_tint() if outdoors else Color.WHITE
	_tint.color = _tint.color.lerp(target, 1.0 if not outdoors else k)
	if absf(_tint.color.r - target.r) + absf(_tint.color.g - target.g) + absf(_tint.color.b - target.b) < 0.006:
		_tint.color = target
	_tint.visible = not _tint.color.is_equal_approx(Color.WHITE)
	var veil: Color = (GameConfig.SEASON_LOOK[season] as Array)[3]
	if not outdoors:
		veil.a = 0.0
	# Less at night: the night tint already owns the dark.
	veil.a *= 1.0 - 0.5 * TimeManager.get_darkness()
	_veil.color = _veil.color.lerp(veil, 1.0 if not outdoors else k)
	_veil.visible = _veil.color.a > 0.004
	var active := get_active_particles()
	for id: StringName in _particles:
		var p: CPUParticles2D = _particles[id]
		var on := outdoors and id in active
		if on != p.emitting:
			p.emitting = on
			if on:
				p.restart()
		p.visible = outdoors
	# Fog: a sight circle around the player.
	var fog_on := outdoors and weather == &"fog"
	_fog_strength = move_toward(_fog_strength, 1.0 if fog_on else 0.0, delta / BLEND_SEC if not indoors else 1.0)
	_fog.visible = _fog_strength > 0.001
	if _fog.visible:
		var view := get_viewport().get_visible_rect().size
		var centre := Vector2(0.5, 0.5)
		if player != null:
			var at: Vector2 = player.get_global_transform_with_canvas().origin + Vector2(0, -40)
			centre = Vector2(at.x / view.x, at.y / view.y)
		_fog_mat.set_shader_parameter("center", centre)
		_fog_mat.set_shader_parameter("aspect", view.x / maxf(1.0, view.y))
		_fog_mat.set_shader_parameter("strength", _fog_strength)
	_update_ground(delta, k)


## Ground and tree tints, puddles and snow patches (world items: they take the night tint).
func _update_ground(delta: float, k: float) -> void:
	var look: Array = GameConfig.SEASON_LOOK[season if live else &"spring"]
	var ground: Color = look[1] if live else Color.WHITE
	var trees: Color = look[2] if live else Color.WHITE
	if not _ground_tint.is_equal_approx(ground):
		_ground_tint = _ground_tint.lerp(ground, k)
		if _ground_tint.is_equal_approx(ground):
			_ground_tint = ground
		for node in get_tree().get_nodes_in_group("terrain"):
			(node as CanvasItem).modulate = _ground_tint
		var scene := get_tree().current_scene
		var grass: CanvasItem = null
		if scene != null:
			grass = scene.get_node_or_null("Overworld/GrassField") as CanvasItem
		if grass != null:
			grass.modulate = _ground_tint
	_tree_in -= delta
	if _tree_in <= 0.0 or not _tree_tint.is_equal_approx(trees):
		_tree_in = 2.0
		_tree_tint = _tree_tint.lerp(trees, k) if not _tree_tint.is_equal_approx(trees) else trees
		for tree in get_tree().get_nodes_in_group("tree"):
			var sprite := tree.get("sprite") as CanvasItem
			if sprite != null:
				sprite.modulate = Color(_tree_tint.r, _tree_tint.g, _tree_tint.b, sprite.modulate.a)
	var puddle_goal := 1.0 if live and is_wet() else 0.0
	var snow_goal := 0.0
	if live and (weather == &"snow" or season == &"winter"):
		snow_goal = 1.0 if weather == &"snow" else 0.6
	if puddle_goal > 0.0 or snow_goal > 0.0:
		_ensure_decor()
	if _decor == null:
		return
	_puddle_alpha = move_toward(_puddle_alpha, puddle_goal, delta / 4.0)
	_snow_alpha = move_toward(_snow_alpha, snow_goal, delta / 4.0)
	for i in _puddles.size():
		_puddles[i].visible = _puddle_alpha > 0.01
		_puddles[i].modulate.a = _puddle_alpha
	for i in _snow.size():
		# The first patches come with the winter, the rest only while it snows.
		var a := clampf(_snow_alpha * 2.0 - (0.0 if i % 2 == 0 else 1.0), 0.0, 1.0)
		_snow[i].visible = a > 0.01
		_snow[i].modulate.a = a


## Puddles and snow patches: one small sprite each (few lights touch a small item), flat on
## the ground under everything that stands (z -9, like the pond), away from fields and water.
func _ensure_decor() -> void:
	if _decor != null or get_tree().current_scene == null:
		return
	var world := get_tree().current_scene.get_node_or_null("Overworld")
	if world == null:
		return
	_decor = Node2D.new()
	_decor.name = "SeasonDecor"
	_decor.z_index = -9
	world.add_child(_decor)
	var keep_off: Array[Rect2] = []
	for group in [&"red_plot", &"blue_plot", &"pond"]:
		for node in get_tree().get_nodes_in_group(group):
			keep_off.append(Rect2((node as Node2D).global_position - Vector2(170, 150), Vector2(340, 220)))
	var rng := RandomNumberGenerator.new()
	rng.seed = 1107
	var area: Rect2 = GameConfig.WALK_AREA
	_puddles = _scatter(TEX_PUDDLE, GameConfig.PUDDLE_COUNT, rng, area, keep_off, Vector2(0.35, 0.6))
	_snow = _scatter(TEX_SNOW_PATCH, GameConfig.SNOW_PATCH_COUNT, rng, area, keep_off, Vector2(0.5, 1.3))


func _scatter(tex: Texture2D, count: int, rng: RandomNumberGenerator, area: Rect2, keep_off: Array[Rect2],
		scale_range: Vector2) -> Array[Sprite2D]:
	var list: Array[Sprite2D] = []
	var tries := 0
	while list.size() < count and tries < count * 20:
		tries += 1
		var at := Vector2(rng.randf_range(area.position.x + 40.0, area.end.x - 40.0),
			rng.randf_range(area.position.y + 20.0, area.end.y - 20.0))
		var blocked := false
		for r in keep_off:
			if r.has_point(at):
				blocked = true
				break
		if blocked:
			continue
		var sprite := Sprite2D.new()
		sprite.texture = tex
		sprite.position = at
		var s := rng.randf_range(scale_range.x, scale_range.y)
		sprite.scale = Vector2(s, s)
		sprite.flip_h = rng.randf() < 0.5
		sprite.modulate.a = 0.0
		sprite.visible = false
		_decor.add_child(sprite)
		list.append(sprite)
	return list
