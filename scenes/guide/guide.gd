class_name Guide
extends Node
## v0.13: keeps a new player from drowning (Main/Guide).
##   1. The v0.12 places open one per day (GameConfig.GUIDE_OPEN_DAY): until its day a
##      slot is hidden and switched off (its bodies and interact areas leave the physics
##      world), and its opening dawn gets a banner that says what it is and where.
##   2. A "NEXT" chip (its own CanvasLayer 3, right edge under the quest tracker) with ONE
##      suggested step at a time. A step is done when its Events signal fires; done ids
##      are saved in extras "guide".
## Off in scripted runs (everything open, no chip) unless `enabled_override` is 1.

const REGION := Rect2(1590, 572, 310, 96)

## Tests: -1 = automatic (on in the real game), 0 = off, 1 = on.
var enabled_override: int = -1:
	set(value):
		enabled_override = value
		if is_inside_tree():
			_apply(false)
			_refresh()
## What the chip says now ("" = hidden). For tests.
var current_text: String = ""

var _layer: CanvasLayer
var _panel: PanelContainer
var _label: Label
var _menu_open: bool = false


func _ready() -> void:
	add_to_group("guide")
	_layer = CanvasLayer.new()
	_layer.layer = 3
	add_child(_layer)
	_panel = PanelContainer.new()
	_panel.position = REGION.position
	_panel.custom_minimum_size = REGION.size
	_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var box := StyleBoxFlat.new()
	box.bg_color = Color(0.1, 0.07, 0.06, 0.82)
	box.border_color = Color(1.0, 0.84, 0.3)
	box.set_border_width_all(2)
	box.set_corner_radius_all(10)
	box.set_content_margin_all(10)
	_panel.add_theme_stylebox_override("panel", box)
	_label = Label.new()
	_label.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_label.add_theme_font_size_override("font_size", 18)
	_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_panel.add_child(_label)
	_layer.add_child(_panel)
	_panel.visible = false
	Events.day_started.connect(func(_d: int) -> void: _on_dawn())
	Events.night_started.connect(func(_d: int) -> void: _refresh())
	Events.menu_visibility_changed.connect(func(open: bool) -> void:
		_menu_open = open
		_refresh())
	Events.language_changed.connect(func(_c: String) -> void: _refresh())
	for step in _steps():
		_listen(step)
	_apply.call_deferred(false)
	_refresh.call_deferred()


func is_enabled() -> bool:
	if enabled_override >= 0:
		return enabled_override == 1
	return not Arcade.paused


## True once the place in `slot_path` (relative to Main) is open today.
func is_open(slot_path: String) -> bool:
	return not is_enabled() or GameState.day_number >= int(GameConfig.GUIDE_OPEN_DAY.get(slot_path, 1))


func _on_dawn() -> void:
	_apply(not TimeManager.resuming)
	_refresh()


## Shows / hides every staged slot for today. `announce`: banner for one that opens today.
func _apply(announce: bool) -> void:
	var changed := false
	for slot_path in GameConfig.GUIDE_OPEN_DAY:
		var slot := get_parent().get_node_or_null(slot_path) as Node2D
		if slot == null:
			continue
		var open := is_open(slot_path)
		if slot.visible != open:
			changed = true
		slot.visible = open
		slot.process_mode = Node.PROCESS_MODE_INHERIT if open else Node.PROCESS_MODE_DISABLED
		if open and announce and is_enabled() and GameState.day_number == int(GameConfig.GUIDE_OPEN_DAY[slot_path]):
			var news: Array = _news().get(slot_path, [])
			if news.size() == 2:
				Events.banner_requested.emit(news[0], news[1], Color(1.0, 0.84, 0.3))
	if changed:
		Events.nav_changed.emit()


## The steps in order: id, first day it is offered, signal that finishes it, text.
func _steps() -> Array:
	return [
		{"id": "sell", "day": 1, "signal": &"progress_made", "kind": &"sell", "text": tr("Plant, water and pick flowers, then sell them at the shop.")},
		{"id": "buy", "day": 1, "signal": &"weapon_purchased", "text": tr("Buy a gun at the shop before night falls.")},
		{"id": "wood", "day": 1, "signal": &"wood_changed", "text": tr("Chop a tree for wood: hold [E] next to one.")},
		{"id": "build", "day": 2, "signal": &"building_built", "text": tr("Build something on an empty lot in your village.")},
		{"id": "folk", "day": 2, "signal": &"folk_friendship_changed", "text": tr("Say hello to a villager with [E]. Friends pay you back.")},
		{"id": "fish", "day": 2, "signal": &"fish_caught", "text": tr("Catch a fish at the pond north of the blue house.")},
		{"id": "cook", "day": 3, "signal": &"recipe_crafted", "text": tr("Cook or craft something at the yard south of your house.")},
		{"id": "skill", "day": 3, "signal": &"technique_chosen", "text": tr("Press [L]: your skills grow as you work. Pick a technique at level 3.")},
		{"id": "mine", "day": 4, "signal": &"wild_node_mined", "text": tr("Mine a glinting rock in the south-east meadow: hold [E].")},
		{"id": "gear", "day": 4, "signal": &"gear_changed", "text": tr("Press [I] and wear a piece of gear. Enemies drop them at night.")},
		{"id": "deep", "day": 5, "signal": &"mine_floor_entered", "text": tr("Go down the mine in the south-east. Be back before dusk!")},
		{"id": "ranch", "day": 5, "signal": &"ranch_changed", "text": tr("Read the ranch sign in the west meadow and build a pen.")},
	]


## Banner (title, subtitle) for the dawn a place opens.
func _news() -> Dictionary:
	return {
		"Overworld/YSort/FolkPlaces": [tr("NEW FACES"), tr("Villagers are out and about. Talk to them, and check your mailbox.")],
		"Overworld/YSort/CraftYard": [tr("THE YARD IS OPEN"), tr("A workbench and a cooking pot, just south of your house.")],
		"Overworld/YSort/Wild": [tr("THE MEADOW STIRS"), tr("Rocks, ore, creatures and a mine: south-east of the road.")],
		"Overworld/YSort/Ranch": [tr("RANCH FOR SALE"), tr("A sign in the west meadow: build a pen, keep animals.")],
	}


func _listen(step: Dictionary) -> void:
	var sig: StringName = step.signal
	for info in Events.get_signal_list():
		if info.name == sig:
			if step.has("kind"):
				Events.connect(sig, func(kind: StringName, _n: int) -> void:
					if kind == step.kind:
						_done(String(step.id)))
			else:
				var call := _done.bind(String(step.id))
				Events.connect(sig, call.unbind(info.args.size()) if info.args.size() > 0 else call)
			return


func _done(id: String) -> void:
	if not is_enabled() or TimeManager.resuming:
		return
	var step := _current()
	# Only the step on screen can finish.
	if step.is_empty() or String(step.id) != id:
		return
	var done: Array = GameState.get_extra(&"guide").get("done", [])
	done.append(id)
	GameState.get_extra(&"guide")["done"] = done
	Events.sfx_cue.emit(&"guide_step", Vector2.ZERO)
	_refresh()


func _current() -> Dictionary:
	var saved = GameState.extras.get("guide")
	var done: Array = saved.get("done", []) if saved is Dictionary else []
	for step in _steps():
		if int(step.day) <= GameState.day_number and not done.has(String(step.id)):
			return step
	return {}


func _tutorial_active() -> bool:
	var tutorial := get_tree().get_first_node_in_group("tutorial")
	return tutorial != null and tutorial.has_method("is_active") and tutorial.is_active()


func _process(_delta: float) -> void:
	# The tutorial ends without a signal of its own: look twice a second.
	if Engine.get_process_frames() % 30 == 0:
		_refresh()


func _refresh() -> void:
	var step: Dictionary = {}
	if is_enabled() and not _menu_open and TimeManager.is_day() and not GameState.is_game_over \
			and not _tutorial_active():
		step = _current()
	current_text = "" if step.is_empty() else Controls.fill_prompt(String(step.text))
	_panel.visible = current_text != ""
	if _panel.visible:
		_label.text = tr("NEXT") + ":  " + current_text
