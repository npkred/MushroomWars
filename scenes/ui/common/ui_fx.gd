class_name UiFx
extends Control
## Menu juice layer: a full-screen, click-through Control drawn on top of a
## menu. Flying coins (pay / earn), sparkle bursts, rings, confetti and
## floating texts, all drawn here (no nodes per particle). Real-time: works
## while the tree is paused (menus set process_mode ALWAYS).

const COIN := preload("res://assets/sprites/ui/hd/coin.png")
const WOOD := preload("res://assets/sprites/ui/hd/wood.png")
const TWINKLE := preload("res://assets/sprites/fx/twinkle.png")
const TITLE_FONT := preload("res://assets/fonts/LilitaOne-Regular.woff2")
const CONFETTI := [Color(1, 0.35, 0.35), Color(1, 0.82, 0.3), Color(0.45, 0.85, 0.35), Color(0.35, 0.6, 1), Color(0.85, 0.5, 1)]

## Particles: Dictionaries {kind, pos, vel, t, life, ...}.
var _parts: Array[Dictionary] = []
## Called when a flying coin lands (for "count up" ticks).


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	process_mode = Node.PROCESS_MODE_ALWAYS


func clear() -> void:
	_parts.clear()
	queue_redraw()


func is_busy() -> bool:
	return not _parts.is_empty()


## `count` coins (or wood logs) fly from `from` to `to` in arcs, one after another.
## on_land(i) is called as each one arrives.
func fly(from: Vector2, to: Vector2, count: int, tex: Texture2D = COIN, on_land: Callable = Callable(), size: float = 40.0) -> void:
	for i in count:
		var mid := (from + to) / 2.0 + Vector2(randf_range(-160, 160), -randf_range(120, 260))
		_parts.append({"kind": &"fly", "a": from + Vector2(randf_range(-18, 18), randf_range(-12, 12)), "b": to,
			"c": mid, "t": -i * 0.045, "life": 0.55, "tex": tex, "size": size, "spin": randf_range(-6, 6),
			"land": on_land, "i": i})
	queue_redraw()


## Coins spill out of `at` and fall (a "coin shower" for buys/sells).
func spill(at: Vector2, count: int, tex: Texture2D = COIN, size: float = 34.0) -> void:
	for i in count:
		var a := randf_range(-PI * 0.95, -PI * 0.05)
		_parts.append({"kind": &"spill", "pos": at, "vel": Vector2.from_angle(a) * randf_range(260, 620),
			"t": 0.0, "life": randf_range(0.6, 0.95), "tex": tex, "size": size * randf_range(0.7, 1.1), "spin": randf_range(-9, 9)})
	queue_redraw()


## A starry sparkle burst + ring at `at`.
func burst(at: Vector2, color: Color = Color(1, 0.9, 0.5), count: int = 14, radius: float = 150.0) -> void:
	for i in count:
		var a := TAU * i / count + randf_range(-0.2, 0.2)
		_parts.append({"kind": &"spark", "pos": at, "vel": Vector2.from_angle(a) * randf_range(radius * 1.2, radius * 2.6),
			"t": 0.0, "life": randf_range(0.4, 0.7), "color": color, "size": randf_range(18, 34), "spin": randf_range(-8, 8)})
	ring(at, color, radius)


func ring(at: Vector2, color: Color, radius: float = 150.0) -> void:
	_parts.append({"kind": &"ring", "pos": at, "t": 0.0, "life": 0.45, "color": color, "size": radius})
	queue_redraw()


## Confetti raining down over `area`.
func confetti(area: Rect2, count: int = 90) -> void:
	for i in count:
		var p := Vector2(randf_range(area.position.x, area.end.x), area.position.y - randf_range(0, 200))
		_parts.append({"kind": &"confetti", "pos": p, "vel": Vector2(randf_range(-80, 80), randf_range(240, 520)),
			"t": -randf_range(0, 0.5), "life": randf_range(1.4, 2.4), "color": CONFETTI[i % CONFETTI.size()],
			"size": randf_range(9, 16), "spin": randf_range(-12, 12), "rot": randf() * TAU})
	queue_redraw()


## Text that pops up and floats away ("-40", "NOT ENOUGH COINS").
func float_text(at: Vector2, s: String, color: Color, font_size: int = 34) -> void:
	_parts.append({"kind": &"text", "pos": at, "t": 0.0, "life": 1.1, "color": color, "size": font_size, "text": tr(s)})
	queue_redraw()


func _process(delta: float) -> void:
	if _parts.is_empty():
		return
	var keep: Array[Dictionary] = []
	for p in _parts:
		p.t += delta
		if p.t < p.life:
			keep.append(p)
		elif p.kind == &"fly" and (p.land as Callable).is_valid():
			(p.land as Callable).call(p.i)
		match p.kind:
			&"spill":
				p.vel.y += 1500.0 * delta
				p.pos += p.vel * delta
			&"spark":
				p.vel *= pow(0.02, delta)
				p.pos += p.vel * delta
			&"confetti":
				if p.t > 0.0:
					p.pos += p.vel * delta
					p.pos.x += sin(p.t * 7.0 + p.size) * 60.0 * delta
					p.rot += p.spin * delta
	_parts = keep
	queue_redraw()


func _draw() -> void:
	for p in _parts:
		var k: float = clampf(p.t / p.life, 0.0, 1.0)
		match p.kind:
			&"fly":
				if p.t < 0.0:
					continue
				var e := ease(k, 0.6)
				var a: Vector2 = p.a
				var pos: Vector2 = a.lerp(p.c, e).lerp((p.c as Vector2).lerp(p.b, e), e)
				var s: float = p.size * (1.0 + 0.3 * sin(k * PI))
				draw_set_transform(pos, p.spin * p.t, Vector2(absf(cos(p.t * 10.0)) * 0.6 + 0.4, 1.0))
				draw_texture_rect(p.tex, Rect2(Vector2(-s, -s) / 2.0, Vector2(s, s)), false)
			&"spill":
				var s2: float = p.size
				draw_set_transform(p.pos, p.spin * p.t, Vector2(absf(cos(p.t * 9.0)) * 0.6 + 0.4, 1.0))
				draw_texture_rect(p.tex, Rect2(Vector2(-s2, -s2) / 2.0, Vector2(s2, s2)), false, Color(1, 1, 1, 1.0 - k * k))
			&"spark":
				var s3: float = p.size * (1.0 - k * 0.6)
				draw_set_transform(p.pos, p.spin * p.t, Vector2.ONE)
				draw_texture_rect(TWINKLE, Rect2(Vector2(-s3, -s3) / 2.0, Vector2(s3, s3)), false, Color(p.color, 1.0 - k))
			&"ring":
				draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
				draw_arc(p.pos, p.size * ease(k, 0.4), 0.0, TAU, 48, Color(p.color, (1.0 - k) * 0.9), 10.0 * (1.0 - k) + 2.0, true)
			&"confetti":
				if p.t < 0.0:
					continue
				draw_set_transform(p.pos, p.rot, Vector2(absf(cos(p.t * 6.0 + p.size)), 1.0))
				var s4: float = p.size
				draw_rect(Rect2(Vector2(-s4 / 2.0, -s4 / 4.0), Vector2(s4, s4 / 2.0)), Color(p.color, 1.0 - maxf(0.0, k - 0.7) / 0.3))
			&"text":
				var rise: float = -90.0 * ease(k, 0.5)
				var pop: float = 1.0 + 0.4 * maxf(0.0, 1.0 - k * 6.0)
				draw_set_transform(p.pos + Vector2(0, rise), 0.0, Vector2(pop, pop))
				var w := TITLE_FONT.get_string_size(p.text, HORIZONTAL_ALIGNMENT_LEFT, -1, p.size).x
				var col: Color = p.color
				col.a = 1.0 - maxf(0.0, k - 0.6) / 0.4
				draw_string_outline(TITLE_FONT, Vector2(-w / 2.0, 0), p.text, HORIZONTAL_ALIGNMENT_LEFT, -1, p.size, 10, Color(0.07, 0.04, 0.03, col.a))
				draw_string(TITLE_FONT, Vector2(-w / 2.0, 0), p.text, HORIZONTAL_ALIGNMENT_LEFT, -1, p.size, col)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
