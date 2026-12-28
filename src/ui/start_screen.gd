class_name StartScreen
extends Control
## The first thing you see: pick town or mountain, then drop in.

signal chosen(scene: String)

const CORAL := Color(0.96, 0.38, 0.26)
const BONE := Color(0.94, 0.92, 0.88)
const INK := Color(0.055, 0.06, 0.07)
const LEAN := 0.17
const PLACES := [
	{"name": "URBAN", "where": "NORTHLINE", "what": "STAIRS, RAILS AND CONCRETE", "scene": "res://scenes/urban.tscn",
			"picture": "res://art/menu/urban.jpg"},
	{"name": "MOUNTAIN", "where": "BACKCOUNTRY", "what": "OPEN SLOPE, A BIG JUMP, A LONG RAIL", "scene": "res://scenes/main.tscn",
			"picture": "res://art/menu/mountain.jpg"},
]

## Remembered while the game is open, so Esc brings you back to where you were.
static var picked := 0

## Off in tests, which only want to know what was picked.
var goes := true
var using_pad := false

var _split := 0.5
var _going := ""
var _wait := 0.0
var _shown := 0.0
var _stick_ready := true
var _pictures: Array[Texture2D] = []
var _bold: Font = preload("res://fonts/BarlowCondensed-BoldItalic.woff2")
var _medium: Font = preload("res://fonts/BarlowCondensed-MediumItalic.woff2")
var _spaced := FontVariation.new()


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_spaced.base_font = _medium
	_spaced.spacing_glyph = 4
	for place: Dictionary in PLACES:
		_pictures.append(load(place.picture))
	_split = _want_split()


func _process(dt: float) -> void:
	_shown = minf(_shown + dt * 2.5, 1.0)
	_split = lerpf(_split, _want_split(), 1.0 - exp(-9.0 * dt))
	if _going != "":
		_wait += dt
		match ResourceLoader.load_threaded_get_status(_going):
			ResourceLoader.THREAD_LOAD_LOADED:
				get_tree().change_scene_to_packed(ResourceLoader.load_threaded_get(_going))
				_going = ""
			ResourceLoader.THREAD_LOAD_FAILED, ResourceLoader.THREAD_LOAD_INVALID_RESOURCE:
				push_error("Could not load " + _going)
				_going = ""
	queue_redraw()


func _want_split() -> float:
	return 0.62 if picked == 0 else 0.38


func _input(event: InputEvent) -> void:
	if _going != "":
		return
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
				pick(0)
			JOY_BUTTON_DPAD_RIGHT:
				pick(1)
			JOY_BUTTON_A, JOY_BUTTON_START:
				drop_in()
	elif event is InputEventKey and event.is_pressed() and not event.is_echo():
		using_pad = false
		match (event as InputEventKey).physical_keycode:
			KEY_LEFT, KEY_A:
				pick(0)
			KEY_RIGHT, KEY_D:
				pick(1)
			KEY_ENTER, KEY_KP_ENTER, KEY_SPACE:
				drop_in()
			KEY_ESCAPE:
				if goes:
					get_tree().quit()


func _push_stick(move: InputEventJoypadMotion) -> void:
	if move.axis != JOY_AXIS_LEFT_X:
		return
	if absf(move.axis_value) < 0.3:
		_stick_ready = true
	elif absf(move.axis_value) > 0.6 and _stick_ready:
		_stick_ready = false
		using_pad = true
		pick(1 if move.axis_value > 0.0 else 0)


func _point_at(at: Vector2) -> void:
	pick(0 if at.x < _edge(at.y) else 1)


func pick(which: int) -> void:
	picked = clampi(which, 0, PLACES.size() - 1)


func drop_in() -> void:
	var scene: String = PLACES[picked].scene
	chosen.emit(scene)
	if goes:
		_going = scene
		_wait = 0.0
		ResourceLoader.load_threaded_request(scene)


## Where the slanted line between the two pictures is, at height y.
func _edge(y: float) -> float:
	return size.x * _split + (size.y * 0.5 - y) * LEAN


# --- Drawing ----------------------------------------------------------------

func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), INK)
	var top := _edge(0.0)
	var low := _edge(size.y)
	_draw_picture(0, PackedVector2Array([Vector2.ZERO, Vector2(top - 5, 0), Vector2(low - 5, size.y), Vector2(0, size.y)]))
	_draw_picture(1, PackedVector2Array([Vector2(top + 5, 0), Vector2(size.x, 0), size, Vector2(low + 5, size.y)]))
	draw_colored_polygon(PackedVector2Array([Vector2(top - 5, 0), Vector2(top + 5, 0), Vector2(low + 5, size.y),
			Vector2(low - 5, size.y)]), CORAL)
	_draw_shade(0.0, 240.0, 0.62, 0.0)
	_draw_shade(size.y - 460.0, 460.0, 0.0, 0.80)
	_draw_logo()
	_draw_card(0, 72.0)
	_draw_card(1, _edge(size.y - 200.0) + 76.0)
	_draw_help()


func _draw_picture(which: int, shape: PackedVector2Array) -> void:
	var picture := _pictures[which]
	var lit := absf(_split - 0.5) / 0.12 * (1.0 if (which == 0) == (_split > 0.5) else -1.0)
	var bright := lerpf(0.34, 1.0, smoothstep(-1.0, 1.0, lit)) * _shown
	# Fill the panel, keeping the picture's own shape, centred on the panel.
	var left := 0.0 if which == 0 else _edge(size.y)
	var right := _edge(0.0) if which == 0 else size.x
	var room := Vector2(maxf(right - left, 1.0), size.y)
	var art := picture.get_size()
	var zoom := maxf(room.x / art.x, room.y / art.y) * lerpf(1.06, 1.0, smoothstep(-1.0, 1.0, lit))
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
	draw_string(_bold, Vector2(x, y), place.name, HORIZONTAL_ALIGNMENT_LEFT, -1, 124 if on else 92, Color(BONE, fade))
	draw_string(_spaced, Vector2(x + 6, y + 46), place.what, HORIZONTAL_ALIGNMENT_LEFT, -1, 28, Color(BONE, 0.85 * fade))
	if not on:
		return
	var label := "LOADING" if _going != "" else "DROP IN"
	var w := _bold.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, 46).x + 72.0
	var at := Vector2(x + 2, y + 78)
	draw_colored_polygon(PackedVector2Array([at + Vector2(16, 0), at + Vector2(w + 16, 0), at + Vector2(w, 68), at + Vector2(0, 68)]), CORAL)
	draw_string(_bold, at + Vector2(44, 51), label, HORIZONTAL_ALIGNMENT_LEFT, -1, 46, INK)


func _draw_help() -> void:
	var text := "LEFT STICK  CHOOSE     A  DROP IN" if using_pad else "A D  CHOOSE     ENTER  DROP IN     ESC  QUIT"
	var w := _spaced.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, 24).x
	draw_string(_spaced, Vector2(size.x - w - 60, 84), text, HORIZONTAL_ALIGNMENT_LEFT, -1, 24, Color(BONE, 0.85))
