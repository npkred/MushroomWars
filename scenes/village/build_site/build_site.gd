class_name BuildSite
extends Area2D
## An empty lot in your village. E opens the build menu (Events.open_build_menu_requested);
## once something is built (GameState.build) it shows the building, becomes
## solid and, if the building has a job, spawns its mushroom helper next to it.
##
## The Market Stall is special: E sells your flowers right here, and at dusk it
## sells whatever you still carry.
##
## site_id = node name, and it is the key in GameState.village (save file):
## never rename BuildSite nodes in overworld.tscn once players have saves.
##
## Art (v0.6): buildings use the pre-rendered `hd/` version of their texture
## (with ground shadow + night glow) when it exists; the empty lot is centred art
## with its shadow baked in.

const HELPER_SCENE := preload("res://scenes/characters/helper/helper.tscn")
const EMPTY_TEXTURE := preload("res://assets/sprites/village/hd/build_site.png")
## The empty lot's centre sits this many texture px above the anchor.
const EMPTY_LIFT := 40.0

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
var helper: Helper = null
## v0.7: the building's extra scene (BuildingData.scene_path), if any.
var building_scene: Node = null
## v0.7: building HP (GameState.get_building_max_hp). Wrecked = 0 HP until dawn.
var hp: int = 0
var _wrecked: bool = false


func _ready() -> void:
	site_id = String(name)
	add_to_group("interactable")
	add_to_group("build_site")
	Events.building_built.connect(_on_building_built)
	Events.night_started.connect(_on_night_started)
	Events.day_started.connect(_on_day_started)
	Events.building_upgraded.connect(_on_building_upgraded)
	_refresh(false)
	# Deferred: the YSort parent must be ready before adding siblings to it.
	_spawn_helper.call_deferred(false)


func get_building() -> BuildingData:
	return GameState.get_building_at(site_id)


func get_interact_prompt() -> String:
	var data := get_building()
	if data == null:
		return "[E] Build here"
	if data.id == &"market_stall":
		if GameState.flowers > 0:
			return "[E] Sell %d flowers at the stall (+%d)" % [GameState.flowers, GameState.flowers * GameState.get_flower_price()]
		return "Market stall (sells your leftover flowers at dusk)"
	if helper:
		return "%s  -  %s the %s lives here" % [data.display_name, helper.display_name, helper.get_job_name()]
	return data.display_name


func interact(_player: Node) -> void:
	var data := get_building()
	if data == null and not is_unlocked():
		Events.show_message.emit("This lot opens at Town Hall Lv %d." % unlock_level)
	elif data == null:
		Events.open_build_menu_requested.emit(site_id)
	elif data.id == &"market_stall" and GameState.flowers > 0:
		var earned := GameState.sell_all_flowers()
		Events.show_message.emit("Sold flowers for %d coins!" % earned)


func set_highlighted(on: bool) -> void:
	sprite.self_modulate = Color(1.15, 1.15, 0.95) if on else Color.WHITE


func _refresh(animate: bool) -> void:
	var data := get_building()
	if data:
		# Buildings stand on the anchor (HD art when there is some).
		var hd := BuildingArt.hd_path(data.texture.resource_path)
		var tex := BuildingArt.load_tex(hd)
		if tex:
			BuildingArt.place(sprite, tex)
			BuildingArt.place_shadow(shadow, BuildingArt.load_tex(BuildingArt.variant(hd, "_shadow")))
			BuildingArt.place_glow(glow, sprite, BuildingArt.load_tex(BuildingArt.variant(hd, "_glow")))
		else:
			BuildingArt.place(sprite, data.texture)
			BuildingArt.place_shadow(shadow, null)
			BuildingArt.place_glow(glow, sprite, null)
	else:
		# The empty lot is centred a bit above the anchor (shadow baked in).
		BuildingArt.place(sprite, EMPTY_TEXTURE)
		var size := EMPTY_TEXTURE.get_size()
		sprite.offset = Vector2(-floorf(size.x / 2.0), -floorf(size.y / 2.0) - EMPTY_LIFT)
		BuildingArt.place_shadow(shadow, null)
		BuildingArt.place_glow(glow, sprite, null)
	body.collision_layer = 8 if data else 0
	$HutLight.visible = data != null
	_refresh_v07(data)
	if data:
		(body_shape.shape as RectangleShape2D).size = data.footprint
		if animate:
			Fx.pop(sprite, 0.25)
			Fx.burst(get_parent(), global_position + Vector2(0, -20), &"build")
			Fx.burst(get_parent(), global_position + Vector2(0, -90), &"sparkle")
			Fx.shake(0.25)


func _spawn_helper(announce: bool) -> void:
	var data := get_building()
	if data == null or data.job == GameConfig.HelperJob.NONE or helper != null:
		return
	helper = HELPER_SCENE.instantiate() as Helper
	var index := get_tree().get_nodes_in_group("build_site").find(self)
	helper.setup(GameConfig.Team.RED, data.job, global_position + Vector2(0, 26), index)
	get_parent().add_child(helper)
	Events.helper_hired.emit(GameConfig.Team.RED, data.job)
	if announce:
		Events.show_message.emit("%s the %s moved into the village!" % [helper.display_name, helper.get_job_name()])


func _on_building_built(built_site: String, _building_id: StringName) -> void:
	if built_site == site_id:
		_refresh(true)
		_spawn_helper(true)


func _on_night_started(_day: int) -> void:
	var data := get_building()
	if data and data.id == &"market_stall" and GameState.flowers > 0:
		var count := GameState.flowers
		var earned := GameState.sell_all_flowers()
		Events.show_message.emit("Your market stall sold %d leftover flowers for %d coins." % [count, earned])


# --- v0.7 groundwork: building scene, levels, HP (V1 owns this file from here) ---

func _refresh_v07(data: BuildingData) -> void:
	if data == null:
		remove_from_group("red_building")
		return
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


## Raiders, enemy bullets and blasts hurt village buildings (Combat.try_hit_red).
func take_damage(amount: int, _attacker: Node = null) -> void:
	if get_building() == null or _wrecked:
		return
	hp = maxi(0, hp - amount)
	Fx.hit_flash(sprite)
	Events.building_health_changed.emit(site_id, hp, get_max_hp())
	if hp == 0:
		_wrecked = true
		sprite.modulate = Color(0.45, 0.4, 0.38)
		Fx.burst(get_parent(), global_position + Vector2(0, -30), &"build")
		Events.building_wrecked.emit(site_id)


func _on_building_upgraded(upgraded_site: String, level: int) -> void:
	if upgraded_site != site_id:
		return
	hp = get_max_hp() if not _wrecked else hp
	Events.building_health_changed.emit(site_id, hp, get_max_hp())
	if building_scene and building_scene.has_method("set_level"):
		building_scene.call("set_level", level)
	Fx.pop(sprite, 0.2)
	Fx.burst(get_parent(), global_position + Vector2(0, -90), &"sparkle")


## Free repairs at dawn (GameConfig.BUILDING_DAWN_REPAIR).
func _on_day_started(_day: int) -> void:
	if get_building() == null or not GameConfig.BUILDING_DAWN_REPAIR:
		return
	var was_wrecked := _wrecked
	_wrecked = false
	sprite.modulate = Color.WHITE
	hp = get_max_hp()
	Events.building_health_changed.emit(site_id, hp, get_max_hp())
	if was_wrecked:
		Events.building_repaired.emit(site_id)
