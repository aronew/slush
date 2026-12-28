class_name BoardBody
extends Node3D
## The board physics. Custom rather than a rigid body, because every part of how
## it feels has to be adjustable on its own.
##
## -Z is the nose, +X the right edge, +Y up off the topsheet. Everything that
## draws or plays sound reads this node and never writes to it.

signal popped(charge: float, side: float)
signal launched
signal landed(report: Landing)
signal grind_started(contact: Rail.Contact)
signal grind_ended(popped_off: bool)
signal bailed(reason: String)
signal teleported

enum Mode { GROUND, AIR, GRIND, BAIL }
enum Quality { CLEAN, SKETCHY, BAIL }

const SNOW_LAYER := 1
const OBSTACLE_LAYER := 2
const HALF_WIDTH := 0.125
const CONTACT_HALF_LENGTH := 0.5
const CONTACT_HALF_WIDTH := 0.3
const MAX_EDGE_ANGLE := deg_to_rad(58.0)
const BODY_RADIUS := 0.28


class Landing:
	var quality := Quality.CLEAN
	var impact := 0.0
	var yaw_error := 0.0
	var tilt := 0.0
	var air_time := 0.0
	var reason := ""


@export var tuning: RideTuning
## Regular rides left foot forward, goofy right foot forward.
@export var goofy := false

var intent := RideIntent.new()
var stick := TrickStick.new()

var mode := Mode.GROUND
var velocity := Vector3.ZERO
## Orientation of the board, before any lean onto its edge.
var facing := Basis.IDENTITY
var ground_normal := Vector3.UP

## Lean onto the edges, -1 left to 1 right.
var edge := 0.0
var skid := 0.0
var tucked := 0.0
## 1 when the nose leads, -1 when the tail does.
var travel_sign := 1.0
## Sideways push from the snow, in the board's own right direction.
var side_force := 0.0
var snow_force := Vector3.ZERO

var air_time := 0.0
var time_to_land := 0.0
var landing_normal := Vector3.UP
var landing_point := Vector3.ZERO
var takeoff_point := Vector3.ZERO
## Total rotation this jump, in degrees. Positive spin is counterclockwise.
var spin_total := 0.0
var flip_total := 0.0
var spin_rate := 0.0
var flip_rate := 0.0
var switch_at_takeoff := false
var popped_at_takeoff := false

var rail: Rail
var rail_offset := 0.0
var rail_speed := 0.0
var rail_point := Vector3.ZERO
var rail_tangent := Vector3.FORWARD
var grind_time := 0.0

var bail_time := 0.0
## Counts down after a rough landing. The board is loose while it runs.
var wobble := 0.0

var _prev_position := Vector3.ZERO
var _prev_facing := Basis.IDENTITY
var _yaw_rate := 0.0
var _edge_velocity := 0.0
var _skid_dir := 1.0
## Still sideways from braking, even if the brake has been let go.
var _sliding := false
var _lift_demand := 0.0
var _flip_axis := Vector3.RIGHT
var _off_lip_time := 10.0
var _buffered_pop := 10.0
var _pending_charge := 0.0
var _pending_twist := 0.0
var _pending_side := 1.0
var _rail_cooldown := 0.0
var _rail_yaw_rate := 0.0
var _rail_slide := Vector3.ZERO
var _from_rail := false
var _rail_ahead: Rail.Contact
var _rail_ahead_time := 0.0
var _tick := 0
var _ray := PhysicsRayQueryParameters3D.new()
var _sphere := SphereShape3D.new()
var _shape_query := PhysicsShapeQueryParameters3D.new()


func _ready() -> void:
	if tuning == null:
		tuning = RideTuning.new()
	_ray.collision_mask = SNOW_LAYER
	_ray.hit_back_faces = false
	_sphere.radius = BODY_RADIUS
	_shape_query.shape = _sphere
	_shape_query.collision_mask = OBSTACLE_LAYER


# --- Reading the board ------------------------------------------------------

func nose() -> Vector3:
	return -facing.z


## Direction of travel along the board: the nose, or the tail when riding switch.
func travel() -> Vector3:
	return -facing.z * travel_sign


## Which way the rider's chest points.
func chest() -> Vector3:
	return facing.x * (-1.0 if goofy else 1.0)


## True when the rider's weaker foot is leading.
func is_switch() -> bool:
	return travel_sign < 0.0


func speed() -> float:
	return velocity.length()


## Smooth position and rotation for drawing between physics ticks.
func drawn_transform() -> Transform3D:
	var f := clampf(Engine.get_physics_interpolation_fraction(), 0.0, 1.0)
	var q := _prev_facing.get_rotation_quaternion().slerp(facing.get_rotation_quaternion(), f)
	return Transform3D(Basis(q), _prev_position.lerp(global_position, f))


# --- Control ----------------------------------------------------------------

func place(at: Transform3D, with_velocity := Vector3.ZERO) -> void:
	facing = at.basis.orthonormalized()
	global_position = at.origin
	velocity = with_velocity
	mode = Mode.GROUND
	var hit := _probe(at.origin, Vector3.UP, 3.0, 20.0)
	if hit:
		global_position = hit.position
		ground_normal = hit.normal
		facing = _aligned(facing, ground_normal)
	edge = 0.0
	_edge_velocity = 0.0
	skid = 0.0
	_sliding = false
	_yaw_rate = 0.0
	_lift_demand = 0.0
	snow_force = Vector3.ZERO
	side_force = 0.0
	wobble = 0.0
	bail_time = 0.0
	rail = null
	spin_rate = 0.0
	flip_rate = 0.0
	_buffered_pop = 10.0
	_off_lip_time = 10.0
	_from_rail = false
	travel_sign = 1.0
	if velocity.length() > 1.0 and velocity.dot(nose()) < 0.0:
		travel_sign = -1.0
	stick.reset()
	_remember()
	teleported.emit()


func bail(reason: String) -> void:
	if mode == Mode.BAIL:
		return
	mode = Mode.BAIL
	bail_time = 0.0
	side_force = 0.0
	snow_force = Vector3.ZERO
	rail = null
	stick.cancel()
	bailed.emit(reason)


func tick(dt: float) -> void:
	_remember()
	_tick += 1
	_rail_cooldown = maxf(0.0, _rail_cooldown - dt)
	wobble = maxf(0.0, wobble - dt)
	stick.update(intent, tuning.load_time, dt)
	match mode:
		Mode.GROUND:
			_ground_tick(dt)
		Mode.AIR:
			_air_tick(dt)
		Mode.GRIND:
			_grind_tick(dt)
		Mode.BAIL:
			_bail_tick(dt)
	_hit_obstacles()
	facing = facing.orthonormalized()


func _remember() -> void:
	_prev_position = global_position
	_prev_facing = facing


# --- Snow -------------------------------------------------------------------

func _ground_tick(dt: float) -> void:
	var n := ground_normal
	var lean_input := intent.steer.x
	var brake := clampf((intent.steer.y - 0.25) / 0.75, 0.0, 1.0)
	var push := clampf((-intent.steer.y - 0.25) / 0.75, 0.0, 1.0)
	tucked = move_toward(tucked, push, dt * 4.0)

	# Rolling from edge to edge is a spring, so the body has weight.
	var w := tuning.edge_response
	_edge_velocity += ((lean_input - edge) * w * w - _edge_velocity * 2.0 * w) * dt
	edge = clampf(edge + _edge_velocity * dt, -1.0, 1.0)

	velocity = velocity.slide(n)
	var v := velocity.length()
	var forward := nose()
	if skid < 0.1 and v > 0.5:
		var along := velocity.dot(forward) / v
		if absf(along) > 0.35:
			travel_sign = signf(along)
	var going := forward * travel_sign

	# Braking swings the board across the direction of travel.
	if brake > 0.0 and skid < 0.05:
		if absf(lean_input) > 0.3:
			_skid_dir = -signf(lean_input)
		else:
			_skid_dir = travel_sign * (-1.0 if goofy else 1.0)
	skid = move_toward(skid, brake, dt * (5.0 if brake > skid else 7.0))

	var turn := _carve_yaw_rate(v, lerpf(edge, lean_input, tuning.quick_steer))
	var slip := 0.0
	if v > 0.8:
		slip = going.signed_angle_to(velocity, n)
		turn += slip * tuning.self_align * (1.0 - skid)
	if skid > 0.01 and v > 0.8:
		var want := velocity.rotated(n, _skid_dir * deg_to_rad(tuning.skid_angle) * brake)
		var error := going.signed_angle_to(want, n)
		turn = lerpf(turn, clampf(error * tuning.skid_response, -9.0, 9.0), minf(1.0, skid * 2.0))
	# Swing straight before the edge grips again, or it would throw the rider.
	if skid > 0.05:
		_sliding = true
	elif v < 0.8 or (absf(slip) < 0.09 and absf(_yaw_rate) < 0.7):
		_sliding = false
	if _sliding and brake <= 0.0:
		turn = clampf(slip * tuning.skid_response, -9.0, 9.0)
	if wobble > 0.0:
		turn += sin(wobble * 32.0) * wobble * 2.2
	# Kicking the board round is quicker than carving it.
	var response := tuning.turn_response * (2.5 if _sliding else 1.0)
	_yaw_rate = lerpf(_yaw_rate, turn, 1.0 - exp(-response * dt))
	facing = facing.rotated(n, _yaw_rate * dt)

	# The snow only pushes sideways as hard as the edge can hold.
	var right := facing.x
	var sideways := velocity.dot(right)
	var grip := lerpf(tuning.grip_flat, tuning.grip_edge, absf(edge))
	if wobble > 0.0:
		grip *= 0.6
	# Sliding, the board plows straight back along its path instead. Otherwise a
	# light brake would shove the rider off to one side.
	var plow := 1.0 if _sliding else 0.0
	var bite := clampf(-sideways / dt, -grip, grip) * (1.0 - plow)
	var push_back := right * bite
	if plow > 0.0 and v > 0.05:
		var slowing := minf(tuning.brake_force * maxf(skid, absf(sin(slip)) * 0.6), v / dt)
		push_back -= velocity / v * slowing
		var turn_force := lerpf(tuning.carve_force * 0.6, tuning.skid_steer, skid)
		var bend := minf(turn_force, v * deg_to_rad(tuning.pivot_rate))
		push_back += velocity.cross(n).normalized() * lean_input * bend * plow
	velocity += push_back * dt
	var felt := push_back.dot(right)
	side_force = lerpf(side_force, felt, 1.0 - exp(-18.0 * dt))
	snow_force = snow_force.lerp(push_back, 1.0 - exp(-14.0 * dt))

	# Gravity down the slope, then everything that slows the board.
	velocity += (Vector3.DOWN * tuning.gravity).slide(n) * dt
	v = velocity.length()
	if v > 0.001:
		var drag := tuning.air_drag * v * v * lerpf(1.0, tuning.tuck_drag, tucked)
		drag += tuning.glide_friction * tuning.gravity * n.y
		drag += absf(bite) * tuning.carve_scrub
		velocity = velocity.normalized() * maxf(0.0, v - drag * dt)
	if push > 0.0 and v < tuning.push_max_speed and skid < 0.1:
		velocity += going * tuning.push_accel * push * dt

	global_position += velocity * dt

	if stick.popped:
		_queue_pop()
	_buffered_pop += dt
	if _buffered_pop <= tuning.early_pop:
		_do_pop(n)
		return
	_follow_ground(dt)


func _carve_yaw_rate(v: float, amount: float) -> float:
	var lean := signf(amount) * pow(absf(amount), 1.15)
	var curvature := absf(lean) / tuning.carve_radius
	curvature = minf(curvature, absf(lean) * tuning.carve_force / maxf(v * v, 0.01))
	var rate := v * curvature
	var slow := clampf(1.0 - v / tuning.pivot_max_speed, 0.0, 1.0)
	rate = maxf(rate, absf(lean) * deg_to_rad(tuning.pivot_rate) * slow)
	return -signf(lean) * rate


func _follow_ground(dt: float) -> void:
	var fit := _fit_ground(global_position, ground_normal)
	if fit.is_empty():
		_leave_ground(false)
		return
	var n: Vector3 = fit.normal
	var gap := (global_position - (fit.position as Vector3)).dot(n)

	# How hard the legs and gravity would have to pull to keep the board down.
	var demand := velocity.dot(n) / dt
	_lift_demand = lerpf(_lift_demand, demand, 1.0 - exp(-32.0 * dt))
	if gap > 0.3 or (gap > -0.02 and _lift_demand > tuning.gravity * n.y + tuning.leg_absorb):
		_leave_ground(false)
		return

	global_position = fit.position
	var into := velocity.dot(n)
	var flat := velocity.slide(n)
	# Smooth curves keep their speed. Sharp corners take some of it.
	if flat.length() > 0.01 and absf(into) < velocity.length() * 0.18:
		velocity = flat.normalized() * velocity.length()
	else:
		velocity = flat
	ground_normal = n
	facing = _aligned(facing, n)


func _queue_pop() -> void:
	_buffered_pop = 0.0
	_pending_charge = stick.pop_charge
	_pending_twist = stick.pop_twist
	_pending_side = stick.pop_side


func _do_pop(n: Vector3) -> void:
	_buffered_pop = 10.0
	var direction := n.lerp(Vector3.UP, 1.0 - tuning.pop_off_slope).normalized()
	var strength := lerpf(tuning.pop_min, tuning.pop_max, _pending_charge)
	velocity += direction * strength
	if mode == Mode.AIR:
		popped_at_takeoff = true
	else:
		_leave_ground(true)
	spin_rate -= _pending_twist * tuning.pop_spin * lerpf(0.6, 1.0, _pending_charge)
	_off_lip_time = 10.0
	popped.emit(_pending_charge, _pending_side)


func _leave_ground(by_pop: bool) -> void:
	mode = Mode.AIR
	air_time = 0.0
	spin_total = 0.0
	flip_total = 0.0
	spin_rate = rad_to_deg(_yaw_rate) * 0.35
	flip_rate = 0.0
	takeoff_point = global_position
	switch_at_takeoff = is_switch()
	popped_at_takeoff = by_pop
	_off_lip_time = 0.0
	_from_rail = false
	_rail_ahead = null
	_lift_demand = 0.0
	skid = 0.0
	_sliding = false
	snow_force = Vector3.ZERO
	side_force = 0.0
	var level := Vector3(velocity.x, 0.0, velocity.z)
	if level.length() < 0.5:
		level = Vector3(travel().x, 0.0, travel().z)
	_flip_axis = level.normalized().cross(Vector3.UP).normalized()
	_predict_landing()
	launched.emit()


# --- Air --------------------------------------------------------------------

func _air_tick(dt: float) -> void:
	air_time += dt
	_off_lip_time += dt
	_buffered_pop += dt
	time_to_land -= dt
	if _tick % 4 == 0:
		_predict_landing()

	if stick.popped:
		if _off_lip_time <= tuning.late_pop and not popped_at_takeoff:
			_queue_pop()
			_do_pop(ground_normal)
		else:
			_queue_pop()

	edge = move_toward(edge, intent.steer.x * 0.35, dt * 4.0)
	tucked = move_toward(tucked, 0.0, dt * 4.0)
	_turn_in_air(dt)

	velocity.y -= tuning.gravity * dt
	velocity -= velocity * velocity.length() * tuning.air_drag * 0.35 * dt
	var level := Vector3(velocity.x, 0.0, velocity.z)
	if level.length() > 1.0:
		velocity += level.normalized().cross(Vector3.UP) * intent.steer.x * tuning.air_steer * dt

	if _rail_cooldown <= 0.0 and _seek_rail(dt):
		return

	var from := global_position + Vector3.UP * 0.3
	global_position += velocity * dt
	var hit := _cast(from, global_position)
	if hit:
		var n: Vector3 = hit.normal
		if velocity.dot(n) < 0.0:
			_touch_down(hit.position)
		else:
			global_position = (hit.position as Vector3) + n * 0.01


func _turn_in_air(dt: float) -> void:
	var twist := intent.steer.x
	var grabbing := intent.grab_left or intent.grab_right
	if absf(twist) > 0.2:
		var top := tuning.spin_speed * (1.1 if grabbing else 1.0)
		spin_rate = move_toward(spin_rate, -twist * top, tuning.spin_accel * dt)
	else:
		spin_rate *= exp(-tuning.spin_settle * dt)
		_square_up(dt)

	# Only real jumps flip, so a crouch before landing never throws you over.
	var flip := 0.0
	if stick.is_free() and not grabbing and air_time > 0.08 \
			and air_time + time_to_land > tuning.flip_min_air and time_to_land > 0.35:
		flip = intent.trick.y if absf(intent.trick.y) > 0.4 else 0.0
	var upright := rad_to_deg(facing.y.angle_to(Vector3.UP))
	if flip != 0.0:
		flip_rate = move_toward(flip_rate, flip * tuning.flip_speed, tuning.flip_accel * dt)
	elif upright > 95.0 and absf(flip_rate) > 40.0:
		# Past halfway, so carry it round.
		flip_rate = signf(flip_rate) * maxf(absf(flip_rate), tuning.flip_speed * 0.75)
	else:
		flip_rate *= exp(-7.0 * dt)
		_level_out(dt)

	var flip_step := flip_rate * dt
	var spin_step := spin_rate * dt
	flip_total += flip_step
	spin_total += spin_step
	facing = Basis(_flip_axis, deg_to_rad(flip_step)) * facing
	facing = facing * Basis(Vector3.UP, deg_to_rad(spin_step))


## Lean toward the slope we are about to land on.
func _level_out(dt: float) -> void:
	var close := 1.0 - smoothstep(0.15, 0.9, time_to_land)
	var want := Vector3.UP.slerp(landing_normal, close * 0.95)
	var angle := facing.y.angle_to(want)
	if angle < 0.001:
		return
	var axis := facing.y.cross(want)
	if axis.length() < 0.001:
		return
	var step := minf(angle, minf(angle * tuning.level_out, 5.0) * dt)
	facing = Basis(axis.normalized(), step) * facing


## Ease the last part of a spin toward straight, if it is close.
func _square_up(dt: float) -> void:
	if tuning.landing_help <= 0.0:
		return
	if _rail_ahead and _rail_ahead_time < 0.4:
		_square_up_to_rail(dt)
		return
	var window := 0.75 if _from_rail else 0.42
	if time_to_land > window:
		return
	var level := velocity.slide(facing.y)
	if level.length() < 2.0:
		return
	var error := nose().signed_angle_to(level, facing.y)
	if _from_rail:
		# Come off a boardslide the way you went in.
		error = (travel()).signed_angle_to(level, facing.y)
	elif absf(error) > PI * 0.5:
		error = wrapf(error - PI, -PI, PI)
	if _from_rail:
		if absf(error) < deg_to_rad(110.0):
			var out := clampf(rad_to_deg(error) / maxf(time_to_land * 0.8, 0.07), -tuning.spin_speed, tuning.spin_speed)
			spin_rate = lerpf(spin_rate, out, 1.0 - exp(-10.0 * dt))
		return
	# Only so much help, so a badly timed spin still costs you.
	var most := tuning.landing_help / window
	var want := clampf(rad_to_deg(error) / maxf(time_to_land * 0.8, 0.07), -most, most)
	spin_rate = lerpf(spin_rate, want, 1.0 - exp(-10.0 * dt))


## The same help for a rail, settling toward a 50-50 or a boardslide.
func _square_up_to_rail(dt: float) -> void:
	var up := facing.y
	var angle := nose().signed_angle_to(_rail_ahead.tangent.slide(up), up)
	var error := rad_to_deg(wrapf(angle, -PI * 0.25, PI * 0.25))
	var want := clampf(error / maxf(_rail_ahead_time, 0.08), -tuning.spin_speed, tuning.spin_speed)
	spin_rate = lerpf(spin_rate, want, 1.0 - exp(-9.0 * dt))


func _predict_landing() -> void:
	var at := global_position + Vector3.UP * 0.1
	var v := velocity
	var step := 0.06
	var t := 0.0
	while t < 5.0:
		var next := at + v * step + Vector3.DOWN * tuning.gravity * step * step * 0.5
		v.y -= tuning.gravity * step
		var hit := _cast(at, next)
		if hit and v.dot(hit.normal) < 0.0:
			var part := at.distance_to(hit.position) / maxf(at.distance_to(next), 0.001)
			time_to_land = t + step * part
			landing_normal = hit.normal
			landing_point = hit.position
			return
		at = next
		t += step
	time_to_land = t
	landing_normal = Vector3.UP
	landing_point = at


func _touch_down(at: Vector3) -> void:
	global_position = at
	var fit := _fit_ground(at, landing_normal)
	var n: Vector3 = fit.normal if fit else landing_normal

	var report := Landing.new()
	report.air_time = air_time
	report.impact = maxf(0.0, -velocity.dot(n))
	report.tilt = rad_to_deg(facing.y.angle_to(n))
	var along := velocity.slide(n)
	if along.length() > 3.0:
		var flat_nose := nose().slide(n)
		if flat_nose.length() > 0.05:
			var off := rad_to_deg(flat_nose.angle_to(along))
			report.yaw_error = minf(off, 180.0 - off)
	_judge(report, along.length())

	ground_normal = n
	if report.quality == Quality.BAIL:
		velocity = along * 0.75 + n * 1.2
		landed.emit(report)
		bail(report.reason)
		return

	mode = Mode.GROUND
	facing = _aligned(facing, n)
	var forward := along.dot(nose())
	if absf(forward) > 0.2:
		travel_sign = signf(forward)
	velocity = along
	if report.quality == Quality.SKETCHY:
		velocity *= 0.86
		wobble = 0.55
	_yaw_rate = deg_to_rad(spin_rate) * 0.25
	_lift_demand = 0.0
	spin_rate = 0.0
	flip_rate = 0.0
	landed.emit(report)


func _judge(report: Landing, ground_speed: float) -> void:
	# Coming in sideways at walking pace is not a crash.
	var yaw_limit := lerpf(90.0, tuning.bail_yaw, clampf((ground_speed - 3.0) / 5.0, 0.0, 1.0))
	if report.tilt > tuning.bail_tilt:
		report.quality = Quality.BAIL
		report.reason = "NOT UPRIGHT"
	elif report.impact > tuning.bail_impact:
		report.quality = Quality.BAIL
		report.reason = "TOO HARD"
	elif report.yaw_error > yaw_limit:
		report.quality = Quality.BAIL
		report.reason = "CAUGHT AN EDGE"
	elif report.tilt > tuning.clean_tilt or report.yaw_error > tuning.clean_yaw \
			or report.impact > tuning.hard_impact:
		report.quality = Quality.SKETCHY


# --- Rail -------------------------------------------------------------------

## Nudge toward a rail we will nearly hit, and lock on when we reach it.
func _seek_rail(dt: float) -> bool:
	_rail_ahead = null
	for node in get_tree().get_nodes_in_group(Rail.GROUP):
		var r := node as Rail
		var c := r.closest(global_position)
		var level_v := Vector3(velocity.x, 0.0, velocity.z)
		if level_v.length() < 1.5:
			continue
		var level_t := Vector3(c.tangent.x, 0.0, c.tangent.z).normalized()
		var direction := signf(level_v.dot(level_t))
		if level_v.angle_to(level_t * direction) > deg_to_rad(50.0):
			continue

		var offset := global_position - c.point
		var rel_y := velocity.y - c.tangent.y * direction * velocity.length()
		var across := level_t.cross(Vector3.UP)
		var miss := offset.dot(across)
		if c.inside and absf(miss) < tuning.catch_radius and rel_y < 0.6 \
				and offset.y < 0.1 and offset.y > -0.3:
			_catch_rail(c, direction)
			return true

		# Where will we be when we come down to rail height? This starts at the pop,
		# so a small early nudge does the work and nothing snaps sideways late.
		var g := tuning.gravity
		var reach := rel_y * rel_y + 2.0 * g * offset.y
		if tuning.rail_pull <= 0.0 or absf(intent.steer.x) > 0.95 or reach <= 0.0:
			continue
		var fall := (rel_y + sqrt(reach)) / g
		if fall < 0.05 or fall > 1.0:
			continue
		var ahead := r.closest(global_position + velocity * fall)
		if not ahead.inside:
			continue
		var final_miss := miss + velocity.dot(across) * fall
		# Lined up now, or about to be, is close enough. Never both far off.
		if minf(absf(miss), absf(final_miss)) > tuning.rail_pull_range \
				or absf(final_miss) > tuning.rail_pull_range * 2.0:
			continue
		_rail_ahead = ahead
		_rail_ahead_time = fall
		var need := -2.0 * final_miss / (fall * fall)
		velocity += across * clampf(need, -tuning.rail_pull, tuning.rail_pull) * dt
	return false


func _catch_rail(c: Rail.Contact, direction: float) -> void:
	if facing.y.angle_to(Vector3.UP) > deg_to_rad(tuning.bail_tilt):
		bail("CLIPPED THE RAIL")
		return
	mode = Mode.GRIND
	rail = c.rail
	rail_offset = c.offset
	rail_tangent = c.tangent
	rail_point = c.point
	rail_speed = velocity.dot(c.tangent)
	if absf(rail_speed) < 0.5:
		rail_speed = 0.5 * direction
	grind_time = 0.0
	_rail_slide = global_position - c.point
	_rail_yaw_rate = spin_rate * 0.6
	spin_rate = 0.0
	flip_rate = 0.0
	stick.cancel()
	grind_started.emit(c)


## Angle of the board across the rail, in degrees. 0 is a 50-50, 90 a boardslide.
func rail_angle() -> float:
	var going := rail_tangent * signf(rail_speed)
	var up := _rail_up()
	return rad_to_deg(going.signed_angle_to(nose().slide(up), up))


func _rail_up() -> Vector3:
	var side := rail_tangent.cross(Vector3.UP).normalized()
	return side.cross(rail_tangent).normalized()


func _grind_tick(dt: float) -> void:
	grind_time += dt
	rail_speed += -tuning.gravity * rail_tangent.y * dt
	var drag := tuning.rail_friction * tuning.gravity * dt
	rail_speed = move_toward(rail_speed, 0.0, drag)
	rail_offset += rail_speed * dt
	var off_end := rail_offset <= 0.0 or rail_offset >= rail.length
	rail_tangent = rail.tangent_at(rail_offset)
	rail_point = rail.sample(rail_offset)
	_rail_slide *= exp(-14.0 * dt)
	global_position = rail_point + _rail_slide
	velocity = rail_tangent * rail_speed

	var up := _rail_up()
	facing = _aligned(facing, facing.y.slerp(up, 1.0 - exp(-14.0 * dt)))

	var twist := intent.steer.x
	if absf(twist) > 0.3:
		_rail_yaw_rate = move_toward(_rail_yaw_rate, -twist * tuning.rail_spin, 1400.0 * dt)
	else:
		var angle := rail_angle()
		var rest := roundf(angle / 90.0) * 90.0
		_rail_yaw_rate += ((rest - angle) * tuning.rail_settle \
				- _rail_yaw_rate * 1.7 * sqrt(tuning.rail_settle)) * dt
	facing = facing.rotated(up, deg_to_rad(_rail_yaw_rate * dt))
	edge = move_toward(edge, 0.0, dt * 5.0)

	if stick.popped:
		_queue_pop()
		_leave_rail(true)
	elif off_end or absf(rail_speed) < 0.15:
		_leave_rail(false)


func _leave_rail(by_pop: bool) -> void:
	var angle := rail_angle()
	var side_nudge := velocity.normalized().cross(Vector3.UP) * intent.steer.x
	_rail_cooldown = 0.35
	rail = null
	_yaw_rate = 0.0
	ground_normal = _rail_up()
	# Remember which end was leading, so the exit turns back that way.
	travel_sign = 1.0 if absf(angle) <= 92.0 else -1.0
	var carried := _rail_yaw_rate
	if by_pop:
		velocity += side_nudge * 1.3
		_do_pop(Vector3.UP)
	else:
		_leave_ground(false)
	spin_rate += carried
	_from_rail = true
	grind_ended.emit(by_pop)


# --- Crashing ---------------------------------------------------------------

func _bail_tick(dt: float) -> void:
	bail_time += dt
	velocity.y -= tuning.gravity * dt
	global_position += velocity * dt
	var hit := _probe(global_position, Vector3.UP, 1.5, 0.05)
	if hit:
		var n: Vector3 = hit.normal
		global_position = hit.position
		var into := velocity.dot(n)
		velocity = velocity.slide(n)
		if into < -3.0:
			velocity += n * -into * 0.25
		velocity = velocity.move_toward(Vector3.ZERO, 11.0 * dt)
		ground_normal = n
		facing = _aligned(facing, facing.y.slerp(n, 1.0 - exp(-4.0 * dt)))
	var spin := clampf(velocity.length() * 0.12, 0.0, 1.6)
	facing = facing.rotated(facing.y, spin * dt)


## Get back on your feet where you stopped, pointing downhill or the way given.
func stand_up(toward := Vector3.ZERO) -> void:
	var down := toward.slide(ground_normal) if toward != Vector3.ZERO else Vector3.DOWN.slide(ground_normal)
	if down.length() < 0.03:
		down = travel()
	var b := Basis.looking_at(down.normalized(), ground_normal)
	place(Transform3D(b, global_position), down.normalized() * clampf(speed(), 2.5, 9.0))


func _hit_obstacles() -> void:
	if mode == Mode.GRIND:
		return
	_shape_query.transform = Transform3D(Basis.IDENTITY, global_position + Vector3.UP * 0.75)
	var hit := get_world_3d().direct_space_state.get_rest_info(_shape_query)
	if hit.is_empty():
		return
	var n: Vector3 = hit.normal
	n = Vector3(n.x, 0.0, n.z)
	if n.length() < 0.1:
		n = -Vector3(velocity.x, 0.0, velocity.z)
	n = n.normalized()
	var into := -velocity.dot(n)
	global_position += n * 0.04
	if into <= 0.0:
		return
	velocity += n * into * 1.25
	if into > 4.5 and mode != Mode.BAIL:
		bail("HIT SOMETHING")


# --- Helpers ----------------------------------------------------------------

func _probe(at: Vector3, up: Vector3, above: float, below: float) -> Dictionary:
	return _cast(at + up * above, at - up * below)


## A ray running exactly along the edge two triangles share can slip between
## them, so a miss is checked again a hair to the side.
func _cast(from: Vector3, to: Vector3) -> Dictionary:
	var space := get_world_3d().direct_space_state
	_ray.from = from
	_ray.to = to
	var hit := space.intersect_ray(_ray)
	if hit.is_empty():
		_ray.from = from + Vector3(0.0031, 0.0, 0.0017)
		_ray.to = to + Vector3(0.0031, 0.0, 0.0017)
		hit = space.intersect_ray(_ray)
	return hit


## Fit a plane under the whole board, so small bumps do not jolt it.
func _fit_ground(at: Vector3, up: Vector3) -> Dictionary:
	var centre := _probe(at, up, 0.8, 1.0)
	if centre.is_empty():
		return {}
	var c: Vector3 = centre.position
	var forward := nose().slide(up).normalized()
	var right := forward.cross(up).normalized()
	var ahead := _edge_point(c, forward * CONTACT_HALF_LENGTH, up)
	var behind := _edge_point(c, -forward * CONTACT_HALF_LENGTH, up)
	var to_right := _edge_point(c, right * CONTACT_HALF_WIDTH, up)
	var to_left := _edge_point(c, -right * CONTACT_HALF_WIDTH, up)
	var n := (to_right - to_left).cross(ahead - behind)
	if n.length() < 0.0001:
		n = centre.normal
	n = n.normalized()
	if n.dot(up) < 0.0:
		n = -n
	return {"position": c, "normal": n}


## A point under one end of the board. Falls back to the board's own plane where
## the snow drops away, as it does over a lip.
func _edge_point(centre: Vector3, reach: Vector3, up: Vector3) -> Vector3:
	var hit := _probe(centre + reach, up, 0.45, 0.45)
	if hit.is_empty():
		return centre
	var p: Vector3 = hit.position
	if absf((p - centre).dot(up)) > 0.3:
		return centre
	return p


## The same heading, laid onto a new surface.
func _aligned(b: Basis, up: Vector3) -> Basis:
	up = up.normalized()
	var forward := (-b.z).slide(up)
	if forward.length() < 0.01:
		forward = b.y.slide(up)
	return Basis.looking_at(forward.normalized(), up)
