class_name Sprinkler
extends Node2D
## v0.10 [FARM] The Sprinkler building's own scene (BuildingData.scene_path; the BuildSite
## adds it as "BuildingScene" and calls setup() / set_level()). A water tower on a village
## lot that waters by itself: every GameState.get_sprinkler_interval() seconds it picks up
## to get_sprinkler_spots() thirsty plants on the nearest get_sprinkler_fields() unlocked
## fields and sends each a little water arc from the pipe head at that field (FieldNozzle,
## made by FarmWorks). The plant is watered when the arc lands. It doesn't use the
## watering can. Levels: more fields, more plants per pulse, shorter interval
## (GameConfig.SPRINKLER_*). A wrecked sprinkler stops until it is rebuilt at dawn.
##
## Scripted runs: it only runs when GameState.sprinkler_enabled_override says so (-1 =
## automatic: off while Arcade.paused). pulse() can always be called by hand.

## The brass heads on the tower per level, world px from the lot's origin
## (tools/render_v10_farm.py prints them: keep in sync).
const NOZZLES := {
	1: [Vector2(38.0, -28.8)],
	2: [Vector2(38.0, -28.8), Vector2(-38.0, -25.0)],
	3: [Vector2(38.0, -28.8), Vector2(-38.0, -25.0), Vector2(0.0, -118.4)],
}

var site: Node = null
var level: int = 1
## Plants watered since it was built (tests).
var watered: int = 0

var _cooldown: float = 0.0
var _fields: Array = []


func setup(p_site: Node) -> void:
	site = p_site
	_cooldown = GameState.get_sprinkler_interval(get_site_id()) * 0.5


func set_level(p_level: int) -> void:
	level = clampi(p_level, 1, NOZZLES.size())


func get_site_id() -> String:
	return str(site.get("site_id")) if site != null and "site_id" in site else ""


func _exit_tree() -> void:
	_claim([])


func _process(delta: float) -> void:
	if not is_running():
		if not _fields.is_empty():
			_claim([])
		return
	if _fields.is_empty():
		_claim(get_fields())
	_cooldown -= delta
	if _cooldown <= 0.0:
		_cooldown = GameState.get_sprinkler_interval(get_site_id())
		pulse()


## Built, not wrecked, and allowed to run by itself right now.
func is_running() -> bool:
	if not is_working():
		return false
	if GameState.sprinkler_enabled_override == 0 or GameState.sprinkler_enabled_override == 1:
		return GameState.sprinkler_enabled_override == 1
	return not Arcade.paused


func is_working() -> bool:
	return site != null and is_instance_valid(site) and site.has_method("is_working") and site.is_working()


## The unlocked red fields it reaches: the nearest get_sprinkler_fields() ones.
func get_fields() -> Array:
	var plots: Array = []
	if not is_inside_tree():
		return plots
	for plot in get_tree().get_nodes_in_group("red_plot"):
		if plot.has_method("is_unlocked") and plot.is_unlocked():
			plots.append(plot)
	var here := global_position
	plots.sort_custom(func(a: Node2D, b: Node2D) -> bool:
		return a.global_position.distance_squared_to(here) < b.global_position.distance_squared_to(here))
	return plots.slice(0, GameState.get_sprinkler_fields(get_site_id()))


## One round of watering. Returns how many thirsty plants got an arc (0 = nothing dry).
func pulse() -> int:
	if not is_working():
		return 0
	var fields := get_fields()
	_claim(fields)
	var works := _works()
	var budget := GameState.get_sprinkler_spots(get_site_id())
	var done := 0
	var last: Node2D = null
	for plot in fields:
		if done >= budget:
			break
		var nozzle: FieldNozzle = works.get_nozzle(plot) if works != null else null
		for spot in plot.get_thirsty_spots():
			if done >= budget:
				break
			var land := func() -> void:
				if is_instance_valid(spot) and spot.is_growing():
					spot.water_plant()
			if nozzle != null:
				nozzle.spray(spot.global_position, GameConfig.SPRINKLER_ARC_SEC, land)
			else:
				land.call()
			done += 1
			last = spot
	if done > 0:
		watered += done
		Medals.bump("sprinkler_waters", done)
		Events.sprinkler_watered.emit(get_site_id(), done)
		Events.sfx_cue.emit(&"sprinkler", last.global_position)
		_puff()
	return done


## The tower's own heads spit a few drops when it pumps.
func _puff() -> void:
	var parent := site.get_parent() if site != null and site.get_parent() != null else get_parent()
	for offset: Vector2 in NOZZLES.get(level, NOZZLES[1]):
		var from := global_position + offset
		for side in [-1.0, 1.0]:
			WaterArc.spawn(parent, from, global_position + Vector2(offset.x + side * 26.0, 4.0), 0.4)
		Fx.burst(parent, from, &"water", Color.WHITE, 0.4)


func _works() -> Node:
	return get_tree().get_first_node_in_group("farm_works") if is_inside_tree() else null


## Tells FarmWorks which fields this sprinkler covers (they show a pipe head).
func _claim(fields: Array) -> void:
	_fields = fields
	var works := _works()
	if works != null and works.has_method("claim_nozzles"):
		works.claim_nozzles(self, fields)
