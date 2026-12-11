extends Node
## Persistent player progress (autoload name: GameState).
##
## Holds everything that must survive between nights and between play
## sessions: coins, flowers, day number and upgrade levels.
## It also exposes the "derived stats" section: every gameplay number that an
## upgrade can change is calculated HERE, so you only ever look in one place.
##
## Saved/loaded by SaveManager through to_save_dict() / from_save_dict().
## Weapons: owned_weapons + equipped_weapon (definitions in data/weapons/).

var coins: int = 0
var flowers: int = 0
var day_number: int = 1
## upgrade id (StringName) -> current level (int)
var upgrade_levels: Dictionary = {}
var owned_weapons: Array[StringName] = [WeaponCatalog.STARTING_WEAPON]
var equipped_weapon: StringName = WeaponCatalog.STARTING_WEAPON
var is_game_over: bool = false


func _ready() -> void:
	reset()


## Start a brand-new game.
func reset() -> void:
	coins = GameConfig.START_COINS
	flowers = 0
	day_number = 1
	upgrade_levels = {}
	owned_weapons = [WeaponCatalog.STARTING_WEAPON]
	equipped_weapon = WeaponCatalog.STARTING_WEAPON
	is_game_over = false
	emit_all()


## Re-broadcast every value so freshly loaded UI can catch up.
func emit_all() -> void:
	Events.coins_changed.emit(coins)
	Events.flowers_changed.emit(flowers)
	Events.weapon_equipped.emit(equipped_weapon)


# --- Coins & flowers -----------------------------------------------------------

func add_coins(amount: int) -> void:
	coins += amount
	Events.coins_changed.emit(coins)


## Returns true and removes the coins if the player can afford it.
func try_spend(amount: int) -> bool:
	if coins < amount:
		return false
	coins -= amount
	Events.coins_changed.emit(coins)
	return true


func add_flowers(amount: int) -> void:
	flowers += amount
	Events.flowers_changed.emit(flowers)


## Sells every flower. Returns the coins earned.
func sell_all_flowers() -> int:
	var earned := flowers * get_flower_price()
	flowers = 0
	Events.flowers_changed.emit(flowers)
	add_coins(earned)
	return earned


# --- Upgrades -------------------------------------------------------------------

func get_upgrade_level(id: StringName) -> int:
	return upgrade_levels.get(id, 0)


## Total bonus an upgrade gives at its current level (0 if not bought).
func get_upgrade_value(id: StringName) -> float:
	var data := UpgradeCatalog.get_by_id(id)
	if data == null:
		push_warning("Unknown upgrade id: %s" % id)
		return 0.0
	return data.get_value(get_upgrade_level(id))


func is_upgrade_maxed(id: StringName) -> bool:
	var data := UpgradeCatalog.get_by_id(id)
	return data != null and get_upgrade_level(id) >= data.max_level


func get_upgrade_cost(id: StringName) -> int:
	var data := UpgradeCatalog.get_by_id(id)
	return data.get_cost(get_upgrade_level(id)) if data else 0


func buy_upgrade(id: StringName) -> bool:
	if is_upgrade_maxed(id):
		return false
	if not try_spend(get_upgrade_cost(id)):
		return false
	upgrade_levels[id] = get_upgrade_level(id) + 1
	Events.upgrade_purchased.emit(id, upgrade_levels[id])
	return true


# --- Weapons -----------------------------------------------------------------

func owns_weapon(id: StringName) -> bool:
	return owned_weapons.has(id)


func buy_weapon(id: StringName) -> bool:
	var data := WeaponCatalog.get_by_id(id)
	if data == null or owns_weapon(id) or not try_spend(data.cost):
		return false
	owned_weapons.append(id)
	Events.weapon_purchased.emit(id)
	equip_weapon(id)
	return true


func equip_weapon(id: StringName) -> void:
	if not owns_weapon(id):
		return
	equipped_weapon = id
	Events.weapon_equipped.emit(id)


## Next owned weapon, in catalog order (Q key).
func cycle_weapon() -> void:
	var owned_in_order: Array[StringName] = []
	for data in WeaponCatalog.all():
		if owns_weapon(data.id):
			owned_in_order.append(data.id)
	if owned_in_order.size() > 1:
		var i := owned_in_order.find(equipped_weapon)
		equip_weapon(owned_in_order[(i + 1) % owned_in_order.size()])


func get_equipped_weapon() -> WeaponData:
	var data := WeaponCatalog.get_by_id(equipped_weapon)
	return data if data else WeaponCatalog.get_by_id(WeaponCatalog.STARTING_WEAPON)


# --- Derived stats (the ONE place upgrades turn into numbers) -------------------

## Damage of a weapon including the Mushroom Muscles upgrade.
func get_weapon_damage(weapon: WeaponData) -> int:
	return weapon.damage + int(get_upgrade_value(&"player_strength"))

## Damage of the weapon in your hand right now.
func get_player_damage() -> int:
	return get_weapon_damage(get_equipped_weapon())

func get_chest_loot() -> int:
	return GameConfig.CHEST_LOOT_BASE + GameConfig.CHEST_LOOT_PER_NIGHT * (day_number - 1)

func get_player_speed() -> float:
	return GameConfig.PLAYER_SPEED + get_upgrade_value(&"player_boots")

func get_red_house_max_hp() -> int:
	return GameConfig.HOUSE_BASE_HP + int(get_upgrade_value(&"house_walls"))

func get_thorns_damage() -> int:
	return int(get_upgrade_value(&"house_thorns"))

func get_growth_multiplier() -> float:
	return 1.0 + get_upgrade_value(&"farm_fertilizer")

## Flowers from harvesting ONE of your spots. Bigger Harvest gives a chance
## (25% per level) of one extra flower; 100% = always one extra.
func roll_harvest_amount() -> int:
	var bonus := get_upgrade_value(&"farm_bigger_harvest")
	var amount := GameConfig.FLOWERS_PER_SPOT + int(bonus)
	if randf() < bonus - floorf(bonus):
		amount += 1
	return amount

func get_flower_price() -> int:
	return GameConfig.FLOWER_SELL_PRICE + int(get_upgrade_value(&"farm_flower_quality"))

## The neighbor gets tougher every night so upgrades stay important.
func get_neighbor_max_hp() -> int:
	return GameConfig.NEIGHBOR_BASE_HP + GameConfig.NEIGHBOR_HP_PER_NIGHT * (day_number - 1)

func get_neighbor_damage() -> int:
	return GameConfig.NEIGHBOR_BASE_DAMAGE + GameConfig.NEIGHBOR_DAMAGE_PER_NIGHT * (day_number - 1)

func get_blue_house_max_hp() -> int:
	return GameConfig.BLUE_HOUSE_BASE_HP + GameConfig.BLUE_HOUSE_HP_PER_DAY * (day_number - 1)


# --- Save / load --------------------------------------------------------------

func to_save_dict() -> Dictionary:
	var levels := {}
	for id in upgrade_levels:
		levels[String(id)] = upgrade_levels[id]
	return {
		"coins": coins,
		"flowers": flowers,
		"day_number": day_number,
		"upgrade_levels": levels,
		"owned_weapons": owned_weapons.map(func(w: StringName) -> String: return String(w)),
		"equipped_weapon": String(equipped_weapon),
	}


func from_save_dict(data: Dictionary) -> void:
	coins = int(data.get("coins", GameConfig.START_COINS))
	flowers = int(data.get("flowers", 0))
	day_number = int(data.get("day_number", 1))
	upgrade_levels = {}
	var levels: Dictionary = data.get("upgrade_levels", {})
	for id in levels:
		upgrade_levels[StringName(id)] = int(levels[id])
	owned_weapons = []
	for w in data.get("owned_weapons", [String(WeaponCatalog.STARTING_WEAPON)]):
		if WeaponCatalog.get_by_id(StringName(w)):
			owned_weapons.append(StringName(w))
	if not owned_weapons.has(WeaponCatalog.STARTING_WEAPON):
		owned_weapons.push_front(WeaponCatalog.STARTING_WEAPON)
	equipped_weapon = StringName(data.get("equipped_weapon", String(WeaponCatalog.STARTING_WEAPON)))
	if not owns_weapon(equipped_weapon):
		equipped_weapon = WeaponCatalog.STARTING_WEAPON
	is_game_over = false
	emit_all()
