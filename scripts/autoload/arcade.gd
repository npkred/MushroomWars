extends Node
## Arcade layer (autoload name: Arcade), v0.6: score + multiplier, XP + levels,
## level-up perks, timed buffs, callouts, the global high score, and the STAT
## MODIFIER registry that GameState's "Derived stats" run every number through.
##
## Contract (other code relies on these; keep the signatures):
##   modify(base, stat) -> float     (base + adds) * mults, from perks + buffs
##   add_score(points, world_position, reason)
##   add_xp(amount)
##   add_perk(id) / choose_perk(id) / perk_count(id) / has_perk(id)
##   add_buff(id, mods, seconds) / has_buff(id)
##   reset(), to_save_dict(), from_save_dict()
##   paused: true = ignore gameplay events (tests); modifiers still work.
##
## How a run scores (all numbers: GameConfig, "[B1 ARCADE]"):
##   * Gameplay only reports what happened on the Events bus; the Arcade turns
##     it into SCORE (x the multiplier), XP and callouts. Farming counts as
##     yours when you did it (the player was busy with that action) or one of
##     your perks did it (credit_next_action); helpers' farm work scores a
##     little, no XP.
##   * MULTIPLIER x1..x8: every scoring action adds "heat" (hits, crits, KOs,
##     multi-KOs, combo milestones, farming streaks, dodges, untouchable
##     streaks at night). After MULT_IDLE_SEC without heat it drains. Getting
##     hurt halves the bonus, getting knocked out resets it to x1.
##   * XP fills levels (XP_BASE * XP_GROWTH^(level-1)). Each level-up shouts
##     "LEVEL UP!" and queues a perk pick: the Arcade rolls PERK_CHOICES cards
##     (weighted by rarity, maxed perks skipped) and asks the overlay with
##     Events.perk_choice_requested; the overlay pauses the game and calls
##     choose_perk(id). More level-ups wait their turn (pending_perks).
##   * Special perk effects (explosions, lifesteal, auras...) live in the
##     PerkEffects child node (data/perks/perk_effects.gd).
##   * Records (high score, best level, best day) are GLOBAL, in
##     GameConfig.ARCADE_RECORDS_PATH, written at dawn, on save and at game
##     over. Events.game_over -> Events.game_results_ready(results).
##
## Scripted runs (tests, screenshot tours: the main loop has a script) never
## touch the records file (persist) and don't pop perk cards (offer_perks).

## Every stat a perk or buff may change. GameState applies them:
const STATS: Array[StringName] = [
	&"damage", &"crit_chance", &"crit_damage", &"attack_cooldown", &"move_speed",
	&"max_hp", &"dodge_cooldown", &"knockback", &"growth", &"golden_chance",
	&"magnet_radius",
]
## Stats the Arcade applies itself (perk "mods" can use them too):
## score_gain (x score), xp_gain (x XP), mult_gain (x multiplier heat).
const ARCADE_STATS: Array[StringName] = [&"score_gain", &"xp_gain", &"mult_gain"]

## Keys of the global records file (the title screen reads them).
const RECORD_KEYS: Array[String] = ["high_score", "best_level", "best_day"]

## Callout styles (Events.callout) from least to most important: a callout
## only interrupts a fresh one if it is more important.
const CALLOUT_PRIORITY := {&"hit": 0, &"crit": 1, &"ko": 2, &"troll": 2, &"epic": 3}

const CRIT_TEXTS: Array[String] = ["CRIT!", "SPLAT!", "BONK!", "WHAM!", "KAPOW!", "CRUNCH!", "BOOM!"]
const DODGE_TEXTS: Array[String] = ["NOPE!", "MISSED ME!", "TOO SLOW!", "NICE TRY", "WHOOSH!"]
const MINION_KO_TEXTS: Array = [["SPLAT!", &"ko"], ["SQUISHED!", &"ko"], ["POP!", &"ko"], ["BYE BYE!", &"troll"], ["YOINK!", &"troll"]]
const NEIGHBOR_KO_TEXTS: Array = [["BONKED!", &"ko"], ["SQUASHED!", &"ko"], ["K.O.!", &"ko"], ["GET OFF MY LAWN!", &"troll"], ["STAY DOWN!", &"troll"], ["SIT DOWN!", &"ko"]]
const MULTI_KO_TEXTS: Array[String] = ["", "", "DOUBLE KO!", "TRIPLE KO!", "MEGA KO!", "SPORE STORM!"]
const RAID_TEXTS: Array[String] = ["RAIDED!", "HOME WRECKED!", "HOUSE PARTY!", "KNOCK KNOCK!", "FLATTENED!"]
const FAIL_TEXTS: Array[String] = ["OOF!", "WHOOPS!", "FACEPLANT!", "OUCH!", "TRY AGAIN!"]
const GOLDEN_TEXTS: Array[String] = ["BLING!", "JACKPOT!", "$$$", "SHINY!"]
const MULT_MILESTONE_TEXTS: Array[String] = ["ON FIRE!", "UNSTOPPABLE!", "SPORE-TACULAR!"]

var score: int = 0
var multiplier: float = 1.0
var xp: int = 0
var level: int = 1
## Picked perk ids, in order (an id appears once per stack).
var perks: Array[StringName] = []
## true = don't react to gameplay events (tests). Direct calls still work.
var paused: bool = false
## false = never read or write the records file (tests).
var persist: bool = true
## false = level-ups don't ask for perk cards (scripted runs).
var offer_perks: bool = true
## v0.13: GameConfig.CALM_SCREEN in the real game (scripted runs keep the loud look their tests check).
var calm: bool = false

## Global records {high_score, best_level, best_day} (all runs).
var records: Dictionary = {}
## This run: enemies YOU knocked out, best multiplier.
var kos: int = 0
var best_multiplier: float = 1.0
## Level-ups still waiting for a perk pick, and the cards on offer right now.
var pending_perks: int = 0
var current_offer: Array = []
## The high score when this run began (beating it = new high score).
var record_at_start: int = 0

## id -> {"mods": {stat: [add, mult]}, "left": seconds}
var _buffs: Dictionary = {}
## Untimed modifiers switched on and off by perk effects (Berserker...).
var _states: Dictionary = {}
## stat -> [add, mult], recomputed from perks + buffs + states.
var _mods: Dictionary = {}

## Game seconds (stops while the tree is paused).
var _clock: float = 0.0
## Seconds since the multiplier last got heat.
var _idle: float = 0.0
## Seconds of night fighting without getting hurt.
var _unhurt: float = 0.0
var _mult_milestone: int = 0
var _last_ko_time: float = -100.0
var _multi_ko: int = 0
## Enemy instance id -> _clock of your last hit (KO credit).
var _credit: Dictionary = {}
var _own_action_frame: int = -1
var _own_action_pos: Vector2 = Vector2.INF
var _last_callout_time: float = -100.0
var _last_callout_priority: int = -1
var _small_callout_time: float = -100.0
var _shouted_high_score: bool = false
var _effects: Node


func _ready() -> void:
	var scripted := _is_scripted_run()
	persist = not scripted
	offer_perks = not scripted and GameConfig.PERK_CARDS
	calm = GameConfig.CALM_SCREEN and not scripted
	_load_records()
	_effects = PerkEffects.new()
	_effects.name = "PerkEffects"
	add_child(_effects)
	Events.progress_made.connect(_on_progress_made)
	Events.player_hit_landed.connect(_on_player_hit_landed)
	Events.player_hurt.connect(_on_player_hurt)
	Events.player_knocked_out.connect(_on_player_knocked_out)
	Events.enemy_knocked_out.connect(_on_enemy_knocked_out)
	Events.house_destroyed.connect(_on_house_destroyed)
	Events.combo_changed.connect(_on_combo_changed)
	Events.goal_completed.connect(_on_goal_completed)
	Events.goals_swept.connect(_on_goals_swept)
	Events.night_report_ready.connect(_on_night_report)
	Events.boss_defeated.connect(_on_boss_defeated)
	Events.powerup_collected.connect(_on_powerup_collected)
	Events.day_started.connect(_on_day_started)
	Events.game_saved.connect(save_records)
	Events.game_over.connect(_on_game_over)
	reset()


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST:
		save_records()


func _process(delta: float) -> void:
	if get_tree().paused:
		return
	_clock += delta
	_tick_buffs(delta)
	if not paused:
		_tick_multiplier(delta)
	if pending_perks > 0 and current_offer.is_empty():
		_try_offer()


## Brand-new run.
func reset() -> void:
	score = 0
	multiplier = 1.0
	xp = 0
	level = 1
	perks = []
	kos = 0
	best_multiplier = 1.0
	pending_perks = 0
	current_offer = []
	record_at_start = int(records.get("high_score", 0))
	_buffs = {}
	_states = {}
	_idle = 0.0
	_unhurt = 0.0
	_mult_milestone = 0
	_last_ko_time = -100.0
	_multi_ko = 0
	_credit = {}
	_last_callout_time = -100.0
	_last_callout_priority = -1
	_small_callout_time = -100.0
	_shouted_high_score = false
	_rebuild_mods()


## True when a test or screenshot script drives the game (`godot -s script`).
static func _is_scripted_run() -> bool:
	var loop := Engine.get_main_loop()
	return loop != null and loop.get_script() != null


# --- Stat modifiers (CONTRACT) -------------------------------------------------

## (base + sum of adds) * product of mults for `stat`, from perks and buffs.
func modify(base: float, stat: StringName) -> float:
	var m: Array = _mods.get(stat, [0.0, 1.0])
	return (base + m[0]) * m[1]


func _rebuild_mods() -> void:
	_mods = {}
	for id in perks:
		_stack_mods(PerkCatalog.get_perk(id).get("mods", {}))
	for id in _buffs:
		_stack_mods(_buffs[id].mods)
	for id in _states:
		_stack_mods(_states[id])
	Events.stats_changed.emit()


func _stack_mods(mods: Dictionary) -> void:
	for stat in mods:
		var m: Array = _mods.get(stat, [0.0, 1.0])
		_mods[stat] = [m[0] + float(mods[stat][0]), m[1] * float(mods[stat][1])]


## Switches an untimed modifier on (mods) or off (empty mods). For perk
## effects that depend on a condition (Berserker below 40% HP).
func set_state_mods(id: StringName, mods: Dictionary) -> void:
	if mods.is_empty():
		if not _states.has(id):
			return
		_states.erase(id)
	else:
		if _states.get(id) == mods:
			return
		_states[id] = mods
	_rebuild_mods()


func has_state(id: StringName) -> bool:
	return _states.has(id)


# --- Score / XP ----------------------------------------------------------------

## Adds `points` x multiplier x score perks. A world position makes a
## floating score pop there (Events.score_popped).
func add_score(points: int, world_position: Vector2 = Vector2.INF, reason: StringName = &"") -> void:
	if points <= 0:
		return
	var gained := roundi(points * multiplier * modify(1.0, &"score_gain"))
	score += gained
	Events.score_changed.emit(score, multiplier)
	if world_position != Vector2.INF and not calm:
		Events.score_popped.emit(gained, world_position, reason)
	if not _shouted_high_score and record_at_start > 0 and score > record_at_start:
		_shouted_high_score = true
		shout("NEW HIGH SCORE!", &"epic")
	if score > int(records.get("high_score", 0)):
		records.high_score = score


func get_xp_to_next() -> int:
	return roundi(GameConfig.XP_BASE * pow(GameConfig.XP_GROWTH, level - 1))


## XP (x the xp_gain mods). Fills levels; a level-up heals + pays coins (or queues a perk pick if PERK_CARDS).
func add_xp(amount: int) -> void:
	if amount <= 0:
		return
	xp += roundi(amount * modify(1.0, &"xp_gain"))
	while xp >= get_xp_to_next():
		xp -= get_xp_to_next()
		level += 1
		Events.level_up.emit(level)
		_on_level_up()
	Events.xp_changed.emit(xp, get_xp_to_next(), level)


func _on_level_up() -> void:
	if int(records.get("best_level", 1)) < level:
		records.best_level = level
	if paused:
		return
	shout("LEVEL UP!", &"epic")
	if offer_perks:
		pending_perks += 1
		_try_offer.call_deferred()
	else:
		_level_up_reward()


## The plain level-up reward (perk cards off): a full heal and a few coins.
func _level_up_reward() -> void:
	var coins := GameConfig.LEVEL_UP_COINS * level
	GameState.add_coins(coins)
	var player := _player()
	if player and player.get("health") and not player.health.is_dead():
		player.health.heal(player.health.max_health)
	if player:
		Fx.float_text(player.get_parent(), _player_pos() + Vector2(0, -60), tr("+%d coins") % coins, Color(1, 0.86, 0.3))


## Score + XP + multiplier heat for one thing you did, in that order (the
## points use the multiplier from before the heat).
func _gain(points: int, xp_amount: int, heat: float, world_position: Vector2, reason: StringName) -> void:
	add_score(points, world_position, reason)
	add_xp(xp_amount)
	add_heat(heat)


# --- Multiplier --------------------------------------------------------------

## Builds the multiplier (x mult_gain perks) and restarts its idle timer.
func add_heat(amount: float) -> void:
	_idle = 0.0
	if amount <= 0.0:
		return
	_set_multiplier(multiplier + amount * modify(1.0, &"mult_gain"))
	best_multiplier = maxf(best_multiplier, multiplier)
	while _mult_milestone < GameConfig.MULT_MILESTONES.size() \
			and multiplier >= float(GameConfig.MULT_MILESTONES[_mult_milestone]):
		shout(MULT_MILESTONE_TEXTS[mini(_mult_milestone, MULT_MILESTONE_TEXTS.size() - 1)], &"epic")
		_mult_milestone += 1


## The lowest the multiplier can go (Clout perk raises it).
func get_multiplier_floor() -> float:
	return 1.0 + GameConfig.CLOUT_FLOOR_PER_STACK * perk_count(&"clout")


## Seconds of no heat before the multiplier starts to drain.
func get_multiplier_idle_limit() -> float:
	return GameConfig.MULT_IDLE_SEC + GameConfig.HYPE_IDLE_BONUS_SEC * perk_count(&"hype_man")


## 1 = just got heat, 0 = draining now (for the UI ring).
func get_multiplier_hold() -> float:
	if multiplier <= get_multiplier_floor():
		return 0.0
	return clampf(1.0 - _idle / get_multiplier_idle_limit(), 0.0, 1.0)


func _set_multiplier(value: float, announce: bool = true) -> void:
	var before := multiplier
	multiplier = clampf(value, get_multiplier_floor(), GameConfig.MULT_MAX)
	# Fell well below a milestone: climbing back past it shouts again.
	while _mult_milestone > 0 and multiplier < float(GameConfig.MULT_MILESTONES[_mult_milestone - 1]) - 1.0:
		_mult_milestone -= 1
	if announce and not is_equal_approx(before, multiplier):
		Events.score_changed.emit(score, multiplier)


func _tick_multiplier(delta: float) -> void:
	_idle += delta
	var limit := get_multiplier_idle_limit()
	var floor_value := get_multiplier_floor()
	if multiplier < floor_value:
		_set_multiplier(floor_value)
	if _idle > limit and multiplier > floor_value:
		var rate := GameConfig.MULT_DECAY_PER_SEC * (1.0 + (multiplier - 1.0) * GameConfig.MULT_DECAY_HIGH_BONUS)
		rate *= pow(GameConfig.HYPE_DECAY_MULT, perk_count(&"hype_man"))
		var before_step := floori(multiplier * 2.0)
		_set_multiplier(multiplier - rate * delta, false)
		# Tell listeners at every half step (and at the bottom), not every frame.
		if floori(multiplier * 2.0) != before_step or multiplier <= floor_value:
			Events.score_changed.emit(score, multiplier)
	# Untouchable: fighting at night without getting hurt.
	if TimeManager.is_night() and _idle < limit and _player() != null:
		_unhurt += delta
		if _unhurt >= GameConfig.UNTOUCHABLE_SEC:
			_unhurt = 0.0
			add_score(GameConfig.SCORE_UNTOUCHABLE, _player_pos(), &"untouchable")
			add_heat(GameConfig.MULT_PER_UNTOUCHABLE)
			shout("UNTOUCHABLE!", &"epic")


# --- Callouts ------------------------------------------------------------------

## Big comic callout (Events.callout), rate-limited so it never spams: within
## CALLOUT_GAP_SEC of the last one only a MORE important style gets through;
## small chatter (crits, dodges) at most every CALLOUT_SMALL_COOLDOWN_SEC.
## Returns true if it was shown.
func shout(text: String, style: StringName, small: bool = false) -> bool:
	if calm and style != &"epic":
		return false
	var now := Time.get_ticks_msec() / 1000.0
	var priority: int = CALLOUT_PRIORITY.get(style, 1)
	if small and now - _small_callout_time < GameConfig.CALLOUT_SMALL_COOLDOWN_SEC:
		return false
	if now - _last_callout_time < GameConfig.CALLOUT_GAP_SEC and priority <= _last_callout_priority:
		return false
	_last_callout_time = now
	_last_callout_priority = priority
	if small:
		_small_callout_time = now
	Events.callout.emit(text, style)
	return true


## Lets the next callout through no matter what (tests, big moments).
func reset_callout_limit() -> void:
	_last_callout_time = -100.0
	_last_callout_priority = -1
	_small_callout_time = -100.0


# --- Reacting to gameplay ----------------------------------------------------

func _player() -> Node2D:
	return get_tree().get_first_node_in_group("player") as Node2D


func _player_pos() -> Vector2:
	var player := _player()
	return player.global_position + Vector2(0, -64) if player else Vector2.INF


## The next farm action (this frame) was done by you / your perk at `pos`.
func credit_next_action(world_position: Vector2) -> void:
	_own_action_frame = Engine.get_process_frames()
	_own_action_pos = world_position


## Your hit (or perk) touched this enemy: its KO counts as yours for a while.
func credit(enemy: Node) -> void:
	if is_instance_valid(enemy):
		_credit[enemy.get_instance_id()] = _clock


func _is_credited(enemy: Node) -> bool:
	if not is_instance_valid(enemy):
		return true
	return _clock - float(_credit.get(enemy.get_instance_id(), -100.0)) <= GameConfig.KO_CREDIT_SEC


func _on_progress_made(kind: StringName, amount: int) -> void:
	if paused:
		return
	match kind:
		&"plant", &"water", &"harvest", &"wood", &"golden":
			if _own_action_frame == Engine.get_process_frames():
				_own_action_frame = -1  # credit covers one action only
				_score_farm(kind, amount, true, _own_action_pos + Vector2(0, -40))
			else:
				# The player starts the action animation right after reporting
				# it, so look at the end of the frame who did it.
				_score_farm_deferred.call_deferred(kind, amount)
		&"steal":
			_gain(GameConfig.SCORE_STEAL_PER_FLOWER * amount, GameConfig.XP_STEAL_PER_FLOWER * amount,
				GameConfig.MULT_PER_FARM * 2.0, _player_pos(), &"steal")
		&"sell":
			_gain(GameConfig.SCORE_SELL_PER_COIN * amount, maxi(1, amount / GameConfig.XP_SELL_COINS_PER_XP),
				GameConfig.MULT_PER_SELL, _player_pos(), &"sell")
		&"dodge":
			_gain(GameConfig.SCORE_DODGE, GameConfig.XP_DODGE, GameConfig.MULT_PER_DODGE, _player_pos(), &"dodge")
			shout(DODGE_TEXTS.pick_random(), &"hit", true)


func _score_farm_deferred(kind: StringName, amount: int) -> void:
	var player := _player()
	var mine: bool = player != null and player.has_method("is_busy") and player.is_busy()
	_score_farm(kind, amount, mine, _player_pos())


func _score_farm(kind: StringName, amount: int, mine: bool, pos: Vector2) -> void:
	var points := 0
	var xp_amount := 0
	var heat := GameConfig.MULT_PER_FARM
	match kind:
		&"plant":
			points = GameConfig.SCORE_PLANT * amount
			xp_amount = GameConfig.XP_PLANT * amount
		&"water":
			points = GameConfig.SCORE_WATER * amount
			xp_amount = GameConfig.XP_WATER * amount
		&"harvest":
			points = GameConfig.SCORE_HARVEST_PER_FLOWER * amount
			xp_amount = GameConfig.XP_HARVEST_PER_FLOWER * amount
		&"wood":
			points = GameConfig.SCORE_WOOD_PER_PIECE * amount
			xp_amount = GameConfig.XP_WOOD_PER_PIECE * amount
		&"golden":
			points = GameConfig.SCORE_GOLDEN
			xp_amount = GameConfig.XP_GOLDEN
			heat = GameConfig.MULT_PER_GOLDEN
			mine = true
			shout(GOLDEN_TEXTS.pick_random(), &"crit")
	if mine:
		_gain(points, xp_amount, heat, pos, kind)
	else:
		add_score(roundi(points * GameConfig.SCORE_HELPER_FRACTION))


func _on_player_hit_landed(target: Node, damage: int, crit: bool) -> void:
	if paused or damage <= 0:
		return
	var pos := _player_pos()
	if is_instance_valid(target) and target is Node2D:
		var height := -110.0 if target.is_in_group("blue_house") else -70.0
		pos = (target as Node2D).global_position + Vector2(0, height)
		if target.is_in_group("enemy"):
			credit(target)
	var points := damage * GameConfig.SCORE_PER_DAMAGE * (GameConfig.SCORE_CRIT_MULT if crit else 1)
	var xp_amount := GameConfig.XP_HIT + (GameConfig.XP_CRIT_BONUS if crit else 0)
	_gain(points, xp_amount, GameConfig.MULT_PER_CRIT if crit else GameConfig.MULT_PER_HIT, pos, &"crit" if crit else &"hit")
	if crit:
		shout(CRIT_TEXTS.pick_random(), &"crit", true)


func _on_combo_changed(count: int) -> void:
	if paused or count <= 0:
		return
	if count % GameConfig.COMBO_MILESTONE_EVERY == 0:
		add_score(GameConfig.SCORE_COMBO_MILESTONE * (count / GameConfig.COMBO_MILESTONE_EVERY), _player_pos(), &"combo")
		add_heat(GameConfig.MULT_PER_COMBO_MILESTONE)
	if count % GameConfig.CALLOUT_COMBO_EVERY == 0:
		shout(tr("COMBO x%d!") % count, &"epic")


func _on_enemy_knocked_out(enemy: Node, world_position: Vector2, kind: StringName) -> void:
	if paused:
		return
	var points: int = GameConfig.SCORE_KO.get(kind, GameConfig.SCORE_KO[&"minion"])
	# Low on the body: the KO callout owns the space above the fight.
	var pos := world_position + Vector2(0, -50)
	if kind != &"boss" and not _is_credited(enemy):
		add_score(roundi(points * GameConfig.SCORE_ASSIST_FRACTION), pos, &"assist")
		return
	kos += 1
	_multi_ko = _multi_ko + 1 if _clock - _last_ko_time <= GameConfig.MULTI_KO_SEC else 1
	_last_ko_time = _clock
	_gain(points, GameConfig.XP_KO.get(kind, GameConfig.XP_KO[&"minion"]),
		GameConfig.MULT_PER_KO.get(kind, GameConfig.MULT_PER_KO[&"minion"]), pos, &"ko")
	if _multi_ko >= 2:
		add_score(GameConfig.SCORE_MULTI_KO * (_multi_ko - 1), pos + Vector2(0, 30), &"multi_ko")
		add_heat(GameConfig.MULT_PER_MULTI_KO)
		shout(MULTI_KO_TEXTS[mini(_multi_ko, MULTI_KO_TEXTS.size() - 1)], &"epic")
	elif kind == &"boss":
		shout("BOSS DOWN!", &"epic")
	else:
		var pick: Array = (NEIGHBOR_KO_TEXTS if kind == &"neighbor" else MINION_KO_TEXTS).pick_random()
		shout(pick[0], pick[1])


func _on_house_destroyed(team: int) -> void:
	if paused or team != GameConfig.Team.BLUE:
		return
	var house := get_tree().get_first_node_in_group("blue_house") as Node2D
	var pos := house.global_position + Vector2(0, -150) if house else _player_pos()
	_gain(GameConfig.SCORE_RAID, GameConfig.XP_RAID, GameConfig.MULT_PER_RAID, pos, &"raid")
	reset_callout_limit()
	shout(RAID_TEXTS.pick_random(), &"troll")


func _on_player_hurt(_amount: int) -> void:
	if paused:
		return
	_unhurt = 0.0
	var keep := GameConfig.PLOT_ARMOR_HURT_KEEP if has_perk(&"plot_armor") else GameConfig.MULT_HURT_KEEP
	_set_multiplier(1.0 + (multiplier - 1.0) * keep)


func _on_player_knocked_out() -> void:
	if paused:
		return
	_unhurt = 0.0
	if not has_perk(&"rage_quit"):
		_set_multiplier(1.0)
	shout(FAIL_TEXTS.pick_random(), &"troll")


func _on_goal_completed(_text: String, _reward: int) -> void:
	if paused:
		return
	_gain(GameConfig.SCORE_GOAL, GameConfig.XP_GOAL, GameConfig.MULT_PER_GOAL, Vector2.INF, &"goal")


func _on_goals_swept(_bonus: int) -> void:
	if paused:
		return
	_gain(GameConfig.SCORE_SWEEP, GameConfig.XP_SWEEP, GameConfig.MULT_PER_GOAL, Vector2.INF, &"sweep")
	shout("FLAWLESS!", &"epic")


func _on_night_report(report: Dictionary) -> void:
	if paused:
		return
	var stars := int(report.get("star_count", 0))
	if stars <= 0:
		return
	var points := GameConfig.SCORE_PER_STAR * stars
	if stars >= 3:
		points += GameConfig.SCORE_PERFECT_NIGHT
		shout("PERFECT NIGHT!", &"epic")
	add_score(points, Vector2.INF, &"stars")
	add_xp(GameConfig.XP_PER_STAR * stars)


func _on_boss_defeated() -> void:
	if paused:
		return
	_gain(GameConfig.SCORE_BOSS_DEFEATED, GameConfig.XP_BOSS_DEFEATED, 0.0, _player_pos(), &"boss")
	reset_callout_limit()
	shout("BIG WIN!", &"epic")


func _on_powerup_collected(_id: StringName) -> void:
	if paused:
		return
	_gain(GameConfig.SCORE_POWERUP, GameConfig.XP_POWERUP, 0.0, _player_pos(), &"powerup")


func _on_day_started(_day: int) -> void:
	_unhurt = 0.0
	if not TimeManager.resuming:
		save_records()


# --- Perks -------------------------------------------------------------------

func perk_count(id: StringName) -> int:
	return perks.count(id)


func has_perk(id: StringName) -> bool:
	return perks.has(id)


## Adds a perk stack (no UI). Returns false if unknown or maxed.
func add_perk(id: StringName) -> bool:
	var perk := PerkCatalog.get_perk(id)
	if perk.is_empty() or perk_count(id) >= int(perk.get("max", 1)):
		return false
	perks.append(id)
	_rebuild_mods()
	return true


## The player picked a card (also fine without an offer: then it's just add_perk).
func choose_perk(id: StringName) -> void:
	if current_offer.has(id):
		current_offer = []
		pending_perks = maxi(0, pending_perks - 1)
	if add_perk(id):
		Events.perk_chosen.emit(id)


## Cards per level-up (Lucky Clover adds one).
func get_choice_count() -> int:
	return GameConfig.PERK_CHOICES + (1 if has_perk(&"lucky_clover") else 0)


## `count` different perk ids, weighted by rarity, never a maxed one.
func roll_perk_choices(count: int = -1) -> Array:
	if count < 0:
		count = get_choice_count()
	var pool: Array = []
	for perk in PerkCatalog.all():
		if perk_count(perk.id) < int(perk.get("max", 1)):
			pool.append(perk)
	var picks: Array = []
	while picks.size() < count and not pool.is_empty():
		var total := 0.0
		for perk in pool:
			total += get_rarity_weight(perk.rarity)
		var roll := randf() * total
		for i in pool.size():
			roll -= get_rarity_weight(pool[i].rarity)
			if roll <= 0.0 or i == pool.size() - 1:
				picks.append(pool[i].id)
				pool.remove_at(i)
				break
	return picks


func get_rarity_weight(rarity: StringName) -> float:
	var base: float = GameConfig.PERK_RARITY_WEIGHT.get(rarity, 0.0)
	var per_level: float = GameConfig.PERK_RARITY_WEIGHT_PER_LEVEL.get(rarity, 0.0)
	return maxf(0.0, base + per_level * maxi(0, level - 2))


## Puts up the next perk pick if one is waiting and the game can show it
## (in a running game, not paused by a menu, not over).
func _try_offer() -> void:
	if pending_perks <= 0 or not current_offer.is_empty() or paused or not offer_perks:
		return
	if GameState.is_game_over or get_tree().paused or _player() == null:
		return
	current_offer = roll_perk_choices()
	if current_offer.is_empty():
		# Everything is maxed: points instead.
		pending_perks -= 1
		add_score(GameConfig.SCORE_PERKS_MAXED, _player_pos(), &"maxed")
		shout("MAXED OUT!", &"epic")
		return
	Events.perk_choice_requested.emit(current_offer.duplicate())


# --- Buffs (timed) ----------------------------------------------------------------

## Starts (or refreshes) a timed buff: mods = {stat: [add, mult]}.
func add_buff(id: StringName, mods: Dictionary, seconds: float) -> void:
	_buffs[id] = {"mods": mods, "left": seconds}
	_rebuild_mods()
	Events.buff_changed.emit(id, seconds)


func has_buff(id: StringName) -> bool:
	return _buffs.has(id)


func get_buff_time_left(id: StringName) -> float:
	return float(_buffs[id].left) if _buffs.has(id) else 0.0


func clear_buffs() -> void:
	for id in _buffs.keys():
		Events.buff_changed.emit(id, 0.0)
	_buffs = {}
	_rebuild_mods()


func _tick_buffs(delta: float) -> void:
	if _buffs.is_empty():
		return
	var ended: Array = []
	for id in _buffs:
		_buffs[id].left -= delta
		if _buffs[id].left <= 0.0:
			ended.append(id)
	for id in ended:
		_buffs.erase(id)
		Events.buff_changed.emit(id, 0.0)
	if not ended.is_empty():
		_rebuild_mods()


# --- Game over + records ----------------------------------------------------------

## The end-of-run summary (also sent as Events.game_results_ready).
func get_results() -> Dictionary:
	_update_records()
	return {
		"score": score,
		"high_score": int(records.high_score),
		"new_high_score": score > record_at_start and score > 0,
		"level": level,
		"day": GameState.day_number,
		"nights_survived": int(Progress.records.get("nights_survived", 0)),
		"kos": kos,
		"best_combo": int(Progress.records.get("best_combo", 0)),
		"best_multiplier": snappedf(best_multiplier, 0.1),
		"perks": perks.duplicate(),
	}


func _on_game_over(_reason: String) -> void:
	var results := get_results()
	save_records()
	Events.game_results_ready.emit(results)


func _update_records() -> void:
	records.high_score = maxi(int(records.get("high_score", 0)), score)
	records.best_level = maxi(int(records.get("best_level", 1)), level)
	records.best_day = maxi(int(records.get("best_day", 1)), GameState.day_number)


func _load_records() -> void:
	records = {"high_score": 0, "best_level": 1, "best_day": 1}
	if not persist or not FileAccess.file_exists(GameConfig.ARCADE_RECORDS_PATH):
		return
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(GameConfig.ARCADE_RECORDS_PATH))
	if typeof(parsed) == TYPE_DICTIONARY:
		for key in RECORD_KEYS:
			records[key] = maxi(int(records[key]), int(parsed.get(key, records[key])))


## Writes the global records (never in tests: persist).
func save_records() -> void:
	if not persist:
		return
	_update_records()
	var data := {}
	for key in RECORD_KEYS:
		data[key] = int(records[key])
	var file := FileAccess.open(GameConfig.ARCADE_RECORDS_PATH, FileAccess.WRITE)
	if file:
		file.store_string(JSON.stringify(data, "\t"))


# --- Save / load (buffs are not saved) ------------------------------------------

func to_save_dict() -> Dictionary:
	return {
		"score": score, "xp": xp, "level": level,
		"perks": perks.map(func(p: StringName) -> String: return String(p)),
		"kos": kos, "pending_perks": pending_perks, "record_at_start": record_at_start,
		"best_multiplier": best_multiplier,
	}


func from_save_dict(data: Dictionary) -> void:
	reset()
	score = int(data.get("score", 0))
	xp = int(data.get("xp", 0))
	level = maxi(1, int(data.get("level", 1)))
	for p in data.get("perks", []):
		var id := StringName(p)
		if not PerkCatalog.get_perk(id).is_empty() and perk_count(id) < int(PerkCatalog.get_perk(id).get("max", 1)):
			perks.append(id)
	kos = int(data.get("kos", 0))
	pending_perks = maxi(0, int(data.get("pending_perks", 0)))
	record_at_start = int(data.get("record_at_start", record_at_start))
	best_multiplier = maxf(1.0, float(data.get("best_multiplier", 1.0)))
	_shouted_high_score = record_at_start > 0 and score > record_at_start
	_rebuild_mods()
