extends Node2D
## Mayhem director (v0.6, stream B3): the spectacle hub. Lives at Main/Mayhem.
##
## Reacts to the Events bus, so gameplay code only reports what happened:
##   enemy_knocked_out  -> a KO ragdoll flies off spinning (KoRagdoll), screen
##                         flash + slow-mo for the neighbor / boss, and at night
##                         a chance of a power-up drop
##   coin_burst         -> coins pop out in the world and fly into the HUD coin
##                         counter (%CoinsChip), bumping it as they land
##   boss_*             -> MEGA BLUE's health bar (top-centre)
##   buff_changed       -> power-up looks on the player (rage aura, speedy trail)
## Power-ups: drop(), apply_powerup(). Spore Bomb: spore_blast().
## World things go into Overworld/YSort; UI (coins, boss bar, screen flash) into
## its own CanvasLayer (UI_LAYER), hidden while the tree is paused (menus, perk cards).
## Also the "screen_flash" group node for Fx.flash().
##
## Tests: drop_chance_override (>= 0 replaces every drop chance) and
## drop_kind_override (which power-up drops). Random drops are OFF while
## Arcade.paused (tests) unless drop_chance_override is set.

const UI_LAYER := 7
const RAGDOLL := preload("res://scenes/mayhem/fx/ko_ragdoll.gd")
const COIN_FLYER := preload("res://scenes/mayhem/fx/coin_flyer.gd")
const POWERUP_SCENE := preload("res://scenes/mayhem/powerups/powerup.tscn")
const CATALOG := preload("res://scenes/mayhem/powerups/powerup_catalog.gd")
const BUFF_FX := preload("res://scenes/mayhem/fx/player_buff_fx.gd")
const SPORE_BLAST := preload("res://scenes/mayhem/fx/spore_blast.gd")
const BOSS_BAR := preload("res://scenes/mayhem/ui/boss_bar.gd")
const FALLBACK_COIN_TARGET := Vector2(70, 40)
## Buff ids (Arcade.add_buff) of the timed power-ups.
const RAGE_BUFF := &"rage_shroom"
const SPEEDY_BUFF := &"speedy_spores"
## Never more coins than this in the air at once.
const MAX_FLYERS := 90

## Tests: >= 0 replaces the drop chance of every KO (1 = always drops).
var drop_chance_override: float = -1.0
## Tests: which power-up drops (empty = random by weight).
var drop_kind_override: StringName = &""
## Coins that reached the counter (tests) and where the last one landed (UI coords).
var coins_landed: int = 0
var last_coin_target: Vector2 = Vector2.ZERO

var ui: CanvasLayer
var boss_bar: BOSS_BAR
var _coin_root: Node2D
var _flash_rect: ColorRect
var _flash_tween: Tween
var _chip_tween: Tween
var _pause_watch: _PauseWatch


func _ready() -> void:
	add_to_group("mayhem")
	add_to_group("screen_flash")
	_build_ui()
	Events.enemy_knocked_out.connect(_on_enemy_knocked_out)
	Events.coin_burst.connect(_on_coin_burst)
	Events.boss_spawned.connect(_on_boss_spawned)
	Events.boss_health_changed.connect(_on_boss_health_changed)
	Events.boss_defeated.connect(_on_boss_defeated)
	Events.buff_changed.connect(_on_buff_changed)
	Events.day_started.connect(func(_d: int) -> void: boss_bar.hide_bar())
	Events.game_over.connect(func(_r: String) -> void: boss_bar.hide_bar())


func _build_ui() -> void:
	ui = CanvasLayer.new()
	ui.name = "MayhemUI"
	ui.layer = UI_LAYER
	add_child(ui)
	var root := Control.new()
	root.name = "Root"
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ui.add_child(root)
	_flash_rect = ColorRect.new()
	_flash_rect.name = "Flash"
	_flash_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	_flash_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_flash_rect.color = Color(1, 1, 1, 0)
	root.add_child(_flash_rect)
	boss_bar = BOSS_BAR.new()
	boss_bar.name = "BossBar"
	root.add_child(boss_bar)
	_coin_root = Node2D.new()
	_coin_root.name = "Coins"
	root.add_child(_coin_root)
	# Hide the overlay while the game is paused (pause menu, perk cards, shop).
	_pause_watch = _PauseWatch.new()
	_pause_watch.name = "PauseWatch"
	_pause_watch.process_mode = Node.PROCESS_MODE_ALWAYS
	_pause_watch.layer = ui
	add_child(_pause_watch)


## Where world things go (Overworld/YSort, so they y-sort with characters).
func get_world_parent() -> Node:
	var ysort := get_node_or_null("../Overworld/YSort")
	return ysort if ysort else get_parent()


# --- Screen flash (Fx.flash) ---------------------------------------------------

func flash(color: Color = Color.WHITE, strength: float = 0.5, seconds: float = 0.3) -> void:
	if _flash_tween:
		_flash_tween.kill()
	_flash_rect.color = Color(color.r, color.g, color.b, clampf(strength, 0.0, 1.0))
	_flash_tween = create_tween()
	_flash_tween.set_ignore_time_scale(true)
	_flash_tween.tween_property(_flash_rect, "color:a", 0.0, seconds).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_QUAD)


# --- KO launches -----------------------------------------------------------------

func _on_enemy_knocked_out(enemy: Node, world_position: Vector2, kind: StringName) -> void:
	var body := enemy as Node2D
	if body == null or not is_instance_valid(body):
		return
	var parent := get_world_parent()
	var sprite: Node2D = body.get("sprite") as Node2D
	var dir: Vector2 = body.get("ko_direction") if body.get("ko_direction") != null else Vector2.RIGHT
	var power: float = float(body.get("ko_power")) if body.get("ko_power") != null else GameConfig.KNOCKBACK
	var ragdoll := RAGDOLL.new()
	ragdoll.name = "KoRagdoll"
	var team_tint := Color(0.6, 0.75, 1.0)
	ragdoll.tint = team_tint
	var up := 1.0
	match kind:
		&"boss":
			ragdoll.weight = 2.2
			ragdoll.max_bounces = 3
			power += 900.0
			up = 1.55
		&"minion":
			ragdoll.weight = 0.8
			up = 0.95
	parent.add_child(ragdoll)
	ragdoll.global_position = world_position
	ragdoll.launch(sprite, body, dir, power, up)
	var crit := power >= GameConfig.CRIT_KNOCKBACK * 0.9
	match kind:
		&"boss":
			Fx.flash(Color.WHITE, 0.9, 0.7)
			Fx.slow_mo(GameConfig.BOSS_KO_SLOWMO_SCALE, GameConfig.BOSS_KO_SLOWMO_SEC)
			Fx.shake(1.0)
			Fx.burst(parent, world_position + Vector2(0, -80), &"confetti", Color.WHITE, 1.5)
			Fx.burst(parent, world_position + Vector2(0, -80), &"golden", Color.WHITE, 2.0)
			Fx.ground_ring(parent, world_position, 300.0, Color(1.0, 0.85, 0.4), 0.6, 18.0)
			Events.callout.emit("MEGA BONK!", &"epic")
		&"neighbor":
			Fx.flash(Color.WHITE, GameConfig.KO_FLASH * (1.4 if crit else 1.0), 0.25)
			Fx.slow_mo(GameConfig.KO_SLOWMO_SCALE, GameConfig.KO_SLOWMO_SEC * (1.3 if crit else 1.0))
		_:
			if crit:
				Fx.slow_mo(0.5, 0.12)
	if TimeManager.is_night():
		var drops := _roll_drops(kind)
		var dropped: Array = []
		for i in drops:
			var kick := Vector2(randf_range(-60.0, 60.0), 30.0)
			if drops > 1:
				kick = Vector2((i - (drops - 1) * 0.5) * 130.0, 40.0)
			var id := pick_powerup(dropped)
			dropped.append(id)
			drop(id, world_position, kick)


## How many power-ups a KO drops. The boss always drops POWERUP_BOSS_DROPS.
## Off while Arcade.paused (tests) unless drop_chance_override is set.
func _roll_drops(kind: StringName) -> int:
	if drop_chance_override < 0.0 and Arcade.paused:
		return 0
	if kind == &"boss":
		return GameConfig.POWERUP_BOSS_DROPS if drop_chance_override != 0.0 else 0
	var chance := GameConfig.POWERUP_DROP_CHANCE_NEIGHBOR if kind == &"neighbor" else GameConfig.POWERUP_DROP_CHANCE_MINION
	if drop_chance_override >= 0.0:
		chance = drop_chance_override
	return 1 if randf() < chance else 0


# --- Power-ups ------------------------------------------------------------------------

## Which power-up drops: weighted; Heal Caps get likelier the more you're hurt.
## exclude: ids to skip (the boss drops three different ones).
func pick_powerup(exclude: Array = []) -> StringName:
	if drop_kind_override != &"":
		return drop_kind_override
	var player = get_tree().get_first_node_in_group("player")
	var hurt := 0.0
	if player:
		hurt = 1.0 - player.health.get_ratio()
	var total := 0.0
	var weights := {}
	for id in CATALOG.ids():
		if id in exclude and exclude.size() < CATALOG.ids().size():
			continue
		var w: float = CATALOG.get_def(id).weight
		if id == &"heal":
			w *= 0.3 + hurt * 2.5
		weights[id] = w
		total += w
	var roll := randf() * total
	for id in weights:
		roll -= weights[id]
		if roll <= 0.0:
			return id
	return &"rage"


## Drops power-up `id` at `world_position` (it pops out with `kick`). Returns it.
func drop(id: StringName, world_position: Vector2, kick: Vector2 = Vector2.ZERO) -> Node2D:
	var pickup = POWERUP_SCENE.instantiate()
	pickup.setup(id, kick)
	pickup.collected.connect(_on_powerup_collected)
	get_world_parent().add_child(pickup)
	pickup.global_position = world_position
	return pickup


func _on_powerup_collected(pickup: Node2D) -> void:
	var player = get_tree().get_first_node_in_group("player")
	if player:
		apply_powerup(pickup.get("id"), player)


## What each power-up does. Also callable directly (tests, perks...).
func apply_powerup(id: StringName, player: Node2D) -> void:
	var def := CATALOG.get_def(id)
	if def.is_empty() or player == null:
		return
	var pos := player.global_position
	match id:
		&"rage":
			Arcade.add_buff(RAGE_BUFF, {&"damage": [0.0, GameConfig.RAGE_DAMAGE_MULT],
				&"attack_cooldown": [0.0, GameConfig.RAGE_COOLDOWN_MULT]}, GameConfig.RAGE_SEC)
			Fx.burst(player.get_parent(), pos + Vector2(0, -30), &"embers", Color.WHITE, 2.0)
		&"speedy":
			Arcade.add_buff(SPEEDY_BUFF, {&"move_speed": [0.0, GameConfig.SPEEDY_MOVE_MULT],
				&"dodge_cooldown": [0.0, GameConfig.SPEEDY_DODGE_MULT]}, GameConfig.SPEEDY_SEC)
			Fx.burst(player.get_parent(), pos, &"dust", Color(0.6, 1.0, 0.9), 1.5)
		&"heal":
			var health = player.get("health")
			if health:
				var amount := roundi(health.max_health * GameConfig.HEAL_CAP_FRACTION)
				health.heal(amount)
				Fx.float_text(player.get_parent(), pos + Vector2(0, -16), tr("+%d HP") % amount, Color(0.55, 1.0, 0.55))
			Fx.burst(player.get_parent(), pos + Vector2(0, -30), &"sparkle", Color(1.0, 0.6, 0.75), 1.6)
		&"spore_bomb":
			spore_blast(pos, player)
	Fx.float_text(player.get_parent(), pos + Vector2(0, -34), tr(String(def.name)).to_upper(), Color(def.color).lerp(Color.WHITE, 0.35))
	Events.powerup_collected.emit(id)
	Events.callout.emit(String(def.callout), def.style)


## Spore Bomb: mushroom cloud + Combat.blast() around `center` (night only, like
## every hit). Returns how many enemies it hit.
func spore_blast(center: Vector2, attacker: Node) -> int:
	var cloud := SPORE_BLAST.new()
	cloud.radius = GameConfig.SPORE_BOMB_RADIUS
	get_world_parent().add_child(cloud)
	cloud.global_position = center
	Fx.flash(Color(0.75, 1.0, 0.55), 0.45, 0.4)
	Fx.shake(0.85)
	Events.mayhem_cue.emit(&"spore_bomb", center)
	var damage := GameConfig.SPORE_BOMB_DAMAGE + GameConfig.SPORE_BOMB_DAMAGE_PER_NIGHT * (GameState.day_number - 1)
	return Combat.blast(center, GameConfig.SPORE_BOMB_RADIUS, damage, GameConfig.SPORE_BOMB_KNOCKBACK, attacker)


func _on_buff_changed(buff_id: StringName, seconds_left: float) -> void:
	if seconds_left <= 0.0 or not (buff_id in [RAGE_BUFF, SPEEDY_BUFF]):
		return
	var player := get_tree().get_first_node_in_group("player") as Node2D
	if player == null:
		return
	var node_name := "MayhemBuff_" + String(buff_id)
	var existing := player.get_node_or_null(node_name)
	if existing and not existing.get("_fading"):
		return
	if existing:
		existing.name = node_name + "_old"
	var fx := BUFF_FX.new()
	fx.name = node_name
	fx.buff_id = buff_id
	player.add_child(fx)


# --- Coin flights ------------------------------------------------------------------------

func _on_coin_burst(world_position: Vector2, amount: int) -> void:
	if amount <= 0:
		return
	var count := mini(amount, clampi(roundi(2.0 + sqrt(float(amount)) * 2.2), 1, GameConfig.COIN_FLIGHT_MAX))
	count = mini(count, MAX_FLYERS - _coin_root.get_child_count())
	var target := get_coin_target()
	for i in count:
		var flyer := COIN_FLYER.new()
		var angle := randf_range(-PI * 0.85, -PI * 0.15)
		var vel := Vector2.RIGHT.rotated(angle) * randf_range(130.0, 280.0)
		flyer.setup(world_position + Vector2(randf_range(-6.0, 6.0), 0.0), vel, i * 0.03,
			randf_range(0.3, 0.42), randf_range(0.5, 0.68), target)
		flyer.landed.connect(_on_coin_landed)
		_coin_root.add_child(flyer)


## The HUD coin icon (UI coordinates): %CoinsChip under the HUD if it's there.
func get_coin_target() -> Vector2:
	var chip := _get_coin_chip()
	if chip == null:
		return FALLBACK_COIN_TARGET
	for child in chip.find_children("*", "TextureRect", true, false):
		var icon := child as TextureRect
		if icon.is_visible_in_tree() and icon.size.x > 0.0:
			return icon.get_global_rect().get_center()
	var rect := chip.get_global_rect()
	return Vector2(rect.position.x + minf(rect.size.y, rect.size.x) * 0.5, rect.get_center().y)


func _get_coin_chip() -> Control:
	var hud := get_node_or_null("../HUD")
	if hud == null:
		return null
	var chip := hud.get_node_or_null("%CoinsChip") as Control
	return chip if chip and chip.is_visible_in_tree() else null


func _on_coin_landed(flyer: Node2D) -> void:
	coins_landed += 1
	last_coin_target = flyer.position
	Events.mayhem_cue.emit(&"coin_land", Vector2.ZERO)
	var chip := _get_coin_chip()
	if chip:
		if _chip_tween:
			_chip_tween.kill()
		chip.pivot_offset = chip.size / 2.0
		chip.scale = Vector2.ONE * 1.1
		_chip_tween = chip.create_tween()
		_chip_tween.tween_property(chip, "scale", Vector2.ONE, 0.12).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	# A little sparkle where it went in.
	var star := Sprite2D.new()
	star.texture = preload("res://assets/sprites/fx/twinkle.png")
	var mat := CanvasItemMaterial.new()
	mat.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	star.material = mat
	star.modulate = Color(1.0, 0.9, 0.5)
	star.position = flyer.position
	star.rotation = randf() * TAU
	_coin_root.add_child(star)
	var tween := star.create_tween().set_parallel(true)
	tween.tween_property(star, "scale", Vector2(2.2, 2.2), 0.22).from(Vector2(0.6, 0.6))
	tween.tween_property(star, "modulate:a", 0.0, 0.22)
	tween.tween_property(star, "rotation", star.rotation + 1.2, 0.22)
	tween.chain().tween_callback(star.queue_free)


## Coins still in the air (tests).
func get_coin_flyer_count() -> int:
	var n := 0
	for child in _coin_root.get_children():
		if child.has_signal("landed"):
			n += 1
	return n


# --- Boss bar -------------------------------------------------------------------------------

func _on_boss_spawned(boss: Node) -> void:
	var health = boss.get("health")
	var delay := BossBrain.intro_ui_delay()
	if health:
		boss_bar.show_boss(health.current_health, health.max_health, delay)
	else:
		boss_bar.show_boss(1, 1, delay)


func _on_boss_health_changed(current: int, maximum: int) -> void:
	if boss_bar.visible:
		boss_bar.set_health(current, maximum)


func _on_boss_defeated() -> void:
	boss_bar.show_defeated()


## Hides the overlay while the tree is paused (runs even when paused).
class _PauseWatch extends Node:
	var layer: CanvasLayer

	func _process(_delta: float) -> void:
		if is_instance_valid(layer):
			layer.visible = not get_tree().paused
