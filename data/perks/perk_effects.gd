class_name PerkEffects
extends Node
## What the "special" perks DO (v0.6, stream B1). A child of the Arcade
## autoload; listens to the Events bus, so gameplay scripts need no edits.
## Every effect scales with Arcade.perk_count(id); numbers live in
## GameConfig ("[B1 ARCADE] SPECIAL PERKS"). Nothing happens while
## Arcade.paused (tests switch it off to test these).
##
##   kaboom_spores    a KO blasts nearby enemies (damage + fling), chains
##   spore_lord       some of your hits set off a small blast
##   zap_cap          a hit sparks to the nearest other enemy
##   vampire_cap      heal part of the damage you deal
##   cha_ching        crits drop coins
##   spiky_cap        enemies that hurt you take damage back
##   rolling_thunder  dodge-rolling through enemies hits them
##   rage_quit        getting knocked out nukes everything around you
##   snack_break      KOs heal you
##   adrenaline       a dodged attack gives a short damage + speed buff
##   berserker        low HP = more damage, faster attacks (Arcade state mods)
##   green_thumb      extra flowers per harvest
##   sprinkler_hat    waters thirsty plants around you
##   haggler          bonus coins when selling
##   lumberjack       extra wood
##   piggy_bank       interest on your coins at dawn
##   fish_fry         (v0.10) a fish you catch heals you
##   golden_hook      (v0.10) BIG catches pay more
##   pack_rat         (v0.10) forage spots also give wood
## (plot_armor, hype_man, clout, lucky_clover are rules inside the Arcade.)
##
## Perk damage goes through Combat.try_hit() (the one place hit rules live:
## night only, enemies only), so it scores, builds combos and shows numbers.
## While a perk is dealing damage (_dealing) its hits don't trigger more
## sparks or blasts (no infinite loops); KO blasts can still chain.

const BLAST_COLOR := Color(0.75, 1.0, 0.35)
const ZAP_COLOR := Color(0.55, 0.9, 1.0)
const HEAL_COLOR := Color(0.45, 1.0, 0.5)

## Tests pin the Spore Lord roll (-1 = random).
var spore_lord_chance_override: float = -1.0

var _dealing: bool = false
var _granting: bool = false
var _aura_timer: float = 0.0
var _roll_hit: Array = []


func _ready() -> void:
	Events.player_hit_landed.connect(_on_player_hit_landed)
	Events.enemy_knocked_out.connect(_on_enemy_knocked_out)
	Events.player_hurt.connect(_on_player_hurt)
	Events.player_knocked_out.connect(_on_player_knocked_out)
	Events.player_dodged.connect(_on_player_dodged)
	Events.player_health_changed.connect(_on_player_health_changed)
	Events.progress_made.connect(_on_progress_made)
	Events.day_started.connect(_on_day_started)
	Events.perk_chosen.connect(func(_id: StringName) -> void: _refresh_berserk())
	Events.fish_caught.connect(_on_fish_caught)
	Events.forage_picked.connect(_on_forage_picked)


func _active() -> bool:
	return not Arcade.paused


func _player() -> Node2D:
	return get_tree().get_first_node_in_group("player") as Node2D


func _player_ok(player: Node2D) -> bool:
	return player != null and not (player.has_method("is_knocked_out") and player.is_knocked_out())


## Weapon damage right now (perks + upgrades), the base for perk damage.
func _weapon_damage() -> int:
	return GameState.get_player_damage()


static func is_alive_enemy(node: Node) -> bool:
	if not is_instance_valid(node) or not node.is_in_group("enemy") or not (node is Node2D):
		return false
	if not (node as Node2D).visible:
		return false
	if node.has_method("is_knocked_out") and node.is_knocked_out():
		return false
	var health: Variant = node.get("health")
	if health is Object and health.has_method("is_dead") and health.is_dead():
		return false
	return true


func _world_parent() -> Node:
	var player := _player()
	return player.get_parent() if player else get_tree().current_scene


# --- Fighting ------------------------------------------------------------------

func _on_player_hit_landed(target: Node, damage: int, crit: bool) -> void:
	if not _active() or not is_instance_valid(target):
		return
	var player := _player()
	var on_enemy := target.is_in_group("enemy")
	var target_pos := (target as Node2D).global_position if target is Node2D else Vector2.ZERO
	# Vampire Cap: heal from damage dealt to enemies.
	var vamp := Arcade.perk_count(&"vampire_cap")
	if vamp > 0 and on_enemy and _player_ok(player):
		var heal := maxi(1, roundi(damage * GameConfig.LIFESTEAL_FRACTION * vamp))
		_heal_player(player, heal)
	if _dealing:
		return
	# Cha-Ching Crits: crits drop coins.
	var coins := GameConfig.CRIT_COINS * Arcade.perk_count(&"cha_ching")
	if crit and coins > 0:
		GameState.add_coins(coins)
		Events.coin_burst.emit(target_pos + Vector2(0, -30), coins)
		Fx.burst(_world_parent(), target_pos + Vector2(0, -30), &"coins", Color.WHITE, 0.6)
	if not on_enemy:
		return
	# Zap Cap: the hit jumps to the nearest other enemy.
	var zap := Arcade.perk_count(&"zap_cap")
	if zap > 0:
		var other := _nearest_enemy(target_pos, GameConfig.CHAIN_RANGE, target)
		if other:
			var zap_damage := maxi(1, roundi(damage * GameConfig.CHAIN_DAMAGE_FRACTION * zap))
			_zap_fx(target_pos + Vector2(0, -26), other.global_position + Vector2(0, -26))
			_deal(other, zap_damage, target_pos)
	# Spore Lord: some hits set off a small blast.
	if Arcade.has_perk(&"spore_lord"):
		var chance := spore_lord_chance_override if spore_lord_chance_override >= 0.0 else GameConfig.SPORE_LORD_CHANCE
		if randf() < chance:
			spore_blast.call_deferred(target_pos, GameConfig.SPORE_BLAST_RADIUS * 0.6,
				maxi(1, roundi(_weapon_damage() * GameConfig.SPORE_BLAST_DAMAGE_FRACTION * 0.5)), GameConfig.SPORE_BLAST_KNOCKBACK * 0.5, null)


func _on_enemy_knocked_out(enemy: Node, world_position: Vector2, _kind: StringName) -> void:
	if not _active():
		return
	var player := _player()
	# Snack Break: KOs heal you.
	var snack := Arcade.perk_count(&"snack_break")
	if snack > 0 and _player_ok(player):
		_heal_player(player, GameConfig.SNACK_HEAL * snack)
	# Kaboom Spores: the KO explodes (after this frame, so chains stay tidy).
	var boom := Arcade.perk_count(&"kaboom_spores")
	if boom > 0 and TimeManager.is_night():
		var radius := GameConfig.SPORE_BLAST_RADIUS + GameConfig.SPORE_BLAST_RADIUS_PER_STACK * (boom - 1)
		var damage := maxi(1, roundi(_weapon_damage() * GameConfig.SPORE_BLAST_DAMAGE_FRACTION * boom))
		spore_blast.call_deferred(world_position, radius, damage, GameConfig.SPORE_BLAST_KNOCKBACK, enemy)


func _on_player_hurt(_amount: int) -> void:
	if not _active() or not TimeManager.is_night():
		return
	# Spiky Cap: the closest enemy gets some of it back.
	var spikes := Arcade.perk_count(&"spiky_cap")
	var player := _player()
	if spikes <= 0 or player == null:
		return
	var attacker := _nearest_enemy(player.global_position, GameConfig.THORNS_RANGE, null)
	if attacker:
		var damage := maxi(1, roundi(_weapon_damage() * GameConfig.THORNS_DAMAGE_FRACTION * spikes))
		Fx.burst(_world_parent(), player.global_position + Vector2(0, -30), &"hit", Color(1, 0.6, 0.4), 0.7)
		_deal(attacker, damage, player.global_position)


func _on_player_knocked_out() -> void:
	if not _active() or not Arcade.has_perk(&"rage_quit"):
		return
	var player := _player()
	if player == null or not TimeManager.is_night():
		return
	Arcade.reset_callout_limit()
	Arcade.shout("RAGE QUIT!!", &"troll")
	spore_blast(player.global_position, GameConfig.RAGE_QUIT_RADIUS, _weapon_damage() * 3,
		GameConfig.SPORE_BLAST_KNOCKBACK * 1.6, null, true)


func _on_player_dodged() -> void:
	if not _active():
		return
	var stacks := Arcade.perk_count(&"adrenaline")
	if stacks > 0:
		var boost := 1.0 + 0.4 * stacks
		Arcade.add_buff(&"adrenaline", {&"damage": [0.0, boost], &"move_speed": [0.0, boost]}, GameConfig.ADRENALINE_SEC)


func _on_player_health_changed(_current: int, _maximum: int) -> void:
	_refresh_berserk()


## Berserker: below BERSERK_HP_FRACTION of your HP you hit harder and faster.
func _refresh_berserk() -> void:
	var player := _player()
	var on := false
	if Arcade.has_perk(&"berserker") and player and player.get("health"):
		var health: Object = player.get("health")
		on = health.current_health > 0 and health.current_health <= health.max_health * GameConfig.BERSERK_HP_FRACTION
	if on != Arcade.has_state(&"berserk"):
		Arcade.set_state_mods(&"berserk", {&"damage": [0.0, 1.4], &"attack_cooldown": [0.0, 0.75]} if on else {})
		if on and _active():
			Arcade.shout("BERSERK!", &"crit")


## Rolling Thunder: rolling through an enemy hits it (once per roll).
func _physics_process(_delta: float) -> void:
	var stacks := Arcade.perk_count(&"rolling_thunder")
	if stacks <= 0 or not _active():
		return
	var player := _player()
	if player == null or not player.has_method("is_rolling") or not player.is_rolling():
		_roll_hit.clear()
		return
	if not TimeManager.is_night():
		return
	for enemy in get_tree().get_nodes_in_group("enemy"):
		if enemy in _roll_hit or not is_alive_enemy(enemy):
			continue
		if (enemy as Node2D).global_position.distance_to(player.global_position) <= GameConfig.ROLL_HIT_RANGE:
			_roll_hit.append(enemy)
			_deal(enemy, maxi(1, roundi(_weapon_damage() * GameConfig.ROLL_HIT_DAMAGE_FRACTION * stacks)), player.global_position)


## Perk damage through the normal hit rules (no chain reactions from it).
func _deal(enemy: Node, damage: int, from: Vector2) -> bool:
	var player := _player()
	if player == null:
		return false
	Arcade.credit(enemy)
	_dealing = true
	var hit := Combat.try_hit(enemy, damage, player, false, from)
	_dealing = false
	return hit


func _nearest_enemy(from: Vector2, max_range: float, exclude: Node) -> Node2D:
	var best: Node2D = null
	var best_d := max_range
	for enemy in get_tree().get_nodes_in_group("enemy"):
		if enemy == exclude or not is_alive_enemy(enemy):
			continue
		var d := (enemy as Node2D).global_position.distance_to(from)
		if d <= best_d:
			best = enemy
			best_d = d
	return best


## A spore explosion at `center`: hurts and flings every enemy in `radius`
## (night only). Returns how many it hit.
func spore_blast(center: Vector2, radius: float, damage: int, knockback: float, exclude: Node = null, big: bool = false) -> int:
	if not TimeManager.is_night() or _player() == null:
		return 0
	_blast_fx(center, radius, big)
	var hits := 0
	for enemy in get_tree().get_nodes_in_group("enemy"):
		if enemy == exclude or not is_alive_enemy(enemy):
			continue
		var body := enemy as Node2D
		var d := body.global_position.distance_to(center)
		if d > radius:
			continue
		if _deal(enemy, damage, center):
			hits += 1
			if enemy.has_method("apply_knockback") and is_alive_enemy(enemy):
				var dir := (body.global_position - center).normalized()
				if dir == Vector2.ZERO:
					dir = Vector2.RIGHT.rotated(randf() * TAU)
				enemy.apply_knockback(dir * knockback * (1.0 - 0.5 * d / radius))
	Fx.shake(0.6 if big else 0.35)
	if hits >= 2:
		Arcade.shout("KABOOM!", &"ko")
	return hits


func _heal_player(player: Node2D, amount: int) -> void:
	var health: Variant = player.get("health")
	if not (health is Object) or health.current_health >= health.max_health:
		return
	health.heal(amount)
	Fx.burst(player.get_parent(), player.global_position + Vector2(0, -30), &"sparkle", HEAL_COLOR, 0.35)


# --- Farming & money -----------------------------------------------------------

func _on_progress_made(kind: StringName, amount: int) -> void:
	if not _active() or _granting:
		return
	match kind:
		&"harvest":
			var extra := GameConfig.EXTRA_FLOWERS_PER_HARVEST * Arcade.perk_count(&"green_thumb")
			if extra > 0:
				GameState.add_flowers(extra)
				_float_at_player((tr("+%d bonus flowers") if extra > 1 else tr("+%d bonus flower")) % extra, Color(1.0, 0.6, 0.65))
		&"sell":
			var bonus := roundi(amount * GameConfig.HAGGLER_BONUS * Arcade.perk_count(&"haggler"))
			if bonus > 0:
				GameState.add_coins(bonus)
				_float_at_player(tr("Haggled +%d coins") % bonus, Color(1, 0.85, 0.3))
		&"wood":
			var extra := Arcade.perk_count(&"lumberjack")
			if extra > 0:
				_granting = true
				GameState.add_wood(extra)
				_granting = false


# --- v0.10: fishing & foraging --------------------------------------------------

## Fish Fry (a fish heals you) and Golden Hook (BIG catches pay more).
func _on_fish_caught(kind: StringName, coins: int, big: bool, _world_position: Vector2) -> void:
	if not _active():
		return
	var info: Dictionary = GameConfig.FISH_KINDS.get(kind, {})
	var is_fish: bool = not (info.get("rarity", &"junk") in GameConfig.FISH_NOT_FISH)
	var player := _player()
	var fry := Arcade.perk_count(&"fish_fry")
	if fry > 0 and is_fish and _player_ok(player):
		_heal_player(player, GameConfig.FISH_FRY_HEAL * fry)
	var bonus := roundi(coins * GameConfig.GOLDEN_HOOK_BONUS * Arcade.perk_count(&"golden_hook"))
	if big and bonus > 0 and player:
		GameState.add_coins(bonus)
		Fx.float_text(player.get_parent(), player.global_position + Vector2(0, 4), tr("Golden Hook +%d coins") % bonus, Color(1, 0.85, 0.3))


## Pack Rat: every forage pick also gives wood (Lumberjack adds its own on top).
func _on_forage_picked(_kind: StringName, _world_position: Vector2, _by: Node) -> void:
	var wood := GameConfig.PACK_RAT_WOOD * Arcade.perk_count(&"pack_rat")
	if not _active() or wood <= 0:
		return
	GameState.add_wood(wood)


func _on_day_started(_day: int) -> void:
	if not _active() or TimeManager.resuming:
		return
	var stacks := Arcade.perk_count(&"piggy_bank")
	if stacks <= 0:
		return
	var interest := mini(GameConfig.PIGGY_MAX_PER_STACK * stacks, roundi(GameState.coins * GameConfig.PIGGY_INTEREST * stacks))
	if interest > 0:
		GameState.add_coins(interest)
		Events.show_message.emit(tr("Piggy Bank: +%d coins interest!") % interest)


## Sprinkler Hat: every tick, water the thirstiest of your plants near you.
func _process(delta: float) -> void:
	var stacks := Arcade.perk_count(&"sprinkler_hat")
	if stacks <= 0 or not _active() or not TimeManager.is_day():
		return
	_aura_timer += delta
	if _aura_timer < GameConfig.AURA_TICK_SEC:
		return
	_aura_timer = 0.0
	sprinkle(GameConfig.AURA_RADIUS + GameConfig.AURA_RADIUS_PER_STACK * (stacks - 1))


## Waters one plant within `radius` of you (thirsty ones first). Returns it.
func sprinkle(radius: float) -> Node2D:
	var player := _player()
	if not _player_ok(player):
		return null
	var best: Node2D = null
	var best_score := INF
	for plot in get_tree().get_nodes_in_group("red_plot"):
		if plot.has_method("is_unlocked") and not plot.is_unlocked():
			continue
		for spot in plot.get("spots"):
			if not spot.can_water():
				continue
			var d: float = spot.global_position.distance_to(player.global_position)
			if d > radius:
				continue
			var score := d + (0.0 if spot.is_thirsty() else 10000.0)
			if score < best_score:
				best = spot
				best_score = score
	if best:
		Arcade.credit_next_action(best.global_position)
		best.water_plant()
		Fx.burst(best.get_parent(), best.global_position + Vector2(0, -8), &"water")
	return best


func _float_at_player(text: String, color: Color) -> void:
	var player := _player()
	if player:
		Fx.float_text(player.get_parent(), player.global_position + Vector2(0, -24), text, color)


# --- Visuals -------------------------------------------------------------------

func _blast_fx(center: Vector2, radius: float, big: bool) -> void:
	var parent := _world_parent()
	if parent == null:
		return
	var ring := BlastRing.new()
	ring.radius = radius
	ring.color = Color(1.0, 0.45, 0.3) if big else BLAST_COLOR
	parent.add_child(ring)
	ring.global_position = center
	Fx.burst(parent, center + Vector2(0, -20), &"poof", Color(0.85, 1.0, 0.6), 1.4 if big else 1.0)
	Fx.burst(parent, center + Vector2(0, -20), &"crit", Color(0.8, 1.0, 0.5), 1.2 if big else 0.8)


func _zap_fx(from: Vector2, to: Vector2) -> void:
	var parent := _world_parent()
	if parent == null:
		return
	var bolt := ZapBolt.new()
	parent.add_child(bolt)
	bolt.setup(from, to, ZAP_COLOR)
	var glow := ZapBolt.new()
	parent.add_child(glow)
	glow.setup(from, to, Color(1, 1, 1, 0.9))
	glow.width = 1.5
	Fx.burst(parent, to, &"hit", ZAP_COLOR, 0.8)


## Expanding spore shockwave ring (world space, glowing).
class BlastRing extends Node2D:
	var radius: float = 120.0
	var color: Color = Color.WHITE
	var _t: float = 0.0

	func _ready() -> void:
		z_as_relative = false
		z_index = Fx.FX_Z
		var mat := CanvasItemMaterial.new()
		mat.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
		material = mat

	func _process(delta: float) -> void:
		_t += delta / 0.45
		if _t >= 1.0:
			queue_free()
			return
		queue_redraw()

	func _draw() -> void:
		var e := 1.0 - pow(1.0 - _t, 3.0)
		var r := radius * (0.15 + 0.85 * e)
		var a := 1.0 - _t
		draw_set_transform(Vector2.ZERO, 0.0, Vector2(1.0, 0.55))
		draw_circle(Vector2.ZERO, r, Color(color, 0.18 * a))
		draw_arc(Vector2.ZERO, r, 0.0, TAU, 48, Color(color, 0.9 * a), 6.0 * a + 1.0)
		draw_arc(Vector2.ZERO, r * 0.8, 0.0, TAU, 48, Color(1, 1, 1, 0.5 * a), 2.0)


## A jagged lightning line between two points that flickers out.
class ZapBolt extends Line2D:
	var _life: float = 0.22

	func setup(from: Vector2, to: Vector2, tint: Color) -> void:
		z_as_relative = false
		z_index = Fx.FX_Z
		width = 4.0
		default_color = tint
		joint_mode = Line2D.LINE_JOINT_ROUND
		var mat := CanvasItemMaterial.new()
		mat.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
		material = mat
		global_position = from
		var segments := 7
		var normal := (to - from).orthogonal().normalized()
		for i in segments + 1:
			var t := float(i) / segments
			var jitter := 0.0 if i == 0 or i == segments else randf_range(-14.0, 14.0)
			add_point((to - from) * t + normal * jitter)

	func _process(delta: float) -> void:
		_life -= delta
		modulate.a = clampf(_life / 0.22, 0.0, 1.0) * (0.6 + 0.4 * randf())
		if _life <= 0.0:
			queue_free()
