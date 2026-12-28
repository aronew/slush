class_name Hud
extends Control
## Logo, trick plate, speed and controls, in the style of the mockups.

const CORAL := Color(0.96, 0.38, 0.26)
const BONE := Color(0.94, 0.92, 0.88)
const INK := Color(0.075, 0.08, 0.09, 0.80)
const SLANT := 0.24

@export var board: BoardBody
@export var tricks: TrickTracker
@export var input: PlayerInput

## What the top right corner says: the spot, then the mode.
@export var place := "NORTHLINE"
@export var mode := "FREE RIDE"
## Times the run, in places that have a finish.
var clock: RunClock
## On-screen thumb controls, where there are any.
var touch: TouchControls
## Round map, bottom right. Hidden while it has no route.
@export var map: MiniMap

var show_controls := true

var _bold: Font = preload("res://fonts/BarlowCondensed-BoldItalic.woff2")
var _medium: Font = preload("res://fonts/BarlowCondensed-MediumItalic.woff2")
var _spaced := FontVariation.new()
var _text := ""
var _points := 0
var _verdict := ""
var _live := false
var _show := 0.0
var _pulse := 0.0
var _note := ""
var _note_time := 0.0
var _controls_alpha := 1.0
var _ridden := 0.0
var _done_for := 0.0


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_spaced.base_font = _medium
	_spaced.spacing_glyph = 4
	if tricks:
		tricks.changed.connect(_on_changed)
		tricks.banked.connect(_on_banked)
		tricks.lost.connect(_on_lost)


func note(text: String) -> void:
	_note = text
	_note_time = 1.6


## Shows a trick plate without a rider, for the menu and still pictures.
func show_trick(text: String, points: int) -> void:
	_on_changed(text, points)
	_pulse = 0.0


func _process(dt: float) -> void:
	_pulse = move_toward(_pulse, 0.0, dt * 4.0)
	_note_time -= dt
	if not _live:
		_show -= dt
	if board and board.speed() > 6.0:
		_ridden += dt
	var want := 1.0 if show_controls and _ridden < 7.0 else 0.0
	_controls_alpha = move_toward(_controls_alpha, want, dt * 2.0)
	_done_for = _done_for + dt if clock and clock.state == RunClock.State.DONE else 0.0
	if touch and touch.used and map and map.anchor_top > 0.5:
		# The right thumb needs that corner.
		map.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
		map.offset_left = -MiniMap.RADIUS * 2.0 - 52.0
		map.offset_right = -52.0
		map.offset_top = 100.0
		map.offset_bottom = 100.0 + MiniMap.RADIUS * 2.0
	queue_redraw()


func toggle_controls() -> void:
	show_controls = _controls_alpha < 0.5
	_ridden = 0.0 if show_controls else 100.0


func _on_changed(text: String, points: int) -> void:
	if not _live or text != _text:
		_pulse = 0.5
	_text = text
	_points = points
	_verdict = ""
	_live = true
	_show = 2.0


func _on_banked(text: String, points: int, verdict: String) -> void:
	_text = text
	_points = points
	_verdict = verdict
	_live = false
	_show = 2.8
	_pulse = 1.0


func _on_lost(reason: String) -> void:
	_text = "BAIL"
	_points = 0
	_verdict = reason
	_live = false
	_show = 2.0
	_pulse = 1.0


func _draw() -> void:
	_draw_shade(0.0, 170.0, 0.42, 0.0)
	_draw_shade(size.y - 230.0, 230.0, 0.0, 0.30)
	_draw_logo()
	_draw_place()
	if clock and clock.state == RunClock.State.RIDING:
		_draw_clock()
	if _done_for > 0.0:
		_draw_finish(smoothstep(0.25, 0.7, _done_for))
	elif _show > 0.0:
		_draw_trick(clampf(_show * 3.0, 0.0, 1.0))
	if board:
		_draw_speed()
	if _controls_alpha > 0.01:
		_draw_controls(_controls_alpha)
	if _note_time > 0.0:
		var a := clampf(_note_time * 3.0, 0.0, 1.0)
		var w := _spaced.get_string_size(_note, HORIZONTAL_ALIGNMENT_LEFT, -1, 26).x
		_label(_spaced, Vector2((size.x - w) * 0.5, size.y - 74), _note, 26, Color(BONE, a))


## A soft dark band, so the text reads over bright snow and sky.
func _draw_shade(top: float, tall: float, from: float, to: float) -> void:
	var a := Color(0.05, 0.055, 0.07, from)
	var b := Color(0.05, 0.055, 0.07, to)
	draw_polygon(PackedVector2Array([Vector2(0, top), Vector2(size.x, top),
			Vector2(size.x, top + tall), Vector2(0, top + tall)]), PackedColorArray([a, a, b, b]))


func _draw_logo() -> void:
	draw_set_transform_matrix(Transform2D(Vector2(1, -0.06), Vector2(-0.10, 1), Vector2(56, 104)))
	draw_string(_bold, Vector2.ZERO, "SLUSH", HORIZONTAL_ALIGNMENT_LEFT, -1, 78, BONE)
	draw_set_transform_matrix(Transform2D.IDENTITY)
	draw_colored_polygon(PackedVector2Array([Vector2(88, 113), Vector2(226, 99), Vector2(214, 109),
			Vector2(152, 117), Vector2(170, 118), Vector2(128, 126), Vector2(136, 118)]), CORAL)


## Text with a soft drop shadow, for anything that sits straight on the picture.
func _label(font: Font, at: Vector2, text: String, font_size: int, colour: Color) -> void:
	draw_string_outline(font, at + Vector2(0, 2), text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, 10,
			Color(0.05, 0.055, 0.07, 0.42 * colour.a))
	draw_string(font, at, text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, colour)


func _draw_place() -> void:
	var y := 62.0
	var x := size.x - 56.0
	for part: Array in [[mode, BONE], ["/", CORAL], [place, BONE]]:
		var w := _spaced.get_string_size(part[0], HORIZONTAL_ALIGNMENT_LEFT, -1, 26).x
		x -= w
		_label(_spaced, Vector2(x, y), part[0], 26, part[1])
		x -= 14.0


func _draw_clock() -> void:
	var text := RunClock.as_text(clock.time)
	# Held to the width of zeros, so it does not jitter as it counts.
	var w := _bold.get_string_size("0:00.0", HORIZONTAL_ALIGNMENT_LEFT, -1, 54).x
	_label(_bold, Vector2((size.x - w) * 0.5, 76), text, 54, BONE)
	if clock.best_time < INF:
		var best := "BEST " + RunClock.as_text(clock.best_time)
		var bw := _spaced.get_string_size(best, HORIZONTAL_ALIGNMENT_LEFT, -1, 22).x
		_label(_spaced, Vector2((size.x - bw) * 0.5, 106), best, 22, Color(BONE, 0.8))


## How the run went, once over the line.
func _draw_finish(alpha: float) -> void:
	var at := Vector2(64.0 - (1.0 - alpha) * 60.0, size.y * 0.5 - 170.0)
	draw_set_transform(at)
	_plate(Vector2(34, 0), Vector2(560, 76), Color(CORAL, alpha))
	draw_string(_bold, Vector2(76, 59), place + " DOWN", HORIZONTAL_ALIGNMENT_LEFT, -1, 60, Color(0.075, 0.08, 0.09, alpha))
	var rows := [["TIME", RunClock.as_text(clock.time), RunClock.as_text(clock.best_time), clock.beat_time],
			["STYLE", str(clock.style), str(clock.best_style), clock.beat_style]]
	for i in rows.size():
		var y := 88.0 + i * 92.0
		_plate(Vector2(13.0 - i * 20.0, y), Vector2(560, 82), Color(INK, INK.a * alpha))
		draw_string(_spaced, Vector2(52.0 - i * 20.0, y + 52), rows[i][0], HORIZONTAL_ALIGNMENT_LEFT, -1, 30, Color(BONE, 0.85 * alpha))
		draw_string(_bold, Vector2(176.0 - i * 20.0, y + 62), rows[i][1], HORIZONTAL_ALIGNMENT_LEFT, -1, 64, Color(BONE, alpha))
		var note_text: String = "NEW BEST" if rows[i][3] else "BEST " + rows[i][2]
		draw_string(_spaced, Vector2(384.0 - i * 20.0, y + 52), note_text, HORIZONTAL_ALIGNMENT_LEFT, -1, 26,
				Color(CORAL if rows[i][3] else BONE, (1.0 if rows[i][3] else 0.7) * alpha))
	var help := "" if touch and touch.used else "VIEW  RIDE AGAIN     MENU  PLACES" if input and input.using_pad else "BACKSPACE  RIDE AGAIN     ESC  PLACES"
	draw_set_transform(Vector2.ZERO)
	_label(_spaced, at + Vector2(12, 312), help, 24, Color(BONE, 0.9 * alpha))


func _draw_trick(alpha: float) -> void:
	var at := Vector2(64.0, size.y - 176.0)
	if touch and touch.used:
		# Up out of the way of the left thumb.
		at.y = 380.0
	var name_size := 46
	var w := _bold.get_string_size(_text, HORIZONTAL_ALIGNMENT_LEFT, -1, name_size).x
	var grow := 1.0 + _pulse * _pulse * 0.05
	draw_set_transform(at, 0.0, Vector2.ONE * grow)
	_plate(Vector2(34, 0), Vector2(w + 62, 58), Color(INK, INK.a * alpha))
	_plate(Vector2(12, 4), Vector2(12, 50), Color(CORAL, alpha))
	draw_string(_bold, Vector2(56, 45), _text, HORIZONTAL_ALIGNMENT_LEFT, -1, name_size, Color(BONE, alpha))

	var x := 42.0
	var label := "STYLE" if _verdict == "" or _points > 0 else _verdict
	var tail := "" if _verdict == "" or _points == 0 else _verdict
	var lw := _spaced.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, 28).x
	var points := "+%d" % _points
	var pw := _bold.get_string_size(points, HORIZONTAL_ALIGNMENT_LEFT, -1, 36).x if _points > 0 else 0.0
	var tw := _spaced.get_string_size(tail, HORIZONTAL_ALIGNMENT_LEFT, -1, 28).x + 20.0 if tail != "" else 0.0
	_plate(Vector2(20, 62), Vector2(lw + pw + tw + 62, 46), Color(INK, INK.a * alpha))
	draw_string(_spaced, Vector2(x, 95), label, HORIZONTAL_ALIGNMENT_LEFT, -1, 28, Color(BONE, 0.85 * alpha))
	if _points > 0:
		draw_string(_bold, Vector2(x + lw + 14, 97), points, HORIZONTAL_ALIGNMENT_LEFT, -1, 36, Color(CORAL, alpha))
	if tail != "":
		draw_string(_spaced, Vector2(x + lw + pw + 32, 95), tail, HORIZONTAL_ALIGNMENT_LEFT, -1, 28,
				Color(BONE, 0.85 * alpha))
	draw_set_transform(Vector2.ZERO)


func _plate(at: Vector2, box: Vector2, colour: Color) -> void:
	var s := box.y * SLANT
	draw_colored_polygon(PackedVector2Array([at + Vector2(s, 0), at + Vector2(box.x + s, 0),
			at + Vector2(box.x, box.y), at + Vector2(0, box.y)]), colour)


func _draw_speed() -> void:
	var kmh := "%d" % roundi(board.speed() * 3.6)
	var right := size.x - (60.0 if not map or not map.visible else 308.0)
	var y := size.y - 74.0
	if touch and touch.used:
		y = 100.0 + MiniMap.RADIUS * 2.0 - 26.0
	_label(_spaced, Vector2(right - 58, y), "KM/H", 22, Color(BONE, 0.85))
	var w := _bold.get_string_size(kmh, HORIZONTAL_ALIGNMENT_LEFT, -1, 64).x
	_label(_bold, Vector2(right - 72 - w, y), kmh, 64, BONE)


func _draw_controls(alpha: float) -> void:
	var pad := [
		["LEFT STICK", "CARVE    /    FORWARD TUCK    /    BACK BRAKE"],
		["RIGHT STICK", "PULL BACK, FLICK FORWARD TO POP"],
		["IN THE AIR", "LEFT STICK SPIN    /    RIGHT STICK FLIP    /    LT RT GRAB"],
		["D-PAD", "UP SET MARKER    /    DOWN GO BACK TO IT    /    RIGHT NEXT FEEL"],
	]
	var keys := [
		["A D", "CARVE    /    W TUCK    /    S BRAKE"],
		["SPACE", "HOLD TO CROUCH, LET GO TO POP"],
		["IN THE AIR", "A D SPIN    /    UP DOWN FLIP    /    Q E GRAB"],
		["T", "SET MARKER    /    R GO BACK TO IT    /    P NEXT FEEL"],
	]
	var rows: Array = pad if input.using_pad else keys
	rows.append(["TAB", "FEEL SLIDERS    /    H HIDE THIS"])
	if touch and touch.used:
		rows = [
			["LEFT THUMB", "CARVE    /    UP TUCK    /    DOWN BRAKE"],
			["POP", "HOLD TO CROUCH, LET GO TO POP"],
			["IN THE AIR", "LEFT THUMB SPIN    /    HOLD GRAB, SLIDE TO PICK"],
		]
	var y := 172.0
	if touch and touch.used:
		# A phone is small: draw this larger.
		draw_set_transform(Vector2(-26.0, -60.0), 0.0, Vector2.ONE * 1.5)
	var tall := rows.size() * 34.0 + 26.0
	draw_colored_polygon(PackedVector2Array([Vector2(66, y - 36), Vector2(786, y - 36),
			Vector2(772, y - 36 + tall), Vector2(52, y - 36 + tall)]), Color(INK, 0.66 * alpha))
	for row: Array in rows:
		draw_string(_bold, Vector2(86, y), row[0], HORIZONTAL_ALIGNMENT_LEFT, -1, 24, Color(CORAL, alpha))
		draw_string(_medium, Vector2(226, y), row[1], HORIZONTAL_ALIGNMENT_LEFT, -1, 24, Color(BONE, 0.92 * alpha))
		y += 34.0
	draw_set_transform(Vector2.ZERO)
