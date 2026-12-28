class_name RideCamera
extends Camera3D
## Low and close behind the rider, the way skate games film it.

@export var board: BoardBody
@export var view_distance := 1600.0

const TOP_SPEED := 26.0
## Physics layer for buildings the camera must not end up inside.
const SOLID_LAYER := 4

var _heading := Vector3.FORWARD
var _pitch := 0.0
var _distance := 3.5
var _height := 0.75
var _focus := Vector3.ZERO
var _side := 0.0
var _roll := 0.0
var _shake := 0.0
var _dip := Spring.new(Vector3.ZERO, 95.0, 0.45)
var _noise := FastNoiseLite.new()
var _clock := 0.0
var _ray := PhysicsRayQueryParameters3D.new()
var _wall := PhysicsRayQueryParameters3D.new()


func _ready() -> void:
	near = 0.05
	far = view_distance
	_noise.frequency = 1.0
	_ray.collision_mask = BoardBody.SNOW_LAYER
	_wall.collision_mask = SOLID_LAYER
	board.teleported.connect(snap)
	board.landed.connect(_on_landed)
	board.bailed.connect(func(_r: String) -> void: _shake = maxf(_shake, 0.8))
	board.grind_started.connect(func(_c: Rail.Contact) -> void: _dip.velocity.y -= 0.8)
	snap()


func snap() -> void:
	var t := board.drawn_transform()
	_heading = _travel_heading(t)
	_pitch = _slope_pitch()
	_focus = t.origin + Vector3.UP * 0.95
	_side = 0.0
	_roll = 0.0
	_apply(0.0)


func _process(dt: float) -> void:
	if dt <= 0.0:
		return
	dt = minf(dt, 0.05)
	_clock += dt
	var tuning := board.tuning
	var t := board.drawn_transform()
	var pace := clampf(board.speed() / TOP_SPEED, 0.0, 1.0)
	var in_air := board.mode == BoardBody.Mode.AIR
	var on_rail := board.mode == BoardBody.Mode.GRIND

	var turn := tuning.cam_turn * lerpf(0.55, 1.0, pace)
	if in_air:
		turn *= 0.45
	var want := _travel_heading(t)
	var angle := _heading.signed_angle_to(want, Vector3.UP)
	_heading = _heading.rotated(Vector3.UP, angle * (1.0 - exp(-turn * dt))).normalized()
	_pitch = lerpf(_pitch, _slope_pitch(), 1.0 - exp(-(2.2 if in_air else 4.5) * dt))

	# Drop back with speed and height, move in for a rail.
	var distance := tuning.cam_distance + pace * 0.7
	var height := tuning.cam_height
	var side := 0.0
	if in_air and board.air_time > 0.15:
		distance += 0.9
		height += 0.35
	elif on_rail:
		distance -= 0.35
		height -= 0.25
		side = 1.15 * (-1.0 if board.goofy else 1.0)
	_distance = lerpf(_distance, distance, 1.0 - exp(-3.0 * dt))
	_height = lerpf(_height, height, 1.0 - exp(-3.0 * dt))
	_side = lerpf(_side, side, 1.0 - exp(-3.5 * dt))
	_roll = lerpf(_roll, -board.edge * deg_to_rad(tuning.cam_roll) * pace, 1.0 - exp(-5.0 * dt))
	fov = lerpf(fov, tuning.cam_fov + tuning.cam_fov_speed * pace * pace, 1.0 - exp(-3.0 * dt))

	# Follow tightly along the slope but softly up and down.
	var target := t.origin + Vector3.UP * 0.95
	_focus.x = target.x
	_focus.z = target.z
	_focus.y = lerpf(_focus.y, target.y, 1.0 - exp(-22.0 * dt))
	_dip.toward(Vector3.ZERO, dt)
	_shake = maxf(0.0, _shake - dt * 1.9)
	_apply(pace)


func _apply(pace: float) -> void:
	var across := _heading.cross(Vector3.UP).normalized()
	var ahead := _heading.rotated(across, _pitch * 0.72)
	var at := _focus - ahead * _distance + Vector3.UP * _height + across * _side
	at += _dip.value

	# Never back into a building.
	_wall.from = _focus
	_wall.to = at
	var block := get_world_3d().direct_space_state.intersect_ray(_wall)
	if block:
		at = (block.position as Vector3) + (block.normal as Vector3) * 0.3

	# Never sink into the snow behind the rider.
	_ray.from = at + Vector3.UP * 4.0
	_ray.to = at + Vector3.DOWN * 0.45
	var hit := get_world_3d().direct_space_state.intersect_ray(_ray)
	if hit:
		at.y = maxf(at.y, (hit.position as Vector3).y + 0.45)

	var aim := _focus + ahead * 3.2 + across * (board.edge * 0.55 * pace - _side * 0.35) + Vector3.DOWN * 0.1
	var view := Basis.looking_at((aim - at).normalized(), Vector3.UP)
	view = view * Basis(Vector3.FORWARD, _roll)
	var amount := (_shake * _shake * 0.05 + pace * pace * pace * 0.0022) * board.tuning.cam_shake
	if board.mode == BoardBody.Mode.GRIND:
		amount += 0.0016 * board.tuning.cam_shake
	view = view * Basis(Vector3.RIGHT, _noise.get_noise_2d(_clock * 19.0, 0.0) * amount) \
			* Basis(Vector3.UP, _noise.get_noise_2d(0.0, _clock * 17.0) * amount)
	global_transform = Transform3D(view, at)


func _travel_heading(t: Transform3D) -> Vector3:
	var level := Vector3(board.velocity.x, 0.0, board.velocity.z)
	if level.length() < 1.2:
		level = -t.basis.z * board.travel_sign
		level.y = 0.0
	return level.normalized() if level.length() > 0.01 else _heading


func _slope_pitch() -> float:
	var v := board.velocity
	if v.length() < 1.2:
		return -board.ground_normal.angle_to(Vector3.UP) * 0.8
	return clampf(asin(clampf(v.normalized().y, -1.0, 1.0)), -0.75, 0.25)


func _on_landed(report: BoardBody.Landing) -> void:
	if report.air_time < 0.25:
		return
	_dip.velocity.y -= clampf(report.impact * 0.22, 0.2, 2.6)
	_shake = maxf(_shake, clampf(report.impact / 14.0, 0.0, 1.0))
