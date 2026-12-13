class_name DefenseRangePreview
extends Node2D
## v0.7 [V2 DEFENSES]: a range ring preview on a lot, for the build menu (U1):
## "this is how far a Spore Turret here would reach". Shows the ring of
## `building_id` at `level` (GameConfig.DEFENSE_STATS range; the mortar also shows
## its dead zone), and removes itself when any menu closes
## (Events.menu_visibility_changed(false)), when something is built on the lot,
## or after `seconds`. Built defenses show their own ring while their lot's menu
## is open (DefenseBase), so this is only needed for an empty lot.
##   DefenseRangePreview.show_on(site, &"mortar")      # build menu: card hovered
##   DefenseRangePreview.clear(site)                   # card unhovered

const NODE_NAME := "DefenseRangePreview"

var radius: float = 0.0
var min_radius: float = 0.0
var _phase: float = 0.0
var _alpha: float = 0.0
var _left: float = 30.0


## Shows (or replaces) the preview ring on `site` (a BuildSite). Returns it, or
## null if `building_id` has no range (barricade) or isn't a defense.
static func show_on(site: Node2D, building_id: StringName, level: int = 1, seconds: float = 30.0) -> DefenseRangePreview:
	clear(site)
	if site == null:
		return null
	var reach := range_of(building_id, level)
	if reach <= 0.0:
		return null
	var preview := DefenseRangePreview.new()
	preview.name = NODE_NAME
	preview.radius = reach
	preview.min_radius = GameState.get_defense_stat(building_id, &"min_range", level)
	preview._left = seconds
	preview.z_index = -2
	preview.material = MayhemFx.unshaded_material(false)
	site.add_child(preview)
	return preview


static func clear(site: Node2D) -> void:
	if site == null:
		return
	var old := site.get_node_or_null(NODE_NAME)
	if old:
		old.name = NODE_NAME + "_old"
		old.queue_free()


## Ground range (px) of a defense at `level`; 0 = none.
static func range_of(building_id: StringName, level: int = 1) -> float:
	return GameState.get_defense_stat(building_id, &"range", level)


func _ready() -> void:
	Events.menu_visibility_changed.connect(_on_menu_visibility_changed)
	Events.building_built.connect(_on_building_built)


func _process(delta: float) -> void:
	_left -= delta
	if _left <= 0.0:
		queue_free()
		return
	_alpha = minf(1.0, _alpha + delta * 5.0)
	_phase = fmod(_phase + delta * 0.25, TAU)
	modulate = MayhemFx.unlit(0.85)
	queue_redraw()


func _draw() -> void:
	draw_set_transform(Vector2.ZERO, 0.0, Vector2(1.0, GameConfig.DEFENSE_GROUND_SQUASH))
	draw_circle(Vector2.ZERO, radius, Color(DefenseBase.RING_COLOR, 0.1 * _alpha))
	MayhemFx.draw_dashed_ring(self, radius, Color(DefenseBase.RING_COLOR, 0.75 * _alpha), 3.0, 56, _phase)
	if min_radius > 0.0:
		MayhemFx.draw_dashed_ring(self, min_radius, Color(DefenseBase.MIN_RING_COLOR, 0.6 * _alpha), 2.0, 20, -_phase)


func _on_menu_visibility_changed(menu_open: bool) -> void:
	if not menu_open:
		queue_free()


func _on_building_built(site_id: String, _building_id: StringName) -> void:
	if get_parent() and String(get_parent().name) == site_id:
		queue_free()
