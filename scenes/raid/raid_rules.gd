class_name RaidRules
extends RefCounted
## v0.10 [RAID]: the one-line hooks other scripts call, so the raid logic stays in
## scenes/raid/ and scenes/village/blue_camp/:
##   WaveDirector.start_night()  -> RaidRules.weaken_plan(plan, night)
##   WaveDirector.spawn_raider() -> RaidRules.brief_raider(raider, self)
##   Helper._raid()              -> night_job.tick(delta)   (ThiefJob)
##   Raider._physics_process()   -> field_job.tick(delta)   (FieldRaidJob)
## plus small helpers shared by the raid scripts and the blue camp. Autoload-free statics.


## The Main/Raid director (RaidDirector), or null in a scene without one.
static func director(tree: SceneTree) -> Node:
	if tree == null or tree.current_scene == null:
		return null
	return tree.current_scene.get_node_or_null("Raid")


## True while the raid features that act on their own may run (thieves, field raiders,
## his sentries): the director's rule (off while Arcade.paused unless its enabled_override).
static func is_enabled(tree: SceneTree) -> bool:
	var raid := director(tree)
	if raid != null and raid.has_method(&"is_enabled"):
		return bool(raid.call(&"is_enabled"))
	return not Arcade.paused


## WaveDirector.start_night(): every hut that still lies in ruins from an earlier night
## sends fewer raiders (GameState.get_raid_wave_cut). They are taken from the biggest
## waves, a grunt first, never a wave's last raider. Returns how many were removed.
## Nothing changes while no hut is down.
static func weaken_plan(plan: Array, night: int) -> int:
	var cut := GameState.get_raid_wave_cut(night)
	var removed := 0
	while removed < cut:
		var best := -1
		for i in plan.size():
			var size := (plan[i] as Array).size()
			if size > 1 and (best < 0 or size > (plan[best] as Array).size()):
				best = i
		if best < 0:
			break
		var wave: Array = plan[best]
		var at := wave.rfind(&"grunt")
		wave.remove_at(at if at >= 0 else wave.size() - 1)
		removed += 1
	return removed


## WaveDirector.spawn_raider(): the director may send this raider to your fields first.
static func brief_raider(raider: Node, waves: Node) -> void:
	var raid := director(waves.get_tree()) if waves != null and waves.is_inside_tree() else null
	if raid != null and raid.has_method(&"brief_raider"):
		raid.call(&"brief_raider", raider, waves)


## A first-time hint, shown once per run (remembered in the "raid" extras). Never in
## scripted runs (same switch as the rest of the raid features).
static func tip(tree: SceneTree, id: String, text: String) -> void:
	if not is_enabled(tree):
		return
	var raid := GameState.get_extra(&"raid")
	if not (raid.get("tips") is Dictionary):
		raid["tips"] = {}
	var tips: Dictionary = raid["tips"]
	if tips.has(id):
		return
	tips[id] = true
	Events.show_message.emit(text)


## Every crop spot of your unlocked fields.
static func red_spots(tree: SceneTree) -> Array:
	var list: Array = []
	if tree == null:
		return list
	for plot in tree.get_nodes_in_group("red_plot"):
		if plot.has_method("is_unlocked") and not plot.call("is_unlocked"):
			continue
		var spots = plot.get("spots")
		if spots is Array:
			list.append_array(spots)
	return list


## True if `spot` holds what a field raider wants: a bloom (want_bloom) or any plant.
static func spot_has(spot: Node, want_bloom: bool) -> bool:
	if spot == null or not is_instance_valid(spot) or not spot.is_inside_tree():
		return false
	if spot.is_in_group(&"scarecrow_guarded"):  # v0.11 [CRAFT]: a scarecrow watches this field
		return false
	var stage: int = spot.get("stage")
	return stage == CropSpot.Stage.BLOOMING if want_bloom else stage != CropSpot.Stage.EMPTY
