extends RefCounted
## v0.9 languages (Loc): English is the key, JSON files hold the translations, the
## language is global (settings.cfg) and scripted runs stay English.

const TEST_JSON := "user://loc_test.json"
const TEST_CFG := "user://loc_test.cfg"


func run(t) -> void:
	var loc: Node = t.root.get_node("Loc")
	var events: Node = t.root.get_node("Events")

	t.check(loc.language == "en" and TranslationServer.get_locale().begins_with("en"), "scripted runs play in English")
	t.check(loc.available.size() >= 1 and loc.available[0] == "en", "English is always offered, first")
	t.check(loc.display_name("de") == "Deutsch" and loc.display_name("pt_BR").begins_with("Portugu"),
		"languages show their own names")

	# --- Picking the system language -------------------------------------------------------
	var keep: Array[String] = loc.available.duplicate()
	loc.available = ["en", "de", "pt_BR"] as Array[String]
	t.check(loc.best_match("de_AT") == "de", "de_AT -> Deutsch")
	t.check(loc.best_match("pt_PT") == "pt_BR", "pt_PT -> the Portuguese we have")
	t.check(loc.best_match("ja_JP") == "en", "an unknown language -> English")
	loc.available = keep

	# --- JSON -> Translation ---------------------------------------------------------------
	var f := FileAccess.open(TEST_JSON, FileAccess.WRITE)
	f.store_string(JSON.stringify({"_language": "Test", "strings": {"Day %d": "Tag %d", "SELL ALL": "ALLES VERKAUFEN", "Empty": ""}}))
	f.close()
	var tr_obj: Translation = loc.load_translation("de", TEST_JSON)
	t.check(tr_obj != null and tr_obj.get_message("Day %d") == "Tag %d", "a language file becomes a Translation")
	t.check(tr_obj != null and tr_obj.get_message("Empty") == "", "an empty entry stays English")
	t.check(loc.load_translation("xx", "user://nope.json") == null, "a missing file is no crash")

	# --- Switching live ----------------------------------------------------------------------
	if tr_obj:
		TranslationServer.add_translation(tr_obj)
		TranslationServer.set_locale("de")
		var label := Label.new()
		t.root.add_child(label)
		t.check(label.tr("SELL ALL") == "ALLES VERKAUFEN" and (label.tr("Day %d") % 3) == "Tag 3",
			"tr() follows the language: templates keep their placeholders")
		t.check(String(TranslationServer.translate("Not in the file")) == "Not in the file", "missing text stays English")
		label.queue_free()
		TranslationServer.remove_translation(tr_obj)
	var seen: Array = []
	var on_changed := func(code: String) -> void: seen.append(code)
	events.language_changed.connect(on_changed)
	loc.set_language("en", false)
	events.language_changed.disconnect(on_changed)
	t.check(seen == ["en"] and TranslationServer.get_locale().begins_with("en"), "set_language switches back + says so")

	# --- Setting -----------------------------------------------------------------------------
	var cfg := ConfigFile.new()
	cfg.set_value("audio", "music", 0.5)
	cfg.save(TEST_CFG)
	t.check(loc.write_setting(TEST_CFG, "fr") and loc.read_setting(TEST_CFG) == "fr", "the language is saved in settings.cfg")
	cfg = ConfigFile.new()
	cfg.load(TEST_CFG)
	t.check(cfg.get_value("audio", "music", 0.0) == 0.5, "other settings stay")

	# --- Shipped languages ---------------------------------------------------------------------
	for code: String in loc.available:
		if code == "en":
			continue
		var shipped: Translation = loc.load_translation(code)
		t.check(shipped != null and shipped.get_message_count() > 1000, "%s.json loads (%d strings)" % [code, shipped.get_message_count() if shipped else 0])

	for path in [TEST_JSON, TEST_CFG]:
		DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
