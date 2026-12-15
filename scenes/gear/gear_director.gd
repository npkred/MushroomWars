class_name GearDirector
extends Node
## v0.11 [GEAR] Main/Gear: equipment, loot and the bag screen.
##
## * Equipment: 4 slots (GameConfig.GEAR_SLOTS). A worn piece leaves the bag (equip() takes it,
##   unequip() gives it back) and its mods are an Arcade state per slot ("gear_head", ...),
##   scaled by its upgrade level (GameState.get_gear_mods()). Saved in the extras "gear":
##   {"equipped": {slot: id}, "levels": {id: 0..3}}. Reading never creates it.
## * Legendary effects (GearCatalog "effect") run here, off existing Events; armor (the &"armor"
##   stat) gives part of each hit back right after it lands.
## * Loot: knocked-out enemies (Events.enemy_knocked_out), WILD's creatures (group
##   wild_creature) and opened crates (the crate_open cue) may drop a GearPickup. Chances and
##   rarity weights come from GameState (night + difficulty); no drops in scripted runs unless
##   drop_chance_override >= 0.
## * Upgrade (ore / crystal / coins; cheaper at the tinkerer), salvage (into ore), sell and
##   "use" (group item_user) are what the bag screen's buttons call.
## Co-op: the buddy wears no gear (one bag, one set, on player 1).

const PICKUP := preload("res://scenes/gear/gear_pickup.gd")
const LOOK := preload("res://scenes/gear/gear_look.gd")
const BAG := preload("res://scenes/gear/bag_screen.gd")
const MOON_STATE := &"gear_moon"
## KO kinds that share the per-night cap (bosses, the goblin and crates are extra).
const CAPPED_KINDS: Array[StringName] = [&"minion", &"raider", &"neighbor", &"creature"]

## Tests: >= 0 replaces every drop chance (also in scripted runs). -1 = GameConfig.
var drop_chance_override: float:
	get:
		return GameState.gear_drop_chance_override
	set(value):
		GameState.gear_drop_chance_override = value

var bag: GameMenu
## Pieces dropped since the last dusk by ordinary enemies (the cap), and ever this session (tests).
var drops_tonight: int = 0
var drops_total: int = 0
var last_pickup: Node2D = null

var _rng := RandomNumberGenerator.new()
var _thorn_wait: float = 0.0
var _look: Node2D = null


func _ready() -> void:
	add_to_group("gear_director")
	_rng.randomize()
	bag = BAG.new()
	bag.name = "BagScreen"
	bag.director = self
	add_child(bag)
	Events.open_bag_requested.connect(open_bag)
	Events.enemy_knocked_out.connect(_on_enemy_knocked_out)
	Events.sfx_cue.connect(_on_sfx_cue)
	Events.player_hurt.connect(_on_player_hurt)
	Events.day_started.connect(_on_phase)
	Events.night_started.connect(_on_night)
	Events.game_loaded.connect(func() -> void: apply.call_deferred())
	apply()
	_attach_look.call_deferred()


func _exit_tree() -> void:
	GameState.gear_drop_chance_override = -1.0


func _process(delta: float) -> void:
	_thorn_wait = maxf(0.0, _thorn_wait - delta)
	if not is_instance_valid(_look):
		_attach_look()


# --- State ------------------------------------------------------------------------------------

## The saved state for WRITING (made on first use).
func state() -> Dictionary:
	var s := GameState.get_extra(&"gear")
	if not (s.get("equipped") is Dictionary):
		s["equipped"] = {}
	if not (s.get("levels") is Dictionary):
		s["levels"] = {}
	return s


func get_equipped(slot: StringName) -> StringName:
	return GameState.get_equipped(slot)


func is_equipped(id: StringName) -> bool:
	return id != &"" and GameState.get_equipped(GearCatalog.slot_of(id)) == id


## Copies you own: in the bag plus the one you wear.
func count_owned(id: StringName) -> int:
	return GameState.get_item_count(id) + (1 if is_equipped(id) else 0)


func has_effect(effect: StringName) -> bool:
	for slot in GameConfig.GEAR_SLOTS:
		var id := GameState.get_equipped(slot)
		if id != &"" and GearCatalog.get_piece(id).get("effect", &"") == effect:
			return true
	return false


## Puts the worn pieces' bonuses on (Arcade.reset() and a load clear every state: called when
## the world starts, after a load, at dawn and dusk and after every change).
func apply() -> void:
	for slot in GameConfig.GEAR_SLOTS:
		var id := GameState.get_equipped(slot)
		Arcade.set_state_mods(StringName("gear_" + String(slot)), GameState.get_gear_mods(id) if GearCatalog.is_gear(id) else {})
	var moon := has_effect(&"moon") and TimeManager.is_night()
	Arcade.set_state_mods(MOON_STATE, {&"damage": [0.0, GameConfig.GEAR_MOON_DAMAGE_MULT]} if moon else {})


# --- Equipment --------------------------------------------------------------------------------

## Wears a piece from the bag (what was in its slot goes back into the bag).
func equip(id: StringName) -> bool:
	if not GearCatalog.is_gear(id) or not GameState.take_item(id, 1):
		return false
	var slot := GearCatalog.slot_of(id)
	var old := GameState.get_equipped(slot)
	state().equipped[String(slot)] = String(id)
	if old != &"":
		GameState.add_item(old, 1)
	apply()
	Events.gear_changed.emit(slot)
	Events.progress_made.emit(&"equip", 1)
	Events.sfx_cue.emit(&"gear_equip", Vector2.ZERO)
	return true


func unequip(slot: StringName) -> bool:
	var old := GameState.get_equipped(slot)
	if old == &"":
		return false
	state().equipped.erase(String(slot))
	GameState.add_item(old, 1)
	apply()
	Events.gear_changed.emit(slot)
	Events.sfx_cue.emit(&"gear_equip", Vector2.ZERO)
	return true


# --- Upgrade / salvage / sell / use -----------------------------------------------------------

## "" = you can upgrade it now.
func get_upgrade_problem(id: StringName, forge: bool = false) -> String:
	if not GearCatalog.is_gear(id) or count_owned(id) <= 0:
		return "Not a piece of gear you own"
	var cost := GameState.get_gear_upgrade_cost(id, forge)
	if cost.is_empty():
		return "Fully upgraded"
	if GameState.get_item_count(&"ore") < int(cost.ore):
		return "Not enough ore"
	if GameState.get_item_count(&"crystal") < int(cost.crystal):
		return "Not enough crystal"
	if GameState.coins < int(cost.coins):
		return "Not enough coins"
	return ""


func upgrade(id: StringName, forge: bool = false) -> bool:
	if get_upgrade_problem(id, forge) != "":
		return false
	var cost := GameState.get_gear_upgrade_cost(id, forge)
	var items := {"ore": int(cost.ore)}
	if int(cost.crystal) > 0:
		items["crystal"] = int(cost.crystal)
	if not GameState.has_items(items) or not GameState.try_spend(int(cost.coins)):
		return false
	GameState.take_items(items)
	state().levels[String(id)] = GameState.get_gear_level(id) + 1
	apply()
	Events.gear_changed.emit(GearCatalog.slot_of(id))
	Events.sfx_cue.emit(&"gear_upgrade", Vector2.ZERO)
	return true


## Breaks one copy from the bag into ore. The last copy takes its upgrade levels with it.
func salvage(id: StringName) -> bool:
	if not GearCatalog.is_gear(id) or GameState.get_item_count(id) <= 0:
		return false
	var ore := GameState.get_gear_salvage_ore(id)
	if not GameState.take_item(id, 1):
		return false
	GameState.add_item(&"ore", ore)
	if count_owned(id) <= 0 and GameState.get_gear_level(id) > 0:
		state().levels.erase(String(id))
	Events.sfx_cue.emit(&"gear_salvage", Vector2.ZERO)
	return true


## True while the player stands in the shop (the bag sells at full price there).
func is_at_shop() -> bool:
	var player := get_tree().get_first_node_in_group("player")
	if player == null:
		return false
	var room = player.get("current_interior")
	return room is Node and String((room as Node).name) == "ShopInterior"


## Sells `amount` of a bag item. Returns the coins paid (0 = nothing sold).
func sell(id: StringName, amount: int = 1) -> int:
	amount = mini(amount, GameState.get_item_count(id))
	var price := GameState.get_item_sell_price(id, is_at_shop())
	if amount <= 0 or price <= 0 or not GameState.take_item(id, amount):
		return 0
	if GearCatalog.is_gear(id) and count_owned(id) <= 0 and GameState.get_gear_level(id) > 0:
		state().levels.erase(String(id))
	GameState.add_coins(price * amount)
	return price * amount


## The node (CRAFT's, or anyone's in group item_user) that can use this item now, or null.
func find_user(id: StringName) -> Node:
	if GameState.get_item_count(id) <= 0:
		return null
	for node in get_tree().get_nodes_in_group("item_user"):
		if node.has_method("can_use_item") and node.has_method("use_item") and node.can_use_item(id):
			return node
	return null


func use(id: StringName) -> bool:
	var user := find_user(id)
	return user != null and bool(user.use_item(id))


# --- The bag screen ---------------------------------------------------------------------------

func open_bag(forge: bool = false) -> void:
	bag.open_bag(forge)


# --- Loot -------------------------------------------------------------------------------------

## Picks a rarity for tonight. `roll` (0..1) pins the dice in tests.
func roll_rarity(min_rarity: int = 0, roll: float = -1.0) -> StringName:
	var weights := GameState.get_gear_rarity_weights(-1, min_rarity)
	var total := 0.0
	for w in weights:
		total += w
	var r := (roll if roll >= 0.0 else _rng.randf()) * total
	for i in weights.size():
		r -= weights[i]
		if r < 0.0:
			return GameConfig.GEAR_RARITIES[i]
	return GameConfig.GEAR_RARITIES[weights.size() - 1]


## A random droppable piece of a rarity (&"" if there is none).
func roll_piece(rarity: StringName) -> StringName:
	var pool := GearCatalog.droppable(rarity)
	return pool[_rng.randi_range(0, pool.size() - 1)] if not pool.is_empty() else &""


## Maybe drops a piece for a knock-out / crate of `kind` at `pos`. Returns the pickup or null.
func try_drop(kind: StringName, pos: Vector2) -> Node2D:
	var chance := GameState.get_gear_drop_chance(kind)
	if chance <= 0.0 or _rng.randf() >= chance:
		return null
	var capped := kind in CAPPED_KINDS
	if capped and drops_tonight >= GameConfig.GEAR_DROPS_PER_NIGHT and GameState.gear_drop_chance_override < 0.0:
		return null
	var min_rarity := 0
	if kind == &"boss":
		min_rarity = GameConfig.GEAR_BOSS_MIN_RARITY
	elif kind == &"goblin":
		min_rarity = GameConfig.GEAR_GOBLIN_MIN_RARITY
	var id := roll_piece(roll_rarity(min_rarity))
	if id == &"":
		return null
	if capped:
		drops_tonight += 1
	return spawn_pickup(id, pos)


## Puts a piece on the ground at `pos` (it pops out sideways).
func spawn_pickup(id: StringName, pos: Vector2) -> Node2D:
	var world := get_node_or_null("../Overworld/YSort")
	if world == null or not GearCatalog.is_gear(id):
		return null
	var pickup: Node2D = PICKUP.new()
	pickup.setup(id, Vector2(_rng.randf_range(-90.0, 90.0), _rng.randf_range(20.0, 70.0)))
	pickup.position = pos
	pickup.collected.connect(_on_pickup_collected)
	world.add_child(pickup)
	drops_total += 1
	last_pickup = pickup
	var rarity := GearCatalog.rarity_of(id)
	Events.gear_dropped.emit(id, pos, rarity)
	Events.sfx_cue.emit(&"gear_drop" if rarity == &"common" else &"gear_drop_rare", pos)
	return pickup


func _on_pickup_collected(pickup: Node2D) -> void:
	var id: StringName = pickup.id
	var rarity := GearCatalog.rarity_of(id)
	GameState.add_item(id, 1)
	Events.gear_picked_up.emit(id, rarity)
	Events.progress_made.emit(&"loot", 1)
	Medals.bump("gear_found")
	if rarity != &"common":
		Medals.bump("rare_gear_found")
	Events.sfx_cue.emit(&"gear_pickup", pickup.global_position)
	Fx.float_text(pickup.get_parent(), pickup.global_position + Vector2(0, -40), GearCatalog.item_name(id), GearCatalog.rarity_color(rarity))
	if rarity == &"legendary":
		Arcade.shout("LEGENDARY!", &"epic")
	elif rarity == &"epic":
		Arcade.shout("EPIC LOOT!", &"ko")
	Events.show_message.emit(Controls.fill_prompt("You found the %s! Press [I] to open the bag.") % GearCatalog.item_name(id))


func _on_enemy_knocked_out(enemy: Node, pos: Vector2, kind: StringName) -> void:
	if has_effect(&"crown_heal"):
		var player := _player()
		if player and not player.is_knocked_out():
			player.health.heal(GameConfig.GEAR_CROWN_HEAL)
	if has_effect(&"clover"):
		GameState.add_coins(GameConfig.GEAR_CLOVER_COINS)
		Events.coin_burst.emit(pos + Vector2(0, -20), GameConfig.GEAR_CLOVER_COINS)
	if is_instance_valid(enemy) and enemy.is_in_group("wild_creature"):
		kind = &"creature"
	try_drop(kind, pos)


func _on_sfx_cue(kind: StringName, pos: Vector2) -> void:
	if kind == &"crate_open":
		try_drop(&"crate", pos + Vector2(0, 26))


# --- Effects ----------------------------------------------------------------------------------

func _player() -> Node2D:
	return get_tree().get_first_node_in_group("player") as Node2D


func _on_player_hurt(amount: int) -> void:
	var player := _player()
	if player == null or player.is_knocked_out():
		return
	var back := roundi(amount * GameState.get_gear_armor())
	if back > 0:
		player.health.heal(back)
	if _thorn_wait <= 0.0 and has_effect(&"thorns"):
		_thorn_wait = GameConfig.GEAR_THORN_COOLDOWN_SEC
		Combat.blast(player.global_position, GameConfig.GEAR_THORN_RADIUS, GameConfig.GEAR_THORN_DAMAGE, GameConfig.GEAR_THORN_KNOCKBACK, player)
		Fx.ground_ring(player.get_parent(), player.global_position, GameConfig.GEAR_THORN_RADIUS, Color(0.5, 0.9, 0.4), 0.3, 8.0)
		Events.sfx_cue.emit(&"gear_thorns", player.global_position)


func _on_phase(_day: int) -> void:
	apply()


func _on_night(_night: int) -> void:
	if not TimeManager.resuming:
		drops_tonight = 0
	apply()


# --- Worn look --------------------------------------------------------------------------------

func _attach_look() -> void:
	var player := _player()
	if player == null:
		return
	var sprite := player.get_node_or_null("Sprite2D") as Sprite2D
	if sprite == null or sprite.has_node("GearLook"):
		_look = sprite.get_node("GearLook") if sprite else null
		return
	_look = LOOK.new()
	_look.name = "GearLook"
	sprite.add_child(_look)
