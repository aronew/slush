class_name TouchControls
extends Control
## Thumbs on glass: a stick wherever the left thumb lands, POP and GRAB under the
## right one. Stays out of sight until the screen is first touched.

const CORAL := Color(0.96, 0.38, 0.26)
const BONE := Color(0.94, 0.92, 0.88)
const INK := Color(0.075, 0.08, 0.09, 0.62)
const REACH := 120.0

signal again_pressed
signal places_pressed

## What the thumbs are asking for, in the same terms as the two sticks.
var steer := Vector2.ZERO
var trick := Vector2.ZERO
var pop := false
var grab := false
var used := false

## Whether anybody has touched a screen since the game started.
static var seen := false

var _bold: Font = preload("res://fonts/BarlowCondensed-BoldItalic.woff2")
## Which finger holds which control, and where it came down.
var _held := {}
var _from := {}
var _at := {}


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	used = seen
	visible = used


func _input(event: InputEvent) -> void:
	if event is InputEventScreenTouch:
		var touch := event as InputEventScreenTouch
		if touch.pressed:
			seen = true
			used = true
			visible = true
			_press(touch.index, touch.position)
		else:
			_held.erase(touch.index)
			_read()
	elif event is InputEventScreenDrag:
		var drag := event as InputEventScreenDrag
		if _held.has(drag.index):
			_at[drag.index] = drag.position
			_read()


func _press(finger: int, at: Vector2) -> void:
	var what := control_at(at)
	if what == "again":
		again_pressed.emit()
	elif what == "places":
		places_pressed.emit()
	elif what != "" and what not in _held.values():
		_held[finger] = what
		_from[finger] = at
		_at[finger] = at
		_read()


## Generous edges: nobody looks at their thumbs.
func control_at(at: Vector2) -> String:
	for what: String in ["again", "places"]:
		if _button(what).grow(14.0).has_point(at):
			return what
	if at.distance_to(_pop_spot()) < 190.0:
		return "pop"
	if at.distance_to(_grab_spot()) < 150.0:
		return "grab"
	return "stick" if at.x < size.x * 0.5 and at.y > size.y * 0.2 else ""


func _read() -> void:
	steer = Vector2.ZERO
	trick = Vector2.ZERO
	pop = false
	grab = false
	for finger: int in _held:
		var pull := (((_at[finger] as Vector2) - (_from[finger] as Vector2)) / REACH).limit_length(1.0)
		match _held[finger]:
			"stick":
				steer = pull
			"pop":
				pop = true
				# Only a clear slide flips: a thumb never holds quite still.
				if pull.length() > 0.55:
					trick = pull
			"grab":
				grab = true
				if pull.length() > 0.35:
					trick = pull
	queue_redraw()


func _pop_spot() -> Vector2:
	return size - Vector2(230.0, 220.0)


func _grab_spot() -> Vector2:
	return size - Vector2(500.0, 150.0)


func _button(what: String) -> Rect2:
	return Rect2(330.0 if what == "again" else 520.0, 34.0, 170.0, 62.0)


func _draw() -> void:
	_pad(_pop_spot(), 128.0, "POP", pop, 58)
	_pad(_grab_spot(), 92.0, "GRAB", grab, 38)
	for what: String in ["again", "places"]:
		var r := _button(what)
		draw_colored_polygon(PackedVector2Array([r.position + Vector2(14, 0), Vector2(r.end.x + 14, r.position.y), r.end, Vector2(r.position.x, r.end.y)]), INK)
		_word(r.get_center() + Vector2(6, 0), what.to_upper(), 34, BONE)
	for finger: int in _held:
		if _held[finger] == "stick":
			draw_circle(_from[finger], REACH, Color(INK, 0.35))
			draw_arc(_from[finger], REACH, 0.0, TAU, 48, Color(BONE, 0.5), 4.0, true)
			draw_circle((_from[finger] as Vector2) + steer * REACH, 46.0, Color(BONE, 0.85))


func _pad(at: Vector2, radius: float, text: String, down: bool, tall: int) -> void:
	draw_circle(at, radius, Color(CORAL, 0.92) if down else INK)
	draw_arc(at, radius, 0.0, TAU, 56, Color(BONE, 0.75), 4.0, true)
	_word(at, text, tall, Color(0.075, 0.08, 0.09) if down else BONE)


func _word(middle: Vector2, text: String, tall: int, colour: Color) -> void:
	var w := _bold.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, tall).x
	draw_string(_bold, middle + Vector2(-w * 0.5, tall * 0.34), text, HORIZONTAL_ALIGNMENT_LEFT, -1, tall, colour)
