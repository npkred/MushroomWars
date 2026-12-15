class_name RanchAnimal
extends Area2D
## v0.11 [RANCH] One animal of the pen (or a bee hive). RanchArea makes one per saved
## animal (GameState.get_ranch_animals()) and calls refresh() when the ranch changes;
## nothing here is saved. An interactable (layer 16); E does the most useful thing:
##   products ready -> collect them, else not petted today -> pet it (hearts),
##   else it can have a treat -> give it. Asleep at night: you can still collect.
## It wanders inside `roam` (world rect) by day with two walk frames, and sleeps at night.
## A bubble with the product bobs over it while something is ready; its name and mood
## show while you stand by it. Hives stand still: their bees are drawn around them.

const FRAME_SEC := 0.22
const LABEL_FONT := preload("res://assets/fonts/LilitaOne-Regular.woff2")

var animal_id: int = 0
var kind: StringName = &"snail"
var roam: Rect2 = Rect2()
## The saved dictionary (refreshed by RanchArea; read only here).
var data: Dictionary = {}
var sprite: Sprite2D
var bubble: Sprite2D
var label: Label

var _rng := RandomNumberGenerator.new()
var _target: Vector2 = Vector2.INF
var _pause: float = 0.0
var _frame_t: float = 0.0
var _frame_b: bool = false
var _t: float = 0.0
var _highlighted: bool = false
var _asleep: bool = false
var _bees: Node2D


func _init() -> void:
	collision_layer = 16
	collision_mask = 0
	monitoring = false
	var shape := CollisionShape2D.new()
	var circle := CircleShape2D.new()
	circle.radius = 17.0
	shape.shape = circle
	shape.position = Vector2(0, -8)
	add_child(shape)
	sprite = Sprite2D.new()
	sprite.name = "Sprite"
	sprite.scale = Vector2(0.5, 0.5)
	add_child(sprite)
	bubble = Sprite2D.new()
	bubble.name = "Bubble"
	bubble.scale = Vector2(0.3, 0.3)
	bubble.z_index = 5
	bubble.visible = false
	add_child(bubble)
	label = Label.new()
	label.name = "Label"
	label.add_theme_font_override("font", LABEL_FONT)
	label.add_theme_font_size_override("font_size", 26)
	label.add_theme_color_override("font_outline_color", Color(0.06, 0.03, 0.02))
	label.add_theme_constant_override("outline_size", 9)
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.size = Vector2(360, 40)
	label.scale = Vector2(0.5, 0.5)
	label.position = Vector2(-90, -62)
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.z_index = 6
	label.visible = false
	add_child(label)


## Call before add_child().
func setup(p_data: Dictionary, p_roam: Rect2, at: Vector2) -> void:
	animal_id = int(p_data.get("id", 0))
	kind = StringName(p_data.get("kind", "snail"))
	roam = p_roam
	position = at
	_rng.seed = animal_id * 7919 + 13
	name = "Animal%d" % animal_id
	if is_hive():
		sprite.texture = RanchCatalog.texture("hive")
		_bees = Node2D.new()
		_bees.name = "Bees"
		_bees.z_index = 4
		_bees.draw.connect(_draw_bees)
		add_child(_bees)
		label.position.y = -78
	bubble.texture = RanchCatalog.product_icon(GameConfig.RANCH_KINDS[kind].product)
	bubble.material = MayhemFx.unshaded_material(false)
	refresh(p_data)


func _ready() -> void:
	add_to_group("interactable")
	add_to_group("ranch_animal")


func is_hive() -> bool:
	return kind == &"bee"


func is_baby() -> bool:
	return int(data.get("baby", 0)) > 0


func is_taken() -> bool:
	return bool(data.get("taken", false))


func get_mood() -> int:
	return int(data.get("mood", 0))


func get_ready() -> int:
	return int(data.get("ready", 0))


func get_display_name() -> String:
	return String(data.get("name", ""))


## RanchArea: the saved dictionary changed.
func refresh(p_data: Dictionary) -> void:
	data = p_data
	visible = not is_taken()
	set_deferred("monitorable", visible)
	if not is_hive():
		var size := 0.34 if is_baby() else 0.5
		if not is_equal_approx(sprite.scale.y, size):
			sprite.scale = Vector2.ONE * size
			if sprite.has_meta(&"base_scale"):
				sprite.remove_meta(&"base_scale")  # Fx.pop() remembers the size it found
	bubble.visible = get_ready() > 0
	label.text = "%s  %d%%" % [get_display_name(), get_mood()]
	label.add_theme_color_override("font_color", RanchCatalog.mood_color(get_mood()))
	_show_frame()


func _process(delta: float) -> void:
	_t += delta
	var asleep := TimeManager.is_night()
	if asleep != _asleep:
		_asleep = asleep
		_show_frame()
	if bubble.visible:
		bubble.position = Vector2(0, (-58.0 if is_hive() else -40.0) - absf(sin(_t * 3.2)) * 5.0)
	if _bees:
		_bees.visible = not _asleep
		_bees.queue_redraw()
		return
	if _asleep or is_taken():
		return
	_wander(delta)


func _wander(delta: float) -> void:
	var speed := float(GameConfig.RANCH_KINDS[kind].speed) * (1.25 if is_baby() else 1.0)
	if _pause > 0.0:
		_pause -= delta
		return
	if _target == Vector2.INF:
		_target = Vector2(_rng.randf_range(roam.position.x, roam.end.x), _rng.randf_range(roam.position.y, roam.end.y))
	var to := _target - global_position
	if to.length() < 3.0:
		_target = Vector2.INF
		_pause = _rng.randf_range(0.8, 3.2)
		_frame_b = false
		_show_frame()
		return
	global_position += to.normalized() * speed * delta
	if absf(to.x) > 1.0:
		sprite.flip_h = to.x < 0.0
	_frame_t += delta
	if _frame_t >= FRAME_SEC:
		_frame_t = 0.0
		_frame_b = not _frame_b
		_show_frame()


func _show_frame() -> void:
	if is_hive():
		return
	var art: String = RanchCatalog.LOOKS[kind].art
	sprite.texture = RanchCatalog.texture(art + ("_sleep" if _asleep else ("_b" if _frame_b else "_a")))


func _draw_bees() -> void:
	for i in 3:
		var a := _t * (2.6 + i * 0.7) + i * 2.1
		var p := Vector2(cos(a) * (16.0 + i * 5.0), -30.0 + sin(a * 1.7) * 9.0 - i * 4.0)
		_bees.draw_circle(p, 2.2, Color(0.1, 0.08, 0.05))
		_bees.draw_circle(p, 1.4, Color(1.0, 0.82, 0.2))


# --- Interactable --------------------------------------------------------------------

## What E would do now: &"collect", &"pet", &"treat" or &"" (nothing).
func get_action() -> StringName:
	if is_taken():
		return &""
	if get_ready() > 0:
		return &"collect"
	if _asleep:
		return &""
	if not bool(data.get("petted", false)):
		return &"pet"
	if GameState.get_ranch_treat_source(animal_id) != &"":
		return &"treat"
	return &""


func get_interact_prompt() -> String:
	match get_action():
		&"collect":
			return tr("[E] Collect %d %s") % [get_ready(), RanchCatalog.item_name(GameConfig.RANCH_KINDS[kind].product)]
		&"pet":
			return tr("[E] Visit the bees") if is_hive() else tr("[E] Pet %s") % get_display_name()
		&"treat":
			return tr("[E] Give %s a treat (%s)") % [get_display_name(), _treat_text()]
	return ""


func _treat_text() -> String:
	var source := GameState.get_ranch_treat_source(animal_id)
	var def: Dictionary = GameConfig.RANCH_KINDS[kind]
	if source == &"flowers":
		return tr("%d flowers") % (int(def.treat_amount) if def.treat == &"flowers" else GameConfig.RANCH_SNACK_FLOWERS)
	return RanchCatalog.item_name(source)


func set_highlighted(on: bool) -> void:
	_highlighted = on
	label.visible = on
	sprite.self_modulate = Color(1.2, 1.2, 1.1) if on else Color.WHITE


func interact(_player: Node) -> void:
	var at := global_position + Vector2(0, -24)
	match get_action():
		&"collect":
			var item: StringName = GameConfig.RANCH_KINDS[kind].product
			var n := GameState.collect_ranch_animal(animal_id)
			if n <= 0:
				return
			Events.sfx_cue.emit(&"ranch_collect", global_position)
			Fx.float_text(get_parent(), at, "+%d %s" % [n, RanchCatalog.item_name(item)], Color(1.0, 0.9, 0.5))
			Fx.burst(get_parent(), at, &"sparkle")
			if not Arcade.paused:
				Arcade.add_score(GameConfig.RANCH_COLLECT_SCORE * n, at, &"ranch")
				Arcade.add_xp(GameConfig.RANCH_COLLECT_XP * n)
			Events.ranch_product_collected.emit(item, n, global_position)
		&"pet":
			var before := get_mood()
			if not GameState.pet_ranch_animal(animal_id):
				return
			Events.sfx_cue.emit(&"ranch_pet", global_position)
			Fx.burst(get_parent(), at, &"petals", Color(1.0, 0.45, 0.6), 0.7)
			Fx.float_text(get_parent(), at, tr("+%d mood") % (get_mood() - before), Color(1.0, 0.6, 0.75))
			Fx.pop(sprite, 0.2)
			_pause = 1.2
			Events.ranch_animal_petted.emit(kind, global_position)
		&"treat":
			var gain := GameState.treat_ranch_animal(animal_id)
			if gain <= 0:
				return
			Events.sfx_cue.emit(&"ranch_feed", global_position)
			Fx.burst(get_parent(), at, &"leaves", Color.WHITE, 0.5)
			Fx.float_text(get_parent(), at, tr("Yum! +%d mood") % gain, Color(0.7, 1.0, 0.6))
			Fx.pop(sprite, 0.2)
