class_name ArmsCatalog
extends RefCounted
## v0.10 [ARMS]: the build-mode pieces (walls, traps, mines). Names, texts, art paths and
## footprints in one place. Numbers live in GameConfig.ARMS_PIECES and are read through
## GameState.get_arms_stat() / get_arms_cost() / get_arms_problem().
## Art: tools/render_v10_arms.py -> assets/sprites/arms/hd/ (2x, shown at 0.5,
## bottom-centre anchored: the canvas bottom row is the piece's origin = the FRONT edge of
## its footprint, so y-sorting works like for buildings).

const ART_DIR := "res://assets/sprites/arms/hd/"
const NAMES := {
	&"wall": "Log Wall",
	&"spike_trap": "Spike Trap",
	&"sticky_trap": "Sticky Trap",
	&"mine": "Bomb-Shroom",
}
## One line for the build bar.
const HINTS := {
	&"wall": "Solid. Raiders break it or walk around.",
	&"spike_trap": "Hurts and slows whoever steps on it.",
	&"sticky_trap": "Holds whoever steps in it.",
	&"mine": "Blows up when an enemy comes close.",
}


static func kinds() -> Array[StringName]:
	return GameConfig.ARMS_KINDS


static func has_kind(kind: StringName) -> bool:
	return GameConfig.ARMS_PIECES.has(kind)


static func display_name(kind: StringName) -> String:
	return NAMES.get(kind, String(kind))


static func hint(kind: StringName) -> String:
	return HINTS.get(kind, "")


## Solid pieces block walkers (a footprint on physics layer 4) and change the Nav grid.
static func is_solid(kind: StringName) -> bool:
	return kind == &"wall"


## Only walls can be turned (R in build mode): along the lane or across it.
static func can_turn(kind: StringName) -> bool:
	return GameConfig.ARMS_PIECES.get(kind, {}).has(&"size_turned")


static func unlock_level(kind: StringName) -> int:
	return int(GameConfig.ARMS_PIECES.get(kind, {}).get(&"unlock", 1))


## Footprint size in world px.
static func size_of(kind: StringName, turned: bool = false) -> Vector2:
	var row: Dictionary = GameConfig.ARMS_PIECES.get(kind, {})
	if turned and row.has(&"size_turned"):
		return row[&"size_turned"]
	return row.get(&"size", Vector2(32, 16))


## The footprint of a piece standing at `pos` (its origin = bottom-centre of the rect).
static func rect_at(kind: StringName, pos: Vector2, turned: bool = false) -> Rect2:
	var size := size_of(kind, turned)
	return Rect2(pos.x - size.x * 0.5, pos.y - size.y, size.x, size.y)


## Art file of a piece: state "" (fresh), "_dmg", "_wreck" (walls), "_sprung", "_spent"
## (traps), "_lit" (mine); "_shadow" / "_glow" variants hang on the same name.
static func art_path(kind: StringName, state: String = "", turned: bool = false) -> String:
	var base := String(kind) + ("_turned" if turned and can_turn(kind) else "")
	return ART_DIR + base + state + ".png"


static func texture(kind: StringName, state: String = "", turned: bool = false) -> Texture2D:
	var tex := BuildingArt.load_tex(art_path(kind, state, turned))
	if tex == null and state != "":
		tex = BuildingArt.load_tex(art_path(kind, "", turned))
	return tex


## Distance from `point` to a rect (0 inside).
static func rect_distance(rect: Rect2, point: Vector2) -> float:
	var nearest := Vector2(clampf(point.x, rect.position.x, rect.end.x), clampf(point.y, rect.position.y, rect.end.y))
	return point.distance_to(nearest)
