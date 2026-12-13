class_name VillageGun
extends RefCounted
## A gun in the hands of one of your villagers (militia from the Armory) or a
## Guard Hut guard (Lv 2+). Numbers: GameConfig.VILLAGER_GUNS via
## GameState.get_villager_gun(). Fires RED bullets (Bullet.spawn) and announces
## each shot with Events.gun_fired (sounds/flash are the listeners' job).
## Bursty guns (smg) fire `burst` shots, then pause `burst_pause` seconds.

const GUN_DIR := "res://assets/sprites/weapons/hd/guns/"
## Bullet push (small: villagers' bullets nudge, the player's guns shove).
const KNOCKBACK := 60.0
## Muzzle height above the feet line (bullets fly at feet level, drawn higher).
const MUZZLE := Vector2(16, -2)

var id: StringName = &""
var _cooldown: float = 0.0
var _burst_left: int = 0


func _init(p_id: StringName = &"") -> void:
	id = p_id


func is_armed() -> bool:
	return id != &"" and not stats().is_empty()


func stats() -> Dictionary:
	return GameState.get_villager_gun(id)


func get_range() -> float:
	return float(stats().get("range", 300.0))


## Counts the cooldown down; call every physics frame.
func tick(delta: float) -> void:
	_cooldown = maxf(0.0, _cooldown - delta)


func can_fire() -> bool:
	return is_armed() and _cooldown <= 0.0


## Seconds until the next shot may go (CharacterLook reads a rising _cooldown
## as "just attacked": shooters mirror this into their own _cooldown).
func get_cooldown() -> float:
	return _cooldown


## Shoots once at `target` from `shooter` (bullets go into `parent`).
func fire(shooter: Node2D, parent: Node, target: Node2D) -> void:
	if not can_fire() or not is_instance_valid(target):
		return
	var s := stats()
	var aim := target.global_position - shooter.global_position
	var side := -1.0 if aim.x < 0.0 else 1.0
	var from := shooter.global_position + Vector2(MUZZLE.x * side, MUZZLE.y)
	var spread := deg_to_rad(float(s.get("spread", 4.0)))
	var dir := (target.global_position - from).normalized().rotated(randf_range(-spread, spread))
	Bullet.spawn(parent, shooter, from, dir, int(s.get("damage", 5)), GameConfig.Team.RED, {
		"speed": float(s.get("speed", 1100.0)),
		"range": get_range() + 40.0,
		"knockback": KNOCKBACK,
		"kind": &"bullet",
		"weapon_id": id,
	})
	Events.gun_fired.emit(id, from, GameConfig.Team.RED)
	var burst := int(s.get("burst", 1))
	if burst > 1:
		if _burst_left <= 0:
			_burst_left = burst
		_burst_left -= 1
	_cooldown = float(s.get("cooldown", 0.8))
	if burst > 1 and _burst_left <= 0:
		_cooldown += float(s.get("burst_pause", 0.0))


## The gun's art (2x, pointing right, grip at the left), or null.
static func texture(gun_id: StringName) -> Texture2D:
	if gun_id == &"":
		return null
	var path := GUN_DIR + String(gun_id) + ".png"
	return load(path) as Texture2D if ResourceLoader.exists(path) else null
