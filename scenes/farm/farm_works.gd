class_name FarmWorks
extends Node2D
## v0.10 [FARM] The farm's slot in the world (Overworld/YSort/FarmWorks; children at
## world positions y-sort with everything else). It makes what the farm adds around
## the fields:
##   * the well (scenes/farm/well/well.tscn) at GameConfig.WELL_POSITION,
##   * the farm HUD (FarmHud: water gauge + seed chip) on its own CanvasLayer 3,
##   * the pipe heads (FieldNozzle) at the fields a working sprinkler waters.
## It also owns the seed key: `cycle_seed` (G / click the right stick) picks the next
## unlocked flower kind, and the hints about the can and new seeds.

const WELL_SCENE := preload("res://scenes/farm/well/well.tscn")
## Where a field's pipe head stands, from the plot's origin (its bottom-centre):
## the back edge of the soil.
const NOZZLE_OFFSET := Vector2(0, -98)

var well: FarmWell
var hud: FarmHud
var hud_layer: CanvasLayer

## FarmPlot -> its FieldNozzle (made when a sprinkler first covers the field).
var _nozzles: Dictionary = {}
## Sprinkler instance id -> the plots it covers.
var _claims: Dictionary = {}


func _ready() -> void:
	add_to_group("farm_works")
	y_sort_enabled = true
	well = WELL_SCENE.instantiate() as FarmWell
	well.position = GameConfig.WELL_POSITION
	add_child(well)
	hud_layer = CanvasLayer.new()
	hud_layer.name = "FarmHudLayer"
	hud_layer.layer = 3
	add_child(hud_layer)
	hud = FarmHud.new()
	hud.name = "FarmHud"
	hud_layer.add_child(hud)
	Events.upgrade_purchased.connect(_on_upgrade_purchased)
	Events.can_water_changed.connect(_on_can_water_changed)


func _unhandled_input(event: InputEvent) -> void:
	if Controls.event_pressed(1, event, &"cycle_seed"):
		cycle_seed()
		get_viewport().set_input_as_handled()


## The seed key: the next unlocked flower kind (a hint when there is only the daisy).
func cycle_seed(step: int = 1) -> StringName:
	if GameState.get_unlocked_flowers().size() < 2:
		Events.sfx_cue.emit(&"ui_deny", Vector2.ZERO)
		if not _tutorial_active():
			Events.show_message.emit("Only daisy seeds so far. The Seed Catalog at the shop has more flowers!")
		return GameState.get_selected_seed()
	var kind := GameState.cycle_seed(step)
	Events.sfx_cue.emit(&"seed_pick", Vector2.ZERO)
	_float_seed(kind)
	return kind


## The kind's name pops up over the player (the chip may be hidden: tutorial, menus).
func _float_seed(kind: StringName) -> void:
	var player := get_tree().get_first_node_in_group("player") as Node2D
	if player == null:
		return
	var text := tr("%s seeds") % tr(FlowerCatalog.get_display_name(kind))
	Fx.float_text(player.get_parent(), player.global_position + Vector2(0, -64), text, FlowerCatalog.get_color(kind))


func _tutorial_active() -> bool:
	var tutorial := get_tree().get_first_node_in_group("tutorial")
	return tutorial != null and tutorial.has_method("is_active") and tutorial.is_active()


func _on_upgrade_purchased(id: StringName, level: int) -> void:
	if id == &"farm_watering_can":
		# A bigger can: the new room is water you can use right away.
		Events.can_water_changed.emit(GameState.get_can_water(), GameState.get_can_capacity())
	elif id == GameConfig.SEED_CATALOG_UPGRADE:
		for kind in FlowerCatalog.ORDER:
			if FlowerCatalog.get_unlock_level(kind) == level:
				GameState.select_seed(kind)
				Events.show_message.emit(Controls.fill_prompt(tr("New seed: %s! %s  [G] switches seeds.")
					% [tr(FlowerCatalog.get_display_name(kind)), tr(FlowerCatalog.get_twist(kind))]))


## The first time the can gets low: say where the well is. Every time: a little cue.
func _on_can_water_changed(water: int, _capacity: int) -> void:
	if water <= 0 or not GameState.is_can_low():
		return
	if water == floori(GameState.get_can_capacity() * GameConfig.CAN_LOW_FRACTION):
		Events.sfx_cue.emit(&"can_low", Vector2.ZERO)
	var farm := GameState.get_extra(&"farm")
	if not bool(farm.get("told_low", false)):
		farm["told_low"] = true
		Events.show_message.emit("The watering can is almost empty. Fill it up at the well next to the shop!")


# --- Sprinkler pipe heads ------------------------------------------------------------

## The pipe head of `plot` (made on first use).
func get_nozzle(plot: Node2D) -> FieldNozzle:
	if plot == null:
		return null
	if not _nozzles.has(plot) or not is_instance_valid(_nozzles[plot]):
		var nozzle := FieldNozzle.new()
		nozzle.name = "Nozzle_%s" % plot.name
		add_child(nozzle)
		nozzle.global_position = plot.global_position + NOZZLE_OFFSET
		_nozzles[plot] = nozzle
	return _nozzles[plot]


## A sprinkler says which fields it covers ([] = none: wrecked, removed). A field shows
## its pipe head while at least one sprinkler covers it.
func claim_nozzles(sprinkler: Node, plots: Array) -> void:
	if plots.is_empty():
		_claims.erase(sprinkler.get_instance_id())
	else:
		_claims[sprinkler.get_instance_id()] = plots.duplicate()
	var covered := {}
	for id in _claims:
		for plot in _claims[id]:
			if is_instance_valid(plot):
				covered[plot] = true
	for plot in covered:
		get_nozzle(plot).set_shown(true)
	for plot in _nozzles:
		if not covered.has(plot) and is_instance_valid(_nozzles[plot]):
			(_nozzles[plot] as FieldNozzle).set_shown(false)


## True if `plot` shows a pipe head now (tests).
func has_nozzle(plot: Node2D) -> bool:
	return _nozzles.has(plot) and is_instance_valid(_nozzles[plot]) and (_nozzles[plot] as FieldNozzle).shown
