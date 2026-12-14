extends Node
## Languages (autoload name: Loc). v0.9.
##
## The game translates by ENGLISH SOURCE TEXT: the English string is the key.
## Godot's Controls translate their `text` by themselves (auto-translate), code that
## builds a string with `%` wraps the English template in tr() first
## (`tr("Day %d") % day`), and text drawn by hand (draw_string, callouts) calls tr()
## where it draws. The translations are JSON files, one per language:
## `assets/i18n/<code>.json` = {"_language": "Deutsch", "strings": {english: text}},
## kept up to date with `python3 tools/i18n.py` (extract / missing / merge / check).
## A missing string simply shows in English.
##
## The chosen language is global (settings.cfg [general] language). The first start
## picks the system language when the game has it. Scripted (-s) runs stay English
## unless the environment variable GAME_LANG names a language (screenshot checks).

const DIR := "res://assets/i18n/"
const SECTION := "general"
const KEY := "language"
## Code -> its own name, in menu order. A language is offered when its JSON exists.
const KNOWN := {
	"en": "English",
	"es": "Español",
	"pt_BR": "Português (Brasil)",
	"fr": "Français",
	"de": "Deutsch",
	"it": "Italiano",
}

## Text the game builds at runtime (enum names, rarity tags), listed here so
## `tools/i18n.py extract` finds it. Not used in code.
const EXTRA_STRINGS := [
	"Empty", "Seeded", "Sprout", "Growing", "Budding", "Blooming",
	"COMMON", "RARE", "EPIC", "LEGENDARY",
	"farmhand", "woodcutter", "guard", "minion", "helper",  # i18n-text
	"pick", "build", "close", "tabs", "back", "upgrade", "buy",  # i18n-text (PromptBar captions)
]

## The language in use ("en", "de"...).
var language: String = "en"
## Codes offered in the settings (English first).
var available: Array[String] = []

var _loaded: Dictionary = {}  # code -> Translation


func _ready() -> void:
	available = find_languages()
	var wanted := "en"
	if not _is_scripted_run():
		wanted = read_setting(GameConfig.SETTINGS_PATH)
		if wanted == "":
			wanted = best_match(OS.get_locale())
	# GAME_LANG=de (environment) forces a language, also in scripted runs: screenshot
	# scripts check the layout of a translation that way.
	var forced := OS.get_environment("GAME_LANG")
	if forced != "":
		wanted = forced
	set_language(wanted, false)


## Codes with a JSON file (+ "en", which needs none), in KNOWN order.
func find_languages() -> Array[String]:
	var out: Array[String] = ["en"]
	for code: String in KNOWN:
		if code != "en" and FileAccess.file_exists(DIR + code + ".json"):
			out.append(code)
	return out


## The offered language closest to a locale like "pt_BR" or "de_AT" ("en" if none).
func best_match(locale: String) -> String:
	if locale in available:
		return locale
	var lang := locale.get_slice("_", 0)
	for code in available:
		if code == lang or code.get_slice("_", 0) == lang:
			return code
	return "en"


func display_name(code: String) -> String:
	return KNOWN.get(code, code)


## Switches the language (and remembers it unless `save` is false). Every Control
## re-translates itself; text built in code updates the next time it is built.
func set_language(code: String, save: bool = true) -> void:
	if not code in available:
		code = "en"
	language = code
	if code != "en" and not _loaded.has(code):
		var t := load_translation(code)
		if t:
			_loaded[code] = t
			TranslationServer.add_translation(t)
	TranslationServer.set_locale(code)
	if save and not _is_scripted_run():
		write_setting(GameConfig.SETTINGS_PATH, code)
	Events.language_changed.emit(code)


## Builds a Translation from assets/i18n/<code>.json (or `path`; null if missing/broken).
static func load_translation(code: String, path: String = "") -> Translation:
	if path == "":
		path = DIR + code + ".json"
	if not FileAccess.file_exists(path):
		return null
	var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	if not data is Dictionary or not (data as Dictionary).get("strings") is Dictionary:
		push_warning("Loc: broken language file %s" % path)
		return null
	var t := Translation.new()
	t.locale = code
	var strings: Dictionary = data["strings"]
	for english: String in strings:
		var text := str(strings[english])
		if text != "":
			t.add_message(english, text)
	return t


static func read_setting(path: String) -> String:
	var cfg := ConfigFile.new()
	if cfg.load(path) != OK:
		return ""
	return str(cfg.get_value(SECTION, KEY, ""))


## Writes [general] language, keeping the file's other sections.
static func write_setting(path: String, code: String) -> bool:
	var cfg := ConfigFile.new()
	cfg.load(path)
	cfg.set_value(SECTION, KEY, code)
	return cfg.save(path) == OK


static func _is_scripted_run() -> bool:
	var loop := Engine.get_main_loop()
	return loop != null and loop.get_script() != null
