class_name BuildSite
extends Area2D
## A lot in your village. E on an empty lot opens the build menu
## (Events.open_build_menu_requested); once something is built (GameState.build)
## it shows the building, becomes solid and, if the building has a job, spawns its
## mushroom helpers next to it. E on a built building opens the build menu too
## (U1 shows the upgrade panel for the site).
##
## The Market Stall is special: E sells your flowers right here (when you carry
## some), and at dusk it sells whatever you still carry.
##
## site_id = node name, and it is the key in GameState.village (save file):
## never rename BuildSite nodes in overworld.tscn once players have saves.
##
## Art (v0.6/v0.7): buildings use the pre-rendered `hd/` version of their texture
## (with ground shadow + night glow); level 2+ use `<name>_lv<N>.png` when it
## exists, a wrecked building `<name>_ruin.png`. Damage shows as cracks + soot
## (building_damage.gdshader), smoke and fire, plus a small HP bar. Empty lots:
## `build_site.png` (village) / `lot_defense.png` (defense), locked lots
## `lot_locked_<N>.png` / `lot_defense_locked_<N>.png` (roped off, "Lv N" sign).
## Level stars (LevelPips) at the building's feet.

const HELPER_SCENE := preload("res://scenes/characters/helper/helper.tscn")
const EMPTY_TEXTURE := preload("res://assets/sprites/village/hd/build_site.png")
const ART_DIR := "res://assets/sprites/village/hd/"
const DAMAGE_SHADER := preload("res://scenes/village/build_site/building_damage.gdshader")
const NOISE_TEX := preload("res://assets/sprites/fx/noise.png")
## The empty lot's centre sits this many texture px above the anchor.
const EMPTY_LIFT := 40.0
const BAR_SIZE := Vector2(52, 7)

@onready var sprite: Sprite2D = $Sprite2D
@onready var body: StaticBody2D = $Body
@onready var body_shape: CollisionShape2D = $Body/CollisionShape2D
@onready var shadow: Sprite2D = $Shadow
@onready var glow: Sprite2D = $Sprite2D/Glow

## v0.7: which buildings this lot takes (BuildingData.lot_kind): &"village" or
## &"defense" (DefenseSite* lots near the Town Hall).
@export var lot_kind: StringName = &"village"
## v0.7: the lot can only be used from this village level (Town Hall) on.
@export var unlock_level: int = 1

var site_id: String = ""
## The first helper living here (all of them: `helpers`).
var helper: Helper = null
var helpers: Array[Helper] = []
## v0.7: the building's extra scene (BuildingData.scene_path), if any.
var building_scene: Node = null
## v0.7: building HP (GameState.get_building_max_hp). Wrecked = 0 HP until dawn.
var hp: int = 0
var _wrecked: bool = false
var _art_path: String = ""
var _damage_mat: ShaderMaterial
var _damage_level: float = 0.0
var hp_bar: ProgressBar
var pips: LevelPips
var _smoke: CPUParticles2D
var _fire: CPUParticles2D
var _bar_fill: StyleBoxFlat
var _highlighted: bool = false


func _ready() -> void:
	site_id = String(name)
	add_to_group("interactable")
	add_to_group("build_site")
	_make_v07_nodes()
	Events.building_built.connect(_on_building_built)
	Events.night_started.connect(_on_night_started)
	Events.day_started.connect(_on_day_started)
	Events.building_upgraded.connect(_on_building_upgraded)
	Events.village_level_changed.connect(_on_village_level_changed)
	_refresh(false)
	# Deferred: the YSort parent must be ready before adding siblings to it.
	_sync_helpers.call_deferred(false)


func get_building() -> BuildingData:
	return GameState.get_building_at(site_id)


func get_display_name() -> String:
	var data := get_building()
	if data == null:
		return "Defense lot" if lot_kind == &"defense" else "Empty lot"
	return data.display_name


func get_interact_prompt() -> String:
	var data := get_building()
	if data == null:
		if not is_unlocked():
			return tr("Locked lot: opens at Town Hall Lv %d") % unlock_level
		return "[E] Build a defense here" if lot_kind == &"defense" else "[E] Build here"
	var title := data.display_name
	if data.max_level > 1:
		title += tr(" Lv %d") % get_level()
	if _wrecked:
		return tr("%s is wrecked! Repaired at dawn") % title
	if data.id == &"market_stall" and GameState.flowers > 0:
		return tr("[E] Sell %d flowers at the stall (+%d)") % [GameState.flowers, GameState.flowers * GameState.get_flower_price()]
	var action := "[E] Upgrade" if get_level() < data.max_level else "[E] Info"
	if helper:
		var names: Array[String] = []
		for h in helpers:
			names.append(h.display_name)
		return "%s  -  %s (%s)" % [action, title, " & ".join(names)]
	if data.id == &"market_stall":
		return tr("%s  -  %s (sells your leftover flowers at dusk)") % [action, title]
	return "%s  -  %s" % [action, title]


func interact(_player: Node) -> void:
	var data := get_building()
	if data == null and not is_unlocked():
		Events.show_message.emit(tr("This lot opens at Town Hall Lv %d.") % unlock_level)
	elif data == null:
		Events.open_build_menu_requested.emit(site_id)
	elif data.id == &"market_stall" and GameState.flowers > 0:
		var earned := GameState.sell_all_flowers()
		Events.show_message.emit(tr("Sold flowers for %d coins!") % earned)
	else:
		# Built: the build menu shows the upgrade panel for this site (U1).
		Events.open_build_menu_requested.emit(site_id)


func set_highlighted(on: bool) -> void:
	_highlighted = on
	sprite.self_modulate = Color(1.15, 1.15, 0.95) if on else Color.WHITE


## Height of the shown art in world px (for bars, smoke, bubbles).
func get_top() -> float:
	if sprite.texture == null:
		return 60.0
	return -sprite.offset.y * sprite.scale.y


func _refresh(animate: bool) -> void:
	var data := get_building()
	if data:
		_show_building_art(data)
	else:
		_show_empty_lot()
	body.collision_layer = 8 if data else 0
	$HutLight.visible = data != null and not _wrecked
	_refresh_v07(data)
	if data:
		(body_shape.shape as RectangleShape2D).size = data.footprint
		if animate:
			Fx.pop(sprite, 0.25)
			Fx.burst(get_parent(), global_position + Vector2(0, -20), &"build")
			Fx.burst(get_parent(), global_position + Vector2(0, -90), &"sparkle")
			Fx.shake(0.25)
	_refresh_damage_look()
	_refresh_pips()


## The building's art for its level (or its ruin), with shadow and glow.
func _show_building_art(data: BuildingData) -> void:
	var path := art_path_for(data, get_level(), _wrecked)
	if path == _art_path and sprite.texture != null:
		return
	_art_path = path
	var tex := BuildingArt.load_tex(path)
	if tex == null:
		BuildingArt.place(sprite, data.texture)
		BuildingArt.place_shadow(shadow, null)
		BuildingArt.place_glow(glow, sprite, null)
		return
	BuildingArt.place(sprite, tex)
	var base := BuildingArt.hd_path(data.texture.resource_path)
	var shadow_tex := BuildingArt.load_tex(BuildingArt.variant(path, "_shadow"))
	if shadow_tex == null:
		shadow_tex = BuildingArt.load_tex(BuildingArt.variant(base, "_shadow"))
	BuildingArt.place_shadow(shadow, shadow_tex)
	BuildingArt.place_glow(glow, sprite, BuildingArt.load_tex(BuildingArt.variant(path, "_glow")))


## Which HD file shows `data` at `level` (falls back to lower levels / the base art).
static func art_path_for(data: BuildingData, level: int, wrecked: bool) -> String:
	var base := BuildingArt.hd_path(data.texture.resource_path)
	if wrecked:
		var ruin := BuildingArt.variant(base, "_ruin")
		return ruin if ResourceLoader.exists(ruin) else base
	for l in range(level, 1, -1):
		var p := BuildingArt.variant(base, "_lv%d" % l)
		if ResourceLoader.exists(p):
			return p
	return base


func _show_empty_lot() -> void:
	var tex := _empty_lot_texture()
	_art_path = tex.resource_path
	# The empty lot is centred a bit above the anchor (shadow baked in).
	BuildingArt.place(sprite, tex)
	var size := tex.get_size()
	sprite.offset = Vector2(-floorf(size.x / 2.0), -floorf(size.y / 2.0) - EMPTY_LIFT)
	BuildingArt.place_shadow(shadow, null)
	BuildingArt.place_glow(glow, sprite, null)


func _empty_lot_texture() -> Texture2D:
	var names: Array[String] = []
	if lot_kind == &"defense":
		if not is_unlocked():
			names.append("lot_defense_locked_%d" % unlock_level)
		names.append("lot_defense")
	elif not is_unlocked():
		names.append("lot_locked_%d" % unlock_level)
	for n in names:
		var tex := BuildingArt.load_tex(ART_DIR + n + ".png")
		if tex:
			return tex
	return EMPTY_TEXTURE


func _sync_helpers(announce: bool) -> void:
	var data := get_building()
	if data == null or data.job == GameConfig.HelperJob.NONE:
		return
	var wanted := GameState.get_hut_workers(site_id)
	var index := get_tree().get_nodes_in_group("build_site").find(self)
	while helpers.size() < wanted:
		var h := HELPER_SCENE.instantiate() as Helper
		var n := helpers.size()
		h.setup(GameConfig.Team.RED, data.job, global_position + Vector2(-18 + 36 * n, 26), index + n * 17)
		h.home_site = self
		get_parent().add_child(h)
		helpers.append(h)
		Events.helper_hired.emit(GameConfig.Team.RED, data.job)
		if announce:
			Events.show_message.emit(tr("%s the %s moved into the village!") % [tr(h.display_name), tr(h.get_job_name())])
	helper = helpers[0] if not helpers.is_empty() else null
	for h in helpers:
		h.set_gear(GameState.get_hut_work_speed(site_id), GameState.get_building_gun(site_id))


func _on_building_built(built_site: String, _building_id: StringName) -> void:
	if built_site == site_id:
		_refresh(true)
		_sync_helpers(true)


func _on_night_started(_day: int) -> void:
	var data := get_building()
	if data and data.id == &"market_stall" and GameState.flowers > 0:
		var count := GameState.flowers
		var earned := GameState.sell_all_flowers()
		Events.show_message.emit(tr("Your market stall sold %d leftover flowers for %d coins.") % [count, earned])


# --- v0.7: building scene, levels, HP, damage looks --------------------------------

func _refresh_v07(data: BuildingData) -> void:
	if data == null:
		remove_from_group("red_building")
		return
	if not _wrecked:
		add_to_group("red_building")
	if hp <= 0 and not _wrecked:
		hp = GameState.get_building_max_hp(site_id)
	if building_scene == null and data.scene_path != "":
		var packed := load(data.scene_path) as PackedScene
		if packed:
			building_scene = packed.instantiate()
			building_scene.name = "BuildingScene"
			add_child(building_scene)
			if building_scene.has_method("setup"):
				building_scene.call("setup", self)
			if building_scene.has_method("set_level"):
				building_scene.call("set_level", GameState.get_building_level(site_id))


func is_unlocked() -> bool:
	return GameState.village_level >= unlock_level


## True if `data` may be built on this lot (right lot kind; the lot is unlocked).
func accepts(data: BuildingData) -> bool:
	return data != null and data.lot_kind == lot_kind and is_unlocked()


func get_level() -> int:
	return GameState.get_building_level(site_id)


func get_max_hp() -> int:
	return GameState.get_building_max_hp(site_id)


func is_wrecked() -> bool:
	return _wrecked


## True while the building works (built and not wrecked).
func is_working() -> bool:
	return get_building() != null and not _wrecked


## Raiders, enemy bullets and blasts hurt village buildings (Combat.try_hit_red).
func take_damage(amount: int, _attacker: Node = null) -> void:
	if get_building() == null or _wrecked or amount <= 0:
		return
	hp = maxi(0, hp - amount)
	Fx.hit_flash(sprite)
	if randf() < 0.5:
		Fx.burst(get_parent(), global_position + Vector2(randf_range(-30, 30), -get_top() * 0.4), &"wood", Color.WHITE, 0.5)
	Events.building_health_changed.emit(site_id, hp, get_max_hp())
	if hp == 0:
		_wreck()
	else:
		_refresh_damage_look()


func _wreck() -> void:
	_wrecked = true
	remove_from_group("red_building")
	$HutLight.visible = false
	_show_building_art(get_building())
	for i in 3:
		Fx.burst(get_parent(), global_position + Vector2(randf_range(-50, 50), randf_range(-70, -10)), &"poof")
	Fx.burst(get_parent(), global_position + Vector2(0, -40), &"debris", Color.WHITE, 1.4)
	Fx.burst(get_parent(), global_position + Vector2(0, -30), &"embers")
	Fx.shake(0.35)
	_refresh_damage_look()
	_refresh_pips()
	Events.building_wrecked.emit(site_id)
	Events.show_message.emit(tr("Your %s was wrecked! It gets rebuilt at dawn.") % tr(get_display_name()))


func _on_building_upgraded(upgraded_site: String, level: int) -> void:
	if upgraded_site != site_id:
		return
	hp = get_max_hp() if not _wrecked else hp
	Events.building_health_changed.emit(site_id, hp, get_max_hp())
	if building_scene and building_scene.has_method("set_level"):
		building_scene.call("set_level", level)
	if not _wrecked:
		_show_building_art(get_building())
	_refresh_damage_look()
	_refresh_pips()
	_sync_helpers(true)
	Fx.pop(sprite, 0.2)
	Fx.burst(get_parent(), global_position + Vector2(0, -get_top() * 0.6), &"sparkle")
	Fx.burst(get_parent(), global_position + Vector2(0, -get_top() * 0.8), &"confetti", Color.WHITE, 0.6)
	Fx.burst(get_parent(), global_position + Vector2(0, -10), &"build")
	Fx.float_text(get_parent(), global_position + Vector2(0, -get_top() + 40), tr("%s Lv %d!") % [tr(get_display_name()), level], Color(1.0, 0.85, 0.3))
	_flash_pips()


## Free repairs at dawn (GameConfig.BUILDING_DAWN_REPAIR), with a hammer.
func _on_day_started(_day: int) -> void:
	if get_building() == null or not GameConfig.BUILDING_DAWN_REPAIR:
		return
	var was_wrecked := _wrecked
	var was_hurt := hp < get_max_hp()
	_wrecked = false
	sprite.modulate = Color.WHITE
	hp = get_max_hp()
	add_to_group("red_building")
	$HutLight.visible = true
	_show_building_art(get_building())
	_refresh_damage_look()
	_refresh_pips()
	Events.building_health_changed.emit(site_id, hp, get_max_hp())
	if was_wrecked:
		Events.building_repaired.emit(site_id)
	if (was_wrecked or was_hurt) and not TimeManager.resuming:
		Events.sfx_cue.emit(&"hammer", global_position)
		Fx.burst(get_parent(), global_position + Vector2(0, -20), &"build")
		Fx.pop(sprite, 0.12)
		Fx.float_text(get_parent(), global_position + Vector2(0, -get_top() + 50), "Repaired!", Color(0.75, 1.0, 0.6))


func _on_village_level_changed(_level: int, upgraded: bool) -> void:
	if get_building() != null:
		return
	var was := _art_path
	_show_empty_lot()
	if upgraded and was != _art_path and is_unlocked():
		Fx.burst(get_parent(), global_position + Vector2(0, -20), &"build")
		Fx.burst(get_parent(), global_position + Vector2(0, -30), &"sparkle")
		Fx.float_text(get_parent(), global_position + Vector2(0, -20), "New lot!", Color(1.0, 0.9, 0.4))


# --- Looks: damage, smoke, HP bar, level stars ---------------------------------------

func _make_v07_nodes() -> void:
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
	pips = LevelPips.new()
	pips.name = "LevelPips"
	pips.position = Vector2(0, 16)
	pips.z_index = -2
	add_child(pips)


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
	var data := get_building()
	var max_hp := maxi(1, get_max_hp())
	var ratio := float(hp) / float(max_hp) if data else 1.0
	var dmg := 0.0
	if data and not _wrecked:
		if ratio < GameConfig.BUILDING_FIRE_BELOW:
			dmg = 1.0
		elif ratio < GameConfig.BUILDING_SMOKE_BELOW:
			dmg = 0.55
	_damage_level = dmg
	if _damage_mat:
		_damage_mat.set_shader_parameter(&"damage", dmg)
	var top := get_top()
	var smoky := data != null and (_wrecked or dmg > 0.0)
	var fiery := data != null and (_wrecked or dmg >= 1.0)
	if _smoke:
		_smoke.position = Vector2(8, -18) if _wrecked else Vector2(10, -top * 0.62)
		_smoke.amount = 16 if fiery else 8
		if _smoke.emitting != smoky:
			_smoke.emitting = smoky
	if _fire:
		_fire.position = Vector2(-6, -10) if _wrecked else Vector2(-12, -top * 0.45)
		if _fire.emitting != fiery:
			_fire.emitting = fiery
	if hp_bar:
		hp_bar.visible = data != null and not _wrecked and hp < max_hp
		hp_bar.max_value = max_hp
		hp_bar.value = hp
		hp_bar.position = Vector2(-BAR_SIZE.x / 2.0, -top - 12.0)
		_bar_fill.bg_color = Color(0.92, 0.25, 0.2) if ratio < 0.34 else (Color(0.98, 0.7, 0.2) if ratio < 0.67 else Color(0.4, 0.85, 0.3))


## 0 intact, 0.55 cracked, 1 burning (for tests and other scripts).
func get_damage_look() -> float:
	return _damage_level


func _refresh_pips() -> void:
	if pips == null:
		return
	var data := get_building()
	pips.max_level = data.max_level if data and not _wrecked else 0
	pips.level = get_level()


func _flash_pips() -> void:
	if pips == null:
		return
	Fx.pop(pips, 0.4)


# --- v0.10 [SAVE] mid-game saves (docs/SAVE_SYSTEM.md). Appended block: keep it last. ---

var save_id: String:
	get:
		return "site_%s" % name


func _enter_tree() -> void:
	add_to_group("saveable")


## Only a hurt or wrecked building has something to keep (dawn repairs the rest).
func save_data() -> Dictionary:
	if get_building() == null or (not _wrecked and hp >= get_max_hp()):
		return {}
	return {"hp": hp, "max_hp": get_max_hp(), "wrecked": _wrecked}


## Quiet: no wreck / hit events, sounds or toasts for damage done before the save.
func load_data(data: Dictionary) -> void:
	var building := get_building()
	if building == null or data.is_empty():
		return
	_wrecked = bool(data.get("wrecked", false))
	hp = 0 if _wrecked else SaveManager.hp_from_save(data, get_max_hp())
	if _wrecked:
		remove_from_group("red_building")
	else:
		add_to_group("red_building")
	$HutLight.visible = not _wrecked
	_show_building_art(building)
	if building_scene:
		if _wrecked and building_scene.has_method("_on_wreck_changed"):
			building_scene.call("_on_wreck_changed", true)
		if building_scene.has_method("apply_base_art"):
			building_scene.call("apply_base_art")
	_refresh_damage_look()
	_refresh_pips()
