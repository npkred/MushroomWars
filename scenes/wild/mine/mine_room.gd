class_name MineRoom
extends Interior
## v0.12 WILD: the mine, a room in the same world (decision 0007) at
## GameConfig.WILD_MINE_ORIGIN, re-dressed for each of its WILD_MINE_FLOOR_COUNT floors
## (GameConfig.WILD_MINE_FLOORS: rocks, veins, crystals and creatures, more and meaner the
## deeper you go). You come in through the entrance in the east meadow (WildArea builds it),
## climb out by the ladder (a plain exit Door, so co-op player 2 can use it) and go down by
## the stairs, which appear when the floor's creatures are beaten or when you mine the one
## rock that hides them. From floor 1 the cart rides to the deepest floor reached this run.
## Floor 5 holds the Crystal Guardian: his hoard of crystals and the Crystal Crown (once a run).
## Time keeps running outside: nobody walks you out at dusk.
##
## A floor's layout is seeded by the day and the floor, so it is the same when you come
## back the same day: mined rocks stay mined, a cleared floor stays empty (saved in the
## "wild" extras under "mine": {"day", "mined": {floor: [rock index]}, "cleared": [floor]}).
## At dawn everything is new. "deepest" and "guardian" are kept for the run.

const ART := "res://assets/sprites/wild/hd/"
const SLOT_COLS := 7
const SLOT_ROWS := 4
const SLOT_ORIGIN := Vector2(330, 304)
const SLOT_STEP := Vector2(88, 62)
## What lives on the last floor once the guardian is gone.
const AFTER_GUARDIAN := {&"stalker": 2}

var floor_number: int = 1
var rocks: Array[WildNode] = []
var creatures: Array[WildCreature] = []
var stairs: WildUse
var cart: WildUse
var ladder: Door
var sign_label: Label


func _ready() -> void:
	room_size = GameConfig.WILD_MINE_ROOM_SIZE
	walk_rect = GameConfig.WILD_MINE_WALK_RECT
	display_name = "The Mine"
	y_sort_enabled = true
	add_to_group("mine_room")
	_build_fixed()
	super._ready()
	Events.night_started.connect(_on_night_started)


func get_exit_position() -> Vector2:
	return GameConfig.WILD_MINE_OUTSIDE_POS


func is_player_inside() -> bool:
	var player := get_tree().get_first_node_in_group("player")
	return player != null and player.get("current_interior") == self


func get_deepest() -> int:
	return GameState.get_mine_deepest()


func is_guardian_beaten() -> bool:
	return bool(GameState.peek_wild().get("guardian", false))


func is_floor_cleared(n: int = -1) -> bool:
	var want := n if n > 0 else floor_number
	for v in _today().get("cleared", []):
		if int(v) == want:
			return true
	return false


func get_alive_count() -> int:
	var n := 0
	for c in creatures:
		if is_instance_valid(c) and not c.is_knocked_out():
			n += 1
	return n


# --- Saved state ------------------------------------------------------------------------

## Today's mine state for reading ({} on a new day or before the first visit).
func _today() -> Dictionary:
	var mine: Variant = GameState.peek_wild().get("mine")
	if mine is Dictionary and int(mine.get("day", -1)) == GameState.day_number:
		return mine
	return {}


## Today's mine state for writing (made, or emptied on a new day).
func _today_write() -> Dictionary:
	var wild := GameState.get_extra(&"wild")
	var mine: Variant = wild.get("mine")
	if not (mine is Dictionary) or int(mine.get("day", -1)) != GameState.day_number:
		mine = {"day": GameState.day_number, "mined": {}, "cleared": []}
		wild["mine"] = mine
	return mine


func _mined_today(n: int) -> Array:
	var mined: Variant = _today().get("mined", {})
	var list: Variant = mined.get(str(n)) if mined is Dictionary else null
	var out: Array = []
	if list is Array:
		for v in list:
			out.append(int(v))
	return out


# --- Floors -----------------------------------------------------------------------------

## Dresses the room as floor `n` (1..WILD_MINE_FLOOR_COUNT) and books a new depth record.
func go_to_floor(n: int) -> void:
	n = clampi(n, 1, GameConfig.WILD_MINE_FLOOR_COUNT)
	_clear_floor()
	floor_number = n
	var def: Dictionary = GameConfig.WILD_MINE_FLOORS[n - 1]
	var rng := RandomNumberGenerator.new()
	rng.seed = hash([GameState.day_number, n, 7919])
	var slots := _slots(rng)
	var mined := _mined_today(n)
	var kinds: Array[StringName] = []
	var rock_def: Dictionary = def.get("rocks", {})
	for kind: StringName in rock_def:
		for i in int(rock_def[kind]):
			kinds.append(kind)
	var stairs_rock := rng.randi_range(0, maxi(0, kinds.size() - 1))
	for i in kinds.size():
		var rock := WildNode.make(kinds[i], slots[i] + Vector2(rng.randf_range(-12, 12), rng.randf_range(-8, 8)))
		rock.name = "Rock%d" % i
		rock.hides_stairs = n < GameConfig.WILD_MINE_FLOOR_COUNT and i == stairs_rock
		add_child(rock)
		if mined.has(i):
			rock.set_mined(true)
		rock.mined_out.connect(_on_rock_mined.bind(i))
		rocks.append(rock)
	var cleared := is_floor_cleared(n)
	if not cleared:
		var who: Dictionary = def.get("creatures", {})
		if who.has(&"guardian") and is_guardian_beaten():
			who = AFTER_GUARDIAN
		var slot := kinds.size()
		for kind: StringName in who:
			for i in int(who[kind]):
				var at: Vector2 = slots[slot % slots.size()]
				slot += 1
				# Never right on top of the ladder.
				at.x = maxf(at.x, 480.0)
				var c := WildCreature.make(kind, at, get_walk_rect(), n)
				add_child(c)
				c.beaten.connect(_on_creature_beaten)
				creatures.append(c)
		if who.has(&"guardian"):
			Events.sfx_cue.emit(&"guardian_wake", global_position)
			Events.show_message.emit("Something huge wakes up in the dark...")
	stairs.set_active(n < GameConfig.WILD_MINE_FLOOR_COUNT and (cleared or mined.has(stairs_rock)))
	_refresh_fixed()
	var deepest := n > get_deepest()
	if deepest:
		GameState.get_extra(&"wild")["deepest"] = n
		Medals.bump("mine_depth")
		Events.progress_made.emit(&"explore", 1)
		if not Arcade.paused:
			Arcade.add_score(GameConfig.WILD_MINE_FLOOR_SCORE * n, get_entry_position() + Vector2(0, -60), &"explore")
		_refresh_fixed()
	Events.mine_floor_entered.emit(n, deepest)


## The stairs: one floor down (with the door fade).
func descend() -> void:
	if floor_number >= GameConfig.WILD_MINE_FLOOR_COUNT:
		return
	travel_to_floor(floor_number + 1)


func travel_to_floor(n: int) -> void:
	go_to_floor(n)
	Events.sfx_cue.emit(&"mine_descend", global_position)
	Events.travel_requested.emit(get_entry_position(), self)
	Events.show_message.emit(tr("Mine floor %d") % floor_number)


func _slots(rng: RandomNumberGenerator) -> Array[Vector2]:
	var slots: Array[Vector2] = []
	for col in SLOT_COLS:
		for row in SLOT_ROWS:
			var p := SLOT_ORIGIN + Vector2(col * SLOT_STEP.x, row * SLOT_STEP.y)
			if p.distance_to(GameConfig.WILD_MINE_STAIRS_POS) < 90.0:
				continue
			slots.append(p)
	for i in range(slots.size() - 1, 0, -1):
		var j := rng.randi_range(0, i)
		var tmp := slots[i]
		slots[i] = slots[j]
		slots[j] = tmp
	return slots


func _clear_floor() -> void:
	for rock in rocks:
		if is_instance_valid(rock):
			rock.queue_free()
	rocks.clear()
	for c in creatures:
		if is_instance_valid(c):
			c.vanish(true)
	creatures.clear()


func _reveal_stairs() -> void:
	if floor_number >= GameConfig.WILD_MINE_FLOOR_COUNT or stairs.visible:
		return
	stairs.set_active(true)
	Events.sfx_cue.emit(&"mine_stairs", stairs.global_position)
	Fx.burst(self, stairs.global_position, &"dust", Color.WHITE, 2.0)
	Fx.pop(stairs.sprite, 0.25)
	Events.show_message.emit("Stairs down! The mine goes deeper.")


func _on_rock_mined(rock: WildNode, index: int) -> void:
	var mine := _today_write()
	var mined: Dictionary = mine["mined"]
	var key := str(floor_number)
	if not (mined.get(key) is Array):
		mined[key] = []
	if not _mined_today(floor_number).has(index):
		mined[key].append(index)
	if rock.hides_stairs:
		_reveal_stairs()


func _on_creature_beaten(creature: Node) -> void:
	creatures.erase(creature)
	if (creature as WildCreature).kind == &"guardian":
		_guardian_beaten(creature as WildCreature)
	if get_alive_count() > 0:
		return
	var mine := _today_write()
	if not is_floor_cleared(floor_number):
		mine["cleared"].append(floor_number)
	if floor_number < GameConfig.WILD_MINE_FLOOR_COUNT:
		_reveal_stairs()


func _guardian_beaten(guardian: WildCreature) -> void:
	var wild := GameState.get_extra(&"wild")
	if bool(wild.get("guardian", false)):
		return
	wild["guardian"] = true
	var relic: StringName = GameConfig.WILD_GUARDIAN_RELIC
	var at := guardian.global_position
	GameState.add_item(relic, 1)
	Medals.bump("relics_found")
	Events.progress_made.emit(&"explore", 1)
	Events.relic_found.emit(relic, at)
	Events.sfx_cue.emit(&"relic_found", at)
	Fx.burst(self, at + Vector2(0, -40), &"golden", Color.WHITE, 2.0)
	Fx.float_text(self, at + Vector2(0, -130), "+1 %s" % WildNode.item_name(relic), Color(1.0, 0.86, 0.3))
	Events.banner_requested.emit(tr("GUARDIAN DOWN!"), tr("The Crystal Crown is yours."), Color(0.75, 0.6, 1.0))
	if not Arcade.paused:
		Arcade.add_score(GameConfig.WILD_RELIC_SCORE * 2, at + Vector2(0, -90), &"relic")


func _on_night_started(_night: int) -> void:
	if TimeManager.resuming or not is_player_inside():
		return
	Events.show_message.emit("Night has fallen up top. Your village is on its own!")


# --- The fixed parts ---------------------------------------------------------------------

func _build_fixed() -> void:
	var back := Sprite2D.new()
	back.name = "Background"
	back.texture = load(ART + "mine_room.png")
	back.centered = false
	back.scale = Vector2(0.5, 0.5)
	back.z_index = -50
	add_child(back)
	var spawn := Marker2D.new()
	spawn.name = "EntrySpawn"
	spawn.position = GameConfig.WILD_MINE_ENTRY_POS
	add_child(spawn)
	ladder = (load("res://scenes/world/door/door.tscn") as PackedScene).instantiate() as Door
	ladder.name = "ExitDoor"
	ladder.position = GameConfig.WILD_MINE_LADDER_POS
	ladder.is_exit = true
	ladder.prompt = "[E] Climb out of the mine"
	add_child(ladder)
	var ladder_sprite := Sprite2D.new()
	ladder_sprite.name = "Sprite2D"
	ladder_sprite.texture = load(ART + "mine_ladder.png")
	ladder_sprite.scale = Vector2(0.5, 0.5)
	ladder_sprite.position = Vector2(0, -8)
	ladder.add_child(ladder_sprite)
	cart = WildUse.make(load(ART + "mine_cart.png"), GameConfig.WILD_MINE_CART_POS, Vector2(84, 80), Vector2(0, 4),
		Vector2(46, 14), Vector2(0, -4))
	cart.name = "Cart"
	cart.prompt_fn = func() -> String: return tr("[E] Ride the cart down to floor %d") % get_deepest()
	cart.use_fn = func(_player: Node) -> void: travel_to_floor(get_deepest())
	add_child(cart)
	stairs = WildUse.make(load(ART + "mine_stairs.png"), GameConfig.WILD_MINE_STAIRS_POS, Vector2(96, 70))
	stairs.name = "Stairs"
	stairs.sprite.z_index = -1
	stairs.prompt_fn = func() -> String: return tr("[E] Take the stairs down to floor %d") % (floor_number + 1)
	stairs.use_fn = func(_player: Node) -> void: descend()
	add_child(stairs)
	stairs.set_active(false)
	sign_label = Label.new()
	sign_label.name = "FloorSign"
	sign_label.add_theme_font_override("font", Fx.TITLE_FONT)
	sign_label.add_theme_font_size_override("font_size", 56)
	sign_label.add_theme_color_override("font_color", Color(0.95, 0.85, 0.6))
	sign_label.add_theme_color_override("font_outline_color", Color(0.08, 0.05, 0.05))
	sign_label.add_theme_constant_override("outline_size", 12)
	sign_label.scale = Vector2(0.5, 0.5)
	sign_label.position = Vector2(150, 150)
	sign_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	sign_label.z_index = -40
	add_child(sign_label)


func _refresh_fixed() -> void:
	cart.set_active(floor_number == 1 and get_deepest() >= 2)
	sign_label.text = tr("FLOOR %d") % floor_number
