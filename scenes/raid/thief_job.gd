class_name ThiefJob
extends RefCounted
## v0.10 [RAID]: what a field thief does at night. The RaidDirector spawns a blue minion
## (Helper, `summoned`) at the neighbor's door and gives it this as `night_job`;
## Helper._raid() calls tick() every physics frame, and while tick() returns true the
## minion does nothing else (no house raid, no fighting).
##
##   GO    sneak to a crop spot the director hands out (blooms for a thief, any plant
##         for a stomper; one raider per spot)
##   WORK  the tell: he bends over it (RAID_THIEF_PICK_SEC) / hops on it (RAID_STOMP_SEC),
##         then CropSpot.steal_bloom() or trample()
##   HOME  after RAID_THIEF_BLOOMS blooms / RAID_STOMPER_PLANTS plants (or when nothing
##         is left) he carries the sack to GameConfig.RAID_THIEF_HOME and is gone
##   DONE  home, or knocked out (the director drops his loot as a FlowerBundle)
##
## A thief who finds no blooms tramples instead. He carries a sack (the minion's tool
## sprite); a little bundle bobs over his head once flowers are in it.
## Steering is the Helper's own (_move_to): nothing here moves him by hand.

enum State { GO, WORK, HOME, DONE }

const SACK := preload("res://assets/sprites/raid/hd/thief_sack.png")
const SACK_FULL := preload("res://assets/sprites/raid/hd/thief_sack_full.png")
const BUNDLE := preload("res://assets/sprites/raid/hd/flower_bundle.png")
## How often (s) he looks for a new spot when he has none.
const THINK_SEC := 0.4

var helper: Helper
var director: Node
## Tramples instead of stealing.
var stomper: bool = false
var state: State = State.GO
## Flowers in the sack.
var carried: int = 0
## Blooms picked / plants stomped so far.
var done: int = 0

var _spot: CropSpot = null
var _t: float = 0.0
var _think: float = 0.0
var _hop: float = 0.0
var _tag: Sprite2D = null


func _init(p_helper: Helper, p_director: Node, p_stomper: bool) -> void:
	helper = p_helper
	director = p_director
	stomper = p_stomper
	_show_sack()


## Still out there (not home, not knocked out).
func is_active() -> bool:
	return state != State.DONE and is_instance_valid(helper)


## The spot he is going for / working on.
func get_spot() -> CropSpot:
	return _spot if is_instance_valid(_spot) else null


## Ends the job (knocked out, dawn): he will not steal anything any more.
func stop() -> void:
	state = State.DONE
	_spot = null
	if is_instance_valid(_tag):
		_tag.queue_free()
	_tag = null


## Helper._raid() calls this; true = "I am handling this minion".
func tick(delta: float) -> bool:
	if state == State.DONE or not is_instance_valid(helper):
		return false
	match state:
		State.GO:
			_go(delta)
		State.WORK:
			_work(delta)
		State.HOME:
			_go_home()
	return true


func _go(delta: float) -> void:
	if not RaidRules.spot_has(_spot, not stomper):
		_spot = null
		helper.velocity = Vector2.ZERO
		_think -= delta
		if _think > 0.0:
			return
		_think = THINK_SEC
		_spot = _ask_for_spot()
		if _spot == null:
			state = State.HOME
			return
	if helper._move_to(_spot.global_position + Vector2(0, 6), GameConfig.RAID_THIEF_SPEED, 8.0):
		state = State.WORK
		_t = GameConfig.RAID_STOMP_SEC if stomper else GameConfig.RAID_THIEF_PICK_SEC
		_hop = 0.0
		helper._face(_spot.global_position)


func _ask_for_spot() -> CropSpot:
	if not is_instance_valid(director):
		return null
	var spot := director.call(&"claim_spot", helper, not stomper, true) as CropSpot
	if spot == null and not stomper and carried == 0:
		# Nothing blooms: he stomps something instead of going home empty-handed.
		stomper = true
		spot = director.call(&"claim_spot", helper, false, true) as CropSpot
	return spot


func _work(delta: float) -> void:
	helper.velocity = Vector2.ZERO
	if not RaidRules.spot_has(_spot, not stomper):
		state = State.GO  # someone else got it first (you harvested it!)
		_think = 0.0
		return
	_t -= delta
	_hop -= delta
	if _hop <= 0.0:
		# The tell: he keeps bobbing over the plant.
		_hop = 0.3
		Fx.pop(helper.sprite, 0.22 if stomper else 0.12)
		if stomper:
			Fx.burst(helper.get_parent(), helper.global_position, &"dust", Color(0.75, 0.6, 0.45), 0.3)
	if _t > 0.0:
		return
	if stomper:
		if _spot.trample(helper):
			done += 1
			Events.sfx_cue.emit(&"raid_stomp", _spot.global_position)
	else:
		var got := _spot.steal_bloom(helper)
		if got > 0:
			carried += got
			done += 1
			Events.sfx_cue.emit(&"raid_thief_pick", _spot.global_position)
			Fx.float_text(helper.get_parent(), _spot.global_position, tr("-%d flowers!") % got, Color(1.0, 0.5, 0.5))
			_show_sack()
	helper._swing_tool()
	if is_instance_valid(director):
		director.call(&"release_spot", helper)
	_spot = null
	_think = 0.0
	var limit := GameConfig.RAID_STOMPER_PLANTS if stomper else GameConfig.RAID_THIEF_BLOOMS
	state = State.HOME if done >= limit else State.GO


func _go_home() -> void:
	var speed := GameConfig.RAID_THIEF_CARRY_SPEED if carried > 0 else GameConfig.RAID_THIEF_SPEED
	if not helper._move_to(GameConfig.RAID_THIEF_HOME, speed, 14.0):
		return
	state = State.DONE
	if is_instance_valid(director):
		director.call(&"thief_got_home", self)
	helper._vanish()


## The sack on his back (the minion's tool sprite), fat once flowers are in it, and the
## bundle over his head so you can tell who carries your flowers.
func _show_sack() -> void:
	if not is_instance_valid(helper):
		return
	if not helper.is_node_ready():
		helper.ready.connect(_show_sack, CONNECT_ONE_SHOT)
		return
	var tex: Texture2D = SACK_FULL if carried > 0 else SACK
	var sack := helper.tool_sprite
	sack.texture = tex
	sack.scale = Vector2.ONE * 0.5
	sack.offset = Vector2(-tex.get_width() * 0.5, -tex.get_height())
	sack.position = Vector2(-17.0, 13.0)
	if carried > 0 and _tag == null:
		_tag = Sprite2D.new()
		_tag.name = "LootTag"
		_tag.texture = BUNDLE
		_tag.scale = Vector2.ONE * 0.3
		_tag.position = Vector2(0, -66)
		_tag.material = MayhemFx.unshaded_material(false)
		_tag.z_index = 4
		helper.add_child(_tag)
		var tween := _tag.create_tween().set_loops()
		tween.tween_property(_tag, "position:y", -72.0, 0.45).set_trans(Tween.TRANS_SINE)
		tween.tween_property(_tag, "position:y", -66.0, 0.45).set_trans(Tween.TRANS_SINE)
