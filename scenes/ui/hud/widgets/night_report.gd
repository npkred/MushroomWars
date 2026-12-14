class_name NightReport
extends PanelContainer
## The dawn summary after every night: "NIGHT 3 SURVIVED", up to three stars
## popping in (survived / house held / fought back), a few stats and the coins
## the stars paid. Doesn't pause the game; hides itself after a few seconds.

const STAR := preload("res://assets/sprites/ui/icons/star.png")
const COIN := preload("res://assets/sprites/ui/icons/coin.png")
const TITLE_FONT := preload("res://assets/fonts/LilitaOne-Regular.woff2")
const SHOW_SEC := 7.5
const APPEAR_DELAY_SEC := 0.8
const STAR_NAMES := ["Survived", "House held", "Fought back"]

var _content: VBoxContainer
var _tween: Tween


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	custom_minimum_size = Vector2(620, 0)
	_content = VBoxContainer.new()
	_content.add_theme_constant_override("separation", 12)
	add_child(_content)
	resized.connect(func() -> void: pivot_offset = size / 2.0)
	hide()


func show_report(report: Dictionary) -> void:
	for child in _content.get_children():
		child.queue_free()
	var blood: bool = report.get("blood_moon", false)
	var title := _label(("BLOOD MOON %d SURVIVED!" if blood else "NIGHT %d SURVIVED!") % int(report.night), 50, Color(1, 0.45, 0.4) if blood else Color(1, 0.9, 0.55))
	_content.add_child(title)

	var stars_row := HBoxContainer.new()
	stars_row.alignment = BoxContainer.ALIGNMENT_CENTER
	stars_row.add_theme_constant_override("separation", 30)
	_content.add_child(stars_row)
	var star_nodes: Array[Control] = []
	for i in 3:
		var earned: bool = report.stars[i]
		var col := VBoxContainer.new()
		col.alignment = BoxContainer.ALIGNMENT_CENTER
		var star := TextureRect.new()
		star.texture = STAR
		star.custom_minimum_size = Vector2(88, 88)
		star.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		star.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		star.pivot_offset = Vector2(44, 44)
		star.modulate = Color.WHITE if earned else Color(0.25, 0.22, 0.2, 0.9)
		star.scale = Vector2.ZERO if earned else Vector2.ONE
		col.add_child(star)
		col.add_child(_label(STAR_NAMES[i], 20, Color(1, 0.97, 0.9) if earned else Color(0.6, 0.56, 0.52)))
		stars_row.add_child(col)
		if earned:
			star_nodes.append(star)

	var stats := tr("Damage dealt %d   -   Knockouts %d   -   Best combo %d") % [report.damage, report.kos, report.best_combo]
	_content.add_child(_label(stats, 20, Color(0.9, 0.86, 0.8), false))
	if report.get("record_combo", false) and int(report.best_combo) >= 5:
		_content.add_child(_label("NEW BEST COMBO!", 22, Color(1, 0.6, 0.3)))

	var reward := HBoxContainer.new()
	reward.alignment = BoxContainer.ALIGNMENT_CENTER
	var coin := TextureRect.new()
	coin.texture = COIN
	coin.custom_minimum_size = Vector2(44, 44)
	coin.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	coin.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	reward.add_child(_label(tr("+%d coins") % report.coins, 40, Color(1, 0.88, 0.35)))
	reward.add_child(coin)
	_content.add_child(reward)

	show()
	modulate.a = 0.0
	scale = Vector2(0.6, 0.6)
	if _tween:
		_tween.kill()
	_tween = create_tween()
	# Let the dawn banner land first.
	_tween.tween_interval(APPEAR_DELAY_SEC)
	_tween.tween_property(self, "modulate:a", 1.0, 0.1)
	_tween.tween_property(self, "scale", Vector2.ONE, 0.35).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	for star in star_nodes:
		_tween.tween_interval(0.25)
		_tween.tween_callback(func() -> void: Audio.play(&"star", 0.0, 1.0 + 0.12 * star_nodes.find(star), 0.0))
		_tween.tween_property(star, "scale", Vector2(1.3, 1.3), 0.12).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		_tween.tween_property(star, "scale", Vector2.ONE, 0.1)
	_tween.tween_interval(SHOW_SEC)
	_tween.tween_property(self, "modulate:a", 0.0, 0.5)
	_tween.tween_callback(hide)


func _label(text: String, font_size: int, color: Color, title_font: bool = true) -> Label:
	var l := Label.new()
	l.text = text
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	if title_font:
		l.add_theme_font_override("font", TITLE_FONT)
	l.add_theme_font_size_override("font_size", font_size)
	l.add_theme_color_override("font_color", color)
	return l
