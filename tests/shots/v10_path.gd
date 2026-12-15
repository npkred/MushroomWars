extends SceneTree
## Screenshots of the v0.10 PATH stream: the Nav grid drawn over the world (red = solid
## cells, orange = breakable blockers) with a few paths (lines), and the tiled ground by
## night with every lot lit. Needs a display:
##   xvfb-run -a -s "-screen 0 1920x1080x24" godot --rendering-driver opengl3 --fixed-fps 30 \
##       --path . -s res://tests/shots/v10_path.gd -- <output_folder>
## Same autoload caveat as smoke_test.gd: no class names that use autoloads.

const BUILD := [
	["VillageSite1", &"farmhand_hut"], ["VillageSite2", &"woodcutter_hut"], ["VillageSite3", &"guard_hut"],
	["VillageSite4", &"mushroom_home"], ["VillageSite5", &"market_stall"], ["VillageSite6", &"mushroom_home"],
	["VillageSite7", &"guard_hut"], ["VillageSite8", &"armory"],
	["DefenseSite1", &"barricade"], ["DefenseSite2", &"barricade"], ["DefenseSite3", &"spore_turret"],
	["DefenseSite4", &"barricade"],
]
## Paths to draw: from, to, colour.
const PATHS := [
	[Vector2(1155, 736), Vector2(462, 850), Color(0.3, 0.6, 1.0)],     # the neighbor: home -> red house
	[Vector2(1880, 700), Vector2(-720, 700), Color(1.0, 0.3, 0.9)],    # a raider: east edge -> the village
	[Vector2(1880, 560), Vector2(402, 740), Color(1.0, 1.0, 0.3)],     # a raider: behind the red house
	[Vector2(-960, 880), Vector2(-1080, 510), Color(0.3, 1.0, 0.5)],   # a helper through the village
	[Vector2(700, 760), Vector2(700, 640), Color(1.0, 1.0, 1.0)],      # across the barricades
]

var out_dir := "user://shots_v10_path"
var _cam: Camera2D


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		out_dir = args[0]
	DirAccess.make_dir_recursive_absolute(out_dir)
	_run.call_deferred()


func frames(n: int) -> void:
	for i in n:
		await process_frame


func shot(name: String, center: Vector2, zoom: float) -> void:
	if _cam == null:
		_cam = Camera2D.new()
		current_scene.add_child(_cam)
	_cam.global_position = center
	_cam.zoom = Vector2.ONE * zoom
	_cam.make_current()
	await frames(12)
	root.get_texture().get_image().save_png(out_dir.path_join(name + ".png"))
	print("saved ", name)


## The grid and the paths as plain nodes (rows of cells merged into bars).
func draw_nav(nav: Node) -> Node2D:
	var layer := Node2D.new()
	layer.z_index = 500
	current_scene.add_child(layer)
	var grid: Dictionary = nav.debug_grid()
	var size: Vector2i = grid.size
	var cells: PackedByteArray = grid.cells
	var cell: float = grid.cell
	for y in size.y:
		var x := 0
		while x < size.x:
			var value := cells[y * size.x + x]
			var start := x
			while x < size.x and cells[y * size.x + x] == value:
				x += 1
			if value == 0:
				continue
			var bar := ColorRect.new()
			bar.color = Color(1.0, 0.15, 0.1, 0.5) if value == 1 else Color(1.0, 0.65, 0.0, 0.6)
			bar.position = grid.origin + Vector2(start, y) * cell
			bar.size = Vector2((x - start) * cell, cell)
			layer.add_child(bar)
	var frame := Line2D.new()
	frame.width = 2.0
	frame.default_color = Color(1, 1, 1, 0.7)
	var area := Rect2(grid.origin, Vector2(size) * cell)
	frame.points = PackedVector2Array([area.position, Vector2(area.end.x, area.position.y), area.end,
		Vector2(area.position.x, area.end.y), area.position])
	layer.add_child(frame)
	for p in PATHS:
		var line := Line2D.new()
		line.width = 4.0
		line.default_color = p[2]
		var points := PackedVector2Array([p[0]])
		points.append_array(nav.find_path(p[0], p[1]))
		line.points = points
		layer.add_child(line)
		for end in [p[0], p[1]]:
			var dot := ColorRect.new()
			dot.color = p[2]
			dot.size = Vector2(14, 14)
			dot.position = end - Vector2(7, 7)
			layer.add_child(dot)
	return layer


func _run() -> void:
	var gs: Node = root.get_node("GameState")
	var tm: Node = root.get_node("TimeManager")
	root.size = Vector2i(1920, 1080)
	gs.reset()
	tm.reset()
	root.get_node("SaveManager").clear_pending()
	root.get_node("Arcade").paused = true
	root.get_node("Progress").paused = true
	change_scene_to_file("res://scenes/main/main.tscn")
	await frames(20)
	var player = get_first_node_in_group("player")
	player.frozen = true
	get_first_node_in_group("enemy").set_physics_process(false)
	for n in ["HUD", "ArcadeOverlay", "MetaOverlay", "RunBadge"]:
		var ui = current_scene.get_node_or_null(n)
		if ui:
			ui.visible = false
	gs.village_level = 5
	gs.coins = 1000000
	gs.wood = 100000
	for b in BUILD:
		gs.build(b[0], b[1])
	tm.running = false
	await frames(30)
	var nav: Node = root.get_node("Nav")
	var overlay := draw_nav(nav)
	await shot("v10_path_01_grid_whole_world", Vector2(240, 620), 0.57)
	await shot("v10_path_02_grid_east", Vector2(960, 640), 1.0)
	await shot("v10_path_03_grid_west", Vector2(-700, 640), 1.0)
	await shot("v10_path_04_grid_houses_2x", Vector2(560, 720), 2.0)
	overlay.queue_free()
	# The tiled ground at night with every lot lit (22 lights: more than one item can take).
	tm.advance_phase()
	tm.running = false
	await frames(150)
	await shot("v10_path_05_night_village_lights", Vector2(-900, 700), 1.0)
	await shot("v10_path_06_night_east_lights", Vector2(700, 700), 1.0)
	quit(0)
