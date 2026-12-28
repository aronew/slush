class_name StartScreen
extends Control
## The first thing you see: pick where to ride, then drop in.

signal chosen(scene: String)

const CORAL := Color(0.96, 0.38, 0.26)
const BONE := Color(0.94, 0.92, 0.88)
const INK := Color(0.055, 0.06, 0.07)
const LEAN := 0.17
## How much wider the picked picture is than each of the others.
const WIDER := 1.75
const PLACES := [
	{"name": "URBAN", "where": "DOWNTOWN", "what": "NINE STEEP BLOCKS, TOP TO BOTTOM", "scene": "res://scenes/streets.tscn",
			"picture": "res://art/menu/city.jpg"},
	{"name": "VILLAGE", "where": "NORTHLINE", "what": "STAIRS, RAILS AND CONCRETE", "scene": "res://scenes/urban.tscn",
			"picture": "res://art/menu/urban.jpg"},
	{"name": "MOUNTAIN", "where": "BACKCOUNTRY", "what": "OPEN SLOPE, A BIG JUMP, A LONG RAIL", "scene": "res://scenes/main.tscn",
			"picture": "res://art/menu/mountain.jpg"},
]

## Remembered while the game is open, so Esc brings you back to where you were.
static var picked := 0

## Off in tests, which only want to know what was picked.
var goes := true
var using_pad := false

## Where each picture ends, as a share of the screen. The last is always 1.
var _ends := PackedFloat32Array()
## How lit up each one is, from 0 to 1.
var _lit := PackedFloat32Array()
var _going := ""
var _wait := 0.0
var _shown := 0.0
var _stick_ready := true
var _pictures: Array[Texture2D] = []
var _bold: Font = preload("res://fonts/BarlowCondensed-BoldItalic.woff2")
var _medium: Font = preload("res://fonts/BarlowCondensed-MediumItalic.woff2")
var _spaced := FontVariation.new()
var _frames_since := 0


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_spaced.base_font = _medium
	_spaced.spacing_glyph = 4
	for place: Dictionary in PLACES:
		_pictures.append(load(place.picture))
	for i in PLACES.size():
		_ends.append(_want_end(i))
		_lit.append(1.0 if i == picked else 0.0)


func _process(dt: float) -> void:
	_shown = minf(_shown + dt * 2.5, 1.0)
	var ease_ := 1.0 - exp(-9.0 * dt)
	for i in PLACES.size():
		_ends[i] = lerpf(_ends[i], _want_end(i), ease_)
		_lit[i] = lerpf(_lit[i], 1.0 if i == picked else 0.0, ease_)
	if _going != "":
		_wait += dt
		_frames_since += 1
		if _frames_since == 3:
			# By now LOADING is on the screen, which matters where loading stops everything.
			ResourceLoader.load_threaded_request(_going)
		if _frames_since < 4:
			queue_redraw()
			return
		match ResourceLoader.load_threaded_get_status(_going):
			ResourceLoader.THREAD_LOAD_LOADED:
				get_tree().change_scene_to_packed(ResourceLoader.load_threaded_get(_going))
				_going = ""
			ResourceLoader.THREAD_LOAD_FAILED, ResourceLoader.THREAD_LOAD_INVALID_RESOURCE:
				push_error("Could not load " + _going)
				_going = ""
	queue_redraw()


func _want_end(which: int) -> float:
	var shares := which + 1.0 + (WIDER - 1.0 if picked <= which else 0.0)
	return shares / (PLACES.size() - 1.0 + WIDER)


func _input(event: InputEvent) -> void:
	if _going != "":
		return
	if event is InputEventScreenTouch:
		TouchControls.seen = true
	if event is InputEventMouseMotion:
		_point_at((event as InputEventMouseMotion).position)
	elif event is InputEventMouseButton:
		var click := event as InputEventMouseButton
		if click.pressed and click.button_index == MOUSE_BUTTON_LEFT:
			_point_at(click.position)
			drop_in()
	elif event is InputEventJoypadMotion:
		_push_stick(event as InputEventJoypadMotion)
	elif event is InputEventJoypadButton and event.is_pressed():
		using_pad = true
		match (event as InputEventJoypadButton).button_index:
			JOY_BUTTON_DPAD_LEFT:
				pick(picked - 1)
			JOY_BUTTON_DPAD_RIGHT:
				pick(picked + 1)
			JOY_BUTTON_A, JOY_BUTTON_START:
				drop_in()
	elif event is InputEventKey and event.is_pressed() and not event.is_echo():
		using_pad = false
		match (event as InputEventKey).physical_keycode:
			KEY_LEFT, KEY_A:
				pick(picked - 1)
			KEY_RIGHT, KEY_D:
				pick(picked + 1)
			KEY_ENTER, KEY_KP_ENTER, KEY_SPACE:
				drop_in()
			KEY_ESCAPE:
				if goes and not OS.has_feature("web"):
					get_tree().quit()


func _push_stick(move: InputEventJoypadMotion) -> void:
	if move.axis != JOY_AXIS_LEFT_X:
		return
	if absf(move.axis_value) < 0.3:
		_stick_ready = true
	elif absf(move.axis_value) > 0.6 and _stick_ready:
		_stick_ready = false
		using_pad = true
		pick(picked + (1 if move.axis_value > 0.0 else -1))


func _point_at(at: Vector2) -> void:
	for i in PLACES.size():
		if at.x < _edge(i, at.y):
			pick(i)
			return


func pick(which: int) -> void:
	picked = clampi(which, 0, PLACES.size() - 1)


func drop_in() -> void:
	var scene: String = PLACES[picked].scene
	chosen.emit(scene)
	if goes:
		_going = scene
		_wait = 0.0
		_frames_since = 0


## Where the slanted right-hand side of a picture is, at height y.
func _edge(which: int, y: float) -> float:
	if which < 0:
		return 0.0
	if which >= PLACES.size() - 1:
		return size.x
	return size.x * _ends[which] + (size.y * 0.5 - y) * LEAN


# --- Drawing ----------------------------------------------------------------

func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), INK)
	var last := PLACES.size() - 1
	for i in PLACES.size():
		var l := 5.0 if i > 0 else 0.0
		var r := 5.0 if i < last else 0.0
		_draw_picture(i, PackedVector2Array([Vector2(_edge(i - 1, 0.0) + l, 0), Vector2(_edge(i, 0.0) - r, 0),
				Vector2(_edge(i, size.y) - r, size.y), Vector2(_edge(i - 1, size.y) + l, size.y)]))
	for i in last:
		var top := _edge(i, 0.0)
		var low := _edge(i, size.y)
		draw_colored_polygon(PackedVector2Array([Vector2(top - 5, 0), Vector2(top + 5, 0), Vector2(low + 5, size.y), Vector2(low - 5, size.y)]), CORAL)
	_draw_shade(0.0, 240.0, 0.62, 0.0)
	_draw_shade(size.y - 460.0, 460.0, 0.0, 0.80)
	_draw_logo()
	for i in PLACES.size():
		_draw_card(i, (72.0 if i == 0 else _edge(i - 1, size.y - 200.0) + 66.0))
	_draw_help()


func _draw_picture(which: int, shape: PackedVector2Array) -> void:
	var picture := _pictures[which]
	var lit := smoothstep(0.0, 1.0, _lit[which])
	var bright := lerpf(0.34, 1.0, lit) * _shown
	# Fill the panel, keeping the picture's own shape, centred on the panel.
	var left := _edge(which - 1, size.y)
	var right := _edge(which, 0.0)
	var room := Vector2(maxf(right - left, 1.0), size.y)
	var art := picture.get_size()
	var zoom := maxf(room.x / art.x, room.y / art.y) * lerpf(1.06, 1.0, lit)
	var from := Vector2(left, 0.0) + (room - art * zoom) * 0.5
	var uvs := PackedVector2Array()
	for p in shape:
		uvs.append((p - from) / (art * zoom))
	draw_polygon(shape, PackedColorArray([Color(bright, bright, bright)]), uvs, picture)


func _draw_shade(top: float, tall: float, from: float, to: float) -> void:
	var a := Color(INK, from)
	var b := Color(INK, to)
	draw_polygon(PackedVector2Array([Vector2(0, top), Vector2(size.x, top), Vector2(size.x, top + tall), Vector2(0, top + tall)]),
			PackedColorArray([a, a, b, b]))


func _draw_logo() -> void:
	draw_set_transform_matrix(Transform2D(Vector2(1, -0.06), Vector2(-0.10, 1), Vector2(72, 148)))
	draw_string(_bold, Vector2.ZERO, "SLUSH", HORIZONTAL_ALIGNMENT_LEFT, -1, 124, BONE)
	draw_set_transform_matrix(Transform2D.IDENTITY)
	draw_colored_polygon(PackedVector2Array([Vector2(122, 163), Vector2(342, 140), Vector2(322, 157),
			Vector2(224, 169), Vector2(252, 171), Vector2(186, 184), Vector2(198, 171)]), CORAL)


func _draw_card(which: int, x: float) -> void:
	var place: Dictionary = PLACES[which]
	var on := which == picked
	var fade := 1.0 if on else 0.55
	var y := size.y - 250.0
	draw_string(_spaced, Vector2(x + 6, y - 112), place.where, HORIZONTAL_ALIGNMENT_LEFT, -1, 32, Color(CORAL if on else BONE, fade))
	draw_string(_bold, Vector2(x, y), place.name, HORIZONTAL_ALIGNMENT_LEFT, -1, 124 if on else 84, Color(BONE, fade))
	if not on:
		return
	draw_string(_spaced, Vector2(x + 6, y + 46), place.what, HORIZONTAL_ALIGNMENT_LEFT, -1, 28, Color(BONE, 0.85))
	var label := "LOADING" if _going != "" else "DROP IN"
	var w := _bold.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, 46).x + 72.0
	var at := Vector2(x + 2, y + 78)
	draw_colored_polygon(PackedVector2Array([at + Vector2(16, 0), at + Vector2(w + 16, 0), at + Vector2(w, 68), at + Vector2(0, 68)]), CORAL)
	draw_string(_bold, at + Vector2(44, 51), label, HORIZONTAL_ALIGNMENT_LEFT, -1, 46, INK)


func _draw_help() -> void:
	var text := "LEFT STICK  CHOOSE     A  DROP IN" if using_pad else "A D  CHOOSE     ENTER  DROP IN"
	if not using_pad and not OS.has_feature("web"):
		text += "     ESC  QUIT"
	if DisplayServer.is_touchscreen_available() and OS.has_feature("web"):
		text = "TAP WHERE TO RIDE"
	var w := _spaced.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, 24).x
	draw_string(_spaced, Vector2(size.x - w - 60, 84), text, HORIZONTAL_ALIGNMENT_LEFT, -1, 24, Color(BONE, 0.85))
