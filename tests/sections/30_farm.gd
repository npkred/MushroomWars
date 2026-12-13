extends RefCounted
## v0.6 [A3 FARM+INTERIORS]: pre-rendered plants per spot and stage, wet soil,
## golden blooms, the mirrored blue plot, HD rooms with time-of-day lighting,
## and the new weapon art.

const HD := "/hd/"


func run(t) -> void:
	await t.new_game()
	var gs: Node = t.root.get_node("GameState")
	var tm: Node = t.root.get_node("TimeManager")
	var plot = t.get_first_node_in_group("red_plot")
	var blue_plot = t.get_first_node_in_group("blue_plot")

	# --- soil
	t.check(plot.soil.texture.resource_path.ends_with("farm/hd/soil.png"), "red plot uses the HD soil")
	t.check(blue_plot.soil.texture.resource_path.ends_with("farm/hd/soil_mirrored.png") and not blue_plot.soil.flip_h,
		"blue plot uses its own mirrored soil render (light stays top-left)")

	# --- every growth stage shows its own plant picture
	var spot = plot.spots[0]
	spot.stage = 0
	spot._refresh_visual(false)
	t.check(not spot.plant_sprite.visible and not spot.hill_sprite.visible, "empty spot shows no plant")
	var seen := {}
	for s in range(1, 6):
		spot.stage = s
		spot._refresh_visual(false)
		var path: String = spot.plant_sprite.texture.resource_path
		t.check(spot.plant_sprite.visible and path.contains("plant_red_%d_" % s), "stage %d shows its picture (%s)" % [s, path.get_file()])
		seen[path] = true
	t.check(seen.size() == 5, "five different stage pictures")
	t.check(spot.hill_sprite.visible, "a soil mound under planted spots")

	# neighbouring spots use different plant variants
	var variants := {}
	for s2 in plot.spots:
		s2.stage = 5
		s2._refresh_visual(false)
		variants[s2.plant_sprite.texture.resource_path] = true
	t.check(variants.size() >= 2, "blooms vary from spot to spot (%d variants)" % variants.size())

	# --- golden bloom
	spot.stage = 5
	spot._set_golden(true)
	t.check(spot.get_plant_colour() == "gold" and spot._golden_fx != null, "golden bloom shows the gold flower + sparkles")
	spot._set_golden(false)
	t.check(spot.get_plant_colour() == "red", "back to a red bloom")
	for s2 in plot.spots:
		s2.stage = 0
		s2._refresh_visual(false)

	# --- wet soil
	spot.stage = 2
	spot.water = 0.0
	spot._refresh_visual(false)
	spot._update_wet(0.0, true)
	t.check(not spot.looks_wet(), "dry soil by default")
	spot.water = GameConfig.WATER_LASTS_SEC
	spot._update_wet(0.0, true)
	t.check(spot.looks_wet() and spot.wet_sprite.texture != null, "watered soil looks wet")
	var wet_l := _mean_soil_luma(spot.wet_sprite.texture)
	var dry_l := _mean_soil_luma(plot.soil.texture)
	t.check(wet_l > 0.0 and wet_l < dry_l * 0.9, "wet soil is darker (%.2f vs %.2f)" % [wet_l, dry_l])
	spot.water = 0.0
	spot._update_wet(0.0, true)
	t.check(not spot.looks_wet(), "dries out again")
	spot.stage = 0
	spot._refresh_visual(false)

	# --- the neighbour's plot grows blue flowers
	var bspot = blue_plot.spots[3]
	bspot.stage = 3
	bspot._refresh_visual(false)
	t.check(bspot.get_plant_colour() == "blue" and not bspot.plant_sprite.flip_h, "blue plot grows blue plants")
	bspot.stage = 0
	bspot._refresh_visual(false)

	# --- extra fields use the same art
	var field2 = t.current_scene.get_node("Overworld/Ground/Field2")
	t.check(field2.soil.texture == plot.soil.texture and field2.spots.size() == plot.spots.size(), "extra fields share the HD soil")

	# --- interiors
	var ysort = t.current_scene.get_node("Overworld/YSort")
	for room_name in ["ShopInterior", "RedHouseInterior", "BlueHouseInterior"]:
		var room = ysort.get_node(room_name)
		var bg: Sprite2D = room.get_node("Background")
		t.check(bg.texture.resource_path.contains("interiors" + HD) and bg.texture.get_size() == Vector2(1920, 1080),
			"%s has the HD background" % room_name)
		var bounds := Rect2(Vector2.ZERO, room.room_size)
		t.check(bounds.encloses(room.walk_rect) and room.walk_rect.has_point(room.get_node("EntrySpawn").position),
			"%s walk area still valid" % room_name)
		t.check(room.has_node("NightShade") and room.has_node("WindowNight") and room.has_node("Sunbeam"), "%s has day/night dressing" % room_name)
		# day: no shade; full darkness: shade + night window, no sunbeam
		room._update_lighting(0.0)
		t.check(room.get_node("NightShade").color == Color.WHITE and room.get_node("Sunbeam").visible, "%s is bright by day" % room_name)
		var left: float = tm.time_left
		tm.time_left = 0.0  # end of the day = full dusk (no signals)
		room._update_lighting(0.0)
		t.check(room.get_node("NightShade").color.b < 0.9 and room.get_node("WindowNight").visible and not room.get_node("Sunbeam").visible,
			"%s darkens at night" % room_name)
		tm.time_left = left
		room._update_lighting(0.0)
	var red_room = ysort.get_node("RedHouseInterior")
	var fire: Sprite2D = red_room.get_node("Fire")
	var f0: int = fire.frame
	red_room._update_lighting(0.25)
	t.check(fire.hframes == 8 and fire.frame != f0, "fireplace flames animate")
	t.check(red_room.get_node("Bed/Sprite2D").texture.resource_path.contains("furniture" + HD), "HD furniture in the house")
	var chest = ysort.get_node("BlueHouseInterior/Chest")
	t.check(chest.CLOSED.resource_path.contains(HD) and chest.OPEN.resource_path.contains(HD), "HD chest (closed + open)")
	var shop = ysort.get_node("ShopInterior")
	var counter: Sprite2D = shop.get_node("Counter/Sprite2D")
	var csize: Vector2 = counter.texture.get_size()
	t.check(counter.offset == Vector2(-csize.x / 2.0, -csize.y), "counter anchored at its bottom-centre")

	# --- weapons
	for id in [&"fists", &"sword", &"bow"]:
		var w = WeaponCatalog.get_by_id(id)
		t.check(w.icon != null and w.icon.resource_path.contains("weapons" + HD) and w.icon.get_size() == Vector2(128, 128),
			"%s icon is the HD render" % id)
	var sword = WeaponCatalog.get_by_id(&"sword")
	var bow = WeaponCatalog.get_by_id(&"bow")
	t.check(sword.held_texture.get_size() == Vector2(120, 40) and sword.held_texture.resource_path.contains(HD), "HD sword in hand (same size)")
	t.check(bow.held_texture.get_size() == Vector2(60, 120) and bow.held_texture.resource_path.contains(HD), "HD bow in hand (same size)")


## Average brightness of the opaque, earth-coloured (not grass-green) pixels of a
## texture (0..1), 0 if unreadable.
func _mean_soil_luma(tex: Texture2D) -> float:
	var img := tex.get_image()
	if img == null:
		return 0.0
	if img.is_compressed():
		img.decompress()
	img = img.duplicate()
	img.resize(maxi(1, img.get_width() / 8), maxi(1, img.get_height() / 8), Image.INTERPOLATE_BILINEAR)
	var total := 0.0
	var weight := 0.0
	for y in img.get_height():
		for x in img.get_width():
			var c := img.get_pixel(x, y)
			if c.a > 0.5 and c.r >= c.g:
				total += c.get_luminance() * c.a
				weight += c.a
	return total / weight if weight > 0.0 else 0.0
