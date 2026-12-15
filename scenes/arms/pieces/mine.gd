class_name ArmsMine
extends ArmsTrap
## v0.10 [ARMS]: the Bomb-Shroom, a mine. At night the first enemy within its trigger
## radius lights the fuse (it blinks), and `fuse` seconds later it blows up:
## DefenseBase.explode() (Events.explosion with team RED, splash damage with falloff
## through Combat.try_hit_defense, the perk stat "trap_damage"). One use: the blast takes
## the piece away (and frees its place under the piece cap).
## Numbers: GameConfig.ARMS_PIECES.mine.

const BLAST_TINT := Color(1.0, 0.62, 0.3)

var _fuse_left: float = -1.0
var _blink: float = 0.0


func is_fuse_lit() -> bool:
	return _fuse_left >= 0.0


func _physics_process(delta: float) -> void:
	if _gone:
		return
	if not is_fuse_lit():
		super(delta)
		return
	_fuse_left -= delta
	_blink += delta
	sprite.modulate = Color(1.7, 1.2, 1.05) if fmod(_blink, 0.12) < 0.06 else Color.WHITE
	if _fuse_left <= 0.0:
		_explode()


func _spring(_victims: Array[Node2D]) -> void:
	_fuse_left = GameState.get_arms_stat(kind, &"fuse")
	_blink = 0.0
	Fx.pop(sprite, 0.25)
	Events.sfx_cue.emit(&"bomber_fuse", get_center())


func _explode() -> void:
	var center := get_center()
	var parent := fx_parent()
	var damage := maxi(1, roundi(GameState.get_arms_stat(kind, &"damage")))
	DefenseBase.explode(parent, center, GameState.get_arms_stat(kind, &"blast_radius"), damage,
		GameState.get_arms_stat(kind, &"knockback"), self, BLAST_TINT)
	on_snap()
