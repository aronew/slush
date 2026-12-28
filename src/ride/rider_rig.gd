class_name RiderRig
extends Node3D
## The rider, posed by the physics. No animation clips: the lean comes from the
## real cornering force, the legs from what the snow is doing, and springs give
## the rest its weight. The model and its bones come from tools/look/make_player.py,
## which uses the same measurements as the constants below.

const MODEL := preload("res://art/models/player.glb")
const FOLDS := preload("res://art/models/player_folds.json")

const THIGH := 0.43
const SHIN := 0.43
const UPPER_ARM := 0.29
const FOREARM := 0.27
## Hips to waist, waist to chest, chest to neck.
const SPINE: Array[float] = [0.16, 0.15, 0.19]
const SHOULDER := 0.185
const STANCE := 0.27
const ANKLE_HEIGHT := 0.12

## How the body tweaks for each grab. bend: forward fold of the back, open: how far
## the chest turns downhill, reach: lean toward the tail, all in degrees; roll:
## toe edge down, pitch: nose up, in radians; shift: hips toward the
## tail, sit: hips over the toes, in metres.
const GRABS := {
	"INDY": {"bend": 56.0, "open": 30.0, "reach": 0.0, "roll": -0.10, "pitch": 0.0, "shift": 0.0, "sit": 0.0},
	"STALEFISH": {"bend": 53.0, "open": 0.0, "reach": 17.0, "roll": 0.35, "pitch": 0.00, "shift": 0.03, "sit": -0.06},
	"TAIL GRAB": {"bend": 46.0, "open": 34.0, "reach": 34.0, "roll": 0.0, "pitch": -0.34, "shift": 0.16, "sit": 0.0},
	"MELON": {"bend": 53.0, "open": -3.0, "reach": -19.0, "roll": 0.50, "pitch": 0.04, "shift": 0.02, "sit": -0.03},
	"METHOD": {"bend": 31.0, "open": 1.0, "reach": -25.0, "roll": 0.75, "pitch": 0.16, "shift": 0.09, "sit": 0.05},
	"MUTE": {"bend": 58.0, "open": -22.0, "reach": -6.0, "roll": -0.10, "pitch": 0.0, "shift": 0.0, "sit": 0.0},
	"NOSE GRAB": {"bend": 46.0, "open": -12.0, "reach": -34.0, "roll": 0.0, "pitch": 0.34, "shift": -0.16, "sit": 0.0},
}
## From the wrist to the middle of the closed fingers.
const GRASP := 0.10

@export var board: BoardBody

## What the hands are doing right now, for the trick names.
var grab := ""

var _board_node := Node3D.new()
var _deck: Node3D
var _skeleton: Skeleton3D
var _bones := {}
var _rest := {}
## Where every bone is right now, in the world.
var _joints := {}
var _cloth: Array[MeshInstance3D] = []
var _regions: Array[Dictionary] = []

var _lean := Spring.new(Vector3.UP, 130.0, 0.85)
var _hips := Spring.new(Vector3(0, 0.8, 0), 210.0, 0.62)
var _spine := Spring.new(Vector3.UP, 110.0, 0.7)
var _chest := Spring.new(Vector3.RIGHT, 90.0, 0.75)
var _hand_front := Spring.new(Vector3.ZERO, 85.0, 0.55)
var _hand_rear := Spring.new(Vector3.ZERO, 75.0, 0.52)
## x: roll onto the edge, y: nose-up pitch, z: spare.
var _tilt := Spring.new(Vector3.ZERO, 260.0, 0.75)
var _look := Vector3.FORWARD
## How far the hood has swung back (x) and sideways (y).
var _hood := Spring.new(Vector3.ZERO, 160.0, 0.32)
var _neck_was := Vector3.ZERO
var _neck_going := Vector3.ZERO
var _grip := 0.0
## Snow stuck to the clothes after a fall. It shakes off as you ride on.
var _caked := 0.0
## Seconds on this rail, for the balancing.
var _on_rail_for := 0.0
var _since_pop := 10.0
var _pop_side := 1.0
## Just put somewhere new, so the arms start in their pose and do not swing to it.
var _placed := true
var _tumble := 0.0
var _tumble_axis := Vector3.RIGHT


func _ready() -> void:
	_build()
	# Layer 2 as well, so a fill light can lift the rider without the snow.
	for mesh: MeshInstance3D in find_children("*", "MeshInstance3D", true, false):
		mesh.layers = 1 | 2
	board.landed.connect(_on_landed)
	board.popped.connect(_on_popped)
	board.teleported.connect(_on_teleported)
	board.bailed.connect(_on_bailed)
	board.grind_started.connect(func(_c: Rail.Contact) -> void:
		_hips.velocity.y -= 1.6
		_on_rail_for = 0.0)


func _process(dt: float) -> void:
	if dt > 0.0:
		pose(minf(dt, 0.05))


## World position of the hips, which the camera frames.
func hips() -> Vector3:
	return joint("pelvis").origin


## Where a bone is in the world: "head", "hand_l", "foot_r" and so on.
func joint(bone: String) -> Transform3D:
	return _joints.get(bone, Transform3D(Basis(), board.global_position))


func board_transform() -> Transform3D:
	return _board_node.global_transform


func pose(dt: float) -> void:
	_since_pop += dt
	var base := board.drawn_transform()
	if board.mode == BoardBody.Mode.BAIL:
		base = _tumbled(base, dt)
	var ahead := -base.basis.z
	var right := base.basis.x
	var up := base.basis.y
	var side := -1.0 if board.goofy else 1.0
	var chest_out := right * side
	var lead := board.travel_sign
	var on_snow := board.mode == BoardBody.Mode.GROUND
	var in_air := board.mode == BoardBody.Mode.AIR
	var on_rail := board.mode == BoardBody.Mode.GRIND
	var crashed := board.mode == BoardBody.Mode.BAIL

	var grabbing := in_air and (board.intent.grab_left or board.intent.grab_right)
	_pick_grab(grabbing)
	var tweak: Dictionary = GRABS.get(grab, GRABS["INDY"])
	# Let the tweak go in time to land flat.
	var tweaked := smoothstep(0.08, 0.34, board.time_to_land) if grabbing else 0.0

	# Rocking over the rail: one hand goes up as the shoulders tip the other way.
	_on_rail_for += dt
	var balance := 0.0
	if on_rail:
		balance = 0.72 * sin(_on_rail_for * 2.3) + 0.28 * sin(_on_rail_for * 3.9)

	# --- Lean: stand along the force the snow is really giving.
	var force := up * board.tuning.gravity * 0.95
	if on_snow:
		force += board.snow_force * 0.9
	var lean_world := force.normalized()
	var lean_local := base.basis.inverse() * lean_world
	if in_air:
		lean_local = Vector3(0.0, 1.0, 0.0)
	var lean := _lean.toward(lean_local, dt).normalized()

	# --- Board: roll onto the working edge, pitch when popping.
	var push := board.side_force / board.tuning.gravity
	var roll := clampf(push * 0.62 + board.edge * 0.22, -1.0, 1.0) * BoardBody.MAX_EDGE_ANGLE
	if not on_snow:
		roll = board.edge * 0.35
	var pitch := 0.0
	if _since_pop < 0.17:
		pitch = 0.42 * _pop_side * lead
	elif on_snow and board.stick.loading:
		pitch = 0.05 * board.stick.side * board.stick.charge * lead
	roll += float(tweak.roll) * side * tweaked
	pitch += float(tweak.pitch) * tweaked
	var tilt := _tilt.toward(Vector3(roll, pitch, 0.0), dt)
	var tilted := base.basis * Basis(Vector3.FORWARD, tilt.x) * Basis(Vector3.RIGHT, tilt.y)
	var lift := absf(sin(tilt.x)) * BoardBody.HALF_WIDTH + 0.012
	if on_rail:
		lift = 0.012
	# Tip up off the tail or nose, not through the snow.
	lift += absf(sin(tilt.y)) * STANCE * 1.9
	var deck := Transform3D(tilted, base.origin + up * lift)
	_board_node.global_transform = deck

	# --- Crouch.
	var crouch := 0.30 + 0.14 * absf(board.edge)
	crouch = maxf(crouch, board.tucked * 0.72)
	crouch = maxf(crouch, board.skid * 0.42)
	if board.stick.loading:
		crouch = maxf(crouch, lerpf(0.42, 0.95, board.stick.charge))
	if on_rail:
		crouch = maxf(crouch, 0.34)
	if in_air:
		var sucked_up := 0.62 if board.air_time > 0.1 else 0.1
		crouch = lerpf(0.16, sucked_up, smoothstep(0.10, 0.42, board.time_to_land))
		if grabbing:
			crouch = 1.0
	if board.wobble > 0.0:
		crouch = maxf(crouch, 0.72)

	# Everything below lives in a frame that leans with the body.
	var frame := _lean_frame(base.basis, lean)
	var stand := lerpf(0.88, 0.40, crouch)
	var weight := 0.0
	if board.stick.loading:
		weight = -0.13 * board.stick.side * board.stick.charge * lead
	var speed_shift := 0.05 * lead
	var hips_local := Vector3(side * (-0.05 - 0.13 * crouch + float(tweak.sit) * tweaked), stand - absf(float(tweak.sit)) * 0.35 * tweaked, -(weight + speed_shift) + float(tweak.shift) * tweaked)
	if crashed:
		hips_local = Vector3(0.0, 0.42, 0.0)
	hips_local = _hips.toward(hips_local, dt)
	hips_local.y = clampf(hips_local.y, 0.27, 0.95)
	var pelvis := deck.origin + frame * hips_local

	# --- Upper body.
	var bend := deg_to_rad(lerpf(8.0, 46.0, crouch) + board.tucked * 16.0)
	if grabbing:
		bend = deg_to_rad(tweak.bend)
	var spin := clampf(board.spin_rate / board.tuning.spin_speed, -1.0, 1.0) if in_air else 0.0
	var spine_local := Vector3(side * sin(bend), cos(bend), -0.10 * lead)
	if on_snow:
		spine_local.x -= board.edge * 0.16
	if on_rail:
		spine_local += Vector3(side * 0.05, 0.0, 0.24 * balance)
	if grabbing:
		spine_local.z = tan(deg_to_rad(tweak.reach))
	if crashed:
		spine_local = Vector3(sin(board.bail_time * 6.0) * 0.6, 0.7, cos(board.bail_time * 5.0) * 0.6)
	var spine := frame * _spine.toward(spine_local.normalized(), dt).normalized()

	# The chest opens toward where the rider is going, and leads into spins.
	var open := deg_to_rad(30.0) * side * lead
	if board.stick.loading:
		open += board.stick.charge * deg_to_rad(32.0) * board.intent.steer.x
	open += deg_to_rad(38.0) * spin
	if on_snow:
		open -= board.edge * deg_to_rad(16.0)
	if grabbing:
		open = deg_to_rad(tweak.open) * side
	var chest_local := Vector3(side, 0.0, 0.0).rotated(Vector3.UP, open)
	var chest_dir := (frame * _chest.toward(chest_local, dt)).slide(spine).normalized()
	# The back curls: the hips lean least and the chest most.
	var hips_up := _blend(frame.y, spine, 0.30)
	var waist_up := _blend(hips_up, spine, 0.55)
	var hips_out := _blend(chest_out, chest_dir, 0.30)
	var waist_out := _blend(chest_out, chest_dir, 0.65)
	var waist := pelvis + hips_up * SPINE[0]
	var chest := waist + waist_up * SPINE[1]
	var neck := chest + spine * SPINE[2]
	var shoulders := chest_dir.cross(spine).normalized() * side
	# shoulders points from the rear shoulder to the front one.
	if shoulders.dot(ahead) < 0.0:
		shoulders = -shoulders
	var front_shoulder := neck + shoulders * SHOULDER - spine * 0.05
	var rear_shoulder := neck - shoulders * SHOULDER - spine * 0.05

	_place("pelvis", pelvis, _frame_of(hips_up, hips_out))
	_place("belly", waist, _frame_of(waist_up, waist_out))
	_place("chest", chest, _frame_of(spine, chest_dir))
	_swing_hood(neck, _frame_of(spine, chest_dir), dt)

	# --- Head: eyes on the line, or on the landing.
	var look_at := board.velocity
	if look_at.length() < 1.0:
		look_at = ahead * lead
	if in_air and board.air_time > 0.2:
		look_at = board.landing_point - neck
	if crashed:
		look_at = chest_dir
	_look = _blend(_look, look_at.normalized(), 1.0 - exp(-9.0 * dt)) \
			if _look.angle_to(look_at) < 3.0 else look_at.normalized()
	var face := _limit_turn(chest_dir, _look, spine, 1.35)
	var head := neck + _blend(spine, Vector3.UP, 0.35) * 0.178 + face * 0.02
	_place("head", head, _frame_of(_blend(spine, Vector3.UP, 0.5), face))

	# --- Legs.
	var hip_line := hips_out.cross(hips_up).normalized() * 0.09
	hip_line *= 1.0 if hip_line.dot(ahead) > 0.0 else -1.0
	var hip_front := pelvis + hip_line
	var hip_rear := pelvis - hip_line
	var foot_front := deck * Vector3(0.0, ANKLE_HEIGHT, -STANCE)
	var foot_rear := deck * Vector3(0.0, ANKLE_HEIGHT, STANCE)
	# The left foot is the front foot, unless riding goofy.
	var front := "_r" if board.goofy else "_l"
	var rear := "_l" if board.goofy else "_r"
	_leg(front, hip_front, foot_front, chest_out * 1.0 + ahead * 0.55 + up * 0.2)
	_leg(rear, hip_rear, foot_rear, chest_out * 1.0 - ahead * 0.42 + up * 0.2)

	# --- Arms.
	var spread := 0.0
	if in_air:
		spread = 0.55
	elif on_rail:
		spread = 0.75
	elif on_snow:
		spread = 0.28 * absf(board.edge) + board.skid * 0.45 + minf(board.wobble * 2.0, 0.8)
	var tuck := board.tucked
	var sway := sin(Time.get_ticks_msec() * 0.0021) * 0.015
	var front_rest := Vector3(side * lerpf(0.20, 0.30, tuck), -0.36 + spread * 0.36 + sway,
			-lerpf(0.22, 0.06, tuck) - spread * 0.24)
	var rear_rest := Vector3(side * lerpf(0.12, 0.30, tuck) - side * spread * 0.05,
			-0.36 + spread * 0.42 - sway, lerpf(0.22, 0.04, tuck) + spread * 0.24)
	if on_rail:
		front_rest += Vector3(0.0, 0.20 * balance, -0.06)
		rear_rest += Vector3(0.0, -0.20 * balance, 0.06)
	if board.stick.loading and on_snow:
		front_rest += Vector3(0.0, -0.10, 0.10) * board.stick.charge
		rear_rest += Vector3(side * -0.18, -0.06, 0.12) * board.stick.charge
	if _since_pop < 0.28:
		front_rest += Vector3(0.0, 0.42, -0.05)
		rear_rest += Vector3(0.0, 0.30, 0.05)
	if crashed:
		var t := board.bail_time * 9.0
		front_rest = Vector3(sin(t) * 0.4, cos(t * 1.3) * 0.4, -0.2)
		rear_rest = Vector3(cos(t * 1.1) * 0.4, sin(t * 0.9) * 0.4, 0.2)
	var front_target := front_rest
	var rear_target := rear_rest
	var into_frame := frame.inverse()
	if grabbing:
		var from := front_shoulder if _front_hand_grabs() else rear_shoulder
		var edge := deck * _grab_point()
		var point := into_frame * (edge + (from - edge).normalized() * GRASP - from)
		if _front_hand_grabs():
			front_target = point
			rear_target = Vector3(-side * 0.22, 0.30, 0.42)
		else:
			rear_target = point
			front_target = Vector3(-side * 0.10, 0.28, -0.42)
	if _placed:
		_hand_front.snap(front_target)
		_hand_rear.snap(rear_target)
		_placed = false
	var front_hand := front_shoulder + frame * _hand_front.toward(front_target, dt)
	var rear_hand := rear_shoulder + frame * _hand_rear.toward(rear_target, dt)
	var elbow_out := -chest_dir * 0.5 - spine * 0.7
	_grip = lerpf(_grip, 1.25 if grabbing else lerpf(0.55, 0.20, clampf(spread, 0.0, 1.0)), 1.0 - exp(-14.0 * dt))
	_arm(front, front_shoulder, front_hand, elbow_out + shoulders * 0.5, _grip if not grabbing or _front_hand_grabs() else 0.3)
	_arm(rear, rear_shoulder, rear_hand, elbow_out - shoulders * 0.5, _grip if not grabbing or not _front_hand_grabs() else 0.3)
	_caked = clampf(_caked + dt * (1.6 if crashed and board.speed() > 1.0 else -0.07), 0.0, 1.0)
	_dress(base.origin, board.speed())


## Roll the whole rider over the snow, ending the right way up.
func _tumbled(base: Transform3D, dt: float) -> Transform3D:
	var pace := board.speed()
	if pace > 5.0:
		_tumble += minf(pace * 0.62, 10.0) * dt
	else:
		_tumble = lerpf(_tumble, ceilf(_tumble / TAU - 0.05) * TAU, 1.0 - exp(-6.0 * dt))
	var up := base.basis.y
	var middle := base.origin + up * lerpf(0.42, 0.80, absf(sin(_tumble)))
	var turned := Basis(_tumble_axis, -_tumble) * base.basis
	return Transform3D(turned, middle - turned.y * 0.42)


# --- Grabs ------------------------------------------------------------------

func _front_hand_grabs() -> bool:
	# The left hand is the front hand for a regular rider.
	return board.intent.grab_left != board.goofy


func _pick_grab(active: bool) -> void:
	if not active:
		grab = ""
		return
	var pick := board.intent.trick
	var toe := pick.x * (-1.0 if board.goofy else 1.0)
	if _front_hand_grabs():
		grab = "MELON"
		if pick.y < -0.5:
			grab = "NOSE GRAB"
		elif pick.y > 0.5:
			grab = "METHOD"
		elif toe > 0.5:
			grab = "MUTE"
	else:
		grab = "INDY"
		if pick.y > 0.5:
			grab = "TAIL GRAB"
		elif toe < -0.5:
			grab = "STALEFISH"


func _grab_point() -> Vector3:
	var side := -1.0 if board.goofy else 1.0
	var toe := side * 0.13
	match grab:
		"NOSE GRAB":
			return Vector3(0.0, 0.05, -0.70)
		"TAIL GRAB":
			return Vector3(0.0, 0.05, 0.70)
		"MELON", "METHOD":
			return Vector3(-toe, 0.0, -0.06)
		"MUTE":
			return Vector3(toe, 0.0, -0.08)
		"STALEFISH":
			return Vector3(-toe, 0.0, 0.08)
	return Vector3(toe, 0.0, 0.06)


# --- Events -----------------------------------------------------------------

func _on_popped(charge: float, side: float) -> void:
	_since_pop = 0.0
	_pop_side = side
	_hips.velocity.y += 2.0 + charge * 2.0


func _on_landed(report: BoardBody.Landing) -> void:
	_hips.velocity.y -= clampf(report.impact * 0.85, 0.4, 8.0)
	_spine.velocity += Vector3(1.0 if not board.goofy else -1.0, 0.0, 0.0) * report.impact * 0.25
	_hand_front.velocity.y -= report.impact * 0.35
	_hand_rear.velocity.y -= report.impact * 0.35


func _on_bailed(_reason: String) -> void:
	_tumble = 0.0
	var going := Vector3(board.velocity.x, 0.0, board.velocity.z)
	if going.length() < 0.5:
		going = board.travel()
	# Mostly head over heels, with some sideways roll.
	_tumble_axis = going.normalized().cross(Vector3.UP).rotated(Vector3.UP, 0.5).normalized()


func _on_teleported() -> void:
	_tilt.snap(Vector3.ZERO)
	_lean.snap(Vector3.UP)
	_hips.velocity = Vector3.ZERO
	_since_pop = 10.0
	_placed = true


# --- Posing helpers ---------------------------------------------------------

## Turns one direction toward another. Unlike slerp() this is safe when they are
## already the same.
func _blend(from: Vector3, to: Vector3, amount: float) -> Vector3:
	var between := from.lerp(to, amount)
	return between.normalized() if between.length_squared() > 1e-6 else to


func _lean_frame(base: Basis, lean_local: Vector3) -> Basis:
	var up := (base * lean_local).normalized()
	var ahead := (-base.z).slide(up).normalized()
	return Basis.looking_at(ahead, up)


## Y along the spine, -Z out of the chest.
func _frame_of(up: Vector3, front: Vector3) -> Basis:
	return Basis.looking_at(front.slide(up).normalized(), up)


func _limit_turn(from: Vector3, to: Vector3, up: Vector3, most: float) -> Vector3:
	var flat := to.slide(up)
	if flat.length() < 0.01:
		return from
	var angle := clampf(from.signed_angle_to(flat, up), -most, most)
	var dip := clampf(to.normalized().dot(up), -0.6, 0.4)
	return (from.rotated(up, angle) + up * dip).normalized()


func _place(bone: String, at: Vector3, b: Basis) -> void:
	_joints[bone] = Transform3D(b, at)


## Two-bone reach from a to b, bending toward pole. Returns the joint, the end
## and the way the joint points.
func _reach(a: Vector3, b: Vector3, upper: float, lower: float, pole: Vector3) -> Array[Vector3]:
	var span := b - a
	var reach := clampf(span.length(), 0.08, (upper + lower) * 0.998)
	var along := span.normalized()
	b = a + along * reach
	var cosine := clampf((upper * upper + reach * reach - lower * lower) / (2.0 * upper * reach), -1.0, 1.0)
	var out := pole.slide(along)
	out = out.normalized() if out.length() > 0.001 else along.cross(Vector3.UP).normalized()
	return [a + along * upper * cosine + out * upper * sqrt(maxf(0.0, 1.0 - cosine * cosine)), b, out]


func _leg(s: String, hip: Vector3, foot: Vector3, pole: Vector3) -> void:
	var r := _reach(hip, foot, THIGH, SHIN, pole)
	_place("thigh" + s, hip, _bone_basis(r[0] - hip, r[2]))
	_place("shin" + s, r[0], _bone_basis(r[1] - r[0], r[2]))
	_place("foot" + s, r[1], _board_node.global_basis * _stance())


func _arm(s: String, shoulder: Vector3, hand: Vector3, pole: Vector3, grip: float) -> void:
	var r := _reach(shoulder, hand, UPPER_ARM, FOREARM, pole)
	var arm := _bone_basis(r[0] - shoulder, r[2])
	var fore := _bone_basis(r[1] - r[0], r[2])
	# The shoulder swings with the arm but never twists, and the sleeve between
	# them takes half the twist, so the cloth winds up instead of pinching.
	var chest: Basis = _joints["chest"].basis
	var rest_arm: Basis = _rest["chest"].basis.inverse() * _rest["arm" + s].basis
	var swung := chest * Basis(Quaternion(-rest_arm.y, (chest.inverse() * -arm.y).normalized()))
	var untwisted := swung * rest_arm
	var twist := untwisted.x.signed_angle_to(arm.x, arm.y)
	_place("delt" + s, shoulder, swung)
	_place("twist" + s, shoulder, Basis(arm.y.normalized(), twist * 0.5) * untwisted)
	_place("arm" + s, shoulder, arm)
	_place("fore" + s, r[0], fore)
	_place("hand" + s, r[1], fore)
	# Fingers close toward the palm.
	_place("fingers" + s, r[1] - fore.y * 0.085, Basis(fore.z, grip * (-1.0 if s == "_l" else 1.0)) * fore)


## The hood hangs off the collar and swings when the rider is thrown around.
func _swing_hood(neck: Vector3, chest: Basis, dt: float) -> void:
	var going := (neck - _neck_was) / maxf(dt, 0.001)
	if not _placed:
		var shove := chest.inverse() * (going - _neck_going).limit_length(6.0)
		_hood.velocity += Vector3(-shove.y, shove.x, 0.0) * 1.1
	else:
		_hood.snap(Vector3.ZERO)
		going = Vector3.ZERO
	_neck_was = neck
	_neck_going = going
	var swing := _hood.toward(Vector3.ZERO, dt)
	_place("hood", neck, chest * Basis(Vector3.RIGHT, clampf(swing.x, -0.30, 0.45)) * Basis(Vector3.UP, clampf(swing.y, -0.3, 0.3)))


## The model stands across the board; this turns it to face its toe edge.
func _stance() -> Basis:
	return Basis(Vector3.UP, PI * 0.5 if board.goofy else -PI * 0.5)


## Send the bones to the model, and fold the cloth to suit the pose.
func _dress(near: Vector3, speed: float) -> void:
	# Kept close by, so the skinning stays exact far from the world's middle.
	_skeleton.global_transform = Transform3D(Basis(), near)
	_deck.transform = Transform3D(_stance(), Vector3.ZERO)
	for bone: String in _bones:
		var at: Transform3D = _joints[bone]
		_skeleton.set_bone_pose(_bones[bone], Transform3D(at.basis, at.origin - near))
	for region in _regions:
		_fold(region)
	var wind := clampf((speed - 3.0) / 22.0, 0.0, 1.0)
	for part in _cloth:
		part.set_instance_shader_parameter("wind", wind)
		part.set_instance_shader_parameter("caked", _caked)


## Fade in the fold shapes that were settled in poses like this one.
func _fold(region: Dictionary) -> void:
	var near := PackedFloat32Array()
	var directions := PackedVector3Array()
	for want: Array in region.bones:
		directions.append(_joints[want[1]].basis.inverse() * _joints[want[0]].basis[int(want[2])])
	for sample: Array in region.samples:
		var apart := 0.0
		for i in directions.size():
			apart += directions[i].distance_squared_to(Vector3(sample[i * 3], sample[i * 3 + 1], sample[i * 3 + 2]))
		near.append(exp(-apart / (2.0 * region.width * region.width)))
	var amounts := PackedFloat32Array()
	var total := 0.0
	for k in region.keys.size():
		var amount := 0.0
		for i in near.size():
			amount += near[i] * float(region.mix[i][k])
		amounts.append(clampf(amount, 0.0, 1.0))
		total += amounts[k]
	for k in amounts.size():
		region.part.set_blend_shape_value(region.keys[k], amounts[k] / maxf(total, 1.0))


## -Y runs down the bone, so meshes hang from their joint.
func _bone_basis(along: Vector3, out: Vector3) -> Basis:
	var y := -along.normalized()
	var z := -out.slide(y).normalized()
	return Basis(y.cross(z).normalized(), y, z)


# --- Model ------------------------------------------------------------------

func _build() -> void:
	add_child(_board_node)
	var model := MODEL.instantiate()
	add_child(model)
	LookKit.dress(model)
	_skeleton = model.find_children("*", "Skeleton3D", true, false)[0]
	for i in _skeleton.get_bone_count():
		var bone := _skeleton.get_bone_name(i)
		_bones[bone] = i
		_rest[bone] = _skeleton.get_bone_global_rest(i)
		_joints[bone] = _rest[bone]
	_deck = model.find_child("board", true, false) as Node3D
	_deck.reparent(_board_node, false)
	for part: MeshInstance3D in _skeleton.find_children("*", "MeshInstance3D", true, false):
		# Bones carry it far from where it was modelled, so tell the culling.
		part.custom_aabb = AABB(Vector3(-1.5, -1.0, -1.5), Vector3(3.0, 3.5, 3.0))
		for i in part.mesh.get_surface_count():
			if part.get_active_material(i) is ShaderMaterial and not part in _cloth:
				_cloth.append(part)
	for table: Dictionary in FOLDS.data.regions:
		var region := table.duplicate()
		region.part = model.find_child(table.mesh, true, false)
		region.keys = table.shapes.map(func(title: String) -> int: return region.part.find_blend_shape_by_name(title))
		_regions.append(region)
