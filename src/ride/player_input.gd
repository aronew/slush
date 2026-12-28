class_name PlayerInput
extends Node
## Reads the gamepad and keyboard into a RideIntent, and handles rumble.

signal marker_set_pressed
signal marker_return_pressed
signal restart_pressed
signal preset_pressed(step: int)
signal leave_pressed

const DEAD_ZONE := 0.16

@export var board: BoardBody

## Off while the demo or a test is riding.
var enabled := true
var using_pad := false
## On-screen thumb controls, where there are any.
var touch: TouchControls

var _pad := 0


func _ready() -> void:
	_add_action(&"steer_left", [KEY_A], JOY_AXIS_LEFT_X, -1.0)
	_add_action(&"steer_right", [KEY_D], JOY_AXIS_LEFT_X, 1.0)
	_add_action(&"tuck", [KEY_W], JOY_AXIS_LEFT_Y, -1.0)
	_add_action(&"brake", [KEY_S], JOY_AXIS_LEFT_Y, 1.0)
	_add_action(&"trick_left", [KEY_LEFT], JOY_AXIS_RIGHT_X, -1.0)
	_add_action(&"trick_right", [KEY_RIGHT], JOY_AXIS_RIGHT_X, 1.0)
	_add_action(&"trick_up", [KEY_UP], JOY_AXIS_RIGHT_Y, -1.0)
	_add_action(&"trick_down", [KEY_DOWN], JOY_AXIS_RIGHT_Y, 1.0)
	_add_action(&"grab_left", [KEY_Q], JOY_AXIS_TRIGGER_LEFT, 1.0)
	_add_action(&"grab_right", [KEY_E], JOY_AXIS_TRIGGER_RIGHT, 1.0)
	_add_action(&"pop", [KEY_SPACE], -1, 0.0, JOY_BUTTON_A)
	_add_action(&"marker_set", [KEY_T], -1, 0.0, JOY_BUTTON_DPAD_UP)
	_add_action(&"marker_return", [KEY_R], -1, 0.0, JOY_BUTTON_DPAD_DOWN)
	_add_action(&"restart", [KEY_BACKSPACE], -1, 0.0, JOY_BUTTON_BACK)
	_add_action(&"preset_next", [KEY_P], -1, 0.0, JOY_BUTTON_DPAD_RIGHT)
	_add_action(&"preset_back", [], -1, 0.0, JOY_BUTTON_DPAD_LEFT)
	_add_action(&"leave", [KEY_ESCAPE], -1, 0.0, JOY_BUTTON_START)
	board.landed.connect(_on_landed)
	board.grind_started.connect(func(_c: Rail.Contact) -> void: _rumble(0.5, 0.3, 0.12))
	board.bailed.connect(func(_r: String) -> void: _rumble(0.7, 1.0, 0.35))
	board.popped.connect(func(charge: float, _s: float) -> void: _rumble(0.25, 0.25 * charge, 0.08))


func _input(event: InputEvent) -> void:
	if event is InputEventJoypadButton or \
			(event is InputEventJoypadMotion and absf((event as InputEventJoypadMotion).axis_value) > 0.4):
		using_pad = true
		_pad = event.device
	elif event is InputEventKey:
		using_pad = false


func _unhandled_input(event: InputEvent) -> void:
	if not enabled or event.is_echo():
		return
	if event.is_action_pressed(&"marker_set"):
		marker_set_pressed.emit()
	elif event.is_action_pressed(&"marker_return"):
		marker_return_pressed.emit()
	elif event.is_action_pressed(&"restart"):
		restart_pressed.emit()
	elif event.is_action_pressed(&"preset_next"):
		preset_pressed.emit(1)
	elif event.is_action_pressed(&"preset_back"):
		preset_pressed.emit(-1)
	elif event.is_action_pressed(&"leave"):
		leave_pressed.emit()


## Called once per physics tick, just before the board moves.
func read_into(intent: RideIntent) -> void:
	if not enabled:
		return
	intent.steer = _curve(Input.get_vector(&"steer_left", &"steer_right", &"tuck", &"brake", DEAD_ZONE))
	intent.trick = Input.get_vector(&"trick_left", &"trick_right", &"trick_up", &"trick_down", DEAD_ZONE)
	intent.pop_button = Input.is_action_pressed(&"pop")
	intent.grab_left = Input.get_action_strength(&"grab_left") > 0.35
	intent.grab_right = Input.get_action_strength(&"grab_right") > 0.35
	if touch and touch.used:
		if touch.steer != Vector2.ZERO:
			intent.steer = touch.steer
		if board.mode != BoardBody.Mode.GROUND and touch.trick != Vector2.ZERO:
			intent.trick = touch.trick
		intent.pop_button = intent.pop_button or touch.pop
		intent.grab_right = intent.grab_right or touch.grab


## Softer near the middle, so small corrections are easy at speed.
func _curve(stick: Vector2) -> Vector2:
	if not using_pad:
		return stick
	return Vector2(signf(stick.x) * pow(absf(stick.x), 1.35), stick.y)


func _on_landed(report: BoardBody.Landing) -> void:
	if report.air_time > 0.25:
		var hard := clampf(report.impact / 10.0, 0.1, 1.0)
		_rumble(hard * 0.6, hard, 0.1 + hard * 0.12)


func _rumble(weak: float, strong: float, time: float) -> void:
	if enabled and using_pad:
		Input.start_joy_vibration(_pad, clampf(weak, 0, 1), clampf(strong, 0, 1), time)


func _add_action(action: StringName, keys: Array, axis := -1, axis_sign := 0.0, button := -1) -> void:
	if InputMap.has_action(action):
		return
	InputMap.add_action(action, 0.1)
	for key: int in keys:
		var e := InputEventKey.new()
		e.physical_keycode = key as Key
		InputMap.action_add_event(action, e)
	if axis >= 0:
		var e := InputEventJoypadMotion.new()
		e.axis = axis as JoyAxis
		e.axis_value = axis_sign
		e.device = -1
		InputMap.action_add_event(action, e)
	if button >= 0:
		var e := InputEventJoypadButton.new()
		e.button_index = button as JoyButton
		e.device = -1
		InputMap.action_add_event(action, e)
