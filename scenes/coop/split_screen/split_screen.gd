class_name SplitScreen
extends CanvasLayer
## v0.9 [VS]: the two-player split screen (left = player 1, right = player 2).
##
## How it works (decision: docs/swarm/v09-vs.md "Camera"):
## - Player 1's half is the ROOT viewport itself: player 1's Camera2D is shifted right
##   by a quarter screen (camera.position.x) so the player sits in the middle of the
##   left half, and its right limit is pushed out by half a screen (the covered half
##   may show beyond the world). Everything that reads the root camera keeps working
##   for player 1: mouse aim, the sky layer, ScreenFx sun rays, Fx.shake, the gun kick.
## - Player 2's half is a SubViewport that shares the root's World2D (the same world,
##   lights and night CanvasModulate), with its own Camera2D following player 2's
##   character (`target`: the Buddy, or the Neighbor in versus) inside that
##   character's area (rooms are far east in the same world), and its own sky layer
##   (CanvasLayer -1 inside the SubViewport, Atmosphere's sky shader). It has its own
##   World3D, so the root's grading WorldEnvironment (ScreenFx, canvas layers <= 2)
##   grades the composite ONCE; this layer is 1, below ScreenFx's vignette (2) and
##   the HUD (3+).
## - The SubViewport renders at the window's pixel size (size_2d_override = half the
##   canvas), so the right half is as sharp as the left on any resolution.
## - The night tint is one per canvas: when player 2 is outdoors and player 1 in a
##   room (or the other way round), split_view.gdshader corrects player 2's half by
##   the tint ratio (below the sky line).
## - Screen shake: player 2's camera copies the trauma of player 1's ShakeCamera.
## Free it (or call release()) to go back to one camera.

const VIEW_SHADER := preload("res://scenes/coop/split_screen/split_view.gdshader")
## Like ShakeCamera (its numbers), applied to player 2's camera from player 1's trauma.
const SHAKE_OFFSET := Vector2(10, 7)
## Player 2's camera snaps (no smoothing) after a jump longer than this (door, respawn).
const SNAP_DISTANCE := 320.0

## Player 2's character.
var target: Node2D = null
## Player 1 (the "player" node; its Camera2D is the root camera).
var player: Node2D = null

var viewport: SubViewport
var camera: Camera2D
var _view: TextureRect
var _view_mat: ShaderMaterial
var _seam: ColorRect
var _sky_layer: CanvasLayer
var _sky: ColorRect
var _sky_mat: ShaderMaterial
var _p1_camera: Camera2D
var _p1_base_position: Vector2
var _last_target_pos: Vector2 = Vector2.INF
var _canvas_size: Vector2 = Vector2.ZERO
var _noise_t: float = 0.0
var _released: bool = false


## Call before add_child().
func setup(p_player: Node2D, p_target: Node2D) -> void:
	player = p_player
	target = p_target


func _ready() -> void:
	name = "SplitScreen"
	layer = 1
	_build_view()
	_hook_player_camera()
	_resize()
	_snap_camera()
	_process(0.0)


func _exit_tree() -> void:
	release()


func _build_view() -> void:
	var root := get_tree().root
	viewport = SubViewport.new()
	viewport.name = "P2View"
	viewport.world_2d = root.world_2d
	viewport.own_world_3d = true
	viewport.transparent_bg = false
	viewport.handle_input_locally = false
	viewport.gui_disable_input = true
	viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	viewport.canvas_item_default_texture_filter = root.canvas_item_default_texture_filter
	viewport.canvas_item_default_texture_repeat = root.canvas_item_default_texture_repeat
	viewport.snap_2d_transforms_to_pixel = root.snap_2d_transforms_to_pixel
	viewport.snap_2d_vertices_to_pixel = root.snap_2d_vertices_to_pixel
	viewport.msaa_2d = root.msaa_2d
	viewport.use_hdr_2d = root.use_hdr_2d
	viewport.size_2d_override_stretch = true
	add_child(viewport)

	camera = Camera2D.new()
	camera.name = "P2Camera"
	camera.zoom = Vector2.ONE * GameConfig.CAMERA_ZOOM
	camera.position_smoothing_enabled = true
	camera.position_smoothing_speed = GameConfig.CAMERA_SMOOTHING_SPEED
	camera.ignore_rotation = false
	viewport.add_child(camera)
	camera.make_current()

	_sky_layer = CanvasLayer.new()
	_sky_layer.name = "P2Sky"
	_sky_layer.layer = -1
	viewport.add_child(_sky_layer)
	_sky = ColorRect.new()
	_sky.name = "Sky"
	_sky.set_anchors_preset(Control.PRESET_FULL_RECT)
	_sky.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_sky_mat = Atmosphere.make_sky_material(0.0, 0.0)
	_sky.material = _sky_mat
	_sky_layer.add_child(_sky)

	_view = TextureRect.new()
	_view.name = "P2Half"
	_view.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_view.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_view.stretch_mode = TextureRect.STRETCH_SCALE
	_view.anchor_left = 0.5
	_view.anchor_right = 1.0
	_view.anchor_bottom = 1.0
	_view.texture = viewport.get_texture()
	_view_mat = ShaderMaterial.new()
	_view_mat.shader = VIEW_SHADER
	_view.material = _view_mat
	add_child(_view)

	_seam = ColorRect.new()
	_seam.name = "Seam"
	_seam.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_seam.color = GameConfig.SPLIT_SEAM_COLOR
	_seam.anchor_left = 0.5
	_seam.anchor_right = 0.5
	_seam.anchor_bottom = 1.0
	_seam.offset_left = -GameConfig.SPLIT_SEAM_PX * 0.5
	_seam.offset_right = GameConfig.SPLIT_SEAM_PX * 0.5
	add_child(_seam)


func _hook_player_camera() -> void:
	_p1_camera = player.get_node_or_null(^"Camera2D") as Camera2D if is_instance_valid(player) else null
	if _p1_camera:
		_p1_base_position = _p1_camera.position


## Back to one camera: player 1's camera centred and limited to its area again.
func release() -> void:
	if _released:
		return
	_released = true
	if is_instance_valid(_p1_camera):
		_p1_camera.position = _p1_base_position
		_p1_camera.limit_right = int(_area_bounds(player).end.x)


func is_active() -> bool:
	return not _released


func get_view_rect() -> Rect2:
	return _view.get_global_rect() if _view else Rect2()


func _process(delta: float) -> void:
	if _released:
		return
	_resize()
	_follow_player_one()
	if not is_instance_valid(target):
		return
	_follow_target()
	_shake(delta)
	_update_sky()
	_update_tint()


func _resize() -> void:
	var root := get_tree().root
	var canvas := root.get_visible_rect().size
	if canvas == _canvas_size or canvas.x <= 0.0:
		return
	_canvas_size = canvas
	var pixels := Vector2(root.size)
	var px_scale := pixels.x / canvas.x if canvas.x > 0.0 else 1.0
	var half := Vector2(floorf(canvas.x * 0.5), canvas.y)
	viewport.size_2d_override = Vector2i(half)
	viewport.size = Vector2i(maxi(2, ceili(half.x * px_scale)), maxi(2, ceili(half.y * px_scale)))


## Player 1 in the middle of the left half; the covered right half may look past
## the area's right edge so the player can still reach it.
func _follow_player_one() -> void:
	if not is_instance_valid(_p1_camera):
		return
	var zoom := _p1_camera.zoom.x if _p1_camera.zoom.x > 0.0 else 1.0
	var quarter := _canvas_size.x * 0.25 / zoom
	_p1_camera.position = _p1_base_position + Vector2(quarter, 0.0)
	var bounds := _area_bounds(player)
	_p1_camera.limit_right = int(bounds.end.x + quarter * 2.0)


func _follow_target() -> void:
	var bounds := _area_bounds(target)
	camera.limit_left = int(bounds.position.x)
	camera.limit_top = int(bounds.position.y)
	camera.limit_right = int(bounds.end.x)
	camera.limit_bottom = int(bounds.end.y)
	var want := target.global_position + Vector2(0, -40)
	camera.global_position = want
	if _last_target_pos == Vector2.INF or _last_target_pos.distance_to(want) > SNAP_DISTANCE:
		camera.reset_smoothing()
	_last_target_pos = want


## Player 2's camera jumps to its character (no smoothing): doors, respawns.
func snap() -> void:
	_snap_camera()


func _snap_camera() -> void:
	if is_instance_valid(target):
		_follow_target()
		camera.reset_smoothing()


## Player 2's camera shakes with player 1's (same trauma, same feel).
func _shake(delta: float) -> void:
	var trauma := 0.0
	if is_instance_valid(_p1_camera) and "trauma" in _p1_camera:
		trauma = float(_p1_camera.get("trauma"))
	if trauma <= 0.0:
		camera.offset = Vector2.ZERO
		camera.rotation = 0.0
		return
	_noise_t += delta * 40.0
	var s := trauma * trauma
	camera.offset = Vector2(sin(_noise_t * 1.1 + 1.7) * SHAKE_OFFSET.x, cos(_noise_t * 1.37 + 0.6) * SHAKE_OFFSET.y) * s
	camera.rotation = sin(_noise_t * 0.9) * ShakeCamera.MAX_ROLL * s


## Player 2's sky (Atmosphere's shader, fed from player 2's camera).
func _update_sky() -> void:
	var outdoors := _interior_of(target) == null
	var inv := viewport.get_canvas_transform().affine_inverse()
	var top_left := inv * Vector2.ZERO
	var cam := Rect2(top_left, inv * viewport.get_visible_rect().size - top_left)
	var frac := clampf((Atmosphere.SKY_BOTTOM_Y - cam.position.y) / maxf(cam.size.y, 1.0), 0.0, 1.0)
	_sky_layer.visible = outdoors and frac > 0.0
	_view_mat.set_shader_parameter("sky_v", frac if _sky_layer.visible else 0.0)
	if not _sky_layer.visible:
		return
	_sky.anchor_bottom = frac
	_sky.offset_bottom = 0.0
	var cols := Atmosphere.sky_colors()
	_sky_mat.set_shader_parameter("cam_rect", Vector4(cam.position.x, cam.position.y, cam.size.x, cam.size.y))
	_sky_mat.set_shader_parameter("darkness", WorldMood.darkness())
	_sky_mat.set_shader_parameter("sunset", WorldMood.sunset())
	_sky_mat.set_shader_parameter("blood", WorldMood.blood())
	_sky_mat.set_shader_parameter("sky_top", cols[0])
	_sky_mat.set_shader_parameter("sky_mid", cols[1])
	_sky_mat.set_shader_parameter("sky_hor", cols[2])
	_sky_mat.set_shader_parameter("sun_pos", WorldMood.sun_position(cam))
	_sky_mat.set_shader_parameter("moon_pos", WorldMood.moon_position(cam))
	_sky_mat.set_shader_parameter("sun_color", Color(1.0, 0.95, 0.82).lerp(Color(1.0, 0.6, 0.3), WorldMood.sunset()))


## One night tint for both halves (Main sets it for player 1's area): correct
## player 2's half when player 2 is somewhere else (outdoors vs a room).
func _update_tint() -> void:
	var canvas := NightGlow.canvas_tint(self)
	var want := GameConfig.INTERIOR_TINT if _interior_of(target) != null else WorldMood.tint()
	var f := Vector3(want.r / maxf(canvas.r, 0.05), want.g / maxf(canvas.g, 0.05), want.b / maxf(canvas.b, 0.05))
	_view_mat.set_shader_parameter("factor", f)


## The tint correction player 2's half gets right now (1, 1, 1 = none). Tests.
func get_tint_factor() -> Vector3:
	return _view_mat.get_shader_parameter("factor") as Vector3


func _interior_of(node: Node) -> Interior:
	if not is_instance_valid(node) or not ("current_interior" in node):
		return null
	return node.get("current_interior") as Interior


func _area_bounds(node: Node) -> Rect2:
	var room := _interior_of(node)
	return room.get_bounds() if room else GameConfig.WORLD_RECT
