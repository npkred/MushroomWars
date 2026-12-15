class_name RustlerJob
extends RefCounted
## v0.11 [RANCH] What a rustler does at night (the same pattern as RAID's ThiefJob): RanchArea
## spawns a blue minion (Helper, `summoned`) at the west edge of the meadow and gives it
## this as `night_job`; Helper._raid() calls tick() every physics frame.
##
##   GO     walk to the gate of the pen
##   BREAK  the tell: he rattles the gate for GameState.get_ranch_rustler_break_sec()
##   HOME   the animals are scared and he carries one off (or, if you only keep bees,
##          their honey) back to where he came from; slower while he carries
##   DONE   home (the animal is gone for good), or knocked out (RanchArea gives it back)
## Steering is the Helper's own (_move_to).

enum State { GO, BREAK, HOME, DONE }

const SACK := preload("res://assets/sprites/raid/hd/thief_sack.png")
const SACK_FULL := preload("res://assets/sprites/raid/hd/thief_sack_full.png")

var helper: Helper
var area: Node
var state: State = State.GO
## The saved dictionary of the animal he carries ({} = none).
var victim: Dictionary = {}
var gate: Vector2
var home: Vector2

var _t: float = 0.0
var _rattle: float = 0.0
var _tag: Sprite2D = null


func _init(p_helper: Helper, p_area: Node, p_gate: Vector2, p_home: Vector2) -> void:
	helper = p_helper
	area = p_area
	gate = p_gate
	home = p_home
	_show_sack()


func is_active() -> bool:
	return state != State.DONE and is_instance_valid(helper)


func is_carrying() -> bool:
	return not victim.is_empty()


## Ends the job (knocked out, dawn).
func stop() -> void:
	state = State.DONE
	if is_instance_valid(_tag):
		_tag.queue_free()
	_tag = null


func tick(delta: float) -> bool:
	if state == State.DONE or not is_instance_valid(helper):
		return false
	match state:
		State.GO:
			if helper._move_to(gate, GameConfig.RANCH_RUSTLER_SPEED, 10.0):
				state = State.BREAK
				_t = GameState.get_ranch_rustler_break_sec() * (float(area.get("timing_scale")) if is_instance_valid(area) else 1.0)
				helper._face(gate + Vector2(0, -20))
		State.BREAK:
			helper.velocity = Vector2.ZERO
			_t -= delta
			_rattle -= delta
			if _rattle <= 0.0:
				_rattle = 0.35
				Fx.pop(helper.sprite, 0.16)
				Fx.burst(helper.get_parent(), gate + Vector2(0, -22), &"wood", Color.WHITE, 0.4)
				Events.sfx_cue.emit(&"ranch_rattle", gate)
			if _t <= 0.0:
				victim = area.call(&"rustler_broke_in", self) if is_instance_valid(area) else {}
				_show_sack()
				state = State.HOME
		State.HOME:
			var speed := GameConfig.RANCH_RUSTLER_CARRY_SPEED if is_carrying() else GameConfig.RANCH_RUSTLER_SPEED
			if helper._move_to(home, speed, 14.0):
				state = State.DONE
				if is_instance_valid(area):
					area.call(&"rustler_got_home", self)
				helper._vanish()
	return true


func _show_sack() -> void:
	if not is_instance_valid(helper):
		return
	if not helper.is_node_ready():
		helper.ready.connect(_show_sack, CONNECT_ONE_SHOT)
		return
	var tex: Texture2D = SACK_FULL if is_carrying() else SACK
	var sack := helper.tool_sprite
	sack.texture = tex
	sack.scale = Vector2.ONE * 0.5
	sack.offset = Vector2(-tex.get_width() * 0.5, -tex.get_height())
	sack.position = Vector2(-17.0, 13.0)
	if is_carrying() and _tag == null:
		_tag = Sprite2D.new()
		_tag.name = "LootTag"
		_tag.texture = RanchCatalog.icon(StringName(victim.get("kind", "snail")))
		_tag.scale = Vector2.ONE * 0.4
		_tag.position = Vector2(0, -66)
		_tag.material = MayhemFx.unshaded_material(false)
		_tag.z_index = 4
		helper.add_child(_tag)
		var tween := _tag.create_tween().set_loops()
		tween.tween_property(_tag, "position:y", -72.0, 0.45).set_trans(Tween.TRANS_SINE)
		tween.tween_property(_tag, "position:y", -66.0, 0.45).set_trans(Tween.TRANS_SINE)
