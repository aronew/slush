extends SceneTree
## Poses the rider in every way the ride can ask for and checks the body holds together.
##
## godot --headless --path . --script res://tests/test_rider.gd

const DT := 1.0 / 60.0

var board: BoardBody
var rig: RiderRig
var failures := 0
var checks := 0


func _initialize() -> void:
	board = BoardBody.new()
	root.add_child(board)
	rig = RiderRig.new()
	rig.board = board
	root.add_child(rig)
	rig.set_process(false)
	await process_frame
	for method in get_method_list():
		var label: String = method.name
		if label.begins_with("test_"):
			_still()
			var before := failures
			call(label)
			print("%s  %s" % ["ok  " if failures == before else "FAIL", label.trim_prefix("test_").replace("_", " ")])
	print("\n%d checks, %d failed" % [checks, failures])
	quit(1 if failures > 0 else 0)


func _check(ok: bool, why: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		printerr("     ", why)


func _still() -> void:
	board.goofy = false
	board.mode = BoardBody.Mode.GROUND
	board.velocity = Vector3(0.0, 0.0, -12.0)
	board.edge = 0.0
	board.side_force = 0.0
	board.snow_force = Vector3.ZERO
	board.skid = 0.0
	board.tucked = 0.0
	board.wobble = 0.0
	board.spin_rate = 0.0
	board.travel_sign = 1.0
	board.air_time = 0.0
	board.time_to_land = 1.0
	board.landing_point = Vector3(0.0, -3.0, -12.0)
	board.intent = RideIntent.new()
	board.stick.loading = false
	board.stick.charge = 0.0
	rig._on_teleported()


func _air() -> void:
	board.mode = BoardBody.Mode.AIR
	board.air_time = 0.6
	board.time_to_land = 0.8


func _settle(seconds := 2.5) -> void:
	for i in int(seconds / DT):
		rig.pose(DT)


func _apart(a: String, b: String) -> float:
	return rig.joint(a).origin.distance_to(rig.joint(b).origin)


func test_the_model_has_the_same_measurements_as_the_game() -> void:
	# The constants live twice: in rider_rig.gd and in tools/look/rider_pose.py.
	var rest := func(a: String, b: String) -> float:
		return (rig._rest[a] as Transform3D).origin.distance_to((rig._rest[b] as Transform3D).origin)
	for s: String in ["_l", "_r"]:
		_check(absf(rest.call("thigh" + s, "shin" + s) - RiderRig.THIGH) < 0.001, "thigh%s differs" % s)
		_check(absf(rest.call("shin" + s, "foot" + s) - RiderRig.SHIN) < 0.001, "shin%s differs" % s)
		_check(absf(rest.call("arm" + s, "fore" + s) - RiderRig.UPPER_ARM) < 0.001, "arm%s differs" % s)
		_check(absf(rest.call("fore" + s, "hand" + s) - RiderRig.FOREARM) < 0.001, "forearm%s differs" % s)
	_check(absf(rest.call("pelvis", "belly") - RiderRig.SPINE[0]) < 0.001, "the hips differ")
	_check(absf(rest.call("belly", "chest") - RiderRig.SPINE[1]) < 0.001, "the waist differs")
	_check(absf(rest.call("chest", "hood") - RiderRig.SPINE[2]) < 0.001, "the chest differs")
	_check(absf(rig._rest["foot_l"].origin.y - RiderRig.ANKLE_HEIGHT) < 0.001, "the ankle height differs")
	_check(absf(rest.call("foot_l", "foot_r") - RiderRig.STANCE * 2.0) < 0.001, "the stance differs")


func test_every_bone_is_driven() -> void:
	_check(rig._bones.size() == 23, "expected 23 bones, got %d" % rig._bones.size())
	rig._joints.clear()
	rig.pose(DT)
	for bone: String in rig._bones:
		_check(rig._joints.has(bone), "%s is never posed" % bone)


func test_every_grab_reaches_the_board() -> void:
	var seen := {}
	for goofy: bool in [false, true]:
		for left: bool in [false, true]:
			for stick: Vector2 in [Vector2.ZERO, Vector2(0, 1), Vector2(0, -1), Vector2(1, 0), Vector2(-1, 0)]:
				_still()
				_air()
				board.goofy = goofy
				board.intent.grab_left = left
				board.intent.grab_right = not left
				board.intent.trick = stick
				_settle()
				seen[rig.grab] = true
				var hand := rig.joint("hand_l" if left else "hand_r").origin
				var gap := hand.distance_to(rig.board_transform() * rig._grab_point())
				_check(gap < RiderRig.GRASP + 0.03, "%s (goofy %s) stops %.2f m short" % [rig.grab, goofy, gap])
	for title: String in RiderRig.GRABS:
		_check(seen.has(title), "%s was never held" % title)


func test_the_board_is_flat_again_before_landing() -> void:
	for stick: Vector2 in [Vector2(0, 1), Vector2(0, -1)]:
		for left: bool in [false, true]:
			_still()
			_air()
			board.intent.grab_left = left
			board.intent.grab_right = not left
			board.intent.trick = stick
			_settle()
			for i in 48:
				board.time_to_land = maxf(0.8 - i * DT, 0.0)
				rig.pose(DT)
			var tip := rad_to_deg(rig.board_transform().basis.y.angle_to(Vector3.UP))
			_check(tip < 8.0, "%s lands tipped %.0f degrees" % [rig.grab, tip])


func test_limbs_never_come_apart() -> void:
	# Anything the physics could hand the rig, one after another with no pause.
	var rng := RandomNumberGenerator.new()
	rng.seed = 11
	var worst := 0.0
	var sane := true
	for n in 400:
		board.mode = [BoardBody.Mode.GROUND, BoardBody.Mode.AIR, BoardBody.Mode.GRIND, BoardBody.Mode.BAIL][rng.randi() % 4]
		board.goofy = rng.randf() < 0.5
		board.edge = rng.randf_range(-1, 1)
		board.side_force = board.edge * 15.0
		board.snow_force = Vector3(board.side_force, 0, 0)
		board.tucked = rng.randf()
		board.skid = rng.randf()
		board.spin_rate = rng.randf_range(-9, 9)
		board.time_to_land = rng.randf()
		board.air_time = rng.randf()
		board.travel_sign = [-1.0, 1.0][rng.randi() % 2]
		board.stick.loading = rng.randf() < 0.3
		board.stick.charge = rng.randf()
		board.intent.grab_left = rng.randf() < 0.3
		board.intent.grab_right = rng.randf() < 0.3
		board.intent.trick = Vector2(rng.randf_range(-1, 1), rng.randf_range(-1, 1))
		for i in 6:
			rig.pose(DT)
			for s: String in ["_l", "_r"]:
				for pair: Array in [["thigh", "shin", RiderRig.THIGH], ["arm", "fore", RiderRig.UPPER_ARM], ["fore", "hand", RiderRig.FOREARM]]:
					worst = maxf(worst, absf(_apart(pair[0] + s, pair[1] + s) - pair[2]))
			for bone: String in rig._bones:
				var at := rig.joint(bone)
				sane = sane and at.is_finite() and absf(at.basis.determinant() - 1.0) < 0.01
			for region in rig._regions:
				var total := 0.0
				for key: int in region.keys:
					var amount: float = region.part.get_blend_shape_value(key)
					total += amount
					sane = sane and amount >= 0.0 and amount <= 1.0
				sane = sane and total <= 1.001
	_check(worst < 0.002, "a joint opened by %.1f mm" % (worst * 1000.0))
	_check(sane, "a bone or fold shape went out of range")


func test_boots_stay_in_the_bindings() -> void:
	for goofy: bool in [false, true]:
		for edge: float in [-1.0, 0.0, 1.0]:
			_still()
			board.goofy = goofy
			board.edge = edge
			board.side_force = edge * 15.0
			_settle()
			var deck := rig.board_transform()
			var front := deck * Vector3(0.0, RiderRig.ANKLE_HEIGHT, -RiderRig.STANCE)
			_check(rig.joint("foot_r" if goofy else "foot_l").origin.distance_to(front) < 0.01, "the front foot left its binding")
			var toes := -rig.joint("foot_l").basis.z
			_check(toes.dot(deck.basis.x * (-1.0 if goofy else 1.0)) > 0.99, "the toes point the wrong way")


func test_folds_follow_the_pose() -> void:
	var amount := func(mesh: String, shape: String) -> float:
		var part: MeshInstance3D = rig._skeleton.find_child(mesh, true, false)
		return part.get_blend_shape_value(part.find_blend_shape_by_name(shape))
	_air()
	board.intent.grab_right = true
	_settle()
	var folded: float = amount.call("trousers", "deep_l")
	_still()
	_settle()
	var upright: float = amount.call("trousers", "deep_l")
	_check(folded > 0.5, "deep folds are only %.2f in a grab" % folded)
	_check(upright < folded - 0.3, "deep folds stay at %.2f standing up" % upright)


func test_snow_sticks_after_a_fall_and_shakes_off() -> void:
	_settle()
	_check(rig._caked < 0.01, "starts out snowy")
	board.mode = BoardBody.Mode.BAIL
	_settle(1.0)
	_check(rig._caked > 0.8, "a fall leaves only %.2f snow" % rig._caked)
	board.mode = BoardBody.Mode.GROUND
	_settle(16.0)
	_check(rig._caked < 0.05, "still %.2f snow after riding on" % rig._caked)
