class_name GoalsPanel
extends PanelContainer
## "TODAY'S GOALS": the daily goals from Progress with a progress bar and the
## coin reward each. Finished goals get a check mark. Night goals show a moon.

const CHECK := preload("res://assets/sprites/ui/icons/check.png")
const MOON := preload("res://assets/sprites/ui/icons/moon.png")
const SUN := preload("res://assets/sprites/ui/icons/sun.png")
const COIN := preload("res://assets/sprites/ui/icons/coin.png")
const TITLE_FONT := preload("res://assets/fonts/LilitaOne-Regular.woff2")

var _rows: VBoxContainer
var _title: Label


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	custom_minimum_size = Vector2(440, 0)
	var box := StyleBoxFlat.new()
	box.bg_color = Color(0.12, 0.08, 0.06, 0.8)
	box.border_color = Color(0.04, 0.02, 0.02)
	box.set_border_width_all(3)
	box.set_corner_radius_all(16)
	box.content_margin_left = 16
	box.content_margin_right = 16
	box.content_margin_top = 10
	box.content_margin_bottom = 12
	add_theme_stylebox_override("panel", box)
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 6)
	add_child(vb)
	_title = Label.new()
	_title.text = "TODAY'S GOALS"
	_title.add_theme_font_override("font", TITLE_FONT)
	_title.add_theme_font_size_override("font_size", 22)
	_title.add_theme_color_override("font_color", Color(1, 0.84, 0.35))
	vb.add_child(_title)
	_rows = VBoxContainer.new()
	_rows.add_theme_constant_override("separation", 8)
	vb.add_child(_rows)


func set_goals(goals: Array, swept: bool) -> void:
	for child in _rows.get_children():
		child.queue_free()
	_title.text = "ALL GOALS DONE!" if swept else "TODAY'S GOALS"
	for goal in goals:
		_rows.add_child(_make_row(goal))


func _make_row(goal: Dictionary) -> Control:
	var done: bool = goal.done
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	var mark := TextureRect.new()
	mark.texture = CHECK if done else (MOON if goal.get("night", false) else SUN)
	mark.custom_minimum_size = Vector2(30, 30)
	mark.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	mark.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	mark.modulate = Color.WHITE if done else Color(1, 1, 1, 0.85)
	row.add_child(mark)
	var col := VBoxContainer.new()
	col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	col.add_theme_constant_override("separation", 2)
	row.add_child(col)
	var text := Label.new()
	var goal_text := GoalCatalog.display_text(goal)
	text.text = "%s  %d/%d" % [goal_text, goal.count, goal.target] if not done else goal_text
	text.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	text.add_theme_font_size_override("font_size", 19)
	text.add_theme_constant_override("outline_size", 5)
	text.add_theme_color_override("font_color", Color(0.6, 0.95, 0.55) if done else Color(1, 0.97, 0.9))
	col.add_child(text)
	var bar := ProgressBar.new()
	bar.custom_minimum_size = Vector2(0, 10)
	bar.show_percentage = false
	bar.max_value = goal.target
	bar.value = goal.count
	var fill := StyleBoxFlat.new()
	fill.bg_color = Color(0.5, 0.9, 0.4) if done else Color(1, 0.8, 0.3)
	fill.set_corner_radius_all(4)
	var bg := StyleBoxFlat.new()
	bg.bg_color = Color(0, 0, 0, 0.5)
	bg.set_corner_radius_all(4)
	bar.add_theme_stylebox_override("fill", fill)
	bar.add_theme_stylebox_override("background", bg)
	col.add_child(bar)
	var reward := HBoxContainer.new()
	reward.add_theme_constant_override("separation", 2)
	var coin := TextureRect.new()
	coin.texture = COIN
	coin.custom_minimum_size = Vector2(22, 22)
	coin.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	coin.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	var amount := Label.new()
	amount.text = "+%d" % goal.reward
	amount.add_theme_font_override("font", TITLE_FONT)
	amount.add_theme_font_size_override("font_size", 20)
	amount.add_theme_constant_override("outline_size", 5)
	amount.add_theme_color_override("font_color", Color(0.6, 0.6, 0.55) if done else Color(1, 0.88, 0.35))
	reward.add_child(amount)
	reward.add_child(coin)
	row.add_child(reward)
	return row
