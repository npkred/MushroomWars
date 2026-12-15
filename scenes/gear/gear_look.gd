extends Node2D
## v0.11 [GEAR] What the player wears, drawn on him: a child of the player's Sprite2D (so it
## follows the bob, the squash, the dodge spin and the state `modulate`), with one small sprite
## per slot that shows the piece's icon: the hat on the cap, the body piece on the stem, the
## charm on a string at his side. The hand piece is not shown (the weapon is there).
## CharacterLook is not touched: this only adds children and never changes the sprite.
## Positions are in sheet pixels (the sprite is shown at 0.5), feet at the origin.

## slot -> [position, scale, the icon pixel that sits on that position]
const PLACES := {
	&"head": [Vector2(0, -116), 0.58, Vector2(64, 106)],
	&"body": [Vector2(0, -22), 0.34, Vector2(64, 110)],
	&"charm": [Vector2(40, -50), 0.2, Vector2(64, 64)],
}

var _sprites: Dictionary = {}
var _worn: Dictionary = {}
var _flipped: bool = false


func _ready() -> void:
	for slot: StringName in PLACES:
		var s := Sprite2D.new()
		s.name = String(slot).capitalize()
		s.centered = false
		s.offset = -(PLACES[slot][2] as Vector2)
		s.scale = Vector2.ONE * float(PLACES[slot][1])
		s.position = PLACES[slot][0]
		s.visible = false
		add_child(s)
		_sprites[slot] = s
	Events.gear_changed.connect(func(_slot: StringName) -> void: refresh())
	Events.game_loaded.connect(func() -> void: refresh.call_deferred())
	refresh()


## The piece shown in a slot (&"" = none); tests read it.
func get_shown(slot: StringName) -> StringName:
	return _worn.get(slot, &"")


func refresh() -> void:
	for slot: StringName in _sprites:
		var id := GameState.get_equipped(slot)
		var s: Sprite2D = _sprites[slot]
		_worn[slot] = id
		s.visible = id != &""
		if id != &"":
			s.texture = load(String(GearCatalog.get_piece(id).get("icon", GearCatalog.PLAIN_ICON)))


func _process(_delta: float) -> void:
	var sprite := get_parent() as Sprite2D
	var owner_node := sprite.get_parent() if sprite else null
	if owner_node == null:
		return
	# Lying knocked out or mid-roll the cap is somewhere else: take the pieces off for a moment.
	var down: bool = owner_node.has_method("is_knocked_out") and owner_node.is_knocked_out()
	var rolling: bool = owner_node.has_method("is_rolling") and owner_node.is_rolling()
	visible = not down and not rolling
	if sprite.flip_h != _flipped:
		_flipped = sprite.flip_h
		for slot: StringName in _sprites:
			var s: Sprite2D = _sprites[slot]
			var at: Vector2 = PLACES[slot][0]
			s.position = Vector2(-at.x if _flipped else at.x, at.y)
			s.scale.x = absf(s.scale.x) * (-1.0 if _flipped else 1.0)
