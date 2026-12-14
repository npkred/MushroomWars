extends Node
## v0.9 [VS] `Main/Players`: local player 2. Owns everything a second player brings:
##
##   who    GameState.session_mode + Controls.has_player2() decide (sync()):
##          coop + player 2   -> a Buddy (scenes/coop/buddy/) next to player 1
##          versus + player 2 -> a NeighborPilot child on the Neighbor (scenes/coop/versus/)
##          otherwise         -> nothing (solo stays exactly as it was)
##          A pad that joins while solo switches to co-op and back to solo when it leaves.
##   join   coop/versus without a player 2: the banner "PLAYER 2: press A"; A / START on
##          a pad that isn't player 1's (Controls.get_p1_last_pad()) joins
##          (Controls.join_player2), Enter joins on the shared keyboard
##          (Controls.join_player2_keyboard).
##   lost   player 2's pad unplugged: pause + "reconnect" card. It comes back -> play on;
##          A on another pad -> that one is player 2 now; player 1's pause -> go on alone.
##   camera split screen while two play (SplitScreen; split_enabled = false: one camera).
##   HUD    "P1" / "P2" name tags, P2Hud panel (bottom right), P2Banner.
##   doors  co-op: player 2 goes through every door with player 1 (Main moves player 1
##          on Events.travel_requested; the Buddy follows on Events.area_changed).
##   menu   a "PLAYER 2: OFF / CO-OP / VERSUS" button in the pause menu (added at runtime).
##   score  versus: points for each side (Events.versus_score_changed); the Town Hall
##          falling = BLUE WINS.

const BUDDY_SCENE := preload("res://scenes/coop/buddy/buddy.tscn")
const MODE_CYCLE: Array[StringName] = [&"solo", &"coop", &"versus"]
const MODE_NAMES := {&"solo": "OFF", &"coop": "CO-OP", &"versus": "VERSUS"}
const JOIN_KEYS: Array[Key] = [KEY_ENTER, KEY_KP_ENTER]
const PAUSE_BUTTON_COLOR := Color(0.95, 0.55, 0.2)

## Player 2's red mushroom in co-op (null otherwise).
var buddy: Buddy = null
## Player 2's controls on the neighbor in versus (null otherwise).
var pilot: NeighborPilot = null
var split: SplitScreen = null
var hud: P2Hud
var banner: P2Banner
## Versus points (player 1 = red, player 2 = blue).
var p1_points: int = 0
var p2_points: int = 0
## Split screen while two play; false = one shared camera on player 1 (tests, fallback).
var split_enabled: bool = true:
	set(value):
		split_enabled = value
		if is_inside_tree():
			sync()

var _p1_tag: NameTag = null
## True when the session went co-op because a pad joined while solo (back to solo on leave).
var _auto_mode: bool = false
var _door_pending: bool = false
var _door_wait: float = 0.0
## Player 2's pad that got unplugged (-1 = none).
var _lost_device: int = -1
var _paused_for_pad: bool = false
## The pad player 1 used last, as of the previous frame (the join press itself may
## already count as player 1's in Controls by the time we look).
var _p1_pad_before: int = -1
var _pause_button: Button = null


func _ready() -> void:
	add_to_group("local_players")
	process_mode = Node.PROCESS_MODE_ALWAYS
	hud = P2Hud.new()
	add_child(hud)
	banner = P2Banner.new()
	add_child(banner)
	Events.session_mode_changed.connect(_on_session_mode_changed)
	Events.local_player_joined.connect(_on_player_joined)
	Events.local_player_left.connect(_on_player_left)
	Events.travel_requested.connect(_on_travel_requested)
	Events.area_changed.connect(_on_area_changed)
	Events.player_knocked_out.connect(_on_p1_knocked_out)
	Events.building_wrecked.connect(_on_building_wrecked)
	Events.house_destroyed.connect(_on_house_destroyed)
	Events.enemy_knocked_out.connect(_on_enemy_knocked_out)
	Input.joy_connection_changed.connect(_on_joy_connection_changed)
	_p1_pad_before = Controls.get_p1_last_pad()
	sync.call_deferred()
	_add_pause_entry.call_deferred()


func _exit_tree() -> void:
	if _paused_for_pad and is_inside_tree():
		get_tree().paused = false


# --- Who plays ---------------------------------------------------------------------------

## Brings the scene in line with the session mode and player 2 (idempotent).
func sync() -> void:
	if not is_inside_tree():
		return
	var mode := GameState.session_mode
	var two := Controls.has_player2()
	if mode == &"solo" and two:
		# Solo was picked while player 2 was still joined (title screen): drop them.
		Controls.leave_player2()  # -> _on_player_left -> sync()
		return
	var player := _player()
	var neighbor := _neighbor()
	if mode == &"coop" and two and player != null:
		if not is_instance_valid(buddy):
			_spawn_buddy(player)
	elif is_instance_valid(buddy) or buddy != null:
		_remove_buddy()
	if mode == &"versus" and two and neighbor != null:
		if not is_instance_valid(pilot):
			_add_pilot(neighbor)
	elif is_instance_valid(pilot) or pilot != null:
		_remove_pilot()
	var target := get_p2_body()
	_set_view(player, target)
	if target != null:
		hud.show_for(target, mode)
	else:
		hud.hide_panel()
	_set_p1_tag(player if target != null else null)
	_update_banner()
	_update_pause_button()


## Player 2's character right now (the Buddy, the piloted Neighbor) or null.
func get_p2_body() -> Node2D:
	if is_instance_valid(buddy):
		return buddy
	if is_instance_valid(pilot):
		return pilot.body
	return null


func is_split() -> bool:
	return is_instance_valid(split) and split.is_active()


func _spawn_buddy(player: Node2D) -> void:
	buddy = BUDDY_SCENE.instantiate() as Buddy
	buddy.name = "Buddy"
	var interior: Interior = player.get(&"current_interior")
	buddy.position = player.global_position + GameConfig.BUDDY_SPAWN_OFFSET
	player.get_parent().add_child(buddy)
	buddy.enter_area(interior, player.global_position + GameConfig.BUDDY_SPAWN_OFFSET)
	Fx.burst(buddy.get_parent(), buddy.global_position, &"dust", Color.WHITE, 0.8)
	Events.show_message.emit("Player 2 joined as your buddy!")


func _remove_buddy() -> void:
	if is_instance_valid(buddy):
		buddy.remove_from_group("red_helper")
		buddy.remove_from_group("buddy")
		buddy.visible = false
		buddy.process_mode = Node.PROCESS_MODE_DISABLED
		buddy.queue_free()
	buddy = null


func _add_pilot(neighbor: Neighbor) -> void:
	pilot = NeighborPilot.new()
	neighbor.pilot = pilot
	neighbor.add_child(pilot)
	Events.show_message.emit("Player 2 is the blue neighbor! Flatten the Town Hall")


func _remove_pilot() -> void:
	if is_instance_valid(pilot):
		pilot.queue_free()
		if is_instance_valid(pilot.body) and pilot.body.pilot == pilot:
			pilot.body.pilot = null
	pilot = null


func _set_view(player: Node2D, target: Node2D) -> void:
	var want := split_enabled and target != null and player != null
	if want and is_instance_valid(split) and split.target == target and split.player == player:
		return
	var had := is_instance_valid(split)
	if had:
		split.release()
		split.queue_free()
		split = null
	if want:
		split = SplitScreen.new()
		split.setup(player, target)
		add_child(split)
	if want != had:
		Events.split_screen_changed.emit(want)


func _set_p1_tag(player: Node2D) -> void:
	if player == null:
		if is_instance_valid(_p1_tag):
			_p1_tag.queue_free()
		_p1_tag = null
		return
	if is_instance_valid(_p1_tag) and _p1_tag.get_parent() == player:
		return
	_p1_tag = NameTag.make("P1", GameConfig.P1_TAG_COLOR, 90.0)
	_p1_tag.name = "P1Tag"
	player.add_child(_p1_tag)


func _on_session_mode_changed(mode: StringName) -> void:
	_auto_mode = false
	p1_points = 0
	p2_points = 0
	Events.versus_score_changed.emit(p1_points, p2_points)
	if mode == &"solo" and Controls.has_player2():
		Controls.leave_player2()  # -> _on_player_left -> sync()
	sync()


func _on_player_joined(player: int, _device: int) -> void:
	if player != 2:
		return
	if GameState.session_mode == &"solo":
		GameState.set_session_mode(&"coop")
		_auto_mode = true
	_clear_lost()
	sync()


func _on_player_left(player: int) -> void:
	if player != 2:
		return
	_clear_lost()
	if _auto_mode:
		_auto_mode = false
		GameState.set_session_mode(&"solo")
	sync()


# --- Joining -----------------------------------------------------------------------------

func _wants_join() -> bool:
	return GameState.is_two_player() and not Controls.has_player2() and not GameState.is_game_over \
		and not get_tree().paused


func _update_banner() -> void:
	if not is_instance_valid(banner):
		return
	if _wants_join():
		var as_what := "the blue neighbor" if GameState.session_mode == &"versus" else "your buddy"
		banner.show_join("PLAYER 2: press A on a controller",
			tr("to play as %s  (or Enter: shared keyboard)") % as_what)
	else:
		banner.hide_join()


func _process(delta: float) -> void:
	_p1_pad_before = Controls.get_p1_last_pad()
	# The banner follows pauses / game over without a signal of its own.
	if banner.is_join_shown() != _wants_join():
		_update_banner()
	if _door_pending:
		_door_wait -= delta
		if _door_wait <= 0.0:  # Main didn't move player 1 after all
			_door_pending = false
			if is_instance_valid(buddy):
				buddy.frozen = false


func _input(event: InputEvent) -> void:
	if _lost_device >= 0:
		_input_while_lost(event)
		return
	if not _wants_join():
		return
	if event is InputEventJoypadButton:
		var button := event as InputEventJoypadButton
		if not button.pressed or not button.button_index in GameConfig.P2_JOIN_BUTTONS:
			return
		if button.device == _p1_pad_before:
			return
		get_viewport().set_input_as_handled()
		Controls.join_player2_keeping(button.device, _p1_pad_before)
		_release_p1_buttons()
	elif event is InputEventKey:
		var key := event as InputEventKey
		if key.pressed and not key.echo and key.physical_keycode in JOIN_KEYS:
			get_viewport().set_input_as_handled()
			Controls.join_player2_keyboard()


## The join press also went to player 1's actions (every pad is player 1's while solo):
## let go of them, or player 1 would keep "holding" the button.
func _release_p1_buttons() -> void:
	for action: StringName in Controls.PAD_LAYOUT:
		if InputMap.has_action(action) and Input.is_action_pressed(action):
			Input.action_release(action)


# --- Player 2's pad unplugged ------------------------------------------------------------

func _on_joy_connection_changed(device: int, connected: bool) -> void:
	if not connected and Controls.has_player2() and device == Controls.p2_pad \
			and not Controls.is_keyboard_player2():
		_pad_lost(device)
	elif connected and device == _lost_device:
		_clear_lost()
		Events.show_message.emit("Player 2 is back!")


func _pad_lost(device: int) -> void:
	_lost_device = device
	if not get_tree().paused:
		get_tree().paused = true
		_paused_for_pad = true
	banner.show_alert("PLAYER 2'S CONTROLLER IS GONE",
		tr("Plug it back in, or press A on another controller.\nPlayer 1: %s = play on alone.") % Controls.prompt(&"pause"))


func _clear_lost() -> void:
	if _lost_device < 0 and not _paused_for_pad:
		return
	_lost_device = -1
	banner.hide_alert()
	if _paused_for_pad:
		_paused_for_pad = false
		get_tree().paused = false


func _input_while_lost(event: InputEvent) -> void:
	if event is InputEventJoypadButton and (event as InputEventJoypadButton).pressed \
			and (event as InputEventJoypadButton).button_index in GameConfig.P2_JOIN_BUTTONS \
			and Controls.player_of_device(event.device) != 1:
		get_viewport().set_input_as_handled()
		Controls.join_player2(event.device)  # -> _on_player_joined -> _clear_lost()
	elif event.is_action_pressed(&"pause"):
		get_viewport().set_input_as_handled()
		_play_on_alone()


## Player 2 is gone for good: back to solo.
func _play_on_alone() -> void:
	_clear_lost()
	GameState.set_session_mode(&"solo")  # also drops player 2 (Controls.leave_player2)


# --- Doors (co-op: both go) --------------------------------------------------------------

func _on_travel_requested(_destination: Vector2, _interior: Node) -> void:
	if not is_instance_valid(buddy):
		return
	_door_pending = true
	_door_wait = GameConfig.DOOR_FADE_SEC * 4.0 + 0.5
	buddy.frozen = true


func _on_area_changed(interior: Node) -> void:
	if not is_instance_valid(buddy):
		return
	var player := _player()
	if player == null:
		return
	# A door (both go) or player 1 respawned somewhere else: player 2 comes along.
	if _door_pending or buddy.current_interior != interior:
		buddy.enter_area(interior as Interior, player.global_position + GameConfig.BUDDY_SPAWN_OFFSET)
		if is_instance_valid(split):
			split.snap()
	if _door_pending:
		_door_pending = false
		await Fx.node_timer(self, GameConfig.DOOR_FADE_SEC)
		if is_instance_valid(buddy):
			buddy.frozen = false


# --- Versus score ------------------------------------------------------------------------

func _versus() -> bool:
	return GameState.session_mode == &"versus" and is_instance_valid(pilot)


func _score(p1: int, p2: int, text: String = "") -> void:
	p1_points += p1
	p2_points += p2
	Events.versus_score_changed.emit(p1_points, p2_points)
	if text != "":
		Events.callout.emit(text, &"epic")


func _on_p1_knocked_out() -> void:
	if _versus():
		_score(0, GameConfig.VS_POINTS_P1_KO, "P2 KO!")


func _on_building_wrecked(_site_id: String) -> void:
	if _versus():
		_score(0, GameConfig.VS_POINTS_WRECK)


func _on_house_destroyed(team: int) -> void:
	if _versus() and team == GameConfig.Team.RED:
		_score(0, GameConfig.VS_POINTS_TOWN_HALL, "BLUE WINS!")


func _on_enemy_knocked_out(_enemy: Node, _at: Vector2, kind: StringName) -> void:
	if _versus() and (kind == &"neighbor" or kind == &"boss"):
		_score(GameConfig.VS_POINTS_NEIGHBOR_KO, 0, "P1 KO!")


# --- Pause menu entry ----------------------------------------------------------------------

## A "PLAYER 2" button in the HUD's pause menu (before SAVE & QUIT). Skipped quietly if
## the menu looks different.
func _add_pause_entry() -> void:
	var vbox := get_node_or_null(^"../HUD/PausePanel/VBox") as VBoxContainer
	if vbox == null:
		var hud_node := get_node_or_null(^"../HUD")
		if hud_node:
			var panel := hud_node.find_child("PausePanel", true, false)
			if panel:
				vbox = panel.get_node_or_null(^"VBox") as VBoxContainer
	if vbox == null:
		return
	_pause_button = Button.new()
	_pause_button.name = "Player2Button"
	_pause_button.custom_minimum_size = Vector2(0, 74)
	_pause_button.focus_mode = Control.FOCUS_ALL
	MetaStyle.style_button(_pause_button, PAUSE_BUTTON_COLOR, 30, 18)
	_pause_button.pressed.connect(cycle_mode)
	var quit := vbox.get_node_or_null(^"SaveQuitButton")
	vbox.add_child(_pause_button)
	if quit:
		vbox.move_child(_pause_button, quit.get_index())
	_update_pause_button()


## The pause-menu button: solo -> co-op -> versus -> solo.
func cycle_mode() -> void:
	var i := MODE_CYCLE.find(GameState.session_mode)
	GameState.set_session_mode(MODE_CYCLE[(i + 1) % MODE_CYCLE.size()])
	UiKit.cue(&"ui_tab")


func _update_pause_button() -> void:
	if not is_instance_valid(_pause_button):
		return
	var text := tr("PLAYER 2: %s") % tr(MODE_NAMES.get(GameState.session_mode, "OFF"))
	if GameState.is_two_player() and not Controls.has_player2():
		text += " (press A)"
	_pause_button.text = text


func get_pause_button() -> Button:
	return _pause_button


# --- Helpers -----------------------------------------------------------------------------

func _player() -> Node2D:
	return get_tree().get_first_node_in_group("player") as Node2D


func _neighbor() -> Neighbor:
	for node in get_tree().get_nodes_in_group("enemy"):
		if node is Neighbor:
			return node as Neighbor
	return null
