extends Area2D
## One forage spot (v0.10 DAY): a berry bush, wild herbs, acorns or a rare truffle that
## scenes/day/day_activities.gd places at dawn. An interactable (layer 16): E picks it.
## What a pick gives comes from GameState.get_forage_reward(kind) (coins, wood, a little
## healing). Reports Medals "forage_found" (+ "truffles_found"), Events.progress_made
## (&"forage", 1) and Events.forage_picked, then tells its owner (`picked_up`) and goes.
## Art: tools/render_v10_day.py (PNG centre = the spot it stands on).

signal picked_up(spot: Node)

const ART := {
	&"berries": preload("res://assets/sprites/day/hd/forage_berries.png"),
	&"herbs": preload("res://assets/sprites/day/hd/forage_herbs.png"),
	&"acorns": preload("res://assets/sprites/day/hd/forage_acorns.png"),
	&"truffle": preload("res://assets/sprites/day/hd/forage_truffle.png"),
}
const PROMPTS := {
	&"berries": "[E] Pick the berries", &"herbs": "[E] Pick the herbs",
	&"acorns": "[E] Gather the acorns", &"truffle": "[E] Dig up the truffle",
}
const COLORS := {
	&"berries": Color(1.0, 0.55, 0.6), &"herbs": Color(0.6, 1.0, 0.7),
	&"acorns": Color(0.95, 0.78, 0.5), &"truffle": Color(1.0, 0.85, 0.3),
}

var kind: StringName = &"berries"
var picked: bool = false
var sprite: Sprite2D


func _init() -> void:
	collision_layer = 16
	collision_mask = 0
	monitoring = false
	add_to_group("interactable")
	add_to_group("forage_spot")
	var shape := CollisionShape2D.new()
	var circle := CircleShape2D.new()
	circle.radius = 18.0
	shape.shape = circle
	shape.position = Vector2(0, -8)
	add_child(shape)
	sprite = Sprite2D.new()
	sprite.name = "Sprite"
	sprite.scale = Vector2(0.5, 0.5)
	add_child(sprite)


func setup(p_kind: StringName) -> void:
	kind = p_kind if GameConfig.FORAGE_KINDS.has(p_kind) else &"berries"
	sprite.texture = ART[kind]


func get_interact_prompt() -> String:
	return "" if picked else String(PROMPTS.get(kind, ""))


func set_highlighted(on: bool) -> void:
	sprite.self_modulate = Color(1.25, 1.25, 1.1) if on else Color.WHITE


## `player` = whoever picks it (the player or the co-op buddy).
func interact(player: Node) -> void:
	if picked or not (player is Node2D):
		return
	picked = true
	remove_from_group("interactable")
	set_deferred("monitorable", false)
	var reward: Dictionary = GameState.get_forage_reward(kind)
	var coins := int(reward.get("coins", 0))
	var wood := int(reward.get("wood", 0))
	var heal := int(reward.get("heal", 0))
	var truffle := kind == &"truffle"
	if player.has_method("play_action"):
		player.play_action(&"harvest", global_position, GameConfig.FORAGE_PICK_SEC)
	else:
		Events.sfx_cue.emit(&"forage_pick", global_position)
	if truffle:
		Events.sfx_cue.emit(&"forage_truffle", global_position)
	var parts := PackedStringArray()
	if coins > 0:
		GameState.add_coins(coins)
		Events.coin_burst.emit(global_position + Vector2(0, -16), coins)
		parts.append((tr("+%d coins") if coins != 1 else tr("+%d coin")) % coins)
	if wood > 0:
		GameState.add_wood(wood)
		parts.append(tr("+%d wood") % wood)
	var health: Variant = player.get("health")
	if heal > 0 and health is Object and health.has_method("heal") and health.current_health < health.max_health:
		health.heal(heal)
		parts.append(tr("+%d HP") % heal)
	var title := tr(String(GameConfig.FORAGE_KINDS[kind].name))
	Fx.float_text(get_parent(), global_position + Vector2(0, -34), "%s  %s" % [title, "  ".join(parts)], COLORS.get(kind, Color.WHITE))
	Fx.burst(get_parent(), global_position + Vector2(0, -10), &"golden" if truffle else &"leaves")
	Medals.bump("forage_found")
	if truffle:
		Medals.bump("truffles_found")
	Events.progress_made.emit(&"forage", 1)
	if not Arcade.paused:
		var mult := GameConfig.FORAGE_TRUFFLE_SCORE_MULT if truffle else 1
		Arcade.add_score(GameConfig.FORAGE_SCORE * mult, global_position + Vector2(0, -40), &"forage")
		Arcade.add_xp(GameConfig.FORAGE_XP * mult)
		Arcade.add_heat(GameConfig.MULT_PER_FARM * 2.0)
	Events.forage_picked.emit(kind, global_position, player)
	picked_up.emit(self)
	queue_free()
