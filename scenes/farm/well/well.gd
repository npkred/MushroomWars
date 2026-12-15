class_name FarmWell
extends Area2D
## v0.10 [FARM] The well: where the watering can is filled (hold E). It stands in the
## farm's slot (FarmWorks adds it at GameConfig.WELL_POSITION) and is the first member of
## the `water_source` group (anything in it may call GameState.refill_watering_can()).
##
## One E = one pull of the bucket: GameConfig.WELL_PULL_POURS pours in WELL_PULL_SEC;
## holding E keeps pulling until the can is full (Medals "well_refills" counts full cans).
## A blue drop bobs above the roof while the can is low, so you find the well when you
## need it. Solid (footprint on physics layer 4, like buildings); props the scatter put
## where it stands are cleared on the first frame.
## Art: tools/render_v10_farm.py (well.png, 2x, bottom-centre anchor + well_shadow.png).

## The bucket's place in the picture, world px from the node origin (the tool prints it).
const BUCKET_OFFSET := Vector2(1.5, -33.3)
## Props inside this box (world px around the origin) are removed: left, up, right, down.
const KEEP_CLEAR := Rect2(-36, -36, 72, 44)
const DROP_COLOR := Color(0.3, 0.6, 1.0)
const HIGHLIGHT := Color(1.15, 1.15, 0.95)

@onready var sprite: Sprite2D = $Sprite2D
@onready var overlay: Node2D = $Overlay

## Full cans filled here since the scene loaded (tests).
var refills: int = 0

var _time: float = 0.0
var _props_cleared: bool = false
## 1 -> 0 while the bucket comes up (a splash of drops above the ring).
var _pull: float = 0.0


func _ready() -> void:
	add_to_group("interactable")
	add_to_group("water_source")
	overlay.draw.connect(_draw_overlay)
	sprite.set_meta(&"base_scale", sprite.scale)


func _process(delta: float) -> void:
	_time += delta
	if not _props_cleared:
		_props_cleared = true
		_clear_props()
	if _pull > 0.0:
		_pull = maxf(0.0, _pull - delta / GameConfig.WELL_PULL_SEC)
	if _pull > 0.0 or wants_attention() or overlay.visible != wants_attention():
		overlay.visible = _pull > 0.0 or wants_attention()
		overlay.queue_redraw()


## The can is low: the well shows its drop.
func wants_attention() -> bool:
	return GameState.is_can_low()


func get_interact_prompt() -> String:
	if not GameState.is_can_limited():
		return "The well (your watering can is full)"
	var water := GameState.get_can_water()
	var capacity := GameState.get_can_capacity()
	if water >= capacity:
		return tr("The well  -  your watering can is full (%d/%d)") % [water, capacity]
	return tr("[E] Fill the watering can (%d/%d) - hold E") % [water, capacity]


## Lower = E prefers it: only when there is something to fill.
func get_interact_priority() -> int:
	return 0 if can_repeat_interact() else 1


## Holding E keeps pulling water until the can is full.
func can_repeat_interact() -> bool:
	return GameState.is_can_limited() and GameState.get_can_water() < GameState.get_can_capacity()


func interact(player: Node) -> void:
	var added := GameState.refill_watering_can(GameConfig.WELL_PULL_POURS)
	if added <= 0:
		Events.show_message.emit("Your watering can is already full.")
		return
	_pull = 1.0
	var parent := get_parent()
	Fx.burst(parent, global_position + BUCKET_OFFSET, &"water")
	Fx.pop(sprite, 0.06)
	if player and player.has_method("play_action"):
		player.play_action(&"water", global_position, GameConfig.WELL_PULL_SEC)
	if GameState.get_can_water() >= GameState.get_can_capacity():
		refills += 1
		Medals.bump("well_refills")
		Events.sfx_cue.emit(&"can_full", global_position)
		Fx.float_text(parent, global_position + Vector2(0, -96), "Can full!", DROP_COLOR.lerp(Color.WHITE, 0.4))
	else:
		Fx.float_text(parent, global_position + Vector2(0, -96), tr("+%d water") % added, DROP_COLOR.lerp(Color.WHITE, 0.4))


func set_highlighted(on: bool) -> void:
	sprite.self_modulate = HIGHLIGHT if on else Color.WHITE


## The scatter (Overworld/YSort/Props) doesn't know the well: drop what it put under it.
func _clear_props() -> int:
	var props := get_tree().root.get_node_or_null("Main/Overworld/YSort/Props")
	if props == null:
		return 0
	var box := Rect2(global_position + KEEP_CLEAR.position, KEEP_CLEAR.size)
	var removed := 0
	for child in props.get_children():
		if child is Node2D and box.has_point((child as Node2D).global_position):
			child.queue_free()
			removed += 1
	return removed


## The bobbing drop above the roof (can is low) and the drops of a pull.
func _draw_overlay() -> void:
	if _pull > 0.0:
		var t := 1.0 - _pull
		for i in 5:
			var a := i * 1.3 + 0.4
			var p := BUCKET_OFFSET + Vector2(cos(a) * 16.0 * t, -18.0 * sin(t * PI) - 4.0 + absf(sin(a)) * 6.0 * t)
			overlay.draw_circle(p, 2.4 * (1.0 - t * 0.5), Color(DROP_COLOR.lerp(Color.WHITE, 0.3), 1.0 - t))
	if wants_attention():
		var top := Vector2(0, -108.0 + sin(_time * 4.0) * 4.0)
		var s := 1.7
		overlay.draw_colored_polygon(PackedVector2Array([top + Vector2(0, -9) * s, top + Vector2(-5, 0) * s, top + Vector2(5, 0) * s]),
			Color(0.05, 0.1, 0.2))
		overlay.draw_circle(top, 5.0 * s + 1.5, Color(0.05, 0.1, 0.2))
		overlay.draw_colored_polygon(PackedVector2Array([top + Vector2(0, -8) * s, top + Vector2(-4, 0) * s, top + Vector2(4, 0) * s]), DROP_COLOR)
		overlay.draw_circle(top, 5.0 * s, DROP_COLOR)
		overlay.draw_circle(top + Vector2(-2.5, -1.5), 2.2, Color(1, 1, 1, 0.7))
