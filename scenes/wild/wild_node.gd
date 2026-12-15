class_name WildNode
extends Area2D
## v0.12 WILD: something you mine or cut for bag items: a rock (`stone`), an ore vein
## (`ore`), a crystal cluster (`crystal`) or fiber reeds (`fiber`). Hold E: each press is a
## swing (any weapon in hand; the Pickaxe upgrade needs fewer: GameState.get_mine_swings()),
## the last one breaks it and puts the loot in the bag (GameState.get_mine_yield() of the
## main item + the kind's bonus items, GameConfig.WILD_NODE_KINDS).
## Rocks are solid (layer 4) until they break; whoever owns the node (WildArea in the
## meadow, MineRoom below) listens to `mined_out`, remembers it and calls restore() later.
## Reports Events.wild_node_mined, progress &"mine" and Medals "rocks_mined" (rocks only).
## Art: tools/render_v11_wild.py (PNG centre = the spot it stands on).

signal mined_out(node: WildNode)

const ART := "res://assets/sprites/wild/hd/"
const LOOK := {&"stone": "rock_stone", &"ore": "rock_ore", &"crystal": "rock_crystal", &"fiber": "fiber_plant"}
const COLORS := {&"stone": Color(0.9, 0.9, 0.86), &"ore": Color(1.0, 0.72, 0.4), &"crystal": Color(0.8, 0.65, 1.0),
	&"fiber": Color(0.95, 0.9, 0.65)}

## Tests pin the loot: 0..1 picks inside the yield range and decides the bonus rolls (< chance = yes).
static var roll_override: float = -1.0

var kind: StringName = &"stone"
var swings: int = 0
var mined: bool = false
## Under this rock the stairs down hide (MineRoom sets it; the prompt does not tell).
var hides_stairs: bool = false
var sprite: Sprite2D
var rubble: Sprite2D
var body: StaticBody2D
var _twinkle_left: float = 0.0


static func make(p_kind: StringName, pos: Vector2) -> WildNode:
	var node := WildNode.new()
	node.kind = p_kind if GameConfig.WILD_NODE_KINDS.has(p_kind) else &"stone"
	node.position = pos
	node._build()
	return node


func _build() -> void:
	collision_layer = 16
	collision_mask = 0
	monitoring = false
	add_to_group("interactable")
	add_to_group("wild_node")
	var def: Dictionary = GameConfig.WILD_NODE_KINDS[kind]
	var reach := CollisionShape2D.new()
	var circle := CircleShape2D.new()
	circle.radius = 34.0 if is_rock() else 22.0
	reach.shape = circle
	reach.position = Vector2(0, -6)
	add_child(reach)
	rubble = Sprite2D.new()
	rubble.name = "Rubble"
	rubble.texture = load(ART + ("rock_rubble.png" if is_rock() else "fiber_cut.png"))
	rubble.scale = Vector2(0.5, 0.5)
	rubble.visible = false
	add_child(rubble)
	sprite = Sprite2D.new()
	sprite.name = "Sprite"
	sprite.texture = load(ART + String(LOOK[kind]) + ".png")
	sprite.scale = Vector2(0.5, 0.5)
	add_child(sprite)
	var footprint: Vector2 = def.get("footprint", Vector2.ZERO)
	if footprint != Vector2.ZERO:
		body = StaticBody2D.new()
		body.name = "Body"
		body.collision_layer = 8
		body.collision_mask = 0
		var solid := CollisionShape2D.new()
		var rect := RectangleShape2D.new()
		rect.size = footprint
		solid.shape = rect
		solid.position = Vector2(0, -footprint.y / 2.0 + 4.0)
		body.add_child(solid)
		add_child(body)


## A glint now and then while you are near: the meadow is full of plain rocks, these pay.
func _process(delta: float) -> void:
	if mined:
		return
	_twinkle_left -= delta
	if _twinkle_left > 0.0:
		return
	_twinkle_left = randf_range(2.2, 4.5)
	var player := get_tree().get_first_node_in_group("player") as Node2D
	if player == null or player.global_position.distance_to(global_position) > 460.0:
		return
	Fx.burst(get_parent(), global_position + Vector2(randf_range(-12, 12), randf_range(-34, -12)), &"sparkle", COLORS[kind], 0.35)


func is_rock() -> bool:
	return bool(GameConfig.WILD_NODE_KINDS[kind].get("rock", false))


func get_display_name() -> String:
	return tr(String(GameConfig.WILD_NODE_KINDS[kind].get("name", "Rock")))


func get_interact_prompt() -> String:
	if mined:
		return ""
	var need := GameState.get_mine_swings(kind)
	if is_rock():
		return tr("[E] Mine the %s (%d/%d)  -  hold E to keep mining") % [get_display_name(), swings, need]
	return tr("[E] Cut the %s (%d/%d)") % [get_display_name(), swings, need]


func get_interact_priority() -> int:
	return 0


func can_repeat_interact() -> bool:
	return not mined


func set_highlighted(on: bool) -> void:
	sprite.self_modulate = Color(1.18, 1.18, 1.05) if on else Color.WHITE


func interact(player: Node) -> void:
	if mined:
		return
	if player and player.has_method("play_action"):
		if is_rock():
			player.play_action(&"chop", global_position + Vector2(0, -16), GameConfig.WILD_MINE_SWING_SEC)
		else:
			player.play_action(&"harvest", global_position, GameConfig.WILD_CUT_SEC)
	swing(player)


## One swing. Returns true when that broke it.
func swing(by: Node = null) -> bool:
	if mined:
		return false
	swings += 1
	var parent := get_parent()
	Fx.burst(parent, global_position + Vector2(0, -18), &"dust" if is_rock() else &"leaves", COLORS[kind], 0.6)
	var tween := create_tween()
	tween.tween_property(sprite, "position:x", 3.0, 0.04)
	tween.tween_property(sprite, "position:x", -2.0, 0.05)
	tween.tween_property(sprite, "position:x", 0.0, 0.04)
	if swings < GameState.get_mine_swings(kind):
		return false
	_mine_out(by)
	return true


func _roll() -> float:
	return roll_override if roll_override >= 0.0 else randf()


func _mine_out(_by: Node) -> void:
	var def: Dictionary = GameConfig.WILD_NODE_KINDS[kind]
	var loot := {}
	var item: StringName = def["item"]
	loot[item] = GameState.get_mine_yield(kind, _roll())
	var bonus: Dictionary = def.get("bonus", {})
	for id: StringName in bonus:
		if _roll() < float(bonus[id]):
			loot[id] = int(loot.get(id, 0)) + 1
	var parts := PackedStringArray()
	for id: StringName in loot:
		GameState.add_item(id, int(loot[id]))
		parts.append("+%d %s" % [int(loot[id]), WildNode.item_name(id)])
	var parent := get_parent()
	var at := global_position
	Fx.float_text(parent, at + Vector2(0, -40), "  ".join(parts), COLORS[kind])
	Fx.burst(parent, at + Vector2(0, -14), &"dust" if is_rock() else &"leaves", Color.WHITE, 1.6)
	if kind == &"crystal":
		Fx.burst(parent, at + Vector2(0, -30), &"sparkle", COLORS[kind], 1.2)
	Events.sfx_cue.emit(&"mine_break" if is_rock() else &"fiber_cut", at)
	if is_rock():
		Fx.shake(0.18)
		Medals.bump("rocks_mined")
		Events.progress_made.emit(&"mine", 1)
	if not Arcade.paused:
		Arcade.add_score(GameConfig.WILD_MINE_SCORE, at + Vector2(0, -50), &"mine")
		Arcade.add_xp(GameConfig.WILD_MINE_XP)
	set_mined(true)
	Events.wild_node_mined.emit(kind, at)
	mined_out.emit(self)


## Shows it broken (true) or whole again (false), without loot or signals.
func set_mined(on: bool) -> void:
	var changed := mined != on
	mined = on
	swings = 0
	sprite.visible = not on
	rubble.visible = on
	set_deferred("monitorable", not on)
	if body:
		body.collision_layer = 0 if on else 8
		if changed and is_inside_tree():
			Events.nav_changed.emit()


func restore() -> void:
	if not mined:
		return
	set_mined(false)
	if is_inside_tree():
		Fx.pop(sprite, 0.2)


## An item's translated name. (WildNode.item_name(id) cannot be called on the class: it
## collides with Object.get_name(), so WILD's scripts ask here.)
static func item_name(id: StringName) -> String:
	return TranslationServer.translate(String(ItemCatalog.get_item(id).get("name", String(id))))
