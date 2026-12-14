@tool
class_name House
extends StaticBody2D
## A mushroom house. One scene, used for both teams:
##   RED  = your house. The neighbor attacks it at night. If it falls: game over.
##   BLUE = the neighbor's house. Raid it at night for coins.
##          It is rebuilt (bigger) every dawn.
## The collision shape is only the FOOTPRINT (base of the house), so characters
## bump into the walls but can walk behind the cap (y-sorting draws them behind).
##
## Art (v0.6): `texture` is the classic sprite (set in overworld.tscn); if a
## pre-rendered HD version exists next to it in `hd/` (tools/render_buildings.py)
## it is used instead, with its ground shadow, night glow and damage looks:
## cracked / wrecked by HP ratio (GameConfig.HOUSE_*_BELOW) and a ruin when destroyed.
## v0.7 (V1): your house is the TOWN HALL. From village level 2 on it shows
## `house_red_lv<N>.png` (+ _dmg1/_dmg2; tools/render_village.py): flags and
## bunting, then towers, a TOWN HALL sign and at Lv 5 a crown.

## Emitted with whoever hit the house (used by the neighbor to defend).
signal damaged_by(attacker: Node)

@export var team: GameConfig.Team = GameConfig.Team.RED
## Unique key in the save file.
@export var save_id: String = "red_house"
@export var texture: Texture2D:
	set(value):
		texture = value
		_apply_texture()

@onready var sprite: Sprite2D = $Sprite2D
@onready var health: HealthComponent = $HealthComponent
@onready var health_bar: ProgressBar = $HealthBar
@onready var window_light: PointLight2D = $WindowLight

enum Look { INTACT, CRACKED, WRECKED, RUIN }
const LOOK_SUFFIXES := ["", "_dmg1", "_dmg2", "_ruin"]

var _destroyed: bool = false
## Current Look (what the sprite shows).
var damage_state: int = Look.INTACT
## One entry per Look: {tex, glow, shadow, scale}. A single entry = no HD art.
var _looks: Array[Dictionary] = []
var _quiet: bool = true

const BAR_SIZE := Vector2(120, 14)
const TEAM_BAR_COLORS := {
	GameConfig.Team.RED: Color(0.95, 0.3, 0.3),
	GameConfig.Team.BLUE: Color(0.3, 0.45, 1.0),
}
## Glow from the windows at night: cosy orange for you, eerie violet for him.
const TEAM_LIGHT_COLORS := {
	GameConfig.Team.RED: Color(1.0, 0.72, 0.38),
	GameConfig.Team.BLUE: Color(0.62, 0.5, 1.0),
}


func _ready() -> void:
	_apply_texture()
	if Engine.is_editor_hint():
		return
	add_to_group("saveable")
	add_to_group("red_house" if team == GameConfig.Team.RED else "blue_house")
	window_light.color = TEAM_LIGHT_COLORS[team]
	health.setup(_get_max_hp())
	health.health_changed.connect(_on_health_changed)
	health.died.connect(_on_died)
	Events.day_started.connect(_on_day_started)
	Events.upgrade_purchased.connect(_on_upgrade_purchased)
	Events.village_level_changed.connect(_on_village_level_changed)
	_on_health_changed(health.current_health, health.max_health)
	_quiet = false


## Places the sprite so the node origin sits at the bottom-centre (the stem).
func _apply_texture() -> void:
	var s := get_node_or_null("Sprite2D") as Sprite2D
	if s == null or texture == null:
		return
	_load_looks()
	_show_look(damage_state)
	var bar := get_node_or_null("HealthBar") as ProgressBar
	if bar:
		var top: float = _looks[0].tex.get_size().y * _looks[0].scale
		bar.size = BAR_SIZE
		bar.position = Vector2(-BAR_SIZE.x / 2.0, -top - 24.0)
		var fill := bar.get_theme_stylebox("fill").duplicate() as StyleBoxFlat
		if fill:
			fill.bg_color = TEAM_BAR_COLORS[team]
			bar.add_theme_stylebox_override("fill", fill)


func _load_looks() -> void:
	_looks.clear()
	var hd := BuildingArt.hd_path(texture.resource_path)
	var base := BuildingArt.load_tex(hd)
	if base == null or hd == texture.resource_path:
		_looks.append({"tex": texture, "glow": null, "shadow": null, "scale": 1.0})
		return
	var ruin_path := BuildingArt.variant(hd, "_ruin")
	var level_hd := _level_art(hd)
	if level_hd != hd:
		hd = level_hd
		base = BuildingArt.load_tex(hd)
	var base_shadow := BuildingArt.load_tex(BuildingArt.variant(hd, "_shadow"))
	for suffix in LOOK_SUFFIXES:
		var path := BuildingArt.variant(hd, suffix)
		var tex := BuildingArt.load_tex(path)
		if tex == null and suffix == "_ruin":
			path = ruin_path
			tex = BuildingArt.load_tex(path)
		var shadow := BuildingArt.load_tex(BuildingArt.variant(path, "_shadow"))
		_looks.append({
			"tex": tex if tex else base,
			"glow": BuildingArt.load_tex(BuildingArt.variant(path, "_glow")),
			"shadow": shadow if shadow else base_shadow,
			"scale": BuildingArt.SCALE,
		})


## v0.7: the Town Hall art for the village level (falls back to lower levels).
func _level_art(hd: String) -> String:
	if team != GameConfig.Team.RED or Engine.is_editor_hint():
		return hd
	for level in range(GameState.village_level, 1, -1):
		var path := BuildingArt.variant(hd, "_lv%d" % level)
		if ResourceLoader.exists(path):
			return path
	return hd


## v0.7: the Town Hall's current art level (1 = the classic house).
func get_art_level() -> int:
	var tex: Texture2D = _looks[0].tex if not _looks.is_empty() else null
	if tex == null:
		return 1
	var file := tex.resource_path.get_file().get_basename()
	var i := file.find("_lv")
	return int(file.substr(i + 3, 1)) if i >= 0 else 1


func has_hd_art() -> bool:
	return _looks.size() > 1


func _show_look(look: int) -> void:
	var s := get_node_or_null("Sprite2D") as Sprite2D
	if s == null or _looks.is_empty():
		return
	var data: Dictionary = _looks[mini(look, _looks.size() - 1)]
	BuildingArt.place(s, data.tex, data.scale)
	BuildingArt.place_glow(get_node_or_null("Sprite2D/Glow") as Sprite2D, s, data.glow)
	BuildingArt.place_shadow(get_node_or_null("Shadow") as Sprite2D, data.shadow)
	# Old art has no ruin: grey it out instead.
	s.modulate = Color(0.35, 0.35, 0.35) if look == Look.RUIN and not has_hd_art() else Color.WHITE


func _look_for_health() -> int:
	if _destroyed:
		return Look.RUIN
	var ratio: float = health.get_ratio()
	if ratio < GameConfig.HOUSE_WRECKED_BELOW:
		return Look.WRECKED
	if ratio < GameConfig.HOUSE_CRACKED_BELOW:
		return Look.CRACKED
	return Look.INTACT


## Swaps the damage look to match HP; a puff of splinters when it gets worse.
func _refresh_look() -> void:
	var look := _look_for_health()
	if look == damage_state:
		return
	var worse := look > damage_state
	damage_state = look
	_show_look(look)
	if worse and not _quiet and look != Look.RUIN and is_inside_tree():
		Fx.burst(get_parent(), global_position + Vector2(randf_range(-50, 50), -120), &"wood", Color.WHITE, 1.4)
		Fx.burst(get_parent(), global_position + Vector2(0, -90), &"poof")
		Fx.pop(sprite, 0.06)


func take_damage(amount: int, attacker: Node = null) -> void:
	if _destroyed:
		return
	health.take_damage(amount)
	Fx.hit_flash(sprite)
	Fx.burst(get_parent(), global_position + Vector2(randf_range(-40, 40), -50), &"wood", Color.WHITE, 0.6)
	if team == GameConfig.Team.RED:
		Audio.play(&"house_hit", -6.0)
		Fx.shake(0.12)
	damaged_by.emit(attacker)
	# Thorny Fence upgrade hurts whoever hits YOUR house.
	if team == GameConfig.Team.RED and attacker and attacker.has_method("take_damage"):
		var thorns := GameState.get_thorns_damage()
		if thorns > 0:
			attacker.take_damage(thorns, self)


## Where the neighbor stands to attack this house.
func get_attack_point() -> Vector2:
	return global_position + Vector2(110.0, -15.0)


func is_destroyed() -> bool:
	return _destroyed


func _get_max_hp() -> int:
	return GameState.get_red_house_max_hp() if team == GameConfig.Team.RED else GameState.get_blue_house_max_hp()


func _on_health_changed(current: int, maximum: int) -> void:
	health_bar.max_value = maximum
	health_bar.value = current
	_refresh_look()
	Events.house_health_changed.emit(team, current, maximum)


func _on_died() -> void:
	_destroyed = true
	_refresh_look()
	window_light.visible = false
	for i in 3:
		Fx.burst(get_parent(), global_position + Vector2(randf_range(-70, 70), randf_range(-140, -20)), &"poof")
	Fx.burst(get_parent(), global_position + Vector2(0, -60), &"wood", Color.WHITE, 2.0)
	Fx.shake(0.8)
	Events.house_destroyed.emit(team)
	if team == GameConfig.Team.BLUE:
		var reward := GameState.get_raid_reward()
		GameState.add_coins(reward)
		Events.coin_burst.emit(global_position + Vector2(0, -80), reward)
		Fx.burst(get_parent(), global_position + Vector2(0, -80), &"coins", Color.WHITE, 2.5)
		Events.show_message.emit(tr("You flattened the neighbor's house! +%d coins") % reward)


func _on_day_started(_day: int) -> void:
	# A loaded save already holds the post-dawn values; don't repair twice.
	if TimeManager.resuming:
		return
	if team == GameConfig.Team.RED:
		# Dawn repairs (only if still standing; a destroyed red house = game over).
		if not _destroyed:
			health.setup(_get_max_hp(), health.current_health)
			health.heal(int(health.max_health * GameConfig.HOUSE_DAWN_REPAIR_FRACTION))
	else:
		# The neighbor rebuilds, a bit stronger each day.
		_destroyed = false
		window_light.visible = true
		health.setup(_get_max_hp())
		_refresh_look()


func _on_upgrade_purchased(id: StringName, _level: int) -> void:
	if team == GameConfig.Team.RED and id == &"house_walls":
		var gained := _get_max_hp() - health.max_health
		health.setup(_get_max_hp(), health.current_health + gained)
		Fx.pop(sprite, 0.08)


## v0.7: the Town Hall (your house) grows with the village level.
func _on_village_level_changed(_level: int, upgraded: bool) -> void:
	if team != GameConfig.Team.RED or Engine.is_editor_hint():
		return
	var gained := _get_max_hp() - health.max_health
	health.setup(_get_max_hp(), health.current_health + maxi(0, gained))
	# New look for the new level (bigger, fancier Town Hall).
	_apply_texture()
	if upgraded:
		Fx.pop(sprite, 0.12)
		var top: float = _looks[0].tex.get_size().y * _looks[0].scale
		Fx.burst(get_parent(), global_position + Vector2(0, -top * 0.6), &"confetti", Color.WHITE, 1.6)
		Fx.burst(get_parent(), global_position + Vector2(0, -top * 0.8), &"sparkle", Color.WHITE, 1.4)
		Fx.burst(get_parent(), global_position + Vector2(0, -10), &"build", Color.WHITE, 1.4)
		Fx.float_text(get_parent(), global_position + Vector2(0, -top - 40), tr("Town Hall Lv %d!") % GameState.village_level, Color(1.0, 0.85, 0.3))
		Fx.shake(0.3)


# --- Save --------------------------------------------------------------------

func save_data() -> Dictionary:
	return {"hp": health.current_health, "destroyed": _destroyed}


func load_data(data: Dictionary) -> void:
	_quiet = true
	_destroyed = bool(data.get("destroyed", false)) and team == GameConfig.Team.BLUE
	health.setup(_get_max_hp(), int(data.get("hp", _get_max_hp())))
	_refresh_look()
	window_light.visible = not _destroyed
	_quiet = false
