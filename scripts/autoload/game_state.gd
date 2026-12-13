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
## Village: wood + which building stands on which build site (data/buildings/).

var coins: int = 0
var flowers: int = 0
var wood: int = 0
var day_number: int = 1
## upgrade id (StringName) -> current level (int)
var upgrade_levels: Dictionary = {}
var owned_weapons: Array[StringName] = [WeaponCatalog.STARTING_WEAPON]
var equipped_weapon: StringName = WeaponCatalog.STARTING_WEAPON
## Build site id (String) -> building id (StringName) standing there.
var village: Dictionary = {}
var is_game_over: bool = false
## Debug/tests: >= 0 replaces the crit / golden flower chance (0 = never, 1 = always).
var crit_chance_override: float = -1.0
var golden_chance_override: float = -1.0


func _ready() -> void:
	reset()


## Start a brand-new game.
func reset() -> void:
	coins = GameConfig.START_COINS
	flowers = 0
	wood = 0
	village = {}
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
	Events.wood_changed.emit(wood)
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
	if earned > 0:
		Events.progress_made.emit(&"sell", earned)
	return earned


# --- Wood & village ------------------------------------------------------------

func add_wood(amount: int) -> void:
	wood += amount
	Events.wood_changed.emit(wood)
	if amount > 0:
		Events.progress_made.emit(&"wood", amount)


func get_building_at(site_id: String) -> BuildingData:
	return BuildingCatalog.get_by_id(village[site_id]) if village.has(site_id) else null


func count_buildings(building_id: StringName) -> int:
	return village.values().count(building_id)


## Why a building can't be built right now ("" = it can).
func get_build_problem(building_id: StringName) -> String:
	var data := BuildingCatalog.get_by_id(building_id)
	if data == null:
		return "Unknown building"
	if data.max_count > 0 and count_buildings(building_id) >= data.max_count:
		return "You already have one"
	if coins < data.coin_cost:
		return "Not enough coins"
	if wood < data.wood_cost:
		return "Not enough wood"
	return ""


## Pays and records the building. BuildSite and the helpers react to
## Events.building_built.
func build(site_id: String, building_id: StringName) -> bool:
	if village.has(site_id) or get_build_problem(building_id) != "":
		return false
	var data := BuildingCatalog.get_by_id(building_id)
	coins -= data.coin_cost
	wood -= data.wood_cost
	Events.coins_changed.emit(coins)
	Events.wood_changed.emit(wood)
	village[site_id] = building_id
	Events.building_built.emit(site_id, building_id)
	return true


## How many of your buildings came with a helper.
func get_helper_count() -> int:
	var count := 0
	for building_id in village.values():
		var data := BuildingCatalog.get_by_id(building_id)
		if data and data.job != GameConfig.HelperJob.NONE:
			count += 1
	return count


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
## (v0.6: every stat below also goes through Arcade.modify() = perks + buffs.)
func get_weapon_damage(weapon: WeaponData) -> int:
	return roundi(Arcade.modify(weapon.damage + get_upgrade_value(&"player_strength"), &"damage"))

## Seconds between attacks with `weapon` (attack-speed perks/buffs shrink it).
func get_attack_cooldown(weapon: WeaponData) -> float:
	return maxf(GameConfig.MIN_ATTACK_COOLDOWN, Arcade.modify(weapon.cooldown, &"attack_cooldown"))

func get_player_max_hp() -> int:
	return roundi(Arcade.modify(GameConfig.PLAYER_MAX_HP, &"max_hp"))

func get_dodge_cooldown() -> float:
	return Arcade.modify(GameConfig.DODGE_COOLDOWN, &"dodge_cooldown")

## How hard your hits push enemies.
func get_knockback(crit: bool) -> float:
	return Arcade.modify(GameConfig.CRIT_KNOCKBACK if crit else GameConfig.KNOCKBACK, &"knockback")

## Pickups (power-ups, loot) within this many px fly to you.
func get_magnet_radius() -> float:
	return Arcade.modify(GameConfig.MAGNET_RADIUS, &"magnet_radius")

## Damage of the weapon in your hand right now.
func get_player_damage() -> int:
	return get_weapon_damage(get_equipped_weapon())

func get_chest_loot() -> int:
	return (GameConfig.CHEST_LOOT_BASE + GameConfig.CHEST_LOOT_PER_NIGHT * (day_number - 1)) * get_reward_multiplier()

## Chance per swing / arrow of a critical hit, and what a crit does to damage.
func get_crit_chance() -> float:
	return crit_chance_override if crit_chance_override >= 0.0 else Arcade.modify(GameConfig.CRIT_CHANCE, &"crit_chance")

func get_crit_damage(base_damage: int) -> int:
	return roundi(base_damage * Arcade.modify(GameConfig.CRIT_MULTIPLIER, &"crit_damage"))

## Chance that one of your plants blooms golden, and its bonus coins.
func get_golden_chance() -> float:
	return golden_chance_override if golden_chance_override >= 0.0 else Arcade.modify(GameConfig.GOLDEN_FLOWER_CHANCE, &"golden_chance")

func get_golden_coins() -> int:
	return GameConfig.GOLDEN_FLOWER_COINS

## Blood moon: every BLOOD_MOON_EVERY-th night (night = the day number it follows).
func is_blood_moon_night(night: int) -> bool:
	return night > 0 and night % GameConfig.BLOOD_MOON_EVERY == 0

## True while a blood moon is in the sky right now.
func is_blood_moon() -> bool:
	return TimeManager.is_night() and is_blood_moon_night(day_number)

## Coins from fights and raids are doubled under a blood moon.
func get_reward_multiplier() -> int:
	return GameConfig.BLOOD_MOON_REWARD_MULT if is_blood_moon() else 1

func get_neighbor_ko_reward() -> int:
	return GameConfig.NEIGHBOR_KO_REWARD_COINS * get_reward_multiplier()

func get_minion_ko_reward() -> int:
	return GameConfig.MINION_KO_REWARD_COINS * get_reward_multiplier()

func get_raid_reward() -> int:
	return GameConfig.RAID_REWARD_COINS * get_reward_multiplier()

## Night report: coins for each star earned on `night`.
func get_night_star_coins(night: int) -> int:
	var coins_per_star := GameConfig.NIGHT_STAR_COINS + GameConfig.NIGHT_STAR_COINS_PER_NIGHT * (night - 1)
	return coins_per_star * (GameConfig.BLOOD_MOON_REWARD_MULT if is_blood_moon_night(night) else 1)

## Bonus for finishing every daily goal.
func get_goal_sweep_bonus() -> int:
	return GameConfig.GOAL_SWEEP_BONUS + GameConfig.GOAL_SWEEP_BONUS_PER_DAY * (day_number - 1)

func _enemy_hp_multiplier() -> float:
	return GameConfig.BLOOD_MOON_ENEMY_HP_MULT if is_blood_moon() else 1.0

func _enemy_damage_multiplier() -> float:
	return GameConfig.BLOOD_MOON_ENEMY_DAMAGE_MULT if is_blood_moon() else 1.0

func get_player_speed() -> float:
	return Arcade.modify(GameConfig.PLAYER_SPEED + get_upgrade_value(&"player_boots"), &"move_speed")

func get_red_house_max_hp() -> int:
	return GameConfig.HOUSE_BASE_HP + int(get_upgrade_value(&"house_walls"))

func get_thorns_damage() -> int:
	return int(get_upgrade_value(&"house_thorns"))

func get_growth_multiplier() -> float:
	return Arcade.modify(1.0 + get_upgrade_value(&"farm_fertilizer"), &"growth")

## Flowers from harvesting ONE of your spots. Bigger Harvest gives a chance
## (25% per level) of one extra flower; 100% = always one extra.
func roll_harvest_amount() -> int:
	var bonus := get_upgrade_value(&"farm_bigger_harvest")
	var amount := GameConfig.FLOWERS_PER_SPOT + int(bonus)
	if randf() < bonus - floorf(bonus):
		amount += 1
	return amount

## Your fields: the first one + one per More Farmland level.
func get_field_count() -> int:
	return 1 + get_upgrade_level(&"farm_more_fields")

## Watering also waters thirsty spots this close (pixels). 0 = just the one.
func get_watering_radius() -> float:
	return get_upgrade_value(&"farm_watering_can")

func get_flower_price() -> int:
	return GameConfig.FLOWER_SELL_PRICE + int(get_upgrade_value(&"farm_flower_quality"))

## The neighbor gets tougher every night so upgrades stay important.
## (Blood moon nights multiply enemy HP and damage.)
func get_neighbor_max_hp() -> int:
	return roundi((GameConfig.NEIGHBOR_BASE_HP + GameConfig.NEIGHBOR_HP_PER_NIGHT * (day_number - 1)) * _enemy_hp_multiplier())

func get_neighbor_damage() -> int:
	return roundi((GameConfig.NEIGHBOR_BASE_DAMAGE + GameConfig.NEIGHBOR_DAMAGE_PER_NIGHT * (day_number - 1)) * _enemy_damage_multiplier())

## The neighbor keeps up with your village: one helper for each of yours, and
## at least one every NEIGHBOR_HIRE_EVERY_DAYS days, up to NEIGHBOR_MAX_HELPERS.
func get_neighbor_helper_count() -> int:
	var by_time := (day_number - 1) / GameConfig.NEIGHBOR_HIRE_EVERY_DAYS
	return mini(GameConfig.NEIGHBOR_MAX_HELPERS, maxi(get_helper_count(), by_time))

func get_minion_max_hp() -> int:
	return roundi((GameConfig.MINION_BASE_HP + GameConfig.MINION_HP_PER_NIGHT * (day_number - 1)) * _enemy_hp_multiplier())

func get_minion_damage() -> int:
	return roundi((GameConfig.MINION_BASE_DAMAGE + GameConfig.MINION_DAMAGE_PER_NIGHT * (day_number - 1)) * _enemy_damage_multiplier())

## MEGA BLUE, the blood-moon boss. He only appears under a blood moon, so the
## blood-moon multipliers always apply to him.
func get_boss_max_hp() -> int:
	return roundi((GameConfig.BOSS_BASE_HP + GameConfig.BOSS_HP_PER_NIGHT * (day_number - 1)) \
		* GameConfig.BLOOD_MOON_ENEMY_HP_MULT)

## Damage of one boss move (`base` from GameConfig.BOSS_*_DAMAGE) tonight.
func get_boss_move_damage(base: int) -> int:
	return roundi((base + GameConfig.BOSS_DAMAGE_PER_NIGHT * (day_number - 1)) \
		* GameConfig.BLOOD_MOON_ENEMY_DAMAGE_MULT)

func get_boss_reward() -> int:
	return GameConfig.BOSS_REWARD_COINS * get_reward_multiplier()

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
		"wood": wood,
		"village": village.duplicate(),
		"day_number": day_number,
		"upgrade_levels": levels,
		"owned_weapons": owned_weapons.map(func(w: StringName) -> String: return String(w)),
		"equipped_weapon": String(equipped_weapon),
	}


func from_save_dict(data: Dictionary) -> void:
	coins = int(data.get("coins", GameConfig.START_COINS))
	flowers = int(data.get("flowers", 0))
	wood = int(data.get("wood", 0))
	village = {}
	var saved_village: Dictionary = data.get("village", {})
	for site_id in saved_village:
		if BuildingCatalog.get_by_id(StringName(saved_village[site_id])):
			village[String(site_id)] = StringName(saved_village[site_id])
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
