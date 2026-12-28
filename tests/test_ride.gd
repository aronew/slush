extends SceneTree
## Rides the real board over the real slope with scripted sticks.
##
## godot --headless --path . --script res://tests/test_ride.gd

const DT := 1.0 / 120.0

var main: RideMain
var board: BoardBody
var slope: TestSlope
var banked: Array[String] = []
var landings: Array[BoardBody.Landing] = []
var bails: Array[String] = []
var failures := 0
var checks := 0


func _initialize() -> void:
	main = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	root.add_child(main)
	await physics_frame
	await physics_frame
	main.set_physics_process(false)
	main.tricks.set_physics_process(false)
	main.rig.set_process(false)
	board = main.board
	slope = main.slope
	board.landed.connect(func(r: BoardBody.Landing) -> void: landings.append(r))
	board.bailed.connect(func(r: String) -> void: bails.append(r))
	main.tricks.banked.connect(func(t: String, _p: int, _v: String) -> void: banked.append(t))

	for method in get_method_list():
		var label: String = method.name
		if label.begins_with("test_"):
			# The shipped feel, whatever has been saved from the sliders.
			board.tuning = RideTuning.new()
			_fresh()
			var before := failures
			call(label)
			print("%s  %s" % ["ok  " if failures == before else "FAIL", label.trim_prefix("test_").replace("_", " ")])
	print("\n%d checks, %d failed" % [checks, failures])
	quit(1 if failures > 0 else 0)


# --- Harness ----------------------------------------------------------------

func _fresh() -> void:
	board.goofy = false
	board.intent = RideIntent.new()
	banked.clear()
	landings.clear()
	bails.clear()


## Put the board on the run, pointing straight down it.
func _drop(d: float, speed: float, x := 0.0, yaw := 0.0) -> void:
	_fresh()
	var ahead := Vector3(x, slope.height(x, d + 0.5), -d - 0.5) - Vector3(x, slope.height(x, d - 0.5), -d + 0.5)
	ahead = ahead.normalized()
	var b := Basis(Vector3.UP, deg_to_rad(yaw))
	board.place(Transform3D(b, Vector3(x, slope.height(x, d), -d)), ahead * speed)
	# One tick with the sticks centred, as after any respawn.
	_ride(DT * 0.5)


## Run for a while. sticks(time) fills in board.intent; until() can stop early.
func _ride(seconds: float, sticks := Callable(), until := Callable()) -> float:
	var t := 0.0
	while t < seconds:
		if sticks.is_valid():
			sticks.call(t)
		board.tick(DT)
		main.rig.pose(DT)
		main.tricks._physics_process(DT)
		t += DT
		if until.is_valid() and until.call():
			break
	return t


func _pop_after(hold: float) -> void:
	_ride(hold, func(_t: float) -> void: board.intent.trick = Vector2(0, 1))
	_ride(0.05, func(_t: float) -> void: board.intent.trick = Vector2(0, -1))
	board.intent.trick = Vector2.ZERO


func _on_ground() -> bool:
	return board.mode == BoardBody.Mode.GROUND


func _done_flying() -> bool:
	return board.mode == BoardBody.Mode.GROUND or board.mode == BoardBody.Mode.BAIL


func _distance() -> float:
	return -board.global_position.z


func _check(ok: bool, what: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		print("      x ", what)


func _between(value: float, low: float, high: float, what: String) -> void:
	_check(value >= low and value <= high, "%s was %.2f, wanted %.2f to %.2f" % [what, value, low, high])


# --- Snow -------------------------------------------------------------------

func test_stays_on_the_snow() -> void:
	# Several lines, because a ray along a triangle edge once fell through.
	for x: float in [0.0, 0.13, 0.5, 5.0, -9.37]:
		_drop(30.0, 8.0, x)
		var worst := [0.0]
		_ride(8.0, Callable(), func() -> bool:
			var p := board.global_position
			worst[0] = maxf(worst[0], absf(p.y - slope.height(p.x, -p.z)))
			return _distance() > 200.0)
		_check(worst[0] < 0.12, "left the snow by %.2f m at x = %.2f" % [worst[0], x])
		_check(bails.is_empty(), "crashed riding straight at x = %.2f" % x)


func test_top_speed() -> void:
	_drop(40.0, 18.0)
	_ride(20.0, Callable(), func() -> bool: return _distance() > 178.0)
	var standing := board.speed()
	_drop(40.0, 18.0)
	_ride(20.0, func(_t: float) -> void: board.intent.steer.y = -1.0,
			func() -> bool: return _distance() > 178.0)
	_between(standing, 18.0, 24.0, "standing speed")
	_between(board.speed() - standing, 1.0, 7.0, "speed gained by tucking")


func test_rolls_away_from_a_standstill() -> void:
	board.place(slope.start_transform())
	_ride(6.0, func(_t: float) -> void: board.intent.steer.y = -1.0)
	_between(board.speed(), 6.0, 19.0, "speed after pushing off")


func test_carves_both_ways() -> void:
	for side: float in [1.0, -1.0]:
		_drop(60.0, 13.0)
		var slip := [0.0]
		_ride(1.0, func(_t: float) -> void: board.intent.steer.x = side, func() -> bool:
			slip[0] = maxf(slip[0], rad_to_deg(board.travel().angle_to(board.velocity)))
			return false)
		var turned := rad_to_deg(Vector3.FORWARD.signed_angle_to(
				Vector3(board.velocity.x, 0, board.velocity.z), Vector3.UP))
		_between(-turned * side, 30.0, 95.0, "degrees turned in a second")
		_check(slip[0] < 9.0, "a full carve slid out by %.1f degrees" % slip[0])
		_check(board.speed() > 10.0, "a carve killed the speed (%.1f)" % board.speed())


func test_edge_change_has_weight() -> void:
	_drop(60.0, 14.0)
	_ride(0.8, func(_t: float) -> void: board.intent.steer.x = 1.0)
	var t := _ride(2.0, func(_t: float) -> void: board.intent.steer.x = -1.0,
			func() -> bool: return board.edge < -0.8)
	_between(t, 0.15, 0.60, "seconds to roll edge to edge")


func _heading() -> float:
	return rad_to_deg(Vector3.FORWARD.signed_angle_to(Vector3(board.velocity.x, 0.0, board.velocity.z), Vector3.UP))


func test_steering_answers_quickly() -> void:
	for speed: float in [6.0, 12.0, 18.0]:
		_drop(60.0, speed)
		var t := _ride(1.0, func(_t: float) -> void: board.intent.steer.x = 1.0,
				func() -> bool: return absf(_heading()) > 2.0)
		_between(t, 0.03, 0.16, "time to start turning at %d m/s" % speed)
	_drop(60.0, 16.0)
	_ride(0.8, func(_t: float) -> void: board.intent.steer.x = 1.0)
	var last := [_heading()]
	var back := _ride(1.0, func(_t: float) -> void:
		board.intent.steer.x = -1.0
		last[0] = _heading(), func() -> bool: return _heading() > last[0])
	_between(back, 0.05, 0.18, "time to turn the other way mid-carve")


func test_brakes() -> void:
	_drop(70.0, 17.0)
	var from := _distance()
	_ride(8.0, func(_t: float) -> void: board.intent.steer.y = 1.0,
			func() -> bool: return board.speed() < 0.5)
	_check(board.speed() < 0.6, "did not stop")
	_between(_distance() - from, 10.0, 40.0, "metres to stop")


func test_light_brake_goes_straight() -> void:
	_drop(70.0, 17.0)
	_ride(1.5, func(_t: float) -> void: board.intent.steer.y = 0.45)
	_check(absf(board.global_position.x) < 1.5, "drifted %.1f m sideways" % board.global_position.x)
	_check(board.speed() < 17.0, "did not slow down")


func test_letting_go_of_the_brake_goes_straight() -> void:
	for amount: float in [0.45, 1.0]:
		_drop(70.0, 17.0)
		_ride(0.7, func(_t: float) -> void: board.intent.steer.y = amount)
		board.intent.steer.y = 0.0
		_ride(1.0)
		var level := Vector3(board.velocity.x, 0, board.velocity.z)
		var off := rad_to_deg(level.angle_to(Vector3.FORWARD))
		_check(off < 6.0, "came out of a %.2f brake %.1f degrees off line" % [amount, off])
		_check(board.travel_sign > 0.0, "came out of a %.2f brake riding switch" % amount)


# --- Stick ------------------------------------------------------------------

func _feed(path: Array) -> TrickStick:
	var s := TrickStick.new()
	var got: TrickStick = null
	for step: Array in path:
		var i := RideIntent.new()
		i.trick = step[0]
		for n in int(step[1] / DT):
			s.update(i, 0.38, DT)
			if s.popped and got == null:
				got = TrickStick.new()
				got.pop_charge = s.pop_charge
				got.pop_side = s.pop_side
				got.pop_twist = s.pop_twist
	return got


func test_flick_recognition() -> void:
	var ollie := _feed([[Vector2(0, 1), 0.5], [Vector2(0, 0), 0.04], [Vector2(0, -1), 0.1]])
	_check(ollie != null and ollie.pop_charge > 0.99 and ollie.pop_side > 0.0, "pull and flick should ollie")
	var quick := _feed([[Vector2(0, 1), 0.1], [Vector2(0, -1), 0.1]])
	_check(quick != null and quick.pop_charge < 0.4, "a quick flick should be a small pop")
	var nollie := _feed([[Vector2(0, -1), 0.4], [Vector2(0, 1), 0.1]])
	_check(nollie != null and nollie.pop_side < 0.0, "push and pull should nollie")
	var spun := _feed([[Vector2(0, 1), 0.4], [Vector2(-0.6, -0.8), 0.1]])
	_check(spun != null and spun.pop_twist < -0.5, "a diagonal flick should add spin")
	_check(_feed([[Vector2(0, 1), 0.4], [Vector2(0, 0), 0.4], [Vector2(0, -1), 0.05]]) == null,
			"easing the stick back should not pop")


func test_early_and_late_pops_count() -> void:
	_drop(TestSlope.LIP - 6.0, 18.0)
	board.intent.pop_button = true
	_ride(1.0, Callable(), func() -> bool: return board.mode == BoardBody.Mode.AIR)
	var rising := board.velocity.y
	_ride(0.06)
	board.intent.pop_button = false
	_ride(0.02)
	_check(board.velocity.y > rising + 1.0, "a pop just after the lip was ignored")

	_drop(100.0, 12.0)
	_pop_after(0.1)
	board.intent.pop_button = true
	_ride(2.0, Callable(), func() -> bool: return board.time_to_land < 0.07 and board.air_time > 0.2)
	board.intent.pop_button = false
	_ride(0.15)
	_check(board.mode == BoardBody.Mode.AIR and board.air_time < 0.2, "a pop just before landing was ignored")


# --- Air --------------------------------------------------------------------

func _ollie_height(hold: float) -> float:
	_drop(100.0, 12.0)
	_pop_after(hold)
	var best := [0.0]
	_ride(2.0, Callable(), func() -> bool:
		var p := board.global_position
		best[0] = maxf(best[0], p.y - slope.height(p.x, -p.z))
		return _on_ground())
	return best[0]


func test_ollie_height_follows_the_crouch() -> void:
	var small := _ollie_height(0.05)
	var big := _ollie_height(0.5)
	_between(small, 0.2, 0.7, "small ollie")
	_between(big, 0.8, 1.7, "full ollie")


func _hit_jump(speed: float, pop: bool, air := Callable()) -> void:
	_drop(TestSlope.LIP - 14.0, speed)
	board.intent.pop_button = pop
	_ride(3.0, func(_t: float) -> void:
		board.intent.pop_button = pop and _distance() < TestSlope.LIP - 0.7,
			func() -> bool: return board.mode == BoardBody.Mode.AIR and _distance() > TestSlope.LIP - 1.0)
	_ride(5.0, air, _done_flying)
	board.intent = RideIntent.new()
	_ride(0.3)


func test_jump_is_landable_at_any_sensible_speed() -> void:
	for pop: bool in [false, true]:
		for speed: float in [13.0, 16.0, 18.0, 20.0, 22.0]:
			_hit_jump(speed, pop)
			var what := "%d m/s %s" % [speed, "with a pop" if pop else "riding off"]
			_check(bails.is_empty(), "%s bailed: %s" % [what, ", ".join(bails)])
			if landings.is_empty():
				_check(false, "%s never landed" % what)
				continue
			var l := landings[0]
			if OS.get_cmdline_user_args().has("--verbose"):
				print("      %s: %.2f s of air, impact %.1f, landed at %.0f m" % [what, l.air_time, l.impact, _distance()])
			if speed >= 16.0 and speed <= 20.0:
				_check(l.quality == BoardBody.Quality.CLEAN, "%s should be clean (impact %.1f)" % [what, l.impact])


func _spin_to(target: float) -> Callable:
	return func(_t: float) -> void:
		var left := absf(target) - absf(board.spin_total)
		var coast := absf(board.spin_rate) / board.tuning.spin_settle
		board.intent.steer.x = -signf(target) if left > coast else 0.0


func test_spins_land_and_are_named() -> void:
	for spin: Array in [[180.0, "FS 180"], [-180.0, "BS 180"], [360.0, "FS 360"], [-540.0, "BS 540"]]:
		_hit_jump(19.0, true, _spin_to(spin[0]))
		_check(bails.is_empty(), "%s bailed: %s" % [spin[1], ", ".join(bails)])
		_check(banked == [spin[1]], "expected %s, got %s" % [spin[1], banked])


func test_goofy_swaps_the_names() -> void:
	_drop(0.0, 0.0)
	board.goofy = true
	var hit := func() -> void:
		_drop(TestSlope.LIP - 14.0, 19.0)
		board.goofy = true
		_ride(3.0, func(_t: float) -> void: board.intent.pop_button = _distance() < TestSlope.LIP - 0.7,
				func() -> bool: return board.mode == BoardBody.Mode.AIR and _distance() > TestSlope.LIP - 1.0)
		_ride(5.0, _spin_to(180.0), _done_flying)
	hit.call()
	_check(banked == ["BS 180"], "goofy spinning left should be backside, got %s" % [banked])


func test_landing_sideways_bails() -> void:
	# Hold the spin right through the landing, a quarter turn out.
	_hit_jump(19.0, true, func(_t: float) -> void:
		var stop := board.spin_total > 90.0
		board.spin_rate = 0.0 if stop else 260.0
		board.intent.steer.x = -0.21 if stop else 0.0)
	_check(bails == ["CAUGHT AN EDGE"], "expected a caught edge, got %s" % [bails])


func test_landing_help_does_not_rescue_a_bad_spin() -> void:
	_hit_jump(19.0, true, _spin_to(355.0))
	_check(bails.is_empty() and landings[0].quality == BoardBody.Quality.CLEAN, "a good 360 was not clean")
	_hit_jump(19.0, true, _spin_to(270.0))
	_check(not bails.is_empty(), "a 270 was landed for you")


func test_flips() -> void:
	for way: Array in [[1.0, "WILDCAT"], [-1.0, "TAMEDOG"]]:
		_hit_jump(19.0, true, func(t: float) -> void:
			board.intent.trick.y = way[0] if t > 0.1 and absf(board.flip_total) < 200.0 else 0.0)
		_check(bails.is_empty(), "%s bailed: %s" % [way[1], ", ".join(bails)])
		_check(banked == [way[1]], "expected %s, got %s" % [way[1], banked])


func test_grabs_are_named() -> void:
	var grabs := [[false, Vector2.ZERO, "INDY"], [true, Vector2.ZERO, "MELON"],
			[false, Vector2(0, 1), "TAIL GRAB"], [true, Vector2(1, 0), "MUTE"]]
	for g: Array in grabs:
		_hit_jump(19.0, true, func(t: float) -> void:
			var on := t > 0.2 and t < 0.9
			board.intent.grab_left = on and g[0]
			board.intent.grab_right = on and not g[0]
			board.intent.trick = g[1] if on else Vector2.ZERO)
		_check(banked == [g[2]], "expected %s, got %s" % [g[2], banked])


# --- Rail -------------------------------------------------------------------

func _hit_rail(x: float, air := Callable()) -> bool:
	_drop(TestSlope.RAIL_START - 14.0, 14.0, x)
	board.intent.pop_button = true
	_ride(2.0, func(_t: float) -> void: board.intent.pop_button = _distance() < TestSlope.RAIL_START - 2.0,
			func() -> bool: return board.mode == BoardBody.Mode.AIR)
	_ride(1.5, air, func() -> bool:
		return board.mode == BoardBody.Mode.GRIND or _done_flying())
	board.intent = RideIntent.new()
	return board.mode == BoardBody.Mode.GRIND


func test_rail_catches_a_lined_up_rider() -> void:
	for x: float in [0.0, 0.4, -0.6]:
		_check(_hit_rail(x), "missed the rail from %.1f m to the side" % x)
		_ride(3.0, Callable(), _done_flying)
		_ride(0.2)
		_check(bails.is_empty(), "bailed after the rail: %s" % [bails])
		_check(banked == ["50-50"], "expected a 50-50, got %s" % [banked])


func test_rail_ignores_a_bad_line() -> void:
	for x: float in [2.6, -1.4]:
		_check(not _hit_rail(x), "the rail grabbed a rider %.1f m away" % x)
	_check(absf(board.velocity.x) < 0.3, "the rail dragged a rider who was passing by")


func test_rail_helps_a_crooked_approach() -> void:
	# Drifting sideways at 1.5 m/s, which without help would miss.
	for help: bool in [true, false]:
		_drop(TestSlope.RAIL_START - 14.0, 14.0, -1.0)
		if not help:
			board.tuning.rail_pull = 0.0
		_ride(2.0, func(_t: float) -> void:
			board.velocity.x = 1.5 if _on_ground() else board.velocity.x
			board.intent.pop_button = _distance() < TestSlope.RAIL_START - 3.0,
				func() -> bool: return board.mode == BoardBody.Mode.AIR)
		board.intent = RideIntent.new()
		_ride(1.5, Callable(), func() -> bool:
			return board.mode == BoardBody.Mode.GRIND or _done_flying())
		_check((board.mode == BoardBody.Mode.GRIND) == help, "crooked approach with help %s ended in %s" \
				% ["on" if help else "off", BoardBody.Mode.keys()[board.mode]])


func test_boardslides() -> void:
	for way: Array in [[-1.0, "BS BOARDSLIDE"], [1.0, "FS BOARDSLIDE"]]:
		var on := _hit_rail(0.0, func(_t: float) -> void:
			board.intent.steer.x = way[0] if absf(board.spin_total) < 38.0 else 0.0)
		_check(on, "%s never reached the rail" % way[1])
		_ride(3.0, Callable(), _done_flying)
		_ride(0.2)
		_check(bails.is_empty(), "%s bailed: %s" % [way[1], bails])
		_check(banked == [way[1]], "expected %s, got %s" % [way[1], banked])


func test_can_pop_off_the_rail() -> void:
	_check(_hit_rail(0.0), "missed the rail")
	_ride(0.2)
	_pop_after(0.3)
	_check(board.mode == BoardBody.Mode.AIR and board.velocity.y > 0.0, "did not pop off")
	_ride(2.0, Callable(), _done_flying)
	_check(bails.is_empty(), "bailed: %s" % [bails])


# --- Controls ---------------------------------------------------------------

func _key(code: Key, down: bool) -> void:
	var e := InputEventKey.new()
	e.physical_keycode = code
	e.keycode = code
	e.pressed = down
	Input.parse_input_event(e)
	Input.flush_buffered_events()


func _axis(axis: JoyAxis, value: float) -> void:
	var e := InputEventJoypadMotion.new()
	e.axis = axis
	e.axis_value = value
	Input.parse_input_event(e)
	Input.flush_buffered_events()


func test_keyboard_reaches_the_board() -> void:
	var intent := RideIntent.new()
	for k: Key in [KEY_D, KEY_S, KEY_DOWN, KEY_SPACE, KEY_Q]:
		_key(k, true)
	main.input.read_into(intent)
	_check(intent.steer.x > 0.5 and intent.steer.y > 0.5, "D and S gave %s" % intent.steer)
	_check(intent.trick.y > 0.9, "down arrow gave %s" % intent.trick)
	_check(intent.pop_button and intent.grab_left and not intent.grab_right, "space or Q did nothing")
	for k: Key in [KEY_D, KEY_S, KEY_DOWN, KEY_SPACE, KEY_Q]:
		_key(k, false)
	main.input.read_into(intent)
	_check(intent.steer == Vector2.ZERO and not intent.pop_button, "keys stuck down")


func test_gamepad_reaches_the_board() -> void:
	var intent := RideIntent.new()
	_axis(JOY_AXIS_LEFT_X, -1.0)
	_axis(JOY_AXIS_RIGHT_Y, 1.0)
	_axis(JOY_AXIS_TRIGGER_RIGHT, 1.0)
	main.input.read_into(intent)
	_check(intent.steer.x < -0.9, "left stick gave %s" % intent.steer)
	_check(intent.trick.y > 0.9, "right stick gave %s" % intent.trick)
	_check(intent.grab_right and not intent.grab_left, "right trigger did nothing")
	for a: JoyAxis in [JOY_AXIS_LEFT_X, JOY_AXIS_RIGHT_Y, JOY_AXIS_TRIGGER_RIGHT]:
		_axis(a, 0.0)


func test_physics_is_cheap() -> void:
	_drop(42.0, 14.0)
	var demo := DemoRider.new(board, slope)
	var began := Time.get_ticks_usec()
	for i in 960:
		demo.ride(DT)
		board.tick(DT)
	var each := (Time.get_ticks_usec() - began) / 960.0
	_check(_on_ground() and _distance() > 120.0, "was not riding while timed (%.0f m, mode %d)" % [_distance(), board.mode])
	if OS.get_cmdline_user_args().has("--verbose"):
		print("      %.0f microseconds a tick" % each)
	_check(each < 1500.0, "a tick takes %.0f microseconds" % each)


# --- Feels ------------------------------------------------------------------

func test_every_feel_can_ride_the_whole_slope() -> void:
	for title: String in RideTuning.PRESETS:
		var feel := RideTuning.preset(title)
		for property: String in RideTuning.PRESETS[title]:
			_check(property in feel, "%s sets %s, which does not exist" % [title, property])
		board.tuning = feel
		_check(feel.grip_edge > feel.carve_force, "%s washes out of hard turns" % title)
		for speed: float in [15.0, 18.0, 21.0]:
			_hit_jump(speed, true)
			_check(bails.is_empty(), "%s bailed at %d m/s: %s" % [title, speed, bails])
		_hit_jump(19.0, true, _spin_to(360.0))
		_check(banked == ["FS 360"], "%s: expected FS 360, got %s %s" % [title, banked, bails])
		_check(_hit_rail(0.3), "%s missed the rail" % title)
		_fresh()
		board.place(slope.start_transform())
		var demo := DemoRider.new(board, slope)
		_ride(70.0, func(_t: float) -> void: demo.ride(DT),
				func() -> bool: return _distance() > 460.0 and board.speed() < 0.5)
		_check(bails.is_empty() and _distance() > 460.0, "%s run ended at %.0f m: %s" % [title, _distance(), bails])


func test_feels_switch_and_keep_your_sliders() -> void:
	var panel := main.panel
	var press := func(code: Key) -> void:
		var e := InputEventKey.new()
		e.physical_keycode = code
		e.pressed = true
		root.push_input(e)
	_check(panel.current_preset() == "BALANCED", "started on %s" % panel.current_preset())
	press.call(KEY_P)
	_check(panel.current_preset() == "PLAYFUL", "P went to %s" % panel.current_preset())
	board.tuning.gravity = 9.0
	_check(panel.current_preset() == "YOURS", "a moved slider still says %s" % panel.current_preset())
	var seen: Array[String] = []
	for i in 4:
		press.call(KEY_P)
		seen.append(panel.current_preset())
	_check(seen == ["BALANCED", "PLAYFUL", "HEAVY", "YOURS"], "cycled through %s" % [seen])
	for way: Array in [[JOY_BUTTON_DPAD_RIGHT, "BALANCED"], [JOY_BUTTON_DPAD_LEFT, "YOURS"]]:
		var d_pad := InputEventJoypadButton.new()
		d_pad.button_index = way[0]
		d_pad.pressed = true
		root.push_input(d_pad)
		_check(panel.current_preset() == way[1], "D-pad went to %s, not %s" % [panel.current_preset(), way[1]])
	_check(is_equal_approx(board.tuning.gravity, 9.0), "your gravity came back as %.1f" % board.tuning.gravity)


# --- Everything else --------------------------------------------------------

func test_hitting_a_tree_bails_and_recovers() -> void:
	var trunks := slope.get_node("Trunks")
	var tree := (trunks.get_child(0) as Node3D).position
	var d := -tree.z - 8.0
	_drop(d, 12.0, tree.x)
	_ride(2.0, Callable(), func() -> bool: return not bails.is_empty())
	_check(bails == ["HIT SOMETHING"], "rode through a tree")
	_ride(1.0)
	board.stand_up()
	_ride(0.5)
	_check(_on_ground(), "did not get back up")


func test_marker_brings_back_speed_and_place() -> void:
	_drop(90.0, 15.0)
	_ride(0.3)
	main.set_marker()
	var place := board.global_position
	var speed := board.speed()
	_ride(1.5, func(_t: float) -> void: board.intent.steer.x = 1.0)
	main.return_to_marker()
	_check(board.global_position.distance_to(place) < 0.05, "came back to the wrong place")
	_check(absf(board.speed() - speed) < 0.1, "came back at the wrong speed")


func test_arms_are_settled_after_a_respawn() -> void:
	# Leave with the arms swinging, then check the first frame back.
	_hit_jump(19.0, true, _spin_to(360.0))
	_drop(60.0, 15.0)
	var parts: Dictionary = main.rig._parts
	var head_height: float = (parts["head"] as Node3D).global_position.y
	for hand: String in ["front_arm_end", "rear_arm_end"]:
		_check((parts[hand] as Node3D).global_position.y < head_height, "%s is above the head" % hand)


func test_button_mashing_never_breaks_it() -> void:
	# Random sticks for three minutes a seed. Crashing is fine, breaking is not.
	var rng := RandomNumberGenerator.new()
	main.input.enabled = false
	for s in 6:
		rng.seed = s
		_fresh()
		main.restart()
		var deepest := 0.0
		var stuck := 0.0
		var broken := false
		var modes := {}
		var next := 0.0
		var t := 0.0
		while t < 180.0 and not broken:
			t += DT
			if t > next:
				next = t + rng.randf_range(0.05, 0.9)
				var i := board.intent
				i.steer = Vector2(rng.randf_range(-1, 1), rng.randf_range(-1, 0.6)).limit_length()
				i.trick = Vector2(rng.randf_range(-1, 1), [-1.0, 0.0, 1.0][rng.randi() % 3]).limit_length()
				i.pop_button = rng.randf() < 0.2
				i.grab_left = rng.randf() < 0.2
				i.grab_right = rng.randf() < 0.2
			main._physics_process(DT)
			main.rig.pose(DT)
			main.tricks._physics_process(DT)
			modes[board.mode] = true
			var p := board.global_position
			broken = not (p.is_finite() and board.velocity.is_finite() and board.facing.is_finite() \
					and main.rig.hips().is_finite())
			deepest = maxf(deepest, slope.height(p.x, -p.z) - p.y)
			stuck = stuck + DT if board.mode == BoardBody.Mode.BAIL else 0.0
			if stuck > 4.0:
				break
		_check(not broken, "seed %d produced an invalid position after %.1f s" % [s, t])
		_check(deepest < 0.35, "seed %d sank %.2f m into the snow" % [s, deepest])
		_check(stuck < 4.0, "seed %d never got back up" % s)
		_check(modes.has(BoardBody.Mode.AIR) and modes.has(BoardBody.Mode.BAIL), "seed %d did not do much" % s)
	main.input.enabled = true


func test_full_run() -> void:
	board.place(slope.start_transform())
	var demo := DemoRider.new(board, slope)
	_ride(60.0, func(_t: float) -> void: demo.ride(DT),
			func() -> bool: return _distance() > 460.0 and board.speed() < 0.5)
	_check(bails.is_empty(), "bailed: %s" % [bails])
	_check(banked.has("FS 360 INDY"), "no 360 off the jump: %s" % [banked])
	_check(banked.has("BS BOARDSLIDE"), "no boardslide: %s" % [banked])
	_check(_distance() > 460.0, "never reached the bottom (%.0f m)" % _distance())
