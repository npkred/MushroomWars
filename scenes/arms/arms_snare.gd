class_name ArmsSnare
extends Node
## v0.10 [ARMS]: slows and holds enemies (spike traps, sticky traps, the guard snail's
## slime) without touching their scripts. Child "Snare" of the ArmsField, group
## `arms_snare`.
##
## How: every physics frame it looks at how far a snared body moved since the last frame
## and takes a share of that step back (slow = factor 0..1 of its speed; hold = pinned to
## where it was caught). That works for anything that walks (raiders, the neighbor,
## minions, MEGA BLUE) whatever its steering code does, so PATH / RAID / RIVAL can rewrite
## those files freely. Jumps bigger than TELEPORT_PX (doors, respawns, KO launches) are
## never pulled back.
##
## Slime puddles are `zones`: circles on the ground (ground distance, like the range
## rings) that slow every enemy inside while they last.

## A step longer than this in one frame is a teleport, not walking.
const TELEPORT_PX := 48.0
const ZONE_SCAN_SEC := 0.1
## Goo splashes on a held body, every this many seconds.
const GOO_FX_SEC := 0.35
const GOO_COLOR := Color(0.78, 0.95, 0.3)

## Bodies caught / slowed in total (tests read these).
var holds_started: int = 0
var slows_started: int = 0

var _bodies: Dictionary = {}
var _zones: Array[Dictionary] = []
var _scan_left: float = 0.0


func _ready() -> void:
	add_to_group(&"arms_snare")


## The snare of the world `from` is in (null in scenes without an ArmsField).
static func find(from: Node) -> ArmsSnare:
	if from == null or not from.is_inside_tree():
		return null
	return from.get_tree().get_first_node_in_group(&"arms_snare") as ArmsSnare


## `body` walks at `factor` of its speed for `seconds` (the strongest slow wins).
func slow(body: Node2D, factor: float, seconds: float) -> void:
	if not _snareable(body) or seconds <= 0.0:
		return
	var e := _entry(body)
	factor = clampf(factor, 0.0, 1.0)
	if e.slow_left <= 0.0:
		slows_started += 1
		e.slow = factor
	else:
		e.slow = minf(e.slow, factor)
	e.slow_left = maxf(e.slow_left, seconds)


## Pins `body` where it stands for `seconds`. False if it can't be caught right now
## (already held, or caught less than ARMS_SNARE_IMMUNE_SEC ago). A boss only stays
## ARMS_BOSS_HOLD_MULT of the time.
func hold(body: Node2D, seconds: float) -> bool:
	if not _snareable(body) or seconds <= 0.0:
		return false
	var e := _entry(body)
	if e.hold_left > 0.0 or e.immune_left > 0.0:
		return false
	if is_boss(body):
		seconds *= GameConfig.ARMS_BOSS_HOLD_MULT
	e.hold_left = seconds
	e.immune_left = seconds + GameConfig.ARMS_SNARE_IMMUNE_SEC
	e.anchor = body.global_position
	e.fx_left = 0.0
	holds_started += 1
	return true


func is_held(body: Node) -> bool:
	var e: Dictionary = _bodies.get(body.get_instance_id(), {}) if is_instance_valid(body) else {}
	return not e.is_empty() and e.hold_left > 0.0


func is_slowed(body: Node) -> bool:
	return get_factor(body) < 1.0


## 1 = free, 0 = held, in between = slowed.
func get_factor(body: Node) -> float:
	var e: Dictionary = _bodies.get(body.get_instance_id(), {}) if is_instance_valid(body) else {}
	if e.is_empty():
		return 1.0
	if e.hold_left > 0.0:
		return 0.0
	return e.slow if e.slow_left > 0.0 else 1.0


## Lets `body` go (dawn, tests).
func release(body: Node) -> void:
	if is_instance_valid(body):
		_bodies.erase(body.get_instance_id())


func release_all() -> void:
	_bodies.clear()
	_zones.clear()


## A slowing puddle on the ground for `seconds` (the snail's slime).
func add_zone(at: Vector2, radius: float, factor: float, seconds: float) -> void:
	_zones.append({"at": at, "radius": radius, "factor": clampf(factor, 0.0, 1.0), "left": seconds})


func zone_count() -> int:
	return _zones.size()


static func is_boss(body: Node) -> bool:
	return body != null and body.has_method("is_boss") and bool(body.call("is_boss"))


## Something a trap may catch right now: a standing, visible enemy.
static func _snareable(body: Node2D) -> bool:
	if body == null or not is_instance_valid(body) or not body.is_inside_tree() or not body.visible:
		return false
	if not body.is_in_group(&"enemy"):
		return false
	return not (body.has_method("is_knocked_out") and body.call("is_knocked_out"))


func _entry(body: Node2D) -> Dictionary:
	var id := body.get_instance_id()
	if not _bodies.has(id):
		_bodies[id] = {"ref": weakref(body), "slow": 1.0, "slow_left": 0.0, "hold_left": 0.0, "immune_left": 0.0,
			"anchor": body.global_position, "last": body.global_position, "fx_left": 0.0}
	return _bodies[id]


func _physics_process(delta: float) -> void:
	_tick_zones(delta)
	for id: int in _bodies.keys():
		var e: Dictionary = _bodies[id]
		var body := e.ref.get_ref() as Node2D
		if not _snareable(body):
			_bodies.erase(id)
			continue
		e.slow_left = maxf(0.0, e.slow_left - delta)
		e.immune_left = maxf(0.0, e.immune_left - delta)
		var pos := body.global_position
		var step: Vector2 = pos - e.last
		if step.length() > TELEPORT_PX:
			e.hold_left = 0.0
		elif e.hold_left > 0.0:
			e.hold_left -= delta
			body.global_position = e.anchor
			e.fx_left -= delta
			if e.fx_left <= 0.0:
				e.fx_left = GOO_FX_SEC
				Fx.burst(body.get_parent(), e.anchor + Vector2(0, -4), &"water", GOO_COLOR, 0.5)
		elif e.slow_left > 0.0:
			body.global_position = e.last + step * e.slow
		e.last = body.global_position
		if e.hold_left <= 0.0 and e.slow_left <= 0.0 and e.immune_left <= 0.0:
			_bodies.erase(id)


func _tick_zones(delta: float) -> void:
	if _zones.is_empty():
		return
	for i in range(_zones.size() - 1, -1, -1):
		_zones[i].left -= delta
		if _zones[i].left <= 0.0:
			_zones.remove_at(i)
	_scan_left -= delta
	if _scan_left > 0.0:
		return
	_scan_left = ZONE_SCAN_SEC
	for node in get_tree().get_nodes_in_group(&"enemy"):
		var body := node as Node2D
		if not _snareable(body):
			continue
		var best := 1.0
		for zone in _zones:
			if MayhemFx.ground_distance(zone.at, body.global_position, GameConfig.DEFENSE_GROUND_SQUASH) <= zone.radius:
				best = minf(best, zone.factor)
		if best < 1.0:
			slow(body, best, ZONE_SCAN_SEC * 2.5)
