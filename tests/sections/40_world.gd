extends RefCounted
## v0.6 [A4 WORLD]: terrain (splat-mask ground shader), grass mesh, sky by time
## of day, sky hidden indoors, colour grading.
## (No class names that use autoloads: scripts are loaded as resources.)

const TERRAIN := "res://scenes/world/atmosphere/terrain.gd"
const MOOD := "res://scenes/world/atmosphere/world_mood.gd"


func run(t) -> void:
	await t.new_game()
	var tm: Node = t.root.get_node("TimeManager")
	var main: Node = t.current_scene
	var overworld: Node = main.get_node("Overworld")

	# --- Terrain ------------------------------------------------------------
	var terrain = overworld.get_node_or_null("Terrain")
	t.check(terrain != null and terrain.is_in_group("terrain"), "terrain node exists")
	var mat = terrain.material if terrain else null
	t.check(mat is ShaderMaterial and mat.shader != null, "terrain has its shader")
	t.check(mat != null and mat.get_shader_parameter("grass_tex") is Texture2D
		and mat.get_shader_parameter("dirt_tex") is Texture2D, "terrain textures set")
	t.check(terrain != null and terrain.texture != null and terrain.texture.get_width() == 1680,
		"terrain draws the splat mask")
	t.check(overworld.get_node_or_null("Background") == null, "sketch background no longer drawn")
	var T = load(TERRAIN)
	t.check(T.sample(Vector2(1500, 940)).r > 0.9, "mask: road east of the village")
	t.check(not T.is_open_grass(Vector2(400, 880)), "mask: the road is not meadow")
	t.check(T.is_open_grass(Vector2(1000, 500)), "mask: open meadow")
	t.check(not T.is_open_grass(Vector2(300, 340)), "mask: the horizon is not meadow")
	var plot: Node2D = overworld.get_node("Ground/RedFarmPlot")
	t.check(T.sample(plot.global_position + Vector2(0, -40)).b > 0.5, "mask: packed soil under a farm plot")

	# --- Grass --------------------------------------------------------------
	var grass = overworld.get_node_or_null("GrassField")
	t.check(grass != null and grass.mesh != null, "grass mesh built")
	t.check(grass != null and grass.get_vertex_count() > 50000, "grass is dense (one mesh)")

	# --- Sky / time of day ----------------------------------------------------
	var atmo = overworld.get_node("Atmosphere")
	await t.wait_frames(2)
	t.check(atmo.is_sky_visible(), "sky drawn outdoors")
	var sky = atmo.get_sky_material()
	t.check(float(sky.get_shader_parameter("darkness")) < 0.05, "sky bright by day")
	var title_sky: ShaderMaterial = atmo.make_sky_material()
	t.check(title_sky.shader == sky.shader and title_sky.get_shader_parameter("cloud_tex") != null,
		"ready-made sky material for other screens")
	var M = load(MOOD)
	var day_tint: Color = M.tint()
	tm.time_left = 0.01
	await t.wait_frames(5)  # dusk ends -> night
	tm.running = false
	tm.time_left = 40.0
	await t.wait_frames(3)
	t.check(tm.is_night(), "(it is night)")
	t.check(float(sky.get_shader_parameter("darkness")) > 0.95, "sky dark at night")
	t.check(float(mat.get_shader_parameter("darkness")) > 0.95, "ground knows it is night")
	var night_tint: Color = M.tint()
	t.check(night_tint.b > night_tint.r and night_tint.v < day_tint.v, "moonlit blue night tint")
	var tint_node: CanvasModulate = main.get_node("NightTint")
	t.check(tint_node.color.is_equal_approx(night_tint), "world tinted for the night")
	var fx = main.get_node("ScreenFx")
	var env: Environment = fx.get_grading_environment()
	t.check(env != null and env.adjustment_enabled and env.glow_enabled, "colour grading + glow on")
	tm.running = true

	# --- Indoors --------------------------------------------------------------
	var player = t.get_first_node_in_group("player")
	var room = overworld.get_node("YSort/RedHouseInterior")
	player.enter_area(room, room.get_bounds().get_center())
	await t.wait_frames(3)
	t.check(not atmo.is_sky_visible(), "indoors hides the sky")
	player.enter_area(null, overworld.get_node("Markers/RedHouseOutside").global_position)
	await t.wait_frames(3)
	t.check(atmo.is_sky_visible(), "sky back outdoors")
