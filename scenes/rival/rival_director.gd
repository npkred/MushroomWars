class_name RivalDirector
extends Node2D
## v0.10 [RIVAL] (Main/Rival): the neighbor's purse and the timing of his night schemes.
## HOW a scheme plays out is in his "Schemes" child (neighbor_schemes.gd); the numbers
## are in GameConfig "[RIVAL]", the math in GameState (get_rival_*(), rival_*()).
##
## HIS PURSE (GameState.get_extra(&"rival")): pocket money at nightfall, coins for the
## blooms he picks on his own plot, for flowers his side steals from you
## (Events.crop_stolen) and for damage done to you and your Town Hall at night, capped
## per night. A knock-out at night (and looting his chest) costs him a share. At dawn he
## buys up to GameState.get_rival_buys_per_dawn() upgrades in a fixed order
## (GameState.get_rival_next_purchase()): Events.rival_upgrade_bought, a message a moment
## later, and his notice board next to his house (rival_notice.gd -> the ledger popup,
## rival_ledger.gd) lists everything he owns.
##
## SCHEMES, at night, while he is his plain AI self:
##   trample  GameState.get_neighbor_trample_trips() trips at RIVAL_TRAMPLE_AT of the
##            night, when he is not busy with you (one warning message per trip);
##   doors    you go into your house / the shop / his house: he comes after you at once if
##            he saw you go in (he was chasing you, or stood near that door), else after
##            GameState.get_neighbor_hide_patience() seconds. While a menu is open he
##            waits at the door (NeighborSchemes.hold_door);
##   ambush   with GameState.get_ambush_chance() he slips into his own house at dusk and
##            hides (a message, and his door's prompt says it is too quiet in there);
##   thugs    the Hired Thugs he bought show up next to his home at nightfall (summoned
##            minions: no respawn, gone at dawn).
##
## Off in scripted runs (while Arcade.paused) unless enabled_override is 1: the purse
## does not fill, he buys nothing and starts no scheme. Tests may still start a scheme
## by hand (neighbor.schemes.start_trample() ...). Schemes are also off while the
## tutorial runs, as MEGA BLUE, and while player 2 drives him (versus).

const LEDGER := preload("res://scenes/rival/rival_ledger.gd")
const NOTICE := preload("res://scenes/rival/rival_notice.gd")
const HELPER_SCENE := preload("res://scenes/characters/helper/helper.tscn")
## Rooms he follows you into (other streams' rooms stay safe).
const FOLLOW_ROOMS: Array[StringName] = [&"RedHouseInterior", &"ShopInterior", &"BlueHouseInterior"]
const HIS_ROOM := &"BlueHouseInterior"
const HIS_DOOR := &"BlueHouseDoor"
const PURSE_COLOR := Color(0.62, 0.82, 1.0)
## Thugs get helper indexes from here on (names and posts differ from the camp's minions).
const THUG_INDEX := 40

## -1 = auto (off while Arcade.paused: scripted runs), 0 = off, 1 = on.
var enabled_override: int = -1
## Tests / shots: tonight's ambush chance (-1 = GameState.get_ambush_chance()).
var ambush_chance_override: float = -1.0
## Tests / shots: seconds between dawn and the shopping message (-1 = the config's).
var announce_delay_override: float = -1.0
var ledger: RivalLedger = null
var notice: Area2D = null
var thugs: Array[Node] = []
## The last dawn message about his shopping (tests, shots).
var last_announcement: String = ""
## Trample trips still to come tonight, and whether an ambush is still to be set up.
var trample_trips_left: int = 0
var ambush_planned: bool = false

var _rng := RandomNumberGenerator.new()
var _neighbor: Neighbor = null
var _trample_times: Array[float] = []
var _hide_time: float = 0.0
var _saw_enter: bool = false
var _chase_memory: float = 0.0
var _menu_open: bool = false
var _house_hp: int = -1
var _chest_was_looted: bool = false
var _lurk_door: Door = null
var _told_board: bool = false


func _ready() -> void:
	add_to_group("rival_director")
	_rng.randomize()
	Events.night_started.connect(_on_night_started)
	Events.day_started.connect(_on_day_started)
	Events.crop_stolen.connect(_on_crop_stolen)
	Events.player_hurt.connect(_on_player_hurt)
	Events.house_health_changed.connect(_on_house_health_changed)
	Events.neighbor_knocked_out.connect(_on_neighbor_knocked_out)
	Events.area_changed.connect(_on_area_changed)
	Events.menu_visibility_changed.connect(func(open: bool) -> void: _menu_open = open)
	Events.rival_scheme.connect(_on_rival_scheme)
	ledger = LEDGER.new()
	ledger.name = "Ledger"
	add_child(ledger)
	_make_notice.call_deferred()


func _exit_tree() -> void:
	_clear_lurk_hint()


# --- API ---------------------------------------------------------------------------------

func is_enabled() -> bool:
	if enabled_override >= 0:
		return enabled_override == 1
	return not Arcade.paused


func get_neighbor() -> Neighbor:
	if not is_instance_valid(_neighbor):
		_neighbor = null
		var world := _world()
		if world != null:
			_neighbor = world.get_node_or_null("Neighbor") as Neighbor
	return _neighbor


## He spends his coins: up to GameState.get_rival_buys_per_dawn() upgrades. Returns what
## he bought (ids, in order).
func go_shopping() -> Array[StringName]:
	var bought: Array[StringName] = []
	for i in GameState.get_rival_buys_per_dawn():
		var id := GameState.get_rival_next_purchase()
		if id == &"" or not GameState.rival_buy(id):
			break
		bought.append(id)
		Events.rival_upgrade_bought.emit(id, GameState.get_rival_level(id))
	return bought


## The dawn message for a shopping trip, e.g. "The neighbor went shopping: Thick Cap (+8% health)".
func describe_purchases(bought: Array[StringName]) -> String:
	var parts: Array[String] = []
	# Two levels of one thing in one trip (BRUTAL): name each level.
	var seen: Dictionary = {}
	for i in range(bought.size() - 1, -1, -1):
		var id := bought[i]
		var level := GameState.get_rival_level(id) - int(seen.get(id, 0))
		seen[id] = int(seen.get(id, 0)) + 1
		parts.push_front(tr("%s (%s)") % [tr(GameState.get_rival_upgrade_name(id, level)), tr(GameState.get_rival_upgrade_text(id, level))])
	return tr("The neighbor went shopping: %s") % ", ".join(parts)


# --- Night ---------------------------------------------------------------------------------

func _on_night_started(_day: int) -> void:
	_trample_times.clear()
	trample_trips_left = 0
	ambush_planned = false
	_hide_time = 0.0
	_saw_enter = false
	_chase_memory = 0.0
	_chest_was_looted = _chest_looted()
	_clear_lurk_hint()
	if not is_enabled():
		return
	if not TimeManager.resuming:
		GameState.rival_earn(float(GameState.get_rival_allowance()), &"pocket")
	_plan_night()
	_spawn_thugs.call_deferred()


## Tonight's schemes: when the trample trips may start, and whether he lies in wait.
func _plan_night() -> void:
	if _tutorial_active():
		return
	var trips := mini(GameState.get_neighbor_trample_trips(), GameConfig.RIVAL_TRAMPLE_AT.size())
	for i in trips:
		_trample_times.append(GameConfig.RIVAL_TRAMPLE_AT[i])
	trample_trips_left = _trample_times.size()
	var chance := ambush_chance_override if ambush_chance_override >= 0.0 else GameState.get_ambush_chance()
	ambush_planned = chance > 0.0 and _rng.randf() < chance


func _physics_process(delta: float) -> void:
	if not TimeManager.is_night() or GameState.is_game_over:
		return
	var neighbor := get_neighbor()
	if neighbor == null or neighbor.schemes == null:
		return
	var schemes := neighbor.schemes
	if neighbor.is_piloted():
		if schemes.is_busy():
			schemes.cancel()  # versus: player 2 took over mid-scheme
		return
	if not is_enabled() or neighbor.boss != null or neighbor.is_knocked_out() or _tutorial_active():
		return
	schemes.hold_door = _menu_open
	var chasing_you: bool = neighbor.state == Neighbor.State.CHASE_PLAYER \
		and (neighbor._chase_target == null or neighbor._chase_target.is_in_group("player"))
	_chase_memory = 1.0 if chasing_you else maxf(0.0, _chase_memory - delta)
	_chest_step()
	var player := get_tree().get_first_node_in_group("player") as Player
	if player == null:
		return
	if ambush_planned:
		_try_ambush(neighbor, player)
	elif player.current_interior != null:
		_follow_step(neighbor, player, delta)
	else:
		_hide_time = 0.0
		_saw_enter = false
		_trample_step(neighbor)


func _night_fraction() -> float:
	return 1.0 - TimeManager.time_left / maxf(1.0, TimeManager.get_phase_length())


## A trample trip starts when its time has come and he is not busy with you.
func _trample_step(neighbor: Neighbor) -> void:
	if _trample_times.is_empty() or _night_fraction() < _trample_times[0]:
		return
	if neighbor.state not in [Neighbor.State.MARCH, Neighbor.State.ATTACK_HOUSE] or not neighbor.schemes.can_start():
		return
	_trample_times.pop_front()
	trample_trips_left = _trample_times.size()
	if neighbor.schemes.start_trample():
		Events.show_message.emit("The neighbor is going for your flowers! Hit him to stop the stomping!")


## You are in a room: he comes after you (at once if he saw you go in).
func _follow_step(neighbor: Neighbor, player: Player, delta: float) -> void:
	var room := player.current_interior
	if not FOLLOW_ROOMS.has(room.name):
		return
	var schemes := neighbor.schemes
	if neighbor.current_interior == room or schemes.is_hidden() or schemes.is_busy():
		return  # in there already, lying in wait, or on his way (or stomping your flowers)
	_hide_time += delta
	if not _saw_enter and _hide_time < GameState.get_neighbor_hide_patience():
		return
	var knock := GameConfig.RIVAL_DOOR_KNOCK_HOME_SEC if room.name == HIS_ROOM else GameConfig.RIVAL_DOOR_KNOCK_SEC
	schemes.follow_into(room, knock)


func _on_area_changed(interior: Node) -> void:
	_hide_time = 0.0
	_saw_enter = false
	var room := interior as Interior
	var neighbor := get_neighbor()
	if room == null or neighbor == null or not TimeManager.is_night():
		return
	var near := neighbor.current_interior == null and neighbor.visible \
		and neighbor.global_position.distance_to(room.get_exit_position()) <= GameConfig.RIVAL_DOOR_NOTICE_RANGE
	_saw_enter = _chase_memory > 0.0 or near


## At dusk he heads home to hide (only early in the night, and not while you watch from inside).
func _try_ambush(neighbor: Neighbor, player: Player) -> void:
	var room := _room(HIS_ROOM)
	if room == null or player.current_interior == room or _night_fraction() > 0.25:
		ambush_planned = false
		return
	if neighbor.schemes.start_lurk(room, GameConfig.RIVAL_AMBUSH_WAIT * TimeManager.get_phase_length()):
		ambush_planned = false


func _on_rival_scheme(kind: StringName, _world_position: Vector2) -> void:
	match kind:
		&"lurk":
			Events.show_message.emit("The neighbor slipped into his own house. It's very quiet in there...")
			_lurk_door = _world().get_node_or_null(String(HIS_DOOR)) as Door if _world() != null else null
			if _lurk_door != null:
				_lurk_door.prompt_override = "[E] Sneak inside  -  it's too quiet in there..."
		&"lurk_over", &"ambush":
			_clear_lurk_hint()
		&"farm_harvest":
			if is_enabled():
				GameState.rival_earn(float(GameConfig.FLOWERS_PER_SPOT * GameConfig.RIVAL_COINS_PER_FARM_FLOWER), &"farm")


func _clear_lurk_hint() -> void:
	if is_instance_valid(_lurk_door):
		_lurk_door.prompt_override = ""
	_lurk_door = null


# --- Thugs -----------------------------------------------------------------------------------

func _spawn_thugs() -> void:
	var neighbor := get_neighbor()
	var world := _world()
	for old in thugs:
		if is_instance_valid(old):
			old.queue_free()
	thugs.clear()
	if neighbor == null or world == null or not TimeManager.is_night():
		return
	var count := mini(GameState.get_rival_thugs(), GameConfig.RIVAL_THUG_OFFSETS.size())
	var area := GameConfig.WALK_AREA
	for i in count:
		var spot := (neighbor.home_position + GameConfig.RIVAL_THUG_OFFSETS[i]).clamp(area.position, area.end)
		var thug := HELPER_SCENE.instantiate() as Helper
		thug.setup(GameConfig.Team.BLUE, GameConfig.HelperJob.MINION, spot, THUG_INDEX + i)
		thug.summoned = true
		world.add_child(thug)
		thugs.append(thug)
		Fx.burst(world, spot + Vector2(0, -16), &"poof", Color(0.6, 0.7, 1.0), 0.8)
		Events.helper_hired.emit(GameConfig.Team.BLUE, GameConfig.HelperJob.MINION)
	if count > 0:
		Events.sfx_cue.emit(&"rival_thugs", neighbor.home_position)
		Events.rival_scheme.emit(&"thugs", neighbor.home_position)


# --- His purse -------------------------------------------------------------------------------

func _on_crop_stolen(_world_position: Vector2, team: int, amount: int) -> void:
	if team == GameConfig.Team.RED and is_enabled():
		GameState.rival_earn(float(amount * GameConfig.RIVAL_COINS_PER_STOLEN_FLOWER), &"stolen")


func _on_player_hurt(amount: int) -> void:
	if is_enabled() and TimeManager.is_night():
		GameState.rival_earn(amount * GameConfig.RIVAL_COINS_PER_DAMAGE, &"damage")


func _on_house_health_changed(team: int, current: int, _maximum: int) -> void:
	if team != GameConfig.Team.RED:
		return
	if _house_hp >= 0 and current < _house_hp and is_enabled() and TimeManager.is_night():
		GameState.rival_earn((_house_hp - current) * GameConfig.RIVAL_COINS_PER_DAMAGE, &"damage")
	_house_hp = current


func _on_neighbor_knocked_out() -> void:
	_clear_lurk_hint()
	if not is_enabled() or not TimeManager.is_night():
		return
	var neighbor := get_neighbor()
	var lost := GameState.rival_lose_share(GameConfig.RIVAL_KO_LOSS)
	if lost > 0 and neighbor != null:
		_purse_lost(neighbor.get_parent(), neighbor.global_position, lost)


## Looting the chest in his house costs him a share of his purse too (once a night).
func _chest_step() -> void:
	var looted := _chest_looted()
	if looted and not _chest_was_looted:
		var room := _room(HIS_ROOM)
		var lost := GameState.rival_lose_share(GameConfig.RIVAL_CHEST_LOSS)
		if lost > 0 and room != null:
			_purse_lost(room, (room.get_node("Chest") as Node2D).global_position, lost)
	_chest_was_looted = looted


func _chest_looted() -> bool:
	var room := _room(HIS_ROOM)
	var chest := room.get_node_or_null("Chest") if room != null else null
	return chest != null and chest.get("looted") == true


func _purse_lost(parent: Node, at: Vector2, lost: int) -> void:
	Fx.float_text(parent, at + Vector2(0, 34), tr("His purse: -%d") % lost, PURSE_COLOR)
	Events.rival_scheme.emit(&"purse_lost", at)


# --- Dawn: he goes shopping ----------------------------------------------------------------------

func _on_day_started(day: int) -> void:
	_clear_lurk_hint()
	_trample_times.clear()
	trample_trips_left = 0
	ambush_planned = false
	thugs.clear()  # summoned minions leave on their own at dawn
	if TimeManager.resuming or not is_enabled():
		return
	GameState.rival_close_night()
	if day < GameConfig.RIVAL_SHOP_FROM_DAY or GameState.is_game_over:
		return
	var bought := go_shopping()
	if not bought.is_empty():
		_announce(bought)


func _announce(bought: Array[StringName]) -> void:
	last_announcement = describe_purchases(bought)
	var text := last_announcement
	var delay := announce_delay_override if announce_delay_override >= 0.0 else GameConfig.RIVAL_ANNOUNCE_DELAY_SEC
	if delay > 0.0:
		await Fx.node_timer(self, delay)
	Events.show_message.emit(text)
	Events.sfx_cue.emit(&"rival_bought", Vector2.ZERO)
	if not _told_board:
		_told_board = true
		Events.show_message.emit("His notice board next to his house lists everything he owns.")


# --- Helpers --------------------------------------------------------------------------------------

func _world() -> Node:
	var main := get_parent()
	return main.get_node_or_null("Overworld/YSort") if main != null else null


func _room(room_name: StringName) -> Interior:
	var world := _world()
	return world.get_node_or_null(String(room_name)) as Interior if world != null else null


func _tutorial_active() -> bool:
	var tutorial := get_tree().get_first_node_in_group("tutorial")
	return tutorial != null and tutorial.has_method("is_active") and tutorial.call("is_active") == true


## His notice board (the ledger), next to his house.
func _make_notice() -> void:
	var world := _world()
	if world == null or notice != null:
		return
	notice = NOTICE.new()
	notice.name = "RivalNotice"
	notice.set("ledger", ledger)
	world.add_child(notice)
	notice.global_position = GameConfig.RIVAL_NOTICE_POS
