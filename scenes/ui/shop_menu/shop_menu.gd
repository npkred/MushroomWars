extends GameMenu
## The Mushroom Shop (v0.7): five icon tabs (GUNS, MELEE, HERO, FARM, TOWN) of
## big illustrated ItemCards with stat bars, lock badges ("TOWN HALL LV 3"),
## owned/equipped states and a juicy buy (coins fly from your wallet, stamp,
## sparkles, card bounce). A sell-flowers box, the shopkeeper with a speech
## bubble, keyboard (Q/E tabs, arrows, Enter) + mouse + Esc.
## v0.9 PAD: LB / RB tabs, D-pad / stick pick, A buy, Y sell all flowers, B close; the
## footer shows the buttons of the device in use.
## Opens on Events.open_shop_requested. Pauses the game while open.
## Cards come from WeaponCatalog / UpgradeCatalog, so new entries show up by
## themselves (unknown upgrades get a generic icon and "Lv N" texts).

const TABS: Array[Dictionary] = [
	{"id": &"guns", "label": "GUNS"},
	{"id": &"melee", "label": "MELEE"},
	{"id": &"hero", "label": "HERO"},
	{"id": &"farm", "label": "FARM"},
	{"id": &"town", "label": "TOWN"},
]
const CARD_SIZE := Vector2(262, 566)
const SHOPKEEPER_SHEET := preload("res://assets/sprites/characters/hd/shopkeeper.png")
const TOWN_HALL_ART := preload("res://assets/sprites/buildings/hd/house_red.png")
## Small type pill per weapon id.
const WEAPON_TAGS := {
	&"fists": "MELEE", &"sword": "MELEE", &"bow": "RANGED", &"pistol": "SIDEARM", &"shotgun": "SHOTGUN",
	&"smg": "SMG", &"rifle": "RIFLE", &"rocket": "LAUNCHER", &"minigun": "HEAVY",
}
const UPGRADE_ART := {
	&"house_walls": preload("res://assets/sprites/ui/hd/up_walls.png"),
	&"house_thorns": preload("res://assets/sprites/ui/hd/up_thorns.png"),
	&"farm_fertilizer": preload("res://assets/sprites/ui/hd/up_fertilizer.png"),
	&"farm_bigger_harvest": preload("res://assets/sprites/ui/hd/up_harvest.png"),
	&"farm_flower_quality": preload("res://assets/sprites/ui/hd/up_quality.png"),
	&"farm_more_fields": preload("res://assets/sprites/ui/hd/up_fields.png"),
	&"farm_watering_can": preload("res://assets/sprites/ui/hd/up_watering.png"),
	&"player_strength": preload("res://assets/sprites/ui/hd/up_muscles.png"),
	&"player_boots": preload("res://assets/sprites/ui/hd/up_boots.png"),
}
## Short stat name + how to show an upgrade's total value ("%s" gets the number).
const UPGRADE_FORMAT := {
	&"house_walls": ["HP", "+%d HP", 1.0],
	&"house_thorns": ["THORNS", "%d dmg", 1.0],
	&"farm_fertilizer": ["GROWTH", "+%d%%", 100.0],
	&"farm_bigger_harvest": ["BONUS", "+%d%%", 100.0],
	&"farm_flower_quality": ["PRICE", "+%d coin", 1.0],
	&"farm_more_fields": ["FIELDS", "+%d", 1.0],
	&"farm_watering_can": ["SPLASH", "%d px", 1.0],
	&"player_strength": ["DAMAGE", "+%d", 1.0],
	&"player_boots": ["SPEED", "+%d", 1.0],
}
const GREETINGS := [
	"Welcome, welcome! Everything's for sale!",
	"Back for more firepower, eh?",
	"Coins in, carnage out. That's the deal.",
	"Fresh guns! Barely used! Mostly!",
	"The blue guy shops elsewhere. Losers.",
]
const BUY_LINES := [
	"SOLD! No refunds!",
	"Pleasure doing business!",
	"Point it at the blue guy. Not at me.",
	"Ka-ching! Come again!",
	"Excellent choice, my spore-y friend.",
]

var tab: StringName = &"guns"
var tabs: Dictionary = {}
var cards: Array[ItemCard] = []
var speech: Label
var sell_button: BouncyButton
var sell_label: Label

var _cards_box: HBoxContainer
var _cards_area: Control
var _shopkeeper: TextureRect
var _sell_box: PanelContainer
var _talk_t: float = 0.0
var _greet_index: int = -1
var _frames: Array[AtlasTexture] = []


func _init() -> void:
	title_text = "MUSHROOM SHOP"
	title_color = Color(1, 0.42, 0.38)
	accent = Color(1, 0.6, 0.3)


func _ready() -> void:
	super()
	Events.open_shop_requested.connect(open)
	Events.village_level_changed.connect(func(_l: int, _u: bool) -> void: _refresh())


func open() -> void:
	var was_open := visible
	open_menu()
	if not was_open:
		_greet_index = (_greet_index + 1 + randi() % (GREETINGS.size() - 1)) % GREETINGS.size()
		say(GREETINGS[_greet_index])
		_animate_cards_in()


## The shopkeeper says something (speech bubble pops).
func say(s: String) -> void:
	if speech == null:
		return
	speech.text = s
	_talk_t = 0.9
	var bubble := speech.get_parent() as Control
	bubble.pivot_offset = Vector2(0, bubble.size.y / 2.0)
	bubble.scale = Vector2(0.9, 0.9)
	var tw := bubble.create_tween()
	tw.tween_property(bubble, "scale", Vector2.ONE, 0.25).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


func select_tab(id: StringName, animate: bool = true) -> void:
	if not tabs.has(id):
		return
	var changed := id != tab
	tab = id
	for key in tabs:
		(tabs[key] as MenuTab).selected = key == tab
	if changed:
		(tabs[tab] as MenuTab).pop()
		UiKit.cue(&"ui_tab")
	_rebuild_cards()
	if animate:
		_animate_cards_in()
	if visible and not cards.is_empty():
		_focus_first.call_deferred()


## Deferred: the cards may have been swapped again (fast tab clicks) meanwhile.
func _focus_first() -> void:
	if visible and not cards.is_empty() and cards[0].is_inside_tree():
		cards[0].grab_focus()


func get_card(id: StringName) -> ItemCard:
	for card in cards:
		if card.spec.get("id") == id:
			return card
	return null


# --- Building the UI ---------------------------------------------------------------------

func _build_content(b: VBoxContainer) -> void:
	# Tabs + sell box.
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	b.add_child(row)
	for t in TABS:
		var mt := MenuTab.new()
		mt.name = "Tab_" + String(t.id)
		mt.label = t.label
		mt.icon_tex = UiKit.TAB_ICONS.get(t.id)
		mt.accent = UiKit.accent(t.id)
		mt.pressed.connect(select_tab.bind(t.id))
		row.add_child(mt)
		tabs[t.id] = mt
	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(spacer)
	row.add_child(_build_sell_box())

	# Cards on a lighter stage.
	var stage := PanelContainer.new()
	stage.name = "Stage"
	stage.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var sb := UiKit.sub_panel(Color(0.19, 0.14, 0.11, 0.97), 22)
	sb.content_margin_top = 26
	sb.content_margin_bottom = 16
	stage.add_theme_stylebox_override("panel", sb)
	b.add_child(stage)
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	stage.add_child(scroll)
	keep_focus_visible(scroll, 24.0)
	var center := CenterContainer.new()
	center.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	center.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.add_child(center)
	_cards_area = center
	_cards_box = HBoxContainer.new()
	_cards_box.name = "Cards"
	_cards_box.add_theme_constant_override("separation", 20)
	center.add_child(_cards_box)

	# Footer: shopkeeper + speech bubble + key hints.
	var foot := HBoxContainer.new()
	foot.add_theme_constant_override("separation", 12)
	b.add_child(foot)
	for i in 2:
		var at := AtlasTexture.new()
		at.atlas = SHOPKEEPER_SHEET
		at.region = Rect2(160 * i, 0, 160, 144)
		_frames.append(at)
	_shopkeeper = TextureRect.new()
	_shopkeeper.texture = _frames[0]
	_shopkeeper.custom_minimum_size = Vector2(130, 112)
	_shopkeeper.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_shopkeeper.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_shopkeeper.flip_h = true
	foot.add_child(_shopkeeper)
	var bubble := PanelContainer.new()
	bubble.name = "Bubble"
	var bsb := UiKit.box(Color(1, 0.97, 0.9), 22, UiKit.INK, 4)
	bsb.content_margin_left = 22
	bsb.content_margin_right = 22
	bsb.content_margin_top = 8
	bsb.content_margin_bottom = 10
	bubble.add_theme_stylebox_override("panel", bsb)
	bubble.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	bubble.custom_minimum_size = Vector2(620, 0)
	foot.add_child(bubble)
	speech = MetaStyle.label("Welcome!", 26, Color(0.18, 0.1, 0.06), false, 0)
	speech.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0))
	speech.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	bubble.add_child(speech)
	bubble.draw.connect(func() -> void:
		var cy := bubble.size.y / 2.0
		bubble.draw_colored_polygon(PackedVector2Array([Vector2(2, cy - 13), Vector2(-24, cy + 4), Vector2(2, cy + 9)]), UiKit.INK)
		bubble.draw_colored_polygon(PackedVector2Array([Vector2(6, cy - 8), Vector2(-15, cy + 3), Vector2(6, cy + 4)]), Color(1, 0.97, 0.9)))
	var fill := Control.new()
	fill.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	foot.add_child(fill)
	var hints := GameMenu.prompt_bar([[[&"ui_tab_prev", &"ui_tab_next"], "tabs"], [&"ui_nav", "pick"],
		[&"ui_accept", "buy / equip"], [&"ui_select", "sell flowers", &"pad"], [&"ui_cancel", "close"]])
	hints.name = "Prompts"
	foot.add_child(hints)


func _build_sell_box() -> Control:
	_sell_box = PanelContainer.new()
	_sell_box.name = "SellBox"
	var sb := UiKit.sub_panel(Color(0.26, 0.17, 0.2, 0.95), 20)
	sb.content_margin_top = 6
	sb.content_margin_bottom = 6
	_sell_box.add_theme_stylebox_override("panel", sb)
	_sell_box.size_flags_vertical = Control.SIZE_SHRINK_END
	var hb := HBoxContainer.new()
	hb.add_theme_constant_override("separation", 12)
	_sell_box.add_child(hb)
	var icon := TextureRect.new()
	icon.texture = UiKit.FLOWER
	icon.custom_minimum_size = Vector2(52, 52)
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	hb.add_child(icon)
	sell_label = MetaStyle.label("0 flowers", 26, UiKit.CREAM, true, 6)
	sell_label.name = "SellLabel"
	sell_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	sell_label.custom_minimum_size = Vector2(250, 0)
	hb.add_child(sell_label)
	sell_button = MetaStyle.make_button("SELL ALL", MetaStyle.GREEN, 28, Vector2(210, 62))
	sell_button.name = "SellButton"
	sell_button.pressed.connect(_on_sell_pressed)
	hb.add_child(sell_button)
	return _sell_box


func _focus_default() -> void:
	if not cards.is_empty():
		_focus_first()
	else:
		super()


# --- Refresh -------------------------------------------------------------------------------

func _refresh() -> void:
	if _cards_box == null:
		return
	var price := GameState.get_flower_price()
	sell_label.text = tr("%d FLOWERS  x%d") % [GameState.flowers, price]
	sell_button.text = tr("SELL +%d") % (GameState.flowers * price) if GameState.flowers > 0 else "SELL ALL"
	sell_button.disabled = GameState.flowers == 0
	for t in TABS:
		(tabs[t.id] as MenuTab).count = _count_affordable(t.id)
	if cards.is_empty() or _ids_for(tab) != cards.map(func(c: ItemCard) -> StringName: return c.spec.get("id")):
		_rebuild_cards()
		return
	for card in cards:
		card.set_spec(_spec_for(card.spec.get("id")))


func _rebuild_cards() -> void:
	for child in _cards_box.get_children():
		_cards_box.remove_child(child)
		child.queue_free()
	cards.clear()
	for id in _ids_for(tab):
		var card := ItemCard.new()
		card.name = "Card_" + String(id)
		card.custom_minimum_size = CARD_SIZE
		card.set_spec(_spec_for(id))
		card.pressed.connect(_on_card_pressed.bind(card))
		card.hovered.connect(_on_card_hovered)
		_cards_box.add_child(card)
		cards.append(card)


func _animate_cards_in() -> void:
	for i in cards.size():
		var card := cards[i]
		card.modulate.a = 0.0
		var tw := card.create_tween()
		tw.tween_interval(0.04 + i * 0.05)
		tw.tween_callback(func() -> void: card.bounce(0.6))
		tw.tween_property(card, "modulate:a", 1.0, 0.12)


## Item ids on a tab, in shop order. Weapons by id; upgrades by id; &"town_hall".
func _ids_for(tab_id: StringName) -> Array:
	var ids: Array = []
	match tab_id:
		&"guns", &"melee":
			for w in WeaponCatalog.all():
				if (w.kind == WeaponData.Kind.GUN) == (tab_id == &"guns"):
					ids.append(w.id)
		&"hero":
			for u in UpgradeCatalog.get_by_category(UpgradeData.Category.PLAYER):
				ids.append(u.id)
		&"farm":
			for u in UpgradeCatalog.get_by_category(UpgradeData.Category.FARM):
				ids.append(u.id)
		&"town":
			ids.append(&"town_hall")
			for u in UpgradeCatalog.get_by_category(UpgradeData.Category.HOUSE):
				ids.append(u.id)
	return ids


func _count_affordable(tab_id: StringName) -> int:
	var n := 0
	for id in _ids_for(tab_id):
		var s := _spec_for(id)
		if s.state in [&"buy", &"upgrade"] and s.get("ok_coins", false) and s.get("ok_wood", true):
			n += 1
	return n


func _spec_for(id: StringName) -> Dictionary:
	if id == &"town_hall":
		return _town_hall_spec()
	var weapon := WeaponCatalog.get_by_id(id)
	if weapon:
		return _weapon_spec(weapon)
	var upgrade := UpgradeCatalog.get_by_id(id)
	if upgrade:
		return _upgrade_spec(upgrade)
	return {"id": id, "title": String(id), "state": &"busy"}


func _weapon_spec(w: WeaponData) -> Dictionary:
	var gun := w.kind == WeaponData.Kind.GUN
	var tab_key := &"guns" if gun else &"melee"
	var s := {
		"id": w.id, "kind": &"weapon", "title": w.display_name, "desc": w.description,
		"tag": WEAPON_TAGS.get(w.id, String(w.category).to_upper()), "accent": UiKit.accent(tab_key),
		"art": w.held_texture if gun and w.held_texture else w.icon, "art_scale": 1.7 if gun else 1.6,
		"price": Vector2i(w.cost, 0), "ok_coins": GameState.coins >= w.cost,
		"stats": _weapon_stats(w), "traits": _weapon_traits(w),
	}
	var lock := GameState.get_weapon_lock_problem(w.id)
	if GameState.equipped_weapon == w.id:
		s.state = &"equipped"
		s.ribbon = "IN HAND"
		s.ribbon_color = MetaStyle.YELLOW.darkened(0.15)
	elif GameState.owns_weapon(w.id):
		s.state = &"equip"
		s.ribbon = "OWNED"
	elif lock != "":
		s.state = &"locked"
		s.lock = tr("TOWN HALL LV %d") % w.unlock_village_level
		s.lock_hint = tr("Town Hall Lv %d") % w.unlock_village_level
	else:
		s.state = &"buy"
	return s


## DMG / RATE / RANGE / AMMO bars, scaled against the best weapon of the same tab.
func _weapon_stats(w: WeaponData) -> Array:
	var gun := w.kind == WeaponData.Kind.GUN
	var best := {"dmg": 1.0, "rate": 0.1, "range": 1.0, "ammo": 1.0}
	for o in WeaponCatalog.all():
		if (o.kind == WeaponData.Kind.GUN) != gun:
			continue
		best.dmg = maxf(best.dmg, GameState.get_weapon_damage(o) * maxi(1, o.pellets))
		best.rate = maxf(best.rate, 1.0 / GameState.get_attack_cooldown(o))
		best.range = maxf(best.range, o.reach)
		best.ammo = maxf(best.ammo, GameState.get_magazine_size(o))
	var dmg := GameState.get_weapon_damage(w)
	var rate := 1.0 / GameState.get_attack_cooldown(w)
	var stats := [
		{"label": "DMG", "value": dmg * maxi(1, w.pellets) / best.dmg,
			"text": ("%dx%d" % [dmg, w.pellets]) if w.pellets > 1 else str(dmg)},
		{"label": "RATE", "value": sqrt(rate / best.rate), "text": "%.1f/s" % rate},
		{"label": "RANGE" if gun or w.kind == WeaponData.Kind.RANGED else "REACH", "value": w.reach / best.range, "text": str(roundi(w.reach))},
	]
	if gun:
		var mag := GameState.get_magazine_size(w)
		stats.append({"label": "AMMO", "value": sqrt(mag / best.ammo), "text": str(mag)})
	return stats


## Little pills for what makes a weapon special.
func _weapon_traits(w: WeaponData) -> Array:
	var t: Array = []
	if w.kind == WeaponData.Kind.MELEE:
		t.append(["CLOSE UP", Color(0.85, 0.85, 0.95)])
		if w.reach > 50.0:
			t.append(["WIDE SWING", Color(0.95, 0.75, 0.4)])
	elif w.kind == WeaponData.Kind.RANGED:
		t.append(["ARROWS", Color(0.75, 0.9, 0.5)])
	else:
		t.append(["AUTO" if w.automatic else "SEMI-AUTO", Color(1, 0.72, 0.3) if w.automatic else Color(0.8, 0.82, 0.9)])
	if w.pellets > 1:
		t.append(["SPREAD", Color(1, 0.55, 0.4)])
	if w.pierce > 0:
		t.append([tr("PIERCE %d") % (w.pierce + 1), Color(0.5, 0.85, 1)])
	if w.explosion_radius > 0.0:
		t.append(["BOOM", Color(1, 0.45, 0.3)])
	if w.spin_up_sec > 0.0:
		t.append(["SPIN-UP", Color(0.85, 0.6, 1)])
	if w.move_speed_mult < 0.95:
		t.append(["HEAVY", Color(0.7, 0.7, 0.7)])
	return t


func _upgrade_spec(u: UpgradeData) -> Dictionary:
	var level := GameState.get_upgrade_level(u.id)
	var maxed := GameState.is_upgrade_maxed(u.id)
	var cost := GameState.get_upgrade_cost(u.id)
	var fmt: Array = UPGRADE_FORMAT.get(u.id, ["LEVEL", "Lv %d", -1.0])
	var tab_key: StringName = {UpgradeData.Category.HOUSE: &"town", UpgradeData.Category.FARM: &"farm", UpgradeData.Category.PLAYER: &"hero"}.get(u.category, &"town")
	var now_text := _format_upgrade(fmt, u, level)
	var next_text := _format_upgrade(fmt, u, level + 1)
	var s := {
		"id": u.id, "kind": &"upgrade", "title": u.display_name, "desc": u.description, "desc_lines": 4,
		"tag": tr("LEVEL %d/%d") % [level, u.max_level], "accent": UiKit.accent(tab_key),
		"art": u.icon if u.icon else UPGRADE_ART.get(u.id, UiKit.STAR), "art_scale": 1.0,
		"pips": Vector2i(level, u.max_level), "price": Vector2i(cost, 0), "ok_coins": GameState.coins >= cost,
		"stats": [{"label": fmt[0], "value": float(level) / u.max_level,
			"next": -1.0 if maxed else float(level + 1) / u.max_level, "text": now_text if maxed else ""}],
		"compare": [] if maxed else [now_text, next_text],
		"state": &"maxed" if maxed else &"buy",
	}
	if maxed:
		s.ribbon = "MAXED"
		s.ribbon_color = MetaStyle.PURPLE
	return s


func _format_upgrade(fmt: Array, u: UpgradeData, level: int) -> String:
	var mult: float = fmt[2]
	if mult < 0.0:
		return tr("Lv %d") % level
	var v := u.get_value(mini(level, u.max_level)) * mult
	if u.id == &"farm_more_fields":
		v = mini(level, u.max_level)
	return (fmt[1] as String) % roundi(v)


func _town_hall_spec() -> Dictionary:
	var level := GameState.village_level
	var maxed := GameState.is_village_maxed()
	var cost := GameState.get_village_upgrade_cost()
	var hp_now := GameState.get_red_house_max_hp()
	var s := {
		"id": &"town_hall", "kind": &"town_hall", "title": "Town Hall",
		"desc": "Your house runs the village. Each level unlocks new lots, buildings and guns.",
		"tag": tr("VILLAGE LV %d") % level, "accent": UiKit.accent(&"town"), "art": TOWN_HALL_ART, "art_scale": 0.5,
		"pips": Vector2i(level, GameConfig.VILLAGE_MAX_LEVEL), "price": cost,
		"ok_coins": GameState.coins >= cost.x, "ok_wood": GameState.wood >= cost.y,
		"stats": [{"label": "HP", "value": float(level) / GameConfig.VILLAGE_MAX_LEVEL,
			"next": -1.0 if maxed else float(level + 1) / GameConfig.VILLAGE_MAX_LEVEL, "text": str(hp_now)}],
		"compare": [] if maxed else [tr("Lv %d") % level, tr("Lv %d") % (level + 1)],
		"state": &"maxed" if maxed else &"upgrade",
	}
	if maxed:
		s.ribbon = "MAX LEVEL"
		s.ribbon_color = MetaStyle.PURPLE
	return s


# --- Actions --------------------------------------------------------------------------------

func _on_card_pressed(card: ItemCard) -> void:
	var id: StringName = card.spec.get("id")
	match card.spec.get("kind"):
		&"weapon":
			_weapon_action(card, id)
		&"upgrade":
			_upgrade_action(card, id)
		&"town_hall":
			_town_hall_action(card)


func _weapon_action(card: ItemCard, id: StringName) -> void:
	var w := WeaponCatalog.get_by_id(id)
	if GameState.equipped_weapon == id:
		card.bounce(0.4)
		say("Already in your hands. Go get 'em!")
		return
	if GameState.owns_weapon(id):
		GameState.equip_weapon(id)
		card.bounce(0.8)
		card.stamp("EQUIPPED!", MetaStyle.YELLOW)
		UiKit.cue(&"ui_buy")
		say(tr("The %s it is.") % tr(w.display_name))
		_refresh()
		return
	var lock := GameState.get_weapon_lock_problem(id)
	if lock != "":
		_deny(card, lock.to_upper(), Controls.fill_prompt(tr("That one needs a Town Hall Lv %d. Press T to grow your village!") % w.unlock_village_level))
		return
	if GameState.coins < w.cost:
		_deny(card, tr("NEED %d MORE") % (w.cost - GameState.coins), tr("Come back with %d more coins, friend.") % (w.cost - GameState.coins))
		return
	if GameState.buy_weapon(id):
		_celebrate(card, Vector2i(w.cost, 0), "SOLD!")
		Events.show_message.emit(tr("Bought the %s! (1-6 or Q switch weapons)") % tr(w.display_name))
	_refresh()


func _upgrade_action(card: ItemCard, id: StringName) -> void:
	var u := UpgradeCatalog.get_by_id(id)
	if GameState.is_upgrade_maxed(id):
		card.bounce(0.4)
		say("Can't make it any better than that!")
		return
	var cost := GameState.get_upgrade_cost(id)
	if GameState.coins < cost:
		_deny(card, tr("NEED %d MORE") % (cost - GameState.coins), tr("Come back with %d more coins, friend.") % (cost - GameState.coins))
		return
	if GameState.buy_upgrade(id):
		_celebrate(card, Vector2i(cost, 0), tr("LV %d!") % GameState.get_upgrade_level(id))
		Events.show_message.emit(tr("Bought %s!") % tr(u.display_name))
	_refresh()


func _town_hall_action(card: ItemCard) -> void:
	var problem := GameState.get_village_upgrade_problem()
	if problem == "Max level":
		card.bounce(0.4)
		say("Biggest Town Hall in the land!")
		return
	if problem != "":
		var cost := GameState.get_village_upgrade_cost()
		var need := tr("NEED %d MORE") % (cost.x - GameState.coins) if GameState.coins < cost.x else tr("NEED %d WOOD") % (cost.y - GameState.wood)
		_deny(card, need, tr("The Town Hall needs %d coins and %d wood. Chop some trees!") % [cost.x, cost.y])
		return
	var paid := GameState.get_village_upgrade_cost()
	if GameState.upgrade_village():
		_celebrate(card, paid, tr("LV %d!") % GameState.village_level)
		UiKit.cue(&"ui_upgrade")
		fx.confetti(Rect2(panel_rect.position, Vector2(panel_rect.size.x, 200)), 70)
		say(tr("Village level %d! New stuff in the shop!") % GameState.village_level)
		Events.show_message.emit(tr("Town Hall upgraded to Lv %d!") % GameState.village_level)
	_refresh()


func _celebrate(card: ItemCard, paid: Vector2i, stamp_text: String) -> void:
	card.bounce(1.0)
	card.stamp(stamp_text, UiKit.OK)
	UiKit.cue(&"ui_buy")
	var to := card.get_footer_center()
	if paid.x > 0:
		fx.fly(wallet_point(&"coins"), to, clampi(paid.x / 8, 4, 16), UiKit.COIN, _on_coin_landed)
	if paid.y > 0:
		fx.fly(wallet_point(&"wood"), to, clampi(paid.y / 6, 3, 10), UiKit.WOOD)
	fx.burst(card.get_art_center(), Color(1, 0.9, 0.5), 16, 130.0)
	if paid.x > 0:
		fx.float_text(card.get_art_center() + Vector2(0, -40), "-%d" % paid.x, UiKit.GOLD, 40)
	say(BUY_LINES[randi() % BUY_LINES.size()])


func _on_coin_landed(i: int) -> void:
	if i % 3 == 0:
		Audio.play(&"coin_tick", -6.0, 1.0 + i * 0.03)


func _deny(card: ItemCard, short: String, line: String) -> void:
	card.deny()
	UiKit.cue(&"ui_deny")
	fx.float_text(card.get_art_center(), short, UiKit.DENY, 32)
	say(line)


func _on_card_hovered(card: ItemCard) -> void:
	var s := card.spec
	match s.get("state"):
		&"locked":
			say(tr("Locked! %s first.") % String(s.get("lock_hint", s.get("lock", ""))))
		&"maxed":
			say("Maxed out. The best there is!")
		&"equipped":
			say("That's what you're holding right now.")
		&"equip":
			say("Already yours. Click to take it out.")
		_:
			var price: Vector2i = s.get("price", Vector2i.ZERO)
			if not s.get("ok_coins", true):
				say(tr("%s: %d coins. You're %d short.") % [s.title, price.x, price.x - GameState.coins])
			elif not s.get("ok_wood", true):
				say(tr("%s needs %d wood. Chop chop!") % [s.title, price.y])
			else:
				say(tr("%s! Only %d coins. A steal!") % [s.title, price.x])


func _on_sell_pressed() -> void:
	var flowers := GameState.flowers
	var earned := GameState.sell_all_flowers()
	if earned <= 0:
		return
	var from := _sell_box.get_global_rect().get_center()
	fx.fly(from, wallet_point(&"coins"), clampi(flowers, 4, 18), UiKit.COIN, _on_coin_landed)
	fx.float_text(from + Vector2(0, -30), "+%d" % earned, UiKit.GOLD, 40)
	sell_button.scale = Vector2(1.25, 1.25)
	say(tr("Lovely flowers! %d coins for you.") % earned)
	Events.show_message.emit(tr("Sold flowers for %d coins!") % earned)


## Q / E and LB / RB come through _tab_step(); Tab here; Y (pad) sells all flowers.
func _menu_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo \
			and (event as InputEventKey).physical_keycode == KEY_TAB:
		_tab_step(-1 if (event as InputEventKey).shift_pressed else 1)
		get_viewport().set_input_as_handled()
	elif event is InputEventJoypadButton and event.is_action_pressed(&"ui_select"):
		if sell_button and GameState.flowers > 0:
			sell_button.button_down.emit()
			_on_sell_pressed()
		get_viewport().set_input_as_handled()


func _tab_step(step: int) -> bool:
	var i := TABS.map(func(t: Dictionary) -> StringName: return t.id).find(tab)
	select_tab(TABS[(i + step + TABS.size()) % TABS.size()].id)
	return true


func _process(delta: float) -> void:
	super(delta)
	if not visible or _shopkeeper == null:
		return
	_talk_t = maxf(0.0, _talk_t - delta)
	_shopkeeper.texture = _frames[1 if (_talk_t > 0.0 and int(_talk_t * 8.0) % 2 == 0) else 0]
	_shopkeeper.pivot_offset = _shopkeeper.size * Vector2(0.5, 1.0)
	_shopkeeper.scale = Vector2(1.0, 1.0 + 0.04 * sin(_t * 3.0))
