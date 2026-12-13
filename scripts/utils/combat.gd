class_name Combat
extends RefCounted
## Shared hit rules for every player attack (melee swings and arrows), so
## "what can be hit, and when" lives in one place. Also the hit FEEL:
## damage numbers, sparks, knockback, screen shake and hit-stop.

## Physics layers a player attack can hit: enemy (3) + buildings (4).
const ATTACK_MASK := 4 | 8

const HIT_STOP_SEC := 0.035
const CRIT_HIT_STOP_SEC := 0.085


## Tries to damage `body`. Returns true if it was a valid target that got hit.
## Rules: only the neighbor, his minions and his house can be hurt, and only at night.
## `from` = where the hit came from (knockback pushes away from it).
static func try_hit(body: Node, damage: int, attacker: Node, crit: bool = false, from: Vector2 = Vector2.INF) -> bool:
	if body == null or body == attacker or not body.has_method("take_damage"):
		return false
	if not (body.is_in_group("enemy") or body.is_in_group("blue_house")):
		return false
	if not TimeManager.is_night():
		Events.show_message.emit("No fighting in daylight! Wait for the night.")
		return false
	body.take_damage(damage, attacker)
	var body_2d := body as Node2D
	if body_2d:
		var origin := from if from != Vector2.INF else (attacker as Node2D).global_position
		var push := (body_2d.global_position - origin).normalized()
		if body.has_method("apply_knockback"):
			body.apply_knockback(push * (GameConfig.CRIT_KNOCKBACK if crit else GameConfig.KNOCKBACK))
		var fx_parent := body_2d.get_parent()
		var height := Vector2(0, -60) if body.is_in_group("blue_house") else Vector2(0, -26)
		Fx.burst(fx_parent, body_2d.global_position + height, &"crit" if crit else &"hit")
		Fx.damage_number(fx_parent, body_2d.global_position, damage, crit)
	Fx.shake(0.45 if crit else 0.22)
	Fx.hit_stop(CRIT_HIT_STOP_SEC if crit else HIT_STOP_SEC)
	Events.player_hit_landed.emit(body, damage, crit)
	return true
