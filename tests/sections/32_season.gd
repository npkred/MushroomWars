extends RefCounted
## v0.12 [SEASON]: seasons and weather. Off in scripted runs (checked first), then switched
## on: the calendar, growth per season and kind, the season's price lean, the weather roll +
## forecast, rain (waters fields, refills the can, no drying), heat (dries faster), snow
## (slower outdoors, frozen pond), fog (turret range, the sight circle), storm (lightning:
## a tell, then damage to whoever stands there; fewer but tougher raiders), the dawn
## bookkeeping (weather_day, medals, signals) and the HUD chip.


func run(t) -> void:
	await t.new_game()
	var gs: Node = t.root.get_node("GameState")
	var tm: Node = t.root.get_node("TimeManager")
	var ev: Node = t.root.get_node("Events")
	var main: Node = t.root.get_node("Main")
	var season = main.get_node("Season")
	var player = t.get_first_node_in_group("player")
	var plot = null
	for p in t.get_nodes_in_group("red_plot"):
		if p.is_unlocked():
			plot = p
			break
	var spot = plot.spots[0]
	gs.coins = 100000

	print("  off in scripted runs")
	gs.day_number = 11
	t.check(not gs.is_season_live() and gs.get_weather() == &"clear" and gs.get_forecast() == &"clear",
		"scripted runs: seasons are not live, the weather is clear")
	t.check(gs.get_season() == &"winter" and is_equal_approx(gs.get_season_growth(&"daisy"), 1.0)
		and is_equal_approx(gs.get_season_price_factor(), 1.0) and is_equal_approx(gs.get_weather_dry_mult(), 1.0)
		and is_equal_approx(gs.get_weather_raid_size_mult(11), 1.0), "and every factor is x1.0")
	await t.wait_frames(3)
	t.check(not season.live and not season.chip.visible and season.get_active_particles().is_empty()
		and season.get_screen_tint() == Color.WHITE, "no chip, no tint, no particles")
	t.check(not gs.extras.has("season"), "nothing saved")
	gs.day_number = 1

	print("  the calendar + art")
	t.check(gs.get_season_on(1) == &"spring" and gs.get_season_on(4) == &"summer" and gs.get_season_on(9) == &"autumn"
		and gs.get_season_on(12) == &"winter" and gs.get_day_in_season(5) == 2, "3 days per season")
	var art_ok := true
	for s in GameConfig.SEASONS:
		art_ok = art_ok and ResourceLoader.exists("res://assets/sprites/season/hd/season_%s.png" % s)
		art_ok = art_ok and GameConfig.SEASON_GROWTH.has(s) and GameConfig.SEASON_PRICE.has(s) \
			and GameConfig.WEATHER_TABLE.has(s) and GameConfig.SEASON_LOOK.has(s)
	for w in GameConfig.WEATHERS:
		art_ok = art_ok and ResourceLoader.exists("res://assets/sprites/season/hd/weather_%s.png" % w)
		art_ok = art_ok and GameConfig.WEATHER_NAMES.has(w) and GameConfig.WEATHER_TIPS.has(w)
	t.check(art_ok, "every season and weather has its icon and its numbers")
	var kinds_ok := true
	for s in GameConfig.SEASON_GROWTH:
		for kind in GameConfig.SEASON_GROWTH[s]:
			kinds_ok = kinds_ok and (str(kind) == "default" or FlowerCatalog.has_kind(kind))
	t.check(kinds_ok, "the growth table only names real flower kinds")

	print("  season rules")
	var changes: Array = []
	var on_weather := func(kind: StringName) -> void: changes.append(kind)
	ev.weather_changed.connect(on_weather)
	gs.season_enabled_override = 1
	gs.weather_override = &"clear"
	await t.wait_frames(3)
	t.check(season.live and changes == [&"clear"], "switched on: the director follows (weather_changed)")
	t.check(gs.get_season_growth(&"daisy") > 1.0, "spring: daisies grow faster")
	var normal: int = gs.get_flower_price()
	gs.day_number = 11
	t.check(gs.get_season() == &"winter" and gs.get_season_growth(&"daisy") < 0.7
		and gs.get_season_growth(&"moonbell") > 1.0, "winter: slow daisies, happy moonbells")
	t.check(gs.get_flower_price() > normal and gs.get_flower_price_on(2) < gs.get_flower_price(),
		"winter prices are high; the board's price for a spring day is not")
	gs.day_number = 5
	t.check(gs.get_season_growth(&"sunflower") > gs.get_season_growth(&"daisy"), "summer: sunflowers lead")
	# Growth really follows it: the same spot, the same time, two seasons.
	gs.day_number = 1
	spot.plant(&"daisy")
	spot.water = 1000.0
	await t.wait_sec(0.5)
	var spring_progress: float = spot.progress + float(spot.stage - 1) * spot.get_stage_sec()
	gs.day_number = 11
	spot.plant(&"daisy")
	spot.water = 1000.0
	await t.wait_sec(0.5)
	var winter_progress: float = spot.progress + float(spot.stage - 1) * spot.get_stage_sec()
	t.check(winter_progress < spring_progress * 0.75, "a daisy grows much slower in winter (%.2f < %.2f)" % [winter_progress, spring_progress])
	await t.wait_frames(3)
	t.check(season.season == &"winter" and season.get_screen_tint().r < 0.95 and &"flurry" in season.get_active_particles(),
		"winter look: a cold tint and flurries")
	gs.day_number = 8
	await t.wait_frames(3)
	t.check(&"leaf" in season.get_active_particles(), "autumn: falling leaves")
	gs.day_number = 2

	print("  the roll + forecast")
	gs.weather_override = &""
	t.check(gs.get_weather(1) == &"clear", "day 1 is always clear")
	var seen := {}
	var legal := true
	for day in range(2, 13):
		var kind: StringName = gs.get_weather(day)
		seen[kind] = true
		legal = legal and GameConfig.WEATHER_TABLE[gs.get_season_on(day)].has(kind) and kind == gs.get_weather(day)
	t.check(legal and seen.size() >= 2, "every day's weather comes from its season's table, the same each time asked")
	t.check(gs.get_forecast() == gs.get_weather(3), "the forecast is tomorrow's weather")
	gs.forecast_override = &"fog"
	t.check(gs.get_forecast() == &"fog", "tests can pin the forecast")
	gs.forecast_override = &""

	print("  rain")
	gs.weather_override = &"rain"
	gs.can_limit_override = 1
	gs.get_extra(&"farm")["can_used"] = 3
	for s in plot.spots:
		s.plant(&"daisy")
	t.check(spot.is_thirsty(), "freshly planted: thirsty")
	var can_before: int = gs.get_can_water()
	await t.wait_frames(5)
	t.check(season.weather == &"rain" and changes.back() == &"rain", "it rains (weather_changed)")
	var all_wet := true
	for s in plot.spots:
		all_wet = all_wet and not s.is_thirsty()
	t.check(all_wet, "rain waters every spot of the field")
	t.check(gs.get_can_water() > can_before, "and puts water in the can")
	var water_before: float = spot.water
	await t.wait_sec(0.4)
	t.check(is_equal_approx(spot.water, water_before) and gs.get_weather_dry_mult() == 0.0, "nothing dries while it rains")
	t.check(&"rain" in season.get_active_particles() and season.get_screen_tint().b > season.get_screen_tint().r,
		"rain look: streaks and a grey-blue tint")
	gs.can_limit_override = -1

	print("  heat")
	gs.weather_override = &"heat"
	water_before = spot.water
	await t.wait_sec(0.5)
	t.check(water_before - spot.water > 0.5 * 1.4, "a heat wave dries the soil faster (%.2f)" % (water_before - spot.water))
	t.check(gs.get_weather_raid_size_mult() > 1.0 and gs.get_weather_raid_hp_mult() < 1.0, "heat night: a bigger, weaker mob")

	print("  snow")
	gs.weather_override = &"clear"
	await t.wait_frames(3)
	var speed_clear: float = gs.get_player_speed()
	var neighbor_clear: float = gs.get_neighbor_speed()
	var pond_spot = t.get_first_node_in_group("fishing_spot")
	var could_fish: bool = pond_spot != null and pond_spot.is_in_group("interactable")
	gs.weather_override = &"snow"
	await t.wait_frames(3)
	t.check(gs.get_player_speed() < speed_clear and gs.get_neighbor_speed() < neighbor_clear, "snow slows you and the neighbor outdoors")
	var raider = main.get_node("Waves").spawn_raider(&"grunt", 0, Vector2(1500, 700))
	await t.wait_frames(3)
	t.check(raider.speed < float(GameConfig.RAIDER_SPEED[&"grunt"]) * 0.95, "and the raiders")
	raider.vanish()
	t.check(season.pond_frozen and gs.is_pond_frozen(), "the pond freezes")
	if pond_spot != null:
		t.check(not pond_spot.is_in_group("interactable") and pond_spot.get_parent().get_node_or_null("SeasonIce") != null
			or t.get_first_node_in_group("pond").get_node_or_null("SeasonIce") != null, "no fishing on the ice")
	t.check(&"snow" in season.get_active_particles(), "snow falls")
	gs.weather_override = &"clear"
	await t.wait_frames(3)
	t.check(is_equal_approx(gs.get_player_speed(), speed_clear) and not season.pond_frozen, "it thaws: speed and pond are back")
	if pond_spot != null:
		t.check(pond_spot.is_in_group("interactable") == could_fish, "the fishing spot works again")

	print("  fog")
	var range_clear: float = gs.get_defense_stat(&"spore_turret", &"range", 1)
	gs.weather_override = &"fog"
	await t.wait_sec(0.6)
	t.check(range_clear > 0.0 and gs.get_defense_stat(&"spore_turret", &"range", 1) < range_clear * 0.8, "fog shortens turret range")
	t.check(season.get_node("SeasonSky/Fog").visible, "the sight circle closes in")

	print("  storm")
	gs.weather_override = &"storm"
	season.lightning_enabled = false
	await t.wait_frames(3)
	t.check(gs.get_weather_dry_mult() == 0.0 and &"storm" in season.get_active_particles(), "a storm is rain too")
	gs.day_number = 3
	var calm_size: int = 0
	gs.weather_override = &"clear"
	calm_size = gs.get_wave_size(3, 2, 2)
	var calm_hp: int = gs.get_raider_max_hp(&"grunt")
	gs.weather_override = &"storm"
	t.check(gs.get_wave_size(3, 2, 2) < calm_size and gs.get_raider_max_hp(&"grunt") > calm_hp,
		"storm night: fewer but tougher raiders (%d < %d, %d > %d hp)" % [gs.get_wave_size(3, 2, 2), calm_size, gs.get_raider_max_hp(&"grunt"), calm_hp])
	var warned: Array = []
	var on_warn := func(at: Vector2, _r: float) -> void: warned.append(at)
	ev.lightning_warned.connect(on_warn)
	player.global_position = Vector2(300, 700)
	var hp_before: int = player.health.current_health
	var bolt = season.strike_at(player.global_position, 0.3)
	await t.wait_frames(3)
	t.check(warned.size() == 1 and not bolt.struck and player.health.current_health == hp_before, "lightning: first a tell")
	await t.wait_sec(0.45)
	t.check(player.health.current_health == hp_before - gs.get_lightning_damage(), "then the bolt hurts whoever stands there")
	# Step aside in time: nothing happens. A raider under it is hit harder.
	tm.advance_phase()  # night 3 (raiders flee by day)
	await t.wait_frames(3)
	player.health.heal_full()
	hp_before = player.health.current_health
	var foe = main.get_node("Waves").spawn_raider(&"grunt", 0, Vector2(700, 700))
	await t.wait_frames(3)
	var foe_hp: int = foe.health.current_health
	bolt = season.strike_at(foe.global_position, 0.03)
	await t.wait_sec(0.15)
	t.check(player.health.current_health == hp_before, "out of the ring: safe")
	t.check(bolt.struck and bolt.victims.has(foe) and (not is_instance_valid(foe) or foe.health.current_health < foe_hp
		or foe.is_knocked_out()), "raiders are struck too")
	if is_instance_valid(foe):
		foe.vanish()
	ev.lightning_warned.disconnect(on_warn)
	player.health.heal_full()

	print("  dawn: signals, the goal kind, the chip")
	var kinds: Array = []
	var on_progress := func(kind: StringName, _n: int) -> void: kinds.append(kind)
	ev.progress_made.connect(on_progress)
	var seasons: Array = []
	var on_season := func(s: StringName) -> void: seasons.append(s)
	ev.season_changed.connect(on_season)
	changes.clear()
	gs.day_number = 3
	if tm.is_day():
		tm.advance_phase()
	await t.wait_frames(3)
	tm.advance_phase()  # dawn of day 4: summer
	await t.wait_frames(5)
	t.check(gs.day_number == 4 and seasons == [&"summer"], "a new season is announced (season_changed)")
	t.check(changes.has(&"storm") and &"weather_day" in kinds, "dawn: weather_changed, and a day of bad weather counts (weather_day)")
	t.check(season.get_weather_text().contains("Storm"), "the dawn tip names the weather")
	t.check(season.chip.should_show() and season.chip.season == &"summer" and season.chip.day_in_season == 1
		and season.chip.weather == &"storm", "the HUD chip shows season, day and weather")
	ev.menu_visibility_changed.emit(true)
	t.check(not season.chip.should_show(), "hidden while a menu is open")
	ev.menu_visibility_changed.emit(false)
	var region := Rect2(1100, 20, 240, 50)
	t.check(region.encloses(Rect2(season.chip.position, season.chip.size)), "the chip stays inside the SEASON region")
	ev.progress_made.disconnect(on_progress)
	ev.season_changed.disconnect(on_season)
	ev.weather_changed.disconnect(on_weather)

	# Leave everything as a scripted run expects it.
	gs.season_enabled_override = -1
	gs.weather_override = &""
	gs.forecast_override = &""
	season.lightning_enabled = true
	await t.wait_frames(40)
	t.check(not season.live and is_equal_approx(gs.get_player_speed(), speed_clear) and not season.get_node("SeasonSky/Tint").visible,
		"switched off again: everything back to normal")
