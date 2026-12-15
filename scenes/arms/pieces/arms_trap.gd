class_name ArmsTrap
extends ArmsPiece
## v0.10 [ARMS]: base of the ground traps (spike trap, bomb-shroom mine). A trap is not
## solid and cannot be hurt or targeted (it has no take_damage). At night it watches the
## `enemy` group: whoever steps within its radius (ground px around the footprint centre)
## springs it (_spring). Every snap uses one charge (`uses`, saved in the row as "u");
## a trap with none left is gone. A snap counts for the medals and goals:
##   Medals.bump("traps_sprung"), Events.progress_made(&"trap", 1), Events.trap_sprung.
## It is in the group `red_defense` so its knock-outs count as defense KOs (Medals).

const SCAN_SEC := 0.1

var uses: int = 0
## Snaps so far (tests read this).
var sprung_count: int = 0

var _scan_left: float = 0.0
var _cooldown: float = 0.0


func _setup() -> void:
	add_to_group(&"arms_trap")
	add_to_group(&"red_defense")
	uses = clampi(int(entry.get("u", get_max_uses())), 1, get_max_uses())
	_scan_left = SCAN_SEC


func get_max_uses() -> int:
	return maxi(1, int(GameState.get_arms_stat(kind, &"uses")))


func get_radius() -> float:
	return GameState.get_arms_stat(kind, &"radius")


func get_left_share() -> float:
	return float(uses) / float(get_max_uses())


func _physics_process(delta: float) -> void:
	if _gone:
		return
	_cooldown = maxf(0.0, _cooldown - delta)
	_scan_left -= delta
	if _scan_left > 0.0 or _cooldown > 0.0:
		return
	_scan_left = SCAN_SEC
	var victims := victims_within(get_radius())
	if not victims.is_empty():
		_spring(victims)


## Someone stepped on it. Subclasses do their thing and call on_snap() if it counted.
func _spring(_victims: Array[Node2D]) -> void:
	pass


## One charge used: counters, the cooldown; the last charge takes the trap away.
func on_snap() -> void:
	sprung_count += 1
	_cooldown = GameState.get_arms_stat(kind, &"cooldown")
	uses -= 1
	entry["u"] = uses
	var center := get_center()
	Fx.pop(sprite, 0.2)
	Events.trap_sprung.emit(kind, center)
	Events.progress_made.emit(&"trap", 1)
	Medals.bump("traps_sprung")
	if uses <= 0 and is_instance_valid(field):
		Fx.burst(fx_parent(), center, &"dust", Color.WHITE, 0.6)
		field.remove_piece(self)
