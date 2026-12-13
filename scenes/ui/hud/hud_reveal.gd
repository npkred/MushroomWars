class_name HudReveal
extends Node
## v0.9 [ONB] the HUD revealed bit by bit in a new game (while the guided tutorial runs).
## Child of the HUD. Nothing is hidden until Events.hud_reveal_started (the Tutorial sends
## it when it starts); then every part that doesn't matter yet hides, and pops in (scale
## pop + flash + a soft cue) the first time it matters:
##   flowers  the flowers chip         first harvest (flowers_changed > 0)
##   wood     the wood chip            first log (wood_changed > 0)
##   bars     Town Hall + his house HP the dusk step / night 1 / your hall hurt
##   weapon   the weapon card + hotbar a weapon bought or equipped / night 1
##   goals    today's goals            a goal done / day 2
##   score    score panel + XP bar     the first level-up / day 2
##   village  LV, villagers, helpers   first build / Town Hall upgrade / the Town Hall step
##   hint     the controls line        when the tutorial ends (its bubble shows the buttons)
## A part already relevant when the reveal starts (a loaded day-1 save: wood > 0, night...)
## stays. Events.hud_reveal_requested(part) shows one (&"all" = all, no reveal running).
## The HUD's own visibility rules (population chip, helpers chip) go through set_wanted():
## a control shows when the HUD wants it AND its part is revealed.

const PARTS: Array[StringName] = [&"flowers", &"wood", &"bars", &"weapon", &"goals", &"score", &"village", &"hint"]

## A reveal is running (parts may be hidden).
var active: bool = false
## part -> true once shown.
var revealed: Dictionary = {}
## Returns the controls of a part (the HUD sets it): func(part: StringName) -> Array.
var resolver: Callable
## Control instance id -> what the HUD's own logic wants (missing = visible).
var _wanted: Dictionary = {}
var _cue_frame: int = -1


func _ready() -> void:
	Events.hud_reveal_started.connect(begin)
	Events.hud_reveal_requested.connect(func(part: StringName) -> void:
		if part == &"all":
			reveal_all()
		else:
			reveal(part))
	Events.flowers_changed.connect(func(v: int) -> void:
		if v > 0:
			reveal(&"flowers"))
	Events.wood_changed.connect(func(v: int) -> void:
		if v > 0:
			reveal(&"wood"))
	Events.weapon_purchased.connect(func(_id: StringName) -> void: reveal(&"weapon"))
	Events.weapon_equipped.connect(func(id: StringName) -> void:
		if id != WeaponCatalog.STARTING_WEAPON:
			reveal(&"weapon"))
	Events.night_started.connect(func(_d: int) -> void:
		reveal(&"bars")
		reveal(&"weapon"))
	Events.house_health_changed.connect(func(team: int, cur: int, maximum: int) -> void:
		if team == GameConfig.Team.RED and cur < maximum:
			reveal(&"bars"))
	Events.goal_completed.connect(func(_t: String, _r: int) -> void: reveal(&"goals"))
	Events.goals_swept.connect(func(_b: int) -> void: reveal(&"goals"))
	Events.day_started.connect(func(day: int) -> void:
		if day >= 2:
			for p in [&"bars", &"weapon", &"goals", &"score"]:
				reveal(p))
	Events.level_up.connect(func(_l: int) -> void: reveal(&"score"))
	Events.building_built.connect(func(_s: String, _b: StringName) -> void: reveal(&"village"))
	Events.village_level_changed.connect(func(_l: int, up: bool) -> void:
		if up:
			reveal(&"village"))


func is_revealed(part: StringName) -> bool:
	return not active or revealed.has(part)


## Hides every part that doesn't matter yet (from the state of this world).
func begin() -> void:
	active = true
	revealed = {}
	for part in PARTS:
		if _relevant_now(part):
			revealed[part] = true
	_apply_all()
	# The arcade overlay builds its panels after the HUD: apply again once it exists.
	_apply_all.call_deferred()


func reveal(part: StringName, pop: bool = true) -> void:
	if not active or revealed.has(part) or not part in PARTS:
		return
	revealed[part] = true
	_apply(part, pop)
	Events.hud_part_revealed.emit(part)


## Everything shows and the reveal stops.
func reveal_all(pop: bool = true) -> void:
	if not active:
		_apply_all()
		return
	var hidden: Array[StringName] = []
	for part in PARTS:
		if not revealed.has(part):
			hidden.append(part)
	for part in hidden:
		reveal(part, pop)
	active = false


## The HUD's own wish for a control (e.g. the villagers chip only with villagers).
func set_wanted(control: Control, want: bool) -> void:
	_wanted[control.get_instance_id()] = want
	var part := _part_of(control)
	control.visible = want and (part == &"" or is_revealed(part))


func _part_of(control: Control) -> StringName:
	for part in PARTS:
		if _controls(part).has(control):
			return part
	return &""


func _relevant_now(part: StringName) -> bool:
	var day := GameState.day_number
	match part:
		&"flowers":
			return GameState.flowers > 0
		&"wood":
			return GameState.wood > 0
		&"bars":
			return day >= 2 or TimeManager.is_night()
		&"weapon":
			return day >= 2 or TimeManager.is_night() or GameState.owned_weapons.size() > 1
		&"goals":
			return day >= 2
		&"score":
			return day >= 2 or Arcade.level > 1
		&"village":
			return GameState.village_level > 1 or not GameState.village.is_empty()
	return false


func _controls(part: StringName) -> Array:
	if not resolver.is_valid():
		return []
	return resolver.call(part)


func _apply_all() -> void:
	for part in PARTS:
		_apply(part, false)


func _apply(part: StringName, pop: bool) -> void:
	var show := is_revealed(part)
	for c: Control in _controls(part):
		if not is_instance_valid(c):
			continue
		var want: bool = _wanted.get(c.get_instance_id(), true)
		var was := c.visible
		c.visible = show and want
		if pop and c.visible and not was:
			_pop(c)
	if pop and show and _cue_frame != Engine.get_process_frames():
		_cue_frame = Engine.get_process_frames()
		UiKit.cue(&"hud_reveal")


## Scale pop + gold flash (wide bars fade and slide up instead).
func _pop(c: Control) -> void:
	var sec := GameConfig.ONB_REVEAL_POP_SEC
	var tw := c.create_tween().set_parallel(true)
	c.modulate = Color(1.8, 1.6, 1.0, 0.0)
	tw.tween_property(c, "modulate", Color.WHITE, sec)
	if c.size.x > 900.0:
		var y := c.position.y
		c.position.y = y + 30.0
		tw.tween_property(c, "position:y", y, sec).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		return
	c.pivot_offset = c.size / 2.0
	c.scale = Vector2(0.3, 0.3)
	tw.tween_property(c, "scale", Vector2.ONE, sec).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
