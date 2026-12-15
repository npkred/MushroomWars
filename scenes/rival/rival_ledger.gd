class_name RivalLedger
extends GameMenu
## v0.10 [RIVAL]: the neighbor's ledger, the place to look up what he bought with his own
## coins (opened from his notice board, rival_notice.gd; Main/Rival owns both). Shows his
## purse, what last night paid him (pocket money, his farm, stolen flowers, damage), every
## upgrade with its level and effect, the tricks he knows, and what he saves for next.
## A GameMenu: pauses the game, Esc / B / X closes, focus goes to the close button.

const INCOME_ROWS := [
	[&"pocket", "Pocket money"], [&"farm", "His farm"], [&"stolen", "Stolen flowers"], [&"damage", "Damage dealt"],
]
const BLUE := Color(0.55, 0.75, 1.0)

var purse_label: Label
var next_label: Label
var income_labels: Dictionary = {}
## upgrade id -> {"level": Label, "text": Label, "pips": Control}
var upgrade_rows: Dictionary = {}
var _hint_label: Label


func _init() -> void:
	title_text = "THE NEIGHBOR'S LEDGER"
	title_color = BLUE
	accent = Color(0.4, 0.6, 1.0)
	panel_rect = Rect2(300, 110, 1320, 860)
	layer = 5


func open() -> void:
	open_menu()


func _build_content(b: VBoxContainer) -> void:
	wallet.visible = false  # your coins are not the subject here
	var cols := HBoxContainer.new()
	cols.add_theme_constant_override("separation", 22)
	cols.size_flags_vertical = Control.SIZE_EXPAND_FILL
	b.add_child(cols)

	# Left: his purse and last night's income.
	var left := PanelContainer.new()
	left.add_theme_stylebox_override("panel", UiKit.sub_panel())
	left.custom_minimum_size = Vector2(430, 0)
	cols.add_child(left)
	var lv := VBoxContainer.new()
	lv.add_theme_constant_override("separation", 8)
	left.add_child(lv)
	lv.add_child(MetaStyle.label("HIS PURSE", 30, UiKit.GOLD, true))
	var purse_row := HBoxContainer.new()
	purse_row.add_theme_constant_override("separation", 10)
	lv.add_child(purse_row)
	var coin := TextureRect.new()
	coin.texture = UiKit.COIN
	coin.custom_minimum_size = Vector2(54, 54)
	coin.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	coin.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	coin.modulate = Color(0.75, 0.85, 1.2)
	purse_row.add_child(coin)
	purse_label = MetaStyle.label("0", 50, UiKit.CREAM, true)
	purse_row.add_child(purse_label)
	next_label = MetaStyle.label("", 22, Color(1, 0.94, 0.84, 0.9))
	next_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	lv.add_child(next_label)
	lv.add_child(_gap(8))
	lv.add_child(MetaStyle.label("LAST NIGHT HE EARNED", 24, BLUE, true))
	for row: Array in INCOME_ROWS:
		var hb := HBoxContainer.new()
		var name_label := MetaStyle.label(row[1], 24)
		name_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		hb.add_child(name_label)
		var value := MetaStyle.label("0", 26, UiKit.CREAM, true)
		hb.add_child(value)
		income_labels[row[0]] = value
		lv.add_child(hb)
	lv.add_child(_gap(8))
	_hint_label = MetaStyle.label("", 20, Color(1, 0.94, 0.84, 0.75))
	_hint_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_hint_label.size_flags_vertical = Control.SIZE_EXPAND_FILL
	lv.add_child(_hint_label)

	# Right: what he owns.
	var right := PanelContainer.new()
	right.add_theme_stylebox_override("panel", UiKit.sub_panel())
	right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	cols.add_child(right)
	var rv := VBoxContainer.new()
	rv.add_theme_constant_override("separation", 10)
	right.add_child(rv)
	rv.add_child(MetaStyle.label("WHAT HE BOUGHT", 30, UiKit.GOLD, true))
	for id: StringName in GameConfig.RIVAL_UPGRADE_ORDER:
		var row := PanelContainer.new()
		row.add_theme_stylebox_override("panel", UiKit.sub_panel(Color(0.16, 0.14, 0.2, 0.95), 14))
		rv.add_child(row)
		var hb := HBoxContainer.new()
		hb.add_theme_constant_override("separation", 14)
		row.add_child(hb)
		var texts := VBoxContainer.new()
		texts.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		texts.add_theme_constant_override("separation", 0)
		hb.add_child(texts)
		var title := MetaStyle.label(String(GameConfig.RIVAL_UPGRADES[id].name), 28, UiKit.CREAM, true)
		texts.add_child(title)
		var text := MetaStyle.label("", 21, Color(1, 0.94, 0.84, 0.85))
		text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		texts.add_child(text)
		var pips := UiKit.pips_control(11.0)
		pips.custom_minimum_size = Vector2(150, 40)
		pips.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		hb.add_child(pips)
		var level := MetaStyle.label("", 24, BLUE, true)
		level.custom_minimum_size = Vector2(96, 0)
		level.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		level.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		hb.add_child(level)
		upgrade_rows[id] = {"level": level, "text": text, "pips": pips}

	var footer := HBoxContainer.new()
	b.add_child(footer)
	var note := GameMenu.hint_label("He shops at dawn with the coins he made at night.")
	note.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	footer.add_child(note)
	footer.add_child(GameMenu.prompt_bar([[&"ui_cancel", "close"]]))


func _gap(height: float) -> Control:
	var c := Control.new()
	c.custom_minimum_size = Vector2(0, height)
	return c


func _refresh() -> void:
	purse_label.text = MetaStyle.thousands(GameState.get_rival_coins())
	var income := GameState.get_rival_last_income()
	for source: StringName in income_labels:
		(income_labels[source] as Label).text = "+%d" % roundi(float(income.get(String(source), 0.0)))
	for id: StringName in upgrade_rows:
		var row: Dictionary = upgrade_rows[id]
		var level := GameState.get_rival_level(id)
		var top := GameState.get_rival_upgrade_max(id)
		(row.level as Label).text = tr("Lv %d/%d") % [level, top]
		(row.text as Label).text = get_upgrade_summary(id)
		var pips: Control = row.pips
		pips.set_meta(&"level", level)
		pips.set_meta(&"max", maxi(1, top))
		pips.queue_redraw()
	next_label.text = get_next_text()
	_hint_label.text = tr("Knock him out at night and he drops %d%% of his purse. Loot his chest and he loses %d%% more.") % [
		roundi(GameConfig.RIVAL_KO_LOSS * 100.0), roundi(GameConfig.RIVAL_CHEST_LOSS * 100.0)]


## One line about what he owns of `id` (also used by tests).
func get_upgrade_summary(id: StringName) -> String:
	var level := GameState.get_rival_level(id)
	var def: Dictionary = GameConfig.RIVAL_UPGRADES[id]
	if id == &"trick":
		var names: Array[String] = []
		for trick in GameState.get_rival_tricks():
			names.append("%s: %s" % [tr(String(GameConfig.RIVAL_TRICK_NAMES[trick])), tr(String(GameConfig.RIVAL_TRICK_TEXTS[trick]))])
		return "\n".join(names) if not names.is_empty() else tr("No tricks yet.")
	if level <= 0:
		return tr("Not bought yet (%s each).") % tr(String(def.text))
	match id:
		&"toughness":
			return tr("+%d%% health") % roundi((GameState.get_rival_hp_mult() - 1.0) * 100.0)
		&"strength":
			return tr("+%d%% damage") % roundi((GameState.get_rival_damage_mult() - 1.0) * 100.0)
		&"speed":
			return tr("+%d%% speed") % roundi((GameState.get_neighbor_speed() / GameConfig.NEIGHBOR_SPEED - 1.0) * 100.0)
		&"minions":
			return tr("%d thug(s) join him every night.") % GameState.get_rival_thugs()
	return tr(String(def.text))


## What he saves for (the cheapest thing he can still buy, in his shopping order).
func get_next_text() -> String:
	var order := GameConfig.RIVAL_UPGRADE_ORDER
	var start := order.find(StringName(String(GameState.get_extra(&"rival").get("last", "")))) + 1
	for i in order.size():
		var id := order[(start + i) % order.size()]
		var cost := GameState.get_rival_upgrade_cost(id)
		if cost >= 0:
			return tr("Next on his list: %s (%d coins).") % [
				tr(GameState.get_rival_upgrade_name(id, GameState.get_rival_level(id) + 1)), cost]
	return tr("He owns everything on his list.")
