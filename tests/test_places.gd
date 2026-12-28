extends SceneTree
## Rides the village with scripted sticks and works the start screen.
##
## godot --headless --path . --script res://tests/test_places.gd

const DT := 1.0 / 120.0

var main: RideMain
var board: BoardBody
var spot: Northline
var grinds: Array[String] = []
var bails: Array[String] = []
var banked: Array[String] = []
var failures := 0
var checks := 0


func _initialize() -> void:
	main = (load("res://scenes/urban.tscn") as PackedScene).instantiate()
	root.add_child(main)
	await physics_frame
	await physics_frame
	main.set_physics_process(false)
	main.tricks.set_physics_process(false)
	main.rig.set_process(false)
	board = main.board
	spot = main.spot as Northline
	board.tuning = RideTuning.new()
	board.grind_started.connect(func(c: Rail.Contact) -> void: grinds.append(String(c.rail.name)))
	board.bailed.connect(func(r: String) -> void: bails.append(r))
	main.tricks.banked.connect(func(t: String, _p: int, _v: String) -> void: banked.append(t))
	for method in get_method_list():
		var label: String = method.name
		if label.begins_with("test_"):
			var before := failures
			call(label)
			print("%s  %s" % ["ok  " if failures == before else "FAIL", label.trim_prefix("test_").replace("_", " ")])
	print("\n%d checks, %d failed" % [checks, failures])
	quit(1 if failures > 0 else 0)


# --- Harness ----------------------------------------------------------------

func _place(at: Transform3D, velocity := Vector3.ZERO) -> void:
	board.intent = RideIntent.new()
	grinds.clear()
	bails.clear()
	banked.clear()
	board.place(at, velocity)


## Drop onto the snow at x, d, heading along the run at a speed.
func _drop(x: float, d: float, speed: float, slant := 0.0) -> void:
	var going := Vector3(slant, 0.0, -1.0).normalized()
	_place(Transform3D(Basis.looking_at(going), Vector3(x, Northline.height(x, d), -d)), going * speed)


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


func _ahead() -> float:
	return -board.global_position.z


func _steer_along(target: Callable) -> void:
	var i := board.intent
	i.steer = Vector2.ZERO
	i.pop_button = false
	if board.mode != BoardBody.Mode.GROUND or board.speed() < 1.0:
		return
	var want: float = target.call(_ahead() + 4.0)
	var v := Vector3(board.velocity.x, 0.0, board.velocity.z)
	i.steer.x = clampf(-v.signed_angle_to(Vector3(want - board.global_position.x, 0.0, -4.0), Vector3.UP) * 2.3, -1.0, 1.0)


func _check(ok: bool, what: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		print("      failed: ", what)


# --- The village ------------------------------------------------------------

func test_the_start_is_on_the_snow_and_in_bounds() -> void:
	var at := spot.start_transform().origin
	_check(absf(at.y - Northline.height(at.x, -at.z)) < 0.01, "start sits on the snow")
	_check(not spot.is_outside(at), "start is inside the spot")


func test_rolling_straight_in_sets_you_on_the_rail() -> void:
	_place(spot.start_transform())
	var top := [0.0]
	_ride(14.0, func(_t: float) -> void: _steer_along(Northline.line_x),
			func() -> bool:
				top[0] = maxf(top[0], board.speed())
				return _ahead() > 22.0)
	_check(grinds == ["StairRail"], "one grind, on the stair rail, got %s" % [grinds])
	_check(bails.is_empty(), "no bail, got %s" % [bails])
	_check(_ahead() > 22.0, "made it to the plaza, stopped at %.1f" % _ahead())
	_check(top[0] > 9.0 and top[0] < 16.0, "sensible speed, got %.1f" % top[0])


func test_a_late_pop_still_finds_the_rail() -> void:
	_place(spot.start_transform())
	_ride(14.0, func(_t: float) -> void:
		_steer_along(Northline.line_x)
		if _ahead() > -5.0 and _ahead() < -1.4:
			board.intent.pop_button = true,
			func() -> bool: return _ahead() > 22.0)
	_check("StairRail" in grinds, "popped onto the rail, got %s" % [grinds])
	_check(bails.is_empty(), "no bail, got %s" % [bails])


func test_boardslide_the_whole_rail() -> void:
	_place(spot.start_transform())
	var turned := [0.0]
	_ride(14.0, func(_t: float) -> void:
		_steer_along(Northline.line_x)
		if board.mode == BoardBody.Mode.GRIND and _ahead() < 13.0:
			board.intent.steer.x = -1.0 if absf(board.rail_angle()) < 1.45 else 0.0
			turned[0] = maxf(turned[0], absf(board.rail_angle()))
		elif board.mode == BoardBody.Mode.GRIND or board.mode == BoardBody.Mode.AIR:
			board.intent.steer.x = 1.0 if turned[0] > 0.0 and absf(board.rail_angle()) > 0.2 and board.mode == BoardBody.Mode.GRIND else 0.0,
			func() -> bool: return _ahead() > 22.0 and board.mode == BoardBody.Mode.GROUND)
	_ride(1.0)
	_check(turned[0] > 1.2, "turned across the rail, got %.2f" % turned[0])
	_check(banked.any(func(t: String) -> bool: return "BOARDSLIDE" in t), "named a boardslide, got %s" % [banked])


func test_the_stairs_ride_like_a_slope() -> void:
	_drop(2.6, -4.0, 10.0)
	var worst := [0.0]
	_ride(5.0, func(_t: float) -> void: _steer_along(func(_d: float) -> float: return 2.6),
			func() -> bool:
				worst[0] = maxf(worst[0], absf(board.global_position.y - Northline.height(board.global_position.x, _ahead())))
				return _ahead() > 20.0)
	_check(bails.is_empty(), "no bail on the stairs, got %s" % [bails])
	_check(_ahead() > 20.0, "reached the plaza, stopped at %.1f" % _ahead())
	_check(worst[0] < 0.7, "stayed close to the snow, worst %.2f m" % worst[0])


func test_the_hill_rail_can_be_popped_onto() -> void:
	var r := spot.get_node("HillRail") as Rail
	var from := r.sample(0.0)
	var slant := Northline.LINE_SLANT
	var d := -from.z - 6.5
	_drop(from.x - slant * 6.5, d, 8.0, slant)
	_ride(3.0, func(_t: float) -> void:
		_steer_along(func(at: float) -> float: return from.x + slant * (at + from.z))
		var gap := -from.z - _ahead()
		board.intent.pop_button = gap < 5.0 and gap > 1.9,
			func() -> bool: return not grinds.is_empty())
	_check(grinds == ["HillRail"], "popped onto the hill rail, got %s" % [grinds])


func test_the_ledge_can_be_ridden() -> void:
	var r := spot.get_node("Ledge") as Rail
	var from := r.sample(0.0)
	var along := r.tangent_at(1.0)
	_place(Transform3D(Basis.looking_at(along), from - along * 1.2 + Vector3.UP * 0.35), along * 8.0 + Vector3.UP * 0.4)
	_ride(2.0, Callable(), func() -> bool: return not grinds.is_empty())
	_check(grinds == ["Ledge"], "caught the ledge, got %s" % [grinds])


func test_walls_stop_you() -> void:
	# x, d, slant: tall left wall, sign wall, a planter, the wall behind the camera.
	for run: Array in [[0.0, 0.0, -0.6], [2.8, 3.0, 0.35], [6.4, 26.0, 0.0], [-7.0, -14.0, 0.0]]:
		_drop(run[0], run[1], 10.0, run[2])
		_ride(1.6)
		var p := board.global_position
		_check(p.x > -2.3 or _ahead() < -4.0, "stayed out of the left wall from %s, ended %s" % [run, p])
		_check(not spot.is_outside(p), "still inside after %s, ended %s" % [run, p])
	_check(not bails.is_empty(), "hitting a wall at speed is a bail")


func test_leaving_the_spot_starts_over() -> void:
	_place(Transform3D(Basis.IDENTITY, Vector3(4.0, Northline.height(4.0, 45.5), -45.5)), Vector3(0, 0, -9.0))
	board.tuning = RideTuning.new()
	for i in 40:
		main._physics_process(DT)
	_check(_ahead() < -30.0, "back at the top, at %.1f" % _ahead())


func test_mashing_never_breaks_the_village() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 99
	for run in 14:
		_drop(rng.randf_range(-1.0, 3.8), rng.randf_range(-20.0, 10.0), rng.randf_range(3.0, 14.0), rng.randf_range(-0.3, 0.3))
		var good := [true]
		_ride(4.0, func(t: float) -> void:
			if int(t / DT) % 17 == 0:
				var i := board.intent
				i.steer = Vector2(rng.randf_range(-1, 1), rng.randf_range(-1, 1))
				i.trick = Vector2(rng.randf_range(-1, 1), rng.randf_range(-1, 1))
				i.pop_button = rng.randf() > 0.6,
				func() -> bool:
					var p := board.global_position
					good[0] = good[0] and p.is_finite() and p.y > Northline.height(p.x, -p.z) - 0.6
					return not good[0] or spot.is_outside(p))
		_check(good[0], "run %d stayed on top of the snow, ended %s" % [run, board.global_position])


# --- The rest of the game around it -----------------------------------------

func test_village_and_mountain_name_themselves_and_have_a_map() -> void:
	_check(main.hud.place == "NORTHLINE", "village name on screen")
	_check(main.map.route.size() > 4 and not main.map.patches.is_empty(), "village map is drawn")
	var other := (load("res://scenes/main.tscn") as PackedScene).instantiate() as RideMain
	root.add_child(other)
	_check(other.hud.place == "BACKCOUNTRY", "mountain name on screen, got %s" % other.hud.place)
	_check(other.map.route.size() > 4 and not other.map.patches.is_empty(), "mountain map is drawn")
	other.free()


func _tap(screen: StartScreen, key: Key) -> void:
	var e := InputEventKey.new()
	e.physical_keycode = key
	e.pressed = true
	screen._input(e)


func test_thumbs_can_ride() -> void:
	var touch := TouchControls.new()
	root.add_child(touch)
	touch.set_anchors_preset(Control.PRESET_TOP_LEFT)
	touch.size = Vector2(1920, 1080)
	_check(not touch.visible, "hidden until the screen is touched")
	_thumb(touch, 0, Vector2(400, 700), true)
	_slide(touch, 0, Vector2(400 + TouchControls.REACH, 700))
	_check(touch.visible and touch.steer.is_equal_approx(Vector2(1, 0)), "left thumb steers, got %s" % touch.steer)
	_thumb(touch, 1, Vector2(1690, 860), true)
	_check(touch.pop and touch.steer.x > 0.9, "both thumbs at once")
	var intent := RideIntent.new()
	main.input.touch = touch
	main.input.enabled = true
	main.input.read_into(intent)
	_check(intent.pop_button and intent.steer.x > 0.9, "the board hears both")
	_thumb(touch, 1, Vector2(1690, 860), false)
	_check(not touch.pop and touch.steer.x > 0.9, "letting go of one keeps the other")
	_thumb(touch, 1, Vector2(1420, 930), true)
	_slide(touch, 1, Vector2(1420, 800))
	_check(touch.grab and touch.trick.y < -0.9, "grab, and slide to pick which, got %s" % touch.trick)
	_thumb(touch, 0, Vector2(400, 700), false)
	_thumb(touch, 1, Vector2(1420, 800), false)
	_check(touch.steer == Vector2.ZERO and touch.trick == Vector2.ZERO and not touch.grab, "hands off")
	var heard: Array[String] = []
	touch.again_pressed.connect(func() -> void: heard.append("again"))
	touch.places_pressed.connect(func() -> void: heard.append("places"))
	_thumb(touch, 0, touch._button("again").get_center(), true)
	_thumb(touch, 0, touch._button("places").get_center(), true)
	_check(heard == (["again", "places"] as Array[String]), "both buttons, got %s" % [heard])
	main.input.touch = null
	TouchControls.seen = false
	touch.free()


func _thumb(touch: TouchControls, finger: int, at: Vector2, down: bool) -> void:
	var event := InputEventScreenTouch.new()
	event.index = finger
	event.position = at
	event.pressed = down
	touch._input(event)


func _slide(touch: TouchControls, finger: int, at: Vector2) -> void:
	var event := InputEventScreenDrag.new()
	event.index = finger
	event.position = at
	touch._input(event)


func test_start_screen_picks_every_place() -> void:
	var screen := (load("res://scenes/start.tscn") as PackedScene).instantiate() as StartScreen
	screen.goes = false
	root.add_child(screen)
	screen.set_anchors_preset(Control.PRESET_TOP_LEFT)
	var picks: Array[String] = []
	screen.chosen.connect(func(s: String) -> void: picks.append(s))
	_tap(screen, KEY_ENTER)
	_tap(screen, KEY_D)
	_tap(screen, KEY_D)
	_tap(screen, KEY_D)
	_tap(screen, KEY_ENTER)
	_tap(screen, KEY_LEFT)
	_tap(screen, KEY_SPACE)
	var stick := InputEventJoypadMotion.new()
	stick.axis = JOY_AXIS_LEFT_X
	stick.axis_value = 0.9
	screen._input(stick)
	var button := InputEventJoypadButton.new()
	button.button_index = JOY_BUTTON_A
	button.pressed = true
	screen._input(button)
	screen.size = Vector2(1920, 1080)
	var click := InputEventMouseButton.new()
	click.button_index = MOUSE_BUTTON_LEFT
	click.pressed = true
	for x: float in [120.0, 1000.0, 1800.0]:
		click.position = Vector2(x, 500)
		screen._input(click)
		for i in 60:
			screen._process(1.0 / 60.0)
	var city := "res://scenes/streets.tscn"
	var town := "res://scenes/urban.tscn"
	var hill := "res://scenes/main.tscn"
	_check(picks == ([city, hill, town, hill, city, town, hill] as Array[String]), "keys, stick and mouse pick the right place, got %s" % [picks])
	for s in picks:
		_check(ResourceLoader.exists(s), "%s exists" % s)
	screen.free()
	StartScreen.picked = 0
