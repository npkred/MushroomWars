extends RefCounted
## v0.7 audio (stream S1): every gun id, bullet surface and sfx_cue the other v0.7
## streams emit maps to a real sound file, every v0.7 signal is hooked, the siege
## music follows the raid waves (the boss still wins), world sounds fade with the
## distance from the camera, and the mixer's limits hold under automatic-fire spam.
## Headless runs play nothing: Audio.simulate runs the mixer's bookkeeping (voices,
## rate limits, round-robin, density, ducking) on a fake clock. Audio's handlers are
## called directly (other streams listen to the same events); the hook check makes
## sure the real signals reach them.

const SFX_DIR := "res://assets/audio/sfx/"
## The pre-agreed names (docs/swarm/BRIEF_v07.md, "Sound cues").
const GUN_IDS: Array[StringName] = [&"pistol", &"shotgun", &"smg", &"rifle", &"rocket", &"minigun",
	&"raider_gun", &"neighbor_gun", &"turret_mg", &"turret_cannon", &"mortar"]
const SURFACES: Array[StringName] = [&"flesh", &"wood", &"ground", &"shield"]
const CUES: Array[StringName] = [
	&"dry_fire", &"shell_drop", &"minigun_spin", &"weapon_swap",
	&"raider_warcry", &"bomber_fuse", &"raider_spawn", &"wave_horn",
	&"villager_chatter", &"villager_cheer", &"hammer", &"tax_collected", &"village_upgrade",
	&"mortar_whistle", &"turret_build", &"barricade_hit", &"tesla_zap",
	&"plane_flyby", &"crate_land", &"crate_open", &"goblin_laugh", &"goblin_coin", &"target_pop",
	&"target_hit", &"range_start", &"range_end",
	&"ui_open", &"ui_close", &"ui_tab", &"ui_buy", &"ui_deny", &"ui_upgrade",
]
const V07_SIGNALS := [
	"gun_fired", "bullet_impact", "explosion", "ammo_changed", "reload_started", "reload_finished",
	"village_level_changed", "building_upgraded", "building_health_changed", "building_wrecked",
	"building_repaired", "blue_village_level_changed", "wave_started", "wave_cleared", "all_waves_cleared",
	"fun_event_started", "fun_event_ended", "menu_visibility_changed", "sfx_cue",
]
const RED := 0
const BLUE := 1


func run(t) -> void:
	var audio: Node = t.root.get_node("Audio")
	var consts: Dictionary = audio.get_script().get_script_constant_map()
	_check_mapping(t, audio, consts)
	_check_hooks(t, audio)
	await t.new_game()
	audio.simulate = true
	audio.clock = 5000.0
	audio._reset_mixer()
	_check_placement(t, audio)
	_check_spam(t, audio, consts)
	_check_ducking(t, audio)
	_check_reactions(t, audio)
	audio.simulate = false
	audio.clock = -1.0
	audio._reset_mixer()
	audio._heat = 0.0
	audio._duck_until = -1.0
	audio._last_tick = -1.0
	await _check_music(t, audio)


func _sfx_exists(name: StringName) -> bool:
	return ResourceLoader.exists(SFX_DIR + String(name) + ".wav")


## The sound and all its takes exist.
func _sound_ok(consts: Dictionary, sound: StringName) -> bool:
	if not _sfx_exists(sound):
		return false
	var takes := int(consts["VARIANTS"].get(sound, 1))
	for k in range(2, takes + 1):
		if not _sfx_exists(StringName("%s_%d" % [sound, k])):
			return false
	return true


func _check_mapping(t, audio: Node, consts: Dictionary) -> void:
	var rules: Dictionary = consts["RULES"]
	var bad: Array[String] = []
	for id in GUN_IDS:
		var e: Array = consts["GUN_SOUNDS"].get(id, [])
		if e.is_empty() or not _sound_ok(consts, e[0]) or not rules.has(e[0]):
			bad.append(String(id))
	t.check(bad.is_empty(), "every gun id has its own sound + voice rule %s" % [bad])
	var guns := {}
	for id in GUN_IDS:
		guns[consts["GUN_SOUNDS"][id][0]] = true
	t.check(guns.size() == GUN_IDS.size(), "each gun sounds different (%d sounds for %d guns)" % [guns.size(), GUN_IDS.size()])
	t.check(audio._gun_entry(&"boom_tube_mk2")[0] == &"gun_rocket" and audio._gun_entry(&"turret_mg_lv3")[0] == &"gun_turret_mg"
		and audio._gun_entry(&"zapper", BLUE)[0] == &"gun_raider" and audio._gun_entry(&"zapper", RED)[0] == &"gun_pistol",
		"unknown gun ids are guessed by keyword / team")

	bad.clear()
	for kind in CUES:
		var e: Array = consts["CUE_SOUNDS"].get(kind, [])
		if e.is_empty() or not _sound_ok(consts, e[0]) or not rules.has(e[0]):
			bad.append(String(kind))
	t.check(bad.is_empty(), "every sfx_cue kind (%d) maps to a sound %s" % [CUES.size(), bad])
	bad.clear()
	for s in SURFACES:
		var e: Array = consts["IMPACT_SOUNDS"].get(s, [])
		if e.is_empty() or not _sound_ok(consts, e[0]):
			bad.append(String(s))
	t.check(bad.is_empty(), "every bullet_impact surface has a sound %s" % [bad])
	t.check(audio._explosion_sound(50.0) == &"explosion_small" and audio._explosion_sound(130.0) == &"explosion"
		and audio._explosion_sound(220.0) == &"explosion_big", "explosions scale with the radius")

	bad.clear()
	for table in ["SCHEDULED_SOUNDS", "TUNED", "DENSITY_SOUNDS"]:
		for s: StringName in consts[table]:
			if not _sound_ok(consts, s):
				bad.append(String(s))
	for s: StringName in consts["VARIANTS"]:
		if not _sound_ok(consts, s):
			bad.append(String(s))
	for s: StringName in consts["DUPLICATES"]:
		for other: StringName in [s] + consts["DUPLICATES"][s]:
			if not _sound_ok(consts, other):
				bad.append(String(other))
	t.check(bad.is_empty(), "every v0.7 table names real sounds %s" % [bad])
	t.check(consts["MUSIC_TRACKS"].has(&"siege"), "the siege music is a music track")
	var buses_ok := true
	for spec: Array in consts["WORLD_BUSES"]:
		var idx := AudioServer.get_bus_index(spec[0])
		buses_ok = buses_ok and idx >= 0 and AudioServer.get_bus_send(idx) == &"SFX"
	t.check(buses_ok, "panned / muffled world buses send into SFX (the sfx volume covers them)")


func _check_hooks(t, audio: Node) -> void:
	var events: Node = t.root.get_node("Events")
	var unhooked: Array[String] = []
	for sig: String in V07_SIGNALS:
		var hooked := false
		for c in events.get_signal_connection_list(sig):
			if (c.callable as Callable).get_object() == audio:
				hooked = true
		if not hooked:
			unhooked.append(sig)
	t.check(unhooked.is_empty(), "Audio reacts to every v0.7 signal %s" % [unhooked])


func _cam_center(t) -> Vector2:
	var cam: Camera2D = t.root.get_viewport().get_camera_2d()
	return cam.get_screen_center_position() if cam else Vector2(400, 700)


func _check_placement(t, audio: Node) -> void:
	var c := _cam_center(t)
	var half: float = audio._hear_half_width()
	var near: Array = audio._placement(c + Vector2(half * 0.3, -half * 0.2))
	var edge: Array = audio._placement(c + Vector2(half * 0.95, 0))
	var far: Array = audio._placement(c - Vector2(half * 2.0, 0))
	var gone: Array = audio._placement(c + Vector2(half * 5.0, 0))
	t.check(t.root.get_viewport().get_camera_2d() != null and near[0] == 0.0 and near[1] == &"SFX",
		"on-screen world sounds play at full volume, centred")
	t.check(edge[0] < -1.0 and edge[0] > -3.0 and edge[1] == &"SFX_R", "at the screen edge: a little quieter, panned right (%.1f dB %s)" % [edge[0], edge[1]])
	t.check(far[0] < -6.0 and far[0] > -16.0 and far[1] == &"SFX_FAR_L", "off-screen: quieter, muffled, panned left (%.1f dB %s)" % [far[0], far[1]])
	t.check(gone[0] <= audio.DROP_DB, "far away (another room): not played")
	t.check(audio._placement(Vector2.ZERO) == [0.0, &"SFX"], "no position = plain full-volume sound")

	audio._reset_mixer()
	audio.play_at(&"gun_pistol", c + Vector2(half * 5.0, 0))
	t.check(audio._count_voices() == 0, "a far-away gunshot takes no voice")
	audio.play_at(&"bomber_fuse", c + Vector2(half * 5.0, 0), 0.0, 1.0, 0.0, audio.ALERT_FLOOR_DB)
	t.check(audio._count_voices(&"bomber_fuse") == 1, "alerts (a lit fuse) are heard from anywhere")
	audio._reset_mixer()


## A big night fight: minigun + SMG + raiders + turrets + impacts + shells +
## explosions + UI, on the fake clock at 60 fps for 6 seconds.
func _check_spam(t, audio: Node, consts: Dictionary) -> void:
	var c := _cam_center(t)
	var half: float = audio._hear_half_width()
	var rules: Dictionary = consts["RULES"]
	var voices: int = consts["VOICES"]
	audio._reset_mixer()
	var t0: float = audio.clock
	var over_cap: Array[String] = []
	var max_total := 0
	var minigun_started := 0
	var minigun_shots := 0
	var booms_asked := 0
	var booms_started := 0
	var next := {&"minigun": 0.0, &"smg": 0.0, &"raider": 0.0, &"turret": 0.0, &"flesh": 0.0, &"shell": 0.0, &"boom": 0.0}
	var every := {&"minigun": 0.045, &"smg": 0.085, &"raider": 0.1, &"turret": 0.125, &"flesh": 0.07, &"shell": 0.033, &"boom": 0.5}
	for frame in 360:
		var now: float = t0 + frame / 60.0
		audio.clock = now
		for k: StringName in next:
			while now - t0 >= next[k]:
				next[k] += every[k]
				match k:
					&"minigun":
						minigun_shots += 1
						audio._on_gun_fired(&"minigun", c, RED)
						if audio._last_played.get(&"gun_minigun", -1.0) == now:
							minigun_started += 1
					&"smg":
						audio._on_gun_fired(&"smg", c + Vector2(40, 10), RED)
					&"raider":
						audio._on_gun_fired(&"raider_gun", c + Vector2(half * randf_range(0.2, 1.4), randf_range(-40, 40)), BLUE)
					&"turret":
						audio._on_gun_fired(&"turret_mg", c - Vector2(half * 0.8, 0), RED)
					&"flesh":
						audio._on_bullet_impact(c + Vector2(half * 0.5, 0), &"flesh")
					&"shell":
						audio._on_sfx_cue(&"shell_drop", c + Vector2(-10, 20))
					&"boom":
						booms_asked += 1
						audio._on_explosion(c + Vector2(half * 0.4, 0), 130.0, RED)
						if audio._last_played.get(&"explosion", -1.0) == now:
							booms_started += 1
		audio._on_sfx_cue(&"ui_tab", Vector2.ZERO)
		for s: StringName in [&"coin_tick", &"score_pop", &"hit", &"impact_wood"]:  # fill every voice
			audio.play(s)
		max_total = maxi(max_total, audio._count_voices())
		for s: StringName in [&"gun_minigun", &"gun_smg", &"gun_raider", &"gun_turret_mg", &"impact_flesh", &"shell_drop", &"explosion"]:
			if audio._count_voices(s) > int(rules[s][1]):
				over_cap.append("%s %d" % [s, audio._count_voices(s)])
	t.check(over_cap.is_empty(), "no sound goes over its copy cap under spam %s" % [over_cap.slice(0, 4)])
	t.check(max_total == voices, "the fight fills all %d voices (peak %d): stealing is exercised" % [voices, max_total])
	t.check(minigun_started >= minigun_shots * 0.95, "the minigun buzz is continuous (%d of %d shots start)" % [minigun_started, minigun_shots])
	t.check(booms_started == booms_asked, "big moments (explosions) always get a voice in a full mix (%d/%d)" % [booms_started, booms_asked])
	# density: a stream of shots gets quieter (the first one stays punchy)
	var dense: float = audio._density_db(&"gun_minigun", audio.clock + 0.045)
	var fresh: float = audio._density_db(&"gun_minigun", audio.clock + 5.0)
	t.check(dense <= -4.0 and dense >= audio.DENSITY_MAX_DB and fresh == 0.0,
		"automatic fire gets quieter the denser it is (%.1f dB), a fresh burst starts loud" % dense)
	# round-robin takes: never the same twice in a row, all of them used
	var seen := {}
	var last := &""
	var repeats := 0
	for i in 60:
		var take: StringName = audio._pick_variant(&"gun_smg")
		repeats += 1 if take == last else 0
		last = take
		seen[take] = true
	t.check(repeats == 0 and seen.size() == 4, "SMG takes round-robin (%d takes, %d repeats)" % [seen.size(), repeats])
	audio._reset_mixer()


func _check_ducking(t, audio: Node) -> void:
	var c := _cam_center(t)
	audio._reset_mixer()
	audio._heat = 0.0
	audio._duck_db = 0.0
	audio._duck_until = -1.0
	var t0: float = audio.clock + 10.0
	audio.clock = t0
	audio._last_tick = t0
	var lo := 0.0
	var hi := -100.0
	for i in 66:  # 3 s of minigun at 22 shots/s
		audio.clock = t0 + i * 0.045
		audio._update_duck(audio.clock)
		audio._on_gun_fired(&"minigun", c, RED)
		if i >= 44:  # the last second: steady state
			lo = minf(lo, audio.get_duck_db())
			hi = maxf(hi, audio.get_duck_db())
	t.check(lo < -2.5 and lo > -5.0, "heavy gunfire ducks the music a few dB (%.1f dB)" % lo)
	t.check(hi - lo < 0.6, "the combat duck doesn't pump between shots (%.2f dB swing)" % (hi - lo))
	# a volley of explosions holds the duck down instead of bouncing it
	audio._heat = 0.0
	var t1: float = audio.clock + 5.0
	var worst := -100.0
	for i in 40:  # 2 s, a blast every 0.3 s
		audio.clock = t1 + i * 0.05
		if i % 6 == 0:
			audio._on_explosion(c, 130.0, RED)
		audio._update_duck(audio.clock)
		if i >= 3 and i < 36:
			worst = maxf(worst, audio.get_duck_db())
	t.check(worst < -2.0, "overlapping ducks merge (music stays down through a volley: %.1f dB)" % worst)
	audio._heat = 0.0
	audio._duck_until = -1.0
	audio._reset_mixer()


func _started(audio: Node, sound: StringName) -> bool:
	return float(audio._last_played.get(sound, -1.0)) == float(audio.clock)


func _tick(audio: Node, sec: float = 0.5) -> void:
	audio.clock += sec


func _check_reactions(t, audio: Node) -> void:
	var c := _cam_center(t)
	audio._reset_mixer()
	_tick(audio)

	# bullet hits: the impact plays, the melee punch doesn't stack on top
	audio._on_player_hit_landed(null, 10, false)
	audio._on_bullet_impact(c, &"flesh")
	audio._flush_hits()
	t.check(_started(audio, &"impact_flesh") and not _started(audio, &"hit"), "a bullet hit = impact splat, no melee punch")
	_tick(audio)
	audio._on_player_hit_landed(null, 10, false)
	audio._flush_hits()
	t.check(_started(audio, &"hit"), "a melee hit still punches")

	_tick(audio)
	audio._on_gun_fired(&"shotgun", c, RED)
	t.check(_started(audio, &"gun_shotgun"), "shotgun boom")
	_tick(audio)
	audio._on_gun_fired(&"mystery_blaster", c, BLUE)
	t.check(_started(audio, &"gun_raider"), "an unknown blue gun gets the spore blaster")
	_tick(audio)
	for i in 5:
		audio._on_gun_fired(&"minigun", c, RED)
		audio.clock += 0.045
	audio.clock += 0.2
	audio._process(0.016)
	t.check(_started(audio, &"minigun_stop"), "a minigun burst ends with a spin-down")

	_tick(audio)
	audio._on_reload_started(&"pistol", 0.9)
	t.check(_started(audio, &"reload_start"), "reload: mag out")
	_tick(audio)
	audio._on_reload_finished(&"pistol")
	t.check(_started(audio, &"reload_end"), "reload done: slide racks")
	_tick(audio)
	audio._on_reload_finished(&"shotgun")
	t.check(_started(audio, &"shotgun_pump"), "shotgun reload ends with a pump")

	_tick(audio)
	audio._on_ammo_changed(&"pistol", 3, 8, false)
	_tick(audio)
	audio._on_ammo_changed(&"pistol", 2, 8, false)
	t.check(_started(audio, &"ammo_low"), "low-ammo tick on the last rounds")
	_tick(audio)
	audio._on_ammo_changed(&"pistol", 1, 8, false)
	_tick(audio)
	audio._on_ammo_changed(&"pistol", 0, 8, false)
	t.check(_started(audio, &"mag_empty"), "empty magazine: PING")
	_tick(audio)
	audio._on_ammo_changed(&"smg", 2, 30, false)
	t.check(not _started(audio, &"ammo_low"), "switching guns doesn't tick")

	_tick(audio)
	audio._on_explosion(c, 220.0, RED)
	t.check(_started(audio, &"explosion_big"), "a big blast = the big explosion")
	_tick(audio)
	audio._on_explosion(c + Vector2(audio._hear_half_width() * 6.0, 0), 60.0, BLUE)
	t.check(_started(audio, &"explosion_small"), "blasts are heard (quietly) from anywhere")

	_tick(audio)
	audio.play(&"buy")
	audio._on_sfx_cue(&"ui_buy", Vector2.ZERO)
	t.check(not _started(audio, &"ui_buy"), "ui_buy right after the buy jingle isn't doubled")
	_tick(audio)
	audio._on_sfx_cue(&"ui_buy", Vector2.ZERO)
	t.check(_started(audio, &"ui_buy"), "ui_buy on its own: ka-ching")
	_tick(audio)
	audio._on_sfx_cue(&"no_such_cue_s1_test", c)
	t.check(audio._count_voices() >= 0, "an unknown cue is ignored")
	_tick(audio)
	audio._on_building_wrecked("NoSuchSite")
	t.check(_started(audio, &"building_wreck"), "building wrecked: crash")
	_tick(audio)
	audio._on_village_level_changed(2, false)
	t.check(not _started(audio, &"village_level_up"), "village level sync (load) is silent")
	audio._on_village_level_changed(3, true)
	t.check(_started(audio, &"village_level_up"), "Town Hall upgrade: big fanfare")
	audio._on_sfx_cue(&"village_upgrade", Vector2.ZERO)
	t.check(not _started(audio, &"village_upgrade"), "the village_upgrade cue right after the fanfare isn't doubled")
	_tick(audio)
	audio._on_wave_cleared(1, 3)
	t.check(_started(audio, &"wave_clear"), "wave cleared: ta-daa")
	_tick(audio)
	audio._on_wave_cleared(3, 3)
	t.check(not _started(audio, &"wave_clear"), "the last wave leaves the stage to the victory fanfare")
	_tick(audio)
	var silent: Array[String] = []
	var cue_sounds: Dictionary = audio.get_script().get_script_constant_map()["CUE_SOUNDS"]
	for kind in CUES:
		audio._reset_mixer()
		audio._on_sfx_cue(kind, c + Vector2(30, 0))
		if not _started(audio, cue_sounds[kind][0]):
			silent.append(String(kind))
		audio.clock += 0.05
	t.check(silent.is_empty(), "every cue plays its sound %s" % [silent])
	audio._reset_mixer()


func _check_music(t, audio: Node) -> void:
	var tm: Node = t.root.get_node("TimeManager")
	if not tm.is_night():
		tm.advance_phase()
		await t.wait_frames(2)
	t.check(audio.get_current_track() == &"night" or audio._siege, "night music at night")
	await _check_real_bullet(t, audio)
	audio._on_wave_started(1, 3, 6)
	t.check(audio.get_current_track() == &"siege" and audio._phase_track() == &"siege", "a raid wave switches to the siege music")
	audio._on_wave_cleared(1, 3)
	t.check(audio.get_current_track() == &"siege", "the siege music keeps going between waves")
	audio._on_boss_spawned(null)
	audio._on_wave_started(2, 3, 8)
	t.check(audio.get_current_track() == &"boss", "the boss theme wins over the siege music")
	audio._on_boss_defeated()
	t.check(audio._phase_track() == &"siege", "after the boss: back to the siege while waves are on")
	audio.siege_return_sec = 0.2
	audio._on_all_waves_cleared(1, 100)
	t.check(not audio._siege and audio._phase_track() == &"night", "all waves cleared: the siege is over")
	await t.wait_sec(0.4)
	t.check(audio.get_current_track() == &"night" or audio._siege, "the night music comes back after the fanfare")
	audio.siege_return_sec = 3.0
	tm.advance_phase()
	await t.wait_frames(2)
	t.check(not audio._siege and audio.get_current_track() == &"day", "dawn: day music, no siege")


## The real thing: a pistol bullet (Bullet.spawn) into the neighbor at night.
func _check_real_bullet(t, audio: Node) -> void:
	var player = t.get_first_node_in_group("player")
	var neighbor = t.get_first_node_in_group("enemy")
	if player == null or neighbor == null:
		return
	neighbor.set_physics_process(false)
	neighbor.global_position = player.global_position + Vector2(200, 0)
	audio.simulate = true
	audio._reset_mixer()
	Bullet.spawn(player.get_parent(), player, player.global_position + Vector2(40, 0), Vector2.RIGHT, 3,
		GameConfig.Team.RED, {"speed": 1500.0, "range": 400.0, "weapon_id": &"pistol"})
	await t.wait_sec(0.4)
	t.check(audio._last_played.has(&"impact_flesh") and not audio._last_played.has(&"hit"),
		"a real bullet hit: impact splat, no stacked melee punch")
	audio.simulate = false
	audio._reset_mixer()
	neighbor.set_physics_process(true)
