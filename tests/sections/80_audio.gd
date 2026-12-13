extends RefCounted
## v0.6 audio (stream B4): every sound the code names exists, the music loops are
## loop-ready and click-free, the volume API stores its values, every v0.6 signal
## has a reaction. Audio is disabled when headless, so this checks data + API
## (and the state machine), never playback.

const SFX_DIR := "res://assets/audio/sfx/"
const MUSIC_DIR := "res://assets/audio/music/"
const V06_SIGNALS := [
	"score_changed", "score_popped", "level_up", "perk_choice_requested", "perk_chosen", "callout",
	"buff_changed", "game_results_ready", "medal_unlocked", "enemy_knocked_out", "coin_burst",
	"powerup_collected", "boss_spawned", "boss_health_changed", "boss_defeated",
]


func run(t) -> void:
	var audio: Node = t.root.get_node("Audio")
	var consts: Dictionary = audio.get_script().get_script_constant_map()
	_check_sounds(t, consts)
	_check_music(t, consts)
	_check_volume_api(t, audio)
	_check_hooks(t, audio)
	_check_logic(t, audio, consts)


func _sfx_exists(name: String) -> bool:
	return ResourceLoader.exists(SFX_DIR + name + ".wav")


func _check_sounds(t, consts: Dictionary) -> void:
	var names := {}
	var src := _code("res://scripts/autoload/audio.gd")
	var call_re := RegEx.create_from_string("(?:play|play_later)\\(\\s*&\"(\\w+)\"")
	for m in call_re.search_all(src):
		names[m.get_string(1)] = true
	for table in ["TRIM", "RULES", "VARIANTS"]:
		for k in consts[table]:
			names[String(k)] = true
	for table in ["CALLOUT_SOUNDS", "MEDAL_SOUNDS", "POWERUP_SOUNDS"]:
		var d: Dictionary = consts[table]
		for k in d:
			names[String(d[k])] = true
	for s in consts["SCHEDULED_SOUNDS"]:
		names[String(s)] = true
	var missing: Array[String] = []
	for n: String in names:
		if not _sfx_exists(n):
			missing.append(n)
	var variants: Dictionary = consts["VARIANTS"]
	for n in variants:
		for k in range(2, int(variants[n]) + 1):
			if not _sfx_exists("%s_%d" % [n, k]):
				missing.append("%s_%d" % [n, k])
	t.check(names.size() > 60 and missing.is_empty(),
		"every sound audio.gd names exists (%d sounds) %s" % [names.size(), missing])

	# make_sounds.py levels every file: a new sound without a TRIM means it wasn't rerun.
	var untrimmed: Array[String] = []
	var trim: Dictionary = consts["TRIM"]
	var take_re := RegEx.create_from_string("^(.+)_\\d+$")
	for f in DirAccess.get_files_at(SFX_DIR):
		if f.ends_with(".wav"):
			var base := f.get_basename()
			var take := take_re.search(base)
			var root := take.get_string(1) if take and consts["VARIANTS"].has(StringName(take.get_string(1))) else base
			if not trim.has(StringName(root)):
				untrimmed.append(base)
	t.check(untrimmed.is_empty(), "every sfx file has a generated TRIM level %s" % [untrimmed])

	# Other streams call Audio.play(&"name") directly: those names must exist too.
	var bad: Array[String] = []
	var ext_re := RegEx.create_from_string("Audio\\.play(?:_later)?\\(\\s*&\"(\\w+)\"")
	var music_re := RegEx.create_from_string("Audio\\.play_music\\(\\s*&\"(\\w+)\"")
	for path in _scripts_in(["res://scenes", "res://scripts"]):
		var text := _code(path)
		for m in ext_re.search_all(text):
			if not _sfx_exists(m.get_string(1)):
				bad.append("%s: %s" % [path.get_file(), m.get_string(1)])
		for m in music_re.search_all(text):
			if not ResourceLoader.exists(MUSIC_DIR + m.get_string(1) + ".wav"):
				bad.append("%s: music %s" % [path.get_file(), m.get_string(1)])
	t.check(bad.is_empty(), "every Audio.play(&\"...\") in the game names a real sound %s" % [bad])


## A script's text without comment lines (docs mention Audio.play(&"name")).
func _code(path: String) -> String:
	var lines := PackedStringArray()
	for line in FileAccess.get_file_as_string(path).split("\n"):
		if not line.strip_edges().begins_with("#"):
			lines.append(line)
	return "\n".join(lines)


func _scripts_in(roots: Array) -> Array[String]:
	var out: Array[String] = []
	var todo: Array = roots.duplicate()
	while not todo.is_empty():
		var dir: String = todo.pop_back()
		for d in DirAccess.get_directories_at(dir):
			todo.append(dir + "/" + d)
		for f in DirAccess.get_files_at(dir):
			if f.ends_with(".gd"):
				out.append(dir + "/" + f)
	return out


func _check_music(t, consts: Dictionary) -> void:
	for track: StringName in consts["MUSIC_TRACKS"]:
		var path := MUSIC_DIR + String(track) + ".wav"
		var stream: AudioStreamWAV = load(path) as AudioStreamWAV if ResourceLoader.exists(path) else null
		t.check(stream != null, "music '%s' exists" % track)
		if stream == null:
			continue
		var frames := roundi(stream.get_length() * stream.mix_rate)
		t.check(stream.loop_mode == AudioStreamWAV.LOOP_FORWARD and stream.loop_begin == 0
			and stream.loop_end == frames, "music '%s' imports as a whole-file loop" % track)
		t.check(stream.get_length() >= 15.0 and stream.get_length() <= 42.0,
			"music '%s' is a 15-42 s loop (%.1f s)" % [track, stream.get_length()])
		var pcm := _pcm(path)
		var n := pcm.size() >> 1
		if n < 2048:
			t.check(false, "music '%s' has PCM data" % track)
			continue
		var peak := 0
		for i in range(0, n, 3):
			peak = maxi(peak, absi(pcm.decode_s16(i * 2)))
		var near := 0
		for i in range(1, 256):
			near = maxi(near, absi(pcm.decode_s16(i * 2) - pcm.decode_s16(i * 2 - 2)))
			near = maxi(near, absi(pcm.decode_s16((n - i) * 2) - pcm.decode_s16((n - i - 1) * 2)))
		var seam := absi(pcm.decode_s16(0) - pcm.decode_s16((n - 1) * 2))
		t.check(peak <= 29500, "music '%s' peaks below 0.9 (%.2f)" % [track, peak / 32768.0])
		t.check(seam <= maxi(near, 300), "music '%s' loops without a click (jump %d, local steps up to %d)" % [track, seam, near])


## The raw 16-bit samples of a source WAV (the import compresses them).
func _pcm(path: String) -> PackedByteArray:
	var raw := FileAccess.get_file_as_bytes(path)
	var pos := 12
	while pos + 8 <= raw.size():
		var id := raw.slice(pos, pos + 4).get_string_from_ascii()
		var size := raw.decode_u32(pos + 4)
		if id == "data":
			return raw.slice(pos + 8, pos + 8 + size)
		pos += 8 + size + (size & 1)
	return PackedByteArray()


func _check_volume_api(t, audio: Node) -> void:
	var test_path := "user://test_audio_settings.cfg"
	var real_path: String = audio.settings_path
	var before: Dictionary = audio._volumes.duplicate()
	audio.settings_path = test_path
	if FileAccess.file_exists(test_path):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(test_path))

	audio.set_volume(&"music", 0.5)
	audio.set_volume(&"SFX", 0.25)  # bus names work too
	audio.set_volume(&"master", 3.0)  # clamped
	t.check(is_equal_approx(audio.get_volume(&"music"), 0.5) and is_equal_approx(audio.get_volume(&"sfx"), 0.25)
		and is_equal_approx(audio.get_volume(&"Master"), 1.0), "set_volume / get_volume (clamped, bus names ok)")
	var bus := AudioServer.get_bus_index(&"Music")
	t.check(bus >= 0 and AudioServer.get_bus_index(&"SFX") >= 0
		and absf(AudioServer.get_bus_volume_db(bus) - linear_to_db(0.5)) < 0.01, "the music volume drives the Music bus")
	var cfg := ConfigFile.new()
	t.check(cfg.load(test_path) == OK and is_equal_approx(float(cfg.get_value("audio", "music_volume", -1.0)), 0.5)
		and is_equal_approx(float(cfg.get_value("audio", "sfx_volume", -1.0)), 0.25)
		and cfg.has_section_key("audio", "muted"), "volumes + mute are saved in the settings file")
	cfg.set_value("audio", "music_volume", 0.3)
	cfg.save(test_path)
	audio._load_settings()
	t.check(is_equal_approx(audio.get_volume(&"music"), 0.3), "volumes load back from the settings file")

	DirAccess.remove_absolute(ProjectSettings.globalize_path(test_path))
	audio.settings_path = real_path
	audio._volumes = before
	for k in before:
		audio._apply_volume(k)


func _check_hooks(t, audio: Node) -> void:
	var events: Node = t.root.get_node("Events")
	var unhooked: Array[String] = []
	for sig: String in V06_SIGNALS:
		var hooked := false
		for c in events.get_signal_connection_list(sig):
			if (c.callable as Callable).get_object() == audio:
				hooked = true
		if not hooked:
			unhooked.append(sig)
	t.check(unhooked.is_empty(), "Audio reacts to every v0.6 signal %s" % [unhooked])


func _check_logic(t, audio: Node, consts: Dictionary) -> void:
	audio.play(&"hit")  # headless: a safe no-op
	t.check(audio._powerup_sound(&"rage_shroom") == &"pu_rage" and audio._powerup_sound(&"spore_bomb") == &"pu_bomb"
		and audio._powerup_sound(&"speedy_spores") == &"pu_speed" and audio._powerup_sound(&"heal_cap") == &"pu_heal"
		and audio._powerup_sound(&"mystery_box") == &"powerup", "power-up ids map to their pickup sounds")
	t.check(audio._tier_name(&"gold") == &"gold" and audio._tier_name(3) == &"platinum"
		and audio._tier_name("Bronze") == &"bronze", "medal tiers are understood (names or 0-3)")
	t.check(_sfx_exists(String(audio._medal_sound(&"no_such_medal"))), "unknown medals still get a jingle")
	var callouts: Dictionary = consts["CALLOUT_SOUNDS"]
	t.check(callouts.size() == 5 and callouts.has(&"troll"), "a sound for every callout style")

	audio._last_played[&"score_pop"] = 100.0
	t.check(not audio._rate_ok(&"score_pop", 100.03) and audio._rate_ok(&"score_pop", 100.2),
		"score pops are rate-limited")
	audio._last_played.erase(&"score_pop")

	var track: StringName = audio.get_current_track()
	audio._on_boss_spawned(null)
	t.check(audio.get_current_track() == &"boss" and audio._phase_track() == &"boss", "boss_spawned switches to the boss theme")
	audio._on_boss_defeated()
	t.check(not audio._boss_active and audio._phase_track() != &"boss", "boss_defeated goes back to the phase music")
	audio._current_track = track
