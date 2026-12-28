extends SceneTree
## Rides the city streets with scripted sticks: the fast line, every trick line,
## every rail, the clock and the finish.
##
## godot --headless --path . --script res://tests/test_downtown.gd

const DT := 1.0 / 120.0
const END := Downtown.FINISH

var main: RideMain
var board: BoardBody
var spot: Downtown
var grinds: Array[String] = []
var bails: Array[String] = []
var airs: Array[BoardBody.Landing] = []
var failures := 0
var checks := 0


func _initialize() -> void:
	main = (load("res://scenes/streets.tscn") as PackedScene).instantiate()
	root.add_child(main)
	await physics_frame
	await physics_frame
	main.set_physics_process(false)
	main.tricks.set_physics_process(false)
	main.rig.set_process(false)
	main.clock.saves = false
	board = main.board
	spot = main.spot as Downtown
	board.tuning = RideTuning.new()
	board.grind_started.connect(func(c: Rail.Contact) -> void: grinds.append(String(c.rail.name)))
	board.bailed.connect(func(r: String) -> void: bails.append("%s at %.0f" % [r, _down()]))
	board.landed.connect(func(l: BoardBody.Landing) -> void: airs.append(l))
	for method in get_method_list():
		var label: String = method.name
		if label.begins_with("test_"):
			var before := failures
			call(label)
			print("%s  %s" % ["ok  " if failures == before else "FAIL", label.trim_prefix("test_").replace("_", " ")])
	print("\n%d checks, %d failed" % [checks, failures])
	quit(1 if failures > 0 else 0)


# --- Harness ----------------------------------------------------------------

func _down() -> float:
	return -board.global_position.z


func _check(ok: bool, what: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		print("      failed: ", what)


func _start(x: float, d: float, speed: float) -> void:
	board.intent = RideIntent.new()
	board.place(Transform3D(Basis.IDENTITY, Vector3(x, spot.surface(x, d), -d)), Vector3(0, 0, -speed))
	grinds.clear()
	bails.clear()
	airs.clear()


## Rides a line from where the board is. Returns how long it took.
func _ride_line(path: Array, pops: Array, until: float, patience := 30.0) -> float:
	var rider := LineRider.new(board)
	for p: Array in path:
		rider.path.append(Vector2(p[0], p[1]))
	for p: Array in pops:
		rider.pops.append(Vector2(p[0], p[1]))
	return _follow(rider, until, patience)


func _follow(rider: RefCounted, until: float, patience: float) -> float:
	var t := 0.0
	while t < patience and _down() < until:
		rider.ride(DT)
		board.tick(DT)
		main.tricks._physics_process(DT)
		t += DT
		if board.mode == BoardBody.Mode.BAIL:
			break
	return t


func _longest_air() -> float:
	var most := 0.0
	for a in airs:
		most = maxf(most, a.air_time)
	return most


# --- Where it is ------------------------------------------------------------

func test_the_start_is_on_the_snow_and_in_bounds() -> void:
	var at := spot.start_transform().origin
	_check(absf(at.y - spot.surface(at.x, -at.z)) < 0.01, "start sits on the snow")
	_check(not spot.is_outside(at), "start is in bounds")


func test_it_names_itself_and_has_a_map() -> void:
	_check(main.hud.place == "DOWNTOWN", "name on screen, got %s" % main.hud.place)
	_check(main.map.route.size() > 20 and main.map.patches.size() > 20, "the map is drawn")


func test_the_city_is_there() -> void:
	_check(spot.get_node("Dressing").get_child_count() > 300, "buildings and props were made, got %d" % spot.get_node("Dressing").get_child_count())
	for title: String in ["Steps", "DockA", "DockB", "Plaza", "RoofA", "RoofB", "DoubleSet", "BankSteps", "LongSet"]:
		_check(spot.decks.has(title), "%s exists" % title)


# --- The street, top to bottom ------------------------------------------------

const FAST := [[0, -22], [0, 100], [-3, 140], [0, 170], [0, 560], [4.6, 590], [4.6, 645], [-2.5, 690], [-2.5, 780], [0, 800], [0, 900]]


func test_the_street_can_be_ridden_without_doing_a_thing() -> void:
	board.place(spot.start_transform())
	_start(0.0, -22.0, 0.0)
	var took := _ride_line(FAST, [], END, 120.0)
	_check(bails.is_empty(), "no bail, got %s" % [bails])
	_check(_down() >= END, "reached the finish, stopped at %.0f" % _down())
	_check(took > 50.0 and took < 90.0, "about a minute, took %.1f s" % took)


func test_the_trick_line_from_top_to_bottom() -> void:
	board.place(spot.start_transform())
	_start(0.0, -22.0, 0.0)
	main.tricks.total = 0
	var took := _follow(spot.demo_rider(board), END, 120.0)
	_check(bails.is_empty(), "no bail, got %s" % [bails])
	_check(_down() >= END, "reached the finish, stopped at %.0f" % _down())
	_check(took > 50.0 and took < 95.0, "sensible time, took %.1f s" % took)
	for rail: String in ["StepRail", "Barriers", "MedianRail", "MedianLedge"]:
		_check(rail in grinds, "rode %s, got %s" % [rail, grinds])
	_check("BankRail" in grinds or "BankHubba" in grinds, "slid down the bank steps, got %s" % [grinds])
	_check(main.tricks.total > 1500, "scored, got %d" % main.tricks.total)


# --- Each way off it ----------------------------------------------------------

func test_the_docks_and_the_gap() -> void:
	for pop: Array in [[], [[214, 218.6]]]:
		_start(0.0, 150.0, 14.0)
		_ride_line([[0, 150], [0, 184], [10, 204], [10, 262], [5, 285]], pop, 292.0)
		_check(bails.is_empty() and _down() > 290.0, "docks with pops %s: bails %s, got to %.0f" % [pop, bails, _down()])
		_check(_longest_air() > 0.4, "left the ground, longest %.2f s" % _longest_air())


func test_the_roofs() -> void:
	for pop: Array in [[], [[411, 418.6]]]:
		_start(0.0, 330.0, 14.0)
		_ride_line([[0, 330], [0, 360], [14, 396], [14, 460], [8, 476]], pop, 488.0)
		_check(bails.is_empty() and _down() > 486.0, "roofs with pops %s: bails %s, got to %.0f" % [pop, bails, _down()])


func test_the_alley() -> void:
	_start(0.0, 430.0, 13.0)
	_ride_line([[0, 430], [0, 440], [-6, 466], [-23.4, 489], [-23.4, 569], [-8, 592]], [], 600.0)
	_check(bails.is_empty() and _down() > 598.0, "through the alley: bails %s, got to %.0f" % [bails, _down()])


func test_the_snowplough() -> void:
	for run: Array in [[14.5, [[606, 613.8]]], [14.5, []], [10.0, []]]:
		_start(0.0, 570.0, run[0])
		_ride_line([[0, 570], [0, 700]], run[1], 672.0)
		_check(bails.is_empty() and _down() > 670.0, "over the plough at %.0f m/s, pops %s: bails %s, got to %.0f" % [run[0], run[1], bails, _down()])
	_start(4.6, 584.0, 14.0)
	_ride_line([[4.6, 584], [4.6, 650]], [], 660.0)
	_check(bails.is_empty(), "round the plough, got %s" % [bails])


func test_the_last_jump() -> void:
	for pop: Array in [[], [[805, 811.8]]]:
		_start(0.0, 770.0, 14.0)
		_ride_line([[0, 770], [0, 900]], pop, 880.0)
		_check(bails.is_empty() and _down() > 878.0, "last jump with pops %s: bails %s" % [pop, bails])
		_check(_longest_air() > 0.5, "worth jumping, %.2f s" % _longest_air())


func test_stairs_can_just_be_ridden() -> void:
	# Between the rails, without popping.
	for run: Array in [[-8.4, 100.0, 170.0], [-23.0, 292.0, 345.0], [-9.25, 390.0, 432.0], [8.4, 487.0, 530.0], [-8.2, 680.0, 735.0]]:
		_start(run[0], run[1], 11.0)
		_ride_line([[run[0], run[1]], [run[0], 900]], [], run[2])
		_check(bails.is_empty() and _down() > (run[2] as float) - 1.0, "stairs from %s: bails %s, got to %.0f" % [run, bails, _down()])


# --- Every rail ---------------------------------------------------------------

func test_every_rail_can_be_caught() -> void:
	for title: String in spot.rails:
		if title.begins_with("CarRoof"):
			continue
		var rail: Rail = spot.rails[title]
		var from := -rail.sample(0.0).z
		var x := rail.sample(0.0).x
		var at := from - 17.0
		for deck: Dictionary in spot.decks.values():
			if x > deck.x.x and x < deck.x.y and deck.pieces[0].d0 < from and deck.pieces[-1].d1 > from:
				at = minf(at, deck.pieces[0].d0 - 6.0)
		if title == "DoubleRailLow":
			at = 413.0
		elif title == "Parapet":
			at = 424.6
		var caught := 0
		for i in 13:
			var release := from - 9.0 + i
			_start(x, at, 13.0)
			var rider := LineRider.new(board)
			rider.path = PackedVector2Array([Vector2(x, 0), Vector2(x, 1000)])
			rider.pops = PackedVector2Array([Vector2(release - 6.0, release)])
			var t := 0.0
			while t < 5.0 and _down() < from + rail.length + 2.0 and title not in grinds:
				rider.ride(DT)
				board.tick(DT)
				t += DT
			if title in grinds:
				caught += 1
		_check(caught >= 3, "%s caught from %d of 13 pops" % [title, caught])


func test_a_buried_car_can_be_slid_or_cleared() -> void:
	for car: Array in [["CarRoof", 3.6, 152.0], ["CarRoofLow", 2.4, 530.0]]:
		var slid := 0
		for speed: float in [7.0, 8.0, 9.0, 10.0, 11.0, 12.0, 13.0, 14.0, 15.0]:
			for pop: Array in [[], [[(car[2] as float) - 6.0, (car[2] as float) - 0.2]]]:
				_start(car[1], (car[2] as float) - 12.0, speed)
				_ride_line([[car[1], 0], [car[1], 1000]], pop, (car[2] as float) + 22.0)
				_check(bails.is_empty(), "over %s at %.0f m/s, pops %s: %s" % [car[0], speed, pop, bails])
				if car[0] in grinds:
					slid += 1
		_check(slid >= 3, "%s slid %d of 18 times" % [car[0], slid])


# --- What stops you -----------------------------------------------------------

func test_walls_cars_and_snowbanks_hold() -> void:
	# x, d, sideways, speed: shop fronts, a parked car, side streets, the way back up.
	for run: Array in [[0.0, 30.0, 1.0, 9.0], [0.0, 160.0, -1.0, 9.0], [5.9, 66.0, 0.0, 13.0], [0.0, 97.0, 1.0, 12.0], [0.0, 385.0, -1.0, 12.0],
			[0.0, 289.0, -1.0, 12.0], [-23.0, 520.0, 0.8, 10.0], [0.0, -10.0, 1.0, 12.0], [12.0, 890.0, 0.8, 12.0]]:
		_start(run[0], run[1], 0.0)
		var going := Vector3(run[2], 0.0, -0.35).normalized()
		board.place(Transform3D(Basis.looking_at(going), board.global_position), going * (run[3] as float))
		var good := true
		for i in 300:
			board.tick(DT)
			good = good and not spot.is_outside(board.global_position)
		_check(good, "stayed in the city from %s, ended %s" % [run, board.global_position])


func test_getting_up_faces_a_way_out() -> void:
	_start(-9.4, 60.0, 0.0)
	var way := spot.way_out(Vector3(5.95, spot.surface(5.95, 76.6), -76.6))
	_check(way != Vector3.ZERO and way.z > -0.9, "not straight into the parked car, got %s" % way)
	way = spot.way_out(Vector3(0.0, spot.surface(0.0, 300.0), -300.0))
	_check(way.is_equal_approx(Vector3(0, 0, -1)), "downhill when clear, got %s" % way)


func test_mashing_never_breaks_the_city() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 41
	for run in 40:
		var d := rng.randf_range(0.0, 850.0)
		_start(rng.randf_range(-4.5, 4.5), d, rng.randf_range(4.0, 16.0))
		var good := true
		for i in 480:
			if i % 17 == 0:
				var sticks := board.intent
				sticks.steer = Vector2(rng.randf_range(-1, 1), rng.randf_range(-1, 1))
				sticks.trick = Vector2(rng.randf_range(-1, 1), rng.randf_range(-1, 1))
				sticks.pop_button = rng.randf() > 0.6
			board.tick(DT)
			if board.mode == BoardBody.Mode.BAIL and board.bail_time > 1.0:
				board.stand_up(spot.way_out(board.global_position))
			var p := board.global_position
			good = good and p.is_finite() and p.y > Downtown.height(p.x, -p.z) - 0.6
			if not good or spot.is_outside(p):
				break
		_check(good, "run %d stayed on top of the snow, ended %s" % [run, board.global_position])


# --- The clock ----------------------------------------------------------------

func test_the_clock_times_a_run() -> void:
	var clock := main.clock
	clock.best_time = INF
	clock.best_style = 0
	main.restart()
	_check(clock.state == RunClock.State.READY, "waiting at the gate")
	main.tricks.total = 1230
	board.place(Transform3D(Basis.IDENTITY, Vector3(0, spot.surface(0, 0), 0)), Vector3(0, 0, -8))
	main.input.enabled = false
	main._physics_process(DT)
	_check(clock.state == RunClock.State.RIDING, "running once under way")
	for i in 120:
		main._physics_process(DT)
	_check(absf(clock.time - 1.0) < 0.05, "counts seconds, got %.2f" % clock.time)
	board.place(Transform3D(Basis.IDENTITY, Vector3(0, spot.surface(0, END - 1.0), -(END - 1.0))), Vector3(0, 0, -12))
	for i in 60:
		main._physics_process(DT)
	_check(clock.state == RunClock.State.DONE, "stopped at the finish")
	_check(clock.beat_time and clock.beat_style and clock.best_style == 1230, "kept as the best run")
	var stopped := clock.time
	for i in 600:
		main._physics_process(DT)
	_check(clock.time == stopped and clock.state == RunClock.State.DONE, "still showing the result after rolling out")
	_check(board.speed() < 6.0 and _down() < Downtown.BOTTOM, "the square slows you down, %.1f m/s at %.0f" % [board.speed(), _down()])
	main.restart()
	_check(clock.state == RunClock.State.READY and main.tricks.total == 0, "ride again starts afresh")


func test_a_marker_makes_it_practice() -> void:
	main.restart()
	for i in 5:
		main._physics_process(DT)
	main.return_to_marker()
	_check(main.clock.state == RunClock.State.READY, "with no marker set, going back is a fresh run")
	board.place(Transform3D(Basis.IDENTITY, Vector3(0, spot.surface(0, 40), -40)), Vector3(0, 0, -9))
	for i in 5:
		main._physics_process(DT)
	main.set_marker()
	main.return_to_marker()
	_check(main.clock.state == RunClock.State.OFF, "no time for a run from a marker")
	main.restart()
	_check(main.clock.state == RunClock.State.READY, "a restart is a real run again")


func test_times_read_well() -> void:
	_check(RunClock.as_text(62.36) == "1:02.4", "got %s" % RunClock.as_text(62.36))
	_check(RunClock.as_text(59.97) == "1:00.0", "got %s" % RunClock.as_text(59.97))
	_check(RunClock.as_text(INF) == "-", "nothing yet reads as a dash")
