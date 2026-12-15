class_name NeighborSchemes
extends Node
## v0.10 [RIVAL]: the neighbor's night schemes. A child of the Neighbor (made in code as
## "Schemes", like "Duel"): Neighbor._physics_process calls physics_step() before its own
## state machine and stops there while a scheme drives his body. WHEN a scheme starts is
## decided by Main/Rival (rival_director.gd); HOW it plays out is here. Every scheme has
## a tell and something you can do about it:
##
##   TRAMPLE  start_trample(): he walks to one of your fields, hops over a plant with a
##            red ring on it (RIVAL_TRAMPLE_TELL_SEC), stomps it flat (CropSpot.trample)
##            and goes for the next one. Any hit on him calls the trip off.
##   DOOR     follow_into(room): he walks to the door of the room you are in, bangs on it
##            (RIVAL_DOOR_KNOCK_SEC: knocks, a red glow in the doorway, a message), bursts
##            in and fights you in the room (melee, combos and his dodge roll only), and
##            follows you out RIVAL_DOOR_FOLLOW_OUT_SEC after you leave.
##   AMBUSH   start_lurk(room): he slips into his own house and hides. When you come
##            close (or loot his chest, or dawdle) the table rattles (RIVAL_AMBUSH_TELL_SEC),
##            then he pounces on the spot where you stood (a ring marks it). Knock him out
##            in that fight = an ambush won.
##   SNACK    (his "Flower Snack" trick, once per life below RIVAL_SNACK_AT health) he stops
##            and munches (RIVAL_SNACK_SEC), then heals. Any hit stops it.
##
## Nothing here runs by day, as MEGA BLUE, or while player 2 drives him (versus).
## Rooms: Neighbor.current_interior says where he is; inside one he walks with
## _walk_in_room() (Nav.next_point + the room's walk rect), never with _move_toward().
## Beats are reported through Events.rival_scheme(kind, pos).

const RING_TELL := preload("res://scenes/mayhem/boss/slam_telegraph.gd")
const DOOR_KNOCK := preload("res://scenes/rival/door_knock.gd")
const AMBUSH_TELL := preload("res://scenes/rival/ambush_tell.gd")
const ROOM_KO := preload("res://scenes/rival/room_ko.gd")

enum Scheme { NONE, TRAMPLE_WALK, TRAMPLE_STOMP, TRAMPLE_GAP, DOOR_WALK, DOOR_KNOCK, INDOORS, LEAVING,
	LURK_WALK, LURK, AMBUSH_TELL, POUNCE, SNACK }

const SCHEME_TEXT_COLOR := Color(0.62, 0.82, 1.0)
const SNACK_TINT := Color(0.8, 1.25, 0.8)

var body: Neighbor
var scheme: Scheme = Scheme.NONE
## True from his pounce until that fight ends (a KO meanwhile = an ambush won).
var ambush_fight: bool = false
## The director holds a door burst back while a menu is open.
var hold_door: bool = false
## Plants he stomped tonight (tests, the director's report).
var trampled_tonight: int = 0

var _t: float = 0.0
var _spot: CropSpot = null
var _stomps_left: int = 0
var _first_stomp: bool = false
## The room a door trip or a lurk is about.
var _room: Interior = null
var _knock_sec: float = GameConfig.RIVAL_DOOR_KNOCK_SEC
var _walk_time: float = 0.0
var _tell: Node = null
var _hidden: bool = false
var _lurk_seen: float = 0.0
var _chest_was_looted: bool = false
var _pounce_from: Vector2 = Vector2.ZERO
var _pounce_to: Vector2 = Vector2.ZERO
var _snacked: bool = false
var _snack_back: Scheme = Scheme.NONE
var _fx_t: float = 0.0
var _detour: float = 0.0
var _detour_dir: Vector2 = Vector2.ZERO
var _hop_tween: Tween
var _tint_tween: Tween
var _hopping: bool = false
## The room he was knocked out in (until after_knocked_out()).
var _ko_room: Interior = null


func _ready() -> void:
	body = get_parent() as Neighbor


func _exit_tree() -> void:
	_clear_tell()


# --- API ---------------------------------------------------------------------------------

## True while a scheme drives his body.
func is_busy() -> bool:
	return scheme != Scheme.NONE


## True while he hides in his house (can't be seen or hit).
func is_hidden() -> bool:
	return _hidden


func get_scheme_name() -> String:
	return Scheme.keys()[scheme]


## May a new scheme start right now? (Night, his plain AI self, on his feet, outdoors,
## not in the middle of a swing or a trick.)
func can_start() -> bool:
	return scheme == Scheme.NONE and _ai_awake() and body.current_interior == null \
		and body._windup <= 0.0 and not body.duel.is_busy() and not body.is_aiming_gun()


## Sets off a trample trip of up to `spots` plants (-1 = per difficulty). False if he
## is busy or there is nothing growing on your fields.
func start_trample(spots: int = -1) -> bool:
	if not can_start():
		return false
	var first := _pick_spot()
	if first == null:
		return false
	_spot = first
	_stomps_left = spots if spots > 0 else GameState.get_neighbor_trample_spots()
	if _stomps_left <= 0:
		return false
	_first_stomp = true
	_walk_time = 0.0
	scheme = Scheme.TRAMPLE_WALK
	Events.rival_scheme.emit(&"trample_trip", body.global_position)
	return true


## Sends him after you into `room`: to its door, a knock of `knock_sec` (-1 = the usual),
## then inside. False if he is busy.
func follow_into(room: Interior, knock_sec: float = -1.0) -> bool:
	if room == null or not can_start():
		return false
	_room = room
	_knock_sec = knock_sec if knock_sec >= 0.0 else GameConfig.RIVAL_DOOR_KNOCK_SEC
	_walk_time = 0.0
	scheme = Scheme.DOOR_WALK
	return true


## He slips into `room` (his own house) and lies in wait for up to `wait_sec`.
func start_lurk(room: Interior, wait_sec: float) -> bool:
	if room == null or not can_start():
		return false
	_room = room
	_t = wait_sec
	_walk_time = 0.0
	scheme = Scheme.LURK_WALK
	return true


## Runs the current scheme. Returns true while it drives his body (the Neighbor's own
## state machine waits).
func physics_step(delta: float) -> bool:
	if scheme == Scheme.NONE:
		if body.current_interior != null:
			_settle_in_room()
		elif not GameConfig.WORLD_RECT.grow(60.0).has_point(body.global_position):
			_find_room()  # put into a room by something else (a loaded save)
		if scheme == Scheme.NONE:
			return _maybe_snack()
	if not _ai_awake():
		cancel()
		return false
	match scheme:
		Scheme.TRAMPLE_WALK:
			_trample_walk_step(delta)
		Scheme.TRAMPLE_STOMP:
			body.velocity = Vector2.ZERO
			_t -= delta
			if _t <= 0.0:
				_stomp()
		Scheme.TRAMPLE_GAP:
			body.velocity = Vector2.ZERO
			_t -= delta
			if _t <= 0.0:
				scheme = Scheme.TRAMPLE_WALK
		Scheme.DOOR_WALK:
			_door_walk_step(delta)
		Scheme.DOOR_KNOCK:
			_door_knock_step(delta)
		Scheme.INDOORS:
			_indoors_step(delta)
		Scheme.LEAVING:
			_leaving_step(delta)
		Scheme.LURK_WALK:
			_lurk_walk_step(delta)
		Scheme.LURK:
			_lurk_step(delta)
		Scheme.AMBUSH_TELL:
			_ambush_tell_step(delta)
		Scheme.POUNCE:
			_pounce_step(delta)
		Scheme.SNACK:
			_snack_step(delta)
	return scheme != Scheme.NONE


## He got hurt by `attacker`: a trample trip, a walk home to hide and a snack are over.
func on_damaged(attacker: Node) -> void:
	match scheme:
		Scheme.TRAMPLE_WALK, Scheme.TRAMPLE_STOMP, Scheme.TRAMPLE_GAP:
			_end_trample(true)
			_turn_on(attacker)
		Scheme.LURK_WALK:
			scheme = Scheme.NONE
			_room = null
			_turn_on(attacker)
		Scheme.SNACK:
			_end_snack(true)


## He was knocked out (Neighbor._on_died, before he is hidden). Returns true if that won
## an ambush (the fight his pounce started).
func on_knocked_out() -> bool:
	var won := ambush_fight
	_ko_room = body.current_interior
	_drop_everything()
	body.current_interior = null
	if _ko_room != null:
		# The KO ragdoll lives outdoors (it keeps to the walk area): show the launch in
		# the room ourselves.
		var fx := ROOM_KO.new()
		body.get_parent().add_child(fx)
		fx.global_position = body.global_position
		fx.launch(body.sprite, body.ko_direction)
	return won


## After the KO was announced (its power-ups have dropped): power-ups can't be picked up
## in a room, so the ones that fell there land on its doorstep.
func after_knocked_out() -> void:
	var room := _ko_room
	_ko_room = null
	if not is_instance_valid(room):
		return
	var bounds := room.get_bounds()
	var out := room.get_exit_position()
	var n := 0
	for node in get_tree().get_nodes_in_group("powerup"):
		var item := node as Node2D
		if item != null and bounds.has_point(item.global_position):
			item.global_position = out + Vector2(-36.0 + 36.0 * n, 6.0)
			n += 1


func on_night_started() -> void:
	_drop_everything()
	_snacked = false
	trampled_tonight = 0


## Dawn: out of any room, scheme over. quiet = no puff (a loaded game).
func on_day_started(quiet: bool) -> void:
	var room := body.current_interior
	_drop_everything()
	if room != null:
		_exit_room(quiet or body.is_knocked_out())


## A new life after a KO: the snack is back.
func on_respawned() -> void:
	_snacked = false


## Someone attacks his house while he hides in it: he storms out.
func on_house_attacked() -> void:
	if scheme in [Scheme.LURK, Scheme.AMBUSH_TELL] and not _player_in(body.current_interior):
		_clear_tell()
		_exit_room(false)
		scheme = Scheme.NONE
		Events.rival_scheme.emit(&"lurk_over", body.global_position)
		Events.show_message.emit("The neighbor storms out of his house!")
	elif scheme == Scheme.LURK_WALK:
		scheme = Scheme.NONE


## He picked a bloom on his own plot (Neighbor's FARM state): Main/Rival pays his purse.
func on_farm_harvest(spot_done: CropSpot) -> void:
	Events.rival_scheme.emit(&"farm_harvest", spot_done.global_position if is_instance_valid(spot_done) else body.global_position)


## Stops whatever he is doing (versus started, the director switched off). He stays where
## he is, except that he steps out of a room.
func cancel() -> void:
	_drop_everything()
	if body.current_interior != null:
		_exit_room(true)


## True while a scheme poses his sprite (the hop, the pounce, munching, hiding): no dodge
## roll then (NeighborDuel asks).
func blocks_tricks() -> bool:
	return scheme in [Scheme.TRAMPLE_STOMP, Scheme.DOOR_KNOCK, Scheme.LURK, Scheme.AMBUSH_TELL, Scheme.POUNCE, Scheme.SNACK]


# --- Trample ------------------------------------------------------------------------------

func _trample_walk_step(delta: float) -> void:
	_walk_time += delta
	if _walk_time > GameConfig.RIVAL_TRAMPLE_WALK_TIMEOUT_SEC:
		_end_trample(false)  # jammed somewhere on the way: never mind
		return
	if not _spot_ok(_spot):
		_spot = _pick_spot()
		if _spot == null:
			_end_trample(false)
			return
	if body._move_toward(_spot.global_position, body._speed(), 9.0):
		_begin_stomp()


func _begin_stomp() -> void:
	scheme = Scheme.TRAMPLE_STOMP
	_t = GameConfig.RIVAL_TRAMPLE_TELL_SEC
	body.velocity = Vector2.ZERO
	var world := body.get_parent()
	var at := _spot.global_position
	_clear_tell()
	var ring := RING_TELL.new()
	ring.name = "StompTell"
	ring.setup(22.0, 34.0, _t)
	world.add_child(ring)
	ring.global_position = at
	_tell = ring
	# The hop: up over the plant, down on it when the ring is full.
	_start_hop(GameConfig.RIVAL_TRAMPLE_HOP, _t)
	if _first_stomp:
		_first_stomp = false
		Fx.float_text(world, body.global_position + Vector2(0, -20), "STOMP TIME!", SCHEME_TEXT_COLOR)
	Events.sfx_cue.emit(&"rival_stomp_windup", at)
	Events.rival_scheme.emit(&"trample_windup", at)


func _stomp() -> void:
	_clear_tell()
	_end_hop()
	var world := body.get_parent()
	var spot := _spot
	var at := spot.global_position if is_instance_valid(spot) else body.global_position
	Fx.burst(world, at, &"ground_dust", Color(0.8, 0.66, 0.5), 0.4)
	Fx.ground_ring(world, at, 46.0, Color(1.0, 0.5, 0.3, 0.8), 0.3, 6.0)
	Fx.pop(body.sprite, 0.2)
	if _player_near(at, 520.0):
		Fx.shake(0.16)
	Events.sfx_cue.emit(&"rival_stomp", at)
	_stomps_left -= 1
	# (A thorny flower may hurt him here: that hit calls the trip off through on_damaged.)
	if _spot_ok(spot) and spot.trample(body):
		trampled_tonight += 1
		Fx.burst(world, at + Vector2(0, -10), &"petals", Color.WHITE, 0.8)
		Events.rival_scheme.emit(&"trample", at)
	if scheme != Scheme.TRAMPLE_STOMP:
		return
	_spot = _pick_spot() if _stomps_left > 0 else null
	if _spot == null:
		_end_trample(false)
	else:
		scheme = Scheme.TRAMPLE_GAP
		_t = GameConfig.RIVAL_TRAMPLE_GAP_SEC
		_walk_time = 0.0


func _end_trample(interrupted: bool) -> void:
	_clear_tell()
	_end_hop()
	scheme = Scheme.NONE
	_spot = null
	var world := body.get_parent()
	if interrupted:
		body._attack_cooldown = maxf(body._attack_cooldown, GameConfig.RIVAL_TRAMPLE_STAGGER_SEC)
		Fx.float_text(world, body.global_position, "INTERRUPTED!", Color(1, 0.85, 0.4))
	elif trampled_tonight > 0 and body.visible:
		Fx.float_text(world, body.global_position + Vector2(0, -20), "HEH HEH!", SCHEME_TEXT_COLOR)
	Events.rival_scheme.emit(&"trample_over", body.global_position)


func _spot_ok(spot: CropSpot) -> bool:
	return is_instance_valid(spot) and spot.stage != CropSpot.Stage.EMPTY \
		and not spot.is_in_group(&"scarecrow_guarded")  # v0.11 [CRAFT]: a scarecrow watches this field


## The nearest plant on one of your (bought) fields; null = nothing grows there.
func _pick_spot() -> CropSpot:
	var best: CropSpot = null
	var best_d := INF
	for node in get_tree().get_nodes_in_group("red_plot"):
		var plot := node as FarmPlot
		if plot == null or not plot.is_unlocked():
			continue
		for spot in plot.spots:
			if not _spot_ok(spot):
				continue
			var d := body.global_position.distance_squared_to(spot.global_position)
			if d < best_d:
				best_d = d
				best = spot
	return best


# --- Doors and rooms ------------------------------------------------------------------------

func _door_walk_step(delta: float) -> void:
	_walk_time += delta
	if not _player_in(_room) or _walk_time > GameConfig.RIVAL_DOOR_WALK_TIMEOUT_SEC:
		scheme = Scheme.NONE  # you came back out (or he is stuck): never mind
		_room = null
		return
	if body._move_toward(_room.get_exit_position(), body._speed(), 18.0):
		_begin_knock()


func _begin_knock() -> void:
	scheme = Scheme.DOOR_KNOCK
	_t = _knock_sec
	body.velocity = Vector2.ZERO
	_clear_tell()
	var at := _room_door(_room)
	if _knock_sec > 0.05:
		var knock := DOOR_KNOCK.new()
		knock.name = "DoorKnock"
		knock.setup(_knock_sec)
		_room.add_child(knock)
		knock.global_position = at
		_tell = knock
		Events.show_message.emit("BANG! BANG! The neighbor is at the door!")
	Events.rival_scheme.emit(&"door_knock", at)


func _door_knock_step(delta: float) -> void:
	body.velocity = Vector2.ZERO
	if not _player_in(_room):
		_clear_tell()
		scheme = Scheme.NONE
		_room = null
		return
	if not hold_door or _t > 0.15:
		_t -= delta
	if _t <= 0.0:
		_burst_in()


func _burst_in() -> void:
	_clear_tell()
	var room := _room
	_room = null
	var at := room.get_entry_position()
	_put_in_room(room, at)
	var world := body.get_parent()
	Fx.burst(world, at + Vector2(0, -26), &"poof", Color(0.7, 0.8, 1.0), 1.0)
	Fx.burst(world, at, &"dust", Color.WHITE, 1.0)
	Fx.pop(body.sprite, 0.3)
	Fx.shake(0.3)
	var player := body._get_player()
	if player != null and player.global_position.distance_to(at) < 56.0:
		var away := player.global_position - at
		if away.length() < 1.0:
			away = Vector2.UP
		player.apply_knockback(away.normalized() * GameConfig.RIVAL_DOOR_SHOVE)
	body._attack_cooldown = maxf(body._attack_cooldown, GameConfig.RIVAL_DOOR_GRACE_SEC)
	scheme = Scheme.INDOORS
	body._start_chase(player)
	Events.sfx_cue.emit(&"rival_door_burst", at)
	Events.rival_scheme.emit(&"door_burst", at)


## The fight in a room: walk up to you, wind up, swing (the Neighbor's own wind-up,
## combos and dodge roll do the rest).
func _indoors_step(delta: float) -> void:
	if _maybe_snack():
		return
	var player := body._get_player()
	if not _player_in(body.current_interior):
		scheme = Scheme.LEAVING
		_t = GameConfig.RIVAL_DOOR_FOLLOW_OUT_SEC
		return
	if player.is_knocked_out():
		body.velocity = Vector2.ZERO
		return
	var reach := GameConfig.NEIGHBOR_ATTACK_RANGE
	if _walk_in_room(player.global_position, body._speed() * GameConfig.RIVAL_INDOOR_SPEED_MULT, reach, delta):
		var dx := player.global_position.x - body.global_position.x
		if absf(dx) > 2.0:
			body.sprite.flip_h = dx < 0.0
		if body._attack_cooldown <= 0.0:
			body._start_windup(player)


func _leaving_step(delta: float) -> void:
	var room := body.current_interior
	if room == null:
		scheme = Scheme.NONE
		return
	if _player_in(room):
		scheme = Scheme.INDOORS  # you came back in
		return
	_t -= delta
	_walk_in_room(_room_door(room) + Vector2(0, -14), body._speed(), 12.0, delta)
	if _t <= 0.0:
		ambush_fight = false
		_exit_room(false)
		scheme = Scheme.NONE
		var player := body._get_player()
		if player != null and not player.is_knocked_out() and player.current_interior == null \
				and player.global_position.distance_to(body.global_position) <= GameConfig.RIVAL_DOOR_NOTICE_RANGE:
			body._start_chase(player)
		else:
			body.state = Neighbor.State.MARCH
			body._chase_target = null
		Events.rival_scheme.emit(&"door_leave", body.global_position)


## He is in a room with no scheme (a cancelled one, a loaded save): fight if you are
## there too, else step outside.
func _settle_in_room() -> void:
	if _ai_awake() and _player_in(body.current_interior):
		scheme = Scheme.INDOORS
		body._start_chase(body._get_player())
	else:
		_exit_room(true)


## His position is in some room but nobody told him: note which.
func _find_room() -> void:
	for child in body.get_parent().get_children():
		var room := child as Interior
		if room != null and room.get_bounds().has_point(body.global_position):
			body.current_interior = room
			return
	# Nowhere sensible: back home.
	body.global_position = body.home_position


func _put_in_room(room: Interior, at: Vector2) -> void:
	body.current_interior = room
	body.global_position = at
	body.velocity = Vector2.ZERO
	body._knockback = Vector2.ZERO
	body._detour_time = 0.0
	_detour = 0.0


## Back outdoors, in front of the room's door.
func _exit_room(quiet: bool) -> void:
	var room := body.current_interior
	_set_hidden(false)
	body.current_interior = null
	if room == null:
		return
	body.global_position = room.get_exit_position()
	body.velocity = Vector2.ZERO
	body._knockback = Vector2.ZERO
	body._detour_time = 0.0
	if not quiet:
		Fx.burst(body.get_parent(), body.global_position + Vector2(0, -26), &"poof", Color(0.7, 0.8, 1.0), 0.8)
		Events.sfx_cue.emit(&"rival_door_burst", body.global_position)


## Walks toward `target` inside his room (Nav for the way around furniture, a sideways
## detour when he still gets stuck). Returns true once within `stop`.
func _walk_in_room(target: Vector2, speed: float, stop: float, delta: float) -> bool:
	var from := body.global_position
	if from.distance_to(target) <= stop:
		body.velocity = Vector2.ZERO
		return true
	var rect := body.get_walk_rect()
	var point: Vector2 = Nav.next_point(from, target)
	if not rect.grow(8.0).has_point(point) or point.distance_to(from) < 1.0:
		point = target
	var dir := (point - from).normalized()
	if _detour > 0.0:
		_detour -= delta
		dir = (dir * 0.4 + _detour_dir).normalized()
	body.velocity = dir * speed
	if absf(body.velocity.x) > 1.0:
		body.sprite.flip_h = body.velocity.x < 0.0
	body.move_and_slide()
	if body.get_slide_collision_count() > 0 and _detour <= 0.0 \
			and body.global_position.distance_to(from) < speed * delta * 0.5:
		# Blocked by furniture: slide along it, toward the side the target is on.
		var normal := body.get_slide_collision(0).get_normal()
		var along := normal.orthogonal()
		var want := (target - from).dot(along)
		if absf(want) < 4.0:
			want = (rect.get_center() - from).dot(along)
		_detour_dir = along if want >= 0.0 else -along
		_detour = 0.45
	body.global_position = body.global_position.clamp(rect.position, rect.end)
	return false


## The room's exit door (world position).
func _room_door(room: Interior) -> Vector2:
	var door := room.get_node_or_null("ExitDoor") as Node2D
	return door.global_position if door != null else room.get_entry_position()


# --- Ambush ---------------------------------------------------------------------------------

func _lurk_walk_step(delta: float) -> void:
	_t -= delta
	_walk_time += delta
	if _walk_time > GameConfig.RIVAL_DOOR_WALK_TIMEOUT_SEC or _t <= 0.0:
		scheme = Scheme.NONE
		_room = null
		return
	if body._move_toward(_room.get_exit_position(), body._speed(), 18.0):
		var door := body.global_position
		Fx.burst(body.get_parent(), door + Vector2(0, -26), &"poof", Color(0.7, 0.8, 1.0), 0.7)
		Events.sfx_cue.emit(&"rival_door_burst", door)
		_put_in_room(_room, hiding_spot(_room))
		_room = null
		_set_hidden(true)
		_lurk_seen = 0.0
		_chest_was_looted = _chest_looted()
		scheme = Scheme.LURK
		Events.rival_scheme.emit(&"lurk", door)


func _lurk_step(delta: float) -> void:
	body.velocity = Vector2.ZERO
	_t -= delta
	if _player_in(body.current_interior):
		var player := body._get_player()
		if player.is_knocked_out():
			return
		_lurk_seen += delta
		var looted := _chest_looted() and not _chest_was_looted
		if looted or _lurk_seen >= GameConfig.RIVAL_AMBUSH_PATIENCE_SEC \
				or player.global_position.distance_to(body.global_position) <= GameConfig.RIVAL_AMBUSH_TRIGGER_RANGE:
			_begin_ambush_tell()
		return
	_lurk_seen = 0.0
	_chest_was_looted = _chest_looted()
	if _t <= 0.0:
		_exit_room(false)
		scheme = Scheme.NONE
		body.state = Neighbor.State.MARCH
		Events.rival_scheme.emit(&"lurk_over", body.global_position)
		Events.show_message.emit("The neighbor got tired of waiting in his house. Here he comes!")


func _begin_ambush_tell() -> void:
	scheme = Scheme.AMBUSH_TELL
	_t = GameConfig.RIVAL_AMBUSH_TELL_SEC
	_clear_tell()
	var room := body.current_interior
	var tell := AMBUSH_TELL.new()
	tell.name = "AmbushTell"
	tell.setup(_t, room.get_node_or_null("Table/Sprite2D") as Node2D)
	room.add_child(tell)
	tell.global_position = body.global_position
	_tell = tell
	Events.sfx_cue.emit(&"rival_ambush_tell", body.global_position)
	Events.rival_scheme.emit(&"ambush_tell", body.global_position)


func _ambush_tell_step(delta: float) -> void:
	body.velocity = Vector2.ZERO
	if not _player_in(body.current_interior):
		_clear_tell()
		scheme = Scheme.LURK  # you ran: he keeps waiting
		_lurk_seen = 0.0
		return
	_t -= delta
	if _t <= 0.0:
		_pounce()


func _pounce() -> void:
	_clear_tell()
	_set_hidden(false)
	var player := body._get_player()
	var rect := body.get_walk_rect()
	var world := body.get_parent()
	ambush_fight = true
	_pounce_from = body.global_position
	_pounce_to = player.global_position.clamp(rect.position, rect.end)
	_t = GameConfig.RIVAL_POUNCE_SEC
	scheme = Scheme.POUNCE
	# In the air he passes over the furniture.
	_set_feet(false)
	var ring := RING_TELL.new()
	ring.name = "PounceTell"
	ring.setup(GameConfig.RIVAL_POUNCE_RADIUS, GameConfig.RIVAL_POUNCE_RADIUS + 10.0, GameConfig.RIVAL_POUNCE_SEC)
	world.add_child(ring)
	ring.global_position = _pounce_to
	_tell = ring
	body.sprite.flip_h = _pounce_to.x < _pounce_from.x
	body.duel._set_animator(true)
	_hopping = true
	if body._look:
		body._look.force_pose(CharacterLook.Pose.WINDUP, GameConfig.RIVAL_POUNCE_SEC)
	Fx.burst(world, _pounce_from + Vector2(0, -20), &"poof", Color(0.7, 0.8, 1.0), 0.9)
	Fx.shake(0.25)
	Events.callout.emit("AMBUSH!", &"troll")
	Events.show_message.emit("It's a trap! The neighbor was hiding in here!")
	Events.rival_scheme.emit(&"ambush", _pounce_from)


func _pounce_step(delta: float) -> void:
	_t -= delta
	var k := clampf(1.0 - _t / GameConfig.RIVAL_POUNCE_SEC, 0.0, 1.0)
	body.velocity = Vector2.ZERO
	body.global_position = _pounce_from.lerp(_pounce_to, k)
	body.sprite.position.y = -GameConfig.RIVAL_POUNCE_HEIGHT * 4.0 * k * (1.0 - k)
	if k < 1.0:
		return
	# Landing.
	_clear_tell()
	_end_hop()
	_set_feet(true)
	var world := body.get_parent()
	Fx.burst(world, _pounce_to, &"ground_dust", Color.WHITE, 0.6)
	Fx.ground_ring(world, _pounce_to, GameConfig.RIVAL_POUNCE_RADIUS * 1.4, Color(1.0, 0.5, 0.3, 0.8), 0.3, 8.0)
	Fx.pop(body.sprite, 0.25)
	Fx.shake(0.3)
	Events.sfx_cue.emit(&"rival_stomp", _pounce_to)
	var player := body._get_player()
	if _player_in(body.current_interior) and not player.is_knocked_out() \
			and MayhemFx.ground_distance(_pounce_to, player.global_position, GameConfig.BOSS_GROUND_SQUASH) <= GameConfig.RIVAL_POUNCE_RADIUS + 12.0:
		var dodged: bool = player.is_invulnerable()
		Combat.try_hit_red(player, GameState.get_neighbor_lunge_damage(), body, _pounce_to, GameConfig.DUEL_LUNGE_KNOCKBACK)
		if not dodged:
			Fx.burst(world, player.global_position + Vector2(0, -26), &"crit", Color.WHITE, 0.6)
	# A breath on the landing: your free hits.
	body._attack_cooldown = maxf(body._attack_cooldown, GameConfig.DUEL_LUNGE_RECOVER_SEC + 0.3)
	scheme = Scheme.INDOORS
	body._start_chase(player)


## Where he hides in `room`: its "HidingSpot" marker, else the config's spot.
static func hiding_spot(room: Interior) -> Vector2:
	var marker := room.get_node_or_null("HidingSpot") as Node2D
	return marker.global_position if marker != null else room.global_position + GameConfig.RIVAL_AMBUSH_HIDING_SPOT


func _chest_looted() -> bool:
	var room := body.current_interior
	var chest := room.get_node_or_null("Chest") if room != null else null
	return chest != null and chest.get("looted") == true


# --- Flower snack -----------------------------------------------------------------------------

func _maybe_snack() -> bool:
	if _snacked or not GameState.rival_has_trick(&"snack") or not _ai_awake() or _hidden:
		return false
	if body._windup > 0.0 or body.duel.is_busy() or body.is_aiming_gun():
		return false
	if body.state not in [Neighbor.State.MARCH, Neighbor.State.ATTACK_HOUSE, Neighbor.State.CHASE_PLAYER]:
		return false
	var hp := body.health
	if hp.current_health <= 0 or hp.get_ratio() > GameConfig.RIVAL_SNACK_AT:
		return false
	_snacked = true
	_snack_back = scheme
	scheme = Scheme.SNACK
	_t = GameConfig.RIVAL_SNACK_SEC
	_fx_t = 0.0
	body.velocity = Vector2.ZERO
	var world := body.get_parent()
	# (Higher than the usual texts: "ENRAGED!" may pop up in the same moment.)
	Fx.float_text(world, body.global_position + Vector2(0, -46), "MUNCH! MUNCH!", Color(0.6, 1.0, 0.6))
	_kill_tint()
	_tint_tween = body.sprite.create_tween()
	_tint_tween.tween_property(body.sprite, "modulate", SNACK_TINT, 0.2)
	Events.sfx_cue.emit(&"rival_snack", body.global_position)
	Events.rival_scheme.emit(&"snack_start", body.global_position)
	return true


func _snack_step(delta: float) -> void:
	body.velocity = Vector2.ZERO
	_t -= delta
	_fx_t -= delta
	if _fx_t <= 0.0:
		_fx_t = 0.26
		var mouth := body.global_position + Vector2(-8.0 if body.sprite.flip_h else 8.0, -34.0)
		Fx.burst(body.get_parent(), mouth, &"petals", Color(0.6, 0.75, 1.0), 0.35)
		Fx.pop(body.sprite, 0.08)
	if _t <= 0.0:
		_end_snack(false)


func _end_snack(interrupted: bool) -> void:
	_kill_tint()
	body.sprite.modulate = body.base_tint()
	scheme = _snack_back if _snack_back == Scheme.INDOORS and body.current_interior != null else Scheme.NONE
	var world := body.get_parent()
	var at := body.global_position
	if interrupted:
		Fx.float_text(world, at, "INTERRUPTED!", Color(1, 0.85, 0.4))
		return
	var amount := GameState.get_rival_snack_heal(body.health.max_health)
	body.health.heal(amount)
	Fx.float_text(world, at + Vector2(0, -20), tr("+%d HP") % amount, Color(0.55, 1.0, 0.55))
	Fx.burst(world, at + Vector2(0, -30), &"sparkle", Color(0.6, 1.0, 0.6), 1.2)
	Events.sfx_cue.emit(&"rival_snack_heal", at)
	Events.rival_scheme.emit(&"snack", at)


# --- Helpers ----------------------------------------------------------------------------------

## Night, the plain neighbor under his own AI, awake and in play.
func _ai_awake() -> bool:
	return body.boss == null and not body.is_piloted() and not body.is_knocked_out() \
		and not GameState.is_game_over and TimeManager.is_night() and body.is_physics_processing() \
		and (body.visible or _hidden)


## Is the player in `room` (null = outdoors)?
func _player_in(room: Interior) -> bool:
	var player := body._get_player()
	return player != null and player.current_interior == room


func _player_near(at: Vector2, radius: float) -> bool:
	var player := body._get_player()
	return player != null and player.current_interior == body.current_interior \
		and player.global_position.distance_to(at) <= radius


## After a hit: go for whoever did it (your villagers and turrets count as you).
func _turn_on(attacker: Node) -> void:
	var target := attacker as Node2D
	if target == null or not (target.is_in_group("player") or target.is_in_group("red_helper")):
		target = body._get_player()
	if target != null and body.state in [Neighbor.State.MARCH, Neighbor.State.ATTACK_HOUSE]:
		body._start_chase(target)


func _set_hidden(on: bool) -> void:
	if _hidden == on:
		return
	_hidden = on
	body.visible = not on
	_set_feet(not on)


func _set_feet(solid: bool) -> void:
	var feet := body.get_node_or_null("CollisionShape2D") as CollisionShape2D
	if feet != null:
		feet.set_deferred("disabled", not solid)


## The sprite hops `height` px up and comes down after `seconds` (the stomp's tell).
func _start_hop(height: float, seconds: float) -> void:
	_end_hop()
	_hopping = true
	body.duel._set_animator(true)
	var sprite := body.sprite
	_hop_tween = sprite.create_tween()
	_hop_tween.tween_property(sprite, "position:y", -height, seconds * 0.62).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	_hop_tween.tween_property(sprite, "position:y", 0.0, seconds * 0.38).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)


func _end_hop() -> void:
	if _hop_tween:
		_hop_tween.kill()
		_hop_tween = null
	if _hopping:
		_hopping = false
		body.sprite.position.y = 0.0
		body.duel._set_animator(false)


func _kill_tint() -> void:
	if _tint_tween:
		_tint_tween.kill()
		_tint_tween = null


func _clear_tell() -> void:
	if is_instance_valid(_tell):
		_tell.queue_free()
	_tell = null


## Every scheme off, looks back to normal (he stays where he is).
func _drop_everything() -> void:
	_clear_tell()
	_end_hop()
	_kill_tint()
	if scheme == Scheme.SNACK and body.sprite != null:
		body.sprite.modulate = body.base_tint()
	_set_hidden(false)
	_set_feet(true)
	scheme = Scheme.NONE
	ambush_fight = false
	hold_door = false
	_spot = null
	_room = null
	_detour = 0.0
