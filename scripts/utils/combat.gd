class_name Combat
extends RefCounted
## Shared hit rules for every player attack (melee swings and arrows), so
## "what can be hit, and when" lives in one place.

## Physics layers a player attack can hit: enemy (3) + buildings (4).
const ATTACK_MASK := 4 | 8


## Tries to damage `body`. Returns true if it was a valid target that got hit.
## Rules: only the neighbor and his house can be hurt, and only at night.
static func try_hit(body: Node, damage: int, attacker: Node) -> bool:
	if body == null or body == attacker or not body.has_method("take_damage"):
		return false
	if not (body.is_in_group("enemy") or body.is_in_group("blue_house")):
		return false
	if not TimeManager.is_night():
		Events.show_message.emit("No fighting in daylight! Wait for the night.")
		return false
	body.take_damage(damage, attacker)
	return true
