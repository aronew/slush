class_name RiderRig
extends Node3D
## A stand-in rider posed by the physics. No animation clips: the lean comes from
## the real cornering force, the legs from what the snow is doing, and springs
## give the rest its weight. The real character replaces the shapes later.

const THIGH := 0.43
const SHIN := 0.43
const UPPER_ARM := 0.29
const FOREARM := 0.27
const SPINE := 0.46
const STANCE := 0.27
const ANKLE_HEIGHT := 0.12
const BOARD_LENGTH := 1.56

@export var board: BoardBody

## What the hands are doing right now, for the trick names.
var grab := ""

var _board_node := Node3D.new()
var _parts := {}

var _lean := Spring.new(Vector3.UP, 130.0, 0.85)
var _hips := Spring.new(Vector3(0, 0.8, 0), 210.0, 0.62)
var _spine := Spring.new(Vector3.UP, 110.0, 0.7)
var _chest := Spring.new(Vector3.RIGHT, 90.0, 0.75)
var _hand_front := Spring.new(Vector3.ZERO, 85.0, 0.55)
var _hand_rear := Spring.new(Vector3.ZERO, 75.0, 0.52)
## x: roll onto the edge, y: nose-up pitch, z: spare.
var _tilt := Spring.new(Vector3.ZERO, 260.0, 0.75)
var _look := Vector3.FORWARD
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
	board.grind_started.connect(func(_c: Rail.Contact) -> void: _hips.velocity.y -= 1.6)


func _process(dt: float) -> void:
	if dt > 0.0:
		pose(minf(dt, 0.05))


## World position of the hips, which the camera frames.
func hips() -> Vector3:
	return (_parts["pelvis"] as Node3D).global_position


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
		crouch = maxf(crouch, 0.46)
	var grabbing := in_air and (board.intent.grab_left or board.intent.grab_right)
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
	var hips_local := Vector3(side * (-0.05 - 0.13 * crouch), stand, -(weight + speed_shift))
	if crashed:
		hips_local = Vector3(0.0, 0.42, 0.0)
	hips_local = _hips.toward(hips_local, dt)
	hips_local.y = clampf(hips_local.y, 0.27, 0.95)
	var pelvis := deck.origin + frame * hips_local

	# --- Upper body.
	var bend := deg_to_rad(lerpf(8.0, 46.0, crouch) + board.tucked * 16.0)
	if grabbing:
		bend = deg_to_rad(56.0)
	var spin := clampf(board.spin_rate / board.tuning.spin_speed, -1.0, 1.0) if in_air else 0.0
	var spine_local := Vector3(side * sin(bend), cos(bend), -0.10 * lead)
	if on_snow:
		spine_local.x -= board.edge * 0.16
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
	var chest_local := Vector3(side, 0.0, 0.0).rotated(Vector3.UP, open)
	var chest_dir := (frame * _chest.toward(chest_local, dt)).slide(spine).normalized()
	var neck := pelvis + spine * SPINE
	var shoulders := chest_dir.cross(spine).normalized() * side
	# shoulders points from the rear shoulder to the front one.
	if shoulders.dot(ahead) < 0.0:
		shoulders = -shoulders
	var front_shoulder := neck + shoulders * 0.19 - spine * 0.05
	var rear_shoulder := neck - shoulders * 0.19 - spine * 0.05

	_place("pelvis", pelvis, _frame_of(spine, chest_dir))
	_place("torso", pelvis.lerp(neck, 0.5), _frame_of(spine, chest_dir))
	_place("hood", neck + spine * 0.03 - chest_dir * 0.06, _frame_of(spine, chest_dir))

	# --- Head: eyes on the line, or on the landing.
	var look_at := board.velocity
	if look_at.length() < 1.0:
		look_at = ahead * lead
	if in_air and board.air_time > 0.2:
		look_at = board.landing_point - neck
	if crashed:
		look_at = chest_dir
	_look = _look.slerp(look_at.normalized(), 1.0 - exp(-9.0 * dt)).normalized() \
			if _look.angle_to(look_at) < 3.0 else look_at.normalized()
	var face := _limit_turn(chest_dir, _look, spine, 1.35)
	var head := neck + spine.slerp(Vector3.UP, 0.35).normalized() * 0.19 + face * 0.02
	_place("head", head, _frame_of(spine.slerp(Vector3.UP, 0.5).normalized(), face))

	# --- Legs.
	var hip_front := pelvis + ahead * 0.09
	var hip_rear := pelvis - ahead * 0.09
	var foot_front := deck * Vector3(0.0, ANKLE_HEIGHT, -STANCE)
	var foot_rear := deck * Vector3(0.0, ANKLE_HEIGHT, STANCE)
	_limb("front_leg", hip_front, foot_front, THIGH, SHIN, chest_out * 1.0 + ahead * 0.55 + up * 0.2)
	_limb("rear_leg", hip_rear, foot_rear, THIGH, SHIN, chest_out * 1.0 - ahead * 0.42 + up * 0.2)

	# --- Arms.
	_pick_grab(grabbing)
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
		var point := into_frame * (deck * _grab_point() - (front_shoulder if _front_hand_grabs() else rear_shoulder))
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
	_limb("front_arm", front_shoulder, front_hand, UPPER_ARM, FOREARM, elbow_out + shoulders * 0.5)
	_limb("rear_arm", rear_shoulder, rear_hand, UPPER_ARM, FOREARM, elbow_out - shoulders * 0.5)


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


func _place(part: String, at: Vector3, b: Basis) -> void:
	(_parts[part] as Node3D).global_transform = Transform3D(b, at)


## Two-bone reach from a to b, bending toward pole.
func _limb(part: String, a: Vector3, b: Vector3, upper: float, lower: float, pole: Vector3) -> void:
	var span := b - a
	var reach := clampf(span.length(), 0.08, (upper + lower) * 0.998)
	var along := span.normalized()
	b = a + along * reach
	var cosine := clampf((upper * upper + reach * reach - lower * lower) / (2.0 * upper * reach), -1.0, 1.0)
	var out := pole.slide(along)
	out = out.normalized() if out.length() > 0.001 else along.cross(Vector3.UP).normalized()
	var joint := a + along * upper * cosine + out * upper * sqrt(maxf(0.0, 1.0 - cosine * cosine))
	_bone(part + "_upper", a, joint, out)
	_bone(part + "_lower", joint, b, out)
	(_parts[part + "_end"] as Node3D).global_transform = Transform3D(
			_board_node.global_basis if part.ends_with("leg") else _bone_basis(b - joint, out), b)


func _bone(part: String, a: Vector3, b: Vector3, out: Vector3) -> void:
	_place(part, a, _bone_basis(b - a, out))


## -Y runs down the bone, so meshes hang from their joint.
func _bone_basis(along: Vector3, out: Vector3) -> Basis:
	var y := -along.normalized()
	var z := -out.slide(y).normalized()
	return Basis(y.cross(z).normalized(), y, z)


# --- Shapes -----------------------------------------------------------------

func _build() -> void:
	var jacket := _cloth(Color(0.62, 0.245, 0.125))
	var jacket_dark := _cloth(Color(0.47, 0.18, 0.09))
	var pants := _cloth(Color(0.060, 0.062, 0.070))
	var black := _cloth(Color(0.035, 0.036, 0.040))
	var boot := _cloth(Color(0.10, 0.10, 0.11), 0.6)
	var skin := _cloth(Color(0.62, 0.42, 0.32), 0.7)
	var lens := _cloth(Color(0.95, 0.42, 0.20), 0.12)
	lens.metallic = 0.7

	add_child(_board_node)
	_build_board()

	var pelvis := _part("pelvis")
	_lathe(pelvis, [[-0.17, 0.10], [-0.10, 0.165], [0.02, 0.175], [0.12, 0.165]], pants, Vector3(1.05, 1, 0.86))
	var torso := _part("torso")
	_lathe(torso, [[-0.30, 0.185], [-0.27, 0.212], [-0.12, 0.205], [0.06, 0.215], [0.17, 0.205],
			[0.25, 0.150], [0.29, 0.085]], jacket, Vector3(1.10, 1, 0.80))
	_lathe(torso, [[-0.315, 0.195], [-0.30, 0.215], [-0.265, 0.217], [-0.25, 0.205]], jacket_dark,
			Vector3(1.10, 1, 0.80))
	var hood := _part("hood")
	_lathe(hood, [[-0.07, 0.06], [-0.05, 0.13], [0.01, 0.145], [0.06, 0.115], [0.07, 0.07]], jacket_dark,
			Vector3(1.0, 1, 0.85))

	var head := _part("head")
	_lathe(head, [[-0.13, 0.03], [-0.11, 0.065], [-0.04, 0.086], [0.03, 0.094], [0.08, 0.088]], skin,
			Vector3(0.92, 1, 1.08))
	_lathe(head, [[-0.005, 0.099], [0.01, 0.107], [0.06, 0.108], [0.11, 0.090], [0.145, 0.055], [0.157, 0.0]],
			black, Vector3(0.96, 1, 1.10))
	var goggles := MeshInstance3D.new()
	var lens_shape := SphereMesh.new()
	lens_shape.radius = 0.078
	lens_shape.height = 0.088
	goggles.mesh = lens_shape
	goggles.material_override = lens
	goggles.position = Vector3(0.0, -0.012, -0.066)
	goggles.scale = Vector3(1.10, 0.95, 0.80)
	head.add_child(goggles)

	for leg: String in ["front_leg", "rear_leg"]:
		_lathe(_part(leg + "_upper"), [[0.06, 0.05], [0.03, 0.115], [-0.10, 0.128], [-0.30, 0.112],
				[-0.43, 0.104], [-0.48, 0.05]], pants)
		_lathe(_part(leg + "_lower"), [[0.05, 0.05], [0.0, 0.104], [-0.18, 0.112], [-0.33, 0.120],
				[-0.40, 0.108], [-0.41, 0.06]], pants)
		_build_boot(_part(leg + "_end"), boot, black, -1.0 if leg == "front_leg" else 1.0)
	for arm: String in ["front_arm", "rear_arm"]:
		_lathe(_part(arm + "_upper"), [[0.07, 0.03], [0.045, 0.075], [-0.06, 0.092], [-0.20, 0.080],
				[-0.30, 0.074], [-0.34, 0.03]], jacket)
		_lathe(_part(arm + "_lower"), [[0.04, 0.03], [0.0, 0.074], [-0.12, 0.072], [-0.22, 0.062],
				[-0.24, 0.045]], jacket)
		_lathe(_part(arm + "_end"), [[0.03, 0.03], [0.02, 0.046], [-0.05, 0.052], [-0.10, 0.042],
				[-0.125, 0.0]], black, Vector3(1.0, 1, 0.72))


func _build_boot(node: Node3D, boot: Material, strap: Material, end: float) -> void:
	var toe := -1.0 if board.goofy else 1.0
	var turn := Node3D.new()
	# Duck stance: toes angled out from the middle of the board.
	turn.rotation.y = deg_to_rad(14.0 if end < 0.0 else -9.0) * toe
	node.add_child(turn)
	var foot := _box(Vector3(0.30, 0.10, 0.115), boot, Vector3(toe * 0.035, -0.065, 0.0))
	turn.add_child(foot)
	var cuff := Node3D.new()
	turn.add_child(cuff)
	_lathe(cuff, [[-0.09, 0.062], [-0.03, 0.072], [0.09, 0.076], [0.13, 0.070]], boot, Vector3(1.05, 1, 0.92))
	turn.add_child(_box(Vector3(0.05, 0.045, 0.128), strap, Vector3(toe * 0.10, -0.03, 0.0)))
	turn.add_child(_box(Vector3(0.07, 0.05, 0.140), strap, Vector3(toe * 0.045, 0.02, 0.0)))
	turn.add_child(_box(Vector3(0.018, 0.22, 0.13), strap, Vector3(-toe * 0.085, 0.04, 0.0)))
	turn.add_child(_box(Vector3(0.27, 0.014, 0.15), strap, Vector3(0.0, -0.112, 0.0)))


func _build_board() -> void:
	var along := 40
	var across := 6
	var top := SurfaceTool.new()
	top.begin(Mesh.PRIMITIVE_TRIANGLES)
	var grid: Array[Vector3] = []
	for i in along + 1:
		var t := float(i) / along * 2.0 - 1.0
		var z := t * BOARD_LENGTH * 0.5
		var tip := clampf((absf(t) - 0.74) / 0.26, 0.0, 1.0)
		var half := lerpf(0.120, 0.146, smoothstep(0.0, 0.74, absf(t)))
		half *= sqrt(maxf(0.0, 1.0 - pow(tip, 2.6)))
		var rise := 0.075 * tip * tip
		for j in across + 1:
			grid.append(Vector3((float(j) / across * 2.0 - 1.0) * half, rise, z))
	for i in along:
		for j in across:
			var a := i * (across + 1) + j
			var quad := [a, a + 1, a + across + 1, a + 1, a + across + 2, a + across + 1]
			for k: int in quad:
				top.set_uv(Vector2(grid[k].x, grid[k].z))
				top.add_vertex(grid[k])
	top.generate_normals()
	var deck := MeshInstance3D.new()
	deck.mesh = top.commit()
	var paint := ShaderMaterial.new()
	paint.shader = preload("res://shaders/board.gdshader")
	deck.material_override = paint
	_board_node.add_child(deck)


func _part(label: String) -> Node3D:
	var node := Node3D.new()
	node.name = label
	add_child(node)
	_parts[label] = node
	return node


## Spin a [height, radius] outline into a soft round shape.
func _lathe(parent: Node3D, outline: Array, material: Material, squash := Vector3.ONE) -> void:
	var smooth: Array[Vector2] = []
	for i in outline.size() - 1:
		var p0 := _outline_at(outline, i - 1)
		var p1 := _outline_at(outline, i)
		var p2 := _outline_at(outline, i + 1)
		var p3 := _outline_at(outline, i + 2)
		for s in 4:
			smooth.append(p1.cubic_interpolate(p2, p0, p3, s / 4.0))
	smooth.append(_outline_at(outline, outline.size() - 1))
	if smooth[0].x > smooth[-1].x:
		smooth.reverse()
	smooth.push_front(Vector2(smooth[0].x, 0.0))
	smooth.push_back(Vector2(smooth[-1].x, 0.0))
	var round_steps := 20
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	tool.set_smooth_group(0)
	for i in smooth.size() - 1:
		for j in round_steps:
			var a := _ring(smooth[i], j, round_steps) * squash
			var b := _ring(smooth[i], j + 1, round_steps) * squash
			var c := _ring(smooth[i + 1], j, round_steps) * squash
			var d := _ring(smooth[i + 1], j + 1, round_steps) * squash
			for v: Vector3 in [a, b, c, b, d, c]:
				tool.add_vertex(v)
	tool.generate_normals()
	var node := MeshInstance3D.new()
	node.mesh = tool.commit()
	node.material_override = material
	parent.add_child(node)


func _outline_at(outline: Array, i: int) -> Vector2:
	var p: Array = outline[clampi(i, 0, outline.size() - 1)]
	return Vector2(p[0], maxf(p[1], 0.0))


func _ring(p: Vector2, step: int, steps: int) -> Vector3:
	var a := TAU * step / steps
	return Vector3(cos(a) * maxf(p.y, 0.0), p.x, sin(a) * maxf(p.y, 0.0))


func _box(size: Vector3, material: Material, at: Vector3) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = size
	node.mesh = mesh
	node.material_override = material
	node.position = at
	return node


func _cloth(colour: Color, roughness := 0.88) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = colour
	m.roughness = roughness
	return m
