class_name CharacterLook
extends Node
## Gives a mushroom character its pre-rendered look (v0.6): picks the sprite
## sheet frame, and with it the face (expression), by POLLING the parent character every
## physics frame. Character scripts need no changes.
##
## Add as a child of the character (next to its Sprite2D and HealthComponent).
## It reads, when present:
##   velocity (moving?), is_rolling() (player dodge), _windup (neighbor/minion
##   wind-up), _attack_cooldown / _cooldown (a rising value = an attack just
##   happened), is_knocked_out(), is_busy(), and the sibling HealthComponent's
##   `damaged` / `died` signals (hurt flash, KO face).
## Poses (priority order): KO > HURT > ROLL > WINDUP > STRIKE > WALK > IDLE.
##
## Sheets come from tools/render_characters.py (2x art, one row of frames). This
## node owns the Sprite2D's texture (an AtlasTexture per frame, so Fx.afterimage
## copies keep the right frame), offset (feet at the node origin), scale
## (0.5 * display_scale) and hframes/vframes (always 1). It never touches
## position, rotation, skew, flip_h, modulate or self_modulate (BodyAnimator,
## the dodge spin, wind-up glow and hit flashes keep working).
## The player's dodge roll pivots the sprite mid-body by shifting offset/position
## for 1x art; this node adds the extra shift 2x art needs while rolling.

enum Pose { IDLE, WALK, WINDUP, STRIKE, HURT, KO, ROLL }

const SHEET_DIR := "res://assets/sprites/characters/hd/"
## Characters with a sheet. "boss_mega_blue" is the 2.2x blood-moon boss (B3).
## "buddy" (v0.9) is co-op player 2: the hero's body, a yellow-orange cap, his own face.
const CHARACTERS: Array[StringName] = [&"player", &"neighbor", &"helper_red", &"helper_blue",
	&"shopkeeper", &"boss_mega_blue", &"buddy"]
const BOSS := &"boss_mega_blue"
## Frame size and feet (anchor) inside a frame, in sheet pixels (2x).
const FRAME_SIZE := Vector2(160, 144)
const ANCHOR := Vector2(80, 140)
const BOSS_FRAME_SIZE := Vector2(352, 320)
const BOSS_ANCHOR := Vector2(176, 314)
## Sheet pixels -> world pixels.
const ART_SCALE := 0.5
## Frame indices per pose (same layout in every sheet; the boss has no ROLL and
## its STRIKE frame is the ground slam).
const POSE_FRAMES := {
	Pose.IDLE: [0, 1],
	Pose.WALK: [2, 3, 4, 5],
	Pose.WINDUP: [6],
	Pose.STRIKE: [7],
	Pose.HURT: [8],
	Pose.KO: [9],
	Pose.ROLL: [10],
}
## Face painted on each frame (smug_b = the idle eyebrow waggle).
const FRAME_EXPRESSIONS: Array[StringName] = [&"smug", &"smug_b", &"smug", &"smug", &"smug", &"smug",
	&"rage", &"rage", &"pain", &"ko", &"roll"]
## Row of the roll frame's visual centre: the dodge spin pivots there.
const ROLL_PIVOT_ROW := 68.0
## What the player's dodge roll adds to sprite.offset.y / sets position.y to
## (player.gd, written for the old 1x art).
const PLAYER_ROLL_OFFSET := 32.0

## Which sheet. Empty = automatic: Player -> player, Neighbor -> neighbor,
## Helper -> helper_red / helper_blue by its team, Buddy (co-op player 2) -> buddy.
@export var character: StringName = &""
## The sprite to drive. Empty = the sibling "Sprite2D".
@export var sprite: Sprite2D
## Extra size factor (helpers are drawn at 0.75).
@export var display_scale: float = 1.0

## Cache: character -> Array of AtlasTextures (shared by every instance).
static var _frame_cache: Dictionary = {}
## How many CharacterLooks are in the tree; the cache is dropped when the last
## one leaves, so no textures are left alive at exit (ObjectDB leak warning).
static var _live_count: int = 0

var pose: Pose = Pose.IDLE
var _body: Node
var _health: Node
var _body_animator: Node
var _tool_pivot: Node2D
var _frames: Array = []
var _frame_index: int = -1
var _hurt_left: float = 0.0
var _strike_left: float = 0.0
var _forced_pose: int = -1
var _forced_left: float = 0.0
var _last_cooldown: float = 0.0
var _idle_t: float = 0.0
var _walk_t: float = 0.0
var _roll_fix: float = 0.0


func _enter_tree() -> void:
	_live_count += 1


func _exit_tree() -> void:
	_live_count -= 1
	if _live_count <= 0:
		_live_count = 0
		_frame_cache.clear()


func _ready() -> void:
	_body = get_parent()
	if sprite == null:
		sprite = _body.get_node_or_null(^"Sprite2D") as Sprite2D
	_health = _body.get_node_or_null(^"HealthComponent")
	_body_animator = _body.get_node_or_null(^"BodyAnimator")
	_tool_pivot = _body.get_node_or_null(^"ToolPivot") as Node2D
	# Desync idle waggles without consuming the global RNG (tests/gameplay seed it).
	_idle_t = fposmod(float(get_instance_id() % 997) * 0.618, GameConfig.CHARACTER_IDLE_CYCLE_SEC)
	if _health:
		# Connected before the character's own _ready() connects, so the KO
		# frame is already showing when it reacts to `died` (KO launch effects).
		if _health.has_signal(&"damaged"):
			_health.damaged.connect(_on_damaged)
		if _health.has_signal(&"died"):
			_health.died.connect(_on_died)
	# Helper._ready() assigns its old 1x texture after us: take the sprite back.
	if not _body.is_node_ready():
		_body.ready.connect(_setup, CONNECT_ONE_SHOT)
	_setup()


## Switches to another sheet at runtime (e.g. B3's MEGA BLUE:
## `look.set_character(&"boss_mega_blue")`). Keeps the current pose.
func set_character(id: StringName) -> void:
	character = id
	_setup()


func get_character() -> StringName:
	return _resolve_character()


## Shows `p` for `seconds`, whatever the parent is doing (KO still wins).
## For scripted moments, e.g. the boss holding WINDUP before a slam.
func force_pose(p: Pose, seconds: float) -> void:
	_forced_pose = p
	_forced_left = seconds
	_update(0.0)


func get_pose() -> Pose:
	return pose


## The face on the current frame: smug, smug_b, rage, pain, ko or roll.
func get_expression() -> StringName:
	return FRAME_EXPRESSIONS[_frame_index] if _frame_index >= 0 and _frame_index < FRAME_EXPRESSIONS.size() else &"smug"


func get_frame_index() -> int:
	return _frame_index


func get_frame_texture(index: int) -> Texture2D:
	return _frames[index] if index >= 0 and index < _frames.size() else null


## Number of frames in the current sheet.
func get_frame_count() -> int:
	return _frames.size()


## Feet position inside a frame (sheet pixels) for the current sheet.
func get_anchor() -> Vector2:
	return BOSS_ANCHOR if _resolve_character() == BOSS else ANCHOR


func get_frame_size() -> Vector2:
	return BOSS_FRAME_SIZE if _resolve_character() == BOSS else FRAME_SIZE


func _physics_process(delta: float) -> void:
	_update(delta)


# --- Setup -------------------------------------------------------------------

func _resolve_character() -> StringName:
	if character != &"":
		return character
	var script: Script = _body.get_script() if _body else null
	var cls: StringName = script.get_global_name() if script else &""
	match cls:
		&"Player":
			return &"player"
		&"Neighbor":
			return &"neighbor"
		&"Helper":
			return &"helper_blue" if int(_body.get("team")) == GameConfig.Team.BLUE else &"helper_red"
		&"Buddy":
			return &"buddy"
	return &"player"


func _setup() -> void:
	if sprite == null:
		return
	var id := _resolve_character()
	_frames = load_frames(id)
	if _frames.is_empty():
		push_warning("CharacterLook: no sheet for %s" % id)
		return
	var anchor := get_anchor()
	sprite.hframes = 1
	sprite.vframes = 1
	sprite.frame = 0
	sprite.region_enabled = false
	sprite.centered = false
	sprite.offset = -anchor + Vector2(0.0, _roll_fix)
	sprite.scale = Vector2.ONE * ART_SCALE * display_scale
	if sprite.has_meta(&"base_scale"):
		sprite.set_meta(&"base_scale", sprite.scale)
	# Our frame first, so the scene's placeholder frame is not "adopted" below.
	_frame_index = clampi(_frame_index, 0, _frames.size() - 1)
	sprite.texture = _frames[_frame_index]
	_update(0.0)


## The AtlasTexture frames of a sheet (cached, shared by all instances).
static func load_frames(id: StringName) -> Array:
	if _frame_cache.has(id):
		return _frame_cache[id]
	var path := SHEET_DIR + String(id) + ".png"
	var frames: Array = []
	if ResourceLoader.exists(path):
		var sheet := load(path) as Texture2D
		var size := BOSS_FRAME_SIZE if id == BOSS else FRAME_SIZE
		var count := int(sheet.get_width() / size.x)
		for i in count:
			var atlas := AtlasTexture.new()
			atlas.atlas = sheet
			atlas.region = Rect2(Vector2(i * size.x, 0.0), size)
			atlas.filter_clip = true
			frames.append(atlas)
	_frame_cache[id] = frames
	return frames


## Is `tex` one of our sheets' frames (or a whole sheet)?
static func is_look_texture(tex: Texture2D) -> bool:
	if tex is AtlasTexture:
		tex = (tex as AtlasTexture).atlas
	return tex != null and tex.resource_path.begins_with(SHEET_DIR)


# --- Polling -------------------------------------------------------------------

func _update(delta: float) -> void:
	if sprite == null or _frames.is_empty():
		return
	_adopt_foreign_sheet()
	_hurt_left = maxf(0.0, _hurt_left - delta)
	_strike_left = maxf(0.0, _strike_left - delta)
	_forced_left = maxf(0.0, _forced_left - delta)
	if _forced_left <= 0.0:
		_forced_pose = -1
	var cooldown := _read_float(&"_attack_cooldown", _read_float(&"_cooldown", 0.0))
	if cooldown > _last_cooldown + 0.05:
		_strike_left = GameConfig.CHARACTER_STRIKE_POSE_SEC
	_last_cooldown = cooldown
	var rolling: bool = _body.has_method(&"is_rolling") and _body.is_rolling()
	_sync_roll_fix(rolling)
	pose = _pick_pose(rolling)
	_set_frame(_frame_for(pose, delta))


func _pick_pose(rolling: bool) -> Pose:
	if _is_knocked_out():
		return Pose.KO
	if _forced_pose >= 0:
		return _forced_pose as Pose
	if _hurt_left > 0.0:
		return Pose.HURT
	if rolling and _frames.size() > POSE_FRAMES[Pose.ROLL][0]:
		return Pose.ROLL
	if _read_float(&"_windup", 0.0) > 0.0:
		return Pose.WINDUP
	if _strike_left > 0.0:
		return Pose.STRIKE
	# Helpers swinging their tool (chopping, guard/minion hits).
	if _tool_pivot and absf(_tool_pivot.rotation) > 0.4:
		return Pose.STRIKE
	if _speed() > GameConfig.CHARACTER_MOVING_SPEED and not (_body.has_method(&"is_busy") and _body.is_busy()):
		return Pose.WALK
	return Pose.IDLE


func _frame_for(p: Pose, delta: float) -> int:
	var frames: Array = POSE_FRAMES[p]
	match p:
		Pose.IDLE:
			_idle_t = fmod(_idle_t + delta, GameConfig.CHARACTER_IDLE_CYCLE_SEC)
			var waggle := _idle_t > GameConfig.CHARACTER_IDLE_CYCLE_SEC - GameConfig.CHARACTER_IDLE_WAGGLE_SEC
			return frames[1] if waggle else frames[0]
		Pose.WALK:
			# Follow BodyAnimator's step phase so feet land when the bob is lowest.
			var phase = _body_animator.get(&"_t") if _body_animator else null
			if phase == null:
				_walk_t += delta * TAU * 2.2 * clampf(_speed() / 200.0, 0.6, 1.6)
				phase = _walk_t
			return frames[posmod(roundi(float(phase) / (PI * 0.5)), 4)]
	return frames[0]


func _set_frame(index: int) -> void:
	index = clampi(index, 0, _frames.size() - 1)
	var tex: Texture2D = _frames[index]
	if index != _frame_index or sprite.texture != tex:
		_frame_index = index
		sprite.texture = tex


## Someone else put a texture on the sprite: an old 1x texture (Helper._ready)
## is replaced; one of our sheets (e.g. the boss sheet) switches character.
func _adopt_foreign_sheet() -> void:
	var tex := sprite.texture
	if tex == null or _frames.has(tex):
		return
	if is_look_texture(tex):
		var sheet: Texture2D = (tex as AtlasTexture).atlas if tex is AtlasTexture else tex
		var id := StringName(sheet.resource_path.get_file().get_basename())
		if id in CHARACTERS and id != _resolve_character():
			character = id
			_setup()
			return
	_frame_index = -1
	if sprite.hframes != 1 or sprite.vframes != 1:
		sprite.hframes = 1
		sprite.vframes = 1
		sprite.frame = 0


func _read_float(prop: StringName, fallback: float) -> float:
	var v = _body.get(prop)
	return float(v) if v is float or v is int else fallback


func _speed() -> float:
	var v = _body.get(&"velocity")
	return (v as Vector2).length() if v is Vector2 else 0.0


func _is_knocked_out() -> bool:
	if _body.has_method(&"is_knocked_out") and _body.is_knocked_out():
		return true
	return _health != null and _health.has_method(&"is_dead") and _health.is_dead()


# --- Dodge roll --------------------------------------------------------------

## player.gd shifts the sprite for 1x art while rolling (offset.y += 32,
## position.y = -32 so the spin pivots mid-body). 2x art at scale 0.5 needs a
## bit more so the spin pivots on the roll frame's centre.
func _sync_roll_fix(rolling: bool) -> void:
	var want := 0.0
	if rolling:
		var anchor := get_anchor()
		want = anchor.y - PLAYER_ROLL_OFFSET - ROLL_PIVOT_ROW
	if is_equal_approx(want, _roll_fix):
		return
	var diff := want - _roll_fix
	var unfixed_y := sprite.offset.y
	sprite.offset.y += diff
	_roll_fix = want
	if rolling:
		_fix_fresh_afterimages(unfixed_y, diff)


## Fx.afterimage() ghosts made in the same physics frame the roll started (before
## we could add our shift) get the shift and the roll frame too.
func _fix_fresh_afterimages(unfixed_y: float, diff: float) -> void:
	var parent := sprite.get_parent().get_parent() if sprite.get_parent() else null
	if parent == null:
		return
	var n := parent.get_child_count()
	for i in range(n - 1, maxi(-1, n - 5), -1):
		var ghost := parent.get_child(i) as Sprite2D
		if ghost and ghost != sprite and _frames.has(ghost.texture) and is_equal_approx(ghost.offset.y, unfixed_y):
			ghost.offset.y += diff
			ghost.texture = _frames[POSE_FRAMES[Pose.ROLL][0]] if _frames.size() > 10 else ghost.texture


# --- Health reactions ----------------------------------------------------------

func _on_damaged(_amount: int) -> void:
	_hurt_left = GameConfig.CHARACTER_HURT_POSE_SEC
	_update(0.0)


func _on_died() -> void:
	_update(0.0)
