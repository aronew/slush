class_name Lite
extends Node
## The lighter picture for browsers, which have a simpler renderer and less to
## spare. Added to a ride, it also keeps the frame rate up: when frames come
## slowly it draws fewer pixels, then drops shadows, one step at a time.

## Share of the full resolution, and whether the sun casts shadows.
const STEPS := [[1.0, true], [0.85, true], [0.7, true], [0.7, false], [0.55, false], [0.42, false]]
## Longest a frame should take, and how long to watch before deciding.
const SLOW := 1.0 / 42.0
const WATCH := 1.6

var step := 0
var sun: DirectionalLight3D

var _time := 0.0
var _frames := 0
var _settling := 2.0
var _was_long := false


static func on() -> bool:
	return RenderingServer.get_current_rendering_method() == "gl_compatibility"


func _process(dt: float) -> void:
	# Loading and first sight of things are slow for everybody.
	if _settling > 0.0:
		_settling -= minf(dt, 0.1)
		return
	# One long gap is somebody looking at another tab. Several are a slow computer.
	var gap := dt > 0.7 and not _was_long
	_was_long = dt > 0.7
	if gap:
		return
	_time += dt
	_frames += 1
	if _time < WATCH:
		return
	var slow := _time / _frames > SLOW
	_time = 0.0
	_frames = 0
	if slow and step < STEPS.size() - 1:
		# Far too slow: do not make them sit through every step.
		set_step(step + 1)
		_settling = 0.5


func set_step(which: int) -> void:
	step = which
	get_viewport().scaling_3d_scale = STEPS[step][0]
	if sun:
		sun.shadow_enabled = STEPS[step][1]
