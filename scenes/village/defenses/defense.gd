class_name DefenseBase
extends Node2D
## v0.7 [V2 DEFENSES]: base of the tower-defense buildings on DefenseSite* lots
## (Spore Turret, Spike Barricade, Puffball Mortar, Tesla Shroom).
##
## The BuildSite instantiates BuildingData.scene_path as its child "BuildingScene",
## then calls setup(site) and set_level(level) (again on every upgrade). The site
## keeps the HP, the solid footprint and the base sprite; a defense:
## - swaps the site's sprite/shadow/glow to its own per-level art (hd/<id>_lN.png),
## - only works at night and while the site is not wrecked (is_active()),
## - aims at `enemy` group bodies in range (ground distance, never knocked out),
## - hurts them through Combat.try_hit_defense() (no hit-stop, no shake, no
##   player score: a turret across the field is not your hit),
## - shows a faint range ring when you stand close at night (or while the build
##   menu of its lot is open) and small level pips on the ground.
## Numbers: GameConfig.DEFENSE_STATS through GameState.get_defense_stat().
## Sounds: Events.gun_fired / Events.sfx_cue only (audio.gd plays them).

const RING_COLOR := Color(1.0, 0.88, 0.5)
const MIN_RING_COLOR := Color(1.0, 0.45, 0.35)
const PIP_GOLD := Color(1.0, 0.82, 0.28)
const PIP_EMPTY := Color(0.18, 0.13, 0.1, 0.75)
const WRECK_TINT := Color(0.42, 0.38, 0.36)
## Explosions closer to you than this shake the screen (px).
const SHAKE_DIST := 560.0

## The lot this defense stands on (a BuildSite).
var site: BuildSite = null
var building_id: StringName = &""
var level: int = 0
## Range ring (ground px; 0 = none) and the dead zone inside it (mortar).
var ring_radius: float = 0.0
var ring_min_radius: float = 0.0

var _ground: Node2D = null
var _ring_alpha: float = 0.0
var _pip_alpha: float = 0.0
var _ring_phase: float = 0.0
var _menu_here: bool = false
var _smoke_left: float = 0.0
var _last_hp: int = -1
var _fresh: bool = false
var _player_ref: WeakRef = null


## Called by the BuildSite right after it added this scene.
func setup(p_site: BuildSite) -> void:
	site = p_site
	var data := site.get_building()
	building_id = data.id if data else &""
	_last_hp = site.hp
	# Built just now (the world is already running) or restored while loading?
	_fresh = site.get_parent() != null and site.get_parent().is_node_ready()
	Events.day_started.connect(_on_day_started)
	Events.night_started.connect(_on_night_started)
	Events.building_wrecked.connect(_on_building_wrecked)
	Events.building_repaired.connect(_on_building_repaired)
	Events.building_health_changed.connect(_on_building_health_changed)
	Events.open_build_menu_requested.connect(_on_build_menu_requested)
	Events.menu_visibility_changed.connect(_on_menu_visibility_changed)
	_ground = Node2D.new()
	_ground.name = "Ground"
	_ground.z_index = -2
	_ground.material = MayhemFx.unshaded_material(false)
	_ground.draw.connect(_draw_ground)
	add_child(_ground)
	_setup()


## Called by the BuildSite after setup() and on every upgrade.
func set_level(new_level: int) -> void:
	var old := level
	level = clampi(new_level, 1, 3)
	_apply_level()
	apply_base_art()
	if _ground:
		_ground.queue_redraw()
	if (old == 0 and _fresh) or (old > 0 and level > old):
		_celebrate()


## Works right now: night, built, not wrecked.
func is_active() -> bool:
	return site != null and TimeManager.is_night() and not site.is_wrecked()


## 0..1: how visible the range ring is right now.
func ring_alpha() -> float:
	return _ring_alpha


func is_wrecked() -> bool:
	return site != null and site.is_wrecked()


func stat(stat_name: StringName) -> float:
	return GameState.get_defense_stat(building_id, stat_name, maxi(level, 1))


## Where effects go (the YSort the lot lives in).
func fx_parent() -> Node:
	return site.get_parent() if site and site.get_parent() else self


func get_player() -> Node2D:
	var player: Node2D = _player_ref.get_ref() as Node2D if _player_ref else null
	if player == null or not player.is_inside_tree():
		player = get_tree().get_first_node_in_group(&"player") as Node2D
		_player_ref = weakref(player) if player else null
	return player


# --- Hooks for the defenses -------------------------------------------------------

func _setup() -> void:
	pass


## Stats/textures for `level` changed.
func _apply_level() -> void:
	pass


## The site's base sprite for the current level and state.
func base_texture_path() -> String:
	return DefenseArt.base_path(building_id, level)


## The site took a hit (amount > 0) or (wrecked) broke.
func _on_damaged(_amount: int) -> void:
	pass


func _on_wreck_changed(_wrecked: bool) -> void:
	pass


## Where the smoke of a wrecked defense comes out (local px).
func smoke_point() -> Vector2:
	return Vector2(0, -50)


# --- Targets -------------------------------------------------------------------------

static func ground_dist(a: Vector2, b: Vector2) -> float:
	return MayhemFx.ground_distance(a, b, GameConfig.DEFENSE_GROUND_SQUASH)


## An enemy we may shoot right now (night, visible, standing).
func is_valid_target(body: Node2D) -> bool:
	if body == null or not is_instance_valid(body) or not body.is_inside_tree() or not body.visible:
		return false
	if body.has_method("is_knocked_out") and body.call("is_knocked_out"):
		return false
	return Combat.can_hit_now(body, self)


## The nearest valid enemy whose feet are within [min_range, max_range] (ground px) of `center`.
func find_target(max_range: float, min_range: float = 0.0, center: Vector2 = Vector2.INF, skip: Array = []) -> Node2D:
	if center == Vector2.INF:
		center = global_position
	var best: Node2D = null
	var best_dist := INF
	for node in get_tree().get_nodes_in_group(&"enemy"):
		var body := node as Node2D
		if body == null or body in skip or not is_valid_target(body):
			continue
		var dist := ground_dist(center, body.global_position)
		if dist > max_range or dist < min_range or dist >= best_dist:
			continue
		best = body
		best_dist = dist
	return best


## Where `body` will be in `seconds` (CharacterBody2D velocity), for leading shots.
static func predict(body: Node2D, seconds: float) -> Vector2:
	var velocity := Vector2.ZERO
	if body is CharacterBody2D:
		velocity = (body as CharacterBody2D).velocity
	return body.global_position + velocity * seconds


## Splash damage of a defense (mortar shells, the turret's spore cannon): every
## valid enemy within `radius` (ground px) takes damage with falloff and a push
## away from the centre. Also the boom: Events.explosion, sparks, dust, a ground
## ring and a little shake if you are close. Returns how many got hit.
static func explode(parent: Node, at: Vector2, radius: float, damage: int, knockback: float, attacker: Node2D = null, tint: Color = Color(1.0, 0.82, 0.45)) -> int:
	if not is_instance_valid(parent):
		return 0
	Events.explosion.emit(at, radius, GameConfig.Team.RED)
	Fx.burst(parent, at + Vector2(0, -22), &"crit", Color.WHITE, 0.8)
	Fx.burst(parent, at + Vector2(0, -8), &"ground_dust", Color.WHITE, minf(1.4, radius / 70.0))
	Fx.burst(parent, at + Vector2(0, -16), &"debris", Color.WHITE, 0.6)
	MayhemFx.impact_flash(parent, at + Vector2(0, -26), radius * 1.7, tint, 0.26)
	Fx.ground_ring(parent, at, radius, Color(tint.r, tint.g, tint.b, 0.75), 0.4, 8.0)
	var tree := parent.get_tree()
	var player := tree.get_first_node_in_group(&"player") as Node2D
	if player:
		var dist := player.global_position.distance_to(at)
		if dist < SHAKE_DIST:
			Fx.shake(0.32 * (1.0 - 0.7 * dist / SHAKE_DIST))
	if not TimeManager.is_night():
		return 0
	var hits := 0
	for node in tree.get_nodes_in_group(&"enemy"):
		var body := node as Node2D
		if body == null or not body.visible:
			continue
		var dist := ground_dist(at, body.global_position)
		if dist > radius:
			continue
		var falloff := lerpf(1.0, 0.5, dist / radius)
		if Combat.try_hit_defense(body, maxi(1, roundi(damage * falloff)), attacker, at, knockback * falloff):
			hits += 1
	return hits


## Shake the screen a little if you stand near `at`.
func shake_near(amount: float, at: Vector2) -> void:
	var player := get_player()
	if player == null:
		return
	var dist := player.global_position.distance_to(at)
	if dist < SHAKE_DIST:
		Fx.shake(amount * (1.0 - 0.7 * dist / SHAKE_DIST))


# --- Art ---------------------------------------------------------------------------

## Puts this level's (and state's) base art on the site's sprite, shadow and glow.
func apply_base_art() -> void:
	if site == null or not is_instance_valid(site.sprite):
		return
	var path := base_texture_path()
	var tex := BuildingArt.load_tex(path)
	if tex == null:
		return
	BuildingArt.place(site.sprite, tex)
	BuildingArt.place_shadow(site.shadow, BuildingArt.load_tex(BuildingArt.variant(path, "_shadow")))
	# (A wrecked defense's lamps and spore tanks go dark.)
	var glow: Texture2D = null if is_wrecked() else BuildingArt.load_tex(BuildingArt.variant(path, "_glow"))
	BuildingArt.place_glow(site.glow, site.sprite, glow)


## Built or upgraded: a cue and a little bounce.
func _celebrate() -> void:
	Events.sfx_cue.emit(&"turret_build", global_position)
	for child in get_children():
		if child is Sprite2D and child.visible:
			Fx.pop(child as Sprite2D, 0.22)


# --- Ring and pips -----------------------------------------------------------------

func _process(delta: float) -> void:
	if site == null:
		return
	var player := get_player()
	var near := player != null and ground_dist(player.global_position, global_position) < GameConfig.DEFENSE_RING_SHOW_DIST
	var want_ring := 1.0 if ring_radius > 0.0 and (_menu_here or (near and TimeManager.is_night() and not is_wrecked())) else 0.0
	var want_pips := 1.0 if near or _menu_here else 0.55
	var old_ring := _ring_alpha
	var old_pips := _pip_alpha
	_ring_alpha = move_toward(_ring_alpha, want_ring, delta * 4.0)
	_pip_alpha = move_toward(_pip_alpha, want_pips, delta * 4.0)
	if _ring_alpha > 0.0:
		_ring_phase = fmod(_ring_phase + delta * 0.18, TAU)
	if _ring_alpha > 0.0 or old_ring != _ring_alpha or old_pips != _pip_alpha:
		_ground.modulate = MayhemFx.unlit(0.8)
		_ground.queue_redraw()
	if is_wrecked():
		_smoke_left -= delta
		if _smoke_left <= 0.0:
			_smoke_left = randf_range(0.35, 0.75)
			Fx.burst(fx_parent(), global_position + smoke_point(), &"poof", Color(0.28, 0.26, 0.25), 0.22)


func _draw_ground() -> void:
	var squash := GameConfig.DEFENSE_GROUND_SQUASH
	if ring_radius > 0.0 and _ring_alpha > 0.01:
		_ground.draw_set_transform(Vector2.ZERO, 0.0, Vector2(1.0, squash))
		_ground.draw_circle(Vector2.ZERO, ring_radius, Color(RING_COLOR, 0.07 * _ring_alpha))
		MayhemFx.draw_dashed_ring(_ground, ring_radius, Color(RING_COLOR, 0.6 * _ring_alpha), 3.0, 56, _ring_phase)
		if ring_min_radius > 0.0:
			MayhemFx.draw_dashed_ring(_ground, ring_min_radius, Color(MIN_RING_COLOR, 0.45 * _ring_alpha), 2.0, 20, -_ring_phase)
		_ground.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	if level <= 0 or _pip_alpha <= 0.01:
		return
	var data := site.get_building() if site else null
	var max_level := data.max_level if data else 3
	for i in max_level:
		var center := Vector2((i - (max_level - 1) * 0.5) * 12.0, 12.0)
		var diamond := PackedVector2Array([center + Vector2(0, -4.5), center + Vector2(5, 0), center + Vector2(0, 4.5), center + Vector2(-5, 0)])
		_ground.draw_colored_polygon(diamond, Color(0.1, 0.07, 0.05, 0.55 * _pip_alpha))
		var inner := PackedVector2Array([center + Vector2(0, -3), center + Vector2(3.4, 0), center + Vector2(0, 3), center + Vector2(-3.4, 0)])
		_ground.draw_colored_polygon(inner, Color(PIP_GOLD if i < level else PIP_EMPTY, _pip_alpha))


# --- Events ------------------------------------------------------------------------

func _is_mine(id: String) -> bool:
	return site != null and id == site.site_id


func _on_building_health_changed(id: String, current: int, _maximum: int) -> void:
	if not _is_mine(id):
		return
	var lost := _last_hp - current if _last_hp >= 0 else 0
	_last_hp = current
	if lost > 0:
		_on_damaged(lost)
	# (The lot may restyle its own sprite on hits: keep ours on top.)
	apply_base_art.call_deferred()


func _on_building_wrecked(id: String) -> void:
	if not _is_mine(id):
		return
	Fx.burst(fx_parent(), global_position + smoke_point(), &"poof", Color(0.3, 0.28, 0.27), 0.8)
	Fx.burst(fx_parent(), global_position + smoke_point(), &"embers", Color.WHITE, 0.8)
	_on_wreck_changed(true)
	apply_base_art.call_deferred()


func _on_building_repaired(id: String) -> void:
	if not _is_mine(id):
		return
	_on_wreck_changed(false)
	apply_base_art()


func _on_day_started(_day: int) -> void:
	_last_hp = site.hp if site else -1
	_on_wreck_changed(is_wrecked())
	apply_base_art()


func _on_night_started(_day: int) -> void:
	_last_hp = site.hp if site else -1


func _on_build_menu_requested(id: String) -> void:
	_menu_here = _is_mine(id)


func _on_menu_visibility_changed(menu_open: bool) -> void:
	if not menu_open:
		_menu_here = false
