class_name WoodTree
extends Area2D
## A tree you chop for wood (the daytime activity besides farming).
## E chops once (hold E to keep chopping); after GameConfig.CHOPS_PER_TREE
## chops it falls and gives WOOD_PER_TREE wood. The stump grows back at dawn
## after TREE_REGROW_DAYS days. Woodcutter helpers call chop() too.
##
## Saveable: its save_id comes from the node name ("tree_" + name), so never
## rename tree nodes in overworld.tscn once players have saves.
##
## Art (v0.6): one of three pre-rendered trees (tools/render_buildings.py), picked
## from the number in the node name, with a ground shadow that is not swaying.

const VARIANTS := [
	preload("res://assets/sprites/environment/hd/tree_a.png"),
	preload("res://assets/sprites/environment/hd/tree_b.png"),
	preload("res://assets/sprites/environment/hd/tree_c.png"),
]
const VARIANT_SHADOWS := [
	preload("res://assets/sprites/environment/hd/tree_a_shadow.png"),
	preload("res://assets/sprites/environment/hd/tree_b_shadow.png"),
	preload("res://assets/sprites/environment/hd/tree_c_shadow.png"),
]

@onready var sprite: Sprite2D = $Sprite2D
@onready var stump: Sprite2D = $Stump
@onready var shadow: Sprite2D = $Shadow

var save_id: String = ""
var chops: int = 0
## Day it was cut down, or -1 while it is standing.
var felled_on_day: int = -1
## The woodcutter walking here (so two don't pick the same tree).
var claimed_by: Node = null
var _highlighted: bool = false


func _ready() -> void:
	save_id = "tree_%s" % name
	add_to_group("interactable")
	add_to_group("saveable")
	add_to_group("tree")
	_apply_variant()
	Events.day_started.connect(_on_day_started)
	_refresh()


## Which of the tree looks this one uses (Tree1 -> b, Tree2 -> c, Tree3 -> a...).
func get_variant() -> int:
	var n := String(name).to_int()
	return (n if n > 0 else absi(String(name).hash())) % VARIANTS.size()


func _apply_variant() -> void:
	var i := get_variant()
	BuildingArt.place(sprite, VARIANTS[i])
	BuildingArt.place_shadow(shadow, VARIANT_SHADOWS[i])


func is_standing() -> bool:
	return felled_on_day < 0


## Where a chopper stands (in front of the trunk).
func get_chop_point() -> Vector2:
	return global_position + Vector2(0, 14)


func get_interact_prompt() -> String:
	if is_standing():
		return tr("[E] Chop tree (%d/%d)  +%d wood  -  hold E to keep chopping") % [chops, GameConfig.CHOPS_PER_TREE, GameConfig.WOOD_PER_TREE]
	return "Stump (grows back tomorrow)"


func get_interact_priority() -> int:
	return 0 if is_standing() else 1


func can_repeat_interact() -> bool:
	return is_standing()


func interact(player: Node) -> void:
	if not is_standing():
		return
	if player and player.has_method("play_action"):
		player.play_action(&"chop", global_position + Vector2(0, -20), GameConfig.CHOP_SEC)
	var wood := chop()
	if wood > 0:
		Fx.float_text(get_parent(), global_position + Vector2(0, -40), tr("Timber! +%d wood") % wood, Color(1.0, 0.85, 0.5))


## One chop. Returns the wood gained (0 until the tree falls).
func chop() -> int:
	if not is_standing():
		return 0
	chops += 1
	Fx.burst(get_parent(), global_position + Vector2(0, -24), &"wood", Color.WHITE, 0.7)
	Fx.burst(get_parent(), global_position + Vector2(randf_range(-30, 30), -120), &"leaves", Color.WHITE, 0.4)
	var tween := create_tween()
	tween.tween_property(sprite, "rotation", 0.06, 0.05)
	tween.tween_property(sprite, "rotation", -0.04, 0.06)
	tween.tween_property(sprite, "rotation", 0.0, 0.05)
	if chops < GameConfig.CHOPS_PER_TREE:
		return 0
	chops = 0
	felled_on_day = GameState.day_number
	GameState.add_wood(GameConfig.WOOD_PER_TREE)
	tween.kill()
	stump.visible = true
	Audio.play(&"tree_fall")
	Fx.burst(get_parent(), global_position + Vector2(40, -100), &"leaves", Color.WHITE, 2.0)
	get_tree().create_timer(0.45).timeout.connect(func() -> void:
		Fx.burst(get_parent(), global_position + Vector2(90, -10), &"dust", Color.WHITE, 2.0)
		Fx.shake(0.3))
	var fall := create_tween()
	fall.tween_property(sprite, "rotation", 1.45, 0.45).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	fall.parallel().tween_property(shadow, "modulate:a", 0.0, 0.45)
	fall.tween_property(sprite, "modulate:a", 0.0, 0.3)
	fall.tween_callback(_refresh)
	return GameConfig.WOOD_PER_TREE


func set_highlighted(on: bool) -> void:
	_highlighted = on
	sprite.self_modulate = Color(1.12, 1.12, 0.95) if on else Color.WHITE


func _refresh() -> void:
	sprite.visible = is_standing()
	sprite.rotation = 0.0
	sprite.modulate.a = 1.0
	shadow.modulate.a = 1.0
	shadow.visible = is_standing()
	stump.visible = not is_standing()


func _on_day_started(day: int) -> void:
	if not is_standing() and day - felled_on_day >= GameConfig.TREE_REGROW_DAYS:
		felled_on_day = -1
		chops = 0
		_refresh()
		Fx.pop(sprite, 0.2)
		Fx.burst(get_parent(), global_position + Vector2(0, -80), &"leaves", Color.WHITE, 0.8)


func save_data() -> Dictionary:
	return {"chops": chops, "felled_on_day": felled_on_day}


func load_data(data: Dictionary) -> void:
	chops = int(data.get("chops", 0))
	felled_on_day = int(data.get("felled_on_day", -1))
	_refresh()
