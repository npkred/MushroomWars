class_name SkillEffects
extends Node
## v0.12 SKILL: what the skill levels and techniques DO when it is not a plain stat mod
## (child "Effects" of SkillsDirector; the PerkEffects pattern: it reacts to the Events bus,
## gameplay scripts need no edits). Numbers: GameConfig "SKILL" + GameState.get_skill_*().
## The director calls on_progress() for every counted progress kind and on_player_ko().
##
## Bonus items of other streams (a second meal, a second ranch product, a gift you keep):
## nobody tells us WHICH item it was, so we watch Events.items_changed and take the item
## that was gained (or given away) in the same frame as the cook / ranch / gift report.

const HEAL_COLOR := Color(0.55, 1.0, 0.5)
const COIN_COLOR := Color(1, 0.85, 0.3)
const WELL_FED_BUFF := &"skill_well_fed"
## Frames a bag change may be away from its progress report and still belong to it.
const ITEM_FRAMES := 2
const SOW_REACH := 90.0
const RANCH_PRODUCTS: Array[StringName] = [&"honey", &"snail_silk", &"beetle_milk", &"ladybug_egg"]

var director: SkillsDirector

var _bag: Dictionary = {}
## kind ("food", "product", "lost") -> [item id, frame]
var _last_item: Dictionary = {}
var _wood_seen: int = 0
var _scrap_pending: float = 0.0
var _busy: bool = false


func _ready() -> void:
	Events.items_changed.connect(_on_items_changed)
	Events.wood_changed.connect(_on_wood_changed)
	Events.golden_flower_harvested.connect(_on_golden_flower)
	Events.fish_caught.connect(_on_fish_caught)
	Events.day_started.connect(_on_day_started)
	Events.game_loaded.connect(_resync)
	Events.skills_changed.connect(_resync_bag)
	_resync()


func _resync() -> void:
	_wood_seen = GameState.wood
	_scrap_pending = 0.0
	_resync_bag()


func _resync_bag() -> void:
	_bag = GameState.get_items()


func _live() -> bool:
	return director != null and director.is_live()


func _roll(chance: float) -> bool:
	if chance <= 0.0:
		return false
	if director.roll_override >= 0.0:
		return director.roll_override < chance
	return randf() < chance


func _player() -> Node2D:
	return get_tree().get_first_node_in_group("player") as Node2D


func _float(text: String, color: Color, lift: float = 0.0) -> void:
	var player := _player()
	if player:
		Fx.float_text(player.get_parent(), player.global_position + Vector2(0, -40 - lift), text, color)


func _heal(amount: int) -> void:
	var player := _player()
	if player == null or amount <= 0 or (player.has_method("is_knocked_out") and player.is_knocked_out()):
		return
	var health: Variant = player.get("health")
	if not (health is Object) or health.current_health >= health.max_health:
		return
	health.heal(amount)
	Fx.burst(player.get_parent(), player.global_position + Vector2(0, -30), &"sparkle", HEAL_COLOR, 0.35)


func _pay(coins: int, text: String) -> void:
	if coins <= 0:
		return
	GameState.add_coins(coins)
	_float(text % coins, COIN_COLOR)


## Wood from a skill: it is not wood you chopped (no xp, and it does not feed itself).
func _give_wood(amount: int) -> void:
	director.granting = true
	GameState.add_wood(amount)
	director.granting = false
	_wood_seen = GameState.wood


func _give_item(id: StringName, amount: int = 1) -> void:
	director.granting = true
	GameState.add_item(id, amount)
	director.granting = false
	var item_name := tr(String(ItemCatalog.get_item(id).get("name", String(id).capitalize())))
	_float("+%d %s" % [amount, item_name], Color(0.85, 0.95, 1.0), 18.0)


# --- Reactions to what the player did (called by the director) -----------------------------

func on_progress(kind: StringName, amount: int) -> void:
	if _busy:
		return
	match kind:
		&"plant":
			if GameState.has_technique(&"bulk_sower"):
				_bulk_sow()
		&"harvest":
			if GameState.has_technique(&"fat_blooms") and _roll(GameConfig.SKILL_FAT_BLOOMS_CHANCE):
				GameState.add_flowers(1)
				_float(tr("Fat bloom! +1 flower"), Color(1.0, 0.6, 0.65))
		&"wood":
			var extra := GameConfig.SKILL_LUMBERJACK_WOOD if GameState.has_technique(&"lumberjack") else 0
			if _roll(GameState.get_skill_bonus(&"woodcraft")):
				extra += 1
			if extra > 0:
				_give_wood(extra)
				_float(tr("+%d bonus wood") % extra, Color(1.0, 0.85, 0.5))
		&"sell":
			_pay(roundi(amount * GameState.get_skill_sale_bonus()), tr("Charmed +%d coins"))
		&"mine":
			for i in amount:
				_on_rock()
		&"creature":
			if GameState.has_technique(&"monster_hunter"):
				_pay(GameConfig.SKILL_MONSTER_HUNTER_COINS * amount, tr("Monster Hunter +%d coins"))
				_give_item(&"bug_shell", amount)
		&"eat":
			_on_meal()
		&"cook":
			if GameState.has_technique(&"second_helping"):
				_bonus_item.call_deferred(&"food", GameConfig.SKILL_SECOND_HELPING_CHANCE, amount)
		&"ranch":
			_pay(GameState.get_skill_product_coins() * amount, tr("Good stock +%d coins"))
			_bonus_item.call_deferred(&"product", GameState.get_skill_second_product_chance(), amount)
		&"pet":
			if GameState.has_technique(&"animal_friend"):
				_heal(GameConfig.SKILL_ANIMAL_FRIEND_HEAL * amount)
				_pay(GameConfig.SKILL_ANIMAL_FRIEND_COINS * amount, tr("+%d coins"))
		&"gift":
			if GameState.has_technique(&"regift"):
				_bonus_item.call_deferred(&"lost", GameConfig.SKILL_REGIFT_CHANCE, 1)
		&"friend":
			if GameState.has_technique(&"folk_hero"):
				_pay(GameConfig.SKILL_FOLK_HERO_COINS * amount, tr("Folk Hero +%d coins"))


## Second Wind: a knockout of yours heals you.
func on_player_ko() -> void:
	if GameState.has_technique(&"second_wind"):
		_heal(GameConfig.SKILL_SECOND_WIND_HEAL)


# --- Farming ------------------------------------------------------------------------------------

## Bulk Sower: the seed just planted fills the rest of its field (every seed is paid for).
func _bulk_sow() -> void:
	var player := _player()
	if player == null:
		return
	var best: Node = null
	var best_dist := SOW_REACH
	for plot in get_tree().get_nodes_in_group("red_plot"):
		for spot: Node2D in plot.get("spots"):
			if int(spot.get("stage")) != 1:  # CropSpot.Stage.SEEDED
				continue
			var d := spot.global_position.distance_to(player.global_position)
			if d < best_dist:
				best_dist = d
				best = plot
	if best == null:
		return
	var seed_kind := GameState.get_selected_seed()
	var planted := 0
	_busy = true
	director.granting = true
	for spot: Node in best.get("spots"):
		if int(spot.get("stage")) != 0:  # EMPTY
			continue
		if not GameState.try_spend(GameState.get_seed_cost(seed_kind)):
			break
		spot.plant(seed_kind)
		planted += 1
	director.granting = false
	_busy = false
	if planted > 0:
		director.add_xp(&"farming", planted)
		_float(tr("Bulk Sower: +%d seeds") % planted, Color(0.6, 1.0, 0.45))


func _on_golden_flower(world_position: Vector2, coins: int) -> void:
	if not _live() or not GameState.has_technique(&"golden_touch") or coins <= 0:
		return
	GameState.add_coins(coins)
	Events.coin_burst.emit(world_position, coins)
	_float(tr("Golden Touch +%d coins") % coins, COIN_COLOR, 24.0)


func _on_day_started(_day: int) -> void:
	if TimeManager.resuming or not _live():
		return
	if GameState.has_technique(&"morning_dew"):
		director.granting = true
		for plot in get_tree().get_nodes_in_group("red_plot"):
			for spot: Node in plot.get("spots"):
				if spot.can_water():
					spot.water_plant()
		director.granting = false
	if GameState.has_technique(&"timber_baron"):
		_give_wood(GameConfig.SKILL_TIMBER_BARON_WOOD)
		Events.show_message.emit(tr("Timber Baron: +%d wood") % GameConfig.SKILL_TIMBER_BARON_WOOD)
	if GameState.has_technique(&"tip_jar"):
		var tips := GameState.get_population() * GameConfig.SKILL_TOWN_FAVORITE_COINS
		if tips > 0:
			GameState.add_coins(tips)
			Events.show_message.emit(tr("Tip Jar: your villagers tipped %d coins") % tips)


# --- Woodcraft: Scrap Saver ---------------------------------------------------------------------

func _on_wood_changed(amount: int) -> void:
	var spent := _wood_seen - amount
	_wood_seen = amount
	if spent > 0 and not director.granting and _live() and GameState.has_technique(&"scrap_saver"):
		_scrap_pending += spent * GameConfig.SKILL_SCRAP_SAVER_SHARE
		_pay_scrap.call_deferred()


## At the end of the frame (a load in between has dropped the pending amount).
func _pay_scrap() -> void:
	var back := floori(_scrap_pending)
	if back <= 0:
		return
	_scrap_pending -= back
	# Not add_wood(): wood you get back is not wood you gathered.
	GameState.wood += back
	_wood_seen = GameState.wood
	Events.wood_changed.emit(GameState.wood)
	_float(tr("Scrap Saver: +%d wood back") % back, Color(1.0, 0.85, 0.5))


# --- Fishing ------------------------------------------------------------------------------------

func _on_fish_caught(kind: StringName, coins: int, big: bool, _world_position: Vector2) -> void:
	if not _live():
		return
	var info: Dictionary = GameConfig.FISH_KINDS.get(kind, {})
	var is_fish: bool = not (info.get("rarity", &"junk") in GameConfig.FISH_NOT_FISH)
	if is_fish and GameState.has_technique(&"fish_supper"):
		_heal(GameConfig.SKILL_FISH_SUPPER_HEAL)
	var share := 0.0
	if GameState.has_technique(&"fish_market"):
		share += GameConfig.SKILL_FISH_MARKET_BONUS
	if big and GameState.has_technique(&"trophy_hunter"):
		share += 1.0
	_pay(roundi(coins * share), tr("Good catch +%d coins"))


# --- Mining -------------------------------------------------------------------------------------

func _on_rock() -> void:
	if GameState.has_technique(&"stone_mason"):
		_give_item(&"stone")
	if _roll(GameState.get_skill_bonus(&"mining")):
		_give_item(&"stone")
	if GameState.has_technique(&"prospector") and _roll(GameConfig.SKILL_PROSPECTOR_CHANCE):
		_give_item(&"ore")
	if GameState.has_technique(&"gem_eye") and _roll(GameConfig.SKILL_GEM_EYE_CHANCE):
		_give_item(&"crystal")
	if GameState.has_technique(&"mother_lode"):
		var data := director.state()
		var rocks := int(data.get("rocks", 0)) + 1
		if rocks >= GameConfig.SKILL_MOTHER_LODE_EVERY:
			rocks = 0
			_give_item(&"crystal")
		data["rocks"] = rocks
		director.touch()


# --- Cooking ------------------------------------------------------------------------------------

func _on_meal() -> void:
	var player := _player()
	var health: Variant = player.get("health") if player else null
	if GameState.has_technique(&"full_belly"):
		director.state()["belly_day"] = GameState.day_number
		director.touch()
		director.apply_mods()
	if GameState.has_technique(&"feast_master") and health is Object:
		_heal(int(health.max_health))
	else:
		_heal(GameState.get_skill_meal_heal())
	if GameState.has_technique(&"well_fed"):
		var mult := 1.0 + GameConfig.SKILL_WELL_FED_BONUS
		Arcade.add_buff(WELL_FED_BUFF, {&"damage": [0.0, mult], &"move_speed": [0.0, mult]}, GameConfig.SKILL_WELL_FED_SEC)


# --- Items of other streams ---------------------------------------------------------------------

func _on_items_changed(id: StringName, count: int) -> void:
	var before := int(_bag.get(String(id), 0))
	_bag[String(id)] = count
	if director.granting:
		return
	var frame := Engine.get_process_frames()
	if count < before:
		_last_item[&"lost"] = [id, frame]
	elif count > before:
		var kind := StringName(String(ItemCatalog.get_item(id).get("kind", "")))
		if kind == &"food" or String(id).begins_with("meal_"):
			_last_item[&"food"] = [id, frame]
		elif kind == &"product" or id in RANCH_PRODUCTS:
			_last_item[&"product"] = [id, frame]


## One more of the item that just came in (a second portion / product) or went out (a gift).
func _bonus_item(slot: StringName, chance: float, times: int) -> void:
	var entry: Array = _last_item.get(slot, [])
	if entry.is_empty() or absi(Engine.get_process_frames() - int(entry[1])) > ITEM_FRAMES:
		return
	var extra := 0
	for i in times:
		if _roll(chance):
			extra += 1
	if extra > 0:
		_give_item(entry[0], extra)
