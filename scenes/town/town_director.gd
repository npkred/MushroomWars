class_name TownDirector
extends Node
## v0.10 TOWN: the rules of the town (child "Director" of the TownArea slot scene, group
## "town_director"). It only plays the rules; numbers come from GameConfig ("THE TOWN") and
## GameState (get_market_factor(), get_quest_reward(), get_tinker_price()...), the texts
## and templates from QuestCatalog. Everything it remembers is in
## GameState.get_extra(&"town") (saved with the game, JSON-safe):
##   seed            the run's town seed (market days, quest offers)
##   offers          quests on the board today (Array of quest dictionaries, see QuestCatalog)
##   offers_day      the day they were rolled for
##   active          accepted quests (they stay until done or dropped)
##   done            quests finished this run
##   trinkets        trinket ids you own (run-long bonuses, one Arcade state: TRINKET_STATE)
##   bought, bought_day   tinker wares bought today
##   kits            repair kits carried (0 / 1)
##   guard_night, stew_night, fertilizer_day   the day those wares were bought for
##   fortune_day     the day the fortune teller was paid
##   seen_day        the day the quest board was last read (the "!" above it)
## * Quests: counting quests listen to Events.progress_made and pay by themselves; deliveries
##   are handed in at the board (deliver_quest()). New offers every dawn.
## * The tinkerer's wares: buy_ware(). * The fortune teller: buy_fortune(), get_forecast().
## * Closing time: a warning shortly before dusk; at dusk (or whenever it is night and the
##   player is still in town) the bell rings and the player is walked back out.

const HELPER_SCENE := preload("res://scenes/characters/helper/helper.tscn")
const TRINKET_STATE := &"town_trinkets"
const FERTILIZER_BUFF := &"town_fertilizer"
const STEW_BUFF := &"town_stew"
## Seconds between two tries to walk the player out (Main ignores a request mid-fade).
const EJECT_RETRY_SEC := 1.0

## The hired guard of this night (a Helper), if any.
var hired_guard: Node2D = null
## How often the closing bell rang / the player was sent home (tests).
var bells_rung: int = 0
var sent_home: int = 0

var _warned_day: int = -1
var _bell_night: int = -1
var _eject_wait: float = 0.0
## True while a quest pays out (wood from a reward must not count as chopped wood).
var _paying: bool = false


func _ready() -> void:
	add_to_group("town_director")
	Events.day_started.connect(_on_day_started)
	Events.night_started.connect(_on_night_started)
	Events.progress_made.connect(_on_progress_made)
	Events.house_health_changed.connect(_on_house_health_changed)
	apply_trinkets()
	ensure_offers()


## The town's saved state for WRITING (made on first use).
func state() -> Dictionary:
	return GameState.get_extra(&"town")


## The same for READING: it never creates the entry (a new game has no extras at all,
## and UI refreshes must not change that).
func peek() -> Dictionary:
	var town: Variant = GameState.extras.get("town")
	return town if town is Dictionary else {}


## A stored list for writing (made on first use) / for reading ([] if there is none).
func _list(key: String) -> Array:
	var town := state()
	if not (town.get(key) is Array):
		town[key] = []
	return town[key]


func _read_list(key: String) -> Array:
	var list: Variant = peek().get(key)
	return list if list is Array else []


func _area() -> Node:
	return get_parent()


func _player() -> Node2D:
	return get_tree().get_first_node_in_group("player") as Node2D if is_inside_tree() else null


func _tutorial_active() -> bool:
	var tutorial := get_tree().get_first_node_in_group("tutorial")
	return tutorial != null and tutorial.has_method("is_active") and tutorial.is_active()


# --- Open or closed -----------------------------------------------------------------------

## "" = the town can be entered now; else why not.
func get_entry_problem() -> String:
	if GameState.is_game_over:
		return "The town is closed."
	if _tutorial_active():
		return "The town can wait: finish your first day first."
	if not TimeManager.is_day():
		return "The town gate is closed at night. Come back in the morning!"
	return ""


func is_player_in_town() -> bool:
	var player := _player()
	return player != null and player.get("current_interior") == _area()


func _process(delta: float) -> void:
	if GameState.is_game_over or not is_player_in_town():
		return
	if TimeManager.is_day():
		if TimeManager.time_left <= GameConfig.TOWN_CLOSING_WARN_SEC and _warned_day != GameState.day_number:
			_warned_day = GameState.day_number
			Events.sfx_cue.emit(&"town_bell_soft", Vector2.ZERO)
			Events.show_message.emit("Gate keeper: \"We close at dusk. Finish up!\"")
		return
	_eject_wait -= delta
	if _eject_wait <= 0.0:
		send_home()


## Night fell (or the player is in town when it should be closed): the bell, then out.
func send_home() -> void:
	_eject_wait = EJECT_RETRY_SEC
	var area := _area()
	if not is_player_in_town() or area == null:
		return
	var board := area.get("board") as GameMenu
	if board and board.is_open():
		board.close()
	if _bell_night != GameState.day_number:
		_bell_night = GameState.day_number
		bells_rung += 1
		Events.sfx_cue.emit(&"town_bell", Vector2.ZERO)
		Events.show_message.emit("The bell rings: the town closes for the night. Off you go!")
	sent_home += 1
	Events.travel_requested.emit(area.get_exit_position(), null)


# --- Day and night ------------------------------------------------------------------------

func _on_day_started(day: int) -> void:
	ensure_offers()
	# A loaded day: the fertilizer bought this morning still works (buffs are not saved).
	if int(peek().get("fertilizer_day", 0)) == day and not Arcade.has_buff(FERTILIZER_BUFF):
		_start_fertilizer()
	if not TimeManager.resuming:
		Events.town_changed.emit()


func _on_night_started(night: int) -> void:
	ensure_offers()
	var town := peek()
	if int(town.get("guard_night", 0)) == night and not is_instance_valid(hired_guard):
		_spawn_guard.call_deferred()
	if int(town.get("stew_night", 0)) == night and not Arcade.has_buff(STEW_BUFF):
		Arcade.add_buff(STEW_BUFF, {&"damage": [0.0, GameConfig.TINKER_STEW_DAMAGE]}, maxf(1.0, TimeManager.time_left))
	# Dusk ends the fertilizer, whatever the clock did meanwhile.
	if Arcade.has_buff(FERTILIZER_BUFF):
		Arcade.add_buff(FERTILIZER_BUFF, {&"growth": [0.0, 1.0]}, 0.05)
	if is_player_in_town():
		send_home()
	Events.town_changed.emit()


# --- Quests -------------------------------------------------------------------------------

func get_offers() -> Array:
	return _read_list("offers")


func get_active() -> Array:
	return _read_list("active")


func get_done_count() -> int:
	return int(peek().get("done", 0))


func can_accept() -> bool:
	return get_active().size() < GameConfig.QUEST_ACTIVE_MAX


## Today's offers exist (rolled at dawn, on a new game and for a save without a town).
func ensure_offers() -> void:
	if int(peek().get("offers_day", 0)) != GameState.day_number:
		roll_offers()


## New offers for today: one day job, one night job, the rest anything; at most one
## delivery; sometimes one of them pays a trinket. Same run + same day = same offers.
func roll_offers() -> void:
	var town := state()
	var day := GameState.day_number
	var rng := GameState.make_town_rng(day, 2)
	var skip: Array = []
	for q: Dictionary in get_active():
		skip.append(String(q.get("id", "")))
	var pool := QuestCatalog.eligible(day, GameState.get_neighbor_helper_count() > 0, skip)
	for i in range(pool.size() - 1, 0, -1):
		var j := rng.randi_range(0, i)
		var tmp: Dictionary = pool[i]
		pool[i] = pool[j]
		pool[j] = tmp
	var chosen: Array = []
	for n in GameConfig.QUEST_OFFERS:
		var want := "day" if n == 0 else ("night" if n == 1 else "any")
		for q: Dictionary in pool:
			var night: bool = q.get("night", false)
			var delivery: bool = q.get("deliver", false)
			if q in chosen or (want == "day" and night) or (want == "night" and not night):
				continue
			if delivery and chosen.any(func(c: Dictionary) -> bool: return c.get("deliver", false)):
				continue
			chosen.append(q)
			break
	# One of them may pay a trinket you don't have yet.
	var trinket_slot := -1
	var trinket_id := ""
	var free := get_free_trinkets()
	if day >= GameConfig.QUEST_TRINKET_FROM_DAY and not free.is_empty() and rng.randf() < GameConfig.QUEST_TRINKET_CHANCE:
		var slots: Array = []
		for i in chosen.size():
			if not chosen[i].get("deliver", false):
				slots.append(i)
		if not slots.is_empty():
			trinket_slot = slots[rng.randi_range(0, slots.size() - 1)]
			trinket_id = free[rng.randi_range(0, free.size() - 1)]
	var offers: Array = []
	var price := GameState.get_normal_flower_price()
	for i in chosen.size():
		var t: Dictionary = chosen[i]
		var kind := "coins"
		if i == trinket_slot:
			kind = trinket_id
		elif t.kind != "wood" and rng.randf() < GameConfig.QUEST_WOOD_CHANCE:
			kind = "wood"
		var quest := QuestCatalog.make_quest(t, day, kind, price)
		quest["uid"] = "%d_%d" % [day, i]
		offers.append(quest)
	town["offers"] = offers
	town["offers_day"] = day
	Events.quests_changed.emit()


## Trinket ids you neither own nor are working for.
func get_free_trinkets() -> Array:
	var taken: Array = get_trinkets().duplicate()
	for q: Dictionary in get_active():
		var reward: Dictionary = q.get("reward", {})
		if reward.has("trinket"):
			taken.append(String(reward.trinket))
	var out: Array = []
	for id: String in QuestCatalog.TRINKETS:
		if not (id in taken):
			out.append(id)
	return out


func _find(list: Array, uid: String) -> Dictionary:
	for q: Dictionary in list:
		if String(q.get("uid", "")) == uid:
			return q
	return {}


## Takes a quest from the board. False = no such offer or your hands are full.
func accept_quest(uid: String) -> bool:
	var quest := _find(get_offers(), uid)
	if quest.is_empty() or not can_accept():
		return false
	_list("offers").erase(quest)
	quest["count"] = 0
	_list("active").append(quest)
	Events.sfx_cue.emit(&"quest_accept", Vector2.ZERO)
	Events.quests_changed.emit()
	return true


## Gives a quest up (it does not come back to the board).
func drop_quest(uid: String) -> bool:
	var quest := _find(get_active(), uid)
	if quest.is_empty():
		return false
	_list("active").erase(quest)
	Events.sfx_cue.emit(&"quest_drop", Vector2.ZERO)
	Events.quests_changed.emit()
	return true


## How far a quest is: what you carry for a delivery, else what was counted.
func get_quest_count(quest: Dictionary) -> int:
	var target := int(quest.get("target", 1))
	if quest.get("deliver", false):
		return mini(target, GameState.flowers if quest.get("kind", "") == "flowers" else GameState.wood)
	return mini(target, int(quest.get("count", 0)))


func can_deliver(quest: Dictionary) -> bool:
	return bool(quest.get("deliver", false)) and get_quest_count(quest) >= int(quest.get("target", 1))


## Hands the goods of a delivery quest in (at the board). False = not enough yet.
func deliver_quest(uid: String) -> bool:
	var quest := _find(get_active(), uid)
	if quest.is_empty() or not can_deliver(quest):
		return false
	var amount := int(quest.target)
	if quest.kind == "flowers":
		GameState.add_flowers(-amount)
	else:
		GameState.add_wood(-amount)
	_complete(quest)
	return true


func _on_progress_made(kind: StringName, amount: int) -> void:
	if amount <= 0 or (_paying and kind == &"wood"):
		return
	var finished: Array = []
	var changed := false
	for q: Dictionary in get_active():
		if q.get("deliver", false) or String(q.get("kind", "")) != String(kind):
			continue
		q["count"] = int(q.get("count", 0)) + amount
		changed = true
		if int(q.count) >= int(q.get("target", 1)):
			finished.append(q)
	for q: Dictionary in finished:
		_complete(q)
	if changed and finished.is_empty():
		Events.quests_changed.emit()


## Pays a quest and takes it off your list.
func _complete(quest: Dictionary) -> void:
	_list("active").erase(quest)
	var town := state()
	town["done"] = int(town.get("done", 0)) + 1
	var info := QuestCatalog.reward_info(quest, GameState.get_quest_reward)
	var text := QuestCatalog.display_text(quest)
	var player := _player()
	var at := player.global_position + Vector2(0, -34) if player else Vector2.INF
	_paying = true
	match info.kind:
		"coins":
			GameState.add_coins(info.amount)
			if player:
				Events.coin_burst.emit(at, info.amount)
			Events.show_message.emit(tr("Quest done: %s  +%d coins") % [text, info.amount])
		"wood":
			GameState.add_wood(info.amount)
			Events.show_message.emit(tr("Quest done: %s  +%d wood") % [text, info.amount])
		"trinket":
			give_trinket(info.id)
			var trinket := QuestCatalog.get_trinket(info.id)
			Events.show_message.emit(tr("Quest done: %s  You got the %s!") % [text, tr(String(trinket.get("name", "trinket")))])
	_paying = false
	Medals.bump("quests_done")
	Arcade.add_score(GameConfig.QUEST_SCORE, at, &"quest")
	Events.sfx_cue.emit(&"quest_done", Vector2.ZERO)
	Events.callout.emit("QUEST DONE!", &"epic")
	Events.quest_completed.emit(text, quest.get("reward", {}))
	Events.progress_made.emit(&"quest", 1)
	Events.quests_changed.emit()


# --- Trinkets -----------------------------------------------------------------------------

func get_trinkets() -> Array:
	return _read_list("trinkets")


func has_trinket(id: String) -> bool:
	return id in get_trinkets()


func give_trinket(id: String) -> void:
	if QuestCatalog.get_trinket(id).is_empty() or has_trinket(id):
		return
	_list("trinkets").append(id)
	apply_trinkets()
	Events.town_changed.emit()


## The trinkets' bonuses as one Arcade state (Arcade.reset() and a load clear states:
## called when the world starts and when a trinket is won).
func apply_trinkets() -> void:
	Arcade.set_state_mods(TRINKET_STATE, QuestCatalog.trinket_mods(get_trinkets()))


# --- The tinkerer -------------------------------------------------------------------------

func get_bought_today() -> Array:
	return _read_list("bought") if int(peek().get("bought_day", 0)) == GameState.day_number else []


func has_repair_kit() -> bool:
	return int(peek().get("kits", 0)) > 0


func is_guard_hired() -> bool:
	return int(peek().get("guard_night", 0)) == GameState.day_number


func is_stew_ready() -> bool:
	return int(peek().get("stew_night", 0)) == GameState.day_number


## "" = `id` can be bought now; else why not (shown on the card).
func get_ware_problem(id: StringName) -> String:
	if QuestCatalog.get_ware(id).is_empty():
		return "Not for sale"
	if not TimeManager.is_day():
		return "Closed for the night"
	if String(id) in get_bought_today():
		return "Sold out today"
	if id == &"repair_kit" and has_repair_kit():
		return "You carry one already"
	if GameState.coins < GameState.get_tinker_price(id):
		return "Not enough coins"
	return ""


## Buys a ware and switches it on. False = see get_ware_problem().
func buy_ware(id: StringName) -> bool:
	if get_ware_problem(id) != "" or not GameState.try_spend(GameState.get_tinker_price(id)):
		return false
	var town := state()
	if int(town.get("bought_day", 0)) != GameState.day_number:
		town["bought_day"] = GameState.day_number
		town["bought"] = []
	_list("bought").append(String(id))
	match id:
		&"repair_kit":
			town["kits"] = 1
		&"guard":
			town["guard_night"] = GameState.day_number
		&"fertilizer":
			town["fertilizer_day"] = GameState.day_number
			_start_fertilizer()
		&"stew":
			town["stew_night"] = GameState.day_number
	_count_purchase(id)
	if id == &"repair_kit":
		_check_repair_kit.call_deferred()
	return true


func _count_purchase(id: StringName) -> void:
	Medals.bump("town_purchases")
	Events.sfx_cue.emit(&"town_buy", Vector2.ZERO)
	Events.town_purchase.emit(id)
	Events.town_changed.emit()


func _start_fertilizer() -> void:
	if TimeManager.is_day():
		Arcade.add_buff(FERTILIZER_BUFF, {&"growth": [0.0, GameConfig.TINKER_FERTILIZER_GROWTH]}, maxf(1.0, TimeManager.time_left))


func _on_house_health_changed(team: int, _current: int, _maximum: int) -> void:
	if team == GameConfig.Team.RED and has_repair_kit():
		_check_repair_kit.call_deferred()


## The repair kit patches the Town Hall the moment it is below TINKER_REPAIR_TRIGGER.
func _check_repair_kit() -> void:
	if not has_repair_kit() or GameState.is_game_over or not is_inside_tree():
		return
	var house := get_tree().get_first_node_in_group("red_house") as Node2D
	var health := house.get_node_or_null("HealthComponent") as HealthComponent if house else null
	if health == null or health.is_dead() or health.get_ratio() >= GameConfig.TINKER_REPAIR_TRIGGER:
		return
	state()["kits"] = 0
	var amount := roundi(health.max_health * GameConfig.TINKER_REPAIR_HEAL)
	health.heal(amount)
	Events.sfx_cue.emit(&"town_repair", house.global_position)
	Fx.burst(house.get_parent(), house.global_position + Vector2(0, -70), &"sparkle")
	Fx.float_text(house.get_parent(), house.global_position + Vector2(0, -150), tr("REPAIR KIT  +%d") % amount, Color(0.6, 1.0, 0.6))
	Events.show_message.emit("The repair kit patched up your Town Hall!")
	Events.town_changed.emit()


## The mercenary for tonight: a summoned red guard (gone at dawn, no respawn) by your house.
func _spawn_guard() -> void:
	if is_instance_valid(hired_guard) or not is_inside_tree() or not TimeManager.is_night():
		return
	var house := get_tree().get_first_node_in_group("red_house") as Node2D
	if house == null:
		return
	var guard := HELPER_SCENE.instantiate() as Helper
	guard.name = "HiredGuard"
	guard.setup(GameConfig.Team.RED, GameConfig.HelperJob.GUARD, house.global_position + GameConfig.TINKER_GUARD_OFFSET, 7)
	guard.post_offset = GameConfig.TINKER_GUARD_OFFSET
	guard.summoned = true
	house.get_parent().add_child(guard)
	guard.health.setup(roundi(GameConfig.GUARD_HP * GameConfig.TINKER_GUARD_HP_MULT))
	guard.set_gear(1.0, GameConfig.TINKER_GUARD_GUN)
	hired_guard = guard
	Fx.burst(guard.get_parent(), guard.global_position + Vector2(0, -20), &"dust")
	Events.sfx_cue.emit(&"town_guard", guard.global_position)
	Events.show_message.emit(tr("%s the hired guard takes his post.") % tr(guard.display_name))


# --- The fortune teller -------------------------------------------------------------------

func has_fortune() -> bool:
	return int(peek().get("fortune_day", 0)) == GameState.day_number


func get_fortune_problem() -> String:
	if not TimeManager.is_day():
		return "Closed for the night"
	if GameState.coins < GameState.get_fortune_price():
		return "Not enough coins"
	return ""


## Pays for today's reading. False = see get_fortune_problem().
func buy_fortune() -> bool:
	if has_fortune():
		return true
	if get_fortune_problem() != "" or not GameState.try_spend(GameState.get_fortune_price()):
		return false
	state()["fortune_day"] = GameState.day_number
	Events.sfx_cue.emit(&"town_fortune", Vector2.ZERO)
	_count_purchase(&"fortune")
	return true


## What `night` brings (night N follows day N): {"night", "blood_moon", "final", "waves",
## "biggest_wave", "gun"}. Straight from GameState, so it is always true.
func get_forecast(night: int) -> Dictionary:
	var waves := GameState.get_wave_count(night)
	var blue := GameState.get_blue_village_level()
	var biggest := 0
	for w in range(1, waves + 1):
		biggest = maxi(biggest, GameState.get_wave_size(night, w, blue))
	return {
		"night": night,
		"blood_moon": GameState.is_blood_moon_night(night),
		"final": GameState.is_final_night(night),
		"waves": waves,
		"biggest_wave": biggest,
		"gun": night >= GameState.get_neighbor_gun_from_night(),
	}


# --- The market (the numbers are GameState's) -----------------------------------------------

## -1 poor, 0 normal, 1 good: how `day`'s market compares with a normal day.
func get_market_mood(day: int = -1) -> int:
	var factor := GameState.get_market_factor(day)
	if factor >= GameConfig.MARKET_GOOD_FACTOR:
		return 1
	return -1 if factor <= GameConfig.MARKET_POOR_FACTOR else 0


## The quest board has something new: unread offers, or a delivery you can hand in.
func has_news() -> bool:
	for q: Dictionary in get_active():
		if can_deliver(q):
			return true
	return int(peek().get("seen_day", 0)) != GameState.day_number and not get_offers().is_empty() and can_accept()


func mark_board_seen() -> void:
	state()["seen_day"] = GameState.day_number
