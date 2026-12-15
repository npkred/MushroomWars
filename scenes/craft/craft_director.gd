class_name CraftDirector
extends Node
## v0.12 CRAFT: the rules of crafting and of using what you made (slot Main/Craft).
##   craft(recipe_id, count)   pays (bag items, wood, coins, flowers) and gives; get_problem() says why not
##   use_item(id)              eats a meal, throws a bomb, plants a scarecrow... (group "item_user":
##                             GEAR's bag screen calls use_item / can_use_item on every node in it)
## Recipes: RecipeCatalog. Numbers: GameConfig.CRAFT_*. Saved in GameState.get_extra(&"craft")
## (see GameState "v0.11 [CRAFT]"); nothing is created until the player crafts or uses something.
## Meals: one at a time, a state mod (Arcade.set_state_mods(MEAL_STATE, ...)); the clock runs here.
## Fertilizer: a state mod on "growth" until the next dawn.
## Also: fishing and foraging fill the bag (Events.fish_caught / forage_picked), and a Build Kit
## in the bag pays back the next wall / trap you place (Events.arms_piece_placed).
## The menu (CraftMenu, canvas layer 5) and the meal chip (canvas layer 3) are children made here.

const MEAL_STATE := &"craft_meal"
const FERTILIZER_STATE := &"craft_fertilizer"
const MENU_LAYER := 5
const HUD_LAYER := 3
const BOMB := preload("res://scenes/craft/thrown_bomb.gd")

var menu: CraftMenu
var chip: Control

var _applied_meal: StringName = &""
var _applied_fertilizer: bool = false


func _ready() -> void:
	add_to_group("craft_director")
	add_to_group("item_user")
	menu = CraftMenu.new()
	menu.name = "CraftMenu"
	menu.layer = MENU_LAYER
	menu.director = self
	add_child(menu)
	var hud := CanvasLayer.new()
	hud.name = "CraftHud"
	hud.layer = HUD_LAYER
	add_child(hud)
	chip = preload("res://scenes/craft/meal_chip.gd").new()
	chip.name = "MealChip"
	chip.set("director", self)
	hud.add_child(chip)
	Events.fish_caught.connect(_on_fish_caught)
	Events.forage_picked.connect(_on_forage_picked)
	Events.arms_piece_placed.connect(_on_arms_piece_placed)
	Events.day_started.connect(_on_day_started)
	_sync_states()


func _exit_tree() -> void:
	Arcade.set_state_mods(MEAL_STATE, {})
	Arcade.set_state_mods(FERTILIZER_STATE, {})


func _process(delta: float) -> void:
	var meal := get_meal()
	if meal != &"":
		var craft := GameState.get_extra(&"craft")
		var left := float(craft.get("meal_left", 0.0)) - delta
		if left <= 0.0:
			craft.erase("meal")
			craft.erase("meal_left")
			Events.sfx_cue.emit(&"craft_meal_end", _player_pos())
			Events.meal_changed.emit(&"", 0.0)
		else:
			craft["meal_left"] = left
	_sync_states()


## Keeps the Arcade states equal to the saved state (a load, a reset and Arcade.reset() all
## end up right without anyone telling us).
func _sync_states() -> void:
	var meal := get_meal()
	if meal != _applied_meal or (meal != &"" and not Arcade.has_state(MEAL_STATE)):
		_applied_meal = meal
		Arcade.set_state_mods(MEAL_STATE, GameConfig.CRAFT_MEALS.get(meal, {}).get("mods", {}))
	var fed := GameState.is_fertilized()
	if fed != _applied_fertilizer or (fed and not Arcade.has_state(FERTILIZER_STATE)):
		_applied_fertilizer = fed
		Arcade.set_state_mods(FERTILIZER_STATE, {&"growth": [0.0, GameConfig.CRAFT_FERTILIZER_GROWTH]} if fed else {})


# --- Reading -----------------------------------------------------------------------------

func _peek(key: String, default: Variant) -> Variant:
	var craft = GameState.extras.get("craft")
	return craft.get(key, default) if craft is Dictionary else default


## The meal that works now (&"" = none).
func get_meal() -> StringName:
	var id := StringName(String(_peek("meal", "")))
	return id if GameConfig.CRAFT_MEALS.has(id) else &""


func get_meal_left() -> float:
	return float(_peek("meal_left", 0.0)) if get_meal() != &"" else 0.0


func get_tier(station: StringName) -> int:
	return GameState.get_craft_tier(station)


## What the yard shows (opened by a station's E).
func open_station(station: StringName) -> void:
	if GameState.is_game_over or _tutorial_active():
		return
	menu.open_station(station)


# --- Crafting ----------------------------------------------------------------------------

## Why `recipe_id` can't be made right now ("" = it can).
func get_problem(recipe_id: StringName) -> String:
	var r := RecipeCatalog.get_recipe(recipe_id)
	if r.is_empty():
		return "Unknown recipe"
	var station: StringName = r.station
	if get_tier(station) < int(r.get("tier", 1)):
		return tr("Needs %s Lv %d") % [tr(String(RecipeCatalog.STATION_NAMES[station])), int(r.tier)]
	if r.has("upgrade") and get_tier(r.upgrade) > int(r.get("tier", 1)):
		return "Already built"
	if r.get("special", &"") == &"arrows" and GameState.get_arrows() >= GameState.get_arrow_capacity():
		return "The quiver is full"
	if not GameState.has_items(r.get("needs", {})):
		return "Missing materials"
	if GameState.wood < int(r.get("wood", 0)):
		return "Not enough wood"
	if GameState.flowers < int(r.get("flowers", 0)):
		return "Not enough flowers"
	if GameState.coins < int(r.get("coins", 0)):
		return "Not enough coins"
	return ""


## How many times the recipe can be made with what you have (0 = not once).
func max_count(recipe_id: StringName) -> int:
	if get_problem(recipe_id) != "":
		return 0
	var r := RecipeCatalog.get_recipe(recipe_id)
	if r.has("upgrade") or r.has("special"):
		return 1
	var n := GameConfig.CRAFT_MAX_BATCH
	var needs: Dictionary = r.get("needs", {})
	for id in needs:
		n = mini(n, GameState.get_item_count(StringName(id)) / int(needs[id]))
	for pair: Array in [[GameState.wood, int(r.get("wood", 0))], [GameState.flowers, int(r.get("flowers", 0))],
			[GameState.coins, int(r.get("coins", 0))]]:
		if pair[1] > 0:
			n = mini(n, int(pair[0]) / int(pair[1]))
	return maxi(n, 0)


## Makes the recipe up to `count` times. Returns how many times it was made.
func craft(recipe_id: StringName, count: int = 1) -> int:
	var times := mini(count, max_count(recipe_id))
	if times <= 0:
		return 0
	var r := RecipeCatalog.get_recipe(recipe_id)
	for i in times:
		GameState.take_items(r.get("needs", {}))
	var wood := int(r.get("wood", 0)) * times
	if wood > 0:
		GameState.wood -= wood
		Events.wood_changed.emit(GameState.wood)
	var flowers := int(r.get("flowers", 0)) * times
	if flowers > 0:
		GameState.flowers -= flowers
		Events.flowers_changed.emit(GameState.flowers)
	GameState.try_spend(int(r.get("coins", 0)) * times)
	var cooked := false
	if r.has("upgrade"):
		var tier := mini(get_tier(r.upgrade) + 1, GameConfig.CRAFT_MAX_TIER)
		GameState.get_extra(&"craft")[String(r.upgrade)] = tier
		Events.craft_station_upgraded.emit(r.upgrade, tier)
		Events.sfx_cue.emit(&"craft_upgrade", _player_pos())
	elif r.get("special", &"") == &"arrows":
		GameState.set_arrows(GameState.get_arrow_capacity())
		Events.sfx_cue.emit(&"craft_done", _player_pos())
	else:
		var makes: Dictionary = r.get("makes", {})
		for id in makes:
			GameState.add_item(StringName(id), int(makes[id]) * times)
			cooked = cooked or GameConfig.CRAFT_MEALS.has(StringName(id))
		Events.sfx_cue.emit(&"cook_done" if cooked else &"craft_done", _player_pos())
	Events.recipe_crafted.emit(recipe_id, times)
	Events.progress_made.emit(&"cook" if cooked else &"craft", times)
	Medals.bump("meals_cooked" if cooked else "items_crafted", times)
	return times


# --- Using items (group "item_user") ----------------------------------------------------------

func can_use_item(id: StringName) -> bool:
	return get_use_problem(id) == ""


## True if this director knows how to use `id` at all (whatever the moment).
func is_usable(id: StringName) -> bool:
	return GameConfig.CRAFT_MEALS.has(id) or id in [&"fertilizer", &"bandage", &"bomb", &"scarecrow_kit", &"seed_pouch"]


## Why `id` can't be used right now ("" = it can).
func get_use_problem(id: StringName) -> String:
	if not is_usable(id):
		return "Can't be used"
	if GameState.get_item_count(id) <= 0:
		return "You have none"
	var player := _player()
	if player == null or (player.has_method("is_knocked_out") and player.is_knocked_out()):
		return "Not now"
	if GameConfig.CRAFT_MEALS.has(id):
		return ""
	match id:
		&"bandage":
			var health: Variant = player.get("health")
			if health is Object and health.current_health >= health.max_health:
				return "You are not hurt"
		&"fertilizer":
			if GameState.is_fertilized():
				return "The fields are already fed today"
			if not TimeManager.is_day():
				return "Feed the fields by day"
		&"scarecrow_kit":
			var plot := _field_near(player)
			if plot == null:
				return "Stand next to one of your fields"
			if _yard() != null and _yard().is_guarded(plot):
				return "This field already has a scarecrow"
		&"seed_pouch":
			var plot := _field_near(player)
			if plot == null:
				return "Stand next to one of your fields"
			if _empty_spots(plot).is_empty():
				return "No empty spot on this field"
	return ""


## Uses one `id` from the bag. False (and nothing taken) if it can't be used now.
func use_item(id: StringName) -> bool:
	if not can_use_item(id) or not GameState.take_item(id, 1):
		return false
	var player := _player()
	var at := player.global_position
	if GameConfig.CRAFT_MEALS.has(id):
		_eat(id, player)
	else:
		match id:
			&"bandage":
				player.get("health").heal(GameState.get_bandage_heal())
				Fx.float_text(player.get_parent(), at + Vector2(0, -60), tr("+%d HP") % GameState.get_bandage_heal(), Color(0.6, 1.0, 0.7))
				Events.sfx_cue.emit(&"craft_bandage", at)
			&"fertilizer":
				GameState.get_extra(&"craft")["fertilizer_day"] = GameState.day_number
				_sync_states()
				for plot in get_tree().get_nodes_in_group("red_plot"):
					if plot.has_method("is_unlocked") and plot.is_unlocked():
						Fx.burst(plot.get_parent(), plot.get_center(), &"leaves", Color(0.7, 1.0, 0.5))
				Events.show_message.emit("Fertilizer is in: your fields grow faster until dawn.")
				Events.sfx_cue.emit(&"craft_place", at)
			&"bomb":
				_throw_bomb(player)
			&"scarecrow_kit":
				var plot := _field_near(player)
				_yard().add_scarecrow(plot)
				Events.show_message.emit("The scarecrow is up: nobody touches this field tonight.")
				Events.sfx_cue.emit(&"craft_place", at)
			&"seed_pouch":
				var plot := _field_near(player)
				var kind := GameState.get_selected_seed()
				var spots := _empty_spots(plot)
				for spot in spots:
					spot.plant(kind)
				if plot.has_method("set_seed_kind"):
					plot.set_seed_kind(kind)
				Fx.float_text(plot.get_parent(), plot.get_center() + Vector2(0, -40),
					tr("%d x %s") % [spots.size(), tr(FlowerCatalog.get_display_name(kind))], Color(0.75, 1.0, 0.55))
				Events.sfx_cue.emit(&"craft_place", at)
	Events.item_used.emit(id)
	return true


func _eat(id: StringName, player: Node2D) -> void:
	var craft := GameState.get_extra(&"craft")
	craft["meal"] = String(id)
	craft["meal_left"] = GameState.get_meal_sec(id)
	_applied_meal = &""  # a second helping of the same meal applies again (max HP first, then the heal)
	_sync_states()
	var health: Variant = player.get("health")
	var heal := GameState.get_meal_heal(id)
	if heal > 0 and health is Object:
		health.heal(heal)
	Fx.float_text(player.get_parent(), player.global_position + Vector2(0, -60), RecipeCatalog.item_name(id), Color(1.0, 0.85, 0.45))
	Fx.burst(player.get_parent(), player.global_position + Vector2(0, -30), &"golden")
	Events.sfx_cue.emit(&"craft_eat", player.global_position)
	Events.meal_changed.emit(id, float(craft["meal_left"]))
	Events.progress_made.emit(&"eat", 1)


func _throw_bomb(player: Node2D) -> void:
	var aim: Vector2 = player.get("aim") if player.get("aim") is Vector2 else Vector2.RIGHT
	if aim.length() < 0.1:
		aim = Vector2.RIGHT
	var bomb := BOMB.new()
	bomb.attacker = player
	bomb.from = player.global_position
	bomb.to = player.global_position + aim.normalized() * GameConfig.CRAFT_BOMB_THROW
	player.get_parent().add_child(bomb)
	bomb.global_position = player.global_position
	Events.sfx_cue.emit(&"craft_throw", player.global_position)


# --- What the world gives --------------------------------------------------------------------

func _on_fish_caught(kind: StringName, _coins: int, _big: bool, _at: Vector2) -> void:
	var n := int(GameConfig.CRAFT_FISH_ITEMS.get(kind, 0))
	if n > 0:
		GameState.add_item(&"fish", n)


func _on_forage_picked(kind: StringName, _at: Vector2, _by: Node) -> void:
	var row: Array = GameConfig.CRAFT_FORAGE_ITEMS.get(kind, [])
	if row.size() == 2:
		GameState.add_item(row[0], int(row[1]))


## A Build Kit in the bag pays the piece back.
func _on_arms_piece_placed(kind: StringName, at: Vector2) -> void:
	if GameState.get_item_count(&"build_kit") <= 0:
		return
	var cost := GameState.get_arms_cost(kind)
	if cost == Vector2i.ZERO or not GameState.take_item(&"build_kit", 1):
		return
	if cost.x > 0:
		GameState.add_coins(cost.x)
	if cost.y > 0:
		GameState.wood += cost.y
		Events.wood_changed.emit(GameState.wood)
	var world := _yard().get_parent() if _yard() else null
	if world:
		Fx.float_text(world, at + Vector2(0, -40), tr("Build Kit: free!"), Color(0.75, 0.9, 1.0))
	Events.item_used.emit(&"build_kit")


func _on_day_started(_day: int) -> void:
	_sync_states()
	if _yard():
		_yard().sync_scarecrows()


# --- Helpers ---------------------------------------------------------------------------------

func _player() -> Node2D:
	return get_tree().get_first_node_in_group("player") as Node2D


func _player_pos() -> Vector2:
	var p := _player()
	return p.global_position if p else Vector2.ZERO


func _yard() -> CraftYard:
	return get_tree().get_first_node_in_group("craft_yard") as CraftYard


## Your unlocked field the player stands at (null = none close enough).
func _field_near(player: Node2D) -> FarmPlot:
	var best: FarmPlot = null
	var best_d := GameConfig.CRAFT_FIELD_REACH
	for node in get_tree().get_nodes_in_group("red_plot"):
		var plot := node as FarmPlot
		if plot == null or not plot.is_unlocked():
			continue
		var d := player.global_position.distance_to(plot.get_center())
		if d <= best_d:
			best_d = d
			best = plot
	return best


func _empty_spots(plot: FarmPlot) -> Array:
	var list: Array = []
	for spot in plot.spots:
		if spot.stage == CropSpot.Stage.EMPTY:
			list.append(spot)
	return list


func _tutorial_active() -> bool:
	var tutorial := get_tree().get_first_node_in_group("tutorial")
	return tutorial != null and tutorial.has_method("is_active") and tutorial.is_active()
