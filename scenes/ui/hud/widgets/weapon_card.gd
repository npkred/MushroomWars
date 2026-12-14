class_name WeaponCard
extends Control
## Bottom-left weapon card: the weapon in hand (big art + name + damage), the ammo
## count with bullet pips, a reload bar, and the 1-6 hotbar of owned weapons above it.
## Fed by Events (weapon_equipped/purchased, ammo_changed, reload_started/finished).

const CARD_H := 112.0
const SLOT := 62.0
const SLOT_GAP := 8.0
const MAX_PIPS := 30

var weapon: WeaponData
## Last known ammo per weapon id: Vector2i(in_magazine, magazine_size).
var ammo := {}
var reloading: bool = false
var reload_sec: float = 0.0
var reload_left: float = 0.0
var slots: Array[WeaponData] = []

var _t: float = 0.0
var _pop: float = 0.0
var _shot_kick: float = 0.0
var _empty_flash: float = 0.0
var _slot_pop := {}


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	Events.weapon_equipped.connect(_on_weapon_changed)
	Events.weapon_purchased.connect(_on_weapon_changed)
	Events.upgrade_purchased.connect(func(_id: StringName, _l: int) -> void: refresh())
	Events.ammo_changed.connect(_on_ammo_changed)
	Events.reload_started.connect(_on_reload_started)
	Events.reload_finished.connect(_on_reload_finished)
	Events.input_device_changed.connect(func(_p: int, _pad: bool) -> void: queue_redraw())
	Events.controls_changed.connect(queue_redraw)
	refresh()


## Re-read the equipped weapon and the hotbar from GameState.
func refresh() -> void:
	weapon = GameState.get_equipped_weapon()
	slots = get_slot_weapons()
	queue_redraw()


## Weapons on keys 1-6. The player can define them with get_weapon_slots();
## otherwise: owned guns in key order, plus the non-gun weapon you hold.
func get_slot_weapons() -> Array[WeaponData]:
	var out: Array[WeaponData] = []
	var player := get_tree().get_first_node_in_group("player") if is_inside_tree() else null
	var ids: Array = []
	if player and player.has_method("get_weapon_slots"):
		ids = player.get_weapon_slots()
	else:
		# Owned guns in key order (1-6), then the melee/bow weapon in your hand.
		for id in WeaponCatalog.SLOTS:
			if GameState.owns_weapon(id):
				ids.append(id)
		var held := GameState.equipped_weapon
		if held != &"" and not ids.has(held) and ids.size() < 6:
			ids.append(held)
	for id in ids:
		var w: WeaponData = id if id is WeaponData else WeaponCatalog.get_by_id(id)
		if w and out.size() < 6:
			out.append(w)
	return out


func get_ammo(id: StringName) -> Vector2i:
	var w := WeaponCatalog.get_by_id(id)
	var full := GameState.get_magazine_size(w) if w else 0
	return ammo.get(id, Vector2i(full, full))


func is_gun() -> bool:
	return weapon != null and weapon.kind == WeaponData.Kind.GUN


func _on_weapon_changed(_id: StringName) -> void:
	var before := weapon
	refresh()
	if weapon != before:
		_pop = 1.0
		reloading = false
		var i := slots.find(weapon)
		if i >= 0:
			_slot_pop[i] = 1.0


func _on_ammo_changed(id: StringName, in_magazine: int, magazine_size: int, is_reloading: bool) -> void:
	var before: Vector2i = ammo.get(id, Vector2i(magazine_size, magazine_size))
	ammo[id] = Vector2i(in_magazine, magazine_size)
	if weapon and id == weapon.id:
		if in_magazine < before.x:
			_shot_kick = 1.0
		if in_magazine == 0 and not is_reloading:
			_empty_flash = 1.0
		reloading = is_reloading
		if not reloading:
			reload_left = 0.0
	queue_redraw()


func _on_reload_started(id: StringName, seconds: float) -> void:
	if weapon and id == weapon.id:
		reloading = true
		reload_sec = maxf(0.05, seconds)
		reload_left = reload_sec


func _on_reload_finished(id: StringName) -> void:
	if weapon and id == weapon.id:
		reloading = false
		reload_left = 0.0
		_pop = 0.6


func _process(delta: float) -> void:
	_t += delta
	_pop = maxf(0.0, _pop - delta * 3.0)
	_shot_kick = maxf(0.0, _shot_kick - delta * 8.0)
	_empty_flash = maxf(0.0, _empty_flash - delta * 0.6)
	if reloading:
		reload_left = maxf(0.0, reload_left - delta)
	for k in _slot_pop.keys():
		_slot_pop[k] = maxf(0.0, float(_slot_pop[k]) - delta * 3.0)
	queue_redraw()


func _draw() -> void:
	if weapon == null:
		return
	_draw_hotbar()
	var card := Rect2(Vector2(0, size.y - CARD_H), Vector2(size.x, CARD_H))
	var accent := UiKit.accent(&"guns" if is_gun() else &"melee")
	var lift := -6.0 * sin(_pop * PI)
	card.position.y += lift
	# Body.
	draw_style_box(UiKit.box(Color(0, 0, 0, 0.35), 24), Rect2(card.position + Vector2(0, 6), card.size))
	draw_style_box(UiKit.box(Color(0.13, 0.095, 0.075, 0.92), 22, accent.darkened(0.15), 4), card)
	# Art well.
	var well := Rect2(card.position + Vector2(10, 10), Vector2(150, CARD_H - 20))
	draw_style_box(UiKit.box(Color(0.24, 0.18, 0.14), 16), well)
	UiKit.draw_rays(self, well.get_center(), well, _t * 0.3, Color(1, 0.9, 0.6, 0.06), 10)
	var art: Texture2D = weapon.held_texture if (is_gun() and weapon.held_texture) else weapon.icon
	if art:
		var area := well.grow(-8)
		var r := UiKit.fit_rect(art, area, 3.0)
		var kick := Vector2(-10.0 * _shot_kick, 0)
		var sc := 1.0 + 0.25 * sin(_pop * PI)
		draw_set_transform(r.get_center() + kick, -0.05 - 0.15 * _shot_kick, Vector2(sc, sc))
		draw_texture_rect(art, Rect2(-r.size / 2.0, r.size), false)
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	# Name + damage.
	var x := well.end.x + 14.0
	# Guns: keep clear of the big ammo count (sized for a full magazine, so the
	# name doesn't change size while you shoot).
	var name_w := size.x - x - 100.0
	if is_gun():
		var full_w := UiKit.TITLE_FONT.get_string_size(str(get_ammo(weapon.id).y), HORIZONTAL_ALIGNMENT_LEFT, -1, 46).x
		name_w = card.end.x - 16.0 - 56.0 - full_w - 14.0 - x
	var fs := UiKit.fit_size(UiKit.TITLE_FONT, weapon.display_name, 30, name_w, 18)
	UiKit.text(self, UiKit.TITLE_FONT, Vector2(x, card.position.y + 44), weapon.display_name, fs, Color.WHITE, 8)
	var dmg := GameState.get_weapon_damage(weapon)
	var dmg_text := tr("DMG %d") % dmg if weapon.pellets <= 1 else tr("DMG %dx%d") % [dmg, weapon.pellets]
	UiKit.draw_pill(self, Vector2(x + 50, card.position.y + 70), dmg_text, 17, accent, UiKit.INK, Vector2(10, 3))
	# v0.9: the buttons of the device in use (Controls), readable on a Steam Deck (18 px).
	var hint: String
	if Controls.using_pad(1):
		hint = (tr("%s reload   %s swap") % [Controls.prompt(&"reload"), Controls.prompt(&"switch_weapon")]) if is_gun() \
			else tr("%s to swing") % Controls.prompt(&"attack")
	else:
		hint = (tr("%s reload   1-6 / %s swap") % [Controls.prompt(&"reload"), Controls.prompt(&"switch_weapon")]) if is_gun() \
			else tr("%s / click to swing") % Controls.prompt(&"attack")
	UiKit.text(self, UiKit.BODY_FONT, Vector2(x, card.position.y + 100), hint, 18, Color(1, 0.92, 0.8, 0.75), 4)
	if is_gun():
		_draw_ammo(card)
	else:
		UiKit.text(self, UiKit.TITLE_FONT, Vector2(card.end.x - 100, card.position.y + 66), "∞", 54, Color(1, 1, 1, 0.85), 8, HORIZONTAL_ALIGNMENT_CENTER, 88)


func _draw_ammo(card: Rect2) -> void:
	var a := get_ammo(weapon.id)
	var right := card.end.x - 16.0
	var low := a.y > 0 and a.x <= maxi(1, a.y / 4)
	var col := Color.WHITE
	if a.x == 0:
		col = UiKit.DENY
	elif low:
		col = Color(1, 0.75, 0.3)
	var big := str(a.x)
	var sc := 1.0 + 0.18 * _shot_kick
	draw_set_transform(Vector2(right - 62, card.position.y + 52), 0.0, Vector2(sc, sc))
	UiKit.text(self, UiKit.TITLE_FONT, Vector2(-64, 0), big, 46, col, 10, HORIZONTAL_ALIGNMENT_RIGHT, 70)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	UiKit.text(self, UiKit.TITLE_FONT, Vector2(right - 56, card.position.y + 50), "/ %d" % a.y, 22, Color(1, 1, 1, 0.6), 6)
	draw_texture_rect(UiKit.AMMO, Rect2(Vector2(right - 32, card.position.y + 8), Vector2(28, 28)), false)
	# Bullet pips (or a bar for big magazines); the reload bar takes their place.
	var strip := Rect2(Vector2(right - 150, card.position.y + 66), Vector2(150, 14))
	if reloading:
		var p := 1.0 - reload_left / maxf(0.05, reload_sec) if reload_sec > 0.0 else 0.0
		var bar := Rect2(strip.position + Vector2(0, -2), Vector2(strip.size.x, 20))
		UiKit.draw_bar(self, bar, clampf(p, 0.0, 1.0), Color(0.45, 0.85, 1.0))
		UiKit.text(self, UiKit.TITLE_FONT, bar.position + Vector2(0, 16), "RELOADING", 16, Color.WHITE, 5, HORIZONTAL_ALIGNMENT_CENTER, bar.size.x)
	elif a.y <= MAX_PIPS and a.y > 0:
		var gap := 2.0
		var w := (strip.size.x - gap * (a.y - 1)) / a.y
		for i in a.y:
			var pr := Rect2(Vector2(strip.position.x + i * (w + gap), strip.position.y), Vector2(maxf(1.5, w), strip.size.y))
			var full := i < a.x
			draw_rect(pr, Color(1, 0.82, 0.3) if full else Color(1, 1, 1, 0.12))
	else:
		UiKit.draw_bar(self, strip, float(a.x) / maxf(1.0, a.y), Color(1, 0.82, 0.3))
	if a.x == 0 and not reloading:
		var blink := 0.55 + 0.45 * sin(_t * 10.0)
		UiKit.draw_pill(self, Vector2(right - 75, card.position.y + 98), "PRESS R!", 17, Color(UiKit.DENY, blink), Color.WHITE, Vector2(10, 3))


func _draw_hotbar() -> void:
	if slots.size() <= 1:
		return
	var y := size.y - CARD_H - SLOT - 12.0
	for i in slots.size():
		var w := slots[i]
		var on := w == weapon
		var pop := float(_slot_pop.get(i, 0.0))
		var r := Rect2(Vector2(i * (SLOT + SLOT_GAP), y - (8.0 if on else 0.0) - 8.0 * sin(pop * PI)), Vector2(SLOT, SLOT))
		var rim := UiKit.GOLD if on else Color(0.35, 0.28, 0.24)
		draw_style_box(UiKit.box(Color(0, 0, 0, 0.3), 14), Rect2(r.position + Vector2(0, 4), r.size))
		draw_style_box(UiKit.box(Color(0.3, 0.22, 0.14, 0.95) if on else Color(0.13, 0.095, 0.075, 0.85), 14, rim, 4 if on else 2), r)
		var tex: Texture2D = w.icon if w.icon else w.held_texture
		if tex:
			draw_texture_rect(tex, UiKit.fit_rect(tex, r.grow(-8), 2.0), false, Color.WHITE if on else Color(1, 1, 1, 0.7))
		if w.kind == WeaponData.Kind.GUN and not on:
			var a := get_ammo(w.id)
			if a.x == 0:
				UiKit.draw_pill(self, Vector2(r.get_center().x, r.end.y - 6), "EMPTY", 11, UiKit.DENY, Color.WHITE, Vector2(5, 1))
		# Key number badge: the real key (guns sit on fixed keys 1-6, see
		# WeaponCatalog.SLOTS); weapons off the hotbar keys show "Q".
		var key := WeaponCatalog.get_slot_of(w.id)
		var kc := Vector2(r.position.x + 8, r.position.y + 6)
		draw_circle(kc, 12.0, UiKit.INK)
		draw_circle(kc, 10.0, UiKit.GOLD if on else Color(0.85, 0.8, 0.72))
		UiKit.text(self, UiKit.TITLE_FONT, kc + Vector2(-12, 6), str(key) if key > 0 else "Q", 16, UiKit.INK, 0, HORIZONTAL_ALIGNMENT_CENTER, 24)
