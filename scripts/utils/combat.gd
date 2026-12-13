class_name Combat
extends RefCounted
## Shared hit rules for every player attack (melee swings and arrows), so
## "what can be hit, and when" lives in one place. Also the hit FEEL:
## damage numbers, sparks, knockback, screen shake and hit-stop.
## v0.6 (B3): blast() hits every enemy in a circle (Spore Bomb), and targets
## hear about the hit first (note_hit: direction + push) so a KO can launch
## them the way the hit went.

## Physics layers a player attack can hit: enemy (3) + buildings (4).
const ATTACK_MASK := 4 | 8

const HIT_STOP_SEC := 0.035
const CRIT_HIT_STOP_SEC := 0.085


## Tries to damage `body`. Returns true if it was a valid target that got hit.
## Rules: only the neighbor, his minions and his house can be hurt, and only at night.
## `from` = where the hit came from (knockback pushes away from it).
## `knockback` >= 0 replaces the usual push strength (GameState.get_knockback()).
static func try_hit(body: Node, damage: int, attacker: Node, crit: bool = false, from: Vector2 = Vector2.INF, knockback: float = -1.0) -> bool:
	if not can_hit(body, attacker):
		return false
	if not TimeManager.is_night():
		Events.show_message.emit("No fighting in daylight! Wait for the night.")
		return false
	_apply_hit(body, damage, attacker, crit, from, knockback)
	Fx.shake(0.45 if crit else 0.22)
	Fx.hit_stop(CRIT_HIT_STOP_SEC if crit else HIT_STOP_SEC)
	return true


## True if `body` is something the player's side may hurt (ignores day/night).
static func can_hit(body: Node, attacker: Node) -> bool:
	if body == null or body == attacker or not body.has_method("take_damage"):
		return false
	return body.is_in_group("enemy") or body.is_in_group("blue_house")


## Hits every enemy (not houses) within `radius` of `center`: damage, a push away
## from the centre (strongest close in) and the usual hit feedback. Night only,
## like every player attack. Returns how many got hit.
static func blast(center: Vector2, radius: float, damage: int, knockback: float, attacker: Node) -> int:
	if not TimeManager.is_night():
		return 0
	var tree := Engine.get_main_loop() as SceneTree
	var hits := 0
	for node in tree.get_nodes_in_group("enemy"):
		var body := node as Node2D
		if body == null or not body.visible or not can_hit(body, attacker):
			continue
		if body.has_method("is_knocked_out") and body.call("is_knocked_out"):
			continue
		var dist := body.global_position.distance_to(center)
		if dist > radius:
			continue
		var falloff := lerpf(1.0, 0.55, dist / radius)
		_apply_hit(body, damage, attacker, true, center, knockback * falloff)
		hits += 1
	if hits > 0:
		Fx.hit_stop(CRIT_HIT_STOP_SEC)
	return hits


static func _apply_hit(body: Node, damage: int, attacker: Node, crit: bool, from: Vector2, knockback: float) -> void:
	var body_2d := body as Node2D
	var push := Vector2.ZERO
	var power := knockback if knockback >= 0.0 else GameState.get_knockback(crit)
	if body_2d:
		var origin := from
		if origin == Vector2.INF:
			origin = (attacker as Node2D).global_position if attacker is Node2D else body_2d.global_position
		push = (body_2d.global_position - origin).normalized()
		# Tell the target where the hit came from first: if it's a KO it flies that way.
		if body.has_method("note_hit"):
			body.note_hit(push, power)
	body.take_damage(damage, attacker)
	if body_2d:
		if body.has_method("apply_knockback"):
			body.apply_knockback(push * power)
		var fx_parent := body_2d.get_parent()
		var height := Vector2(0, -60) if body.is_in_group("blue_house") else Vector2(0, -26)
		var lift := Vector2.ZERO
		# Big bodies (the boss) say how high up sparks and numbers belong.
		if body.has_method("get_extra_height"):
			lift = Vector2(0, -float(body.call("get_extra_height")))
		Fx.burst(fx_parent, body_2d.global_position + height + lift, &"crit" if crit else &"hit")
		Fx.damage_number(fx_parent, body_2d.global_position + lift, damage, crit)
	Events.player_hit_landed.emit(body, damage, crit)
