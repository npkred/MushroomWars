class_name RanchArea
extends Node2D
## v0.11 [RANCH] The ranch in the west meadow (slot Overworld/YSort/Ranch, children at world
## positions, y-sorted with everything else). Rules and numbers are GameState's ("RANCH"
## section, saved in extras "ranch"); this node shows them and runs the day:
##
## - The SIGN (always there): E opens the RanchMenu (build the pen, buy animals and the
##   watch beetle, fill the trough, rename, sell products). Inert while the tutorial runs.
## - The PEN once built: a back sprite (back + side rails) and a front sprite (front rail
##   with the gate gap) per fence level, solid rails on physics layer 4 (Events.nav_changed),
##   the feed TROUGH (hold E), the shed (pen level 1+), one hive per bee colony, the
##   kennel + watch beetle. Decor props inside the fence are hidden.
## - One RanchAnimal per saved animal (wandering inside the fence, see ranch_animal.gd).
## - Dawn (not when resuming a save): GameState.ranch_dawn(blooms on your fields), one
##   message about the morning.
## - Night: THE rule: from night RANCH_RUSTLER_FROM_NIGHT one rustler comes for an animal
##   unless the pen is guarded (GameState.is_ranch_guarded(): watch beetle or fence level 2).
##   One warning when he appears. Knock him out to get the animal back.
##
## Tests: enabled_override (-1 auto = no rustlers while Arcade.paused, 0 off, 1 on),
## timing_scale (shrinks his delay), spawn_rustler(at), sync().

const HELPER_SCENE := preload("res://scenes/characters/helper/helper.tscn")
const MENU_LAYER := 5
## Pixel of the pen centre in fence_back_*.png and of the gate's ground middle in
## fence_front_*.png (tools/render_v11_ranch.py BACK_ANCHOR / FRONT_ANCHOR).
const BACK_ANCHOR := Vector2(340, 200)
const FRONT_ANCHOR := Vector2(340, 92)
const RAIL := 8.0
const SIGN_FONT := preload("res://assets/fonts/LilitaOne-Regular.woff2")

## -1 = automatic (off while Arcade.paused, i.e. in tests), 0 = off, 1 = on.
var enabled_override: int = -1
## Tests: multiplies the rustler's delay.
var timing_scale: float = 1.0

var menu: RanchMenu
var sign_post: RanchStation
var trough: RanchStation
var pen: Node2D
var watch: Node2D
## animal id -> RanchAnimal.
var animals: Dictionary = {}
## Tonight's rustler job (null = none came yet).
var rustler: RustlerJob = null

var _built_key: String = ""
var _rustler_in: float = -1.0
var _watch_note: bool = false
var _sign_label: Label


func _ready() -> void:
	add_to_group("ranch_area")
	_build_sign()
	menu = RanchMenu.new()
	menu.name = "RanchMenu"
	menu.layer = MENU_LAYER
	menu.area = self
	add_child(menu)
	Events.ranch_changed.connect(sync)
	Events.upgrade_purchased.connect(func(_id: StringName, _level: int) -> void: sync())
	Events.game_loaded.connect(_on_game_loaded)
	Events.day_started.connect(_on_day_started)
	Events.night_started.connect(_on_night_started)
	Events.enemy_knocked_out.connect(_on_enemy_knocked_out)
	Events.game_over.connect(func(_reason: String) -> void: _rustler_in = -1.0)
	sync.call_deferred()


func _exit_tree() -> void:
	RanchCatalog.drop_cache()


func rustlers_on() -> bool:
	if enabled_override >= 0:
		return enabled_override == 1
	return not Arcade.paused


func get_center() -> Vector2:
	return GameConfig.RANCH_PEN_CENTER


## The fenced ground (world rect).
func get_pen_rect() -> Rect2:
	var half := GameConfig.RANCH_PEN_HALF
	return Rect2(get_center() - half, half * 2.0)


## Where animals wander: the fenced ground minus a margin.
func get_roam_rect() -> Rect2:
	return get_pen_rect().grow_individual(-22.0, -30.0, -22.0, -12.0)


## Just outside the gate (where you walk in, where a rustler stands).
func get_gate_position() -> Vector2:
	return get_center() + Vector2(0, GameConfig.RANCH_PEN_HALF.y + 16.0)


func get_animal(id: int) -> RanchAnimal:
	return animals.get(id) as RanchAnimal


func _tutorial_active() -> bool:
	var tutorial := get_tree().get_first_node_in_group("tutorial")
	return tutorial != null and tutorial.has_method("is_active") and tutorial.is_active()


# --- Building what the state says ----------------------------------------------------

## Makes the world match the saved ranch (cheap when nothing structural changed).
func sync() -> void:
	if not is_inside_tree():
		return
	var key := "%s|%d|%s|%s" % [GameState.has_ranch_pen(), GameState.get_ranch_fence_level(), GameState.has_ranch_shelter(),
		GameState.has_ranch_watch()]
	if key != _built_key:
		_built_key = key
		_build_pen()
	_sync_animals()
	if trough:
		trough.sprite.texture = RanchCatalog.texture("trough_full" if GameState.get_ranch_feed() > 0 else "trough")
	if _sign_label:
		_sign_label.text = tr("RANCH") if GameState.has_ranch_pen() else tr("FOR SALE")


func _build_sign() -> void:
	sign_post = RanchStation.new()
	sign_post.name = "Sign"
	sign_post.position = get_center() + GameConfig.RANCH_SIGN_OFFSET
	sign_post.setup(RanchCatalog.texture("sign"), Vector2(70, 60), Vector2(10, 8))
	sign_post.prompt_fn = _sign_prompt
	sign_post.use_fn = func(_player: Node) -> void: open_menu()
	add_child(sign_post)
	_sign_label = Label.new()
	_sign_label.name = "Text"
	_sign_label.add_theme_font_override("font", SIGN_FONT)
	_sign_label.add_theme_font_size_override("font_size", 22)
	_sign_label.add_theme_color_override("font_color", Color(0.25, 0.13, 0.06))
	_sign_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_sign_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_sign_label.size = Vector2(92, 34)
	_sign_label.scale = Vector2(0.5, 0.5)
	_sign_label.position = Vector2(-23, -43)
	_sign_label.rotation = 0.03
	_sign_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	sign_post.add_child(_sign_label)


func _sign_prompt() -> String:
	if _tutorial_active():
		return ""
	return "[E] Ranch" if GameState.has_ranch_pen() else "[E] Animal pen for sale"


func open_menu() -> void:
	if menu == null or GameState.is_game_over or _tutorial_active():
		return
	menu.open_menu()


func _build_pen() -> void:
	if pen:
		pen.queue_free()
		remove_child(pen)
		pen = null
		trough = null
		watch = null
		Events.nav_changed.emit()
	if not GameState.has_ranch_pen():
		return
	var c := get_center()
	var half := GameConfig.RANCH_PEN_HALF
	var level := clampi(GameState.get_ranch_fence_level(), 0, 2)
	pen = Node2D.new()
	pen.name = "Pen"
	pen.y_sort_enabled = true
	add_child(pen)
	# Back + side rails: sorted at the back line, so everything inside is drawn over them.
	var back := Sprite2D.new()
	back.name = "FenceBack"
	back.texture = RanchCatalog.texture("fence_back_%d" % level)
	back.scale = Vector2(0.5, 0.5)
	back.centered = false
	back.position = c + Vector2(0, -half.y)
	back.offset = -BACK_ANCHOR + Vector2(0, half.y * 2.0)
	pen.add_child(back)
	var front := Sprite2D.new()
	front.name = "FenceFront"
	front.texture = RanchCatalog.texture("fence_front_%d" % level)
	front.scale = Vector2(0.5, 0.5)
	front.centered = false
	front.position = c + Vector2(0, half.y)
	front.offset = -FRONT_ANCHOR
	pen.add_child(front)
	# Solid rails (the gate gap stays open).
	var body := StaticBody2D.new()
	body.name = "Footprint"
	body.collision_layer = 8
	body.collision_mask = 0
	pen.add_child(body)
	var gate := GameConfig.RANCH_GATE_HALF
	var side_w := half.x - gate
	for r: Rect2 in [
		Rect2(c.x - half.x, c.y - half.y - RAIL, half.x * 2.0, RAIL),
		Rect2(c.x - half.x - RAIL / 2.0, c.y - half.y, RAIL, half.y * 2.0),
		Rect2(c.x + half.x - RAIL / 2.0, c.y - half.y, RAIL, half.y * 2.0),
		Rect2(c.x - half.x, c.y + half.y - RAIL, side_w, RAIL),
		Rect2(c.x + gate, c.y + half.y - RAIL, side_w, RAIL),
	]:
		var shape := CollisionShape2D.new()
		var rect := RectangleShape2D.new()
		rect.size = r.size
		shape.shape = rect
		shape.position = r.get_center()
		body.add_child(shape)
	if GameState.has_ranch_shelter():
		var shed := Sprite2D.new()
		shed.name = "Shed"
		shed.texture = RanchCatalog.texture("shed")
		shed.scale = Vector2(0.5, 0.5)
		shed.position = c + Vector2(-98, -half.y + 20.0)
		pen.add_child(shed)
	trough = RanchStation.new()
	trough.name = "Trough"
	trough.position = c + Vector2(100, -half.y + 24.0)
	trough.setup(RanchCatalog.texture("trough"), Vector2(70, 50), Vector2(58, 10))
	trough.repeat = true
	trough.prompt_fn = _trough_prompt
	trough.use_fn = _use_trough
	pen.add_child(trough)
	if GameState.has_ranch_watch():
		var kennel := Sprite2D.new()
		kennel.name = "Kennel"
		kennel.texture = RanchCatalog.texture("kennel")
		kennel.scale = Vector2(0.5, 0.5)
		kennel.position = c + Vector2(-half.x - 34.0, half.y + 6.0)
		pen.add_child(kennel)
		watch = RanchWatch.new()
		watch.name = "WatchBeetle"
		watch.position = c + Vector2(-70, half.y + 22.0)
		(watch as RanchWatch).patrol = Rect2(c.x - half.x + 10.0, c.y + half.y + 16.0, half.x * 2.0 - 20.0, 16.0)
		pen.add_child(watch)
	Events.nav_changed.emit()
	_hide_props_in_the_pen()


## The decor props (Overworld/YSort/Props) are built a frame after the world is ready.
func _hide_props_in_the_pen() -> void:
	await get_tree().process_frame
	await get_tree().process_frame
	var props := get_parent().get_node_or_null("Props") if get_parent() else null
	if props == null or not GameState.has_ranch_pen():
		return
	var rect := get_pen_rect().grow(14.0)
	for prop in props.get_children():
		if prop is Node2D and rect.has_point((prop as Node2D).global_position) \
				and prop.find_children("*", "StaticBody2D", true, false).is_empty():
			(prop as Node2D).visible = false


func _sync_animals() -> void:
	var seen: Dictionary = {}
	var hives := 0
	var roam := get_roam_rect()
	for data: Dictionary in GameState.get_ranch_animals():
		var id := int(data.get("id", 0))
		seen[id] = true
		var is_bee := String(data.get("kind", "")) == "bee"
		var node := animals.get(id) as RanchAnimal
		if node == null and pen != null:
			node = RanchAnimal.new()
			var at := Vector2(roam.position.x + 30.0 + fposmod(id * 53.0, roam.size.x - 60.0), roam.position.y + 12.0 + fposmod(id * 29.0, roam.size.y - 16.0))
			if is_bee:
				at = get_center() + Vector2(-34.0 + hives * 38.0, -GameConfig.RANCH_PEN_HALF.y + 18.0)
			node.setup(data, roam, at)
			add_child(node)
			animals[id] = node
		elif node != null:
			node.refresh(data)
		if is_bee:
			hives += 1
	for id: int in animals.keys():
		if not seen.has(id) or not is_instance_valid(animals[id]):
			if is_instance_valid(animals[id]):
				(animals[id] as Node).queue_free()
			animals.erase(id)


func _trough_prompt() -> String:
	var feed := GameState.get_ranch_feed()
	if GameState.get_ranch_feed_problem() != "":
		return tr("Trough %d/%d") % [feed, GameConfig.RANCH_TROUGH_SIZE]
	return tr("[E] Fill the trough (%d/%d)") % [feed, GameConfig.RANCH_TROUGH_SIZE]


func _use_trough(_player: Node) -> void:
	var source := GameState.add_ranch_feed()
	if source == &"":
		var problem := GameState.get_ranch_feed_problem()
		if problem != "":
			Events.show_message.emit(problem)
		return
	Events.sfx_cue.emit(&"ranch_feed", trough.global_position)
	Fx.burst(pen, trough.global_position + Vector2(0, -14), &"leaves", Color.WHITE, 0.4)
	var what := tr("%d flowers") % GameConfig.RANCH_FEED_FLOWERS if source == &"flowers" else "1 " + RanchCatalog.item_name(source)
	Fx.float_text(pen, trough.global_position + Vector2(0, -26), "-" + what, Color(0.8, 1.0, 0.6))
	Fx.pop(trough.sprite, 0.1)


# --- Day and night ----------------------------------------------------------------------

func _on_game_loaded() -> void:
	# Nobody is carrying anything after a load: the rustler is not saved.
	for data: Dictionary in GameState.get_ranch_animals():
		data.erase("taken")
	_end_rustler()
	_built_key = ""
	for id: int in animals.keys():
		if is_instance_valid(animals[id]):
			(animals[id] as Node).queue_free()
	animals.clear()
	sync()


## Blooming flowers on your fields right now (bees make more honey).
func count_blooms() -> int:
	var n := 0
	for plot in get_tree().get_nodes_in_group("red_plot"):
		for spot in plot.get("spots"):
			if is_instance_valid(spot) and spot.stage == CropSpot.Stage.BLOOMING:
				n += 1
	return n


func _on_day_started(_day: int) -> void:
	if TimeManager.resuming:
		return
	if rustler != null and rustler.is_active() and rustler.is_carrying():
		_give_back(rustler)  # dawn came first: he drops it and runs
	_end_rustler()
	if not GameState.has_ranch_pen() or GameState.get_ranch_animals().is_empty():
		return
	var report := GameState.ranch_dawn(count_blooms())
	var parts := PackedStringArray()
	if int(report.products) > 0:
		parts.append(tr("The ranch has %d new products for you.") % int(report.products))
	if String(report.baby) != "":
		parts.append(tr("A baby %s was born!") % RanchCatalog.kind_name(StringName(report.baby)))
		Events.sfx_cue.emit(&"ranch_baby", get_center())
	if int(report.hungry) > 0:
		parts.append(tr("%d of your animals went hungry: fill the trough!") % int(report.hungry))
	if bool(report.weather):
		parts.append(tr("The weather upsets them: a bigger pen has a shed."))
	if not parts.is_empty():
		Events.show_message.emit(" ".join(parts))


func _on_night_started(day: int) -> void:
	_rustler_in = -1.0
	_watch_note = false
	if TimeManager.resuming or not rustlers_on():
		return
	if GameState.is_ranch_rustler_night(day):
		_rustler_in = GameConfig.RANCH_RUSTLER_DELAY_SEC * timing_scale
	elif day >= GameConfig.RANCH_RUSTLER_FROM_NIGHT and GameState.has_ranch_watch() and not GameState.get_ranch_animals().is_empty():
		_rustler_in = GameConfig.RANCH_RUSTLER_DELAY_SEC * timing_scale
		_watch_note = true


func _physics_process(delta: float) -> void:
	if _rustler_in < 0.0 or not TimeManager.is_night():
		return
	_rustler_in -= delta
	if _rustler_in > 0.0:
		return
	_rustler_in = -1.0
	if _watch_note:
		Events.sfx_cue.emit(&"ranch_watch", get_gate_position())
		Events.show_message.emit("Your watch beetle chased a rustler away from the pen.")
		if watch:
			Fx.pop(watch.get_node("Sprite") as Node2D, 0.25)
	elif GameState.is_ranch_rustler_night(GameState.day_number):
		spawn_rustler()


## Sends tonight's rustler (from the west edge of the meadow, or `at`).
func spawn_rustler(at: Vector2 = Vector2.INF) -> Helper:
	_end_rustler()
	var home := GameConfig.RANCH_RUSTLER_SPAWN
	if at == Vector2.INF:
		at = home
	var thief := HELPER_SCENE.instantiate() as Helper
	thief.summoned = true
	thief.setup(GameConfig.Team.BLUE, GameConfig.HelperJob.MINION, at, 11)
	get_parent().add_child(thief)
	thief.add_to_group("ranch_rustler")
	thief.health.setup(GameState.get_field_thief_max_hp())
	rustler = RustlerJob.new(thief, self, get_gate_position(), home)
	thief.night_job = rustler
	Fx.burst(get_parent(), at + Vector2(0, -20), &"poof", Color(0.7, 0.8, 1.0), 0.5)
	Events.ranch_rustler_warned.emit(GameState.day_number)
	Events.sfx_cue.emit(&"ranch_alarm", at)
	Events.callout.emit("RUSTLER!", &"troll")
	Events.show_message.emit("A rustler is after your animals! Knock him out before he gets away. (A watch beetle or a strong fence keeps them out.)")
	return thief


## RustlerJob: he is through the gate. Everybody is scared; returns the animal he takes
## ({} if you only keep bees: then he empties the hives).
func rustler_broke_in(_job: RustlerJob) -> Dictionary:
	GameState.scare_ranch()
	var victim := {}
	for data: Dictionary in GameState.get_ranch_animals():
		if String(data.get("kind", "")) != "bee":
			victim = data
	if victim.is_empty():
		for data: Dictionary in GameState.get_ranch_animals():
			data["ready"] = 0
		Events.show_message.emit("The rustler emptied your hives!")
	else:
		victim["taken"] = true
		Events.show_message.emit(tr("The rustler grabbed %s! Stop him!") % String(victim.get("name", "")))
	Events.sfx_cue.emit(&"ranch_alarm", get_gate_position())
	Events.ranch_changed.emit()
	return victim


## RustlerJob: he got away with it.
func rustler_got_home(job: RustlerJob) -> void:
	if not job.is_carrying():
		return
	var kind := StringName(job.victim.get("kind", ""))
	Events.show_message.emit(tr("%s was carried off by the rustler...") % String(job.victim.get("name", "")))
	Events.sfx_cue.emit(&"ranch_lost", job.home)
	GameState.remove_ranch_animal(int(job.victim.get("id", 0)))
	job.victim = {}
	Events.ranch_animal_rustled.emit(kind, false)


func _give_back(job: RustlerJob) -> void:
	var victim := job.victim
	job.victim = {}
	if victim.is_empty():
		return
	victim.erase("taken")
	var node := get_animal(int(victim.get("id", 0)))
	if node:
		node.global_position = get_roam_rect().get_center()
	Events.show_message.emit(tr("You saved %s!") % String(victim.get("name", "")))
	Events.sfx_cue.emit(&"ranch_saved", get_gate_position())
	Events.ranch_animal_rustled.emit(StringName(victim.get("kind", "")), true)
	Events.ranch_changed.emit()


func _on_enemy_knocked_out(enemy: Node, _world_position: Vector2, _kind: StringName) -> void:
	if rustler == null or enemy != rustler.helper or not rustler.is_active():
		return
	rustler.stop()
	_give_back(rustler)


func _end_rustler() -> void:
	if rustler != null:
		rustler.stop()
	rustler = null
	_rustler_in = -1.0
