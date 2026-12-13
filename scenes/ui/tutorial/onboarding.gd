class_name Onboarding
extends RefCounted
## v0.9 [ONB] global tutorial / hint settings, kept in settings.cfg (never in the save):
##   [tutorial] enabled = true   "Tutorial hints" toggle (guided first day + first-time hints)
##              done    = false  the guided tutorial was finished or skipped once
##              step    = ""     the last step reached (a loaded day-1 save resumes there)
##   [hints]    <hint id> = true a first-time hint was shown (once per profile)
## Autoload-free on purpose (the settings panel on the title screen and tests use it).
## Scripted (-s) runs never touch the real file: without `settings_path` they keep the
## values in memory only; a test points `settings_path` at its own user:// folder.

const SECTION_TUTORIAL := "tutorial"
const SECTION_HINTS := "hints"

## "" = GameConfig.SETTINGS_PATH in the real game, memory only in scripted runs.
static var settings_path: String = ""
## Scripted runs without a settings_path: section -> {key: value}.
static var _memory: Dictionary = {}


## True when a test or screenshot script drives the game (`godot -s script`).
static func is_scripted_run() -> bool:
	var loop := Engine.get_main_loop()
	return loop != null and loop.get_script() != null


## The file in use, or "" = memory only (scripted run without an override).
static func path() -> String:
	if settings_path != "":
		return settings_path
	return "" if is_scripted_run() else GameConfig.SETTINGS_PATH


static func get_value(section: String, key: String, default: Variant) -> Variant:
	var p := path()
	if p == "":
		return (_memory.get(section, {}) as Dictionary).get(key, default)
	var cfg := ConfigFile.new()
	if cfg.load(p) != OK:
		return default
	return cfg.get_value(section, key, default)


## Writes one value, keeping the file's other sections (audio, gameplay, controls...).
static func set_value(section: String, key: String, value: Variant) -> void:
	var p := path()
	if p == "":
		if not _memory.has(section):
			_memory[section] = {}
		_memory[section][key] = value
		return
	var cfg := ConfigFile.new()
	cfg.load(p)
	cfg.set_value(section, key, value)
	DirAccess.make_dir_recursive_absolute(p.get_base_dir())
	cfg.save(p)


## Forgets the in-memory values (tests).
static func clear_memory() -> void:
	_memory = {}


# --- Tutorial ------------------------------------------------------------------------

## The "Tutorial hints" setting (guided first day + first-time hints). On by default.
static func is_enabled() -> bool:
	return bool(get_value(SECTION_TUTORIAL, "enabled", true))


static func set_enabled(on: bool) -> void:
	set_value(SECTION_TUTORIAL, "enabled", on)


static func is_tutorial_done() -> bool:
	return bool(get_value(SECTION_TUTORIAL, "done", false))


static func set_tutorial_done(done: bool) -> void:
	set_value(SECTION_TUTORIAL, "done", done)


static func saved_step() -> StringName:
	return StringName(str(get_value(SECTION_TUTORIAL, "step", "")))


static func save_step(step: StringName) -> void:
	set_value(SECTION_TUTORIAL, "step", String(step))


# --- First-time hints ----------------------------------------------------------------

static func hint_seen(id: StringName) -> bool:
	return bool(get_value(SECTION_HINTS, String(id), false))


static func mark_hint_seen(id: StringName) -> void:
	set_value(SECTION_HINTS, String(id), true)


## "Replay tutorial": the guided tutorial and every first-time hint show again.
static func reset_progress() -> void:
	var p := path()
	if p == "":
		_memory.erase(SECTION_HINTS)
	else:
		var cfg := ConfigFile.new()
		if cfg.load(p) == OK and cfg.has_section(SECTION_HINTS):
			cfg.erase_section(SECTION_HINTS)
			cfg.save(p)
	set_tutorial_done(false)
	save_step(&"")
