class_name ArmsSnare
extends Node
## v0.10 [ARMS]: slows enemies (the spike trap's limp) without touching their scripts.
## Child "Snare" of the ArmsField.
##
## How: every physics frame it looks at how far a slowed body moved since the last frame
## and takes a share of that step back (factor 0..1 of its speed). That works for anything
## that walks (raiders, the neighbor, minions, MEGA BLUE) whatever its steering code does,
## so PATH / RAID / RIVAL can rewrite those files freely. Jumps bigger than TELEPORT_PX
## (doors, respawns, KO launches) are never pulled back.

## A step longer than this in one frame is a teleport, not walking.
const TELEPORT_PX := 48.0

## Bodies slowed in total (tests read this).
var slows_started: int = 0

var _bodies: Dictionary = {}


## `body` walks at `factor` of its speed for `seconds` (the strongest slow wins).
func slow(body: Node2D, factor: float, seconds: float) -> void:
	if not _snareable(body) or seconds <= 0.0:
		return
	var id := body.get_instance_id()
	factor = clampf(factor, 0.0, 1.0)
	if not _bodies.has(id):
		slows_started += 1
		_bodies[id] = {"ref": weakref(body), "factor": factor, "left": seconds, "last": body.global_position}
		return
	var e: Dictionary = _bodies[id]
	e.factor = minf(e.factor, factor)
	e.left = maxf(e.left, seconds)


func is_slowed(body: Node) -> bool:
	return is_instance_valid(body) and _bodies.has(body.get_instance_id())


func release_all() -> void:
	_bodies.clear()


## Something that can be slowed right now: a standing, visible enemy.
static func _snareable(body: Node2D) -> bool:
	if body == null or not is_instance_valid(body) or not body.is_inside_tree() or not body.visible:
		return false
	if not body.is_in_group(&"enemy"):
		return false
	return not (body.has_method("is_knocked_out") and body.call("is_knocked_out"))


func _physics_process(delta: float) -> void:
	for id: int in _bodies.keys():
		var e: Dictionary = _bodies[id]
		var body := e.ref.get_ref() as Node2D
		e.left -= delta
		if e.left <= 0.0 or not _snareable(body):
			_bodies.erase(id)
			continue
		var step: Vector2 = body.global_position - e.last
		if step.length() <= TELEPORT_PX:
			body.global_position = e.last + step * e.factor
		e.last = body.global_position
