class_name TuningPanel
extends PanelContainer
## Live sliders for every value in RideTuning. Tab opens and closes it.

signal noted(text: String)

const PROJECT_PATH := "res://tuning/ride_tuning.tres"
const PLAYER_PATH := "user://ride_tuning.tres"

@export var board: BoardBody

var _rows := {}
var _defaults := RideTuning.new()
var _readout := Label.new()
## Slider values that match no preset, kept so that comparing never loses them.
var _yours: RideTuning


## The saved tuning, or the defaults if nothing has been saved.
static func load_tuning() -> RideTuning:
	for path: String in [PLAYER_PATH, PROJECT_PATH]:
		if path == PLAYER_PATH and OS.has_feature("editor"):
			continue
		if ResourceLoader.exists(path):
			var saved := load(path) as RideTuning
			if saved:
				return saved.duplicate() as RideTuning
	return RideTuning.new()


func _ready() -> void:
	visible = false
	var ink := StyleBoxFlat.new()
	ink.bg_color = Color(0.075, 0.08, 0.09, 0.90)
	ink.set_content_margin_all(18)
	add_theme_stylebox_override(&"panel", ink)
	set_anchors_and_offsets_preset(Control.PRESET_RIGHT_WIDE)
	offset_left = -560
	offset_top = 90
	offset_bottom = -30
	offset_right = -30

	var column := VBoxContainer.new()
	column.add_theme_constant_override(&"separation", 10)
	add_child(column)
	_readout.add_theme_font_size_override(&"font_size", 18)
	column.add_child(_readout)
	var buttons := HBoxContainer.new()
	column.add_child(buttons)
	_button(buttons, "Save", _save)
	_button(buttons, "Reset all", _reset_all)
	_button(buttons, "Next feel", step_preset.bind(1))
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	column.add_child(scroll)
	var list := VBoxContainer.new()
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(list)

	for p in board.tuning.get_property_list():
		if p.usage & PROPERTY_USAGE_GROUP and p.name != "Resource":
			var title := Label.new()
			title.text = str(p.name).to_upper()
			title.add_theme_font_override(&"font", preload("res://fonts/BarlowCondensed-BoldItalic.woff2"))
			title.add_theme_font_size_override(&"font_size", 26)
			title.add_theme_color_override(&"font_color", Hud.CORAL)
			list.add_child(title)
		elif p.usage & PROPERTY_USAGE_SCRIPT_VARIABLE and p.type == TYPE_FLOAT:
			_add_row(list, p.name, str(p.hint_string).split(","))


## Swap to the next or previous feel without leaving the run.
func step_preset(step: int) -> void:
	var now := current_preset()
	if now == "YOURS":
		_yours = board.tuning.duplicate() as RideTuning
	var titles: Array = RideTuning.PRESETS.keys()
	if _yours:
		titles.append("YOURS")
	var title: String = titles[posmod(titles.find(now) + step, titles.size())]
	_apply(_yours if title == "YOURS" else RideTuning.preset(title))
	noted.emit("FEEL:  " + title)


func current_preset() -> String:
	for title: String in RideTuning.PRESETS:
		if board.tuning.matches(RideTuning.preset(title)):
			return title
	return "YOURS"


func toggle() -> void:
	visible = not visible
	if not visible:
		get_viewport().gui_release_focus()


func _process(_dt: float) -> void:
	if not visible:
		return
	var state: String = BoardBody.Mode.keys()[board.mode]
	_readout.text = "%s   %s   %.1f m/s   edge %.2f   side force %.1f\nair %.2f s   landing in %.2f s   spin %d   flip %d" % [
			current_preset(), state, board.speed(), board.edge, board.side_force, board.air_time,
			maxf(board.time_to_land, 0.0), roundi(board.spin_total), roundi(board.flip_total)]


func _add_row(list: VBoxContainer, property: String, limits: PackedStringArray) -> void:
	var row := HBoxContainer.new()
	list.add_child(row)
	var label := Label.new()
	label.text = property.capitalize()
	label.custom_minimum_size.x = 170
	label.add_theme_font_size_override(&"font_size", 17)
	row.add_child(label)
	var slider := HSlider.new()
	slider.min_value = float(limits[0])
	slider.max_value = float(limits[1])
	slider.step = float(limits[2]) if limits.size() > 2 else 0.01
	slider.value = board.tuning.get(property)
	slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	slider.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	# Arrow keys do tricks, so the sliders only take the mouse.
	slider.focus_mode = Control.FOCUS_NONE
	row.add_child(slider)
	var number := Label.new()
	number.custom_minimum_size.x = 70
	number.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	number.add_theme_font_size_override(&"font_size", 17)
	row.add_child(number)
	_rows[property] = [slider, number]
	slider.value_changed.connect(func(v: float) -> void:
		board.tuning.set(property, v)
		_show_number(property))
	_show_number(property)


func _show_number(property: String) -> void:
	var value: float = board.tuning.get(property)
	var number: Label = _rows[property][1]
	number.text = String.num(value, 4)
	var changed := not is_equal_approx(value, _defaults.get(property))
	number.add_theme_color_override(&"font_color", Hud.CORAL if changed else Hud.BONE)


func _button(parent: Node, text: String, action: Callable) -> void:
	var b := Button.new()
	b.text = text
	b.focus_mode = Control.FOCUS_NONE
	b.pressed.connect(action)
	parent.add_child(b)


func _save() -> void:
	# From the editor this writes into the project, so it can be committed.
	var path := PROJECT_PATH if OS.has_feature("editor") else PLAYER_PATH
	var error := ResourceSaver.save(board.tuning, path)
	noted.emit("TUNING SAVED" if error == OK else "COULD NOT SAVE: %s" % error_string(error))


func _reset_all() -> void:
	_apply(_defaults)


func _apply(from: RideTuning) -> void:
	for property: String in _rows:
		var value: float = from.get(property)
		board.tuning.set(property, value)
		(_rows[property][0] as HSlider).set_value_no_signal(value)
		_show_number(property)
