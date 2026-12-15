class_name FolkPlaces
extends Node2D
## v0.12 FOLK: the world side of the folk (the Overworld/YSort/FolkPlaces slot, y-sorted):
## the six FolkPersons and their benches, the mailbox by your house, the festival ground in
## the meadow (the ribbon pole always; arch, prize table and bunting on festival days) and
## Perry's crate by the big tree at the east end of the road. Nothing here is solid, so the
## Nav grid never changes. Rules live in FolkDirector (Main/Folk).

const ART := "res://assets/sprites/folk/hd/"
## Texture px from the sprite's bottom edge up to its ground line (tools/render_v11_folk.py).
const GROUND_PX := {"mailbox": 8, "mailbox_full": 8, "festival_arch": 8, "festival_table": 34, "festival_pole": 22,
	"folk_bench": 16, "trader_crate": 22}


## Something you can press E at: a sprite, a reach, a prompt and a callback.
class Spot extends Area2D:
	var prompt: String = ""
	var sprite: Sprite2D
	var on_interact: Callable
	var usable: Callable

	func _ready() -> void:
		add_to_group("interactable")

	func get_interact_prompt() -> String:
		return prompt

	func get_interact_priority() -> float:
		return 1.5

	func interact(player: Node) -> void:
		if on_interact.is_valid():
			on_interact.call(player)

	func set_highlighted(on: bool) -> void:
		if sprite:
			sprite.modulate = Color(1.14, 1.12, 1.04) if on else Color.WHITE
			if on:
				Fx.pop(sprite, 0.04)


var people: Dictionary = {}
var mailbox: Spot
var prize_table: Spot
var trader: Spot
var festival_decor: Node2D
var director: FolkDirector

var _mail_full: Texture2D
var _mail_empty: Texture2D
var _trader_look: Node2D
var _check: float = 0.0
var _score_label: Label


func _ready() -> void:
	add_to_group("folk_places")
	for f in FolkCatalog.FOLK:
		_prop("folk_bench", f.home + Vector2(0, -10), "Bench" + String(f.id).capitalize())
		var person := FolkPerson.make(f.id)
		add_child(person)
		people[f.id] = person
	_build_mailbox()
	_build_festival()
	_build_trader()
	Events.folk_changed.connect(_sync)
	Events.day_started.connect(func(_d: int) -> void: _sync())
	Events.night_started.connect(func(_d: int) -> void: _sync())
	_sync.call_deferred()


func _director() -> FolkDirector:
	if director == null and is_inside_tree():
		director = get_tree().get_first_node_in_group("folk_director") as FolkDirector
	return director


func get_person(id: StringName) -> FolkPerson:
	return people.get(id) as FolkPerson


## A pre-rendered prop (2x art, bottom-centre) with its ground shadow.
func _prop(art: String, pos: Vector2, node_name: String, parent: Node = null) -> Node2D:
	var holder := Node2D.new()
	holder.name = node_name
	holder.position = pos
	var shadow_tex := load(ART + art + "_shadow.png") as Texture2D
	if shadow_tex:
		var sh := GroundShadow.new()
		sh.name = "Shadow"
		sh.texture = shadow_tex
		sh.scale = Vector2(0.5, 0.5)
		holder.add_child(sh)
	holder.add_child(_sprite(art))
	(parent if parent else self).add_child(holder)
	return holder


func _sprite(art: String) -> Sprite2D:
	var tex := load(ART + art + ".png") as Texture2D
	var s := Sprite2D.new()
	s.name = "Sprite2D"
	s.texture = tex
	s.scale = Vector2(0.5, 0.5)
	s.centered = false
	s.offset = Vector2(-tex.get_width() / 2.0, -tex.get_height() + float(GROUND_PX.get(art, 8)))
	return s


func _spot(node_name: String, art: String, pos: Vector2, reach: Vector2, prompt: String, cb: Callable) -> Spot:
	var spot := Spot.new()
	spot.name = node_name
	spot.position = pos
	spot.prompt = prompt
	spot.on_interact = cb
	spot.collision_layer = 16
	spot.collision_mask = 0
	spot.monitoring = false
	var shadow_tex := load(ART + art + "_shadow.png") as Texture2D
	if shadow_tex:
		var sh := GroundShadow.new()
		sh.name = "Shadow"
		sh.texture = shadow_tex
		sh.scale = Vector2(0.5, 0.5)
		spot.add_child(sh)
	spot.sprite = _sprite(art)
	spot.add_child(spot.sprite)
	var shape := CollisionShape2D.new()
	var rect := RectangleShape2D.new()
	rect.size = reach
	shape.shape = rect
	shape.position = Vector2(0, -reach.y * 0.25)
	spot.add_child(shape)
	return spot


func _set_spot_on(spot: Spot, on: bool) -> void:
	spot.visible = on
	spot.collision_layer = 16 if on else 0


# --- The mailbox --------------------------------------------------------------------------

func _build_mailbox() -> void:
	_mail_empty = load(ART + "mailbox.png")
	_mail_full = load(ART + "mailbox_full.png")
	mailbox = _spot("Mailbox", "mailbox", GameConfig.FOLK_MAILBOX_POS, Vector2(46, 60), "[E] Check the mailbox", _on_mailbox)
	add_child(mailbox)


func _on_mailbox(_player: Node) -> void:
	var d := _director()
	if d == null or not d.can_open_menu():
		return
	if d.has_mail():
		d.talk_menu.open_mail()
	elif d.is_chapter_open(6):
		Events.show_message.emit(tr("No mail. Nice mailbox, though."))
	else:
		Events.show_message.emit(tr("No mail. The mailbox is not ugly. Is it?"))


# --- The festival ground --------------------------------------------------------------------

func _build_festival() -> void:
	var at := GameConfig.FOLK_FESTIVAL_POS
	_prop("festival_pole", at + Vector2(-64, 52), "FestivalPole")
	festival_decor = Node2D.new()
	festival_decor.name = "FestivalDecor"
	festival_decor.y_sort_enabled = true
	add_child(festival_decor)
	_prop("festival_arch", at + Vector2(0, -62), "Arch", festival_decor)
	prize_table = _spot("PrizeTable", "festival_table", at + Vector2(30, 14), Vector2(120, 70), "[E] Prize table", _on_prize_table)
	festival_decor.add_child(prize_table)
	_score_label = FolkPerson._world_label("", 24, Color(1.0, 0.9, 0.5), 8)
	_score_label.name = "Score"
	_score_label.size = Vector2(520, 34)
	_score_label.position = Vector2(-130, -84)
	prize_table.add_child(_score_label)


func _on_prize_table(_player: Node) -> void:
	var d := _director()
	if d == null or not d.is_festival_on():
		return
	if d.is_festival_claimed():
		Events.show_message.emit(tr("Granny Inkcap: \"One prize each, dear. Go and enjoy the pie.\""))
	elif d.claim_festival() <= 0:
		var need: int = GameConfig.FESTIVAL_TIERS[GameState.get_season()][0]
		Events.show_message.emit(tr("Granny Inkcap: \"Nothing to judge yet, dear. %s: %d of %d for bronze.\"") % [
			tr(FolkStory.CONTESTS[GameState.get_season()].what), d.get_festival_score(), need])


# --- Perry's crate --------------------------------------------------------------------------

func _build_trader() -> void:
	trader = _spot("Trader", "trader_crate", GameConfig.FOLK_TRADER_POS, Vector2(110, 70), "[E] Psst. Trade", _on_trader)
	add_child(trader)
	# Perry himself, half behind his crate.
	var body := CharacterBody2D.new()
	body.name = "Perry"
	body.collision_layer = 0
	body.collision_mask = 0
	body.position = Vector2(34, -6)
	var spr := Sprite2D.new()
	spr.name = "Sprite2D"
	spr.centered = false
	spr.flip_h = true
	var anim := FolkPerson.BODY_SCRIPT.new() as BodyAnimator
	anim.name = "BodyAnimator"
	anim.target = spr
	anim.shadow_size = Vector2(14, 4.5)
	body.add_child(anim)
	body.add_child(spr)
	var look := FolkPerson.LOOK_SCRIPT.new() as CharacterLook
	look.name = "CharacterLook"
	look.character = &"folk_perry"
	look.sprite = spr
	look.display_scale = 0.8
	body.add_child(look)
	trader.add_child(body)
	_trader_look = body


func _on_trader(_player: Node) -> void:
	var d := _director()
	if d and d.is_trader_here() and d.can_open_menu():
		d.talk_menu.open_trader()


# --- Keeping it current ---------------------------------------------------------------------

func _process(delta: float) -> void:
	_check -= delta
	if _check <= 0.0:
		_check = 0.5
		_sync()


func _sync() -> void:
	var d := _director()
	if d == null:
		return
	var quiet := d.tutorial_active()
	_set_spot_on(mailbox, not quiet)
	mailbox.sprite.texture = _mail_full if d.has_mail() else _mail_empty
	var fest := d.is_festival_on()
	festival_decor.visible = fest
	_set_spot_on(prize_table, fest)
	if fest:
		var tiers: Array = GameConfig.FESTIVAL_TIERS[GameState.get_season()]
		_score_label.text = "%s: %d  (%d / %d / %d)" % [tr(FolkStory.CONTESTS[GameState.get_season()].name),
			d.get_festival_score(), tiers[0], tiers[1], tiers[2]]
	_set_spot_on(trader, d.is_trader_here())
