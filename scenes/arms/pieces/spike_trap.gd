class_name ArmsSpikeTrap
extends ArmsTrap
## v0.10 [ARMS]: the Spike Trap. It lies flat (drawn under whoever walks over it).
## Whoever steps on it at night gets spiked (Combat.try_hit_defense, the perk stat
## "trap_damage") and limps for a while (ArmsSnare.slow). One snap hits everyone standing
## on it and uses one charge; after the last charge the trap is gone.
## Numbers: GameConfig.ARMS_PIECES.spike_trap.

const TINT := Color(1.0, 0.9, 0.75)


func _setup() -> void:
	super()
	sprite.z_index = -1


func _spring(victims: Array[Node2D]) -> void:
	var damage := maxi(1, roundi(GameState.get_arms_stat(kind, &"damage")))
	var center := get_center()
	var hit := false
	for body in victims:
		if Combat.try_hit_defense(body, damage, self, center, 60.0):
			hit = true
			if is_instance_valid(field) and field.snare:
				field.snare.slow(body, GameState.get_arms_stat(kind, &"slow"), GameState.get_arms_stat(kind, &"slow_sec"))
	if not hit:
		return
	Fx.burst(fx_parent(), center + Vector2(0, -6), &"hit", TINT, 0.6)
	Events.sfx_cue.emit(&"arms_trap_snap", center)
	on_snap()
