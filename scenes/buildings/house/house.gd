@tool
class_name House
extends StaticBody2D
## A mushroom house. One scene, used for both teams:
##   RED  = your house. The neighbor attacks it at night. If it falls: game over.
##   BLUE = the neighbor's house. Raid it at night for coins.
##          It is rebuilt (bigger) every dawn.
## The collision shape is only the FOOTPRINT (base of the house), so characters
## bump into the walls but can walk behind the cap (y-sorting draws them behind).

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

var _destroyed: bool = false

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
	_on_health_changed(health.current_health, health.max_health)


## Places the sprite so the node origin sits at the bottom-centre (the stem).
func _apply_texture() -> void:
	var s := get_node_or_null("Sprite2D") as Sprite2D
	if s == null or texture == null:
		return
	s.texture = texture
	s.centered = false
	var size := texture.get_size()
	s.offset = Vector2(-floorf(size.x / 2.0), -size.y)
	var bar := get_node_or_null("HealthBar") as ProgressBar
	if bar:
		bar.size = BAR_SIZE
		bar.position = Vector2(-BAR_SIZE.x / 2.0, -size.y - 24.0)
		var fill := bar.get_theme_stylebox("fill").duplicate() as StyleBoxFlat
		if fill:
			fill.bg_color = TEAM_BAR_COLORS[team]
			bar.add_theme_stylebox_override("fill", fill)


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
	Events.house_health_changed.emit(team, current, maximum)


func _on_died() -> void:
	_destroyed = true
	sprite.modulate = Color(0.35, 0.35, 0.35)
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
		Events.show_message.emit("You flattened the neighbor's house! +%d coins" % reward)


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
		sprite.modulate = Color.WHITE
		window_light.visible = true
		health.setup(_get_max_hp())


func _on_upgrade_purchased(id: StringName, _level: int) -> void:
	if team == GameConfig.Team.RED and id == &"house_walls":
		var gained := _get_max_hp() - health.max_health
		health.setup(_get_max_hp(), health.current_health + gained)
		Fx.pop(sprite, 0.08)


# --- Save --------------------------------------------------------------------

func save_data() -> Dictionary:
	return {"hp": health.current_health, "destroyed": _destroyed}


func load_data(data: Dictionary) -> void:
	health.setup(_get_max_hp(), int(data.get("hp", _get_max_hp())))
	_destroyed = bool(data.get("destroyed", false)) and team == GameConfig.Team.BLUE
	sprite.modulate = Color(0.35, 0.35, 0.35) if _destroyed else Color.WHITE
	window_light.visible = not _destroyed
