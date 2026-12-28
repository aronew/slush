class_name TrickStick
extends RefCounted
## Turns right-stick movement into crouches and pops.
##
## Pull back and hold to load, then flick forward to pop. A diagonal flick adds
## spin. Starting forward and flicking back does a nollie.

const PULL := 0.55
const FLICK := 0.35
const REARM := 0.3
## Longest the stick may take to travel from one side to the other.
const FLICK_WINDOW := 0.22

## 0 standing, 1 fully crouched.
var charge := 0.0
var loading := false
## 1 loads the tail (ollie), -1 loads the nose (nollie).
var side := 1.0

## True on the one tick a pop happens.
var popped := false
var pop_charge := 0.0
var pop_side := 1.0
## Spin asked for by the flick. -1 left, 1 right.
var pop_twist := 0.0

var _held := 0.0
var _since_pull := 0.0
var _armed := true
var _by_button := false


func update(intent: RideIntent, load_time: float, dt: float) -> void:
	popped = false
	var stick := intent.trick
	if stick.length() < REARM:
		_armed = true

	if intent.pop_button:
		if not loading:
			_begin(1.0, true)
		_held += dt
	elif loading and _by_button:
		_pop(intent.steer.x)
	elif loading:
		if stick.y * side > PULL:
			_held += dt
			_since_pull = 0.0
		else:
			_since_pull += dt
			if stick.y * side < -FLICK:
				_pop(clampf(stick.x * 1.4, -1.0, 1.0) if absf(stick.x) > 0.3 else 0.0)
				_armed = false
			elif _since_pull > FLICK_WINDOW:
				cancel()
	elif _armed and absf(stick.y) > PULL:
		_begin(signf(stick.y), false)

	charge = clampf(_held / maxf(load_time, 0.01), 0.0, 1.0) if loading else 0.0


func cancel() -> void:
	loading = false
	charge = 0.0
	_held = 0.0


## Forget everything, including a stick that is still held over.
func reset() -> void:
	cancel()
	popped = false
	_armed = false


## True once the stick has been let go since the last pop.
func is_free() -> bool:
	return _armed


func _begin(to_side: float, by_button: bool) -> void:
	loading = true
	side = to_side
	_by_button = by_button
	_held = 0.0
	_since_pull = 0.0


func _pop(twist: float) -> void:
	popped = true
	pop_charge = charge
	pop_side = side
	pop_twist = twist
	cancel()
