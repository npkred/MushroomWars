extends SceneTree
## v0.10 FARM screenshots: every flower kind per stage (one sheet), a mixed field with the
## plant prompt + the farm HUD, the HUD states close up, the well, the sprinkler (three
## levels + the field nozzle mid spray) and the field at night (Moonbell glow).
##   xvfb-run -a -s "-screen 0 1920x1080x24" godot --rendering-driver opengl3 --fixed-fps 30 \
##       --path . -s res://tests/shots/v10_farm.gd -- <out dir>

const KINDS: Array[StringName] = [&"daisy", &"marigold", &"sunflower", &"thornrose", &"moonbell"]
const SEEDS := &"farm_seed_catalog"

var out_dir := "user://screenshots_v10_farm"
var player
var cam: Camera2D


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		out_dir = args[0]
	DirAccess.make_dir_recursive_absolute(out_dir)
	_run.call_deferred()


func grab() -> Image:
	await process_frame
	await process_frame
	return root.get_texture().get_image()


func shot(name: String) -> void:
	var img: Image = await grab()
	img.save_png(out_dir.path_join(name + ".png"))
	print("saved ", name)


func wait(sec: float) -> void:
	await create_timer(sec).timeout


## Puts the player (and the camera with him) somewhere.
func look_at(pos: Vector2, zoom: float = 2.0) -> void:
	player.global_position = pos
	cam.zoom = Vector2(zoom, zoom)
	cam.reset_smoothing()
	await wait(0.3)


## The part of the screen that shows a world rectangle right now.
func screen_rect(world: Rect2) -> Rect2i:
	var centre: Vector2 = cam.get_screen_center_position()
	var pos: Vector2 = (world.position - centre) * cam.zoom.x + Vector2(root.size) / 2.0
	return Rect2i(Rect2(pos, world.size * cam.zoom.x)).intersection(Rect2i(Vector2i.ZERO, root.size))


## Spots 0..4 show stages 1..5, the rest are blooms (the last one golden).
func fill(plot, kind: StringName, watered: bool = true) -> void:
	for i in plot.spots.size():
		var spot = plot.spots[i]
		spot._set_golden(false)
		spot.plant(kind)
		spot.stage = mini(i + 1, 5)
		spot.water = spot.get_water_sec() if watered or spot.stage == 5 else 0.0
		spot._set_golden(i == plot.spots.size() - 1)
		spot._refresh_visual(false)
		spot._update_wet(0.0, true)


func _run() -> void:
	var gs: Node = root.get_node("GameState")
	var tm: Node = root.get_node("TimeManager")
	root.size = Vector2i(1920, 1080)
	gs.reset()
	tm.reset()
	root.get_node("SaveManager").clear_pending()
	gs.golden_chance_override = 0.0
	root.get_node("Progress").paused = true
	root.get_node("Arcade").paused = true
	change_scene_to_file("res://scenes/main/main.tscn")
	await wait(0.6)
	player = get_first_node_in_group("player")
	cam = player.get_node("Camera2D")
	var main: Node = root.get_node("Main")
	var ysort: Node = main.get_node("Overworld/YSort")
	var works = ysort.get_node("FarmWorks")
	var plot = main.get_node("Overworld/Ground/RedFarmPlot")
	var field := Rect2(plot.global_position + Vector2(-119, -155), Vector2(238, 167))
	gs.coins = 5000
	gs.wood = 500
	gs.upgrade_levels[SEEDS] = 4
	gs.can_limit_override = 1

	# 1. Every kind, stage 1..5 + two more blooms + a golden one (3x zoom, no player).
	player.visible = false
	var layers: Array = []
	for c in main.get_children():
		if c is CanvasLayer and c.layer >= 2 and c.visible:
			layers.append(c)
			c.visible = false
	works.hud_layer.visible = false
	cam.offset = Vector2(0, -190)
	await look_at(plot.global_position + Vector2(0, 120), 3.0)
	var cell := screen_rect(field).size
	var sheet := Image.create(cell.x * 2, cell.y * 3, false, Image.FORMAT_RGBA8)
	for i in KINDS.size():
		fill(plot, KINDS[i], i != 0)
		await wait(1.0)
		var img: Image = await grab()
		img.convert(Image.FORMAT_RGBA8)
		sheet.blit_rect(img, screen_rect(field), Vector2i((i % 2) * cell.x, (i / 2) * cell.y))
	# The sixth cell: thorns and Moonbells at night.
	tm.advance_phase()
	for i in plot.spots.size():
		var spot = plot.spots[i]
		spot._set_golden(false)
		spot.plant(&"moonbell" if i % 2 == 0 else &"thornrose")
		spot.stage = 3 + i % 3
		spot.water = spot.get_water_sec()
		spot._refresh_visual(false)
	await wait(1.2)
	var night: Image = await grab()
	night.convert(Image.FORMAT_RGBA8)
	sheet.blit_rect(night, screen_rect(field), Vector2i(cell.x, 2 * cell.y))
	sheet.save_png(out_dir.path_join("v10_farm_kinds.png"))
	print("saved v10_farm_kinds")
	player.visible = true
	cam.offset = Vector2.ZERO
	works.hud_layer.visible = true
	for c in layers:
		c.visible = true
	await look_at(plot.global_position + Vector2(-130, 20))
	await shot("v10_farm_night")
	tm.advance_phase()
	await wait(0.5)

	# 2. A mixed field in the real view: the plant prompt names the seed, the HUD chip.
	for i in plot.spots.size():
		var spot = plot.spots[i]
		if i == 5:
			spot.stage = 0
			spot._refresh_visual(false)
			continue
		spot.plant(KINDS[i % KINDS.size()])
		spot.stage = 2 + i % 4
		spot.water = 0.0 if i == 2 else spot.get_water_sec()
		spot._refresh_visual(false)
	gs.select_seed(&"sunflower")
	gs.get_extra(&"farm")["can_used"] = 3
	await look_at(plot.spots[5].global_position + Vector2(0, 4))
	await shot("v10_farm_field")

	# 3. The farm HUD close up: normal, almost empty, empty, and with daisies only.
	var region := Rect2i(0, 740, 480, 120)
	var states := Image.create(region.size.x * 2, region.size.y * 2, false, Image.FORMAT_RGBA8)
	var cap: int = gs.get_can_capacity()
	for i in 4:
		gs.get_extra(&"farm")["can_used"] = [3, cap - 2, cap, 0][i]
		gs.select_seed([&"sunflower", &"thornrose", &"moonbell", &"daisy"][i])
		if i == 3:
			gs.upgrade_levels[SEEDS] = 0
		await wait(0.2)
		var img: Image = await grab()
		img.convert(Image.FORMAT_RGBA8)
		states.blit_rect(img, region, Vector2i((i % 2) * region.size.x, (i / 2) * region.size.y))
	states.resize(states.get_width() * 2, states.get_height() * 2, Image.INTERPOLATE_NEAREST)
	states.save_png(out_dir.path_join("v10_farm_hud.png"))
	print("saved v10_farm_hud")
	gs.upgrade_levels[SEEDS] = 4

	# 4. The well: the can is low (the drop bobs), the prompt offers a refill.
	gs.get_extra(&"farm")["can_used"] = cap - 2
	var well = works.well
	await look_at(well.global_position + Vector2(34, 10))
	await shot("v10_farm_well")
	well.interact(player)
	await wait(0.25)
	await shot("v10_farm_well_fill")

	# 5. The sprinkler: level 1, level 3 spraying, and its nozzle at the field.
	gs.village_level = 5
	gs.build("VillageSite1", &"sprinkler")
	var site = ysort.get_node("VillageSite1")
	await look_at(site.global_position + Vector2(70, 14))
	await wait(1.5)
	await shot("v10_farm_sprinkler_lv1")
	gs.upgrade_building("VillageSite1")
	gs.upgrade_building("VillageSite1")
	await wait(1.5)
	for spot in plot.spots:
		if spot.stage == 0:
			spot.plant(&"marigold")
		spot.water = 0.0
	site.building_scene.pulse()
	await wait(0.2)
	await shot("v10_farm_sprinkler_lv3")
	await look_at(plot.global_position + Vector2(-130, 20))
	for spot in plot.spots:
		spot.water = 0.0
	site.building_scene.pulse()
	await wait(0.3)
	await shot("v10_farm_nozzle")
	site.take_damage(99999)
	await look_at(site.global_position + Vector2(70, 14))
	await wait(1.8)
	await shot("v10_farm_sprinkler_ruin")
	gs.can_limit_override = -1
	quit()
