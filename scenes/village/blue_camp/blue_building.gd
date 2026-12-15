class_name BlueBuilding
extends Node2D
## v0.10 [RAID]: one building of the neighbor's village that you can wreck: a hut
## (BlueCamp/Hut1..7) or the Spore Sentry (Lv2Sentry, which also shoots: BlueSentry).
## BlueCamp decides when it stands (a hut per minion, the sentry by his village level)
## and tells it his village level (bigger, meaner art: `<art>_lv<N>.png`).
##
## At night your attacks hurt it: it is in the `blue_building` group, which
## Combat.can_hit() accepts like the blue house (hit rules stay in Combat; BLUE bullets
## fly through it). Damage shows as cracks, smoke, fire and an HP bar, like your own
## buildings. 0 HP = wrecked: ruin art, no longer solid (Events.nav_changed), loot
## (GameState.get_blue_wreck_coins / _wood / _score), Medals "blue_buildings_wrecked",
## progress_made(&"wreck_blue") and Events.blue_building_wrecked. A wrecked building
## stays a ruin until GameState.is_blue_building_down(building_id) turns false
## (GameConfig.RAID_REBUILD_DAWNS dawns later); dents are repaired every dawn.
## building_id = the node name: it is a key in the save (GameState "raid" extras), so
## never rename these nodes.

const ART_DIR := "res://assets/sprites/village/hd/"
const DAMAGE_SHADER := preload("res://scenes/village/build_site/building_damage.gdshader")
const NOISE_TEX := preload("res://assets/sprites/fx/noise.png")
const GROUND_SHADOW := preload("res://scenes/buildings/common/ground_shadow.gd")
const NIGHT_GLOW := preload("res://scenes/buildings/common/night_glow.gd")
const BAR_SIZE := Vector2(52, 7)
## kind -> art file name (hd/<name>.png; `<name>_lv<N>.png` from blue village level N;
## `<name>_ruin.png` when wrecked; `_shadow` / `_glow` next to each).
const ART := {&"hut": "hut_blue", &"sentry": "blue_sentry"}
const DISPLAY_NAMES := {&"hut": "hut", &"sentry": "Spore Sentry"}  # i18n-text

@export var kind: StringName = &"hut"
## Solid footprint.
@export var footprint: Vector2 = Vector2(70, 24)

var building_id: String = ""
var hp: int = 0
## His village level, as far as this building's art and HP go.
var level: int = 1

var sprite: Sprite2D
var shadow: Sprite2D
var glow: Sprite2D
var body: StaticBody2D
var light: PointLight2D
var hp_bar: ProgressBar

var _standing: bool = false
var _wrecked: bool = false
var _art_path: String = ""
var _rect: RectangleShape2D
var _shape: CollisionShape2D
var _damage_mat: ShaderMaterial
var _damage_level: float = 0.0
var _smoke: CPUParticles2D
var _fire: CPUParticles2D
var _bar_fill: StyleBoxFlat


func _ready() -> void:
	building_id = String(name)
	_ensure_nodes()
	_make_damage_nodes()
	level = clampi(GameState.get_blue_village_level(), 1, GameConfig.VILLAGE_MAX_LEVEL)
	_wrecked = GameState.is_blue_building_down(building_id)
	hp = get_max_hp()
	_show_art()
	_refresh_solid()
	_refresh_damage_look()


# --- What BlueCamp tells it -------------------------------------------------------

## Shown and solid (a hut whose minion was hired, a defense his village level allows).
## Returns true if that changed.
func set_standing(on: bool) -> bool:
	if on == _standing and visible == on:
		return false
	_standing = on
	visible = on
	_refresh_solid()
	_refresh_damage_look()
	return true


## His village level: the art and the max HP follow it.
func set_village_level(p_level: int) -> void:
	p_level = clampi(p_level, 1, GameConfig.VILLAGE_MAX_LEVEL)
	if p_level == level:
		return
	var grew := p_level > level
	level = p_level
	if not _wrecked:
		hp = get_max_hp() if grew else mini(hp, get_max_hp())
	_show_art()
	_refresh_damage_look()


## Catches up with the saved state (a loaded game, dawn): wrecked or standing, HP.
## animate = show the rebuild (dawn). Returns true if it changed between ruin and building.
func sync_state(animate: bool = false) -> bool:
	var down := GameState.is_blue_building_down(building_id)
	var changed := down != _wrecked
	_wrecked = down
	if _wrecked:
		hp = 0
	else:
		var saved = GameState.get_blue_building_damage().get(building_id)
		hp = clampi(int(saved), 1, get_max_hp()) if saved != null else get_max_hp()
	if changed:
		_show_art()
		_refresh_solid()
		if not _wrecked:
			Events.blue_building_rebuilt.emit(building_id, kind)
			if animate and _standing:
				_show_rebuilt()
	_refresh_damage_look()
	return changed


## Dawn: last night's dents are gone; a ruin whose time is up stands again.
func repair_at_dawn(animate: bool) -> bool:
	GameState.get_blue_building_damage().erase(building_id)
	return sync_state(animate)


# --- Questions --------------------------------------------------------------------

func is_standing() -> bool:
	return _standing


func is_wrecked() -> bool:
	return _wrecked


## Standing and not a ruin (a working hut houses its minion, a working sentry shoots).
func is_working() -> bool:
	return _standing and not _wrecked


func get_max_hp() -> int:
	return GameState.get_blue_building_max_hp(kind, level)


func get_display_name() -> String:
	return DISPLAY_NAMES.get(kind, "building")


## Height of the shown art in world px (bars, smoke).
func get_top() -> float:
	if sprite == null or sprite.texture == null:
		return 60.0
	return -sprite.offset.y * absf(sprite.scale.y)


## Combat: sparks and damage numbers belong this much higher than at a character.
func get_extra_height() -> float:
	return clampf(get_top() * 0.3, 10.0, 40.0)


## 0 intact, 0.55 cracked, 1 burning (tests and other scripts).
func get_damage_look() -> float:
	return _damage_level


## The solid footprint in world space.
func get_footprint_rect() -> Rect2:
	var size := _rect.size if _rect else footprint
	var centre := global_position + (_shape.position if _shape else Vector2(0, -8))
	return Rect2(centre - size * 0.5, size)


# --- Damage -----------------------------------------------------------------------

## Your side's hits (Combat.try_hit and friends; night only, decided there).
func take_damage(amount: int, attacker: Node = null) -> void:
	if not is_working() or amount <= 0:
		return
	hp = maxi(0, hp - amount)
	Fx.hit_flash(sprite)
	if randf() < 0.5:
		Fx.burst(get_parent(), global_position + Vector2(randf_range(-30, 30), -get_top() * 0.4), &"wood", Color.WHITE, 0.5)
	Events.blue_building_health_changed.emit(building_id, hp, get_max_hp())
	if hp == 0:
		_wreck(attacker)
		return
	GameState.get_blue_building_damage()[building_id] = hp
	_refresh_damage_look()
	_on_hurt(attacker)


## For subclasses: hurt but still standing.
func _on_hurt(_attacker: Node) -> void:
	pass


func _wreck(_attacker: Node) -> void:
	_wrecked = true
	hp = 0
	GameState.wreck_blue_building(building_id, kind)
	_show_art()
	_refresh_solid()
	_refresh_damage_look()
	var world := get_parent()
	for i in 3:
		Fx.burst(world, global_position + Vector2(randf_range(-50, 50), randf_range(-70, -10)), &"poof")
	Fx.burst(world, global_position + Vector2(0, -40), &"debris", Color.WHITE, 1.4)
	Fx.burst(world, global_position + Vector2(0, -30), &"embers")
	Fx.shake(0.35)
	var coins := GameState.get_blue_wreck_coins(kind)
	var wood := GameState.get_blue_wreck_wood(kind)
	GameState.add_coins(coins)
	GameState.add_wood(wood)
	Events.coin_burst.emit(global_position + Vector2(0, -30), coins)
	Fx.burst(world, global_position + Vector2(0, -30), &"coins")
	Fx.float_text(world, global_position + Vector2(0, -10), tr("+%d coins  +%d wood") % [coins, wood], Color(1.0, 0.85, 0.3))
	if not Arcade.paused:
		Arcade.add_score(GameState.get_blue_wreck_score(kind), global_position + Vector2(0, -60), &"wreck")
		Arcade.shout("WRECKED!", &"ko")
	Medals.bump("blue_buildings_wrecked")
	Events.progress_made.emit(&"wreck_blue", 1)
	Events.sfx_cue.emit(&"blue_building_wreck", global_position)
	Events.nav_changed.emit()
	Events.blue_building_wrecked.emit(building_id, kind, global_position)
	var days := int(GameConfig.RAID_REBUILD_DAWNS.get(kind, 2))
	if kind == &"hut":
		Events.show_message.emit(tr("You wrecked one of his huts! +%d coins, +%d wood, and a smaller raid until he rebuilds it (%d days).") % [coins, wood, days])
	else:
		Events.show_message.emit(tr("You wrecked his %s! +%d coins, +%d wood. He needs %d days to rebuild it.") % [tr(get_display_name()), coins, wood, days])


func _show_rebuilt() -> void:
	Events.sfx_cue.emit(&"blue_building_rebuilt", global_position)
	Fx.burst(get_parent(), global_position + Vector2(0, -20), &"build")
	Fx.pop(sprite, 0.15)


# --- Looks ------------------------------------------------------------------------

## Which HD file shows this building now (falls back to lower levels / the base art).
func get_art_path() -> String:
	var base: String = ART_DIR + String(ART.get(kind, "hut_blue")) + ".png"
	if _wrecked:
		var ruin := BuildingArt.variant(base, "_ruin")
		return ruin if ResourceLoader.exists(ruin) else base
	for l in range(level, 1, -1):
		var p := BuildingArt.variant(base, "_lv%d" % l)
		if ResourceLoader.exists(p):
			return p
	return base


func _show_art() -> void:
	var path := get_art_path()
	if path == _art_path and sprite.texture != null:
		return
	_art_path = path
	BuildingArt.place(sprite, BuildingArt.load_tex(path))
	BuildingArt.place_shadow(shadow, BuildingArt.load_tex(BuildingArt.variant(path, "_shadow")))
	BuildingArt.place_glow(glow, sprite, BuildingArt.load_tex(BuildingArt.variant(path, "_glow")))
	if light:
		light.visible = not _wrecked
	_on_art_changed()


## For subclasses (the sentry mirrors its art).
func _on_art_changed() -> void:
	pass


## Solid and hittable only while it stands and is no ruin.
func _refresh_solid() -> void:
	var solid := is_working()
	if body:
		body.collision_layer = 8 if solid else 0
	if solid:
		add_to_group("blue_building")
	else:
		remove_from_group("blue_building")


## The scene gives huts their Shadow / Sprite2D / Body; defenses get them here.
func _ensure_nodes() -> void:
	shadow = get_node_or_null("Shadow") as Sprite2D
	if shadow == null:
		shadow = Sprite2D.new()
		shadow.name = "Shadow"
		shadow.set_script(GROUND_SHADOW)
		add_child(shadow)
	sprite = get_node_or_null("Sprite2D") as Sprite2D
	if sprite == null:
		sprite = Sprite2D.new()
		sprite.name = "Sprite2D"
		add_child(sprite)
	glow = sprite.get_node_or_null("Glow") as Sprite2D
	if glow == null:
		glow = Sprite2D.new()
		glow.name = "Glow"
		glow.set_script(NIGHT_GLOW)
		glow.set("flicker", 0.08)
		sprite.add_child(glow)
	body = get_node_or_null("Body") as StaticBody2D
	if body == null:
		body = StaticBody2D.new()
		body.name = "Body"
		body.collision_layer = 0
		body.collision_mask = 0
		add_child(body)
	_shape = body.get_node_or_null("CollisionShape2D") as CollisionShape2D
	if _shape == null:
		_shape = CollisionShape2D.new()
		_shape.name = "CollisionShape2D"
		body.add_child(_shape)
	# Its own rectangle: the scene's sub-resource is shared by every hut.
	_rect = RectangleShape2D.new()
	_rect.size = footprint
	_shape.shape = _rect
	_shape.position = Vector2(0, -8)
	light = get_node_or_null("Glow") as PointLight2D


func _make_damage_nodes() -> void:
	_damage_mat = ShaderMaterial.new()
	_damage_mat.shader = DAMAGE_SHADER
	_damage_mat.set_shader_parameter(&"noise_tex", NOISE_TEX)
	var h := hash(String(name))
	_damage_mat.set_shader_parameter(&"seed", Vector2(float(h % 97) / 97.0, float(h % 89) / 89.0))
	_damage_mat.set_shader_parameter(&"damage", 0.0)
	sprite.material = _damage_mat
	_smoke = _make_particles(false)
	_fire = _make_particles(true)
	hp_bar = ProgressBar.new()
	hp_bar.name = "HealthBar"
	hp_bar.show_percentage = false
	hp_bar.size = BAR_SIZE
	hp_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var bg := StyleBoxFlat.new()
	bg.bg_color = Color(0.08, 0.05, 0.04, 0.85)
	bg.set_corner_radius_all(3)
	bg.set_border_width_all(1)
	bg.border_color = Color(0.03, 0.02, 0.01)
	_bar_fill = StyleBoxFlat.new()
	_bar_fill.bg_color = Color(0.4, 0.85, 0.3)
	_bar_fill.set_corner_radius_all(3)
	hp_bar.add_theme_stylebox_override(&"background", bg)
	hp_bar.add_theme_stylebox_override(&"fill", _bar_fill)
	hp_bar.visible = false
	hp_bar.z_index = 5
	add_child(hp_bar)


func _make_particles(fire: bool) -> CPUParticles2D:
	var p := CPUParticles2D.new()
	p.name = "Fire" if fire else "Smoke"
	p.emitting = false
	p.local_coords = false
	p.texture = Fx.TEX_SPARK if fire else Fx.TEX_PUFF
	p.amount = 14 if fire else 10
	p.lifetime = 0.8 if fire else 2.4
	p.direction = Vector2.UP
	p.spread = 22.0 if fire else 14.0
	p.gravity = Vector2(0, -60) if fire else Vector2(14, -22)
	p.initial_velocity_min = 30.0 if fire else 18.0
	p.initial_velocity_max = 70.0 if fire else 34.0
	p.emission_shape = CPUParticles2D.EMISSION_SHAPE_RECTANGLE
	p.emission_rect_extents = Vector2(22, 6)
	p.scale_amount_min = 0.2 if fire else 0.28
	p.scale_amount_max = 0.45 if fire else 0.6
	var curve := Curve.new()
	if fire:
		curve.add_point(Vector2(0.0, 1.0))
		curve.add_point(Vector2(1.0, 0.0))
	else:
		curve.add_point(Vector2(0.0, 0.35))
		curve.add_point(Vector2(1.0, 1.0))
	p.scale_amount_curve = curve
	var grad := Gradient.new()
	if fire:
		grad.set_color(0, Color(1.0, 0.85, 0.35, 0.95))
		grad.set_color(1, Color(1.0, 0.25, 0.05, 0.0))
		p.particle_flag_align_y = true
		var mat := CanvasItemMaterial.new()
		mat.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
		p.material = mat
	else:
		grad.set_color(0, Color(0.32, 0.29, 0.27, 0.7))
		grad.set_color(1, Color(0.55, 0.53, 0.52, 0.0))
	p.color_ramp = grad
	add_child(p)
	return p


func _refresh_damage_look() -> void:
	var max_hp := maxi(1, get_max_hp())
	var ratio := float(hp) / float(max_hp)
	var dmg := 0.0
	if _standing and not _wrecked:
		if ratio < GameConfig.BUILDING_FIRE_BELOW:
			dmg = 1.0
		elif ratio < GameConfig.BUILDING_SMOKE_BELOW:
			dmg = 0.55
	_damage_level = dmg
	if _damage_mat:
		_damage_mat.set_shader_parameter(&"damage", dmg)
	var top := get_top()
	var smoky := _standing and (_wrecked or dmg > 0.0)
	var fiery := _standing and not _wrecked and dmg >= 1.0
	if _smoke:
		_smoke.position = Vector2(8, -18) if _wrecked else Vector2(10, -minf(top, 120.0) * 0.62)
		_smoke.amount = 16 if fiery else 8
		if _smoke.emitting != smoky:
			_smoke.emitting = smoky
	if _fire:
		_fire.position = Vector2(-12, -minf(top, 120.0) * 0.45)
		if _fire.emitting != fiery:
			_fire.emitting = fiery
	if hp_bar:
		hp_bar.visible = _standing and not _wrecked and hp < max_hp
		hp_bar.max_value = max_hp
		hp_bar.value = hp
		hp_bar.position = Vector2(-BAR_SIZE.x / 2.0, -minf(top, 130.0) - 12.0)
		_bar_fill.bg_color = Color(0.92, 0.25, 0.2) if ratio < 0.34 else (Color(0.98, 0.7, 0.2) if ratio < 0.67 else Color(0.4, 0.85, 0.3))
