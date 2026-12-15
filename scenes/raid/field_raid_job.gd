class_name FieldRaidJob
extends RefCounted
## v0.10 [RAID]: a raider that goes for your fields first. The RaidDirector gives it to
## some raiders of a wave (RaidRules.brief_raider -> Raider.field_job); the raider's
## _physics_process() calls tick() and, while it returns true, skips its usual
## "pick a target and fight" code.
##
## He walks to a crop spot the director hands out, winds up (the raider's own wind-up
## pose, RAID_STOMP_SEC) and stomps it flat (CropSpot.trample), up to
## RAID_FIELD_RAIDER_STOMPS plants. Then, or as soon as he is hurt, you (or your buddy)
## stand within RAID_FIELD_RAIDER_GIVE_UP_RANGE, or nothing is left to stomp, the job
## ends and he is an ordinary raider again. He stays a raider of his wave the whole
## time: the WaveDirector's counts and its `gone` rule are untouched.
## Steering is the Raider's own (_move_to).

var raider: Raider
var director: Node
var active: bool = true
var stomps: int = 0

var _spot: CropSpot = null
var _t: float = 0.0
var _hp: int = 0


func _init(p_raider: Raider, p_director: Node) -> void:
	raider = p_raider
	director = p_director
	_hp = raider.health.current_health if raider.health else 0


## The spot he is going for / stomping.
func get_spot() -> CropSpot:
	return _spot if is_instance_valid(_spot) else null


## Ends the job; the raider goes back to raiding (or is gone).
func stop() -> void:
	if not active:
		return
	active = false
	if _t > 0.0 and is_instance_valid(raider):
		raider._windup = 0.0
	_t = 0.0
	_spot = null
	if is_instance_valid(director):
		director.call(&"release_spot", raider)
	if is_instance_valid(raider) and raider.field_job == self:
		raider.field_job = null


## Raider._physics_process() calls this; true = "I am handling this raider".
func tick(delta: float) -> bool:
	if not active or not is_instance_valid(raider):
		return false
	if raider.state != Raider.State.ENTER and raider.state != Raider.State.FIGHT:
		stop()
		return false
	# Hurt, or you are in his face: he forgets the plants and fights.
	if raider.health.current_health < _hp or _someone_close():
		stop()
		return false
	if not RaidRules.spot_has(_spot, false):
		_t = 0.0
		raider._windup = 0.0
		_spot = director.call(&"claim_spot", raider, false) as CropSpot if is_instance_valid(director) else null
		if _spot == null:
			stop()
			return false
	if _t > 0.0:
		_stomp(delta)
	elif raider._move_to(_spot.global_position + Vector2(0, 6), raider.speed, 10.0):
		_t = GameConfig.RAID_STOMP_SEC
		raider._face(_spot.global_position)
	return true


func _stomp(delta: float) -> void:
	raider.velocity = Vector2.ZERO
	_t -= delta
	if _t > 0.0:
		raider._windup = _t  # CharacterLook shows the wind-up pose: that is the tell
		return
	raider._windup = 0.0
	raider._cooldown = maxf(raider._cooldown, 0.45)  # (a rising cooldown = the strike pose)
	Fx.pop(raider.sprite, 0.18)
	if _spot.trample(raider):
		stomps += 1
		Events.sfx_cue.emit(&"raid_stomp", _spot.global_position)
	if is_instance_valid(director):
		director.call(&"release_spot", raider)
	_spot = null
	if stomps >= GameConfig.RAID_FIELD_RAIDER_STOMPS:
		stop()


func _someone_close() -> bool:
	var tree := raider.get_tree()
	if tree == null:
		return false
	for group: StringName in [&"player", &"buddy"]:
		for node in tree.get_nodes_in_group(group):
			var body := node as Node2D
			if body == null or not body.visible or body.get("current_interior") != null:
				continue
			if body.has_method("is_knocked_out") and body.call("is_knocked_out"):
				continue
			if body.global_position.distance_to(raider.global_position) <= GameConfig.RAID_FIELD_RAIDER_GIVE_UP_RANGE:
				return true
	return false
