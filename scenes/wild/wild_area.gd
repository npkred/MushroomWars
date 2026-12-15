class_name WildArea
extends Node2D
## v0.12 WILD: the slot Overworld/YSort/Wild (y-sorted, children at world positions). It
## builds everything of the stream in the east half of the south meadow:
##   * rocks, ore veins, a crystal cluster and fiber reeds (WildNode, from
##     GameConfig.WILD_MEADOW_NODES; named Node0.. = their save keys), which come back at
##     dawn after their kind's respawn_days;
##   * the mine entrance (WildUse) and the mine itself (MineRoom, a room at WILD_MINE_ORIGIN);
##   * the ruins with their dig spots (WildRuins);
##   * the meadow's creatures (WildCreature): puffmoths and horn beetles from dawn, crop
##     slugs a little into the day (from day WILD_SLUG_FIRST_DAY), night stalkers at dusk
##     (from night WILD_STALKER_FIRST_NIGHT). Counts: GameState.get_creature_count().
## Creatures are off in scripted runs (Arcade.paused) unless `enabled_override` is set, and
## on the tutorial's guided day. Everything else is always there.
## Saved in the "wild" extras (GameState.peek_wild() reads): "nodes" {node name: day it was
## mined}, plus MineRoom's and WildRuins' keys. Creatures are not saved: a load spawns the
## set of the current phase again.

const ART := "res://assets/sprites/wild/hd/"

## null = follow Arcade.paused; true / false = tests decide.
var enabled_override: Variant = null
var nodes: Array[WildNode] = []
var creatures: Array[WildCreature] = []
var mine: MineRoom
var entrance: WildUse
var ruins: WildRuins

var _slug_left: float = -1.0
var _rng := RandomNumberGenerator.new()


func _ready() -> void:
	add_to_group("wild_area")
	_build_nodes()
	_build_mine()
	ruins = WildRuins.new()
	ruins.name = "Ruins"
	ruins.position = GameConfig.WILD_RUINS_POS - global_position
	add_child(ruins)
	Events.day_started.connect(_on_day_started)
	Events.night_started.connect(_on_night_started)
	Events.game_loaded.connect(sync_nodes)
	sync_nodes()
	Events.nav_changed.emit()


func is_live() -> bool:
	if enabled_override != null:
		return bool(enabled_override)
	return not Arcade.paused


func _tutorial_active() -> bool:
	var tutorial := get_tree().get_first_node_in_group("tutorial")
	return tutorial != null and tutorial.has_method("is_active") and tutorial.is_active()


# --- Rocks, veins, reeds ------------------------------------------------------------------

func _build_nodes() -> void:
	for i in GameConfig.WILD_MEADOW_NODES.size():
		var def: Array = GameConfig.WILD_MEADOW_NODES[i]
		var node := WildNode.make(def[0], (def[1] as Vector2) - global_position)
		node.name = "Node%d" % i
		node.sprite.flip_h = i % 2 == 1
		add_child(node)
		node.mined_out.connect(_on_node_mined)
		nodes.append(node)


func get_node_of_kind(kind: StringName) -> WildNode:
	for node in nodes:
		if node.kind == kind and not node.mined:
			return node
	return null


func _on_node_mined(node: WildNode) -> void:
	var wild := GameState.get_extra(&"wild")
	if not (wild.get("nodes") is Dictionary):
		wild["nodes"] = {}
	wild["nodes"][String(node.name)] = GameState.day_number


## Shows every node the way the saved state says (a load, the first frame) and brings back
## the ones whose time is up.
func sync_nodes() -> void:
	var saved: Variant = GameState.peek_wild().get("nodes")
	var mined: Dictionary = saved if saved is Dictionary else {}
	for node in nodes:
		var key := String(node.name)
		if not mined.has(key):
			node.set_mined(false)
			continue
		var days := int(GameConfig.WILD_NODE_KINDS[node.kind].get("respawn_days", 2))
		if GameState.day_number - int(mined[key]) >= days:
			mined.erase(key)
			if node.mined:
				node.restore()
			else:
				node.set_mined(false)
		else:
			node.set_mined(true)


# --- The mine -------------------------------------------------------------------------------

func _build_mine() -> void:
	mine = MineRoom.new()
	mine.name = "Mine"
	mine.position = GameConfig.WILD_MINE_ORIGIN - global_position
	add_child(mine)
	entrance = WildUse.make(load(ART + "mine_entrance.png"), GameConfig.WILD_MINE_ENTRANCE_POS - global_position,
		Vector2(86, 60), Vector2(0, 36), Vector2(218, 40), Vector2(8, -8))
	entrance.name = "MineEntrance"
	entrance.add_to_group("mine_entrance")
	entrance.prompt_fn = func() -> String: return "[E] Enter the mine" if get_mine_problem() == "" else "[E] The mine"
	entrance.use_fn = func(_player: Node) -> void: enter_mine()
	add_child(entrance)


## "" = you may go down now; else the line to show.
func get_mine_problem() -> String:
	if GameState.is_game_over:
		return "The mine is closed."
	if _tutorial_active():
		return "The mine can wait: finish your first day first."
	return ""


## Through the entrance: floor 1 (the cart inside rides deeper).
func enter_mine() -> void:
	var problem := get_mine_problem()
	if problem != "":
		Events.show_message.emit(problem)
		return
	mine.go_to_floor(1)
	Events.travel_requested.emit(mine.get_entry_position(), mine)
	if TimeManager.is_night():
		Events.show_message.emit("It is night up top: nobody guards your village while you dig!")


# --- Creatures --------------------------------------------------------------------------------

## Puts one creature in the meadow (also for tests and other streams). Not saved.
func spawn_creature(kind: StringName, world_pos: Vector2) -> WildCreature:
	var home: Rect2 = GameConfig.WALK_AREA if kind == &"slug" else GameConfig.WILD_MEADOW_RECT
	var c := WildCreature.make(kind, world_pos - global_position, home)
	add_child(c)
	c.gone.connect(func(who: Node, _pos: Vector2) -> void: creatures.erase(who))
	creatures.append(c)
	return c


func count_creatures(kind: StringName) -> int:
	var n := 0
	for c in creatures:
		if is_instance_valid(c) and c.kind == kind and not c.is_knocked_out():
			n += 1
	return n


func clear_creatures(kinds: Array[StringName] = [], quiet: bool = true) -> void:
	for c in creatures.duplicate():
		if is_instance_valid(c) and (kinds.is_empty() or kinds.has(c.kind)):
			c.vanish(quiet)


func _spot(area: Rect2) -> Vector2:
	var p := Vector2(_rng.randf_range(area.position.x, area.end.x), _rng.randf_range(area.position.y, area.end.y))
	return Nav.nearest_walkable(p)


func _spawn_some(kind: StringName, count: int, area: Rect2) -> void:
	for i in count:
		spawn_creature(kind, _spot(area))


func _on_day_started(_day: int) -> void:
	sync_nodes()
	_slug_left = -1.0
	clear_creatures([], true)
	if not is_live() or _tutorial_active() or GameState.is_game_over:
		return
	_rng.seed = hash([GameState.day_number, 5501])
	var meadow: Rect2 = GameConfig.WILD_MEADOW_RECT
	_spawn_some(&"puff", GameState.get_creature_count(GameConfig.WILD_DAY_PUFFS), meadow)
	_spawn_some(&"beetle", GameState.get_creature_count(GameConfig.WILD_DAY_BEETLES), meadow.grow_individual(-500, 0, 0, 0))
	if GameState.day_number >= GameConfig.WILD_SLUG_FIRST_DAY:
		_slug_left = GameConfig.WILD_SLUG_DELAY_SEC * (0.3 if TimeManager.resuming else 1.0)


func _on_night_started(_night: int) -> void:
	_slug_left = -1.0
	clear_creatures([&"puff", &"stalker"], false)
	if not is_live() or _tutorial_active() or GameState.is_game_over:
		return
	if GameState.day_number < GameConfig.WILD_STALKER_FIRST_NIGHT:
		return
	_rng.seed = hash([GameState.day_number, 5519])
	var meadow: Rect2 = GameConfig.WILD_MEADOW_RECT
	var before := creatures.size()
	_spawn_some(&"stalker", GameState.get_creature_count(GameConfig.WILD_NIGHT_STALKERS), meadow.grow_individual(-700, -120, 0, 0))
	if creatures.size() > before:
		Events.sfx_cue.emit(&"stalker_arrive", creatures[-1].global_position)


func _process(delta: float) -> void:
	if _slug_left < 0.0:
		return
	_slug_left -= delta
	if _slug_left > 0.0:
		return
	_slug_left = -1.0
	if not is_live() or not TimeManager.is_day():
		return
	var meadow: Rect2 = GameConfig.WILD_MEADOW_RECT
	var edge := Rect2(meadow.position.x, meadow.position.y, 700.0, 80.0)
	_spawn_some(&"slug", GameState.get_creature_count(GameConfig.WILD_DAY_SLUGS), edge)
