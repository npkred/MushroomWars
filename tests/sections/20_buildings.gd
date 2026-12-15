extends RefCounted
## v0.6 A2: pre-rendered buildings (HD art, damage looks, ruin, shadows, night
## glow), trees, village art and the decor props (placement rules), plus a check
## that the neighbor still walks up to your house at night.


func run(t) -> void:
	await t.new_game()
	var gs: Node = t.root.get_node("GameState")
	var tm: Node = t.root.get_node("TimeManager")
	var sm: Node = t.root.get_node("SaveManager")
	var red = t.get_first_node_in_group("red_house")
	var blue = t.get_first_node_in_group("blue_house")

	# --- Houses: HD art + damage looks -----------------------------------------
	t.check(red.has_hd_art() and blue.has_hd_art(), "houses found their HD art")
	t.check(_tex(red.sprite).ends_with("/hd/house_red.png") and _tex(blue.sprite).ends_with("/hd/house_blue.png"),
		"houses show the HD sprites")
	t.check(is_equal_approx(red.sprite.scale.x, 0.5) and red.sprite.offset.y == -red.sprite.texture.get_size().y,
		"HD house is 2x art at scale 0.5, anchored at the bottom")
	t.check(red.get_node("Shadow").visible and red.get_node("Shadow").texture != null, "house has a ground shadow")
	var max_hp: int = red.health.max_health
	red.health.take_damage(int(max_hp * 0.5))
	t.check(red.damage_state == 1 and _tex(red.sprite).ends_with("house_red_dmg1.png"), "half HP: cracked look")
	red.health.take_damage(int(max_hp * 0.3))
	t.check(red.damage_state == 2 and _tex(red.sprite).ends_with("house_red_dmg2.png"), "low HP: wrecked look")
	red.health.heal_full()
	t.check(red.damage_state == 0 and _tex(red.sprite).ends_with("/hd/house_red.png"), "repaired: intact look")
	t.check(red.get_node("CollisionShape2D").shape.size == Vector2(120, 36), "house footprint unchanged")

	# The neighbor's house: ruin when raided, rebuilt at dawn.
	tm.advance_phase()
	await t.wait_frames(2)
	t.check(tm.is_night(), "(night)")
	var glow = red.get_node("Sprite2D/Glow")
	await t.wait_frames(2)
	t.check(glow.visible and glow.texture != null, "house windows glow at night")
	blue.take_damage(blue.health.current_health)
	await t.wait_frames(1)
	t.check(blue.is_destroyed() and blue.damage_state == 3 and _tex(blue.sprite).ends_with("house_blue_ruin.png"),
		"raided house turns into a ruin")
	t.check(blue.sprite.modulate == Color.WHITE, "ruin art instead of a grey tint")
	tm.advance_phase()
	await t.wait_frames(3)
	t.check(tm.is_day() and not blue.is_destroyed() and blue.damage_state == 0
		and _tex(blue.sprite).ends_with("/hd/house_blue.png"), "the neighbor rebuilds at dawn")
	await t.wait_frames(2)
	t.check(not glow.visible, "no window glow by day")

	# Save/load keeps the ruin look.
	tm.advance_phase()
	await t.wait_frames(2)
	blue.take_damage(blue.health.current_health)
	var data: Dictionary = blue.save_data()
	blue.load_data({"hp": blue.health.max_health, "destroyed": false})
	t.check(blue.damage_state == 0, "load: standing house looks intact")
	blue.load_data(data)
	t.check(blue.damage_state == 3, "load: destroyed house looks ruined")

	# --- Other buildings ---------------------------------------------------------
	var world: Node = t.root.get_node("Main/Overworld/YSort")
	t.check(_tex(world.get_node("Shop/Sprite2D")).ends_with("/hd/shop.png"), "shop uses HD art")
	t.check(_tex(world.get_node("TownSign/Sprite2D")).ends_with("/hd/town_sign.png"), "town sign uses HD art")
	t.check(_tex(world.get_node("LampPost1/Sprite2D")).ends_with("/hd/lamp_post.png"), "lamp posts use HD art")
	var variants := {}
	for tree in t.get_nodes_in_group("tree"):
		variants[_tex(tree.sprite)] = true
		if not _tex(tree.sprite).contains("/hd/tree_"):
			t.check(false, "tree %s uses HD art" % tree.name)
	t.check(variants.size() == 3, "three different tree looks")
	var tree1 = world.get_node("Tree1")
	for i in GameConfig.CHOPS_PER_TREE:
		tree1.chop()
	await t.wait_sec(0.9)
	t.check(not tree1.is_standing() and not tree1.shadow.visible and tree1.stump.visible
		and _tex(tree1.stump).ends_with("/hd/stump.png"), "felled tree: HD stump, no tree shadow")

	# Village huts.
	gs.add_coins(5000)
	gs.add_wood(500)
	var site = world.get_node("VillageSite1")
	t.check(_tex(site.sprite).ends_with("/hd/build_site.png") and not site.shadow.visible, "empty lot uses HD art")
	t.check(gs.build("VillageSite1", &"farmhand_hut"), "(build a farmhand hut)")
	await t.wait_frames(2)
	t.check(_tex(site.sprite).ends_with("/hd/hut_farmhand.png") and site.shadow.visible, "built hut uses HD art + shadow")
	t.check(site.get_node("Body/CollisionShape2D").shape.size == Vector2(70, 24), "hut footprint unchanged")
	var camp = world.get_node("BlueCamp")
	t.check(_tex(camp.get_node("Hut1/Sprite2D")).ends_with("/hd/hut_blue.png"), "blue huts use HD art")

	# --- Props -------------------------------------------------------------------
	var props = world.get_node("Props")
	var sprites: Array = []
	var bodies: Array = []
	for c in props.get_children():
		if c is Sprite2D:
			sprites.append(c)
		elif c is StaticBody2D:
			bodies.append(c)
	t.check(sprites.size() >= 300, "plenty of decor props (%d)" % sprites.size())
	var blockers: Array[Rect2] = []
	for n in t.get_nodes_in_group("red_plot") + t.get_nodes_in_group("blue_plot"):
		blockers.append(Rect2(n.global_position + Vector2(-99, -95), Vector2(198, 95)))
	for n in t.get_nodes_in_group("interactable"):
		if n is Node2D and n.get_script() and String(n.get_script().resource_path).contains("/door/"):
			blockers.append(Rect2(n.global_position + Vector2(-60, -90), Vector2(120, 130)))
	for n in t.get_nodes_in_group("red_house") + t.get_nodes_in_group("blue_house"):
		blockers.append(Rect2(n.global_position + Vector2(-60, -50), Vector2(120, 60)))
	for n in t.get_nodes_in_group("build_site"):
		blockers.append(Rect2(n.global_position + Vector2(-75, -60), Vector2(150, 90)))
	var bad := 0
	for s in sprites:
		for r in blockers:
			if r.has_point(s.position):
				bad += 1
				print("    prop in the way: ", s.name)
				break
	t.check(bad == 0, "no prop on plots, doors, houses or village lots")
	var road := _road_image()
	if road:
		var on_road := 0
		for s in sprites:
			if _is_road(road, s.position):
				on_road += 1
				print("    prop on the road: ", s.name)
		t.check(on_road == 0, "no prop on the road")
	# v0.11: solid props may sit in the south meadow (Nav paths around them), never in the village band.
	var walk := Rect2(GameConfig.WALK_AREA.position, Vector2(GameConfig.WALK_AREA.size.x, 450.0))
	var solid_in_walk := 0
	for b in bodies:
		if b.collision_layer != 8 or walk.grow(4.0).has_point(b.position):
			solid_in_walk += 1
	t.check(solid_in_walk == 0, "solid props (%d) stay out of the village band" % bodies.size())

	# --- The neighbor still reaches your house at night ---------------------------
	await t.new_game()
	red = t.get_first_node_in_group("red_house")
	var neighbor = t.get_first_node_in_group("enemy")
	var player = t.get_first_node_in_group("player")
	tm = t.root.get_node("TimeManager")
	tm.advance_phase()
	await t.wait_frames(2)
	player.global_position = Vector2(-300, 560)  # out of the way
	var hp_before: int = red.health.current_health
	Engine.time_scale = 3.0
	for i in 900:
		await t.physics_frame
		if red.health.current_health < hp_before:
			break
	Engine.time_scale = 1.0
	t.check(red.health.current_health < hp_before, "the neighbor still walks up to your house and hits it")
	sm.delete_save()


static func _tex(sprite) -> String:
	if sprite == null or sprite.texture == null:
		return ""
	return sprite.texture.resource_path


static func _road_image() -> Array:
	var paths := ["res://assets/sprites/environment/overworld_ground_west.png", "res://assets/sprites/environment/overworld_ground.png"]
	var out: Array = []
	for p in paths:
		if not ResourceLoader.exists(p):
			return []
		var tex: Texture2D = load(p)
		out.append(tex.get_image())
	return out


## The grey path in the sketch ground images (west part starts at x -1440).
static func _is_road(imgs: Array, pos: Vector2) -> bool:
	var img: Image = imgs[0] if pos.x < 0.0 else imgs[1]
	var x := int(pos.x + 1440.0) if pos.x < 0.0 else int(pos.x)
	var y := int(pos.y)
	if x < 0 or y < 0 or x >= img.get_width() or y >= img.get_height():
		return false
	var c := img.get_pixel(x, y)
	return absf(c.r - c.g) < 0.09 and absf(c.g - c.b) < 0.09 and c.r < 0.67 and c.r > 0.12
