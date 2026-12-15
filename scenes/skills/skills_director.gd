class_name SkillsDirector
extends Node
## v0.12 SKILL: you get better at what you do (the Main/Skills slot, group "skills_director").
## Replaces the perk cards. Eight skills (SkillCatalog), levels 1..10, xp from what the PLAYER
## does: it listens to the Events bus (GameConfig.SKILL_XP_SOURCES maps progress_made kinds to
## a skill; hits, KOs, builds and BIG fish come from their own signals). No stream calls it.
##   * Every level gives a small fixed bonus: stat mods through one Arcade state
##     (LEVEL_STATE, math in GameState.get_skill_level_mods()) or a hook in SkillEffects.
##   * Levels 3, 6 and 10 unlock a choice between two techniques (choose()); kept for the
##     run. Their mods are a second Arcade state (TECH_STATE), their hooks in SkillEffects.
##   * Saved in GameState extras "skill": {"xp": {skill: xp}, "picks": {"farming_3": id},
##     "rocks": n (Mother Lode count), "belly_day": day (Full Belly)}. Read through
##     GameState.get_skill_level() / get_skill_xp() / has_technique() (never creates it).
## Children it makes: Effects (SkillEffects), Screen (SkillsScreen, [L]), ChipLayer/Chip.
## Scripted runs (Arcade.paused): nothing is earned unless `enabled_override`; the guided
## tutorial day earns nothing either.

const LEVEL_STATE := &"skill_levels"
const TECH_STATE := &"skill_techniques"
const BELLY_STATE := &"skill_full_belly"
const SYNC_SEC := 0.5

## Tests: earn xp and run technique effects although Arcade.paused.
var enabled_override: bool = false
## false = plant / water / harvest / wood count even if the player is not busy doing it (tests).
var player_check: bool = true
## Tests pin every chance roll of SkillEffects (0..1; -1 = random).
var roll_override: float = -1.0
## True while a skill bonus is paying out (bonus wood must not earn woodcraft xp).
var granting: bool = false

var effects: SkillEffects
var screen: SkillsScreen
var chip: SkillChip

var _carry: Dictionary = {}
var _my_hits: Dictionary = {}
var _sig: int = 0
var _sync_left: float = 0.0


func _ready() -> void:
	add_to_group("skills_director")
	effects = SkillEffects.new()
	effects.name = "Effects"
	effects.director = self
	add_child(effects)
	screen = SkillsScreen.new()
	screen.name = "Screen"
	screen.layer = 5
	screen.director = self
	add_child(screen)
	var chip_layer := CanvasLayer.new()
	chip_layer.name = "ChipLayer"
	chip_layer.layer = 3
	add_child(chip_layer)
	chip = SkillChip.new()
	chip.name = "Chip"
	chip.director = self
	chip_layer.add_child(chip)
	Events.progress_made.connect(_on_progress_made)
	Events.player_hit_landed.connect(_on_player_hit_landed)
	Events.enemy_knocked_out.connect(_on_enemy_knocked_out)
	Events.fish_caught.connect(_on_fish_caught)
	Events.building_built.connect(func(_site: String, _id: StringName) -> void: _count(&"build", 1))
	Events.building_upgraded.connect(func(_site: String, _level: int) -> void: _count(&"build", 1))
	Events.day_started.connect(_on_day_started)
	Events.game_loaded.connect(sync)
	sync()


func _process(delta: float) -> void:
	_sync_left -= delta
	if _sync_left <= 0.0:
		_sync_left = SYNC_SEC
		if _signature() != _sig or Arcade.has_state(LEVEL_STATE) == GameState.get_skill_level_mods().is_empty():
			sync()


# --- State ------------------------------------------------------------------------------

func state() -> Dictionary:
	return GameState.get_extra(&"skill")


func peek() -> Dictionary:
	var data: Variant = GameState.extras.get("skill")
	return data if data is Dictionary else {}


## The saved state was written by our own code: no re-sync needed.
func touch() -> void:
	_sig = _signature()


func _signature() -> int:
	return hash(GameState.extras.get("skill"))


## Xp is earned and techniques work right now.
func is_live() -> bool:
	if GameState.is_game_over:
		return false
	if Arcade.paused and not enabled_override:
		return false
	var tutorial := get_tree().get_first_node_in_group("tutorial") if is_inside_tree() else null
	return not (tutorial != null and tutorial.has_method("is_active") and tutorial.is_active())


## Re-reads the saved state (new game, load, a test that reset GameState): mods + redraw.
func sync() -> void:
	_sig = _signature()
	_carry = {}
	apply_mods()
	Events.skills_changed.emit()


## Puts the level and technique stat mods into the Arcade (it forgets them on reset).
func apply_mods() -> void:
	Arcade.set_state_mods(LEVEL_STATE, GameState.get_skill_level_mods())
	Arcade.set_state_mods(TECH_STATE, GameState.get_skill_technique_mods())
	var belly := int(peek().get("belly_day", 0)) == GameState.day_number and GameState.has_technique(&"full_belly")
	Arcade.set_state_mods(BELLY_STATE, {&"max_hp": [float(GameConfig.SKILL_FULL_BELLY_MAX_HP), 1.0]} if belly else {})


func _changed() -> void:
	_sig = _signature()
	apply_mods()
	Events.skills_changed.emit()


# --- Xp and levels ------------------------------------------------------------------------

## Adds xp to a skill (always: is_live() is the caller's business). Returns levels gained.
func add_xp(skill: StringName, amount: int) -> int:
	if amount <= 0 or not SkillCatalog.has_skill(skill):
		return 0
	var before := GameState.get_skill_level(skill)
	var data := state()
	if not (data.get("xp") is Dictionary):
		data["xp"] = {}
	var cap := SkillCatalog.xp_for_level(GameConfig.SKILL_MAX_LEVEL)
	var now := mini(cap, int(data.xp.get(String(skill), 0)) + amount)
	data.xp[String(skill)] = now
	Events.skill_xp_gained.emit(skill, amount)
	var after := SkillCatalog.level_for_xp(now)
	for level in range(before + 1, after + 1):
		_level_up(skill, level)
	if after > before:
		_changed()
	else:
		_sig = _signature()
	return after - before


func _level_up(skill: StringName, level: int) -> void:
	Medals.bump("skill_levels")
	Medals.record_best("best_skill_level", level)
	Events.progress_made.emit(&"skill_up", 1)
	Events.skill_level_up.emit(skill, level)
	var info := SkillCatalog.get_skill(skill)
	var skill_name := tr(String(info.name))
	Arcade.reset_callout_limit()
	Arcade.shout(tr("%s LEVEL %d!") % [skill_name.to_upper(), level], &"epic")
	Events.sfx_cue.emit(&"skill_up", Vector2.ZERO)
	var player := get_tree().get_first_node_in_group("player") as Node2D
	if player:
		Fx.float_text(player.get_parent(), player.global_position + Vector2(0, -70),
			tr("%s level %d") % [skill_name, level], info.color)
	if level in GameConfig.SKILL_TECH_LEVELS:
		Events.sfx_cue.emit(&"technique_ready", Vector2.ZERO)
		Events.show_message.emit(Controls.fill_prompt(tr("%s level %d: a new technique! Press [L] to choose.") % [skill_name, level]))
	else:
		Events.show_message.emit(tr("%s level %d: %s") % [skill_name, level, bonus_text(skill)])


## The level bonus of a skill as a sentence with its number right now.
func bonus_text(skill: StringName, level: int = -1) -> String:
	var steps := (GameState.get_skill_level(skill) if level < 0 else level) - 1
	var value := ""
	match skill:
		&"farming":
			value = "%d%%" % roundi(steps * GameConfig.SKILL_FARMING_GROWTH_PER_LEVEL * 100.0)
		&"combat":
			value = "%d%%" % roundi(steps * GameConfig.SKILL_COMBAT_DAMAGE_PER_LEVEL * 100.0)
		&"woodcraft":
			value = "%d%%" % roundi(steps * GameConfig.SKILL_WOODCRAFT_BONUS_CHANCE_PER_LEVEL * 100.0)
		&"fishing":
			value = "%.1f%%" % (steps * GameConfig.SKILL_FISHING_ZONE_PER_LEVEL * 100.0)
		&"mining":
			value = "%d%%" % roundi(steps * GameConfig.SKILL_MINING_BONUS_CHANCE_PER_LEVEL * 100.0)
		&"cooking":
			value = str(steps * GameConfig.SKILL_COOKING_HEAL_PER_LEVEL)
		&"husbandry":
			value = str(steps * GameConfig.SKILL_HUSBANDRY_COINS_PER_LEVEL)
		&"charm":
			value = "%d%%" % roundi(steps * GameConfig.SKILL_CHARM_SALE_PER_LEVEL * 100.0)
	return tr(String(SkillCatalog.get_skill(skill).get("bonus", "%s"))) % value


# --- Techniques ---------------------------------------------------------------------------

## Technique choices that are unlocked and not made yet: [{skill, level}], lowest first.
func get_pending() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for skill in SkillCatalog.ids():
		var level := GameState.get_skill_level(skill)
		for tech_level in GameConfig.SKILL_TECH_LEVELS:
			if tech_level <= level and GameState.get_technique_pick(skill, tech_level) == &"":
				out.append({"skill": skill, "level": tech_level})
	return out


func has_pending(skill: StringName = &"") -> bool:
	for p in get_pending():
		if skill == &"" or p.skill == skill:
			return true
	return false


## "" if the technique can be picked now, else why not.
func get_choice_problem(id: StringName) -> String:
	var tech := SkillCatalog.get_technique(id)
	if tech.is_empty():
		return "Unknown technique."
	if GameState.get_technique_pick(tech.skill, int(tech.level)) != &"":
		return "You already chose here."
	if GameState.get_skill_level(tech.skill) < int(tech.level):
		return tr("Needs %s level %d.") % [tr(String(SkillCatalog.get_skill(tech.skill).name)), int(tech.level)]
	return ""


## Picks a technique for good. False if it can't be picked.
func choose(id: StringName) -> bool:
	if get_choice_problem(id) != "":
		return false
	var tech := SkillCatalog.get_technique(id)
	var data := state()
	if not (data.get("picks") is Dictionary):
		data["picks"] = {}
	data.picks[SkillCatalog.slot_key(tech.skill, int(tech.level))] = String(id)
	Medals.record_best("best_techniques", GameState.get_techniques().size())
	_changed()
	Events.technique_chosen.emit(tech.skill, id)
	Events.sfx_cue.emit(&"technique_pick", Vector2.ZERO)
	Events.show_message.emit(tr("Learned %s: %s") % [tr(String(tech.name)), tr(String(tech.text))])
	return true


# --- What earns xp ------------------------------------------------------------------------

func _player() -> Node2D:
	return get_tree().get_first_node_in_group("player") as Node2D if is_inside_tree() else null


func _on_progress_made(kind: StringName, amount: int) -> void:
	if granting or amount <= 0 or not is_live():
		return
	if kind in GameConfig.SKILL_PLAYER_ONLY and player_check:
		# The farm emits before the player's action starts: look at the end of the frame.
		_count_if_player.call_deferred(kind, amount)
	else:
		_count(kind, amount)


func _count_if_player(kind: StringName, amount: int) -> void:
	var player := _player()
	if player != null and player.has_method("is_busy") and player.is_busy():
		_count(kind, amount)


## One thing the player did: xp for its skill, then the techniques that react to it.
func _count(kind: StringName, amount: int) -> void:
	if not is_live():
		return
	if GameConfig.SKILL_XP_SOURCES.has(kind):
		var src: Array = GameConfig.SKILL_XP_SOURCES[kind]
		var skill: StringName = src[0]
		var exact := minf(float(src[2]), float(src[1]) * amount) + float(_carry.get(skill, 0.0))
		var whole := floori(exact)
		_carry[skill] = exact - whole
		add_xp(skill, whole)
	effects.on_progress(kind, amount)


func _on_player_hit_landed(target: Node, _damage: int, _crit: bool) -> void:
	if not is_live():
		return
	add_xp(&"combat", GameConfig.SKILL_XP_HIT)
	if is_instance_valid(target) and (target.is_in_group("enemy") or target.is_in_group("wild_creature")):
		_my_hits[target.get_instance_id()] = Time.get_ticks_msec()


func _on_enemy_knocked_out(enemy: Node, _pos: Vector2, kind: StringName) -> void:
	if not is_live() or not is_instance_valid(enemy):
		return
	var id := enemy.get_instance_id()
	if not _my_hits.has(id):
		return
	var when: int = _my_hits[id]
	_my_hits.erase(id)
	if Time.get_ticks_msec() - when > GameConfig.SKILL_KO_WINDOW_MSEC:
		return
	add_xp(&"combat", GameConfig.SKILL_XP_BOSS_KO if kind == &"boss" else GameConfig.SKILL_XP_KO)
	effects.on_player_ko()


func _on_fish_caught(_kind: StringName, _coins: int, big: bool, _pos: Vector2) -> void:
	if big and is_live():
		add_xp(&"fishing", GameConfig.SKILL_XP_BIG_FISH)


func _on_day_started(_day: int) -> void:
	_my_hits = {}
	apply_mods()  # Full Belly ends at dawn
