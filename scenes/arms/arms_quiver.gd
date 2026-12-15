class_name ArmsQuiver
extends Node
## v0.10 [ARMS]: the bow's quiver (child "Quiver" of the ArmsField, group `arms_quiver`).
## The bow stays a RANGED weapon (not a GUN), but its arrows now run out:
## - a full quiver holds GameState.get_arrow_capacity() arrows (GameConfig.ARROW_QUIVER,
##   the perk stat "arrow_capacity"),
## - every shot takes one; R (reload) whittles new ones from wood: ARROWS_PER_WOOD arrows
##   per piece of wood, as many as are missing and you can pay for, after
##   GameState.get_arrow_craft_sec(). Shooting an empty bow starts that by itself,
## - like the guns' magazines the quiver is full again every dawn, after a respawn and
##   from a supply crate (Player.refill_ammo()).
## The count is saved in GameState.get_extra(&"arms")["arrows"] (missing = full).
## The weapon panel hears it through the guns' Events.ammo_changed(&"bow", arrows,
## capacity, crafting); the ArmsQuiverChip on the weapon card draws it.
##
## player.gd calls the static helpers (four one-line hooks); each does nothing special
## when the scene has no ArmsField (then the bow is simply never empty, as before).
## Only player 1 has a quiver: the co-op buddy's bow (buddy.gd) is not part of this.

var crafting: bool = false
## Arrows made since this node exists (tests read this).
var crafted_total: int = 0

var _craft_left: float = 0.0
var _craft_total: float = 0.0
var _dry_left: float = 0.0


func _ready() -> void:
	add_to_group(&"arms_quiver")
	Events.weapon_equipped.connect(_on_weapon_equipped)
	Events.stats_changed.connect(announce)


static func find(from: Node) -> ArmsQuiver:
	if from == null or not from.is_inside_tree():
		return null
	return from.get_tree().get_first_node_in_group(&"arms_quiver") as ArmsQuiver


static func is_bow(weapon: WeaponData) -> bool:
	return weapon != null and weapon.kind == WeaponData.Kind.RANGED


# --- Hooks called by player.gd -----------------------------------------------------------

## Player._perform_attack(): may the bow shoot? Takes one arrow if so. An empty quiver
## clicks and starts making arrows instead.
static func take_arrow(player: Node) -> bool:
	var quiver := find(player)
	return quiver == null or quiver._take(player)


## Player.reload(): true if the bow is in hand, i.e. R was ours to handle.
static func handles_reload(player: Node) -> bool:
	return is_bow(GameState.get_equipped_weapon()) and find(player) != null


## Player.reload() with the bow: start making arrows. False if there is nothing to do.
## (Not called reload(): on a script class that name is GDScript.reload().)
static func craft_arrows(player: Node) -> bool:
	var quiver := find(player)
	return quiver != null and quiver.craft(player)


## Player._emit_ammo(): true if `weapon` is the bow and its arrows were sent out.
static func emit_ammo(player: Node, weapon: WeaponData) -> bool:
	var quiver := find(player)
	if quiver == null or not is_bow(weapon):
		return false
	Events.ammo_changed.emit(weapon.id, GameState.get_arrows(), GameState.get_arrow_capacity(), quiver.crafting)
	return true


## Player.refill_ammo(): dawn, respawn, supply crates.
static func refill(player: Node) -> void:
	var quiver := find(player)
	if quiver:
		quiver.fill()


# --- The quiver ----------------------------------------------------------------------------

func get_arrows() -> int:
	return GameState.get_arrows()


func get_capacity() -> int:
	return GameState.get_arrow_capacity()


## 0..1 through making arrows (0 when not crafting).
func get_craft_progress() -> float:
	if not crafting or _craft_total <= 0.0:
		return 0.0
	return clampf(1.0 - _craft_left / _craft_total, 0.0, 1.0)


## Full again, for free.
func fill() -> void:
	_cancel()
	GameState.set_arrows(get_capacity())
	announce()


## Starts making arrows from wood. False if the quiver is full or there is no wood.
func craft(player: Node = null) -> bool:
	if crafting:
		return true
	if get_arrows() >= get_capacity():
		return false
	if GameState.wood < 1:
		_complain(player, tr("No wood for arrows!"))
		return false
	crafting = true
	_craft_total = GameState.get_arrow_craft_sec()
	_craft_left = _craft_total
	Events.sfx_cue.emit(&"arms_arrows", _position_of(player))
	announce()
	return true


## Tells the weapon panel (only while the bow is in hand, like the guns do).
func announce() -> void:
	var weapon := GameState.get_equipped_weapon()
	if is_bow(weapon):
		Events.ammo_changed.emit(weapon.id, get_arrows(), get_capacity(), crafting)


## A new game or a loaded save replaced the state under us.
func on_state_replaced() -> void:
	_cancel()
	announce()


func _take(player: Node) -> bool:
	if crafting:
		return false
	var arrows := get_arrows()
	if arrows <= 0:
		if _dry_left <= 0.0:
			_dry_left = GameConfig.GUN_DRY_FIRE_REPEAT_SEC
			Events.sfx_cue.emit(&"dry_fire", _position_of(player))
		craft(player)
		return false
	GameState.set_arrows(arrows - 1)
	announce()
	return true


func _physics_process(delta: float) -> void:
	_dry_left = maxf(0.0, _dry_left - delta)
	if not crafting:
		return
	_craft_left -= delta
	if _craft_left <= 0.0:
		_finish()


func _finish() -> void:
	crafting = false
	var missing := get_capacity() - get_arrows()
	var made := mini(missing, GameState.wood * GameConfig.ARROWS_PER_WOOD)
	if made > 0:
		GameState.add_wood(-GameState.get_arrow_craft_wood(made))
		GameState.set_arrows(get_arrows() + made)
		crafted_total += made
		Medals.bump("arrows_crafted", made)
		var player := get_tree().get_first_node_in_group(&"player") as Node2D
		if player:
			Fx.float_text(player.get_parent(), player.global_position, tr("+%d arrows") % made, Color(0.95, 0.9, 0.7))
			Events.sfx_cue.emit(&"arms_arrows", player.global_position)
	announce()


func _cancel() -> void:
	crafting = false
	_craft_left = 0.0


func _complain(player: Node, text: String) -> void:
	if _dry_left > 0.0 and get_arrows() > 0:
		return
	var body := player as Node2D
	if body and body.is_inside_tree():
		Fx.float_text(body.get_parent(), body.global_position, text, Color(1.0, 0.75, 0.6))
		Events.sfx_cue.emit(&"ui_deny", body.global_position)


func _position_of(player: Node) -> Vector2:
	return (player as Node2D).global_position if player is Node2D else Vector2.ZERO


## Putting the bow away drops what you were whittling (nothing was paid yet).
func _on_weapon_equipped(_id: StringName) -> void:
	if crafting and not is_bow(GameState.get_equipped_weapon()):
		_cancel()
