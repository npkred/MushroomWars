extends Node
## Arcade layer (autoload name: Arcade), v0.6: score + multiplier, XP + levels,
## level-up perks, timed buffs, and the STAT MODIFIER registry that GameState's
## "Derived stats" run every number through.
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
## Stream B1 owns this file: scoring rules, multiplier, XP sources, level-up
## perk offers, callouts, high score. See docs/swarm/BRIEF.md.

## Every stat a perk or buff may change. GameState applies them:
const STATS: Array[StringName] = [
	&"damage", &"crit_chance", &"crit_damage", &"attack_cooldown", &"move_speed",
	&"max_hp", &"dodge_cooldown", &"knockback", &"growth", &"golden_chance",
	&"magnet_radius",
]

var score: int = 0
var multiplier: float = 1.0
var xp: int = 0
var level: int = 1
## Picked perk ids, in order (an id appears once per stack).
var perks: Array[StringName] = []
## true = don't react to gameplay events (tests). Direct calls still work.
var paused: bool = false

## id -> {"mods": {stat: [add, mult]}, "left": seconds}
var _buffs: Dictionary = {}
## stat -> [add, mult], recomputed from perks + buffs.
var _mods: Dictionary = {}


func _ready() -> void:
	reset()


func _process(delta: float) -> void:
	if _buffs.is_empty() or get_tree().paused:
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


## Brand-new run.
func reset() -> void:
	score = 0
	multiplier = 1.0
	xp = 0
	level = 1
	perks = []
	_buffs = {}
	_rebuild_mods()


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
	Events.stats_changed.emit()


func _stack_mods(mods: Dictionary) -> void:
	for stat in mods:
		var m: Array = _mods.get(stat, [0.0, 1.0])
		_mods[stat] = [m[0] + float(mods[stat][0]), m[1] * float(mods[stat][1])]


# --- Score / XP ----------------------------------------------------------------

func add_score(points: int, world_position: Vector2 = Vector2.INF, reason: StringName = &"") -> void:
	var gained := roundi(points * multiplier)
	score += gained
	Events.score_changed.emit(score, multiplier)
	if world_position != Vector2.INF:
		Events.score_popped.emit(gained, world_position, reason)


func get_xp_to_next() -> int:
	return roundi(GameConfig.XP_BASE * pow(GameConfig.XP_GROWTH, level - 1))


func add_xp(amount: int) -> void:
	xp += amount
	while xp >= get_xp_to_next():
		xp -= get_xp_to_next()
		level += 1
		Events.level_up.emit(level)
	Events.xp_changed.emit(xp, get_xp_to_next(), level)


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


## The player picked a card.
func choose_perk(id: StringName) -> void:
	if add_perk(id):
		Events.perk_chosen.emit(id)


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


# --- Save / load (buffs are not saved) ------------------------------------------

func to_save_dict() -> Dictionary:
	return {"score": score, "xp": xp, "level": level, "perks": perks.map(func(p: StringName) -> String: return String(p))}


func from_save_dict(data: Dictionary) -> void:
	reset()
	score = int(data.get("score", 0))
	xp = int(data.get("xp", 0))
	level = maxi(1, int(data.get("level", 1)))
	for p in data.get("perks", []):
		if not PerkCatalog.get_perk(StringName(p)).is_empty():
			perks.append(StringName(p))
	_rebuild_mods()
