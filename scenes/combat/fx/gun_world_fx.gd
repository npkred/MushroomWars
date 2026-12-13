class_name GunWorldFx
extends Node2D
## v0.7 (G1 Guns): world-level gun effects, one per world (group "gun_world_fx").
## - Draws an explosion (GunFx.explosion) for EVERY Events.explosion, whoever
##   emitted it (rockets, bombers, mortars, barrels): emit the event, don't draw.
## - Shell casings: a small pool of sprites that fly out of the gun, bounce on the
##   ground a couple of times, lie there and fade (GameConfig.GUN_CASINGS_MAX at
##   most; the oldest is recycled). One script updates them all (SMG/minigun
##   spit out 15-20 a second). Emits Events.sfx_cue(&"shell_drop") on the first
##   bounce (rate-limited).
## It is y-sorted together with its parent's children (y_sort_enabled), so a
## casing lying in front of a house is drawn in front of it.
## Created on demand with GunWorldFx.ensure(parent) (the player does it in _ready,
## explosive bullets too).

const TEX_CASING := preload("res://assets/sprites/weapons/hd/fx/casing.png")
const TEX_SHELL := preload("res://assets/sprites/weapons/hd/fx/shell.png")
const GRAVITY := 980.0
## Seconds between two shell_drop cues.
const DROP_CUE_SEC := 0.09

var _casings: Array[Dictionary] = []
var _next: int = 0
var _drop_cue_left: float = 0.0


## The world's GunWorldFx (created under `parent` if there is none yet).
static func ensure(parent: Node) -> GunWorldFx:
	if not is_instance_valid(parent) or not parent.is_inside_tree():
		return null
	var existing := parent.get_tree().get_first_node_in_group(&"gun_world_fx") as GunWorldFx
	if existing:
		return existing
	var fx := GunWorldFx.new()
	fx.name = "GunWorldFx"
	parent.add_child(fx)
	return fx


func _ready() -> void:
	add_to_group(&"gun_world_fx")
	y_sort_enabled = true
	Events.explosion.connect(_on_explosion)


func _exit_tree() -> void:
	GunFx.clear_caches()
	_own_blasts.clear()


## Spots of explosions whose sender draws its own blast (bombers, dropped bombs:
## bomb_blast.gd). Their Events.explosion still shakes and sounds, but isn't
## drawn twice.
static var _own_blasts: Array[Vector2] = []


## Call right before Events.explosion.emit(at, ...) if you draw the blast yourself.
static func own_blast(at: Vector2) -> void:
	if _own_blasts.size() > 16:  # nobody listening (no GunWorldFx yet)
		_own_blasts.clear()
	_own_blasts.append(at)


func _on_explosion(world_position: Vector2, radius: float, _team: int) -> void:
	var own := _own_blasts.find(world_position)
	if own >= 0:
		_own_blasts.remove_at(own)
		return
	GunFx.explosion(get_parent(), world_position, radius)


## Throws a casing out of a gun. `from` = the ejection port (world), `ground_y` =
## the floor line under the shooter, `side` = -1/1 (the way it flies sideways).
func eject(from: Vector2, ground_y: float, side: float, shell: bool) -> void:
	var slot := _take_slot()
	var root: Node2D = slot.root
	var sprite: Sprite2D = slot.sprite
	sprite.texture = TEX_SHELL if shell else TEX_CASING
	sprite.modulate = Color.WHITE
	root.visible = true
	var height := maxf(2.0, ground_y - from.y)
	slot.pos = Vector2(from.x, ground_y + GunFx.rand_range(-2.0, 5.0))
	slot.h = height
	slot.vel = Vector2(side * GunFx.rand_range(45.0, 95.0), GunFx.rand_range(-14.0, 22.0))
	slot.vz = GunFx.rand_range(150.0, 230.0)
	slot.spin = side * GunFx.rand_range(14.0, 26.0)
	slot.angle = GunFx.rand01() * TAU
	slot.bounces = 0
	slot.rest = 0.0
	slot.active = true
	root.global_position = slot.pos
	sprite.position = Vector2(0, -slot.h)
	sprite.rotation = slot.angle
	set_process(true)


func active_count() -> int:
	var n := 0
	for c in _casings:
		if c.active:
			n += 1
	return n


func _take_slot() -> Dictionary:
	for c in _casings:
		if not c.active:
			return c
	if _casings.size() < GameConfig.GUN_CASINGS_MAX:
		var root := Node2D.new()
		var sprite := Sprite2D.new()
		sprite.scale = Vector2(0.5, 0.5)
		root.add_child(sprite)
		add_child(root)
		var slot := {"root": root, "sprite": sprite, "active": false}
		_casings.append(slot)
		return slot
	# Full: recycle the oldest.
	_next = (_next + 1) % _casings.size()
	return _casings[_next]


func _process(delta: float) -> void:
	_drop_cue_left = maxf(0.0, _drop_cue_left - delta)
	var any := false
	for c in _casings:
		if not c.active:
			continue
		any = true
		var root: Node2D = c.root
		var sprite: Sprite2D = c.sprite
		if c.bounces < 3:
			c.vz -= GRAVITY * delta
			c.h += c.vz * delta
			c.pos += c.vel * delta
			c.angle += c.spin * delta
			if c.h <= 0.0:
				c.h = 0.0
				c.bounces += 1
				c.vz = -c.vz * 0.38
				c.vel *= 0.5
				c.spin *= 0.45
				if c.bounces == 1 and _drop_cue_left <= 0.0:
					_drop_cue_left = DROP_CUE_SEC
					Events.sfx_cue.emit(&"shell_drop", c.pos)
				if c.vz < 40.0:
					c.bounces = 3
					# Lie flat-ish on the ground.
					c.angle = snappedf(c.angle, PI) + GunFx.rand_range(-0.35, 0.35)
			root.global_position = c.pos
			sprite.position = Vector2(0, -c.h)
			sprite.rotation = c.angle
		else:
			c.rest += delta
			var life: float = GameConfig.GUN_CASING_LIFE_SEC
			if c.rest > life:
				sprite.modulate.a = clampf(1.0 - (c.rest - life) / 0.5, 0.0, 1.0)
				if c.rest > life + 0.5:
					c.active = false
					root.visible = false
	if not any:
		set_process(false)
