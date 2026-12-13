extends Node
## Sound effects and music (autoload name: Audio).
##
## Sounds are WAVs in assets/audio/sfx/<name>.wav and assets/audio/music/<name>.wav,
## made by tools/make_sounds.py (replace any of them with a recording of the same
## name). Most sounds react to Events signals (hits, goals, day/night...);
## direct actions (swing, plant, water, chop, dodge...) call Audio.play(&"name").
## Every Button anywhere clicks. M (toggle_mute) mutes everything; the choice
## is remembered in user://settings.cfg.

const SFX_DIR := "res://assets/audio/sfx/"
const MUSIC_DIR := "res://assets/audio/music/"
const SETTINGS_PATH := "user://settings.cfg"
const VOICES := 12
const MUSIC_DB := -9.0
const MUSIC_FADE_SEC := 1.6
## The same sound can't restart faster than this (stops ear-splitting stacks).
const MIN_REPEAT_SEC := 0.045
## Per-sound volume trims (dB) so the synthesized set is balanced.
const TRIM := {
	&"coin": -11.0, &"click": -12.0, &"combo": -10.0, &"hit": -3.0, &"swing": -8.0,
	&"water": -9.0, &"plant": -7.0, &"harvest": -8.0, &"chop": -6.0, &"dodge": -6.0,
	&"night": -2.0, &"day": -6.0, &"blood_moon": -1.0, &"goal": -6.0, &"sweep": -5.0,
	&"star": -6.0, &"buy": -6.0, &"build": -5.0, &"house_hit": -6.0, &"door": -7.0,
	&"arrow": -6.0, &"golden": -5.0, &"hurt": -4.0, &"ko": -4.0, &"tree_fall": -4.0,
	&"crit": -2.0, &"respawn": -6.0,
}

var muted: bool = false
## No sound in headless runs (tests, CI): the dummy audio driver never
## finishes playbacks, which shows up as leaks at exit.
var enabled: bool = true

var _streams: Dictionary = {}
var _last_played: Dictionary = {}
var _voices: Array[AudioStreamPlayer] = []
var _next_voice: int = 0
var _music: Array[AudioStreamPlayer] = []
var _music_index: int = 0
var _current_track: StringName = &""
var _last_coins: int = -1


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	enabled = DisplayServer.get_name() != "headless"
	for i in VOICES:
		var p := AudioStreamPlayer.new()
		add_child(p)
		_voices.append(p)
	for i in 2:
		var m := AudioStreamPlayer.new()
		m.volume_db = -80.0
		add_child(m)
		_music.append(m)
	_load_settings()
	get_tree().node_added.connect(_on_node_added)

	Events.day_started.connect(_on_day_started)
	Events.night_started.connect(_on_night_started)
	Events.player_hit_landed.connect(_on_player_hit_landed)
	Events.player_hurt.connect(func(_a: int) -> void: play(&"hurt"))
	Events.player_dodged.connect(func() -> void: play(&"dodge", 0.0, 1.5))
	Events.player_respawned.connect(func() -> void: play(&"respawn"))
	Events.neighbor_knocked_out.connect(func() -> void: play(&"ko"))
	Events.goal_completed.connect(func(_t: String, _r: int) -> void: play(&"goal"))
	Events.goals_swept.connect(func(_b: int) -> void: play(&"sweep"))
	Events.building_built.connect(func(_s: String, _b: StringName) -> void: play(&"build"))
	Events.upgrade_purchased.connect(func(_id: StringName, _l: int) -> void: play(&"buy"))
	Events.weapon_purchased.connect(func(_id: StringName) -> void: play(&"buy"))
	Events.golden_flower_harvested.connect(func(_p: Vector2, _c: int) -> void: play(&"golden"))
	Events.house_destroyed.connect(func(_t: int) -> void: play(&"tree_fall", 0.0, 0.7))
	Events.travel_requested.connect(func(_d: Vector2, _i: Node) -> void: play(&"door"))
	Events.combo_changed.connect(_on_combo_changed)
	Events.coins_changed.connect(_on_coins_changed)
	Events.game_over.connect(func(_r: String) -> void:
		stop_music()
		play(&"night", 0.0, 0.8))


## Release every stream on quit (a playing stream would leak at exit).
func _exit_tree() -> void:
	for p in _voices + _music:
		p.stop()
		p.stream = null
	_streams.clear()


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("toggle_mute"):
		set_muted(not muted)


## Plays a sound effect. pitch_jitter randomizes the pitch a little so
## repeated sounds don't feel robotic.
func play(sound: StringName, volume_db: float = 0.0, pitch: float = 1.0, pitch_jitter: float = 0.06) -> void:
	if not enabled:
		return
	var now := Time.get_ticks_msec() / 1000.0
	if now - float(_last_played.get(sound, -1.0)) < MIN_REPEAT_SEC:
		return
	_last_played[sound] = now
	var stream := _get_stream(SFX_DIR, sound)
	if stream == null:
		return
	var p := _voices[_next_voice]
	_next_voice = (_next_voice + 1) % _voices.size()
	p.stream = stream
	p.volume_db = volume_db + float(TRIM.get(sound, 0.0))
	p.pitch_scale = maxf(0.05, pitch * (1.0 + randf_range(-pitch_jitter, pitch_jitter)))
	p.play()


## Crossfades to a looping music track (same track again only changes pitch).
func play_music(track: StringName, pitch: float = 1.0) -> void:
	if not enabled:
		return
	var current := _music[_music_index]
	if track == _current_track and current.playing:
		current.pitch_scale = pitch
		return
	var stream := _get_stream(MUSIC_DIR, track) as AudioStreamWAV
	if stream == null:
		return
	stream.loop_mode = AudioStreamWAV.LOOP_FORWARD
	stream.loop_begin = 0
	stream.loop_end = roundi(stream.get_length() * stream.mix_rate)
	_current_track = track
	var old := current
	_music_index = 1 - _music_index
	var next := _music[_music_index]
	next.stream = stream
	next.pitch_scale = pitch
	next.volume_db = -40.0
	next.play()
	var tween := create_tween().set_parallel(true)
	tween.tween_property(next, "volume_db", MUSIC_DB, MUSIC_FADE_SEC)
	if old.playing:
		tween.tween_property(old, "volume_db", -60.0, MUSIC_FADE_SEC)
		tween.chain().tween_callback(old.stop)


func stop_music() -> void:
	_current_track = &""
	for m in _music:
		if m.playing:
			var tween := create_tween()
			tween.tween_property(m, "volume_db", -60.0, 0.8)
			tween.tween_callback(m.stop)


func set_muted(on: bool) -> void:
	muted = on
	AudioServer.set_bus_mute(AudioServer.get_bus_index(&"Master"), on)
	var cfg := ConfigFile.new()
	cfg.load(SETTINGS_PATH)
	cfg.set_value("audio", "muted", on)
	cfg.save(SETTINGS_PATH)
	Events.show_message.emit("Sound off (M)" if on else "Sound on (M)")


func _load_settings() -> void:
	var cfg := ConfigFile.new()
	if cfg.load(SETTINGS_PATH) == OK:
		muted = bool(cfg.get_value("audio", "muted", false))
		AudioServer.set_bus_mute(AudioServer.get_bus_index(&"Master"), muted)


func _get_stream(dir: String, sound: StringName) -> AudioStream:
	var key := dir + String(sound)
	if not _streams.has(key):
		var path := key + ".wav"
		_streams[key] = load(path) if ResourceLoader.exists(path) else null
		if _streams[key] == null:
			push_warning("Missing sound: %s" % path)
	return _streams[key]


# --- Reactions ------------------------------------------------------------------

func _on_node_added(node: Node) -> void:
	if node is BaseButton:
		(node as BaseButton).pressed.connect(func() -> void: play(&"click"))


func _on_day_started(_day: int) -> void:
	if not TimeManager.resuming:
		play(&"day")
	play_music(&"day")


func _on_night_started(_day: int) -> void:
	var blood := GameState.is_blood_moon()
	if not TimeManager.resuming:
		play(&"blood_moon" if blood else &"night")
	play_music(&"night", 0.92 if blood else 1.0)


func _on_player_hit_landed(target: Node, _damage: int, crit: bool) -> void:
	if crit:
		play(&"crit")
	elif is_instance_valid(target) and target.is_in_group("blue_house"):
		play(&"house_hit")
	else:
		play(&"hit")


func _on_combo_changed(count: int) -> void:
	if count >= 2:
		play(&"combo", -2.0, 1.0 + minf(count, 20) * 0.04, 0.0)


func _on_coins_changed(amount: int) -> void:
	if _last_coins >= 0 and amount > _last_coins:
		play(&"coin")
	_last_coins = amount
