extends CanvasLayer
## v0.9 [ONB] Main/Tutorial: the guided first day + night, first-time hints and the start
## of the HUD reveal. CanvasLayer 6 (above the menus, under the pause popups on 7),
## process ALWAYS so it can talk over the shop / Town Hall menus.
##
## GUIDED TUTORIAL (a new game while settings.cfg [tutorial] enabled and not done):
##   day 1   walk -> plant -> water -> grow -> harvest -> sell (shop) -> buy something
##           -> free time -> "night is coming"
##   night 1 attack -> dodge roll -> hold until dawn
##   day 2   Town Hall (T) -> day jobs -> "you're ready"
## Every step finishes on a real event (progress_made from YOUR farm actions, sell, a
## purchase, player_hit_landed, a roll, dawn, the town menu opening, villager_jobs_changed)
## or on state (a bloom, the clock). Steps already done earlier are skipped. A bubble
## shows the step with the buttons of the device in use (Controls.prompt(), redrawn on
## Events.input_device_changed); an arrow + soft highlight point at the world target or
## HUD widget. "SKIP TUTORIAL" in the bubble and in the pause menu (keyboard / pad).
## While the farm steps run, the day-1 clock waits (GameConfig.ONB_DAY_HOLD_SEC) and the
## villagers' day jobs and the day's surprise events (supply drop) hold off, so the
## first minutes are yours. The reached step is saved: a loaded day-1 save resumes.
##
## FIRST-TIME HINTS (once per profile, [hints]): villagers start working, first gun,
## first blood moon, first perk card, first empty lot nearby, first wrecked building.
##
## HUD REVEAL: when the tutorial starts it emits Events.hud_reveal_started (the HUD hides
## its late parts) and asks for parts as they start to matter (hud_reveal_requested);
## when it ends everything shows. A loaded later save never starts it: full HUD.
##
## Scripted (-s) runs: everything is OFF unless a test sets enabled_override /
## hints_override (then calls restart()). Settings live in Onboarding (settings.cfg).

## step id -> phase (&"day" day 1, &"night" night 1, &"dawn" day 2), texts and button caps.
## caps: [[cap key, caption], ...] (cap keys: see _cap_names()). quiet = medal toasts wait.
const STEPS: Array[Dictionary] = [
	{"id": &"walk", "phase": &"day", "title": "WELCOME TO THE FEUD!", "quiet": true,
		"text": "This is your farm. The guy next door is trouble. Take a little walk first!",
		"caps": [[&"move", "Walk"]]},
	{"id": &"plant", "phase": &"day", "title": "PLANT A SEED", "quiet": true,
		"text": "Stand on an empty spot of your field. A seed costs 1 coin. (The day waits for you.)",
		"caps": [[&"interact", "Plant"]]},
	{"id": &"water", "phase": &"day", "title": "WATER IT", "quiet": true,
		"text": "Seeds only grow while they're wet. Water the dry plant.",
		"caps": [[&"interact", "Water"]]},
	{"id": &"grow", "phase": &"day", "title": "PLANT A FEW MORE", "quiet": true,
		"text": "While it grows: plant and water more spots. Hold the button to do a whole row.",
		"caps": [[&"interact", "Hold: plant / water"]]},
	{"id": &"harvest", "phase": &"day", "title": "HARVEST!", "quiet": true,
		"text": "It bloomed! Pick the flowers.",
		"caps": [[&"interact", "Harvest"]]},
	{"id": &"sell", "phase": &"day", "title": "SELL AT THE SHOP", "quiet": true,
		"text": "Take your flowers to the shop and sell them for coins.",
		"menu_text": "Sell all your flowers: the button up there!",
		"caps": [[&"interact", "Enter / talk"], [&"click", "Sell all"]]},
	{"id": &"buy", "phase": &"day", "title": "BUY SOMETHING", "quiet": true,
		"text": "Coins buy guns, upgrades and buildings. A Spore Pistol is great for tonight!",
		"menu_text": "Buy anything you can pay for. A Spore Pistol is great for tonight!",
		"caps": [[&"click", "Buy"], [&"pause", "Close"]]},
	{"id": &"free", "phase": &"day", "title": "FREE TIME", "quiet": false,
		"text": "Farm more, chop a tree for wood, explore. Night falls when the clock runs out.",
		"caps": [[&"interact", "Chop / farm"]]},
	{"id": &"dusk", "phase": &"day", "title": "NIGHT IS COMING!", "quiet": false,
		"text": "Raiders attack your Town Hall at night. If it falls, it's game over!",
		"caps": []},
	{"id": &"attack", "phase": &"night", "title": "FIGHT BACK!", "quiet": true,
		"text": "Raiders come from the east. Hit them before they hit your village!",
		"caps": [[&"aim", "Aim"], [&"attack", "Attack"]]},
	{"id": &"roll", "phase": &"night", "title": "DODGE ROLL", "quiet": true,
		"text": "Nothing can hit you mid-roll. Roll when an enemy glows to wind up!",
		"caps": [[&"dodge", "Roll"]]},
	{"id": &"defend", "phase": &"night", "title": "HOLD UNTIL DAWN", "quiet": false,
		"text": "Keep the Town Hall standing. Bonus: smash HIS house (far east) for coins!",
		"caps": [[&"attack", "Attack"], [&"dodge", "Roll"]]},
	{"id": &"town", "phase": &"dawn", "title": "YOUR TOWN HALL", "quiet": true,
		"text": "You made it! The Town Hall levels up your village: new guns, buildings and lots.",
		"caps": [[&"open_town", "Town Hall"]]},
	{"id": &"jobs", "phase": &"dawn", "title": "DAY JOBS", "quiet": true,
		"text": "Villagers farm and chop wood for you by day. Choose how many do what.",
		"menu_text": "DAY JOBS: villagers farm and chop for you. Try the - / + buttons.",
		"caps": [[&"click", "-  /  +"], [&"pause", "Close"]]},
	{"id": &"finish", "phase": &"dawn", "title": "YOU'RE READY!", "quiet": false,
		"text": "Daily goals (top left) pay extra. Win the feud: survive the final night, or flatten his house on 3 different nights!",
		"caps": []},
]

## First-time hints (shown once per profile).
const HINTS := {
	&"jobs": {"title": "YOUR VILLAGERS ARE WORKING",
		"text": "By day they farm your fields and chop trees. Choose who does what at the Town Hall.",
		"caps": [[&"open_town", "Day jobs"]]},
	&"gun": {"title": "YOU GOT A GUN!",
		"text": "Guns hurt raiders at night. An empty gun reloads by itself; dawn refills them all.",
		"caps": [[&"aim", "Aim"], [&"attack", "Fire"], [&"reload", "Reload"], [&"weapons", "Switch"]]},
	&"blood_moon": {"title": "BLOOD MOON!",
		"text": "Tougher enemies, bigger waves, double rewards... and the neighbor hulks out into MEGA BLUE!",
		"caps": [[&"dodge", "Roll his slams"]]},
	&"perk": {"title": "LEVEL UP: PICK A PERK",
		"text": "Each card makes you stronger for the rest of this run. Rarer cards show up at higher levels.",
		"caps": [[&"perk", "Pick a card"]]},
	&"lot": {"title": "AN EMPTY LOT",
		"text": "Build here: huts bring workers, homes bring villagers, defenses shoot raiders. Coins + wood.",
		"caps": [[&"interact", "Build"]]},
	&"wrecked": {"title": "A BUILDING WAS WRECKED",
		"text": "Wrecked buildings stop working until dawn, then they're rebuilt for free. Guard them!",
		"caps": []},
}
const HINT_ORDER: Array[StringName] = [&"jobs", &"gun", &"blood_moon", &"perk", &"lot", &"wrecked"]

## Bubble slots (screen px): bottom edge of the bottom slot, top of the top slot by day /
## at night (under the clock and the wave badge), top of the docked slot over a menu.
const BOTTOM_SLOT_Y := 916.0
const TOP_SLOT_Y_DAY := 150.0
const TOP_SLOT_Y_NIGHT := 222.0
const MENU_SLOT_Y := 40.0
const SLOT_HOLD_SEC := 1.5

## -1 = auto (setting + not scripted), 0 = off, 1 = on, 2 = the settings decide even in a
## scripted run (tests of the real-game rules). Call restart() after.
var enabled_override: int = -1
## Same values for the first-time hints.
var hints_override: int = -1
## Tests: false = the day-1 clock never waits.
var hold_clock: bool = true

var active: bool = false
var step_index: int = -1
var step_id: StringName = &""
## What the player did since the tutorial started (plant, water, harvest, sell, buy,
## hit, roll, town, town_closed, jobs, click).
var counts: Dictionary = {}
var hint_queue: Array[StringName] = []
var current_hint: StringName = &""

var _root: Control
var _bubble: TutorialBubble
var _hint_card: TutorialBubble
var _pointer: TutorialPointer
## Seconds left before the next step shows (the "NICE!" gap / the dawn delay).
var _gap: float = 0.0
var _step_time: float = 0.0
var _walked: float = 0.0
var _last_player_pos: Vector2 = Vector2.INF
var _hint_time: float = 0.0
var _since_start: float = 0.0
var _poll: float = 0.0
var _top_slot: bool = false
var _slot_hold: float = 0.0
var _jobs_paused: bool = false
var _fun_paused: bool = false
var _hints_on: bool = false
var _ended: bool = false
var _shown_step: StringName = &""
var _hide_in: float = 0.0
## Seconds the day-1 clock has been held at ONB_DAY_HOLD_SEC.
var _held_for: float = 0.0


func _ready() -> void:
	layer = 6
	process_mode = Node.PROCESS_MODE_ALWAYS
	add_to_group("tutorial")
	_root = Control.new()
	_root.name = "Root"
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(_root)
	_pointer = TutorialPointer.new()
	_pointer.name = "Pointer"
	_root.add_child(_pointer)
	_pointer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_hint_card = TutorialBubble.new(&"hint")
	_hint_card.name = "HintCard"
	_root.add_child(_hint_card)
	_bubble = TutorialBubble.new(&"step")
	_bubble.name = "StepBubble"
	_root.add_child(_bubble)
	_bubble.skip_pressed.connect(skip)
	_bubble.clicked.connect(func() -> void: _count(&"click"))
	_hint_card.clicked.connect(_close_hint)

	Events.progress_made.connect(_on_progress_made)
	Events.weapon_purchased.connect(_on_weapon_purchased)
	Events.weapon_equipped.connect(_on_weapon_equipped)
	Events.upgrade_purchased.connect(func(_id: StringName, _l: int) -> void: _count(&"buy"))
	Events.building_built.connect(func(_s: String, _b: StringName) -> void: _count(&"buy"))
	Events.village_level_changed.connect(func(_l: int, up: bool) -> void:
		if up:
			_count(&"buy"))
	Events.player_hit_landed.connect(func(_t: Node, _d: int, _c: bool) -> void: _count(&"hit"))
	Events.villager_jobs_changed.connect(func(_f: int, _w: int) -> void: _count(&"jobs"))
	Events.menu_visibility_changed.connect(_on_menu_visibility_changed)
	Events.input_device_changed.connect(func(_p: int, _pad: bool) -> void: _refresh_caps())
	Events.night_started.connect(_on_night_started)
	Events.perk_choice_requested.connect(func(_c: Array) -> void: queue_hint(&"perk"))
	Events.perk_chosen.connect(func(_id: StringName) -> void:
		hint_queue.erase(&"perk")
		if current_hint == &"perk":
			_close_hint())
	Events.building_wrecked.connect(func(_s: String) -> void: queue_hint(&"wrecked"))
	Events.game_over.connect(func(_r: String) -> void: _stop(false))
	Events.onboarding_setting_changed.connect(_on_setting_changed)
	restart()


func _exit_tree() -> void:
	MedalToast.held = false
	_release_world()


## (Re)decides whether the guided tutorial and the hints run for this world, from the
## settings, the overrides and the game state (new game / loaded save). Tests call it.
func restart() -> void:
	_release_world()
	active = false
	_ended = false
	step_index = -1
	step_id = &""
	counts = {}
	_gap = 0.0
	_walked = 0.0
	_last_player_pos = Vector2.INF
	_since_start = 0.0
	_held_for = 0.0
	hint_queue.clear()
	current_hint = &""
	_shown_step = &""
	_hide_in = 0.0
	_bubble.visible = false
	_hint_card.visible = false
	_pointer.clear()
	MedalToast.held = false
	_hints_on = _hints_wanted()
	var start := _start_index() if _tutorial_wanted() else -1
	if start < 0:
		Events.hud_reveal_requested.emit(&"all")
		return
	active = true
	Events.hud_reveal_started.emit()
	_enter_step(start, true)


func is_active() -> bool:
	return active


func get_step() -> StringName:
	return step_id


func step_count() -> int:
	return STEPS.size()


## Medal toasts wait while this is true: an instruction step is up (or coming right
## after the "NICE!"). Free time, dusk, holding the night and the last step let them out.
func is_quiet() -> bool:
	return active and step_index >= 0 and bool(STEPS[step_index].quiet)


## Bottom edge of the step bubble when it sits in the top slot (0 = not up there), so
## the HUD can drop its messages and the callouts below it.
func get_top_bubble_bottom() -> float:
	if _bubble.visible and _top_slot and not _menu_open():
		return _bubble.position.y + _bubble.size.y
	return 0.0


## Ends the tutorial for good (bubble SKIP, pause menu SKIP TUTORIAL).
func skip() -> void:
	if not active:
		return
	Onboarding.set_tutorial_done(true)
	_stop(true)
	Events.show_message.emit("Tutorial skipped. Settings > Tutorial hints brings it back.")


## Jumps to a step (tests and screenshot scripts); what was done before is forgotten.
func force_step(id: StringName) -> void:
	var i := _index_of(id)
	if i < 0:
		return
	counts = {}
	_walked = 0.0
	if not active:
		active = true
		_ended = false
		Events.hud_reveal_started.emit()
	_enter_step(i, true)


## A first-time hint, once per profile (queued; one at a time).
func queue_hint(id: StringName) -> void:
	if not _hints_on or not HINTS.has(id) or Onboarding.hint_seen(id):
		return
	if id == current_hint or hint_queue.has(id):
		return
	hint_queue.append(id)


# --- Decisions -------------------------------------------------------------------------

func _tutorial_wanted() -> bool:
	if enabled_override == 0 or enabled_override == 1:
		return enabled_override == 1
	if enabled_override < 0 and Onboarding.is_scripted_run():
		return false
	# Co-op / versus: the guided steps follow player 1 only, so they stay off (hints still show).
	if GameState.is_two_player():
		return false
	return Onboarding.is_enabled() and not Onboarding.is_tutorial_done()


func _hints_wanted() -> bool:
	if hints_override == 0 or hints_override == 1:
		return hints_override == 1
	if hints_override < 0 and Onboarding.is_scripted_run():
		return false
	return Onboarding.is_enabled()


## Where a (new or loaded) world starts the tutorial; -1 = not at all.
func _start_index() -> int:
	var day := GameState.day_number
	if day == 1 and TimeManager.is_day():
		if TimeManager.time_left >= GameConfig.DAY_LENGTH_SEC - 0.01:
			return 0  # a brand-new game
		var saved := _index_of(Onboarding.saved_step())
		return saved if saved >= 0 and STEPS[saved].phase == &"day" else 0
	if day == 1:
		return _first_of(&"night")
	if day == 2 and TimeManager.is_day():
		var saved := _index_of(Onboarding.saved_step())
		return _first_of(&"dawn") if saved >= _first_of(&"night") else -1
	return -1


func _index_of(id: StringName) -> int:
	for i in STEPS.size():
		if STEPS[i].id == id:
			return i
	return -1


func _first_of(phase: StringName) -> int:
	for i in STEPS.size():
		if STEPS[i].phase == phase:
			return i
	return -1


# --- Steps ----------------------------------------------------------------------------

func _enter_step(i: int, immediate: bool = false) -> void:
	step_index = i
	step_id = STEPS[i].id
	_step_time = 0.0
	if step_id == &"jobs":
		counts.erase(&"jobs")
		counts.erase(&"town_closed")
	if step_id == &"finish":
		counts.erase(&"click")
	if not Onboarding.is_scripted_run() or Onboarding.settings_path != "":
		Onboarding.save_step(step_id)
	_apply_world_holds()
	match step_id:
		&"dusk":
			Events.hud_reveal_requested.emit(&"bars")
		&"attack":
			Events.hud_reveal_requested.emit(&"weapon")
			Events.hud_reveal_requested.emit(&"bars")
		&"town":
			Events.hud_reveal_requested.emit(&"village")
	Events.tutorial_step_changed.emit(step_id, i + 1, STEPS.size())
	if immediate:
		_gap = 0.0
		_show_step()


## Steps already done (you planted before being asked) pass without a word.
func _skip_done_steps() -> void:
	while active and _is_step_done():
		if step_index >= STEPS.size() - 1:
			Onboarding.set_tutorial_done(true)
			_stop(false)
			return
		_enter_step(step_index + 1, false)


func _show_step() -> void:
	var s: Dictionary = STEPS[step_index]
	var compact := _menu_open()
	_bubble.set_compact(compact)
	var text: String = s.get("menu_text", s.text) if compact else _step_text(s)
	_bubble.show_text(s.title, text, [] if compact else _caps(s.caps), "%d / %d" % [step_index + 1, STEPS.size()])
	if _shown_step != step_id:
		_shown_step = step_id
		UiKit.cue(&"tutorial_step")


func _step_text(s: Dictionary) -> String:
	if s.id == &"attack":
		var player := _player()
		if player and player.has_method("has_gun_out") and player.has_gun_out():
			return "Raiders come from the east. Aim and shoot them before they reach your village!"
	return s.text


func _complete_step() -> void:
	var finished_id := step_id
	UiKit.cue(&"tutorial_done")
	_pointer.clear()
	if step_index >= STEPS.size() - 1:
		_bubble.show_done("ALL DONE!")
		Onboarding.set_tutorial_done(true)
		_stop(false)
		return
	_bubble.show_done(["NICE!", "GREAT!", "WELL DONE!"][step_index % 3])
	var next := step_index + 1
	_gap = GameConfig.ONB_STEP_GAP_SEC
	if finished_id == &"defend":
		_gap = GameConfig.ONB_DAWN_DELAY_SEC
	step_index = next
	step_id = STEPS[next].id
	_step_time = 0.0
	_enter_step(next, false)


func _is_step_done() -> bool:
	match step_id:
		&"walk":
			return _walked >= GameConfig.ONB_WALK_DISTANCE
		&"plant", &"water", &"harvest", &"sell", &"buy", &"roll", &"jobs":
			return _did(step_id)
		&"grow":
			return _did(&"harvest") or _find_spot(&"bloom") != null
		&"free":
			return not TimeManager.is_day() or GameState.day_number >= 2 \
				or TimeManager.time_left <= GameConfig.ONB_DUSK_WARN_SEC
		&"dusk":
			return not TimeManager.is_day() or GameState.day_number >= 2
		&"attack":
			return _did(&"hit") or GameState.day_number >= 2
		&"defend":
			return GameState.day_number >= 2 and TimeManager.is_day()
		&"town":
			return _did(&"town") or _town_menu_open()
		&"finish":
			return _did(&"click") or _step_time >= GameConfig.ONB_INFO_STEP_SEC
	return false


func _did(what: StringName) -> bool:
	if what == &"jobs":
		return int(counts.get(&"jobs", 0)) > 0 or int(counts.get(&"town_closed", 0)) > 0
	return int(counts.get(what, 0)) > 0


func _count(what: StringName) -> void:
	counts[what] = int(counts.get(what, 0)) + 1


## Steps of a phase that is over (the night came, dawn came) are skipped.
func _catch_up_phase() -> void:
	var phase: StringName = STEPS[step_index].phase
	if phase == &"day" and (TimeManager.is_night() or GameState.day_number >= 2):
		var target := _first_of(&"night") if GameState.day_number == 1 else _first_of(&"dawn")
		if step_id != &"dusk" or GameState.day_number >= 2:
			_enter_step(target, true)
	elif phase == &"night" and GameState.day_number >= 2 and step_id != &"defend":
		_enter_step(_index_of(&"defend"), true)


func _stop(skipped: bool) -> void:
	if not active:
		return
	active = false
	_ended = true
	step_id = &""
	_pointer.clear()
	MedalToast.held = false
	_release_world()
	if skipped:
		_bubble.hide_bubble()
	else:
		_hide_in = 1.4  # let "ALL DONE!" show for a moment
	Events.hud_reveal_requested.emit(&"all")
	Events.tutorial_step_changed.emit(&"", 0, STEPS.size())
	Events.tutorial_finished.emit(skipped)


# --- Holding the world still for the farm steps ------------------------------------------

## Day-1 farm steps: no villager day jobs and no surprise events yet (the clock waits too).
func _apply_world_holds() -> void:
	var farm_steps: bool = active and STEPS[step_index].phase == &"day" and step_index < _index_of(&"free")
	var village := get_tree().get_first_node_in_group("red_village")
	if village and "jobs_enabled_override" in village:
		if farm_steps and not _jobs_paused and int(village.jobs_enabled_override) < 0:
			village.jobs_enabled_override = 0
			_jobs_paused = true
		elif not farm_steps and _jobs_paused:
			village.jobs_enabled_override = -1
			_jobs_paused = false
	var fun := get_tree().get_first_node_in_group("fun_director")
	if fun and "auto_events" in fun:
		if farm_steps and not _fun_paused and bool(fun.auto_events):
			fun.auto_events = false
			_fun_paused = true
		elif not farm_steps and _fun_paused:
			fun.auto_events = true
			_fun_paused = false


func _release_world() -> void:
	if not is_inside_tree():
		return
	var village := get_tree().get_first_node_in_group("red_village")
	if _jobs_paused and village:
		village.jobs_enabled_override = -1
	_jobs_paused = false
	var fun := get_tree().get_first_node_in_group("fun_director")
	if _fun_paused and fun:
		fun.auto_events = true
	_fun_paused = false


func _hold_clock() -> void:
	if not hold_clock or not active or step_index < 0 or GameState.day_number != 1 or not TimeManager.is_day():
		return
	if step_index >= _index_of(&"free"):
		return
	if TimeManager.time_left < GameConfig.ONB_DAY_HOLD_SEC:
		# Nobody gets stuck (no coins for anything?): after a while the day goes on.
		_held_for += get_process_delta_time()
		if _held_for <= GameConfig.ONB_DAY_HOLD_MAX_SEC:
			TimeManager.time_left = GameConfig.ONB_DAY_HOLD_SEC


# --- Every frame ------------------------------------------------------------------------

func _process(delta: float) -> void:
	_since_start += delta
	if _hide_in > 0.0:
		_hide_in -= delta
		if _hide_in <= 0.0 and not active:
			_bubble.hide_bubble()
	if active:
		_track_player()
		_hold_clock()
		if _gap > 0.0:
			_gap -= delta
			if _gap <= 0.0:
				_skip_done_steps()
				if active:
					_show_step()
		else:
			_step_time += delta
			_catch_up_phase()
			if active and _is_step_done():
				_complete_step()
	_poll -= delta
	if _poll <= 0.0:
		_poll = 0.5
		_poll_hints()
	_update_hint(delta)
	_layout()
	MedalToast.held = is_quiet()


func _track_player() -> void:
	var player := _player()
	if player == null:
		return
	var pos := player.global_position
	if _last_player_pos != Vector2.INF and not get_tree().paused:
		var d := pos.distance_to(_last_player_pos)
		if d < 60.0:  # doors teleport you: not a walk
			_walked += d
		if player.has_method("is_rolling") and player.is_rolling():
			_count(&"roll")
	_last_player_pos = pos


func _layout() -> void:
	var view := _root.get_viewport_rect().size
	var menu := _menu_open()
	var hud_paused := _hud_paused()
	var show_bubble := active and step_index >= 0 and not hud_paused \
		and (not get_tree().paused or _step_allows_menu())
	if _bubble.visible and not show_bubble and not _bubble.is_showing_done():
		_bubble.visible = false
	elif show_bubble and _gap <= 0.0 and (not _bubble.visible or _bubble.compact != menu):
		_show_step()  # back after a menu / pause, or a menu opened or closed
	elif show_bubble and not _bubble.visible and _bubble.is_showing_done():
		_bubble.visible = true
	# The target (world point or screen rect) for the arrow.
	var target := _step_target() if (show_bubble and _gap <= 0.0) else {}
	if target.is_empty():
		_pointer.clear()
	elif target.has("rect"):
		_pointer.point_at_rect(target.rect)
	else:
		_pointer.point_at_world(target.point)
	# Bubble slot: docked over a menu, else bottom-centre unless the target is there.
	var bsize := _bubble.get_combined_minimum_size()
	var x := (view.x - bsize.x) / 2.0
	var y := view.y * (BOTTOM_SLOT_Y / 1080.0) - bsize.y
	_slot_hold = maxf(0.0, _slot_hold - get_process_delta_time())
	if menu:
		y = MENU_SLOT_Y
		x = clampf(view.x / 2.0 - bsize.x / 2.0, 640.0, view.x - bsize.x - 640.0) if view.x > 1900.0 else x
	else:
		var bottom_rect := Rect2(Vector2(x, y), bsize).grow(40.0)
		var hit := false
		if not target.is_empty():
			hit = bottom_rect.intersects(target.rect) if target.has("rect") else bottom_rect.has_point(target.point)
		if _slot_hold <= 0.0 and hit != _top_slot:
			_top_slot = hit
			_slot_hold = SLOT_HOLD_SEC
		if _top_slot:
			y = TOP_SLOT_Y_NIGHT if TimeManager.is_night() else TOP_SLOT_Y_DAY
	_bubble.position = Vector2(x, y).round()
	# The hint card: above the step bubble at the bottom, else bottom-centre.
	if _hint_card.visible:
		var hsize := _hint_card.get_combined_minimum_size()
		var hy := view.y * (BOTTOM_SLOT_Y / 1080.0) - hsize.y
		if _bubble.visible and not _top_slot and not menu:
			hy = _bubble.position.y - hsize.y - 14.0
		if current_hint == &"perk":
			hy = view.y - hsize.y - 10.0  # under the perk cards, not over them
		_hint_card.position = Vector2((view.x - hsize.x) / 2.0, hy).round()
		_hint_card.visible = not hud_paused


## Steps that talk over a menu: sell / buy in the shop (or a build menu), the town ones.
func _step_allows_menu() -> bool:
	match step_id:
		&"sell", &"buy":
			return _is_open(&"ShopMenu") or _is_open(&"BuildMenu") or _is_open(&"TownMenu")
		&"town", &"jobs", &"finish":
			return _is_open(&"TownMenu")
	return false


## {point: screen pos} for a world target, {rect: Rect2} for a widget; {} = none.
func _step_target() -> Dictionary:
	match step_id:
		&"plant":
			return _world(_find_spot(&"empty"))
		&"water":
			return _world(_find_spot(&"thirsty"))
		&"grow":
			var s := _find_spot(&"thirsty")
			return _world(s if s else _find_spot(&"empty"))
		&"harvest":
			return _world(_find_spot(&"bloom"))
		&"sell":
			if _is_open(&"ShopMenu"):
				var shop := _main_child(&"ShopMenu")
				return _rect(shop.get("sell_button") as Control)
			return _shop_target()
		&"buy":
			if _is_open(&"ShopMenu"):
				var shop := _main_child(&"ShopMenu")
				return _rect(shop.find_child("Card_pistol", true, false) as Control) if not GameState.owns_weapon(&"pistol") else {}
			if _is_open(&"BuildMenu") or _is_open(&"TownMenu"):
				return {}
			return _shop_target()
		&"free":
			return _hud_rect(&"clock")
		&"dusk":
			return _hud_rect(&"house_bar")
		&"attack":
			return _world(_nearest_enemy())
		&"defend":
			return _hud_rect(&"house_bar")
		&"town":
			if _is_open(&"TownMenu"):
				return {}
			var board := get_tree().get_first_node_in_group("town_hall_board") as Node2D
			return _world(board)
		&"jobs":
			if _is_open(&"TownMenu"):
				return _rect(_main_child(&"TownMenu").find_child("Jobs", true, false) as Control)
			return {}
	return {}


func _shop_target() -> Dictionary:
	var player := _player()
	if player and player.get("current_interior") != null:
		var interior := player.get("current_interior") as Node
		if interior.name == &"ShopInterior":
			return _world(interior.get_node_or_null("Shopkeeper") as Node2D)
		return _world(interior.get_node_or_null("ExitDoor") as Node2D)
	return _world(get_parent().get_node_or_null("Overworld/YSort/Shop") as Node2D)


func _world(node: Node2D) -> Dictionary:
	if node == null or not node.is_inside_tree() or not node.is_visible_in_tree():
		return {}
	return {"point": node.get_global_transform_with_canvas().origin}


func _rect(c: Control) -> Dictionary:
	if c == null or not c.is_inside_tree() or not c.is_visible_in_tree():
		return {}
	return {"rect": c.get_global_rect()}


func _hud_rect(part: StringName) -> Dictionary:
	var hud := get_tree().get_first_node_in_group("hud")
	if hud == null or not hud.has_method("get_part_rect"):
		return {}
	var r: Rect2 = hud.get_part_rect(part)
	return {} if r.size == Vector2.ZERO else {"rect": r}


## The nearest red crop spot that is &"empty", &"thirsty" or &"bloom" (unlocked fields).
func _find_spot(state: StringName) -> Node2D:
	var player := _player()
	var from := player.global_position if player else Vector2.ZERO
	var best: Node2D = null
	var best_d := INF
	for plot in get_tree().get_nodes_in_group("red_plot"):
		if plot.has_method("is_unlocked") and not plot.is_unlocked():
			continue
		for spot in plot.spots:
			var ok := false
			match state:
				&"empty":
					ok = spot.stage == 0
				&"thirsty":
					ok = spot.stage > 0 and spot.stage < 5 and spot.is_thirsty()
				&"bloom":
					ok = spot.stage == 5
			if ok:
				var d: float = from.distance_squared_to(spot.global_position)
				if d < best_d:
					best_d = d
					best = spot
	return best


func _nearest_enemy() -> Node2D:
	var player := _player()
	if player == null:
		return null
	var best: Node2D = null
	var best_d := INF
	for e in get_tree().get_nodes_in_group("enemy"):
		var n := e as Node2D
		if n == null or not n.is_visible_in_tree() or not GameConfig.WALK_AREA.has_point(n.global_position):
			continue
		var d := player.global_position.distance_squared_to(n.global_position)
		if d < best_d:
			best_d = d
			best = n
	return best


# --- Hints ------------------------------------------------------------------------------

func _poll_hints() -> void:
	if not _hints_on or _since_start < GameConfig.ONB_HINT_START_DELAY_SEC:
		return
	if TimeManager.is_day() and not _jobs_paused:
		var village := get_tree().get_first_node_in_group("red_village")
		if village and village.has_method("jobs_enabled") and village.jobs_enabled() and village.has_method("get_workers") \
				and village.get_workers(&"farm").size() + village.get_workers(&"wood").size() > 0:
			queue_hint(&"jobs")
	var player := _player()
	if player and player.get("current_interior") == null and not get_tree().paused:
		for site in get_tree().get_nodes_in_group("build_site"):
			if site.has_method("get_building") and site.get_building() == null and site.is_unlocked() \
					and player.global_position.distance_to(site.global_position) < GameConfig.ONB_LOT_HINT_DISTANCE:
				queue_hint(&"lot")
				break


func _update_hint(delta: float) -> void:
	if current_hint != &"":
		_hint_time -= delta
		if _hint_time <= 0.0:
			_close_hint()
		return
	if hint_queue.is_empty() or _hud_paused():
		return
	# During the tutorial, hints wait for a step that isn't an instruction (free time,
	# dusk, holding the night...), except the perk hint: the cards are up right now.
	if active and hint_queue.front() != &"perk" and (_gap > 0.0 or bool(STEPS[step_index].quiet)):
		return
	var id: StringName = hint_queue.pop_front()
	if Onboarding.hint_seen(id):
		return
	current_hint = id
	_hint_time = GameConfig.ONB_HINT_SEC
	Onboarding.mark_hint_seen(id)
	var h: Dictionary = HINTS[id]
	_hint_card.show_text(h.title, h.text, _caps(h.caps))
	UiKit.cue(&"tutorial_hint")
	Events.first_hint_shown.emit(id)


func _close_hint() -> void:
	if current_hint == &"":
		return
	current_hint = &""
	_hint_card.hide_bubble()


# --- Event handlers ---------------------------------------------------------------------

func _on_progress_made(kind: StringName, _amount: int) -> void:
	match kind:
		&"plant", &"water", &"harvest":
			# Villagers farm too: it was yours if you are busy with it at the end of the frame.
			_count_if_mine.call_deferred(kind)
		&"sell":
			_count(&"sell")


func _count_if_mine(kind: StringName) -> void:
	if not is_inside_tree():  # deferred: the scene may have changed in between
		return
	var player := _player()
	if player and player.has_method("is_busy") and player.is_busy():
		_count(kind)


func _on_weapon_purchased(id: StringName) -> void:
	_count(&"buy")
	if _is_gun(id):
		queue_hint(&"gun")


func _on_weapon_equipped(id: StringName) -> void:
	if _is_gun(id):
		queue_hint(&"gun")


func _is_gun(id: StringName) -> bool:
	var w := WeaponCatalog.get_by_id(id)
	return w != null and w.kind == WeaponData.Kind.GUN


func _on_night_started(day: int) -> void:
	if GameState.is_blood_moon_night(day):
		queue_hint(&"blood_moon")


func _on_menu_visibility_changed(menu_open: bool) -> void:
	if menu_open and _is_open(&"TownMenu"):
		_count(&"town")
	if not menu_open and step_id == &"jobs":
		_count(&"town_closed")


func _on_setting_changed(enabled: bool) -> void:
	_hints_on = _hints_wanted()
	if not enabled and active and enabled_override != 1:
		_stop(true)
	if not _hints_on:
		hint_queue.clear()
		_close_hint()


# --- Button caps --------------------------------------------------------------------------

func _refresh_caps() -> void:
	if active and step_index >= 0 and _bubble.visible and not _bubble.is_showing_done():
		_bubble.set_caps(_caps(STEPS[step_index].caps))
	if current_hint != &"":
		_hint_card.set_caps(_caps(HINTS[current_hint].caps))


## [[cap names], caption, is_pad] rows for the device player 1 uses right now.
func _caps(rows: Array) -> Array:
	var out: Array = []
	var pad := Controls.using_pad(1)
	for row: Array in rows:
		var names := _cap_names(row[0])
		if not names.is_empty():
			out.append([names, row[1], pad])
	return out


func _cap_names(key: StringName) -> Array[String]:
	var pad := Controls.using_pad(1)
	var out: Array[String] = []
	match key:
		&"move":
			if pad:
				out.append("L-stick")
			else:
				for a in [&"move_up", &"move_left", &"move_down", &"move_right"]:
					out.append(Controls.prompt(a))
		&"aim":
			out.append("R-stick" if pad else "Mouse")
		&"attack":
			if not pad:
				out.append("Click")
			out.append(Controls.prompt(&"attack"))
		&"weapons":
			if not pad:
				out.append("1-6")
			out.append(Controls.prompt(&"switch_weapon"))
		&"click":
			out.append("A" if pad else "Click")
		&"perk":
			if pad:
				out.append_array(["D-pad", "A"])
			else:
				out.append_array(["1-3", "Click"])
		_:
			out.append(Controls.prompt(key))
	return out.filter(func(s: String) -> bool: return s != "")


# --- Lookups -------------------------------------------------------------------------------

func _player() -> Node2D:
	return get_tree().get_first_node_in_group("player") as Node2D


func _main_child(node_name: StringName) -> Node:
	return get_parent().get_node_or_null(NodePath(node_name)) if get_parent() else null


func _is_open(node_name: StringName) -> bool:
	var menu := _main_child(node_name)
	return menu != null and menu.has_method("is_open") and menu.is_open()


func _menu_open() -> bool:
	return _is_open(&"ShopMenu") or _is_open(&"BuildMenu") or _is_open(&"TownMenu")


func _town_menu_open() -> bool:
	return _is_open(&"TownMenu")


func _hud_paused() -> bool:
	var hud := get_tree().get_first_node_in_group("hud")
	return hud != null and hud.has_method("is_pause_menu_open") and hud.is_pause_menu_open()
