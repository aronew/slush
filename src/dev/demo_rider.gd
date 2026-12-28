class_name DemoRider
extends RefCounted
## Rides the run by pushing the same sticks a player would. Used for the demo,
## for capturing video, and as a full-run test.

var board: BoardBody
var slope: TestSlope
var _air_script: Callable
var _load_time := 0.0
var _flick := 0.0
var _flick_x := 0.0
var _done := {}


func _init(for_board: BoardBody, on_slope: TestSlope) -> void:
	board = for_board
	slope = on_slope


func distance() -> float:
	return -board.global_position.z


func ride(dt: float) -> void:
	var i := board.intent
	i.steer = Vector2.ZERO
	i.trick = Vector2.ZERO
	i.pop_button = false
	i.grab_left = false
	i.grab_right = false
	var d := distance()
	match board.mode:
		BoardBody.Mode.GROUND:
			_on_snow(i, d)
		BoardBody.Mode.AIR:
			_in_air(i)
		BoardBody.Mode.GRIND:
			_on_rail(i)
	if _flick > 0.0:
		_flick -= dt
		i.trick = Vector2(_flick_x, -0.9)


func _on_snow(i: RideIntent, d: float) -> void:
	var lip := TestSlope.LIP
	var rail := TestSlope.RAIL_START
	if d < 40.0:
		i.steer = Vector2(_steer_to(0.0, 14.0), -1.0)
	elif d < 176.0:
		# One long arc per flag, on alternating sides.
		var gate := int((d - 40.0) / 27.0)
		var outside := 8.6 if gate % 2 == 0 else -8.6
		i.steer.x = _steer_to(outside, 12.0)
	elif d < lip:
		i.steer = Vector2(_steer_to(0.0, 20.0), -0.6)
		if d > lip - board.speed() * 0.50 and not _done.has("jump"):
			i.trick.y = 1.0
			i.steer.y = 0.0
			if d > lip - board.speed() * 0.05:
				_done["jump"] = true
				_start_flick(-0.7)
	elif d < rail:
		i.steer.x = _steer_to(0.0, 16.0)
		if board.speed() > 15.5 and d < rail - 14.0 and d > lip + 60.0:
			i.steer.y = 0.45
		if d > rail - board.speed() * 0.62 and not _done.has("rail"):
			i.steer.y = 0.0
			i.trick.y = 1.0
			if d > rail - board.speed() * 0.19:
				_done["rail"] = true
				_start_flick(0.0)
	elif d < 458.0:
		i.steer.x = _steer_to(7.0 if d < 430.0 else -6.0, 13.0)
	else:
		i.steer = Vector2(0.0, 1.0)


func _in_air(i: RideIntent) -> void:
	if board.global_position.z < -TestSlope.RAIL_START + 14.0:
		# On the way to the rail: a quarter turn to the left.
		if distance() < TestSlope.RAIL_START + 5.0 and board.spin_total < 38.0:
			i.steer.x = -1.0
		return
	if board.air_time > 0.12 and board.time_to_land > 0.40:
		i.grab_right = board.air_time > 0.22
	var left := 360.0 - board.spin_total
	if left > 30.0 and board.time_to_land > 0.12:
		# Slow the spin to finish as the snow arrives.
		var need := left / maxf(board.time_to_land - 0.05, 0.08)
		if board.spin_rate < need:
			i.steer.x = -1.0


func _on_rail(_i: RideIntent) -> void:
	pass


func _start_flick(x: float) -> void:
	_flick = 0.07
	_flick_x = x


## Steer so the board will cross the line x a little further down.
func _steer_to(x: float, ahead: float) -> float:
	var v := board.velocity
	var to := Vector3(x - board.global_position.x, 0.0, -ahead)
	if v.length() < 1.0:
		return 0.0
	var error := Vector3(v.x, 0.0, v.z).signed_angle_to(to, Vector3.UP)
	return clampf(-error * 2.3, -1.0, 1.0)
