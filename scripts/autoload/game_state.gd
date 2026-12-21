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
## v0.7: Town Hall level = village level (1..GameConfig.VILLAGE_MAX_LEVEL).
var village_level: int = 1
## v0.7: build site id (String) -> building level (int). Missing = level 1.
var building_levels: Dictionary = {}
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
	village_level = 1
	building_levels = {}
	extras = {}
	day_number = 1
	upgrade_levels = {}
	owned_weapons = [WeaponCatalog.STARTING_WEAPON]
	equipped_weapon = WeaponCatalog.STARTING_WEAPON
	_reset_run()  # v0.9 [RUN]: grudge level, legacy start bonuses, strikes
	reset_villager_jobs()
	is_game_over = false
	emit_all()


## Re-broadcast every value so freshly loaded UI can catch up.
func emit_all() -> void:
	Events.coins_changed.emit(coins)
	Events.flowers_changed.emit(flowers)
	Events.wood_changed.emit(wood)
	Events.weapon_equipped.emit(equipped_weapon)
	Events.village_level_changed.emit(village_level, false)
	_emit_villager_jobs()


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
	if data.unlock_village_level > village_level:
		return tr("Needs Town Hall Lv %d") % data.unlock_village_level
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


## Level of the building on `site_id` (0 = nothing built there).
func get_building_level(site_id: String) -> int:
	return int(building_levels.get(site_id, 1)) if village.has(site_id) else 0


## Coins (x) and wood (y) to raise the building on `site_id` one level.
## (0, 0) when there is nothing to upgrade.
func get_building_upgrade_cost(site_id: String) -> Vector2i:
	var data := get_building_at(site_id)
	var level := get_building_level(site_id)
	if data == null or level >= data.max_level:
		return Vector2i.ZERO
	var i := level - 1
	var coins_needed: int = data.level_coin_costs[i] if i < data.level_coin_costs.size() else 0
	var wood_needed: int = data.level_wood_costs[i] if i < data.level_wood_costs.size() else 0
	return Vector2i(coins_needed, wood_needed)


## Why the building on `site_id` can't be upgraded right now ("" = it can).
func get_building_upgrade_problem(site_id: String) -> String:
	var data := get_building_at(site_id)
	if data == null:
		return "Nothing built here"
	var level := get_building_level(site_id)
	if level >= data.max_level:
		return "Max level"
	# A building can't outgrow the Town Hall.
	if level + 1 > village_level:
		return tr("Needs Town Hall Lv %d") % (level + 1)
	var cost := get_building_upgrade_cost(site_id)
	if coins < cost.x:
		return "Not enough coins"
	if wood < cost.y:
		return "Not enough wood"
	return ""


func upgrade_building(site_id: String) -> bool:
	if get_building_upgrade_problem(site_id) != "":
		return false
	var cost := get_building_upgrade_cost(site_id)
	coins -= cost.x
	wood -= cost.y
	Events.coins_changed.emit(coins)
	Events.wood_changed.emit(wood)
	building_levels[site_id] = get_building_level(site_id) + 1
	Events.building_upgraded.emit(site_id, building_levels[site_id])
	return true


# --- Village level (Town Hall) -------------------------------------------------

func is_village_maxed() -> bool:
	return village_level >= GameConfig.VILLAGE_MAX_LEVEL


## Coins (x) and wood (y) for the next Town Hall level ((0, 0) when maxed).
func get_village_upgrade_cost() -> Vector2i:
	if is_village_maxed():
		return Vector2i.ZERO
	var i := village_level - 1
	return get_run_village_cost(Vector2i(GameConfig.VILLAGE_LEVEL_COINS[i], GameConfig.VILLAGE_LEVEL_WOOD[i]))  # v0.9 [RUN]


## Why the Town Hall can't be upgraded right now ("" = it can).
func get_village_upgrade_problem() -> String:
	if is_village_maxed():
		return "Max level"
	var cost := get_village_upgrade_cost()
	if coins < cost.x:
		return "Not enough coins"
	if wood < cost.y:
		return "Not enough wood"
	return ""


func upgrade_village() -> bool:
	if get_village_upgrade_problem() != "":
		return false
	var cost := get_village_upgrade_cost()
	coins -= cost.x
	wood -= cost.y
	Events.coins_changed.emit(coins)
	Events.wood_changed.emit(wood)
	village_level += 1
	Events.village_level_changed.emit(village_level, true)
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


## Why the shop won't sell weapon `id` yet ("" = it can be bought, money aside).
func get_weapon_lock_problem(id: StringName) -> String:
	var data := WeaponCatalog.get_by_id(id)
	if data == null:
		return "Unknown weapon"
	if data.unlock_village_level > village_level:
		return tr("Needs Town Hall Lv %d") % data.unlock_village_level
	return ""


func buy_weapon(id: StringName) -> bool:
	var data := WeaponCatalog.get_by_id(id)
	if data == null or owns_weapon(id) or get_weapon_lock_problem(id) != "" or not try_spend(data.cost):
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
	if weapon.kind == WeaponData.Kind.GUN:
		return get_gun_damage(weapon)  # per pellet; strength scales guns in %
	return roundi(Arcade.modify(weapon.damage + get_upgrade_value(&"player_strength"), &"damage"))

## Seconds between attacks with `weapon` (attack-speed perks/buffs shrink it).
func get_attack_cooldown(weapon: WeaponData) -> float:
	return maxf(GameConfig.MIN_ATTACK_COOLDOWN, Arcade.modify(weapon.cooldown, &"attack_cooldown"))

func get_player_max_hp() -> int:
	return roundi(Arcade.modify(GameConfig.PLAYER_MAX_HP + get_comfort_max_hp(), &"max_hp"))  # v0.10 [HOME]: comfort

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
## v0.9 [RUN]: the run's Final Night is one too; Blood Feud (grudge) makes them more often.
func is_blood_moon_night(night: int) -> bool:
	return night > 0 and (night % get_blood_moon_every() == 0 or is_final_night(night))

## True while a blood moon is in the sky right now.
func is_blood_moon() -> bool:
	return TimeManager.is_night() and is_blood_moon_night(day_number)

## Coins from fights and raids are doubled under a blood moon.
func get_reward_multiplier() -> int:
	return GameConfig.BLOOD_MOON_REWARD_MULT if is_blood_moon() else 1

## v0.8: KO coins x the difficulty reward multiplier too (harder pays more).
func get_neighbor_ko_reward() -> int:
	return _ko_reward(GameConfig.NEIGHBOR_KO_REWARD_COINS)

func get_minion_ko_reward() -> int:
	return _ko_reward(GameConfig.MINION_KO_REWARD_COINS)

func get_raid_reward() -> int:
	return GameConfig.RAID_REWARD_COINS * get_reward_multiplier()

## Night report: coins for each star earned on `night`.
func get_night_star_coins(night: int) -> int:
	var coins_per_star := GameConfig.NIGHT_STAR_COINS + GameConfig.NIGHT_STAR_COINS_PER_NIGHT * (night - 1)
	return coins_per_star * (GameConfig.BLOOD_MOON_REWARD_MULT if is_blood_moon_night(night) else 1)

## Bonus for finishing every daily goal.
func get_goal_sweep_bonus() -> int:
	return GameConfig.GOAL_SWEEP_BONUS + GameConfig.GOAL_SWEEP_BONUS_PER_DAY * (day_number - 1)

## v0.8: blood moon x difficulty (GameState.difficulty).
## v0.9 [RUN]: x the grudge level's multipliers.
func _enemy_hp_multiplier() -> float:
	return (GameConfig.BLOOD_MOON_ENEMY_HP_MULT if is_blood_moon() else 1.0) * get_difficulty_hp_mult() \
		* get_grudge_enemy_hp_mult()

func _enemy_damage_multiplier() -> float:
	return (GameConfig.BLOOD_MOON_ENEMY_DAMAGE_MULT if is_blood_moon() else 1.0) * get_difficulty_damage_mult() \
		* get_grudge_enemy_damage_mult()

func get_player_speed() -> float:
	return Arcade.modify(GameConfig.PLAYER_SPEED + get_upgrade_value(&"player_boots"), &"move_speed")

## Your house = the Town Hall: it grows with the village level.
func get_red_house_max_hp() -> int:
	return get_run_town_hall_hp(GameConfig.HOUSE_BASE_HP + int(get_upgrade_value(&"house_walls")) \
		+ GameConfig.TOWN_HALL_HP_PER_LEVEL * (village_level - 1))  # v0.9 [RUN]: legacy + grudge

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
	return get_market_price(maxi(1, roundi(maxi(1, GameConfig.FLOWER_SELL_PRICE + int(get_upgrade_value(&"farm_flower_quality")) \
		- get_grudge_flower_price_cut()) * get_season_price_factor())))  # v0.9 [RUN]: Flower Glut (grudge); v0.10 [TOWN]: x today's market; v0.11 [SEASON]: x the season

## The neighbor gets tougher every night so upgrades stay important.
## (Blood moon nights multiply enemy HP and damage.)
func get_neighbor_max_hp() -> int:
	return roundi((GameConfig.NEIGHBOR_BASE_HP + GameConfig.NEIGHBOR_HP_PER_NIGHT * (day_number - 1)) * _enemy_hp_multiplier() \
		* get_rival_hp_mult())  # v0.10 [RIVAL]: the toughness he bought

func get_neighbor_damage() -> int:
	return roundi((GameConfig.NEIGHBOR_BASE_DAMAGE + GameConfig.NEIGHBOR_DAMAGE_PER_NIGHT * (day_number - 1)) * _enemy_damage_multiplier() \
		* get_rival_damage_mult())  # v0.10 [RIVAL]: the strength he bought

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
## (v0.8: x the difficulty multipliers too.)
func get_boss_max_hp() -> int:
	return roundi((GameConfig.BOSS_BASE_HP + GameConfig.BOSS_HP_PER_NIGHT * (day_number - 1)) \
		* GameConfig.BLOOD_MOON_ENEMY_HP_MULT * get_difficulty_hp_mult() * get_grudge_boss_hp_mult())  # v0.9 [RUN]

## Damage of one boss move (`base` from GameConfig.BOSS_*_DAMAGE) tonight.
func get_boss_move_damage(base: int) -> int:
	return roundi((base + GameConfig.BOSS_DAMAGE_PER_NIGHT * (day_number - 1)) \
		* GameConfig.BLOOD_MOON_ENEMY_DAMAGE_MULT * get_difficulty_damage_mult() * get_grudge_boss_damage_mult())  # v0.9 [RUN]

func get_boss_reward() -> int:
	return _ko_reward(GameConfig.BOSS_REWARD_COINS)

func get_blue_house_max_hp() -> int:
	return GameConfig.BLUE_HOUSE_BASE_HP + GameConfig.BLUE_HOUSE_HP_PER_DAY * (day_number - 1)

## v0.7 core: guns. Shots per magazine and seconds per reload (perks/buffs can
## change them through the &"magazine" and &"reload" stats).
func get_magazine_size(weapon: WeaponData) -> int:
	return maxi(1, roundi(Arcade.modify(weapon.magazine, &"magazine"))) if weapon.magazine > 0 else 0

func get_reload_sec(weapon: WeaponData) -> float:
	return maxf(0.1, Arcade.modify(weapon.reload_sec, &"reload"))

## Max HP of the village building on `site_id` (0 = nothing built).
func get_building_max_hp(site_id: String) -> int:
	var data := get_building_at(site_id)
	if data == null:
		return 0
	return data.max_hp + data.hp_per_level * (get_building_level(site_id) - 1)

# --- v0.7 [G1 GUNS] derived stats: add below ---

## Damage of ONE bullet / pellet of `weapon` (a gun). Mushroom Muscles adds a
## percentage per bullet (GUN_STRENGTH_PCT_PER_POINT), not +5 per pellet, so
## every gun gains about the same DPS per level; perks/buffs (&"damage") on top.
func get_gun_damage(weapon: WeaponData) -> int:
	var strength := get_upgrade_value(&"player_strength")
	var base := weapon.damage * (1.0 + strength * GameConfig.GUN_STRENGTH_PCT_PER_POINT)
	return maxi(1, roundi(Arcade.modify(base, &"damage")))

## Seconds between shots (attack-speed perks/buffs apply; guns have a lower floor).
func get_gun_cooldown(weapon: WeaponData) -> float:
	return maxf(GameConfig.GUN_MIN_COOLDOWN, Arcade.modify(weapon.cooldown, &"attack_cooldown"))

## Push of one bullet of `weapon` (knockback perks apply). Explosions use it as blast power.
func get_gun_knockback(weapon: WeaponData, crit: bool) -> float:
	if weapon.knockback < 0.0:
		return get_knockback(crit)
	return Arcade.modify(weapon.knockback * (1.5 if crit else 1.0), &"knockback")

## Your walking speed with `weapon` in hand (heavy guns slow you down).
func get_move_speed_with(weapon: WeaponData) -> float:
	return get_player_speed() * (weapon.move_speed_mult if weapon else 1.0)

# --- v0.7 [G2 WAVES] derived stats: add below ---

## Raid waves on night `night` (the night after day `night`).
func get_wave_count(night: int) -> int:
	return mini(GameConfig.WAVES_MAX, GameConfig.WAVES_BASE + maxi(0, night - 1) / GameConfig.WAVES_EVERY_NIGHTS) \
		+ get_run_extra_waves(night)  # v0.9 [RUN]: Reinforcements (grudge) + the Final Night

## Raiders in wave `wave` (1-based) of `night`; blue_level = the neighbor's village level.
func get_wave_size(night: int, wave: int, blue_level: int = 1) -> int:
	var size := GameConfig.WAVE_RAIDERS_BASE + GameConfig.WAVE_RAIDERS_PER_NIGHT * maxi(0, night - 1) \
		+ GameConfig.WAVE_RAIDERS_PER_WAVE * maxi(0, wave - 1) \
		+ GameConfig.WAVE_RAIDERS_PER_BLUE_LEVEL * maxi(0, blue_level - 1)
	if is_blood_moon_night(night):
		size *= GameConfig.WAVE_BLOOD_MOON_SIZE_MULT
	size *= get_run_wave_size_mult()  # v0.9 [RUN]: Angry Mobs (grudge)
	size *= get_weather_raid_size_mult(night)  # v0.11 [SEASON]: storm = fewer, heat = more
	return clampi(floori(size + 0.001), 1, GameConfig.WAVE_RAIDERS_MAX)

## Coins for beating one wave / every wave of `night` (blood moon x2).
func get_wave_clear_coins(night: int) -> int:
	return (GameConfig.WAVE_CLEAR_COINS + GameConfig.WAVE_CLEAR_COINS_PER_NIGHT * maxi(0, night - 1)) \
		* (GameConfig.BLOOD_MOON_REWARD_MULT if is_blood_moon_night(night) else 1)

func get_all_waves_bonus(night: int) -> int:
	return (GameConfig.ALL_WAVES_BONUS + GameConfig.ALL_WAVES_BONUS_PER_NIGHT * maxi(0, night - 1)) \
		* (GameConfig.BLOOD_MOON_REWARD_MULT if is_blood_moon_night(night) else 1)

## Raider stats tonight (kind: &"grunt", &"gunner", &"bomber", &"shield").
func get_raider_max_hp(kind: StringName) -> int:
	return roundi((int(GameConfig.RAIDER_HP.get(kind, 25)) \
		+ int(GameConfig.RAIDER_HP_PER_NIGHT.get(kind, 5)) * (day_number - 1)) * _enemy_hp_multiplier() \
		* get_weather_raid_hp_mult())  # v0.11 [SEASON]: storm raiders are tougher

func get_raider_damage(kind: StringName) -> int:
	return roundi((int(GameConfig.RAIDER_DAMAGE.get(kind, 6)) \
		+ int(GameConfig.RAIDER_DAMAGE_PER_NIGHT.get(kind, 1)) * (day_number - 1)) * _enemy_damage_multiplier())

func get_raider_ko_reward(kind: StringName) -> int:
	return _ko_reward(int(GameConfig.RAIDER_KO_COINS.get(kind, 4)))

## Bullets in one gunner burst tonight.
func get_gunner_burst() -> int:
	return mini(GameConfig.GUNNER_BURST_MAX, GameConfig.GUNNER_BURST + (day_number - 1) / GameConfig.GUNNER_BURST_EVERY_NIGHTS)

## Hits a raider's shield takes before it breaks.
func get_raider_shield_hits() -> int:
	return GameConfig.RAIDER_SHIELD_HITS + GameConfig.RAIDER_SHIELD_HITS_PER_2_NIGHTS * ((day_number - 1) / 2)

## A knocked-out bomber's dropped bomb (hurts the blue side).
func get_dropped_bomb_damage() -> int:
	return GameConfig.DROPPED_BOMB_DAMAGE + GameConfig.DROPPED_BOMB_DAMAGE_PER_NIGHT * (day_number - 1)

## The neighbor carries a gun from get_neighbor_gun_from_night() on (v0.8: per difficulty).
func neighbor_has_gun() -> bool:
	return day_number >= get_neighbor_gun_from_night()

func get_neighbor_gun_damage() -> int:
	return roundi((GameConfig.NEIGHBOR_GUN_DAMAGE + GameConfig.NEIGHBOR_GUN_DAMAGE_PER_NIGHT \
		* maxi(0, day_number - get_neighbor_gun_from_night())) * _enemy_damage_multiplier())

# --- v0.7 [V1 VILLAGE] derived stats: add below ---
## Beds in the Town Hall itself (grows with the village level).
func get_town_hall_housing() -> int:
	return GameConfig.TOWN_HALL_HOUSING[clampi(village_level - 1, 0, GameConfig.TOWN_HALL_HOUSING.size() - 1)]

## Beds in your village: the Town Hall + every home (BuildingData.housing x its level).
func get_population_capacity() -> int:
	var beds := get_town_hall_housing()
	for site_id in village:
		var data := get_building_at(site_id)
		if data and data.housing > 0:
			beds += data.housing * get_building_level(site_id)
	return beds

## Villagers living in your village: every bed is taken (capped for performance).
func get_population() -> int:
	return mini(get_population_capacity(), GameConfig.VILLAGER_MAX)

## Coins one villager pays at dawn.
func get_tax_per_villager() -> int:
	return GameConfig.TAX_PER_VILLAGER[clampi(village_level - 1, 0, GameConfig.TAX_PER_VILLAGER.size() - 1)]

## Coins buildings pay at dawn (market stall Lv 2+...).
func get_building_dawn_income() -> int:
	var total := 0
	for site_id in village:
		var data := get_building_at(site_id)
		if data:
			total += int(BuildingData.at_level(data.dawn_income_per_level, get_building_level(site_id), 0))
	return total

## Everything paid at dawn: the villagers' tax + building income.
func get_dawn_tax() -> int:
	return get_population() * get_tax_per_villager() + get_building_dawn_income()

## Helpers the job hut on `site_id` sends out (0 = no job / nothing built).
func get_hut_workers(site_id: String) -> int:
	var data := get_building_at(site_id)
	if data == null or data.job == GameConfig.HelperJob.NONE:
		return 0
	return maxi(1, int(BuildingData.at_level(data.workers_per_level, get_building_level(site_id), 1)))

## Work speed of the hut's helpers (1.0 = normal).
func get_hut_work_speed(site_id: String) -> float:
	var data := get_building_at(site_id)
	if data == null:
		return 1.0
	return maxf(0.1, float(BuildingData.at_level(data.work_speed_per_level, get_building_level(site_id), 1.0)))

## Gun of the fighters from the building on `site_id` (&"" = melee).
func get_building_gun(site_id: String) -> StringName:
	var data := get_building_at(site_id)
	if data == null:
		return &""
	return StringName(BuildingData.at_level(data.gun_per_level, get_building_level(site_id), &""))

## Villagers the Armories arm at night (never more than live in the village).
func get_militia_count() -> int:
	var total := 0
	for site_id in village:
		var data := get_building_at(site_id)
		if data:
			total += int(BuildingData.at_level(data.militia_per_level, get_building_level(site_id), 0))
	return mini(total, get_population())

## Numbers of a villager gun (GameConfig.VILLAGER_GUNS); {} for melee/unknown.
func get_villager_gun(gun: StringName) -> Dictionary:
	return GameConfig.VILLAGER_GUNS.get(gun, {})

## The neighbor's own village level: up every BLUE_VILLAGE_LEVEL_EVERY_DAYS days,
## at most one level behind yours.
func get_blue_village_level() -> int:
	var by_days := 1 + (day_number - 1) / GameConfig.BLUE_VILLAGE_LEVEL_EVERY_DAYS
	return clampi(maxi(by_days, village_level - 1), 1, GameConfig.VILLAGE_MAX_LEVEL)

## Minions he keeps: one per helper of yours / one every few days (like before),
## plus one per blue village level above 1, capped by his village level.
func get_blue_minion_target() -> int:
	var level := get_blue_village_level()
	var by_time := (day_number - 1) / GameConfig.NEIGHBOR_HIRE_EVERY_DAYS + (level - 1)
	var cap: int = GameConfig.BLUE_MINION_CAP[clampi(level - 1, 0, GameConfig.BLUE_MINION_CAP.size() - 1)]
	return mini(cap, maxi(get_helper_count(), by_time))

## Unarmed blue villagers walking around his camp by day.
func get_blue_villager_count() -> int:
	return GameConfig.BLUE_VILLAGERS[clampi(get_blue_village_level() - 1, 0, GameConfig.BLUE_VILLAGERS.size() - 1)]

# --- v0.7 [V2 DEFENSES] derived stats: add below ---
## One number of a defense at a building level (GameConfig.DEFENSE_STATS; 0 if
## unknown). Damage stats go through Arcade.modify(&"defense_damage") so perks
## and buffs can boost every turret at once.
func get_defense_stat(building_id: StringName, stat: StringName, level: int) -> float:
	var table: Dictionary = GameConfig.DEFENSE_STATS.get(building_id, {})
	if not table.has(stat):
		return 0.0
	var values = table[stat]
	var value := float(values[clampi(level - 1, 0, values.size() - 1)]) if values is Array else float(values)
	if stat in GameConfig.DEFENSE_DAMAGE_STATS and value > 0.0:
		value = maxf(1.0, Arcade.modify(value, &"defense_damage"))
	if stat == &"range":
		value *= get_weather_turret_range_mult()  # v0.11 [SEASON]: fog
	return value


# --- v0.7 [F1 FUN] derived stats: add below ---

## Coins / wood in a supply crate on `day`.
func get_crate_coins(day: int = -1) -> int:
	var d := day_number if day < 0 else day
	return roundi(Arcade.modify(GameConfig.CRATE_COINS + GameConfig.CRATE_COINS_PER_DAY * (d - 1), &"crate_coins"))

func get_crate_wood(day: int = -1) -> int:
	var d := day_number if day < 0 else day
	return GameConfig.CRATE_WOOD + GameConfig.CRATE_WOOD_PER_DAY * (d - 1)

## The loot goblin: HP, coins per hit, jackpot for catching him.
func get_goblin_hp(day: int = -1) -> int:
	var d := day_number if day < 0 else day
	return GameConfig.GOBLIN_HP + GameConfig.GOBLIN_HP_PER_DAY * (d - 1)

func get_goblin_hit_coins(day: int = -1) -> int:
	var d := day_number if day < 0 else day
	return roundi(Arcade.modify(GameConfig.GOBLIN_HIT_COINS + GameConfig.GOBLIN_HIT_COINS_PER_DAY * (d - 1), &"goblin_coins"))

func get_goblin_jackpot(day: int = -1) -> int:
	var d := day_number if day < 0 else day
	return roundi(Arcade.modify(GameConfig.GOBLIN_JACKPOT + GameConfig.GOBLIN_JACKPOT_PER_DAY * (d - 1), &"goblin_coins"))

## Target Range: round length for a range of `level`; coins for a paid round's score.
func get_range_round_sec(level: int = 1) -> float:
	return GameConfig.RANGE_ROUND_SEC + GameConfig.RANGE_ROUND_SEC_PER_LEVEL * maxi(0, level - 1)

func get_range_coins(score: int) -> int:
	return clampi(roundi(score * GameConfig.RANGE_COINS_PER_POINT), 0, GameConfig.RANGE_COINS_MAX)

# --- v0.8 [DUEL] difficulty + tougher neighbor (vars and derived stats): add below ---

## DIFFICULTY (GameConfig.Difficulty). A global setting, not part of the save: read
## from GameConfig.SETTINGS_PATH ([gameplay] difficulty) when the game starts, written
## by set_difficulty(); reset() (new game) keeps it. Scripted (-s) runs (tests, shots)
## never touch the file and start on NORMAL.
var difficulty: int = _initial_difficulty()
## Tests: >= 0 replaces the neighbor's dodge chance. -1 = per difficulty, except 0
## while Arcade.paused (scripted runs), so random dodges never break exact checks.
var neighbor_dodge_chance_override: float = -1.0


func set_difficulty(value: int) -> void:
	difficulty = clampi(value, 0, GameConfig.Difficulty.size() - 1)
	if not _is_scripted_run():
		write_difficulty_setting(GameConfig.SETTINGS_PATH, difficulty)
	Events.difficulty_changed.emit(difficulty)


func get_difficulty_name(level: int = -1) -> String:
	return GameConfig.DIFFICULTY_NAMES[_difficulty_index(level)]


func get_difficulty_description(level: int = -1) -> String:
	return GameConfig.DIFFICULTY_DESCRIPTIONS[_difficulty_index(level)]


## [gameplay] difficulty from a settings file (NORMAL if there is none).
func read_difficulty_setting(path: String) -> int:
	var cfg := ConfigFile.new()
	if cfg.load(path) != OK:
		return GameConfig.DIFFICULTY_DEFAULT
	return clampi(int(cfg.get_value("gameplay", "difficulty", GameConfig.DIFFICULTY_DEFAULT)),
		0, GameConfig.Difficulty.size() - 1)


## Writes [gameplay] difficulty, keeping the file's other sections (Audio's volumes).
func write_difficulty_setting(path: String, value: int) -> bool:
	var cfg := ConfigFile.new()
	cfg.load(path)
	cfg.set_value("gameplay", "difficulty", value)
	return cfg.save(path) == OK


func _initial_difficulty() -> int:
	if _is_scripted_run():
		return GameConfig.DIFFICULTY_DEFAULT
	return read_difficulty_setting(GameConfig.SETTINGS_PATH)


## Same test as Arcade._is_scripted_run() (that autoload may not exist yet when
## this one is created): a -s script is the main loop.
static func _is_scripted_run() -> bool:
	var loop := Engine.get_main_loop()
	return loop != null and loop.get_script() != null


func _difficulty_index(level: int = -1) -> int:
	return clampi(difficulty if level < 0 else level, 0, GameConfig.Difficulty.size() - 1)


func get_difficulty_hp_mult(level: int = -1) -> float:
	return GameConfig.DIFFICULTY_ENEMY_HP_MULT[_difficulty_index(level)]


func get_difficulty_damage_mult(level: int = -1) -> float:
	return GameConfig.DIFFICULTY_ENEMY_DAMAGE_MULT[_difficulty_index(level)]


func get_difficulty_reward_mult(level: int = -1) -> float:
	return GameConfig.DIFFICULTY_REWARD_MULT[_difficulty_index(level)]


## KO / boss coins: base x blood moon x difficulty.
func _ko_reward(base: int) -> int:
	return maxi(1, roundi(base * get_reward_multiplier() * get_difficulty_reward_mult() * get_grudge_ko_mult()))  # v0.9 [RUN]


## The neighbor's duel numbers tonight (GameConfig "[DUEL]").
func get_neighbor_gun_from_night() -> int:
	return get_grudge_neighbor_gun_night(GameConfig.DUEL_GUN_FROM_NIGHT[_difficulty_index()])  # v0.9 [RUN]


func get_neighbor_windup_sec() -> float:
	return GameConfig.NEIGHBOR_WINDUP_SEC * GameConfig.DUEL_WINDUP_MULT[_difficulty_index()]


func get_neighbor_dodge_chance() -> float:
	if neighbor_dodge_chance_override >= 0.0:
		return neighbor_dodge_chance_override
	if Arcade.paused:
		return 0.0
	return GameConfig.DUEL_DODGE_CHANCE[_difficulty_index()]


## Hits in one melee attack (1 = no follow-up swings).
func get_neighbor_combo_hits() -> int:
	return GameConfig.DUEL_COMBO_HITS[_difficulty_index()]


## Seconds between lunges (0 = he doesn't lunge).
func get_neighbor_lunge_cooldown() -> float:
	return GameConfig.DUEL_LUNGE_COOLDOWN[_difficulty_index()]


func get_neighbor_lunge_windup_sec() -> float:
	return GameConfig.DUEL_LUNGE_WINDUP_SEC[_difficulty_index()]


func get_neighbor_lunge_damage() -> int:
	return maxi(1, roundi(get_neighbor_damage() * GameConfig.DUEL_LUNGE_DAMAGE_MULT))


func neighbor_strafes() -> bool:
	return GameConfig.DUEL_STRAFE[_difficulty_index()]


## Spore bombs tonight? (DUEL_BOMB_FROM_NIGHT, -1 = never on this difficulty.)
func neighbor_throws_bombs() -> bool:
	var from: int = GameConfig.DUEL_BOMB_FROM_NIGHT[_difficulty_index()]
	return from >= 0 and day_number >= from


func get_neighbor_bomb_cooldown() -> float:
	return GameConfig.DUEL_BOMB_COOLDOWN[_difficulty_index()]


func get_neighbor_bomb_damage() -> int:
	return roundi((GameConfig.DUEL_BOMB_DAMAGE + GameConfig.DUEL_BOMB_DAMAGE_PER_NIGHT * (day_number - 1)) \
		* _enemy_damage_multiplier())


func get_neighbor_gun_aim_sec() -> float:
	return GameConfig.NEIGHBOR_GUN_AIM_SEC * GameConfig.DUEL_GUN_AIM_MULT[_difficulty_index()]


## How much of a moving target's travel he aims ahead (0 = straight at you).
func get_neighbor_gun_lead() -> float:
	return GameConfig.DUEL_GUN_LEAD[_difficulty_index()]


func neighbor_can_enrage() -> bool:
	return GameConfig.DUEL_RAGE[_difficulty_index()]

# --- v0.8 [JOBS] villager jobs (vars and derived stats): add below ---

## Day jobs of your villagers: job name -> how many do it (the rest are free).
## Saved. Kept in step with the population by fit_villager_jobs().
const VILLAGER_JOBS: Array[StringName] = [&"farm", &"wood"]
var villager_jobs: Dictionary = {&"farm": 0, &"wood": 0}
## The population villager_jobs were last fitted to (newcomers get a job).
var villager_jobs_population: int = 0

func get_villager_job_count(job: StringName) -> int:
	return int(villager_jobs.get(job, 0))

## Villagers with no job (they wander and chat).
func get_free_villagers() -> int:
	return maxi(0, get_population() - get_villager_job_count(&"farm") - get_villager_job_count(&"wood"))

## Sets how many villagers do `job` (clamped to the villagers not on the other job).
## Returns true if the number changed.
func set_villager_job_count(job: StringName, count: int) -> bool:
	if not job in VILLAGER_JOBS:
		return false
	var others := 0
	for j in VILLAGER_JOBS:
		if j != job:
			others += get_villager_job_count(j)
	var n := clampi(count, 0, maxi(0, get_population() - others))
	if n == get_villager_job_count(job):
		return false
	villager_jobs[job] = n
	_emit_villager_jobs()
	return true

func change_villager_job(job: StringName, delta: int) -> bool:
	return set_villager_job_count(job, get_villager_job_count(job) + delta)

## Matches the jobs to the population: newcomers join the job with fewer people
## (farm first), and jobs shrink (wood first) when there are fewer villagers.
func fit_villager_jobs() -> void:
	var pop := get_population()
	var changed := false
	if pop > villager_jobs_population:
		var added := pop - villager_jobs_population
		var stay_free := floori(added * GameConfig.VILLAGER_NEWCOMER_FREE_SHARE)
		for i in added - stay_free:
			if get_free_villagers() <= 0:
				break
			var job: StringName = &"farm" if get_villager_job_count(&"farm") <= get_villager_job_count(&"wood") else &"wood"
			villager_jobs[job] = get_villager_job_count(job) + 1
			changed = true
	while get_villager_job_count(&"farm") + get_villager_job_count(&"wood") > pop:
		var job: StringName = &"wood" if get_villager_job_count(&"wood") > 0 else &"farm"
		villager_jobs[job] = get_villager_job_count(job) - 1
		changed = true
	villager_jobs_population = pop
	if changed:
		_emit_villager_jobs()

## Every villager on a job, split as evenly as fit_villager_jobs() would.
func reset_villager_jobs() -> void:
	villager_jobs = {&"farm": 0, &"wood": 0}
	villager_jobs_population = 0
	fit_villager_jobs()

func _emit_villager_jobs() -> void:
	Events.villager_jobs_changed.emit(get_villager_job_count(&"farm"), get_villager_job_count(&"wood"))

## How fast villagers farm / chop (grows with the village level).
func get_villager_work_speed() -> float:
	return 1.0 + GameConfig.VILLAGER_WORK_SPEED_PER_LEVEL * maxi(0, village_level - 1)


# --- v0.9 [CORE] session mode (lead groundwork) ------------------------------------
## Who plays this session: &"solo", &"coop" (player 2 = a second red mushroom) or
## &"versus" (player 2 = the blue neighbor). NOT saved: chosen when a game starts
## (new-run panel) or by a player joining; reset() keeps it.
const SESSION_MODES: Array[StringName] = [&"solo", &"coop", &"versus"]
var session_mode: StringName = &"solo"


func set_session_mode(mode: StringName) -> void:
	if not mode in SESSION_MODES:
		push_warning("Unknown session mode %s" % mode)
		return
	if mode == session_mode:
		return
	session_mode = mode
	Events.session_mode_changed.emit(mode)


func is_two_player() -> bool:
	return session_mode != &"solo"


# --- v0.9 [ID] derived stats: add below ---

# --- v0.9 [RUN] run goal, legacy, grudge (vars and derived stats): add below ---
## THE RUN in progress, saved as the save's "run" section (SaveManager, format v9). A run
## lasts run_nights nights; the last one is the Final Night (a blood moon). Main/Run
## (scenes/run/run_director.gd) plays the rules: strikes, victory, endless.
## reset() starts a fresh run from the setup the new-run panel gave prepare_run().
## Grudge 0 + no legacy unlocks = every number below is neutral (the plain game).
## Hooks in older getters (marked "v0.9 [RUN]"): reset(), is_blood_moon_night(),
## _enemy_hp/damage_multiplier(), _ko_reward(), get_boss_max_hp/move_damage(),
## get_neighbor_gun_from_night(), get_flower_price(), get_wave_count/size(),
## get_red_house_max_hp(), get_village_upgrade_cost().
const RUN_MODS_ID := &"legacy"
var run_grudge: int = 0
var run_nights: int = GameConfig.RUN_NIGHTS
var run_strikes: int = 0
## The nights his house fell on (one strike per night).
var run_strike_nights: Array[int] = []
var run_won: bool = false
## &"final_night" or &"strikes" once won.
var run_won_by: StringName = &""
## KEEP PLAYING after the win: the nights go on, nothing more to win.
var run_endless: bool = false
## Legacy unlock ids active in this run (a snapshot taken when the run began).
var run_legacy: Array[StringName] = []
## MEGA BLUEs beaten this run (legacy points).
var run_bosses: int = 0
## Legacy points already paid for this run (a win pays at once; endless pays the rest later).
var run_legacy_paid: int = 0
## True from reset() until Main/Run handed out the start-of-run things (not saved).
var run_fresh: bool = false
## The NEXT new run's setup (new-run panel -> prepare_run()); reset() uses it once and clears it.
var next_run_grudge: int = 0
var next_run_legacy: Array[StringName] = []


## The new-run panel: grudge level + active legacy unlocks for the next reset().
func prepare_run(grudge: int, legacy: Array) -> void:
	next_run_grudge = clampi(grudge, 0, GameConfig.GRUDGE_MAX)
	next_run_legacy = []
	for id in legacy:
		if not get_legacy_unlock(StringName(id)).is_empty() and not next_run_legacy.has(StringName(id)):
			next_run_legacy.append(StringName(id))


## reset() -> a fresh run (before the villager jobs are fitted, so a free home gets workers).
func _reset_run() -> void:
	run_grudge = next_run_grudge
	run_legacy = next_run_legacy.duplicate()
	next_run_grudge = 0
	next_run_legacy = []
	run_nights = GameConfig.RUN_NIGHTS
	run_strikes = 0
	run_strike_nights = []
	run_won = false
	run_won_by = &""
	run_endless = false
	run_bosses = 0
	run_legacy_paid = 0
	run_fresh = true
	_apply_legacy_start()
	Events.run_changed.emit()


## "start" unlocks: what a new run begins with.
func _apply_legacy_start() -> void:
	coins += int(legacy_value(&"nest_egg", 0))
	wood += int(legacy_value(&"woodpile", 0))
	if has_legacy(&"sidearm"):
		var gun := StringName(legacy_value(&"sidearm", &""))
		if WeaponCatalog.get_by_id(gun) and not owned_weapons.has(gun):
			owned_weapons.append(gun)
			equipped_weapon = gun
	if has_legacy(&"head_start"):
		village_level = get_run_start_village_level()
	if has_legacy(&"free_home"):
		var home := StringName(legacy_value(&"free_home", &""))
		if BuildingCatalog.get_by_id(home):
			village[GameConfig.LEGACY_FREE_HOME_SITE] = home


## Main/Run calls this when a world starts (Arcade.reset() clears state mods): the
## "stat" unlocks as Arcade state mods, and the start-of-run perk pick for a fresh run.
func apply_run_start() -> void:
	Arcade.set_state_mods(RUN_MODS_ID, get_run_mods())
	if run_fresh:
		run_fresh = false
		Arcade.pending_perks += get_run_start_perk_picks()


## Arcade stat mods {stat: [add, mult]} from this run's "stat" unlocks ({} = none).
func get_run_mods() -> Dictionary:
	var mods := {}
	if has_legacy(&"thick_cap"):
		mods[&"max_hp"] = [float(legacy_value(&"thick_cap", 0)), 1.0]
	if has_legacy(&"quick_feet"):
		mods[&"move_speed"] = [0.0, float(legacy_value(&"quick_feet", 1.0))]
	if has_legacy(&"fertile_soil"):
		mods[&"growth"] = [0.0, float(legacy_value(&"fertile_soil", 1.0))]
	if has_legacy(&"scavenger"):
		mods[&"crate_coins"] = [0.0, float(legacy_value(&"scavenger", 1.0))]
	return mods


func get_run_start_perk_picks() -> int:
	return int(legacy_value(&"lucky_start", 0))


## Town Hall level a new run starts at (Head Start: 2).
func get_run_start_village_level() -> int:
	return clampi(int(legacy_value(&"head_start", 1)), 1, GameConfig.VILLAGE_MAX_LEVEL)


static func get_legacy_unlock(id: StringName) -> Dictionary:
	for unlock in GameConfig.LEGACY_UNLOCKS:
		if unlock.id == id:
			return unlock
	return {}


func has_legacy(id: StringName) -> bool:
	return run_legacy.has(id)


## The unlock's `value` when it is active in this run, else `default`.
func legacy_value(id: StringName, default: Variant) -> Variant:
	return get_legacy_unlock(id).get("value", default) if has_legacy(id) else default


## Grudge level of modifier `id` (1-based index in GRUDGE_LEVELS, 0 = unknown).
static func get_grudge_level_of(id: StringName) -> int:
	for i in GameConfig.GRUDGE_LEVELS.size():
		if GameConfig.GRUDGE_LEVELS[i].id == id:
			return i + 1
	return 0


## Is grudge modifier `id` on in this run? (cumulative: level N has 1..N)
func grudge_has(id: StringName) -> bool:
	var level := get_grudge_level_of(id)
	return level > 0 and run_grudge >= level


func get_grudge_enemy_hp_mult() -> float:
	return GameConfig.GRUDGE_ENEMY_HP_MULT if grudge_has(&"thick_skulls") else 1.0


func get_grudge_enemy_damage_mult() -> float:
	return GameConfig.GRUDGE_ENEMY_DAMAGE_MULT if grudge_has(&"hard_hitters") else 1.0


func get_grudge_ko_mult() -> float:
	return GameConfig.GRUDGE_KO_COINS_MULT if grudge_has(&"stingy") else 1.0


## MEGA BLUE: the enemy multipliers + his own (MEGA MEGA BLUE).
func get_grudge_boss_hp_mult() -> float:
	return get_grudge_enemy_hp_mult() * (GameConfig.GRUDGE_BOSS_HP_MULT if grudge_has(&"mega_mega") else 1.0)


func get_grudge_boss_damage_mult() -> float:
	return get_grudge_enemy_damage_mult() * (GameConfig.GRUDGE_BOSS_DAMAGE_MULT if grudge_has(&"mega_mega") else 1.0)


## A blood moon every this many nights (Blood Feud: 3).
func get_blood_moon_every() -> int:
	return GameConfig.GRUDGE_BLOOD_MOON_EVERY if grudge_has(&"blood_feud") else GameConfig.BLOOD_MOON_EVERY


## Waves on top of the normal count on `night` (Reinforcements + the Final Night).
func get_run_extra_waves(night: int) -> int:
	return (GameConfig.GRUDGE_EXTRA_WAVES if grudge_has(&"extra_wave") else 0) \
		+ (GameConfig.RUN_FINAL_EXTRA_WAVES if is_final_night(night) else 0)


func get_run_wave_size_mult() -> float:
	return GameConfig.GRUDGE_WAVE_SIZE_MULT if grudge_has(&"mobs") else 1.0


func get_grudge_flower_price_cut() -> int:
	return GameConfig.GRUDGE_FLOWER_PRICE_CUT if grudge_has(&"cheap_flowers") else 0


## The night the neighbor's gun comes out, after Armed and Dangerous.
func get_grudge_neighbor_gun_night(base: int) -> int:
	return mini(base, GameConfig.GRUDGE_NEIGHBOR_GUN_NIGHT) if grudge_has(&"armed") else base


## Town Hall max HP after Sturdy Town Hall (legacy) and Thin Walls (grudge).
func get_run_town_hall_hp(base: int) -> int:
	var hp := base + int(legacy_value(&"sturdy_hall", 0))
	if grudge_has(&"thin_walls"):
		hp = roundi(hp * GameConfig.GRUDGE_TOWN_HALL_HP_MULT)
	return maxi(1, hp)


## The next Town Hall level's cost after Town Charter (the run's first upgrade costs less).
func get_run_village_cost(cost: Vector2i) -> Vector2i:
	if has_legacy(&"town_charter") and village_level == get_run_start_village_level():
		var f := float(legacy_value(&"town_charter", 1.0))
		return Vector2i(roundi(cost.x * f), roundi(cost.y * f))
	return cost


## The Final Night: the last night of a run that isn't won yet (a blood-moon finale).
func is_final_night(night: int) -> bool:
	return not run_won and night == run_nights


## True while the Final Night is on.
func is_final_night_now() -> bool:
	return TimeManager.is_night() and is_final_night(day_number)


## His house fell on `night`: a strike (one per night, none once the run is won).
## Returns true when it counted.
func add_run_strike(night: int) -> bool:
	if run_won or run_strike_nights.has(night):
		return false
	run_strike_nights.append(night)
	run_strikes = run_strike_nights.size()
	Events.run_strike.emit(run_strikes, night)
	Events.run_changed.emit()
	return true


func has_enough_strikes() -> bool:
	return run_strikes >= GameConfig.RUN_STRIKES_TO_WIN


## The feud is won (Main/Run decides when; MetaOverlay shows it).
func set_run_won(how: StringName) -> void:
	if run_won:
		return
	run_won = true
	run_won_by = how
	Events.run_changed.emit()


## KEEP PLAYING after the win.
func start_endless() -> void:
	run_endless = true
	Events.run_changed.emit()
	Events.run_endless_started.emit()


func run_to_save_dict() -> Dictionary:
	return {
		"grudge": run_grudge,
		"nights": run_nights,
		"strikes": run_strikes,
		"strike_nights": run_strike_nights.duplicate(),
		"won": run_won,
		"won_by": String(run_won_by),
		"endless": run_endless,
		"legacy": run_legacy.map(func(id: StringName) -> String: return String(id)),
		"bosses": run_bosses,
		"legacy_paid": run_legacy_paid,
	}


func run_from_save_dict(data: Dictionary) -> void:
	run_grudge = clampi(int(data.get("grudge", 0)), 0, GameConfig.GRUDGE_MAX)
	run_nights = maxi(1, int(data.get("nights", GameConfig.RUN_NIGHTS)))
	run_strike_nights = []
	for n in data.get("strike_nights", []):
		if not run_strike_nights.has(int(n)):
			run_strike_nights.append(int(n))
	run_strikes = run_strike_nights.size()
	run_won = bool(data.get("won", false))
	run_won_by = StringName(str(data.get("won_by", ""))) if run_won else &""
	# A run saved at its victory dawn (before KEEP PLAYING) goes on as endless.
	run_endless = run_won
	run_legacy = []
	for id in data.get("legacy", []):
		if not get_legacy_unlock(StringName(id)).is_empty():
			run_legacy.append(StringName(id))
	run_bosses = maxi(0, int(data.get("bosses", 0)))
	run_legacy_paid = maxi(0, int(data.get("legacy_paid", 0)))
	run_fresh = false
	Events.run_changed.emit()

# --- v0.9 [VS] local co-op / versus (vars and derived stats): add below ---

## The co-op buddy's max HP: the player's (upgrades, perks, buffs) x BUDDY_HP_MULT.
func get_buddy_max_hp() -> int:
	return maxi(1, roundi(get_player_max_hp() * GameConfig.BUDDY_HP_MULT))

## Versus: player 2's melee tell as the neighbor (shorter than his AI's; difficulty applies).
func get_vs_windup_sec() -> float:
	return get_neighbor_windup_sec() * GameConfig.VS_WINDUP_MULT

## Versus: the neighbor's walk speed under player 2 (his AI's speed x VS_NEIGHBOR_SPEED_MULT).
func get_vs_neighbor_speed() -> float:
	return GameConfig.NEIGHBOR_SPEED * GameConfig.VS_NEIGHBOR_SPEED_MULT

# --- v0.9 [ONB] (vars and derived stats): add below ---

# --- v0.9 [PAD] (vars and derived stats): add below ---

# --- v0.9 [SHIP] (vars and derived stats): add below ---

# --- v0.10 [CORE] per-feature saved extras (lead groundwork) ---------------------------
## Saved with the game ("extras" in game_state, save format v10): one Dictionary per key
## (use your stream's name: &"farm", &"day", &"town"...). It goes through JSON: String
## keys, numbers, strings, bools, arrays and dictionaries only, and numbers come back as
## floats (cast when you read). Cleared by reset() (a new game).
var extras: Dictionary = {}


## The (mutable) dictionary for `key`, made on first use.
func get_extra(key: StringName) -> Dictionary:
	var k := String(key)
	if not (extras.get(k) is Dictionary):
		extras[k] = {}
	return extras[k]


# --- v0.10 [FARM] (vars and derived stats): add below ---
## Saved in get_extra(&"farm"): "can_used" (pours used since the last refill; missing = a
## full can), "seed" (the flower kind planted next; missing = daisy), "told_low" (the
## first "can is almost empty" hint was shown).
## Tests: -1 = automatic (the can only runs dry in the real game: never while
## Arcade.paused, i.e. in scripted runs, and never while the guided tutorial runs),
## 0 = never runs dry, 1 = always limited.
var can_limit_override: int = -1
## Tests: -1 = automatic (sprinklers don't run by themselves while Arcade.paused, i.e. in
## scripted runs), 0 = never, 1 = always. Sprinkler.pulse() can always be called by hand.
var sprinkler_enabled_override: int = -1


# Flower kinds (data/flowers/flower_catalog.gd) ...

## Why `kind` can't be planted yet ("" = unlocked).
func get_flower_lock_problem(kind: StringName) -> String:
	if not FlowerCatalog.has_kind(kind):
		return "Unknown flower"
	var need := FlowerCatalog.get_unlock_level(kind)
	if need > get_upgrade_level(GameConfig.SEED_CATALOG_UPGRADE):
		return tr("Needs Seed Catalog Lv %d") % need
	return ""


## The kinds you can plant now, in FlowerCatalog.ORDER (the daisy is always there).
func get_unlocked_flowers() -> Array[StringName]:
	var list: Array[StringName] = []
	for kind in FlowerCatalog.ORDER:
		if get_flower_lock_problem(kind) == "":
			list.append(kind)
	return list


## The seed the player plants next (the daisy when the saved one is unknown or locked).
func get_selected_seed() -> StringName:
	var kind := FlowerCatalog.clean_id(get_extra(&"farm").get("seed", FlowerCatalog.DEFAULT))
	return kind if get_flower_lock_problem(kind) == "" else FlowerCatalog.DEFAULT


## Picks the seed to plant next. False if that kind is locked or unknown.
func select_seed(kind: StringName) -> bool:
	if get_flower_lock_problem(kind) != "":
		return false
	if kind == get_selected_seed():
		return true
	get_extra(&"farm")["seed"] = String(kind)
	Events.seed_selected.emit(kind)
	return true


## The next (step 1) or previous (-1) unlocked seed; returns the one now selected.
func cycle_seed(step: int = 1) -> StringName:
	var list := get_unlocked_flowers()
	var at := list.find(get_selected_seed())
	select_seed(list[posmod(maxi(at, 0) + step, list.size())])
	return get_selected_seed()


## Coins for one seed of `kind` ("" = the selected seed).
func get_seed_cost(kind: StringName = &"") -> int:
	return FlowerCatalog.get_seed_cost(get_selected_seed() if kind == &"" else kind)


## Seconds per growth stage of `kind` (Fertilizer and perks speed the clock up
## instead: get_growth_multiplier()).
func get_flower_stage_sec(kind: StringName) -> float:
	return FlowerCatalog.get_stage_sec(kind) * get_farm_pace(kind)


## Growth seconds one watering of `kind` lasts.
func get_flower_water_sec(kind: StringName) -> float:
	return FlowerCatalog.get_water_sec(kind) * get_farm_pace(kind)


## v0.13.1: the flower table's seconds are for the old 70 s day; the real game stretches
## them (GameConfig.FARM_PACE, night-only kinds FARM_PACE_NIGHT). Scripted runs keep x1.0
## (their tests are written in the table's seconds) unless farm_pace_override >= 0.
var farm_pace_override: float = -1.0


func get_farm_pace(kind: StringName) -> float:
	if farm_pace_override >= 0.0:
		return farm_pace_override
	if Arcade.paused:
		return 1.0
	return GameConfig.FARM_PACE_NIGHT if FlowerCatalog.is_night_only(kind) else GameConfig.FARM_PACE


## Flowers from harvesting ONE of your spots of `kind`: the kind's yield plus what
## Bigger Harvest adds (roll_harvest_amount() is the daisy's roll).
func roll_flower_harvest(kind: StringName) -> int:
	return maxi(1, roll_harvest_amount() + FlowerCatalog.get_yield(kind) - GameConfig.FLOWERS_PER_SPOT)


## What a Thornrose does to whoever tramples or steals it.
func get_flower_thorn_damage() -> int:
	return GameConfig.FLOWER_THORN_DAMAGE + GameConfig.FLOWER_THORN_DAMAGE_PER_DAY * maxi(0, day_number - 1)


# Watering can ...

## Pours the can holds: the base + CAN_POURS_PER_LEVEL per Big Watering Can level (perks: can_capacity).
func get_can_capacity() -> int:
	var base := GameConfig.CAN_BASE_POURS + GameConfig.CAN_POURS_PER_LEVEL * get_upgrade_level(&"farm_watering_can")
	return maxi(1, roundi(Arcade.modify(float(base), &"can_capacity")))


## Pours left in the can.
func get_can_water() -> int:
	return clampi(get_can_capacity() - int(get_extra(&"farm").get("can_used", 0)), 0, get_can_capacity())


## False while pouring is free: scripted runs (Arcade.paused) and the guided tutorial,
## so the first day works as before. See can_limit_override.
func is_can_limited() -> bool:
	if can_limit_override == 0 or can_limit_override == 1:
		return can_limit_override == 1
	if Arcade.paused:
		return false
	var tutorial := get_tree().get_first_node_in_group("tutorial") if is_inside_tree() else null
	return not (tutorial != null and tutorial.has_method("is_active") and tutorial.is_active())


## True if the player can pour now (water left, or the can is not limited).
func has_can_water() -> bool:
	return not is_can_limited() or get_can_water() > 0


## At or below GameConfig.CAN_LOW_FRACTION of the can (and it can run dry at all).
func is_can_low() -> bool:
	return is_can_limited() and get_can_water() <= floori(get_can_capacity() * GameConfig.CAN_LOW_FRACTION)


## One pour by the player (or the co-op buddy). False = the can is empty, nothing poured.
func use_can_water() -> bool:
	if not is_can_limited():
		return true
	if get_can_water() <= 0:
		return false
	var farm := get_extra(&"farm")
	farm["can_used"] = int(farm.get("can_used", 0)) + 1
	Events.can_water_changed.emit(get_can_water(), get_can_capacity())
	return true


## Fills the can (max_pours < 0: to the brim; else at most that many pours, one pull at
## the well). Returns the pours added. Any `water_source` may call it.
func refill_watering_can(max_pours: int = -1) -> int:
	var farm := get_extra(&"farm")
	var used := clampi(int(farm.get("can_used", 0)), 0, get_can_capacity())
	var added := used if max_pours < 0 else mini(used, max_pours)
	farm["can_used"] = used - added
	if added > 0:
		Events.can_water_changed.emit(get_can_water(), get_can_capacity())
	return added


# Sprinkler (the building; data/buildings/sprinkler.tres) ...

func _sprinkler_level_index(site_id: String) -> int:
	return clampi(get_building_level(site_id), 1, GameConfig.SPRINKLER_INTERVAL_SEC.size()) - 1


## Seconds between two pulses of the sprinkler on `site_id` (perks: sprinkler_speed).
func get_sprinkler_interval(site_id: String) -> float:
	return GameConfig.SPRINKLER_INTERVAL_SEC[_sprinkler_level_index(site_id)] \
		/ maxf(0.1, Arcade.modify(1.0, &"sprinkler_speed"))


## Thirsty spots it waters per pulse.
func get_sprinkler_spots(site_id: String) -> int:
	return GameConfig.SPRINKLER_SPOTS[_sprinkler_level_index(site_id)]


## How many of the nearest unlocked fields it reaches.
func get_sprinkler_fields(site_id: String) -> int:
	return GameConfig.SPRINKLER_FIELDS[_sprinkler_level_index(site_id)]

# --- v0.10 [DAY] (vars and derived stats): add below ---

## Fishing: seconds until the bite for a 0..1 roll (perk stat "fish_bite_time", the rod upgrade).
func get_fish_bite_wait(roll: float = 0.5) -> float:
	var base := lerpf(GameConfig.FISH_BITE_WAIT_SEC.x, GameConfig.FISH_BITE_WAIT_SEC.y, clampf(roll, 0.0, 1.0))
	base *= maxf(0.2, 1.0 - get_upgrade_value(&"day_fishing_rod"))
	return maxf(GameConfig.FISH_BITE_WAIT_MIN_SEC, Arcade.modify(base, &"fish_bite_time"))


## Coins for a catch (a GameConfig.FISH_KINDS key) on `day`; big = struck in the gold zone.
func get_fish_coins(kind: StringName, big: bool = false, day: int = -1) -> int:
	var info: Dictionary = GameConfig.FISH_KINDS.get(kind, {})
	if info.is_empty():
		return 0
	var d := day_number if day < 0 else day
	var coins := float(info.get("coins", 0)) * (1.0 + GameConfig.FISH_COINS_PER_DAY * maxi(0, d - 1))
	coins *= 1.0 + get_upgrade_value(&"day_fishing_rod")
	if big:
		coins *= GameConfig.FISH_BIG_COINS_MULT
	return maxi(1, roundi(coins))


## Width of the catch zone on the timing bar for `kind`, as a part of the bar (perk stat "fish_zone").
func get_fish_zone(kind: StringName) -> float:
	var info: Dictionary = GameConfig.FISH_KINDS.get(kind, {})
	return clampf(Arcade.modify(float(info.get("zone", 0.3)), &"fish_zone"), 0.05, GameConfig.FISH_ZONE_MAX)


## Marker speed on the timing bar for `kind` (bar lengths per second).
func get_fish_meter_speed(kind: StringName) -> float:
	var info: Dictionary = GameConfig.FISH_KINDS.get(kind, {})
	return GameConfig.FISH_METER_SPEED * float(info.get("speed", 1.0))


## What one forage pick (a GameConfig.FORAGE_KINDS key) gives on `day`: {"coins", "wood", "heal"}
## (perk stat "forage_reward", the basket upgrade). Anything the kind gives is at least 1.
func get_forage_reward(kind: StringName, day: int = -1) -> Dictionary:
	var info: Dictionary = GameConfig.FORAGE_KINDS.get(kind, {})
	var d := day_number if day < 0 else day
	var gain := maxf(0.0, Arcade.modify(1.0 + get_upgrade_value(&"day_basket"), &"forage_reward"))
	var coins := float(info.get("coins", 0)) * (1.0 + GameConfig.FORAGE_COINS_PER_DAY * maxi(0, d - 1))
	var out := {}
	for pair in [["coins", coins], ["wood", float(info.get("wood", 0))], ["heal", float(info.get("heal", 0))]]:
		var value: float = pair[1]
		out[pair[0]] = maxi(1, roundi(value * gain)) if value > 0.0 else 0
	return out

# --- v0.10 [HOME] (vars and derived stats): add below ---
## Everything of the home lives in get_extra(&"home"): "owned" (bought furniture ids) and
## "chest" (flowers in the storage chest).

## True for the starter pieces and everything bought this run.
func owns_furniture(id: StringName) -> bool:
	var piece := FurnitureCatalog.get_piece(id)
	if piece.is_empty():
		return false
	return bool(piece.get("starter", false)) or (get_extra(&"home").get("owned", []) as Array).has(String(id))

## Why you can't buy this piece right now ("" = you can).
func get_furniture_problem(id: StringName) -> String:
	var piece := FurnitureCatalog.get_piece(id)
	if piece.is_empty():
		return "Unknown furniture"
	if owns_furniture(id):
		return "You already have one"
	var cost: Vector2i = piece.cost
	if coins < cost.x:
		return "Not enough coins"
	if wood < cost.y:
		return "Not enough wood"
	return ""

## Buys a piece from the catalog (coins + wood). It appears on its spot (HomeRoom).
func buy_furniture(id: StringName) -> bool:
	if get_furniture_problem(id) != "":
		return false
	var cost: Vector2i = FurnitureCatalog.get_piece(id).cost
	coins -= cost.x
	wood -= cost.y
	Events.coins_changed.emit(coins)
	if cost.y > 0:
		Events.wood_changed.emit(wood)
	var home := get_extra(&"home")
	var owned: Array = home.get("owned", [])
	owned.append(String(id))
	home["owned"] = owned
	Medals.bump("furniture_bought")
	Events.furniture_bought.emit(id)
	Events.stats_changed.emit()  # comfort: max health and the chest grow
	Events.home_changed.emit()
	return true

## What selling the piece back pays: Vector2i(coins, wood).
func get_furniture_sell_price(id: StringName) -> Vector2i:
	var cost: Vector2i = FurnitureCatalog.get_piece(id).get("cost", Vector2i.ZERO)
	return Vector2i(floori(cost.x * GameConfig.HOME_SELL_REFUND), floori(cost.y * GameConfig.HOME_SELL_REFUND))

## Sells a bought piece back (the starters stay). Its comfort goes with it.
func sell_furniture(id: StringName) -> bool:
	var home := get_extra(&"home")
	var owned: Array = home.get("owned", [])
	if not owned.has(String(id)) or FurnitureCatalog.get_piece(id).is_empty():
		return false
	owned.erase(String(id))
	home["owned"] = owned
	var refund := get_furniture_sell_price(id)
	coins += refund.x
	wood += refund.y
	Events.coins_changed.emit(coins)
	if refund.y > 0:
		Events.wood_changed.emit(wood)
	Events.stats_changed.emit()
	Events.home_changed.emit()
	return true

## Comfort: the sum over every piece you own.
func get_home_comfort() -> int:
	var total := 0
	for piece in FurnitureCatalog.PIECES:
		if owns_furniture(piece.id):
			total += int(piece.get("comfort", 0))
	return total

## The ONE bonus of comfort: extra max health (inside get_player_max_hp()).
func get_comfort_max_hp() -> int:
	return get_home_comfort() * GameConfig.HOME_COMFORT_HP_PER_POINT

## How many flowers the storage chest holds (grows with comfort; perks: chest_capacity).
func get_chest_capacity() -> int:
	return maxi(0, roundi(Arcade.modify(GameConfig.HOME_CHEST_BASE_CAPACITY
		+ get_home_comfort() * GameConfig.HOME_CHEST_CAPACITY_PER_COMFORT, &"chest_capacity")))

func get_chest_flowers() -> int:
	return maxi(0, int(get_extra(&"home").get("chest", 0)))

## Moves up to `amount` flowers from your bag into the chest. Returns how many went in.
func store_flowers(amount: int) -> int:
	var moved := mini(mini(amount, flowers), get_chest_capacity() - get_chest_flowers())
	if moved <= 0:
		return 0
	get_extra(&"home")["chest"] = get_chest_flowers() + moved
	flowers -= moved
	Events.flowers_changed.emit(flowers)
	Medals.bump("chest_flowers_stored", moved)
	Events.home_changed.emit()
	return moved

## Takes up to `amount` flowers out of the chest into your bag. Returns how many came out.
func take_flowers(amount: int) -> int:
	var moved := mini(amount, get_chest_flowers())
	if moved <= 0:
		return 0
	get_extra(&"home")["chest"] = get_chest_flowers() - moved
	flowers += moved
	Events.flowers_changed.emit(flowers)
	Events.home_changed.emit()
	return moved

# --- v0.10 [RAID] (vars and derived stats): add below ---

## Field thieves sneaking to your fields on `night` (-1 = tonight): none before
## RAID_THIEVES_FROM_NIGHT, then BASE, +1 every EVERY_NIGHTS nights, + the difficulty's
## offset; Angry Mobs (grudge) scales it like the raid waves.
func get_field_thief_count(night: int = -1) -> int:
	var n := day_number if night < 0 else night
	if n < GameConfig.RAID_THIEVES_FROM_NIGHT:
		return 0
	var count := GameConfig.RAID_THIEVES_BASE \
		+ (n - GameConfig.RAID_THIEVES_FROM_NIGHT) / GameConfig.RAID_THIEVES_EVERY_NIGHTS \
		+ GameConfig.RAID_THIEVES_BY_DIFFICULTY[_difficulty_index()]
	return clampi(roundi(count * get_run_wave_size_mult()), 0, GameConfig.RAID_THIEVES_MAX)

## A thief is a weaker minion (blood moon, difficulty and grudge come with the minion's HP).
func get_field_thief_max_hp() -> int:
	return maxi(1, roundi(get_minion_max_hp() * GameConfig.RAID_THIEF_HP_MULT))

## Raiders of a wave of `wave_size` that go for your fields first on `night`.
func get_field_raider_count(night: int, wave_size: int) -> int:
	if night < GameConfig.RAID_FIELD_RAIDERS_FROM_NIGHT or wave_size < 2:
		return 0
	return mini(GameConfig.RAID_FIELD_RAIDERS_MAX_PER_WAVE, ceili(wave_size * GameConfig.RAID_FIELD_RAIDER_SHARE))

## Max HP of one of his buildings (kind &"hut" / &"sentry") at blue village
## `level` (-1 = now). Difficulty and grudge apply; a blood moon does not (a building
## must not change its HP at dusk).
func get_blue_building_max_hp(kind: StringName, level: int = -1) -> int:
	var l := get_blue_village_level() if level < 0 else level
	var base := int(GameConfig.RAID_BLUE_BUILDING_HP.get(kind, 100)) \
		+ int(GameConfig.RAID_BLUE_BUILDING_HP_PER_LEVEL.get(kind, 30)) * maxi(0, l - 1)
	return maxi(1, roundi(base * get_difficulty_hp_mult() * get_grudge_enemy_hp_mult()))

## Loot for wrecking one of his buildings (coins like KO coins: blood moon, difficulty, grudge).
func get_blue_wreck_coins(kind: StringName) -> int:
	return _ko_reward(int(GameConfig.RAID_WRECK_COINS.get(kind, 15)) \
		+ GameConfig.RAID_WRECK_COINS_PER_LEVEL * maxi(0, get_blue_village_level() - 1))

func get_blue_wreck_wood(kind: StringName) -> int:
	return int(GameConfig.RAID_WRECK_WOOD.get(kind, 4))

func get_blue_wreck_score(kind: StringName) -> int:
	return int(GameConfig.RAID_WRECK_SCORE.get(kind, 500))

## One bullet of his Spore Sentry tonight.
func get_blue_sentry_damage() -> int:
	return maxi(1, roundi((GameConfig.RAID_SENTRY_DAMAGE \
		+ GameConfig.RAID_SENTRY_DAMAGE_PER_NIGHT * (day_number - 1)) * _enemy_damage_multiplier()))

## His wrecked buildings, saved in the "raid" extras: building id (the node name under
## BlueCamp) -> {"until": the day at whose dawn it stands again, "night": the night it
## fell, "kind": "hut" / "sentry"}. Old entries just stop counting.
func get_blue_wrecks() -> Dictionary:
	var raid := get_extra(&"raid")
	if not (raid.get("down") is Dictionary):
		raid["down"] = {}
	return raid["down"]

## Health his buildings lost tonight (building id -> HP left); BlueCamp clears it at dawn.
func get_blue_building_damage() -> Dictionary:
	var raid := get_extra(&"raid")
	if not (raid.get("hp") is Dictionary):
		raid["hp"] = {}
	return raid["hp"]

## True while `building_id` lies in ruins. before_tonight: only if it fell on an earlier
## night (those weaken tonight's raid).
func is_blue_building_down(building_id: String, before_tonight: bool = false) -> bool:
	var entry = get_blue_wrecks().get(building_id)
	if not (entry is Dictionary) or int(entry.get("until", 0)) <= day_number:
		return false
	return not before_tonight or int(entry.get("night", 0)) < day_number

## Marks `building_id` as wrecked tonight: it stands again RAID_REBUILD_DAWNS dawns later.
func wreck_blue_building(building_id: String, kind: StringName) -> void:
	get_blue_wrecks()[building_id] = {
		"until": day_number + int(GameConfig.RAID_REBUILD_DAWNS.get(kind, 2)),
		"night": day_number,
		"kind": String(kind),
	}
	get_blue_building_damage().erase(building_id)

## Raiders taken out of the raid waves on `night` (-1 = tonight): RAID_WRECK_WAVE_CUT for
## every hut that fell on an earlier night and is still down, at most RAID_WRECK_WAVE_CUT_MAX.
func get_raid_wave_cut(night: int = -1) -> int:
	var n := day_number if night < 0 else night
	var huts := 0
	var wrecks := get_blue_wrecks()
	for id in wrecks:
		var entry = wrecks[id]
		if entry is Dictionary and str(entry.get("kind", "")) == "hut" \
				and int(entry.get("night", 0)) < n and int(entry.get("until", 0)) > n:
			huts += 1
	return mini(GameConfig.RAID_WRECK_WAVE_CUT_MAX, huts * GameConfig.RAID_WRECK_WAVE_CUT)

# --- v0.10 [RIVAL] (vars and derived stats): add below ---
## The neighbor's own economy, his night schemes and the growing boss (numbers:
## GameConfig "[RIVAL]"; saved state: get_extra(&"rival") = {coins, levels {id: level},
## last (the last upgrade bought), bought [{day, id, level}], income {source: coins} of
## this night, income_night, last_income (yesterday's)}).

## Tests / shots: which boss hulks out (&"" = by blood moon in the real game, else MEGA BLUE).
var rival_boss_kind_override: StringName = &""
## Tests / shots: how many extra boss moves (-1 = by blood moon in the real game, else none).
var rival_boss_moves_override: int = -1


## His own plans (Main/Rival's auto mode, the boss calendar) run in the real game only:
## off while Arcade.paused (tests) and in every scripted (-s) run, so tests, shots and the
## trailer play as before unless they set an override.
func is_rival_live() -> bool:
	return not Arcade.paused and not _is_scripted_run()


## Levels he has bought of one of GameConfig.RIVAL_UPGRADES.
func get_rival_level(id: StringName) -> int:
	var levels = get_extra(&"rival").get("levels")
	return maxi(0, int(levels.get(String(id), 0))) if levels is Dictionary else 0


## Highest level he can reach of `id` on this difficulty (tricks he can't use don't count).
func get_rival_upgrade_max(id: StringName) -> int:
	var def: Dictionary = GameConfig.RIVAL_UPGRADES.get(id, {})
	var top := int(def.get("max", 0))
	if id == &"trick":
		top = mini(top, get_rival_tricks_available().size())
	return top


## Coins for his next level of `id` (-1 = maxed or unknown).
func get_rival_upgrade_cost(id: StringName) -> int:
	var level := get_rival_level(id)
	if level >= get_rival_upgrade_max(id):
		return -1
	var def: Dictionary = GameConfig.RIVAL_UPGRADES[id]
	return int(def.cost) + int(def.cost_step) * level


func get_rival_coins() -> int:
	return maxi(0, int(get_extra(&"rival").get("coins", 0)))


## Total levels he has bought.
func get_rival_upgrade_count() -> int:
	var n := 0
	for id in GameConfig.RIVAL_UPGRADES:
		n += get_rival_level(id)
	return n


## Most he can earn on `night` (the cap that keeps a bad night from snowballing).
func get_rival_income_cap(night: int = -1) -> int:
	var n := day_number if night < 0 else night
	return GameConfig.RIVAL_INCOME_CAP + GameConfig.RIVAL_INCOME_CAP_PER_NIGHT * (n - 1)


## His pocket money for going out on `night`.
func get_rival_allowance(night: int = -1) -> int:
	var n := day_number if night < 0 else night
	return GameConfig.RIVAL_COINS_PER_NIGHT + GameConfig.RIVAL_COINS_PER_NIGHT_GROWTH * (n - 1)


func get_rival_buys_per_dawn() -> int:
	return GameConfig.RIVAL_BUYS_PER_DAWN[_difficulty_index()]


## Coins earned so far in the current day + night cycle, by source (pocket, farm, stolen, damage).
func get_rival_income() -> Dictionary:
	var rival := get_extra(&"rival")
	if int(rival.get("income_night", -1)) != day_number or not (rival.get("income") is Dictionary):
		rival["income_night"] = day_number
		rival["income"] = {}
	return rival["income"]


func get_rival_income_total() -> float:
	var total := 0.0
	var income := get_rival_income()
	for source in income:
		total += float(income[source])
	return total


## He earns `amount` coins from `source` (&"pocket", &"farm", &"stolen", &"damage").
## Damage income and the night's total are capped. Returns what he really got.
func rival_earn(amount: float, source: StringName) -> float:
	if amount <= 0.0:
		return 0.0
	var income := get_rival_income()
	var key := String(source)
	var room := float(get_rival_income_cap()) - get_rival_income_total()
	if source == &"damage":
		room = minf(room, float(GameConfig.RIVAL_DAMAGE_INCOME_CAP) - float(income.get(key, 0.0)))
	var got := clampf(amount, 0.0, maxf(0.0, room))
	if got <= 0.0:
		return 0.0
	income[key] = float(income.get(key, 0.0)) + got
	var rival := get_extra(&"rival")
	rival["coins"] = float(rival.get("coins", 0.0)) + got
	return got


## He drops `share` of his purse (a KO at night). Returns the coins lost.
func rival_lose_share(share: float) -> int:
	var rival := get_extra(&"rival")
	var lost := floori(float(rival.get("coins", 0.0)) * clampf(share, 0.0, 1.0))
	rival["coins"] = float(rival.get("coins", 0.0)) - lost
	return lost


## What he would buy right now: the first upgrade he can afford in RIVAL_UPGRADE_ORDER,
## starting after the last one he bought (&"" = nothing).
func get_rival_next_purchase() -> StringName:
	var order := GameConfig.RIVAL_UPGRADE_ORDER
	var start := order.find(StringName(String(get_extra(&"rival").get("last", "")))) + 1
	for i in order.size():
		var id := order[(start + i) % order.size()]
		var cost := get_rival_upgrade_cost(id)
		if cost >= 0 and cost <= get_rival_coins():
			return id
	return &""


## He pays for one level of `id`. False if he can't (maxed, too poor).
func rival_buy(id: StringName) -> bool:
	var cost := get_rival_upgrade_cost(id)
	if cost < 0 or cost > get_rival_coins():
		return false
	var rival := get_extra(&"rival")
	if not (rival.get("levels") is Dictionary):
		rival["levels"] = {}
	if not (rival.get("bought") is Array):
		rival["bought"] = []
	rival["coins"] = float(rival.get("coins", 0.0)) - cost
	rival["levels"][String(id)] = get_rival_level(id) + 1
	rival["last"] = String(id)
	rival["bought"].append({"day": day_number, "id": String(id), "level": get_rival_level(id)})
	return true


## Dawn: the income of the night that just ended moves to "last_income".
func rival_close_night() -> void:
	var rival := get_extra(&"rival")
	var income = rival.get("income")
	var ended := income is Dictionary and int(rival.get("income_night", -1)) == day_number - 1
	rival["last_income"] = (income as Dictionary).duplicate() if ended else {}
	rival["income"] = {}
	rival["income_night"] = day_number


## Last night's income by source (pocket, farm, stolen, damage).
func get_rival_last_income() -> Dictionary:
	var last = get_extra(&"rival").get("last_income")
	return last if last is Dictionary else {}


## What he bought, newest last: [{day, id, level}].
func get_rival_purchases() -> Array:
	var bought = get_extra(&"rival").get("bought")
	return bought if bought is Array else []


## The name of level `level` of upgrade `id` (a trick has its own name).
func get_rival_upgrade_name(id: StringName, level: int = 1) -> String:
	if id == &"trick":
		var tricks := get_rival_tricks_available()
		if level >= 1 and level <= tricks.size():
			return String(GameConfig.RIVAL_TRICK_NAMES.get(tricks[level - 1], "Dirty Trick"))
	return String(GameConfig.RIVAL_UPGRADES.get(id, {}).get("name", String(id)))


## What level `level` of upgrade `id` does, in words.
func get_rival_upgrade_text(id: StringName, level: int = 1) -> String:
	if id == &"trick":
		var tricks := get_rival_tricks_available()
		if level >= 1 and level <= tricks.size():
			return String(GameConfig.RIVAL_TRICK_TEXTS.get(tricks[level - 1], "a new trick"))
	return String(GameConfig.RIVAL_UPGRADES.get(id, {}).get("text", ""))


## His bought toughness / strength / speed (multiply with night, blood moon, difficulty, grudge).
func get_rival_hp_mult() -> float:
	return 1.0 + float(GameConfig.RIVAL_UPGRADES[&"toughness"].value) * get_rival_level(&"toughness")


func get_rival_damage_mult() -> float:
	return 1.0 + float(GameConfig.RIVAL_UPGRADES[&"strength"].value) * get_rival_level(&"strength")


## The neighbor's walk speed (before rage).
func get_neighbor_speed() -> float:
	return GameConfig.NEIGHBOR_SPEED * (1.0 + float(GameConfig.RIVAL_UPGRADES[&"speed"].value) * get_rival_level(&"speed")) \
		* get_weather_speed_mult()  # v0.11 [SEASON]: snow


## Hired thugs: extra minions at his side each night (they don't come back when knocked out).
func get_rival_thugs() -> int:
	return roundi(float(GameConfig.RIVAL_UPGRADES[&"minions"].value) * get_rival_level(&"minions"))


## Tricks the "trick" upgrade can unlock on this difficulty, in order (no bombs = no twin bombs).
func get_rival_tricks_available() -> Array[StringName]:
	var list: Array[StringName] = []
	for trick in GameConfig.RIVAL_TRICKS:
		if trick == &"twin_bombs" and int(GameConfig.DUEL_BOMB_FROM_NIGHT[_difficulty_index()]) < 0:
			continue
		list.append(trick)
	return list


## Tricks he has bought so far.
func get_rival_tricks() -> Array[StringName]:
	var all := get_rival_tricks_available()
	return all.slice(0, mini(all.size(), get_rival_level(&"trick")))


func rival_has_trick(trick: StringName) -> bool:
	return get_rival_tricks().has(trick)


## Health a Flower Snack gives back.
func get_rival_snack_heal(max_hp: int) -> int:
	return maxi(1, roundi(max_hp * GameConfig.RIVAL_SNACK_HEAL))


## Trample trips tonight (0 = the toggle is off, too early in the run, or EASY) and plants per trip.
func get_neighbor_trample_trips() -> int:
	if not GameConfig.NEIGHBOR_TRAMPLES_FLOWERS or day_number < GameConfig.RIVAL_TRAMPLE_FROM_NIGHT:
		return 0
	return GameConfig.RIVAL_TRAMPLE_TRIPS[_difficulty_index()]


func get_neighbor_trample_spots() -> int:
	return GameConfig.RIVAL_TRAMPLE_SPOTS[_difficulty_index()]


## Seconds you can hide in a room at night before he comes knocking.
func get_neighbor_hide_patience() -> float:
	return GameConfig.RIVAL_HIDE_PATIENCE_SEC[_difficulty_index()]


## Chance that he lies in wait in his own house on `night` (never under a blood moon).
func get_ambush_chance(night: int = -1) -> float:
	var n := day_number if night < 0 else night
	if n < GameConfig.RIVAL_AMBUSH_FROM_NIGHT or is_blood_moon_night(n):
		return 0.0
	return GameConfig.RIVAL_AMBUSH_CHANCE[_difficulty_index()]


## Bonus for knocking him out in the fight his ambush started.
func get_ambush_win_coins() -> int:
	return _ko_reward(GameConfig.RIVAL_AMBUSH_WIN_COINS)


## How many blood moons there have been up to and including `night` (1 = the first).
func get_blood_moon_index(night: int = -1) -> int:
	var last := day_number if night < 0 else night
	var count := 0
	for n in range(1, last + 1):
		if is_blood_moon_night(n):
			count += 1
	return count


## The boss calendar itself (no override, no is_rival_live()): every
## RIVAL_BOSS_VARIANT_EVERY-th blood moon brings MEGA MOLD, the Final Night never.
func get_boss_kind_for(night: int) -> StringName:
	var index := get_blood_moon_index(night)
	if index >= 2 and index % GameConfig.RIVAL_BOSS_VARIANT_EVERY == 0 and not is_final_night(night):
		return &"mega_mold"
	return &"mega_blue"


## Which boss hulks out on `night` (GameConfig.RIVAL_BOSS_KINDS).
func get_boss_kind(night: int = -1) -> StringName:
	if rival_boss_kind_override != &"":
		return rival_boss_kind_override
	if not is_rival_live():
		return &"mega_blue"
	return get_boss_kind_for(day_number if night < 0 else night)


func get_boss_name(kind: StringName) -> String:
	return String(GameConfig.RIVAL_BOSS_NAMES.get(kind, GameConfig.RIVAL_BOSS_NAMES[&"mega_blue"]))


## The calendar itself: one more of GameConfig.RIVAL_BOSS_MOVES per blood moon after the first.
func get_boss_extra_move_count_for(night: int) -> int:
	return clampi(get_blood_moon_index(night) - 1, 0, GameConfig.RIVAL_BOSS_MOVES.size())


## The moves the boss has learned by `night` on top of his v0.6 set.
func get_boss_extra_moves(night: int = -1) -> Array[StringName]:
	var count := rival_boss_moves_override
	if count < 0:
		count = get_boss_extra_move_count_for(day_number if night < 0 else night) if is_rival_live() else 0
	var list: Array[StringName] = []
	for i in clampi(count, 0, GameConfig.RIVAL_BOSS_MOVES.size()):
		list.append(GameConfig.RIVAL_BOSS_MOVES[i])
	return list


## The newest move in tonight's set (&"" on his first blood moon): the intro names it.
func get_boss_new_move(night: int = -1) -> StringName:
	var moves := get_boss_extra_moves(night)
	return moves[moves.size() - 1] if not moves.is_empty() else &""


# --- v0.10 [ARMS] (vars and derived stats): add below ---
## Build-mode pieces (walls, traps, mines; scenes/arms/). One number of a piece
## (GameConfig.ARMS_PIECES; 0 if unknown). Damage goes through the perk stat "trap_damage".
func get_arms_stat(kind: StringName, stat: StringName) -> float:
	var row: Dictionary = GameConfig.ARMS_PIECES.get(kind, {})
	if not row.has(stat):
		return 0.0
	var value := float(row[stat])
	if stat in GameConfig.ARMS_DAMAGE_STATS and value > 0.0:
		value = maxf(1.0, Arcade.modify(value, &"trap_damage"))
	return value

## Price of a piece: coins (x) and wood (y).
func get_arms_cost(kind: StringName) -> Vector2i:
	var row: Dictionary = GameConfig.ARMS_PIECES.get(kind, {})
	return Vector2i(int(row.get(&"coins", 0)), int(row.get(&"wood", 0)))

## What you get back for picking a piece up (E); `share` = how much of it is left
## (HP of a wall, charges of a trap).
func get_arms_refund(kind: StringName, share: float = 1.0) -> Vector2i:
	var cost := get_arms_cost(kind)
	var rate := GameConfig.ARMS_REFUND * clampf(share, 0.0, 1.0)
	return Vector2i(floori(cost.x * rate + 0.001), floori(cost.y * rate + 0.001))

## Pieces you may have standing at once (grows with the village level).
func get_arms_cap() -> int:
	return GameConfig.ARMS_PIECE_CAP[clampi(village_level - 1, 0, GameConfig.ARMS_PIECE_CAP.size() - 1)]

## Pieces standing now (the saved list in get_extra(&"arms")).
func get_arms_count() -> int:
	var pieces = get_extra(&"arms").get("pieces", [])
	return (pieces as Array).size() if pieces is Array else 0

## Why piece `kind` can't be placed right now ("" = it can): village level, the cap,
## money. (Where it may stand is the ArmsField's job: get_spot_problem().)
func get_arms_problem(kind: StringName) -> String:
	if not GameConfig.ARMS_PIECES.has(kind):
		return "Unknown piece"
	var unlock := int(GameConfig.ARMS_PIECES[kind].get(&"unlock", 1))
	if unlock > village_level:
		return tr("Needs Town Hall Lv %d") % unlock
	if get_arms_count() >= get_arms_cap():
		return tr("Piece limit reached (%d)") % get_arms_cap()
	var cost := get_arms_cost(kind)
	if coins < cost.x:
		return "Not enough coins"
	if wood < cost.y:
		return "Not enough wood"
	return ""

## What a blue walker that is no raider (the neighbor, a minion, a boss) does to a wall
## it stands against, per ARMS_WALL_SHOVE_TICK.
func get_wall_shove_damage(boss: bool = false) -> int:
	var base := GameConfig.ARMS_WALL_SHOVE_DAMAGE * (GameConfig.ARMS_BOSS_SHOVE_MULT if boss else 1.0)
	return maxi(1, roundi(base * _enemy_damage_multiplier()))

## The guard snail lives with you once the "arms_guard_snail" upgrade is bought.
func has_snail() -> bool:
	return get_upgrade_level(&"arms_guard_snail") > 0

func get_snail_max_hp() -> int:
	return GameConfig.SNAIL_HP

## Its bite counts as a defense ("defense_damage" perks and buffs apply).
func get_snail_damage() -> int:
	return maxi(1, roundi(Arcade.modify(GameConfig.SNAIL_DAMAGE, &"defense_damage")))

func get_snail_speed() -> float:
	return GameConfig.SNAIL_SPEED

## Arrows a full quiver holds (the perk stat "arrow_capacity").
func get_arrow_capacity() -> int:
	return maxi(1, roundi(Arcade.modify(GameConfig.ARROW_QUIVER, &"arrow_capacity")))

## Arrows in the quiver now (saved in get_extra(&"arms"); a missing value = full).
func get_arrows() -> int:
	var capacity := get_arrow_capacity()
	return clampi(int(get_extra(&"arms").get("arrows", capacity)), 0, capacity)

func set_arrows(count: int) -> void:
	get_extra(&"arms")["arrows"] = clampi(count, 0, get_arrow_capacity())

## Wood needed to whittle `arrows` arrows (R with the bow).
func get_arrow_craft_wood(arrows: int) -> int:
	return ceili(float(maxi(arrows, 0)) / GameConfig.ARROWS_PER_WOOD)

## How long whittling takes (reload perks and buffs help, like for the guns).
func get_arrow_craft_sec() -> float:
	return maxf(0.1, Arcade.modify(GameConfig.ARROW_CRAFT_SEC, &"reload"))

# --- v0.10 [TOWN] (vars and derived stats): add below ---
## THE MARKET (v0.10 TOWN): the flower price moves every dawn. One factor per day, worked
## out from the run's seed (saved in get_extra(&"town")) and the day number, so the market
## board can show tomorrow's price today. The numbers: GameConfig.MARKET_FACTORS.
## Tests pin it: >= 0.0 = always this factor (whatever the day); -1.0 = the real one.
var market_factor_override: float = -1.0
## -1 = automatic (see is_market_active()), 0 = always off (x1.0), 1 = always on.
var market_enabled_override: int = -1
## get_flower_price_on(): the day get_market_price() looks at (-1 = today, 0 = no market).
var _market_day: int = -1


## False = the price never moves (x1.0): scripted runs (tests, screenshot tours: exact coin
## numbers) and while Arcade.paused, unless market_enabled_override / market_factor_override say so.
func is_market_active() -> bool:
	if market_enabled_override >= 0:
		return market_enabled_override == 1
	return not Arcade.paused and not is_scripted_run()


## True when a test or screenshot script drives the game (`godot -s script`).
static func is_scripted_run() -> bool:
	var loop := Engine.get_main_loop()
	return loop != null and loop.get_script() != null


## The run's town seed (market days, quest offers), made on first use. Scripted runs get a
## fixed one and never touch the global random numbers.
func get_town_seed() -> int:
	var town := get_extra(&"town")
	if int(town.get("seed", 0)) <= 0:
		town["seed"] = 4242 if is_scripted_run() else randi_range(1, 999999)
	return int(town["seed"])


## A random number generator that gives the same numbers for the same run, day and purpose.
func make_town_rng(day: int, salt: int = 0) -> RandomNumberGenerator:
	var rng := RandomNumberGenerator.new()
	rng.seed = absi(get_town_seed() * 7919 + day * 104729 + salt * 15485863) + 1
	return rng


## The market factor before the "no two poor days in a row" rule.
func _raw_market_factor(day: int) -> float:
	if day <= 1:
		return 1.0
	var total := 0.0
	for row: Array in GameConfig.MARKET_FACTORS:
		total += float(row[1])
	var roll := make_town_rng(day, 1).randf() * total
	for row: Array in GameConfig.MARKET_FACTORS:
		roll -= float(row[1])
		if roll <= 0.0:
			return float(row[0])
	return 1.0


## What flowers fetch on `day` (-1 = today) compared with a normal day: 1.0 = normal,
## 1.4 = 40% more. Day 1 is always normal; a poor day never follows a poor one.
func get_market_factor(day: int = -1) -> float:
	if market_factor_override >= 0.0:
		return market_factor_override
	if not is_market_active():
		return 1.0
	if day < 0:
		day = day_number
	var factor := _raw_market_factor(day)
	if factor < 1.0 and _raw_market_factor(day - 1) < 1.0:
		return 1.0
	return factor


## `normal` (a flower's price on a normal day) at the market of the day asked for.
func get_market_price(normal: int) -> int:
	if _market_day == 0:
		return normal
	return maxi(1, roundi(normal * get_market_factor(_market_day)))


## The flower price on another day (the market board: tomorrow = day_number + 1).
func get_flower_price_on(day: int) -> int:
	_market_day = maxi(1, day)
	var price := get_flower_price()
	_market_day = -1
	return price


## The flower price on a normal market day (upgrades and grudge counted).
func get_normal_flower_price() -> int:
	_market_day = 0
	var price := get_flower_price()
	_market_day = -1
	return price


## Coins (or wood) a quest pays: perks can raise it (Arcade stat "quest_reward").
func get_quest_reward(base: int) -> int:
	return maxi(1, roundi(Arcade.modify(float(base), &"quest_reward")))


## What the tinkerer asks for `id` today / the fortune teller for a reading.
func get_tinker_price(id: StringName) -> int:
	var row: Array = GameConfig.TINKER_PRICES.get(id, [0, 0])
	return int(row[0]) + int(row[1]) * maxi(0, day_number - 1)


func get_fortune_price() -> int:
	return GameConfig.FORTUNE_PRICE + GameConfig.FORTUNE_PRICE_PER_DAY * maxi(0, day_number - 1)

# --- v0.10 [SAVE] (vars and derived stats): add below ---

# --- v0.10 [PATH] (vars and derived stats): add below ---

# --- v0.7 end of derived stats ---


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
		"village_level": village_level,
		"building_levels": building_levels.duplicate(),
		"villager_jobs": {"farm": get_villager_job_count(&"farm"), "wood": get_villager_job_count(&"wood"),
			"population": villager_jobs_population},
		"day_number": day_number,
		"upgrade_levels": levels,
		"owned_weapons": owned_weapons.map(func(w: StringName) -> String: return String(w)),
		"equipped_weapon": String(equipped_weapon),
		"extras": extras.duplicate(true),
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
	village_level = clampi(int(data.get("village_level", 1)), 1, GameConfig.VILLAGE_MAX_LEVEL)
	building_levels = {}
	var saved_levels: Dictionary = data.get("building_levels", {})
	for site_id in saved_levels:
		if village.has(String(site_id)):
			building_levels[String(site_id)] = maxi(1, int(saved_levels[site_id]))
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
	# v8: villager jobs. Older saves: every villager gets a job (even split).
	var jobs: Dictionary = data.get("villager_jobs", {})
	if jobs.is_empty():
		reset_villager_jobs()
	else:
		villager_jobs = {&"farm": maxi(0, int(jobs.get("farm", 0))), &"wood": maxi(0, int(jobs.get("wood", 0)))}
		villager_jobs_population = maxi(0, int(jobs.get("population", get_population())))
		fit_villager_jobs()
	# v10: per-feature extras (GameState.get_extra()).
	var saved_extras = data.get("extras", {})
	extras = saved_extras.duplicate(true) if saved_extras is Dictionary else {}
	is_game_over = false
	emit_all()


# --- v0.11 [CORE] the bag + the calendar (lead groundwork; docs/swarm/BRIEF_v11.md) -----
## Items live in extras "bag" ({item id: count}); reading never creates it.
func get_item_count(id: StringName) -> int:
	var bag = extras.get("bag")
	return int(bag.get(String(id), 0)) if bag is Dictionary else 0


## {item id (String): count} of everything in the bag (a copy).
func get_items() -> Dictionary:
	var bag = extras.get("bag")
	return bag.duplicate() if bag is Dictionary else {}


func add_item(id: StringName, amount: int = 1) -> void:
	if amount <= 0:
		return
	var bag := get_extra(&"bag")
	bag[String(id)] = int(bag.get(String(id), 0)) + amount
	Events.items_changed.emit(id, int(bag[String(id)]))


## Takes `amount` of an item; false (and nothing taken) if there are not enough.
func take_item(id: StringName, amount: int = 1) -> bool:
	if amount <= 0:
		return true
	if get_item_count(id) < amount:
		return false
	var bag := get_extra(&"bag")
	var left := int(bag.get(String(id), 0)) - amount
	if left > 0:
		bag[String(id)] = left
	else:
		bag.erase(String(id))
	Events.items_changed.emit(id, left)
	return true


## True if the bag holds every {id: count} in `cost`.
func has_items(cost: Dictionary) -> bool:
	for id in cost:
		if get_item_count(StringName(id)) < int(cost[id]):
			return false
	return true


## Takes every {id: count} in `cost`, or nothing (false) if something is short.
func take_items(cost: Dictionary) -> bool:
	if not has_items(cost):
		return false
	for id in cost:
		take_item(StringName(id), int(cost[id]))
	return true


## The season of the current day: spring, summer, autumn, winter (SEASON_DAYS days each, then again).
func get_season() -> StringName:
	return GameConfig.SEASONS[(maxi(day_number, 1) - 1) / GameConfig.SEASON_DAYS % GameConfig.SEASONS.size()]


# --- v0.11 [SEASON] (vars and derived stats): add below ---
## Seasons and weather change the rules only while "live": the real game. Scripted runs
## (Arcade.paused / `godot -s`) keep clear weather and x1.0 everywhere, so old tests behave
## as before. Tests: -1 = automatic, 0 = never, 1 = always.
var season_enabled_override: int = -1
## Tests: pins the weather of EVERY day ("" = the real roll). forecast_override pins tomorrow's.
var weather_override: StringName = &""
var forecast_override: StringName = &""


func is_season_live() -> bool:
	if season_enabled_override >= 0:
		return season_enabled_override == 1
	return not Arcade.paused and not is_scripted_run()


## The season of any day (get_season() = today's).
func get_season_on(day: int) -> StringName:
	return GameConfig.SEASONS[(maxi(day, 1) - 1) / GameConfig.SEASON_DAYS % GameConfig.SEASONS.size()]


## 1..SEASON_DAYS: which day of its season `day` is (-1 = today).
func get_day_in_season(day: int = -1) -> int:
	return (maxi(day_number if day < 0 else day, 1) - 1) % GameConfig.SEASON_DAYS + 1


## The weather of `day` (-1 = today; it lasts from that dawn to the next, night included):
## clear, rain, storm, heat, snow or fog. Rolled from the run's seed and the season's table
## (GameConfig.WEATHER_TABLE), so tomorrow's is known today. Day 1 is always clear.
func get_weather(day: int = -1) -> StringName:
	if not is_season_live():
		return &"clear"
	if weather_override != &"":
		return weather_override
	if day < 0:
		day = day_number
	if day <= 1:
		return &"clear"
	var table: Dictionary = GameConfig.WEATHER_TABLE[get_season_on(day)]
	var total := 0.0
	for kind in table:
		total += float(table[kind])
	var roll := make_town_rng(day, 11).randf() * total
	for kind in table:
		roll -= float(table[kind])
		if roll <= 0.0:
			return kind
	return &"clear"


## Tomorrow's weather (the HUD chip shows it).
func get_forecast() -> StringName:
	if forecast_override != &"" and is_season_live():
		return forecast_override
	return get_weather(day_number + 1)


## x the growth clock of a spot growing `kind` today: the season's row + the weather.
func get_season_growth(kind: StringName) -> float:
	if not is_season_live():
		return 1.0
	var row: Dictionary = GameConfig.SEASON_GROWTH[get_season()]
	return float(row.get(kind, row["default"])) * float(GameConfig.WEATHER_GROWTH.get(get_weather(), 1.0))


## x how fast a watered spot dries today (0 = rain keeps it wet).
func get_weather_dry_mult() -> float:
	return float(GameConfig.WEATHER_DRY.get(get_weather(), 1.0))


## x the flower price in the season of the day the market looks at.
func get_season_price_factor() -> float:
	if not is_season_live():
		return 1.0
	return float(GameConfig.SEASON_PRICE[get_season_on(_market_day if _market_day > 0 else day_number)])


## x walk speed outdoors in today's weather (snow). The player gets it through the state
## mods `season_weather` (Main/Season switches them off indoors).
func get_weather_speed_mult() -> float:
	return float(GameConfig.WEATHER_SPEED.get(get_weather(), 1.0))


## x turret range in today's weather (fog).
func get_weather_turret_range_mult() -> float:
	return float(GameConfig.WEATHER_TURRET_RANGE.get(get_weather(), 1.0))


## Night raids know the weather of their day: x raiders per wave / x raider health.
func get_weather_raid_size_mult(night: int = -1) -> float:
	return float((GameConfig.WEATHER_RAID.get(get_weather(night), [1.0, 1.0]) as Array)[0])


func get_weather_raid_hp_mult() -> float:
	return float((GameConfig.WEATHER_RAID.get(get_weather(), [1.0, 1.0]) as Array)[1])


## True while the pond is iced over (snow): no fishing.
func is_pond_frozen() -> bool:
	return get_weather() == &"snow"


## What a lightning bolt does to the red side (x LIGHTNING_ENEMY_MULT to the blue side).
func get_lightning_damage(enemy: bool = false) -> int:
	var damage := GameConfig.LIGHTNING_DAMAGE + GameConfig.LIGHTNING_DAMAGE_PER_DAY * maxi(0, day_number - 1)
	return roundi(damage * (GameConfig.LIGHTNING_ENEMY_MULT if enemy else 1.0))

# --- v0.11 [SKILL] (vars and derived stats): add below ---
## Skills live in extras "skill": {"xp": {skill: xp}, "picks": {"farming_3": technique id}}.
## Reading never creates it. The rules (who earns what) are in Main/Skills (SkillsDirector).
func get_skill_xp(skill: StringName) -> int:
	var data = extras.get("skill")
	var xp = data.get("xp") if data is Dictionary else null
	return int(xp.get(String(skill), 0)) if xp is Dictionary else 0


## 1..GameConfig.SKILL_MAX_LEVEL (farming, combat, woodcraft, fishing, mining, cooking, husbandry, charm).
func get_skill_level(skill: StringName) -> int:
	return SkillCatalog.level_for_xp(get_skill_xp(skill))


## The technique picked for a skill at a technique level (&"" = none yet).
func get_technique_pick(skill: StringName, level: int) -> StringName:
	var data = extras.get("skill")
	var picks = data.get("picks") if data is Dictionary else null
	return StringName(String(picks.get(SkillCatalog.slot_key(skill, level), ""))) if picks is Dictionary else &""


func has_technique(id: StringName) -> bool:
	var tech := SkillCatalog.get_technique(id)
	return not tech.is_empty() and get_technique_pick(tech.skill, int(tech.level)) == id


## Every technique picked this run (ids).
func get_techniques() -> Array[StringName]:
	var out: Array[StringName] = []
	for tech in SkillCatalog.TECHNIQUES:
		if get_technique_pick(tech.skill, int(tech.level)) == tech.id:
			out.append(tech.id)
	return out


## Levels above 1 x the skill's per-level number (GameConfig.SKILL_*_PER_LEVEL).
func get_skill_bonus(skill: StringName) -> float:
	var steps := get_skill_level(skill) - 1
	match skill:
		&"farming":
			return steps * GameConfig.SKILL_FARMING_GROWTH_PER_LEVEL
		&"combat":
			return steps * GameConfig.SKILL_COMBAT_DAMAGE_PER_LEVEL
		&"woodcraft":
			return steps * GameConfig.SKILL_WOODCRAFT_BONUS_CHANCE_PER_LEVEL
		&"fishing":
			return steps * GameConfig.SKILL_FISHING_ZONE_PER_LEVEL
		&"mining":
			return steps * GameConfig.SKILL_MINING_BONUS_CHANCE_PER_LEVEL
		&"cooking":
			return float(steps * GameConfig.SKILL_COOKING_HEAL_PER_LEVEL)
		&"husbandry":
			return float(steps * GameConfig.SKILL_HUSBANDRY_COINS_PER_LEVEL)
		&"charm":
			return steps * GameConfig.SKILL_CHARM_SALE_PER_LEVEL
	return 0.0


## The stat mods of the skill LEVELS (Arcade state "skill_levels"; {} at level 1 everywhere).
func get_skill_level_mods() -> Dictionary:
	var mods := {}
	var farming := get_skill_bonus(&"farming")
	if farming > 0.0:
		mods[&"growth"] = [0.0, 1.0 + farming]
	var combat := get_skill_bonus(&"combat")
	if combat > 0.0:
		mods[&"damage"] = [0.0, 1.0 + combat]
	var fishing := get_skill_bonus(&"fishing")
	if fishing > 0.0:
		mods[&"fish_zone"] = [0.0, 1.0 + fishing]
		mods[&"fish_bite_time"] = [0.0, 1.0 - fishing]
	var charm := get_skill_bonus(&"charm")
	if charm > 0.0:
		mods[&"quest_reward"] = [0.0, 1.0 + charm * GameConfig.SKILL_CHARM_QUEST_FACTOR]
	return mods


## The stat mods of the picked techniques, stacked (Arcade state "skill_techniques").
func get_skill_technique_mods() -> Dictionary:
	var mods := {}
	for id in get_techniques():
		var tech_mods: Dictionary = SkillCatalog.get_technique(id).get("mods", {})
		for stat in tech_mods:
			var m: Array = mods.get(stat, [0.0, 1.0])
			mods[stat] = [m[0] + float(tech_mods[stat][0]), m[1] * float(tech_mods[stat][1])]
	return mods


## Flower-sale tip share from Charm: the level bonus + Haggler / Silver Tongue.
func get_skill_sale_bonus() -> float:
	var bonus := get_skill_bonus(&"charm")
	if has_technique(&"haggler"):
		bonus += GameConfig.SKILL_HAGGLER_BONUS
	if has_technique(&"silver_tongue"):
		bonus += GameConfig.SKILL_SILVER_TONGUE_BONUS
	return bonus


## Coins on top of every ranch product you collect (Husbandry level + techniques).
func get_skill_product_coins() -> int:
	var coins := roundi(get_skill_bonus(&"husbandry"))
	if has_technique(&"market_stall"):
		coins += GameConfig.SKILL_MARKET_STALL_COINS
	if has_technique(&"golden_fleece"):
		coins += GameConfig.SKILL_GOLDEN_FLEECE_COINS
	return coins


## Chance of a second product per product collected.
func get_skill_second_product_chance() -> float:
	var chance := 0.0
	if has_technique(&"full_baskets"):
		chance += GameConfig.SKILL_FULL_BASKETS_CHANCE
	if has_technique(&"prize_animals"):
		chance += GameConfig.SKILL_PRIZE_ANIMALS_CHANCE
	return chance


## Health a meal gives on top of what the meal does (Cooking level + Hearty Meals).
func get_skill_meal_heal() -> int:
	return roundi(get_skill_bonus(&"cooking")) + (GameConfig.SKILL_HEARTY_MEALS_HEAL if has_technique(&"hearty_meals") else 0)

# --- v0.11 [CRAFT] (vars and derived stats): add below ---
## Saved in extras "craft": {"bench": tier, "pot": tier, "meal": id, "meal_left": sec,
## "fertilizer_day": day, "scarecrows": [{"x", "y", "until"}]}. Reading never creates it.
func _craft_peek(key: String, default: Variant) -> Variant:
	var craft = extras.get("craft")
	return craft.get(key, default) if craft is Dictionary else default


## Tier (1..CRAFT_MAX_TIER) of a craft station: &"bench" or &"pot".
func get_craft_tier(station: StringName) -> int:
	return clampi(int(_craft_peek(String(station), 1)), 1, GameConfig.CRAFT_MAX_TIER)


## Seconds a meal lasts (longer with the cooking skill, if the SKILL stream is there).
func get_meal_sec(id: StringName) -> float:
	var sec := float(GameConfig.CRAFT_MEALS.get(id, {}).get("sec", 0.0))
	if has_method("get_skill_level"):
		sec *= 1.0 + GameConfig.CRAFT_MEAL_SEC_PER_COOKING_LEVEL * maxi(0, int(call("get_skill_level", &"cooking")) - 1)
	return sec


func get_meal_heal(id: StringName) -> int:
	return int(GameConfig.CRAFT_MEALS.get(id, {}).get("heal", 0))


func get_bandage_heal() -> int:
	return GameConfig.CRAFT_BANDAGE_HEAL


## A crafted bomb keeps up with the nights (not with the difficulty: it is your side's).
func get_craft_bomb_damage() -> int:
	return GameConfig.CRAFT_BOMB_DAMAGE + GameConfig.CRAFT_BOMB_DAMAGE_PER_NIGHT * (maxi(day_number, 1) - 1)


## True while fertilizer from the bag works (until the next dawn).
func is_fertilized() -> bool:
	return int(_craft_peek("fertilizer_day", 0)) == day_number

# --- v0.11 [WILD] (vars and derived stats): add below ---

## WILD's saved state for READING (never creates it): mined meadow nodes, the mine's day,
## the deepest floor, relics found, the guardian. Writers use get_extra(&"wild").
func peek_wild() -> Dictionary:
	var wild: Variant = extras.get("wild")
	return wild if wild is Dictionary else {}

## E presses to mine out a rock / vein / reeds of `kind` (the pickaxe upgrade and the &"mine_speed" stat).
func get_mine_swings(kind: StringName) -> int:
	var base := float(GameConfig.WILD_NODE_KINDS.get(kind, {}).get("swings", 4))
	return maxi(1, ceili(base / maxf(0.1, Arcade.modify(1.0 + get_upgrade_value(GameConfig.WILD_PICKAXE_UPGRADE), &"mine_speed"))))

## How many of its main item a mined-out node of `kind` gives (`roll` 0..1 picks inside the range).
func get_mine_yield(kind: StringName, roll: float = 0.5) -> int:
	var range_: Array = GameConfig.WILD_NODE_KINDS.get(kind, {}).get("yield", [1, 1])
	var base := float(range_[0]) + roundf(clampf(roll, 0.0, 1.0) * float(int(range_[1]) - int(range_[0])))
	if is_upgrade_maxed(GameConfig.WILD_PICKAXE_UPGRADE) and bool(GameConfig.WILD_NODE_KINDS.get(kind, {}).get("rock", false)):
		base += GameConfig.WILD_PICKAXE_TOP_BONUS
	return maxi(1, roundi(Arcade.modify(base, &"mine_yield")))

## A wild creature's hit points / damage: day, mine floor (0 = the meadow), difficulty.
func get_creature_hp(kind: StringName, mine_floor: int = 0) -> int:
	var base := float(GameConfig.WILD_CREATURES.get(kind, {}).get("hp", 20))
	base *= 1.0 + GameConfig.WILD_CREATURE_HP_PER_DAY * (day_number - 1)
	base *= 1.0 + GameConfig.WILD_CREATURE_HP_PER_FLOOR * maxi(0, mine_floor - 1)
	return maxi(1, roundi(base * get_difficulty_hp_mult()))

func get_creature_damage(kind: StringName, mine_floor: int = 0) -> int:
	var base := float(GameConfig.WILD_CREATURES.get(kind, {}).get("damage", 0))
	if base <= 0.0:
		return 0
	base *= 1.0 + GameConfig.WILD_CREATURE_DAMAGE_PER_DAY * (day_number - 1)
	base *= 1.0 + GameConfig.WILD_CREATURE_DAMAGE_PER_FLOOR * maxi(0, mine_floor - 1)
	return maxi(1, roundi(base * get_difficulty_damage_mult()))

func get_creature_ko_reward(kind: StringName) -> int:
	return _ko_reward(int(GameConfig.WILD_CREATURES.get(kind, {}).get("coins", 2)))

## How many of a creature kind today: [base, +1 every N days, max] (GameConfig.WILD_DAY_* / WILD_NIGHT_*).
func get_creature_count(table: Array) -> int:
	return mini(int(table[2]), int(table[0]) + (day_number - 1) / int(table[1]))

## The deepest mine floor reached this run (0 = never went down).
func get_mine_deepest() -> int:
	return int(peek_wild().get("deepest", 0))

# --- v0.11 [GEAR] (vars and derived stats): add below ---

## Tests: >= 0 replaces every gear drop chance (1.0 = always). -1 = GameConfig, and no drops at
## all in scripted runs (Arcade.paused).
var gear_drop_chance_override: float = -1.0


## The piece worn in a slot (&"" = nothing). Reading never creates the "gear" extra.
func get_equipped(slot: StringName) -> StringName:
	var gear = extras.get("gear")
	if not (gear is Dictionary):
		return &""
	var worn = gear.get("equipped")
	return StringName(String(worn.get(String(slot), ""))) if worn is Dictionary else &""


## Upgrade level 0..GEAR_MAX_LEVEL of a piece (it belongs to the piece's id: every copy has it).
func get_gear_level(id: StringName) -> int:
	var gear = extras.get("gear")
	if not (gear is Dictionary):
		return 0
	var levels = gear.get("levels")
	return clampi(int(levels.get(String(id), 0)), 0, GameConfig.GEAR_MAX_LEVEL) if levels is Dictionary else 0


## A piece's stat mods ({stat: [add, mult]}) at an upgrade level (-1 = the level it has now).
func get_gear_mods(id: StringName, level: int = -1) -> Dictionary:
	var k := 1.0 + GameConfig.GEAR_LEVEL_BONUS * (get_gear_level(id) if level < 0 else level)
	var out := {}
	var mods: Dictionary = GearCatalog.get_piece(id).get("mods", {})
	for stat in mods:
		out[stat] = [float(mods[stat][0]) * k, 1.0 + (float(mods[stat][1]) - 1.0) * k]
	return out


## Share of every hit your gear shrugs off (0..GEAR_ARMOR_CAP), from the &"armor" stat.
func get_gear_armor() -> float:
	return clampf(Arcade.modify(0.0, &"armor"), 0.0, GameConfig.GEAR_ARMOR_CAP)


## Chance that a knock-out of `kind` (GEAR_DROP_CHANCE keys) drops a piece.
func get_gear_drop_chance(kind: StringName) -> float:
	if gear_drop_chance_override >= 0.0:
		return gear_drop_chance_override
	if Arcade.paused:
		return 0.0
	return float(GameConfig.GEAR_DROP_CHANCE.get(kind, 0.0))


## Rarity weights (same order as GEAR_RARITIES) for a night and the difficulty, never below
## `min_rarity` (bosses drop rare or better).
func get_gear_rarity_weights(night: int = -1, min_rarity: int = 0) -> Array[float]:
	var n := maxi(1, day_number if night < 0 else night) - 1
	var luck: float = GameConfig.GEAR_LUCK_BY_DIFFICULTY[clampi(difficulty, 0, GameConfig.GEAR_LUCK_BY_DIFFICULTY.size() - 1)]
	var out: Array[float] = []
	for i in GameConfig.GEAR_RARITIES.size():
		var w := maxf(0.0, GameConfig.GEAR_RARITY_WEIGHTS[i] + GameConfig.GEAR_RARITY_WEIGHTS_PER_NIGHT[i] * n)
		if i > 0:
			w *= luck
		out.append(0.0 if i < min_rarity else maxf(w, 0.01))
	return out


## What the next upgrade level of a piece costs: {"ore": n, "crystal": n, "coins": n} ({} = maxed
## or not gear). forge = at the tinkerer's.
func get_gear_upgrade_cost(id: StringName, forge: bool = false) -> Dictionary:
	var piece := GearCatalog.get_piece(id)
	var level := get_gear_level(id)
	if piece.is_empty() or level >= GameConfig.GEAR_MAX_LEVEL:
		return {}
	var coins: float = GameConfig.GEAR_UPGRADE_COINS[level] * GameConfig.GEAR_UPGRADE_RARITY_COST[GearCatalog.rarity_index(id)]
	if forge:
		coins *= GameConfig.GEAR_TINKER_DISCOUNT
	return {"ore": GameConfig.GEAR_UPGRADE_ORE[level], "crystal": GameConfig.GEAR_UPGRADE_CRYSTAL[level], "coins": roundi(coins)}


## Ore you get for breaking a piece up.
func get_gear_salvage_ore(id: StringName) -> int:
	if GearCatalog.get_piece(id).is_empty():
		return 0
	return GameConfig.GEAR_SALVAGE_ORE[GearCatalog.rarity_index(id)] + get_gear_level(id)


## Coins for one item sold from the bag (full price inside the shop, BAG_SELL_FACTOR elsewhere).
func get_item_sell_price(id: StringName, at_shop: bool = false) -> int:
	var price := int(ItemCatalog.get_item(id).get("price", 0))
	if price <= 0:
		return 0
	return price if at_shop else maxi(1, roundi(price * GameConfig.BAG_SELL_FACTOR))

# --- v0.11 [FOLK] (vars and derived stats): add below ---

## Hearts (0..5) for a number of friendship points.
func get_folk_hearts_for(points: int) -> int:
	var hearts := 0
	for h in GameConfig.FOLK_HEART_POINTS.size():
		if points >= GameConfig.FOLK_HEART_POINTS[h]:
			hearts = h
	return hearts


## Friendship points a gift is worth (reaction = loved / liked / neutral / disliked).
func get_folk_gift_points(reaction: StringName) -> int:
	return int(GameConfig.FOLK_GIFT_POINTS.get(reaction, 0))


## Health of a folk ally at night: a guard's, x the ally factor, x how good a friend (best = 5 hearts).
func get_folk_ally_hp(best: bool, final_night: bool = false) -> int:
	var mult := GameConfig.FOLK_ALLY_BEST_HP_MULT if best else GameConfig.FOLK_ALLY_HP_MULT
	if final_night:
		mult = GameConfig.FOLK_FINAL_ALLY_HP_MULT
	return roundi(GameConfig.GUARD_HP * mult)


## What Doc Enoki's house call heals at dusk.
func get_folk_dusk_heal(best: bool) -> int:
	return GameConfig.FOLK_DUSK_HEAL_BEST if best else GameConfig.FOLK_DUSK_HEAL


## True on the last day of a season (festival day).
func is_festival_day(day: int = -1) -> bool:
	var d := day_number if day < 0 else day
	return d >= 1 and d % GameConfig.SEASON_DAYS == 0

# --- v0.11 [RANCH] (vars and derived stats): add below ---

## The ranch (scenes/ranch/) is saved in get_extra(&"ranch"):
##   "pen" (bool, the pen is built), "feed" (portions in the trough), "watch" (bool, the
##   watch beetle), "next_id", "animals": [{"id", "kind", "name", "mood" 0..100, "ready"
##   (products waiting), "petted", "treated" (today), "baby" (dawns until it is grown),
##   "baby_season" (the season index it last had a baby in), "taken" (a rustler is
##   carrying it right now)}].
## Reading never creates it. State mods others may set: &"ranch_mood" (mood gains),
## &"ranch_yield" (products of a morning), &"ranch_price", &"ranch_capacity".
func _ranch_peek() -> Dictionary:
	var ranch = extras.get("ranch")
	return ranch if ranch is Dictionary else {}


func has_ranch_pen() -> bool:
	return bool(_ranch_peek().get("pen", false))


func get_ranch_pen_cost() -> Vector2i:
	return GameConfig.RANCH_PEN_COST


## Why you can't build the pen ("" = you can).
func get_ranch_pen_problem() -> String:
	if has_ranch_pen():
		return "The pen is already built"
	var cost := get_ranch_pen_cost()
	if coins < cost.x:
		return "Not enough coins"
	if wood < cost.y:
		return "Not enough wood"
	return ""


func build_ranch_pen() -> bool:
	if get_ranch_pen_problem() != "":
		return false
	var cost := get_ranch_pen_cost()
	try_spend(cost.x)
	add_wood(-cost.y)
	get_extra(&"ranch")["pen"] = true
	Events.ranch_changed.emit()
	return true


## The saved animals (the live array: don't keep it; [] before the first animal).
func get_ranch_animals() -> Array:
	var list = _ranch_peek().get("animals")
	return list if list is Array else []


## The saved dictionary of animal `id` ({} if it is gone).
func get_ranch_animal(id: int) -> Dictionary:
	for animal: Dictionary in get_ranch_animals():
		if int(animal.get("id", 0)) == id:
			return animal
	return {}


func get_ranch_capacity() -> int:
	return maxi(0, roundi(Arcade.modify(GameConfig.RANCH_CAPACITY + get_upgrade_value(&"ranch_pen"), &"ranch_capacity")))


func get_ranch_kind_count(kind: StringName) -> int:
	var n := 0
	for animal: Dictionary in get_ranch_animals():
		if String(animal.get("kind", "")) == String(kind):
			n += 1
	return n


func get_ranch_animal_cost(kind: StringName) -> int:
	var def: Dictionary = GameConfig.RANCH_KINDS.get(kind, {})
	return roundi(int(def.get("cost", 0)) * (1.0 + GameConfig.RANCH_COST_GROWTH * get_ranch_kind_count(kind)))


## Why you can't buy an animal of `kind` ("" = you can).
func get_ranch_buy_problem(kind: StringName) -> String:
	if not GameConfig.RANCH_KINDS.has(kind):
		return "Unknown animal"
	if not has_ranch_pen():
		return "Build the pen first"
	if get_ranch_animals().size() >= get_ranch_capacity():
		return "The pen is full"
	if coins < get_ranch_animal_cost(kind):
		return "Not enough coins"
	return ""


## Buys an animal: its saved dictionary ({} if you can't).
func buy_ranch_animal(kind: StringName) -> Dictionary:
	if get_ranch_buy_problem(kind) != "":
		return {}
	try_spend(get_ranch_animal_cost(kind))
	return add_ranch_animal(kind)


## Puts an animal into the pen for free (a baby, a test). No capacity check.
func add_ranch_animal(kind: StringName, baby: bool = false) -> Dictionary:
	var ranch := get_extra(&"ranch")
	if not (ranch.get("animals") is Array):
		ranch["animals"] = []
	var id := int(ranch.get("next_id", 1))
	ranch["next_id"] = id + 1
	var animal := {
		"id": id, "kind": String(kind), "name": GameConfig.RANCH_NAMES[(id * 7 + day_number * 3) % GameConfig.RANCH_NAMES.size()],
		"mood": GameConfig.RANCH_MOOD_START, "ready": 0, "petted": false, "treated": false,
		"baby": GameConfig.RANCH_BABY_DAYS if baby else 0, "baby_season": -1,
	}
	(ranch["animals"] as Array).append(animal)
	Medals.bump("animals_owned")
	Events.ranch_changed.emit()
	return animal


func remove_ranch_animal(id: int) -> void:
	var list := get_ranch_animals()
	for i in list.size():
		if int((list[i] as Dictionary).get("id", 0)) == id:
			list.remove_at(i)
			Events.ranch_changed.emit()
			return


## The next name of the list for animal `id` (you rename them at the sign).
func rename_ranch_animal(id: int) -> String:
	var animal := get_ranch_animal(id)
	if animal.is_empty():
		return ""
	var names := GameConfig.RANCH_NAMES
	animal["name"] = names[(names.find(String(animal.get("name", ""))) + 1) % names.size()]
	Events.ranch_changed.emit()
	return animal["name"]


## The shed (from pen level 1) keeps bad weather off the animals.
func has_ranch_shelter() -> bool:
	return get_upgrade_level(&"ranch_pen") >= 1


func get_ranch_fence_level() -> int:
	return get_upgrade_level(&"ranch_fence")


func has_ranch_watch() -> bool:
	return bool(_ranch_peek().get("watch", false))


func get_ranch_watch_problem() -> String:
	if not has_ranch_pen():
		return "Build the pen first"
	if has_ranch_watch():
		return "He is already on watch"
	if coins < GameConfig.RANCH_WATCH_COST:
		return "Not enough coins"
	return ""


func buy_ranch_watch() -> bool:
	if get_ranch_watch_problem() != "":
		return false
	try_spend(GameConfig.RANCH_WATCH_COST)
	get_extra(&"ranch")["watch"] = true
	Events.ranch_changed.emit()
	return true


## THE rule of the night: rustlers can't take anything while the watch beetle is on
## duty or the fence is at RANCH_FENCE_GUARD_LEVEL.
func is_ranch_guarded() -> bool:
	return has_ranch_watch() or get_ranch_fence_level() >= GameConfig.RANCH_FENCE_GUARD_LEVEL


## True if a rustler comes on `night` (the area still asks its own enabled_override).
func is_ranch_rustler_night(night: int) -> bool:
	if night < GameConfig.RANCH_RUSTLER_FROM_NIGHT or not has_ranch_pen() or is_ranch_guarded():
		return false
	return not get_ranch_animals().is_empty()


## Seconds a rustler needs at the gate (fence level 1 doubles it).
func get_ranch_rustler_break_sec() -> float:
	return GameConfig.RANCH_RUSTLER_BREAK_SEC * (2.0 if get_ranch_fence_level() >= 1 else 1.0)


## Today's weather upsets animals that have no shed (clear / fog, or no SEASON stream: false).
func is_ranch_bad_weather() -> bool:
	if not has_method(&"get_weather"):
		return false
	return GameConfig.RANCH_BAD_WEATHER.has(StringName(call(&"get_weather")))


## A mood change after the &"ranch_mood" mods (they only help the good ones).
func get_ranch_mood_gain(base: int) -> int:
	return roundi(Arcade.modify(float(base), &"ranch_mood")) if base > 0 else base


## Products an animal of `kind` gives in a morning at `mood` (`blooms` = blooming
## flowers on your fields: bees make more honey).
func get_ranch_yield(kind: StringName, mood: int, blooms: int = 0) -> int:
	var felt := mood + roundi(get_upgrade_value(&"ranch_breeds"))
	if felt < GameConfig.RANCH_MOOD_SAD:
		return 0
	var n := 1
	if felt >= GameConfig.RANCH_MOOD_PRIME:
		n = 3
	elif felt >= GameConfig.RANCH_MOOD_HAPPY:
		n = 2
	if kind == &"bee":
		n += mini(GameConfig.RANCH_BEE_BLOOM_MAX, blooms / GameConfig.RANCH_BEE_BLOOMS_PER_HONEY)
	return maxi(0, roundi(Arcade.modify(float(n), &"ranch_yield")))


func get_ranch_product_price(item: StringName) -> int:
	return maxi(0, roundi(Arcade.modify(float(GameConfig.RANCH_PRODUCT_PRICES.get(item, 0)), &"ranch_price")))


## Ranch products in the bag.
func get_ranch_product_count() -> int:
	var n := 0
	for item: StringName in GameConfig.RANCH_PRODUCT_PRICES:
		n += get_item_count(item)
	return n


func get_ranch_product_value() -> int:
	var coins_ := 0
	for item: StringName in GameConfig.RANCH_PRODUCT_PRICES:
		coins_ += get_item_count(item) * get_ranch_product_price(item)
	return coins_


## Sells every ranch product in the bag. Returns the coins.
func sell_ranch_products() -> int:
	var earned := get_ranch_product_value()
	if earned <= 0:
		return 0
	for item: StringName in GameConfig.RANCH_PRODUCT_PRICES:
		take_item(item, get_item_count(item))
	add_coins(earned)
	return earned


func get_ranch_feed() -> int:
	return int(_ranch_peek().get("feed", 0))


## What the next portion of feed would be taken from: an item id of RANCH_FEED_ITEMS,
## &"flowers", or &"" if you carry nothing they eat.
func get_ranch_feed_source() -> StringName:
	for item in GameConfig.RANCH_FEED_ITEMS:
		if get_item_count(item) > 0:
			return item
	return &"flowers" if flowers >= GameConfig.RANCH_FEED_FLOWERS else &""


func get_ranch_feed_problem() -> String:
	if not has_ranch_pen():
		return "Build the pen first"
	if get_ranch_feed() >= GameConfig.RANCH_TROUGH_SIZE:
		return "The trough is full"
	if get_ranch_feed_source() == &"":
		return "You carry nothing they eat"
	return ""


## Puts one portion into the trough. Returns what it was made of (&"" = nothing happened).
func add_ranch_feed() -> StringName:
	if get_ranch_feed_problem() != "":
		return &""
	var source := get_ranch_feed_source()
	if source == &"flowers":
		add_flowers(-GameConfig.RANCH_FEED_FLOWERS)
	else:
		take_item(source, 1)
	get_extra(&"ranch")["feed"] = get_ranch_feed() + 1
	Events.ranch_changed.emit()
	return source


func _ranch_cheer(animal: Dictionary, amount: int) -> void:
	animal["mood"] = clampi(int(animal.get("mood", 0)) + amount, 0, 100)


## Pets animal `id` (once a day). True if it counted.
func pet_ranch_animal(id: int) -> bool:
	var animal := get_ranch_animal(id)
	if animal.is_empty() or bool(animal.get("petted", false)):
		return false
	animal["petted"] = true
	_ranch_cheer(animal, get_ranch_mood_gain(GameConfig.RANCH_MOOD_PET))
	Events.progress_made.emit(&"pet", 1)
	Events.ranch_changed.emit()
	return true


## What animal `id` would get as today's treat: its favourite item, &"flowers" (the
## favourite of bees, a snack for the others), or &"" (had one already / you have nothing).
func get_ranch_treat_source(id: int) -> StringName:
	var animal := get_ranch_animal(id)
	if animal.is_empty() or bool(animal.get("treated", false)):
		return &""
	var def: Dictionary = GameConfig.RANCH_KINDS.get(StringName(animal.get("kind", "")), {})
	var treat: StringName = def.get("treat", &"flowers")
	var amount := int(def.get("treat_amount", 1))
	if treat == &"flowers":
		return &"flowers" if flowers >= amount else &""
	if get_item_count(treat) >= amount:
		return treat
	return &"flowers" if flowers >= GameConfig.RANCH_SNACK_FLOWERS else &""


## Gives animal `id` its treat of the day. Returns the mood it gained (0 = nothing given).
func treat_ranch_animal(id: int) -> int:
	var source := get_ranch_treat_source(id)
	if source == &"":
		return 0
	var animal := get_ranch_animal(id)
	var def: Dictionary = GameConfig.RANCH_KINDS[StringName(animal["kind"])]
	var favourite: bool = source == def.treat
	if source == &"flowers":
		add_flowers(-(int(def.treat_amount) if favourite else GameConfig.RANCH_SNACK_FLOWERS))
	else:
		take_item(source, int(def.treat_amount))
	var gain := get_ranch_mood_gain(GameConfig.RANCH_MOOD_TREAT if favourite else GameConfig.RANCH_MOOD_SNACK)
	animal["treated"] = true
	_ranch_cheer(animal, gain)
	Events.ranch_changed.emit()
	return gain


## Takes the products animal `id` has ready into the bag. Returns how many.
func collect_ranch_animal(id: int) -> int:
	var animal := get_ranch_animal(id)
	var n := int(animal.get("ready", 0))
	if n <= 0:
		return 0
	animal["ready"] = 0
	var item: StringName = GameConfig.RANCH_KINDS[StringName(animal["kind"])].product
	add_item(item, n)
	Medals.bump("products_collected", n)
	Events.progress_made.emit(&"ranch", n)
	Events.ranch_changed.emit()
	return n


## A rustler got into the pen: everybody is scared.
func scare_ranch() -> void:
	for animal: Dictionary in get_ranch_animals():
		_ranch_cheer(animal, GameConfig.RANCH_MOOD_SCARED)
	Events.ranch_changed.emit()


## The morning at the ranch: the feeder fills the trough, every animal eats, moods move
## by what yesterday was like, grown animals make products (`blooms` = blooming flowers
## on your fields), babies grow, and one happy animal may have a baby.
## Returns {"products", "hungry", "baby" (kind or ""), "weather" (bool: it upset them)}.
func ranch_dawn(blooms: int = 0) -> Dictionary:
	var report := {"products": 0, "hungry": 0, "baby": "", "weather": false}
	var list := get_ranch_animals()
	if not has_ranch_pen() or list.is_empty():
		return report
	var ranch := get_extra(&"ranch")
	var feed := get_ranch_feed()
	if get_upgrade_level(&"ranch_feeder") > 0:
		feed = mini(GameConfig.RANCH_TROUGH_SIZE, feed + roundi(get_upgrade_value(&"ranch_feeder")))
	var wet := is_ranch_bad_weather() and not has_ranch_shelter()
	report["weather"] = wet
	for animal: Dictionary in list:
		if feed > 0:
			feed -= 1
			_ranch_cheer(animal, get_ranch_mood_gain(GameConfig.RANCH_MOOD_FED))
		else:
			report["hungry"] += 1
			_ranch_cheer(animal, GameConfig.RANCH_MOOD_HUNGRY)
		if not bool(animal.get("petted", false)):
			_ranch_cheer(animal, GameConfig.RANCH_MOOD_LONELY)
		if wet:
			_ranch_cheer(animal, GameConfig.RANCH_MOOD_WEATHER)
		animal["petted"] = false
		animal["treated"] = false
		animal.erase("taken")
		if int(animal.get("baby", 0)) > 0:
			animal["baby"] = int(animal["baby"]) - 1
			animal["baby_season"] = (maxi(day_number, 1) - 1) / GameConfig.SEASON_DAYS  # no baby of its own the season it grows up
			continue
		var made := get_ranch_yield(StringName(animal["kind"]), int(animal["mood"]), blooms)
		var ready := mini(GameConfig.RANCH_READY_MAX, int(animal.get("ready", 0)) + made)
		report["products"] += ready - int(animal.get("ready", 0))
		animal["ready"] = ready
	ranch["feed"] = feed
	var season := (maxi(day_number, 1) - 1) / GameConfig.SEASON_DAYS
	if list.size() < get_ranch_capacity():
		for animal: Dictionary in list.duplicate():
			if int(animal.get("baby", 0)) > 0 or int(animal["mood"]) < GameConfig.RANCH_BABY_MOOD \
					or int(animal.get("baby_season", -1)) == season:
				continue
			animal["baby_season"] = season
			add_ranch_animal(StringName(animal["kind"]), true)
			report["baby"] = String(animal["kind"])
			break
	Events.ranch_changed.emit()
	return report


