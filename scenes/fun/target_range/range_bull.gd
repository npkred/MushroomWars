extends StaticBody2D
## v0.7 F1: the small "bull" body in the middle of a pop-up target, a few px in
## front of the main body, so a centred shot hits it first: BULLSEYE.

var target: Node = null
var extra_height: float = 0.0


func take_damage(_amount: int, _attacker: Node = null) -> void:
	if is_instance_valid(target):
		target.call("register_hit", true)


func get_extra_height() -> float:
	return extra_height
