class_name Combat
extends RefCounted
## Shared hit rules for every player attack (melee swings and arrows), so
## "what can be hit, and when" lives in one place. Also the hit FEEL:
## damage numbers, sparks, knockback, screen shake and hit-stop.
## v0.6 (B3): blast() hits every enemy in a circle (Spore Bomb), and targets
## hear about the hit first (note_hit: direction + push) so a KO can launch
## them the way the hit went.

## Physics layers a player attack can hit: enemy (3) + buildings (4).
const ATTACK_MASK := 4 | 8
## v0.7: physics layers a BLUE (enemy) bullet can hit: player + red helpers (2) + buildings (4).
const ENEMY_ATTACK_MASK := 2 | 8
## v0.7: things in this group can be hit by your side at ANY time (day too):
## the loot goblin, practice targets, supply crates...
const ANY_TIME_GROUP := &"any_time_target"
## v0.7: groups the blue side may hurt (try_hit_red): you, your villagers,
## the Town Hall, village buildings (BuildSite) and defenses.
const RED_GROUPS: Array[StringName] = [&"player", &"red_helper", &"red_house", &"red_building", &"red_defense"]

const HIT_STOP_SEC := 0.035
const CRIT_HIT_STOP_SEC := 0.085


## Tries to damage `body`. Returns true if it was a valid target that got hit.
## Rules: only the neighbor, his minions and his house can be hurt, and only at night.
## `from` = where the hit came from (knockback pushes away from it).
## `knockback` >= 0 replaces the usual push strength (GameState.get_knockback()).
static func try_hit(body: Node, damage: int, attacker: Node, crit: bool = false, from: Vector2 = Vector2.INF, knockback: float = -1.0, quiet: bool = false) -> bool:
	body = target_of(body)
	if not can_hit(body, attacker):
		return false
	if not TimeManager.is_night() and not body.is_in_group(ANY_TIME_GROUP):
		if not quiet:
			Events.show_message.emit("No fighting in daylight! Wait for the night.")
		return false
	if is_evading(body):
		whiff(body)
		return false
	_apply_hit(body, damage, attacker, crit, from, knockback)
	# v0.7: only YOUR hits shake the screen and freeze frames (villagers,
	# guards and turrets hit a lot, all over the field).
	if is_player(attacker):
		Fx.shake(0.45 if crit else 0.22)
		Fx.hit_stop(CRIT_HIT_STOP_SEC if crit else HIT_STOP_SEC)
	return true


## v0.7: true if `node` is the player (hits that score, combo and shake).
static func is_player(node: Node) -> bool:
	return node != null and is_instance_valid(node) and node.is_in_group("player")


## True if an Events.gun_fired at `from` is the player's shot: the player emits it
## at the gun's muzzle (get_muzzle_position()), right before the listeners run.
## (The feet also count, for tests and scripts that fire from there.)
static func is_player_shot(tree: SceneTree, from: Vector2) -> bool:
	var player := tree.get_first_node_in_group("player") as Node2D if tree else null
	if player == null:
		return false
	if player.global_position.distance_to(from) < 8.0:
		return true
	return player.has_method("get_muzzle_position") and (player.call("get_muzzle_position") as Vector2).distance_to(from) < 8.0


## True if `body` is something the player's side may hurt (ignores day/night).
static func can_hit(body: Node, attacker: Node) -> bool:
	body = target_of(body)
	if body == null or body == attacker or not body.has_method("take_damage"):
		return false
	return body.is_in_group("enemy") or body.is_in_group("blue_house") or body.is_in_group(ANY_TIME_GROUP) \
		or body.is_in_group("blue_building")  # v0.10 [RAID]: his huts and defenses (BlueBuilding)


## v0.7: can_hit() AND allowed right now (night, or an any-time target).
## Bullets use this to fly through things they may not hurt yet.
static func can_hit_now(body: Node, attacker: Node) -> bool:
	body = target_of(body)
	return can_hit(body, attacker) and (TimeManager.is_night() or body.is_in_group(ANY_TIME_GROUP))


## v0.7: the node that takes the damage for a collider. Some targets keep their
## physics body in a child (BuildSite/Body): then the parent takes the hit.
static func target_of(body: Node) -> Node:
	if body == null or body.has_method("take_damage"):
		return body
	var parent := body.get_parent()
	if parent != null and parent.has_method("take_damage"):
		return parent
	return body


## v0.7: true if the blue side (raiders, enemy bullets, bombers) may hurt `body`.
static func is_red_target(body: Node) -> bool:
	body = target_of(body)
	if body == null or not body.has_method("take_damage"):
		return false
	for group in RED_GROUPS:
		if body.is_in_group(group):
			return true
	return false


## v0.7: a hit from the BLUE side (enemy bullet, bomber blast...). No day/night
## rule (raids only happen at night anyway), no hit-stop. The player's own
## take_damage() handles dodge i-frames. Returns true if it hit.
static func try_hit_red(body: Node, damage: int, attacker: Node, from: Vector2 = Vector2.INF, knockback: float = 160.0) -> bool:
	body = target_of(body)
	if body == attacker or not is_red_target(body):
		return false
	if body.has_method("is_knocked_out") and body.call("is_knocked_out"):
		return false
	var body_2d := body as Node2D
	# (The player pushes itself away from the attacker in take_damage().)
	if body_2d and body.has_method("apply_knockback") and from != Vector2.INF and not body.is_in_group("player"):
		body.apply_knockback((body_2d.global_position - from).normalized() * knockback)
	body.take_damage(damage, attacker)
	return true


## Hits every enemy (not houses) within `radius` of `center`: damage, a push away
## from the centre (strongest close in) and the usual hit feedback. Night only,
## like every player attack. Returns how many got hit.
static func blast(center: Vector2, radius: float, damage: int, knockback: float, attacker: Node) -> int:
	if not TimeManager.is_night():
		return 0
	# (v0.7: rockets also call this; any-time targets aren't blasted by day.)
	var tree := Engine.get_main_loop() as SceneTree
	var hits := 0
	for node in tree.get_nodes_in_group("enemy"):
		var body := node as Node2D
		if body == null or not body.visible or not can_hit(body, attacker):
			continue
		if body.has_method("is_knocked_out") and body.call("is_knocked_out"):
			continue
		var dist := body.global_position.distance_to(center)
		if dist > radius:
			continue
		if is_evading(body):
			whiff(body)
			continue
		var falloff := lerpf(1.0, 0.55, dist / radius)
		_apply_hit(body, damage, attacker, true, center, knockback * falloff)
		hits += 1
	if hits > 0 and is_player(attacker):
		Fx.hit_stop(CRIT_HIT_STOP_SEC)
	return hits


static func _apply_hit(body: Node, damage: int, attacker: Node, crit: bool, from: Vector2, knockback: float) -> void:
	var body_2d := body as Node2D
	var push := Vector2.ZERO
	var power := knockback if knockback >= 0.0 else GameState.get_knockback(crit)
	if body_2d:
		var origin := from
		if origin == Vector2.INF:
			origin = (attacker as Node2D).global_position if attacker is Node2D else body_2d.global_position
		push = (body_2d.global_position - origin).normalized()
		# Tell the target where the hit came from first: if it's a KO it flies that way.
		if body.has_method("note_hit"):
			body.note_hit(push, power)
	body.take_damage(damage, attacker)
	if body_2d:
		if body.has_method("apply_knockback"):
			body.apply_knockback(push * power)
		var fx_parent := body_2d.get_parent()
		var height := Vector2(0, -60) if body.is_in_group("blue_house") else Vector2(0, -26)
		var lift := Vector2.ZERO
		# Big bodies (the boss) say how high up sparks and numbers belong.
		if body.has_method("get_extra_height"):
			lift = Vector2(0, -float(body.call("get_extra_height")))
		Fx.burst(fx_parent, body_2d.global_position + height + lift, &"crit" if crit else &"hit")
		Fx.damage_number(fx_parent, body_2d.global_position + lift, damage, crit)
	# v0.7: hits by villagers / guards don't feed your combo, score or perks.
	if is_player(attacker):
		Events.player_hit_landed.emit(body, damage, crit)


## v0.7 [V2 DEFENSES]: a hit from one of your defenses (Tesla zap, barricade
## spikes and thorns). Same rules as try_hit() (night only, unless any-time;
## enemies / blue house; never a knocked-out body) and the same sparks, damage
## number and push, but no screen shake, no hit-stop and no player_hit_landed:
## a defense working on its own across the field is not your hit (no score combo,
## no lifesteal); KOs still pay out through enemy_knocked_out as usual.
static func try_hit_defense(body: Node, damage: int, attacker: Node, from: Vector2 = Vector2.INF, knockback: float = 0.0) -> bool:
	body = target_of(body)
	if not can_hit_now(body, attacker):
		return false
	if body.has_method("is_knocked_out") and body.call("is_knocked_out"):
		return false
	if is_evading(body):
		whiff(body)
		return false
	var body_2d := body as Node2D
	var push := Vector2.ZERO
	if body_2d:
		var origin := from
		if origin == Vector2.INF:
			origin = (attacker as Node2D).global_position if attacker is Node2D else body_2d.global_position
		push = (body_2d.global_position - origin).normalized()
		if body.has_method("note_hit"):
			body.note_hit(push, knockback)
	body.take_damage(damage, attacker)
	if body_2d:
		if knockback > 0.0 and body.has_method("apply_knockback"):
			body.apply_knockback(push * knockback)
		var fx_parent := body_2d.get_parent()
		var lift := Vector2.ZERO
		if body.has_method("get_extra_height"):
			lift = Vector2(0, -float(body.call("get_extra_height")))
		Fx.burst(fx_parent, body_2d.global_position + Vector2(0, -26) + lift, &"hit", Color(0.75, 0.95, 1.0), 0.7)
		Fx.damage_number(fx_parent, body_2d.global_position + lift, damage, false, Color(0.75, 0.95, 1.0))
	return true

# --- v0.7 [G1 GUNS] (new functions only) ------------------------------------------

## A hit from YOUR side with the feel chosen by the caller (bullets): like
## try_hit(..., quiet = true), but shake and hit-stop are passed in, because an
## SMG lands ten hits a second (try_hit's full shake + hit-stop on each one
## would freeze and rattle the screen non-stop). Night only, except any-time targets.
static func try_hit_feel(body: Node, damage: int, attacker: Node, crit: bool, from: Vector2, knockback: float, shake_amount: float, hit_stop_sec: float) -> bool:
	body = target_of(body)
	if not can_hit_now(body, attacker):
		return false
	if is_evading(body):
		whiff(body)
		return false
	_apply_hit(body, damage, attacker, crit, from, knockback)
	if shake_amount > 0.0:
		Fx.shake(shake_amount)
	if hit_stop_sec > 0.0:
		Fx.hit_stop(hit_stop_sec)
	return true


## Like blast(), for your explosions (rockets): also hits any-time targets
## (goblin, practice targets, crates; by day too) and `direct`, the thing the
## rocket hit (e.g. the blue house, which blast() skips), at full damage.
## Returns how many got hit.
static func blast_all(center: Vector2, radius: float, damage: int, knockback: float, attacker: Node, direct: Node = null) -> int:
	var hits := blast(center, radius, damage, knockback, attacker)
	var tree := Engine.get_main_loop() as SceneTree
	var done := {}
	for node in tree.get_nodes_in_group(ANY_TIME_GROUP):
		var body := node as Node2D
		if body == null or body.is_in_group("enemy") and TimeManager.is_night():
			continue  # blast() already hit it
		if not body.visible or not can_hit_now(body, attacker):
			continue
		var dist := body.global_position.distance_to(center)
		if dist > radius or is_evading(body):
			continue
		done[body] = true
		_apply_hit(body, damage, attacker, true, center, knockback * lerpf(1.0, 0.55, dist / radius))
		hits += 1
	direct = target_of(direct)
	if direct != null and not done.has(direct) and not direct.is_in_group("enemy") and can_hit_now(direct, attacker) \
			and not is_evading(direct):
		_apply_hit(direct, damage, attacker, true, center, knockback)
		hits += 1
	return hits


# --- v0.8 [DUEL] (new functions only) -----------------------------------------------

## True while `body` dodge-rolls with i-frames (the neighbor's duel roll): hits from
## your side whiff (no damage, sparks, push, score or perks). try_hit(),
## try_hit_feel(), try_hit_defense(), blast() and blast_all() all check it; bullets fly
## on through. The body's own take_damage() also ignores hits while it rolls.
static func is_evading(body: Node) -> bool:
	body = target_of(body)
	return body != null and body.has_method("is_evading") and bool(body.call("is_evading"))


## A hit just whiffed on a rolling body: it reacts (on_hit_evaded(): a little puff;
## "DODGE!" already floated when the roll started).
static func whiff(body: Node) -> void:
	body = target_of(body)
	if body != null and body.has_method("on_hit_evaded"):
		body.call("on_hit_evaded")
