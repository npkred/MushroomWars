class_name WaterArc
extends Node2D
## v0.10 [FARM] A little arc of water drops flying from a sprinkler nozzle to a plant.
## It sits at the landing point (so it y-sorts like the plant), draws a short stream of
## drops along a parabola, calls `on_land` when the head arrives, splashes and frees
## itself. Runs on _process: it waits while the game is paused.

const DROPS := 6
const DROP_GAP := 0.07
const COLOR := Color(0.45, 0.75, 1.0)

var _from: Vector2
var _sec: float = 0.5
var _height: float = 30.0
var _t: float = 0.0
var _landed: bool = false
var _on_land: Callable


## Starts an arc from `from` to `to` (world px) under `parent`. `on_land` runs once, when
## the water arrives.
static func spawn(parent: Node, from: Vector2, to: Vector2, sec: float, on_land: Callable = Callable()) -> WaterArc:
	var arc := WaterArc.new()
	arc._sec = maxf(0.05, sec)
	arc._on_land = on_land
	arc._height = clampf(from.distance_to(to) * 0.3, 14.0, 70.0)
	parent.add_child(arc)
	arc.global_position = to
	arc._from = from - to
	return arc


func _process(delta: float) -> void:
	_t += delta / _sec
	if _t >= 1.0 and not _landed:
		_landed = true
		if _on_land.is_valid():
			_on_land.call()
		Fx.burst(get_parent(), global_position + Vector2(0, -6), &"water", Color.WHITE, 0.5)
	if _t >= 1.0 + DROPS * DROP_GAP:
		queue_free()
		return
	queue_redraw()


## Point of the arc at `t` (0 = the nozzle, 1 = the plant), in local px.
func point_at(t: float) -> Vector2:
	var p := _from.lerp(Vector2.ZERO, t)
	p.y -= _height * 4.0 * t * (1.0 - t)
	return p


func _draw() -> void:
	for i in DROPS:
		var t := _t - i * DROP_GAP
		if t <= 0.0 or t >= 1.0:
			continue
		var p := point_at(t)
		var r := 2.6 - i * 0.25
		draw_circle(p, r + 1.0, Color(0.05, 0.12, 0.25, 0.55))
		draw_circle(p, r, COLOR.lerp(Color.WHITE, 0.25 if i == 0 else 0.0))
