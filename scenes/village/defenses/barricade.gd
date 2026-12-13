class_name SpikeBarricade
extends DefenseBase
## v0.7 [V2 DEFENSES]: the Spike Barricade, a wall of sharpened logs. The lot's
## footprint (BuildingData.footprint) is solid, so raiders have to walk around
## it or break it; anyone pressing against it gets spiked every spike_tick, and
## every hit it takes pricks the nearest attacker back (thorns). Looks: intact,
## battered (below half HP: _dmg art), rubble when wrecked (then it no longer
## blocks; the lot puts it back at dawn).
## Stats: GameConfig.DEFENSE_STATS.barricade (spike_damage, spike_tick, ...).

## Below this share of HP it shows the battered art.
const DAMAGED_AT := 0.5

## Spike hits / thorn pricks dealt (tests read these).
var spike_hits: int = 0
var thorn_hits: int = 0

var _spike_left: float = 0.0
var _wobble: Tween = null


func _apply_level() -> void:
	ring_radius = 0.0


func base_texture_path() -> String:
	if is_wrecked():
		return DefenseArt.DIR + "barricade_wreck.png"
	var damaged := site != null and site.hp > 0 and site.hp < site.get_max_hp() * DAMAGED_AT
	return DefenseArt.base_path(building_id, level, "_dmg" if damaged else "")


func smoke_point() -> Vector2:
	return Vector2(randf_range(-40.0, 40.0), -14)


## The solid part (world rect: the lot's footprint around its body shape).
func footprint_rect() -> Rect2:
	var data := site.get_building() if site else null
	var size := data.footprint if data else Vector2(120, 22)
	var center := site.body_shape.global_position if site and site.body_shape else global_position + Vector2(0, -8)
	return Rect2(center - size * 0.5, size)


## Ground distance from `point` to the wall (0 = touching or inside).
func distance_to_wall(point: Vector2) -> float:
	var rect := footprint_rect()
	var nearest := Vector2(clampf(point.x, rect.position.x, rect.end.x), clampf(point.y, rect.position.y, rect.end.y))
	return ground_dist(point, nearest)


func _physics_process(delta: float) -> void:
	if not is_active():
		_spike_left = 0.0
		return
	_spike_left -= delta
	if _spike_left > 0.0:
		return
	_spike_left = stat(&"spike_tick")
	var reach := stat(&"spike_reach")
	var damage := roundi(stat(&"spike_damage"))
	var rect := footprint_rect()
	for node in get_tree().get_nodes_in_group(&"enemy"):
		var body := node as Node2D
		if not is_valid_target(body) or distance_to_wall(body.global_position) > reach:
			continue
		var from := Vector2(clampf(body.global_position.x, rect.position.x, rect.end.x), rect.get_center().y)
		if Combat.try_hit_defense(body, damage, self, from, 90.0):
			spike_hits += 1


## Every hit the wall takes pricks the nearest raider (thorns).
func _on_damaged(_amount: int) -> void:
	var hit_at := global_position + Vector2(randf_range(-45.0, 45.0), -30.0)
	Fx.burst(fx_parent(), hit_at, &"wood", Color.WHITE, 0.7)
	Events.sfx_cue.emit(&"barricade_hit", hit_at)
	_wiggle()
	if not is_active():
		return
	var reach := stat(&"thorns_reach")
	var best: Node2D = null
	var best_dist := INF
	for node in get_tree().get_nodes_in_group(&"enemy"):
		var body := node as Node2D
		if not is_valid_target(body):
			continue
		var dist := distance_to_wall(body.global_position)
		if dist <= reach and dist < best_dist:
			best = body
			best_dist = dist
	if best and Combat.try_hit_defense(best, roundi(stat(&"thorns")), self, footprint_rect().get_center(), 140.0):
		thorn_hits += 1


func _wiggle() -> void:
	if site == null or not is_instance_valid(site.sprite):
		return
	if _wobble and _wobble.is_valid():
		_wobble.kill()
	_wobble = site.sprite.create_tween()
	_wobble.tween_property(site.sprite, "rotation", 0.025, 0.04)
	_wobble.tween_property(site.sprite, "rotation", -0.015, 0.06)
	_wobble.tween_property(site.sprite, "rotation", 0.0, 0.08)


func _on_wreck_changed(wrecked: bool) -> void:
	# Rubble doesn't block (the lot makes the footprint solid again at dawn).
	if site and site.body:
		site.body.collision_layer = 0 if wrecked else 8
	if wrecked and site:
		site.sprite.modulate = Color.WHITE
		Fx.burst(fx_parent(), global_position + Vector2(0, -20), &"debris", Color.WHITE, 1.0)
		Fx.burst(fx_parent(), global_position + Vector2(0, -20), &"wood", Color.WHITE, 1.2)
