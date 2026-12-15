class_name WildRuins
extends Node2D
## v0.12 WILD: the ruins in the south-east meadow (GameConfig.WILD_RUINS_POS): broken
## pillars and, every day, WILD_DIG_SPOTS_PER_DAY dig spots (DigSpot) at new places.
## Three relics lie here over a run (GameConfig.WILD_RUINS_RELICS): the next one sits under
## one of today's spots once the day number reaches WILD_RUINS_RELIC_DAYS[relics found so
## far]; every other spot gives a small find (WILD_DIG_LOOT). Which spots, and which one
## holds the relic, is seeded by the day (the same after a load).
## Saved in the "wild" extras: "relics" (found at the ruins this run), "dig": {"day", "dug": [index]}.
## A relic: the item, Medals "relics_found", progress &"explore", Events.relic_found, a banner.

const ART := "res://assets/sprites/wild/hd/"
## [art, position, solid footprint].
const DECOR := [
	["ruin_pillar_a", Vector2(-92, -30), Vector2(30, 12)],
	["ruin_slab", Vector2(6, -62), Vector2(96, 12)],
	["ruin_pillar_b", Vector2(118, -34), Vector2(60, 12)],
	["ruin_pillar_a", Vector2(196, -58), Vector2(30, 12)],
]

var spots: Array[DigSpot] = []
var _built_day: int = -1


func _ready() -> void:
	y_sort_enabled = true
	add_to_group("wild_ruins")
	for i in DECOR.size():
		var def: Array = DECOR[i]
		var holder := Node2D.new()
		holder.name = "Decor%d" % i
		holder.position = def[1]
		var sprite := Sprite2D.new()
		sprite.texture = load(ART + String(def[0]) + ".png")
		sprite.scale = Vector2(0.5, 0.5)
		sprite.flip_h = i == 3
		holder.add_child(sprite)
		var body := StaticBody2D.new()
		body.collision_layer = 8
		body.collision_mask = 0
		var shape := CollisionShape2D.new()
		var rect := RectangleShape2D.new()
		rect.size = def[2]
		shape.shape = rect
		shape.position = Vector2(0, -2)
		body.add_child(shape)
		holder.add_child(body)
		add_child(holder)
	Events.day_started.connect(func(_day: int) -> void: refresh())
	Events.game_loaded.connect(refresh)
	refresh()


func get_relics_found() -> int:
	return int(GameState.peek_wild().get("relics", 0))


## Today's spot indices (into GameConfig.WILD_DIG_SPOTS).
func get_today_indices() -> Array[int]:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash([GameState.day_number, 4409])
	var all: Array[int] = []
	for i in GameConfig.WILD_DIG_SPOTS.size():
		all.append(i)
	var picks: Array[int] = []
	while picks.size() < GameConfig.WILD_DIG_SPOTS_PER_DAY and not all.is_empty():
		picks.append(all.pop_at(rng.randi_range(0, all.size() - 1)))
	return picks


## The index of the spot that holds a relic today, or -1.
func get_relic_index() -> int:
	var found := get_relics_found()
	if found >= GameConfig.WILD_RUINS_RELICS.size() or GameState.day_number < GameConfig.WILD_RUINS_RELIC_DAYS[found]:
		return -1
	var picks := get_today_indices()
	return picks[hash([GameState.day_number, 271]) % picks.size()]


func _dug_today() -> Array[int]:
	var dig: Variant = GameState.peek_wild().get("dig")
	var out: Array[int] = []
	if dig is Dictionary and int(dig.get("day", -1)) == GameState.day_number and dig.get("dug") is Array:
		for v in dig["dug"]:
			out.append(int(v))
	return out


## Lays out today's spots (dawn, a load, the first frame).
func refresh() -> void:
	for spot in spots:
		if is_instance_valid(spot):
			spot.queue_free()
	spots.clear()
	_built_day = GameState.day_number
	var dug := _dug_today()
	for index in get_today_indices():
		var spot := DigSpot.make(index, GameConfig.WILD_DIG_SPOTS[index], self)
		add_child(spot)
		if dug.has(index):
			spot.set_dug(true)
		spots.append(spot)


## A spot was dug open: book it and hand out what was in it.
func open_spot(spot: DigSpot) -> void:
	var relic_index := get_relic_index()
	var wild := GameState.get_extra(&"wild")
	var dig: Variant = wild.get("dig")
	if not (dig is Dictionary) or int(dig.get("day", -1)) != GameState.day_number:
		dig = {"day": GameState.day_number, "dug": []}
		wild["dig"] = dig
	dig["dug"].append(spot.index)
	var at := spot.global_position
	Events.progress_made.emit(&"explore", 1)
	if spot.index == relic_index:
		var found := get_relics_found()
		var relic: StringName = GameConfig.WILD_RUINS_RELICS[found]
		wild["relics"] = found + 1
		GameState.add_item(relic, 1)
		Medals.bump("relics_found")
		Events.relic_found.emit(relic, at)
		Events.sfx_cue.emit(&"relic_found", at)
		Fx.burst(self, at + Vector2(0, -16), &"golden", Color.WHITE, 1.6)
		Fx.float_text(self, at + Vector2(0, -40), "+1 %s" % WildNode.item_name(relic), Color(1.0, 0.86, 0.3))
		Events.banner_requested.emit(tr("RELIC FOUND!"), WildNode.item_name(relic), Color(1.0, 0.82, 0.3))
		if not Arcade.paused:
			Arcade.add_score(GameConfig.WILD_RELIC_SCORE, at + Vector2(0, -60), &"relic")
		return
	var loot := _roll_loot(hash([GameState.day_number, spot.index, 97]))
	var kind: StringName = loot[0]
	var amount: int = loot[1]
	if kind == &"coins":
		GameState.add_coins(amount)
		Events.coin_burst.emit(at + Vector2(0, -12), amount)
		Fx.float_text(self, at + Vector2(0, -34), tr("+%d coins") % amount, Color(1.0, 0.86, 0.3))
	else:
		GameState.add_item(kind, amount)
		Fx.float_text(self, at + Vector2(0, -34), "+%d %s" % [amount, WildNode.item_name(kind)], Color(0.9, 0.9, 0.86))


## [kind, amount] from GameConfig.WILD_DIG_LOOT by weight; `seed_value` decides.
func _roll_loot(seed_value: int) -> Array:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var total := 0
	for row: Array in GameConfig.WILD_DIG_LOOT:
		total += int(row[0])
	var pick := rng.randi_range(1, total)
	for row: Array in GameConfig.WILD_DIG_LOOT:
		pick -= int(row[0])
		if pick <= 0:
			return [row[1], rng.randi_range(int(row[2]), int(row[3]))]
	return [&"stone", 1]
