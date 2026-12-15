extends Node2D
## The neighbor's side of the arms race: his village, its huts and his minions.
## At dawn (and when the world loads) he hires up to
## GameState.get_blue_minion_target() minions: one hut appears per minion.
## So when you build a hut, he answers the next morning.
##
## v0.7 (V1): his village grows too. GameState.get_blue_village_level() rises
## with the days (and never lags far behind yours): more huts and minions,
## camp decor per level (banner + campfire, watchtower, palisade, totem) and
## unarmed blue villagers walking around by day (they sleep at night).
## Emits Events.blue_village_level_changed(level) (once on load, then when it grows).
##
## Children: Hut1..Hut7 (Sprite2D + Body), shown as he hires; Lv<N><Thing>
## anchors that get their art when the blue village reaches level N.
##
## v0.10 [RAID]: the huts and the Spore Sentry (Lv2Sentry) are BlueBuildings: their art
## follows his village level, they have health at night and can be wrecked (see
## blue_building.gd, blue_sentry.gd). This script tells them when they stand, his
## level, and at dawn (or after loading) to repair / rebuild from the saved state.

const HELPER_SCENE := preload("res://scenes/characters/helper/helper.tscn")
const VILLAGER_SCENE := preload("res://scenes/village/villager/villager.tscn")
const ART_DIR := "res://assets/sprites/village/hd/"
const LOOKS: Array[StringName] = [&"villager_blue_1", &"villager_blue_2", &"villager_blue_3"]
## Decor anchor name prefix -> art file (blue_<thing>.png). Footprint for solid ones.
const DECOR_ART := {
	"Banner": "blue_banner", "Campfire": "blue_campfire", "Tower": "blue_tower",
	"Fence": "blue_fence", "Totem": "blue_totem",
}
const DECOR_SOLID := {"Tower": Vector2(64, 20), "Fence": Vector2(120, 14)}
## Where blue villagers like to hang around.
const SPOTS: Array[Vector2] = [Vector2(1250, 800), Vector2(1400, 760), Vector2(1520, 830), Vector2(1640, 740),
	Vector2(1760, 820), Vector2(1100, 900), Vector2(1450, 680), Vector2(1700, 880)]

var minions: Array[Helper] = []
var villagers: Array[Villager] = []
var level: int = 0
var _rng := RandomNumberGenerator.new()
var _chat_timer: float = 4.0


func _ready() -> void:
	add_to_group("blue_camp")
	_rng.seed = 9137
	Events.day_started.connect(_on_day_started)
	Events.night_started.connect(_on_night_started)
	Events.game_loaded.connect(func() -> void:
		_sync_level(false)
		_sync_buildings(false, false))
	for hut in _huts():
		_show_hut(hut, false)
	_make_decor()
	hire_up_to_target.call_deferred(false)
	_sync_level.call_deferred(false)


func _huts() -> Array[Node2D]:
	var list: Array[Node2D] = []
	for child in get_children():
		if child.name.begins_with("Hut"):
			list.append(child)
	return list


func _show_hut(hut: Node2D, on: bool) -> void:
	(hut as BlueBuilding).set_standing(on)


## v0.10 [RAID]: every building of his that can be wrecked (huts, the sentry).
func get_buildings() -> Array[BlueBuilding]:
	var list: Array[BlueBuilding] = []
	for child in get_children():
		if child is BlueBuilding:
			list.append(child)
	return list


## v0.10 [RAID]: buildings catch up with the saved state. dawn = last night's dents are
## repaired and ruins whose time is up stand again (animate shows it).
func _sync_buildings(dawn: bool, animate: bool) -> void:
	var changed := false
	for building in get_buildings():
		if (building.repair_at_dawn(animate) if dawn else building.sync_state(false)) and building.is_standing():
			changed = true
	if changed:
		Events.nav_changed.emit()


func hire_up_to_target(announce: bool) -> void:
	var huts := _huts()
	var target := mini(GameState.get_blue_minion_target(), huts.size())
	var hired := 0
	while minions.size() < target:
		var hut := huts[minions.size()]
		_show_hut(hut, true)
		var minion := HELPER_SCENE.instantiate() as Helper
		minion.setup(GameConfig.Team.BLUE, GameConfig.HelperJob.MINION, hut.global_position + Vector2(0, 26), minions.size())
		get_parent().add_child(minion)
		minions.append(minion)
		if announce:
			Fx.pop(hut, 0.25)
			Fx.burst(get_parent(), hut.global_position + Vector2(0, -20), &"build")
		Events.helper_hired.emit(GameConfig.Team.BLUE, GameConfig.HelperJob.MINION)
		hired += 1
	if hired > 0:
		Events.nav_changed.emit()  # v0.10: new solid huts
	if announce and hired > 0:
		Events.show_message.emit(tr("The blue neighbor hired %s! He has %d now.") % ["a minion" if hired == 1 else tr("%d minions") % hired, minions.size()])


func _on_day_started(_day: int) -> void:
	hire_up_to_target(not TimeManager.resuming)
	_sync_level(not TimeManager.resuming)
	_sync_buildings(true, not TimeManager.resuming)
	for v in villagers:
		if is_instance_valid(v):
			v.begin_day()


func _on_night_started(_day: int) -> void:
	for v in villagers:
		if is_instance_valid(v):
			v.on_night_started()


# --- Village level ---------------------------------------------------------------

## Catches up with GameState.get_blue_village_level(): decor, villagers, signal.
func _sync_level(announce: bool) -> void:
	if not is_inside_tree():
		return
	var new_level := GameState.get_blue_village_level()
	var grew := new_level > level and level > 0
	var changed := new_level != level
	level = new_level
	for building in get_buildings():
		building.set_village_level(level)
	_refresh_decor(announce and grew)
	_sync_villagers()
	if changed:
		Events.blue_village_level_changed.emit(level)
	if announce and grew:
		Events.show_message.emit(tr("The blue village grew to Lv %d! More huts, more minions...") % level)
		Events.sfx_cue.emit(&"village_upgrade", global_position + Vector2(1500, 760))


func _make_decor() -> void:
	for child in get_children():
		if not child.name.begins_with("Lv") or child is BlueBuilding:
			continue  # (the Spore Sentry builds itself)
		var thing := String(child.name).substr(3)
		var art: String = DECOR_ART.get(thing, "")
		var tex := BuildingArt.load_tex(ART_DIR + art + ".png") if art != "" else null
		if tex == null:
			continue
		var shadow := Sprite2D.new()
		shadow.name = "Shadow"
		shadow.set_script(preload("res://scenes/buildings/common/ground_shadow.gd"))
		child.add_child(shadow)
		BuildingArt.place_shadow(shadow, BuildingArt.load_tex(ART_DIR + art + "_shadow.png"))
		var sprite := Sprite2D.new()
		sprite.name = "Sprite2D"
		child.add_child(sprite)
		BuildingArt.place(sprite, tex)
		var glow_tex := BuildingArt.load_tex(ART_DIR + art + "_glow.png")
		if glow_tex:
			var glow := Sprite2D.new()
			glow.name = "Glow"
			glow.set_script(preload("res://scenes/buildings/common/night_glow.gd"))
			sprite.add_child(glow)
			BuildingArt.place_glow(glow, sprite, glow_tex)
		if DECOR_SOLID.has(thing):
			var body := StaticBody2D.new()
			body.name = "Body"
			body.collision_layer = 0
			body.collision_mask = 0
			body.add_to_group("blue_building")  # v0.10: his own bullets fly through
			var shape := CollisionShape2D.new()
			var rect := RectangleShape2D.new()
			rect.size = DECOR_SOLID[thing]
			shape.shape = rect
			shape.position = Vector2(0, -8)
			body.add_child(shape)
			child.add_child(body)
		if thing == "Campfire":
			child.add_child(_fire_particles())
		(child as Node2D).visible = false


## The decor that belongs to the current level shows (pop + dust when it appears).
func _refresh_decor(animate: bool) -> void:
	for child in get_children():
		if not child.name.begins_with("Lv"):
			continue
		var need := int(String(child.name).substr(2, 1))
		var on := level >= need
		var was: bool = (child as Node2D).visible
		if child is BlueBuilding:
			(child as BlueBuilding).set_standing(on)
		else:
			(child as Node2D).visible = on
			var body := child.get_node_or_null("Body") as StaticBody2D
			if body:
				body.collision_layer = 8 if on else 0
		if on and not was:
			Events.nav_changed.emit()  # v0.10: something solid may have appeared
		if on and not was and animate:
			Fx.pop(child as Node2D, 0.3)
			Fx.burst(get_parent(), (child as Node2D).global_position + Vector2(0, -20), &"build")


func get_decor_visible() -> Array[String]:
	var list: Array[String] = []
	for child in get_children():
		if child.name.begins_with("Lv") and (child as Node2D).visible:
			list.append(String(child.name))
	return list


func _fire_particles() -> CPUParticles2D:
	var p := CPUParticles2D.new()
	p.name = "Embers"
	p.texture = Fx.TEX_SPARK
	p.amount = 10
	p.lifetime = 1.1
	p.position = Vector2(0, -16)
	p.direction = Vector2.UP
	p.spread = 25.0
	p.gravity = Vector2(0, -40)
	p.initial_velocity_min = 16.0
	p.initial_velocity_max = 40.0
	p.scale_amount_min = 0.12
	p.scale_amount_max = 0.3
	var grad := Gradient.new()
	grad.set_color(0, Color(1.0, 0.8, 0.35, 0.9))
	grad.set_color(1, Color(1.0, 0.3, 0.05, 0.0))
	p.color_ramp = grad
	var mat := CanvasItemMaterial.new()
	mat.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	p.material = mat
	return p


# --- Blue villagers ------------------------------------------------------------------

func _sync_villagers() -> void:
	var want := GameState.get_blue_villager_count()
	while villagers.size() < want:
		var slot := villagers.size()
		var v := VILLAGER_SCENE.instantiate() as Villager
		var names := VillageLines.BLUE_NAMES
		var home := _blue_home(slot)
		var size := lerpf(GameConfig.VILLAGER_SCALE.x, GameConfig.VILLAGER_SCALE.y, fposmod(slot * 0.618 + 0.1, 1.0))
		v.setup(GameConfig.Team.BLUE, slot, names[slot % names.size()], LOOKS[slot % LOOKS.size()], home, size)
		v.village = self
		v.position = home + Vector2(_rng.randf_range(-50, 50), _rng.randf_range(8, 30))
		get_parent().add_child(v)
		villagers.append(v)
	while villagers.size() > want:
		var v: Villager = villagers.pop_back()
		if is_instance_valid(v):
			v.queue_free()
	Events.population_changed.emit(GameConfig.Team.BLUE, villagers.size(), villagers.size())


func _blue_home(slot: int) -> Vector2:
	var shown: Array[Node2D] = []
	for hut in _huts():
		if hut.visible:
			shown.append(hut)
	if shown.is_empty():
		var house := get_tree().get_first_node_in_group("blue_house") as Node2D
		return (house.global_position if house else Vector2(962, 861)) + Vector2(-30 + 20 * slot, 20)
	return shown[slot % shown.size()].global_position + Vector2(-16 + 10 * (slot / shown.size()), 24)


## Where a blue villager walks next (Villager asks its village).
func random_spot(v: Villager) -> Vector2:
	var spot: Vector2 = v.home_position if _rng.randf() < 0.3 else SPOTS[_rng.randi() % SPOTS.size()]
	spot += Vector2(_rng.randf_range(-50, 50), _rng.randf_range(-10, 20))
	return spot.clamp(GameConfig.WALK_AREA.position, GameConfig.WALK_AREA.end)


func _process(delta: float) -> void:
	_chat_timer -= delta
	if _chat_timer > 0.0:
		return
	_chat_timer = _rng.randf_range(GameConfig.VILLAGER_CHAT_SEC.x, GameConfig.VILLAGER_CHAT_SEC.y)
	if not TimeManager.is_day() or villagers.is_empty():
		return
	if RedVillage.count_talking(get_tree()) >= GameConfig.VILLAGER_MAX_BUBBLES:
		return
	var player := get_tree().get_first_node_in_group("player") as Node2D
	if player == null:
		return
	for i in 3:
		var v: Villager = villagers[_rng.randi() % villagers.size()]
		if is_instance_valid(v) and v.can_chat() and v.global_position.distance_to(player.global_position) < GameConfig.VILLAGER_CHAT_RANGE:
			v.say(VillageLines.BLUE_LINES[_rng.randi() % VillageLines.BLUE_LINES.size()])
			return
