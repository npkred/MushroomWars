extends Area2D
## v0.10 [RIVAL]: the neighbor's notice board next to his house (made by Main/Rival, added
## to Overworld/YSort at GameConfig.RIVAL_NOTICE_POS). The place to look up what he bought
## with his own coins: the prompt gives the count at a glance, E opens the ledger
## (rival_ledger.gd). Reuses the Town Hall board art, tinted blue (it is HIS board).

const BOARD := preload("res://assets/sprites/village/hd/town_hall_board.png")
const SHADOW := preload("res://assets/sprites/village/hd/town_hall_board_shadow.png")
const TINT := Color(0.62, 0.78, 1.25)

## Opened on E (a RivalLedger).
var ledger: Node = null
var sprite: Sprite2D = null


func _ready() -> void:
	add_to_group("interactable")
	add_to_group("rival_notice")
	collision_layer = 16
	collision_mask = 0
	monitoring = false
	var shadow := GroundShadow.new()
	shadow.name = "Shadow"
	shadow.scale = Vector2(0.4, 0.4)
	shadow.texture = SHADOW
	add_child(shadow)
	sprite = Sprite2D.new()
	sprite.name = "Sprite2D"
	sprite.texture = BOARD
	sprite.centered = false
	sprite.offset = Vector2(-69, -135)
	sprite.scale = Vector2(0.4, 0.4)
	sprite.modulate = TINT
	add_child(sprite)
	var shape := CollisionShape2D.new()
	var circle := CircleShape2D.new()
	circle.radius = 38.0
	shape.shape = circle
	shape.position = Vector2(0, -14)
	add_child(shape)


func get_interact_prompt() -> String:
	var owned := GameState.get_rival_upgrade_count()
	if owned <= 0:
		return "[E] The neighbor's notice board"
	return tr("[E] The neighbor's notice board  -  %d upgrades") % owned


func interact(_player: Node) -> void:
	if ledger != null and ledger.has_method("open"):
		ledger.call("open")
