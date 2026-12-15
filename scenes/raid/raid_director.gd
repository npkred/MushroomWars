class_name RaidDirector
extends Node2D
## v0.10 [RAID]: Main/Raid. At night the neighbor's side comes for your FIELDS.
##
## Field thieves: from night GameConfig.RAID_THIEVES_FROM_NIGHT on,
## GameState.get_field_thief_count() of his minions sneak out of his house, one every
## RAID_THIEF_GAP_SEC (the first RAID_THIEF_FIRST_DELAY_SEC after dusk, none in the last
## RAID_THIEF_END_MARGIN_SEC, and only while there is a plant to take and his house
## stands). Each is a `summoned` Helper minion (groups enemy + minion + field_thief:
## guards, turrets and villagers go for it like for any enemy) with a ThiefJob: it
## steals blooms and carries them home, every RAID_STOMPER_EVERY-th one tramples plants.
## Knock one out and he drops what he carries as a FlowerBundle pickup.
##
## Field raiders: from night RAID_FIELD_RAIDERS_FROM_NIGHT the WaveDirector asks
## brief_raider() for every raider it spawns: GameState.get_field_raider_count() of each
## wave (kinds in RAID_FIELD_RAIDER_KINDS) get a FieldRaidJob and stomp plants before
## they join the raid.
##
## One warning per night (the first thief or field raider): Events.field_raid_warned,
## a callout and a message. Stopping one on the job: Medals "thieves_stopped" (minions),
## progress_made(&"defend_field"), score, Events.field_thief_stopped.
##
## Tests: enabled_override (-1 auto = off while Arcade.paused, 0 off, 1 on),
## timing_scale (shrinks every delay), start_night(n), spawn_thief(stomper, at).
## His sentries (BlueSentry) and the first-time tips ask is_enabled() too.

const HELPER_SCENE := preload("res://scenes/characters/helper/helper.tscn")
const FLOWER_BUNDLE := preload("res://scenes/raid/flower_bundle.gd")
## Seconds before looking again when there was nothing worth stealing.
const RETRY_SEC := 3.0
## How close (px) you must come to his buildings at night for the "wreck them" tip.
const TIP_RANGE := 240.0

## -1 = automatic (off while Arcade.paused, i.e. in tests), 0 = off, 1 = on.
var enabled_override: int = -1
## Tests: multiplies every delay.
var timing_scale: float = 1.0

var night: int = 0
## Tonight's numbers: thieves planned / sent, raiders and thieves stopped on the job,
## flowers carried off, flowers picked back up, plants stomped flat (by anyone).
var planned: int = 0
var sent: int = 0
var stopped: int = 0
var flowers_lost: int = 0
var flowers_recovered: int = 0
var plants_stomped: int = 0

var _active: bool = false
var _next_in: float = -1.0
var _warned: bool = false
## ThiefJobs of the thieves in the world.
var _jobs: Array = []
## Crop spot instance id -> the thief / raider working on it.
var _claims: Dictionary = {}
## wave -> raiders of it sent to the fields.
var _field_raiders: Dictionary = {}
var _tip_in: float = 1.0
var _rng := RandomNumberGenerator.new()


func _ready() -> void:
	Events.night_started.connect(_on_night_started)
	Events.day_started.connect(_on_day_started)
	Events.enemy_knocked_out.connect(_on_enemy_knocked_out)
	Events.crop_trampled.connect(_on_crop_trampled)
	Events.game_over.connect(func(_reason: String) -> void: _stop())


func is_enabled() -> bool:
	if enabled_override >= 0:
		return enabled_override == 1
	return not Arcade.paused


## True between dusk and dawn of a night this director runs.
func is_active() -> bool:
	return _active


## Thieves in the world right now (Helper nodes).
func get_thieves() -> Array:
	var list: Array = []
	for job: ThiefJob in _jobs:
		if job.is_active():
			list.append(job.helper)
	return list


## Raiders of `wave` sent to the fields tonight.
func get_field_raider_count(wave: int) -> int:
	return int(_field_raiders.get(wave, 0))


# --- Night flow ----------------------------------------------------------------

func _on_night_started(day: int) -> void:
	if is_enabled():
		start_night(day)


## Plans tonight's thieves and starts the countdown to the first one.
func start_night(p_night: int) -> void:
	_stop()
	night = p_night
	planned = GameState.get_field_thief_count(night)
	sent = 0
	stopped = 0
	flowers_lost = 0
	flowers_recovered = 0
	plants_stomped = 0
	_warned = false
	_field_raiders.clear()
	_rng.seed = hash(night * 7907 + 13)
	_active = true
	_next_in = GameConfig.RAID_THIEF_FIRST_DELAY_SEC * timing_scale if planned > 0 else -1.0


func _process(delta: float) -> void:
	if not _active or GameState.is_game_over or not TimeManager.is_night():
		return
	if _next_in >= 0.0:
		_next_in -= delta
		if _next_in < 0.0:
			_send_next()
	_tip_in -= delta
	if _tip_in <= 0.0:
		_tip_in = 0.5
		_check_wreck_tip()


func _send_next() -> void:
	_next_in = -1.0
	if sent >= planned or TimeManager.time_left < GameConfig.RAID_THIEF_END_MARGIN_SEC * timing_scale:
		return
	if not _worth_sending():
		_next_in = RETRY_SEC * timing_scale
		return
	var stomper := GameConfig.RAID_STOMPER_EVERY > 0 and (sent + 1) % GameConfig.RAID_STOMPER_EVERY == 0
	spawn_thief(stomper)
	if sent < planned:
		_next_in = GameConfig.RAID_THIEF_GAP_SEC * timing_scale


## Something grows in your fields that no one is on yet, and his house still stands.
func _worth_sending() -> bool:
	var house := get_tree().get_first_node_in_group("blue_house")
	if house != null and house.has_method("is_destroyed") and house.call("is_destroyed"):
		return false
	return count_free_spots(false) > 0


## Puts a field thief into the world (at his door by default). stomper = tramples.
func spawn_thief(stomper: bool = false, at: Vector2 = Vector2.INF) -> Helper:
	var thief := HELPER_SCENE.instantiate() as Helper
	thief.summoned = true
	if at == Vector2.INF:
		at = GameConfig.RAID_THIEF_HOME + Vector2(_rng.randf_range(-16.0, 16.0), _rng.randf_range(-6.0, 0.0))
	thief.setup(GameConfig.Team.BLUE, GameConfig.HelperJob.MINION, at, sent + 7)
	_world().add_child(thief)
	thief.add_to_group("field_thief")
	thief.health.setup(GameState.get_field_thief_max_hp())
	var job := ThiefJob.new(thief, self, stomper)
	thief.night_job = job
	_jobs.append(job)
	sent += 1
	Fx.burst(_world(), at + Vector2(0, -20), &"poof", Color(0.7, 0.8, 1.0), 0.5)
	_warn(true, at)
	return thief


## WaveDirector.spawn_raider() (through RaidRules.brief_raider): this raider may get the
## fields as his first target. Returns true if he did.
func brief_raider(raider: Raider, waves: WaveDirector) -> bool:
	if not is_enabled() or raider == null or waves == null or raider.wave <= 0:
		return false
	if not GameConfig.RAID_FIELD_RAIDER_KINDS.has(raider.kind) or raider.wave > waves.plan.size():
		return false
	var wave_size := (waves.plan[raider.wave - 1] as Array).size()
	var have := int(_field_raiders.get(raider.wave, 0))
	if have >= GameState.get_field_raider_count(waves.night, wave_size) or count_free_spots(false) == 0:
		return false
	_field_raiders[raider.wave] = have + 1
	raider.field_job = FieldRaidJob.new(raider, self)
	_warn(false, raider.global_position)
	return true


## The one warning of the night.
func _warn(thieves: bool, at: Vector2) -> void:
	if _warned:
		return
	_warned = true
	Events.field_raid_warned.emit(night, planned)
	Events.sfx_cue.emit(&"raid_thief_warning", at)
	if thieves:
		Events.callout.emit("FLOWER THIEVES!", &"troll")
		Events.show_message.emit("Thieves are sneaking to your fields! Knock them out before they carry your blooms home.")
	else:
		Events.callout.emit("YOUR FIELDS!", &"troll")
		Events.show_message.emit("Some raiders are going for your fields! Stop them before they stomp your plants.")


func _on_day_started(_day: int) -> void:
	# Thieves still out there poof at dawn (they are `summoned`): their loot goes with them.
	var lost := 0
	for job: ThiefJob in _jobs:
		if job.is_active():
			lost += job.carried
			job.stop()
	_jobs.clear()
	_claims.clear()
	if lost > 0:
		flowers_lost += lost
		Events.field_loot_lost.emit(lost)
		if not TimeManager.resuming:
			Events.show_message.emit(tr("The thieves got away at dawn with %d of your flowers.") % lost)
	_stop()


func _stop() -> void:
	_active = false
	_next_in = -1.0


# --- Spots (one thief or raider per crop spot) ----------------------------------

## Free crop spots with a bloom (want_bloom) or any plant.
func count_free_spots(want_bloom: bool) -> int:
	_drop_stale_claims()
	var n := 0
	for spot in RaidRules.red_spots(get_tree()):
		if RaidRules.spot_has(spot, want_bloom) and not _claims.has((spot as Node).get_instance_id()):
			n += 1
	return n


## Hands `who` the crop spot to go for: one with a bloom (want_bloom) or any plant, no
## one else is on: the nearest one. spread (thieves): his first pick is in a field chosen
## by the night's dice, so they spread over your fields. null = nothing left.
func claim_spot(who: Node2D, want_bloom: bool, spread: bool = false) -> CropSpot:
	release_spot(who)
	_drop_stale_claims()
	var free: Array = []
	for spot in RaidRules.red_spots(get_tree()):
		if RaidRules.spot_has(spot, want_bloom) and not _claims.has((spot as Node).get_instance_id()):
			free.append(spot)
	if free.is_empty():
		return null
	var from := who.global_position
	if spread and not who.has_meta(&"raid_field"):
		# First pick: any field that has something, not just the nearest one.
		var plots: Array = []
		for spot: CropSpot in free:
			if not plots.has(spot.plot):
				plots.append(spot.plot)
		var plot: Node = plots[_rng.randi() % plots.size()]
		who.set_meta(&"raid_field", true)
		free = free.filter(func(s: CropSpot) -> bool: return s.plot == plot)
	var best: CropSpot = null
	var best_d := INF
	for spot: CropSpot in free:
		var d := from.distance_squared_to(spot.global_position)
		if d < best_d:
			best = spot
			best_d = d
	_claims[best.get_instance_id()] = who
	return best


func release_spot(who: Node) -> void:
	for id in _claims.keys():
		if _claims[id] == who:
			_claims.erase(id)


func _drop_stale_claims() -> void:
	for id in _claims.keys():
		var who = _claims[id]
		if not is_instance_valid(who) or not (who as Node).is_inside_tree() \
				or (who.has_method("is_knocked_out") and who.call("is_knocked_out")):
			_claims.erase(id)


# --- Outcomes ------------------------------------------------------------------

## A thief reached his door (ThiefJob calls this right before he vanishes).
func thief_got_home(job: ThiefJob) -> void:
	_jobs.erase(job)
	release_spot(job.helper)
	if job.carried <= 0:
		return
	flowers_lost += job.carried
	Events.field_loot_lost.emit(job.carried)
	Events.sfx_cue.emit(&"raid_loot_lost", GameConfig.RAID_THIEF_HOME)
	Events.show_message.emit(tr("A thief got home with %d of your flowers!") % job.carried)


func _on_enemy_knocked_out(enemy: Node, world_position: Vector2, _kind: StringName) -> void:
	if enemy is Helper:
		var job := (enemy as Helper).night_job as ThiefJob
		if job == null or not _jobs.has(job) or job.state == ThiefJob.State.DONE:
			return
		var carried := job.carried
		job.stop()
		_jobs.erase(job)
		release_spot(enemy)
		_stopped_one(enemy as Node2D, world_position, carried, true)
	elif enemy is Raider:
		var field_job := (enemy as Raider).field_job as FieldRaidJob
		if field_job == null or not field_job.active:
			return
		field_job.stop()
		_stopped_one(enemy as Node2D, world_position, 0, false)


## Knocked out on the job: the medal (sneaking minions), the goal, score, his loot.
func _stopped_one(who: Node2D, at: Vector2, carried: int, thief: bool) -> void:
	stopped += 1
	if thief:
		Medals.bump("thieves_stopped")
	Events.progress_made.emit(&"defend_field", 1)
	if not Arcade.paused:
		Arcade.add_score(GameConfig.RAID_THIEF_STOPPED_SCORE, at + Vector2(0, -50), &"thief")
	if carried > 0:
		var dir: Vector2 = who.get("ko_direction") if who.get("ko_direction") is Vector2 else Vector2.RIGHT
		drop_bundle(at, carried, dir * 70.0)
		# (After the "Knocked out a blue minion!" line the minion itself sends.)
		_say.call_deferred(tr("Thief down! He dropped %d of your flowers: pick them up.") % carried)
	Events.field_thief_stopped.emit(at, carried)


func _say(text: String) -> void:
	Events.show_message.emit(text)


## Drops `amount` flowers at `at` as a pickup. Returns the FlowerBundle.
func drop_bundle(at: Vector2, amount: int, kick: Vector2 = Vector2.ZERO) -> Node2D:
	var bundle := Node2D.new()
	bundle.set_script(FLOWER_BUNDLE)
	bundle.name = "FlowerBundle"
	bundle.call(&"setup", amount, kick)
	bundle.connect(&"collected", _on_bundle_collected)
	bundle.connect(&"fizzled", _on_bundle_fizzled)
	bundle.position = at
	_world().add_child(bundle)
	return bundle


func _on_bundle_collected(amount: int, _world_position: Vector2) -> void:
	flowers_recovered += amount


func _on_bundle_fizzled(amount: int) -> void:
	flowers_lost += amount
	Events.field_loot_lost.emit(amount)


func _on_crop_trampled(_world_position: Vector2, team: int) -> void:
	if team == GameConfig.Team.RED:
		plants_stomped += 1


# --- Tips ----------------------------------------------------------------------

## The first time you stand next to one of his buildings at night: they can be wrecked.
func _check_wreck_tip() -> void:
	var player := get_tree().get_first_node_in_group("player") as Node2D
	if player == null or player.get("current_interior") != null:
		return
	for node in get_tree().get_nodes_in_group("blue_building"):
		var building := node as Node2D
		if building != null and building.has_method("take_damage") \
				and building.global_position.distance_to(player.global_position) <= TIP_RANGE:
			RaidRules.tip(get_tree(), "wreck", "His village can be wrecked at night: smash his huts for coins and wood, and a smaller raid tomorrow.")
			return


## Where thieves and pickups go: Overworld/YSort (they y-sort with everything).
func _world() -> Node:
	var ysort := get_node_or_null("../Overworld/YSort")
	return ysort if ysort else get_parent()
