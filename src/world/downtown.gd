class_name Downtown
extends Spot
## City streets: nine steep blocks downhill, a level crossing after each, and a
## square at the bottom. The street itself is the fast line. Stairs, docks, roofs
## and an alley leave it at one crossing and come back at the next.
##
## Everything that can be ridden is laid out here, in metres: "d" is distance down
## the street, x is to the right of its middle. downtown_dressing.gd only decorates.

const BLOCK := 78.0
const CROSSING := 18.0
const PITCH := BLOCK + CROSSING
const FIRST := 10.0
## How steep each block is, in degrees.
const STEEP: Array[float] = [9.5, 11.5, 12.0, 9.0, 12.5, 10.5, 12.0, 11.0, 8.5]
const CROSSING_STEEP := 2.5
const KERB := 7.0              # half the road
const FACE := 11.5             # where the buildings start
const PAVEMENT := 0.13
const SIDE_END := 24.0         # snowbanks close the side streets here
const TOP := -40.0
const FINISH := 874.0
const BOTTOM := 936.0
const SQUARE := 34.0           # half the width of the square at the bottom
const STAIR := 0.577           # 30 degrees
const PROFILE_STEP := 0.25

## Side streets that stay open further out than SIDE_END: crossing, side, how far.
const LONGER := {Vector2i(2, -1): 38.0, Vector2i(3, -1): 38.0, Vector2i(3, 1): 26.0, Vector2i(4, 1): 26.0,
		Vector2i(4, -1): 30.0, Vector2i(5, -1): 30.0}

## Snow shaped into ramps. x, lip (where it ends), length, height at the lip, half width.
const KICKERS: Array = [
	[-2.6, 44.0, 5.0, 0.75, 1.5], [2.8, 68.0, 6.0, 1.0, 1.7],              # a warm-up
	[3.6, 152.0, 5.5, 1.10, 1.3],                                          # over a buried car
	[-1.5, 236.0, 6.0, 1.0, 1.8],
	[-23.0, 508.0, 5.0, 0.85, 1.6], [-21.7, 537.0, 4.5, 0.95, 1.0], [-23.0, 557.0, 6.0, 1.15, 2.0],  # the alley
	[2.4, 530.0, 5.5, 1.10, 1.3],
	[0.0, 614.0, 9.0, 2.0, 3.2],                                           # over the snowplough
	[0.0, 812.0, 8.0, 1.5, 3.0],                                           # the last one
]
## Snow piled up to land on. x, where the top is, height there, where it runs out,
## half width, how softly its sides fall away, how long its uphill face is.
const LANDINGS: Array = [
	[10.2, 241.0, 1.9, 254.0, 2.5, 1.2, 1.6],
	[14.0, 449.0, 3.6, 468.0, 5.6, 2.2, 2.2],
	[0.0, 628.0, 1.7, 650.0, 4.0, 1.6, 2.0],
	[0.0, 822.0, 1.25, 840.0, 3.4, 1.4, 9.8],
]
## Built things you can ride on: raised pavements, docks and roofs. Each is a run of
## pieces starting at d with its top `rise` above the street. A piece is [kind,
## length, slope down]; length 0 means until it meets the street again.
const DECKS: Array = [
	{"name": "Steps", "x": Vector2(-11.5, -7.1), "d": 109.0, "rise": 0.13, "of": "concrete",
			"run": [["flat", 19.0, 0.03], ["stairs", 0.0, STAIR]]},
	{"name": "DockA", "x": Vector2(7.6, 12.6), "d": 206.0, "rise": 0.13, "of": "dock", "run": [["flat", 13.0, 0.03]]},
	{"name": "DockB", "x": Vector2(7.6, 12.6), "d": 224.0, "after": "DockA", "drop": 1.15, "of": "dock", "run": [["flat", 12.0, 0.12]]},
	{"name": "Plaza", "x": Vector2(-34.0, -8.5), "d": 301.0, "rise": 0.12, "of": "concrete",
			"run": [["flat", 24.0, 0.03], ["stairs", 0.0, STAIR]]},
	{"name": "RoofA", "x": Vector2(8.0, 20.0), "d": 398.0, "rise": 0.10, "of": "roof", "run": [["flat", 21.0, 0.03]]},
	{"name": "RoofB", "x": Vector2(8.0, 20.0), "d": 424.0, "after": "RoofA", "drop": 1.6, "of": "roof", "run": [["flat", 19.0, 0.13]]},
	{"name": "DoubleSet", "x": Vector2(-11.5, -7.1), "d": 396.0, "rise": 0.13, "of": "concrete",
			"run": [["flat", 13.0, 0.03], ["stairs", 3.6, STAIR], ["flat", 9.0, 0.03], ["stairs", 0.0, STAIR]]},
	{"name": "BankSteps", "x": Vector2(7.1, 11.5), "d": 494.0, "rise": 0.13, "of": "concrete",
			"run": [["flat", 17.0, 0.03], ["stairs", 0.0, STAIR]]},
	{"name": "LongSet", "x": Vector2(-11.5, -7.1), "d": 686.0, "rise": 0.13, "of": "concrete",
			"run": [["flat", 20.0, 0.03], ["stairs", 4.0, STAIR], ["flat", 4.0, 0.03], ["stairs", 0.0, STAIR]]},
]
## Things to grind. Points are x, height above whatever is under it, d. "on" names a
## deck: its d then counts from that deck's stairs, and "steps" runs them all.
const RAILS: Array = [
	{"name": "FirstRail", "kind": "rail", "at": [Vector3(-9.2, 0.45, 56.0), Vector3(-9.2, 0.45, 68.0)]},
	{"name": "PlanterLedge", "kind": "ledge", "wide": 0.7, "at": [Vector3(8.6, 0.48, 46.0), Vector3(8.6, 0.48, 58.0)]},
	{"name": "StepRail", "kind": "rail", "on": "Steps", "x": -9.4, "high": 0.52},
	{"name": "StepHubba", "kind": "ledge", "wide": 0.42, "on": "Steps", "x": -7.32, "high": 0.46},
	{"name": "CarRoof", "kind": "car", "at": [Vector3(3.6, 1.50, 154.9), Vector3(3.6, 1.50, 157.9)]},
	{"name": "KinkRail", "kind": "rail", "at": [Vector3(-9.2, 0.48, 222.0), Vector3(-9.2, 0.48, 228.0), Vector3(-9.2, 1.05, 231.5), Vector3(-9.2, 0.55, 239.0)]},
	{"name": "PlazaRailLeft", "kind": "rail", "on": "Plaza", "x": -26.0, "high": 0.52},
	{"name": "PlazaHubba", "kind": "ledge", "wide": 0.6, "on": "Plaza", "x": -20.5, "high": 0.48},
	{"name": "PlazaRailRight", "kind": "rail", "on": "Plaza", "x": -15.0, "high": 0.52},
	{"name": "BenchNear", "kind": "ledge", "wide": 0.6, "at": [Vector3(-13.5, 0.46, 344.0), Vector3(-13.5, 0.46, 351.0)]},
	{"name": "BenchFar", "kind": "ledge", "wide": 0.6, "at": [Vector3(-28.5, 0.46, 344.0), Vector3(-28.5, 0.46, 351.0)]},
	{"name": "Barriers", "kind": "barrier", "at": [Vector3(2.2, 0.62, 318.0), Vector3(2.2, 0.62, 342.0)]},
	{"name": "Parapet", "kind": "ledge", "wide": 0.35, "deck": "RoofB", "at": [Vector3(8.3, 0.42, 427.5), Vector3(8.3, 0.42, 441.5)]},
	{"name": "DoubleRailTop", "kind": "rail", "on": "DoubleSet", "set": 0, "lead": 3.0, "x": -9.9, "high": 0.50},
	{"name": "DoubleRailLow", "kind": "rail", "on": "DoubleSet", "set": 1, "lead": 3.0, "x": -8.6, "high": 0.50},
	{"name": "PipeRail", "kind": "rail", "at": [Vector3(-24.6, 0.48, 514.0), Vector3(-24.6, 0.48, 530.0)]},
	{"name": "CarRoofLow", "kind": "car", "at": [Vector3(2.4, 1.50, 532.9), Vector3(2.4, 1.50, 535.9)]},
	{"name": "BankRail", "kind": "rail", "on": "BankSteps", "x": 9.4, "high": 0.52},
	{"name": "BankHubba", "kind": "ledge", "wide": 0.42, "on": "BankSteps", "x": 7.32, "high": 0.46},
	{"name": "RoadworkLeft", "kind": "barrier", "at": [Vector3(-6.1, 0.62, 594.0), Vector3(-6.1, 0.62, 612.0)]},
	{"name": "RoadworkRight", "kind": "barrier", "at": [Vector3(6.1, 0.62, 594.0), Vector3(6.1, 0.62, 612.0)]},
	{"name": "MedianRail", "kind": "rail", "at": [Vector3(0.0, 0.48, 700.0), Vector3(0.0, 0.48, 724.0)]},
	{"name": "MedianLedge", "kind": "ledge", "wide": 0.9, "at": [Vector3(0.0, 0.48, 735.0), Vector3(0.0, 0.48, 749.0)]},
	{"name": "LongRail", "kind": "rail", "on": "LongSet", "set": -1, "lead": 5.0, "x": -9.3, "high": 0.52},
	{"name": "StopBench", "kind": "ledge", "wide": 0.5, "at": [Vector3(8.4, 0.45, 716.0), Vector3(8.4, 0.45, 722.0)]},
]
## Parked cars: x, d, which one, colour. The two under CarRoof rails can be slid.
const CARS: Array = [
	[-5.95, 28.0, "car_saloon", 0], [-5.9, 33.6, "car_hatch", 3], [-5.95, 76.0, "van", 1], [5.95, 24.0, "car_wagon", 2],
	[5.9, 36.0, "car_saloon", 4], [5.95, 80.0, "car_hatch", 1],
	[3.6, 156.0, "car_wagon", 1], [5.95, 122.0, "van", 5], [5.9, 128.5, "car_saloon", 3], [5.95, 174.0, "car_hatch", 0],
	[-5.95, 115.0, "car_wagon", 4], [-5.9, 121.0, "car_hatch", 2], [-5.95, 176.0, "car_saloon", 5],
	[-5.95, 226.0, "car_hatch", 5], [-5.9, 231.5, "car_wagon", 0], [-5.95, 264.0, "van", 3], [5.95, 216.0, "car_saloon", 1],
	[5.9, 222.0, "car_hatch", 4], [5.95, 229.0, "car_saloon", 2],
	[5.95, 312.0, "van", 0], [5.9, 318.5, "car_wagon", 5], [5.95, 351.0, "car_saloon", 1], [5.9, 357.0, "car_hatch", 3],
	[-5.95, 311.0, "car_hatch", 1], [-5.9, 316.4, "car_saloon", 4], [-5.95, 322.6, "car_wagon", 3],
	[5.95, 405.0, "car_wagon", 3], [5.9, 411.0, "car_saloon", 0], [5.95, 432.0, "van", 1], [-5.95, 404.5, "car_saloon", 2],
	[-5.9, 410.0, "car_hatch", 5], [-5.95, 436.0, "car_hatch", 1], [-5.9, 441.6, "car_wagon", 0],
	[2.4, 534.0, "car_wagon", 0], [5.95, 503.0, "car_saloon", 5], [5.9, 508.6, "car_hatch", 2], [-5.95, 507.0, "van", 4],
	[-5.9, 513.4, "car_saloon", 1], [-5.95, 519.2, "car_hatch", 3], [-5.95, 550.0, "car_wagon", 2], [5.95, 553.0, "car_saloon", 4],
	[5.95, 696.0, "car_hatch", 0], [5.95, 738.0, "van", 2], [5.9, 744.5, "car_saloon", 3], [-5.95, 699.0, "car_wagon", 5],
	[-5.9, 705.0, "car_hatch", 4], [-5.95, 745.0, "car_saloon", 1],
]
## Half the length of each kind, and how tall what blocks you is.
const CAR_SIZES := {"car_wagon": Vector2(2.3, 1.25), "car_saloon": Vector2(2.25, 1.2), "car_hatch": Vector2(1.85, 1.25), "van": Vector2(2.55, 2.0)}
const PLOUGH_AT := 620.6

## Ground beyond the pavements that can be ridden: x from, x to, d from, d to.
const OPEN := [
	Rect2(-34.0, 298.0, 34.0 - FACE, 78.0),       # the plaza
	Rect2(FACE, 394.0, 20.0 - FACE, 78.0),        # under and between the roofs
	Rect2(-26.0, 490.0, 6.0, 78.0),               # the alley
	Rect2(FACE, 202.0, 1.1, 78.0),                # behind the docks
]

static var _profile := PackedFloat32Array()

var decks := {}
var rails := {}
@onready var sun: DirectionalLight3D = $Sun


func _ready() -> void:
	_lay_out_decks()
	_build_ground()
	_build_decks()
	_build_rails()
	_build_walls()
	var dressing := get_node_or_null("Dressing")
	if dressing:
		dressing.dress(self)


# --- What a place has to answer ----------------------------------------------

func start_transform() -> Transform3D:
	return Transform3D(Basis.IDENTITY, Vector3(0.0, height(0.0, -22.0), 22.0))


func is_outside(at: Vector3) -> bool:
	return absf(at.x) > 48.0 or -at.z > BOTTOM - 2.0 or -at.z < TOP + 2.0 or at.y < profile(-at.z) - 6.0


func title() -> String:
	return "DOWNTOWN"


func finish_line() -> float:
	return FINISH


## Stairs, docks, roofs, rails and both big jumps, top to bottom.
func demo_rider(board: BoardBody) -> RefCounted:
	var rider := LineRider.new(board)
	rider.path = PackedVector2Array([Vector2(0, -22), Vector2(0, 86), Vector2(-9.4, 108), Vector2(-9.4, 146), Vector2(0, 170), Vector2(0, 184),
			Vector2(10, 204), Vector2(10, 262), Vector2(2.2, 300), Vector2(2.2, 356), Vector2(14, 396), Vector2(14, 462), Vector2(9.4, 492),
			Vector2(9.4, 528), Vector2(0, 566), Vector2(0, 870), Vector2(0, 940)])
	rider.pops = PackedVector2Array([Vector2(112.5, 118.5), Vector2(214.0, 218.6), Vector2(309.0, 314.5), Vector2(411.0, 418.6),
			Vector2(495.5, 501.0), Vector2(606.0, 613.8), Vector2(691.0, 696.5), Vector2(727.0, 732.0), Vector2(805.0, 811.8)])
	rider.tricks = [[124.0, 137.0, "slide", 86.0], [219.5, 227.0, "grab_right"], [318.0, 342.0, "slide", -86.0],
			[419.0, 432.0, "spin", 180.0], [507.0, 518.0, "slide", 86.0], [614.0, 640.0, "spin", 360.0], [618.0, 630.0, "grab_right"],
			[700.0, 724.0, "slide", 86.0], [812.0, 830.0, "spin", -360.0], [814.0, 824.0, "grab_left"]]
	return rider


## The ground plan the round map draws.
func fill_map(map: MiniMap) -> void:
	map.reach = 62.0
	var dim := Color(0.25, 0.255, 0.26)
	var mid := Color(0.31, 0.315, 0.32)
	var pale := Color(0.45, 0.455, 0.46)
	var box := func(x0: float, x1: float, d0: float, d1: float) -> PackedVector2Array:
		return PackedVector2Array([Vector2(x0, -d0), Vector2(x1, -d0), Vector2(x1, -d1), Vector2(x0, -d1)])
	map.patches = []
	for k in STEEP.size():
		for side: int in [-1, 1]:
			for lot: Dictionary in lots(k, side):
				map.patches.append([mid if (k + side) % 2 == 0 else dim, box.call(lot.x, lot.x + side * minf(lot.deep, 30.0), lot.d0, lot.d1)])
	for deck: Dictionary in decks.values():
		map.patches.append([pale, box.call(deck.x.x, deck.x.y, deck.pieces[0].d0, deck.pieces[-1].d1)])
	map.route = PackedVector2Array()
	for i in 46:
		map.route.append(Vector2(0.0, -lerpf(-22.0, FINISH, i / 45.0)))


## Downhill if that is clear, or else back toward the street.
func way_out(at: Vector3) -> Vector3:
	var home := -signf(at.x) if absf(at.x) > 1.0 else 1.0
	for way: Vector3 in [Vector3(0, 0, -1), Vector3(home * 0.5, 0, -1), Vector3(home, 0, -0.15), Vector3(-home, 0, -0.15), Vector3(0, 0, 1)]:
		var look := PhysicsRayQueryParameters3D.create(at + Vector3.UP * 0.75, at + Vector3.UP * 0.75 + way.normalized() * 5.0, WALL_LAYER)
		if get_world_3d().direct_space_state.intersect_ray(look).is_empty():
			return way.normalized()
	return Vector3.ZERO


# --- Shape of the hill -------------------------------------------------------

static func block_start(k: int) -> float:
	return FIRST + k * PITCH


## Height of the middle of the street.
static func profile(d: float) -> float:
	if _profile.is_empty():
		_integrate()
	var f := clampf((d - TOP) / PROFILE_STEP, 0.0, _profile.size() - 1.001)
	var i := int(f)
	return lerpf(_profile[i], _profile[i + 1], f - i)


static func _integrate() -> void:
	var count := int((BOTTOM + 24.0 - TOP) / PROFILE_STEP)
	var made := PackedFloat32Array()
	made.resize(count)
	var h := 0.0
	for i in count:
		made[i] = h
		h -= tan(deg_to_rad(_steepness(TOP + i * PROFILE_STEP))) * PROFILE_STEP
	var zero := made[int(-TOP / PROFILE_STEP)]
	for i in count:
		made[i] -= zero
	_profile = made


static func _steepness(d: float) -> float:
	if d < FIRST:
		# A crest to drop in from.
		return 13.0 * smoothstep(-25.0, -20.0, d) * (1.0 - smoothstep(-12.0, -5.0, d)) \
				+ CROSSING_STEEP * smoothstep(-12.0, -5.0, d) * (1.0 - smoothstep(FIRST - 1.0, FIRST, d)) \
				+ lerpf(CROSSING_STEEP, STEEP[0], 0.0) * smoothstep(FIRST - 1.0, FIRST, d)
	var k := int((d - FIRST) / PITCH)
	if k >= STEEP.size():
		# The square: level, then a touch uphill to slow you down.
		var end := block_start(STEEP.size()) - CROSSING
		return lerpf(CROSSING_STEEP, -3.5, smoothstep(end + 22.0, end + 55.0, d))
	var into := d - block_start(k)
	if into > BLOCK:
		return CROSSING_STEEP
	# A crisp edge to come over at the top, a smooth bowl at the bottom.
	var on := smoothstep(0.0, 2.0, into) * (1.0 - smoothstep(BLOCK - 9.0, BLOCK, into))
	return lerpf(CROSSING_STEEP, STEEP[k], on)


## How far into a crossing d is: 0 in the middle of a block, 1 well inside a crossing.
static func crossing(d: float) -> float:
	if d < FIRST:
		return 1.0
	if d > block_start(STEEP.size()) - CROSSING:
		return 1.0
	var into := fposmod(d - FIRST, PITCH)
	return smoothstep(BLOCK - 1.5, BLOCK, into) * (1.0 - smoothstep(PITCH - 1.5, PITCH, into))


static func side_end(d: float, side: int) -> float:
	if d < FIRST or d > block_start(STEEP.size()) - CROSSING - 1.0:
		return SQUARE
	return LONGER.get(Vector2i(int((d - FIRST) / PITCH), side), SIDE_END)


## Height of the snow at x, d, without decks.
static func height(x: float, d: float) -> float:
	var h := profile(d)
	var off := absf(x)
	var cross := crossing(d)
	# Pavements, and the ridge a plough leaves along them.
	h += PAVEMENT * smoothstep(KERB - 0.15, KERB + 0.35, off) * (1.0 - cross)
	return h + piled(x, d)


## How much snow has been heaped on the street at x, d: ridges, banks and ramps.
static func piled(x: float, d: float) -> float:
	var h := 0.0
	var off := absf(x)
	var side := 1 if x > 0.0 else -1
	if off > KERB - 1.6 and off < KERB + 1.2:
		h += _ridge(d, side) * exp(-pow((off - KERB + 0.15) / 0.55, 2.0))
	# Banks that close the side streets.
	if off > 18.0:
		var end := side_end(d, side)
		if off > end - 3.5:
			h += 2.6 * smoothstep(end - 3.5, end + 1.5, off)
	for k: Array in KICKERS:
		var lip: float = k[1]
		var long: float = k[2]
		if d <= lip and d > lip - long and absf(x - k[0]) < (k[4] as float) + 0.5:
			var t := (d - lip + long) / long
			h += (k[3] as float) * t * t * (1.0 - smoothstep(k[4], (k[4] as float) + 0.5, absf(x - k[0])))
	for l: Array in LANDINGS:
		var top: float = l[1]
		var rise: float = l[6]
		var out := absf(x - l[0])
		if d > top - rise and d < l[3] and out < (l[4] as float) + (l[5] as float):
			var along := smoothstep(top - rise, top, d) if d < top else 1.0 - (d - top) / ((l[3] as float) - top)
			# Rounded where it meets the street.
			along = maxf(along, 0.0)
			h += (l[2] as float) * along * (1.0 - smoothstep(l[4], (l[4] as float) + (l[5] as float), out))
	return h


## Whether any ramp or landing crosses the street this far down.
static func _has_ramp(d: float) -> bool:
	for k: Array in KICKERS:
		if d <= k[1] and d > (k[1] as float) - (k[2] as float):
			return true
	for l: Array in LANDINGS:
		if d > (l[1] as float) - (l[6] as float) and d < l[3]:
			return true
	return false


## Ploughed snow along the kerb, with gaps to get through near the crossings.
static func _ridge(d: float, side: int) -> float:
	if d < FIRST or d > block_start(STEEP.size()) - CROSSING:
		return 0.0
	var into := fposmod(d - FIRST, PITCH)
	var there := smoothstep(16.0, 22.0, into) * (1.0 - smoothstep(BLOCK - 20.0, BLOCK - 14.0, into))
	var lumps := 0.55 + 0.45 * sin(d * 0.37 + side * 1.9) * sin(d * 0.113 + side)
	return 0.42 * there * maxf(lumps, 0.0)


## The highest thing you can stand on at x, d.
func surface(x: float, d: float) -> float:
	var h := height(x, d)
	for deck: Dictionary in decks.values():
		if x < deck.x.x or x > deck.x.y:
			continue
		for piece: Dictionary in deck.pieces:
			if d >= piece.d0 and d <= piece.d1:
				h = maxf(h, lerpf(piece.y0, piece.y1, (d - piece.d0) / (piece.d1 - piece.d0)))
	return h


# --- Building it -------------------------------------------------------------

## Works out where every deck's pieces start and end.
func _lay_out_decks() -> void:
	for plan: Dictionary in DECKS:
		var d: float = plan.d
		var y: float
		if plan.has("after"):
			y = (decks[plan.after].pieces[-1] as Dictionary).y1 - (plan.drop as float)
		else:
			y = profile(d) + (plan.rise as float)
		var pieces: Array[Dictionary] = []
		for part: Array in plan.run:
			var long: float = part[1]
			var slope: float = part[2]
			if long == 0.0:
				while y - slope * long > profile(d + long) + PAVEMENT and long < 40.0:
					long += 0.02
			pieces.append({"kind": part[0], "d0": d, "d1": d + long, "y0": y, "y1": y - slope * long})
			d += long
			y -= slope * long
		decks[plan.name] = {"x": plan.x, "of": plan.of, "pieces": pieces}


static func _steps(from: float, to: float, gap: float) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	var n := maxi(1, int(ceilf((to - from) / gap - 0.001)))
	for i in n + 1:
		out.append(lerpf(from, to, float(i) / n))
	return out


## Where rows of the ground go: close together on ramps, far apart elsewhere, and
## two almost touching at each lip so it stays crisp.
static func _rows(from: float, to: float) -> PackedFloat32Array:
	var marks: Array[float] = [from, to]
	for k: Array in KICKERS:
		marks.append_array([(k[1] as float) - (k[2] as float), k[1], (k[1] as float) + 0.03])
	for l: Array in LANDINGS:
		marks.append_array([(l[1] as float) - (l[6] as float), l[1], l[3]])
	for i in STEEP.size():
		marks.append_array([block_start(i), block_start(i) + 3.0, block_start(i) + BLOCK - 1.5, block_start(i) + BLOCK])
	marks.sort()
	var out := PackedFloat32Array([from])
	for i in marks.size() - 1:
		var a := marks[i]
		var b := marks[i + 1]
		if b <= from + 0.001 or a >= to - 0.001 or b - a < 0.001:
			continue
		out.append_array(_steps(a, b, 0.30 if b - a < 14.0 else 0.75).slice(1))
	return out


## Splits the ground into pieces small enough to be skipped when out of view.
func _build_ground() -> void:
	var jobs: Array[Dictionary] = []
	var street := PackedFloat32Array()
	for x: float in [-FACE - 0.6, -FACE]:
		street.append(x)
	street.append_array(_steps(-FACE, -5.0, 0.26).slice(1))
	street.append_array(_steps(-5.0, 5.0, 0.36).slice(1))
	street.append_array(_steps(5.0, FACE, 0.26).slice(1))
	street.append(FACE + 0.6)
	var d := TOP
	while d < BOTTOM - 1.0:
		var next := minf(d + 48.0, BOTTOM)
		jobs.append({"xs": street, "ds": _rows(d, next)})
		d = next
	for k in STEEP.size() - 1:
		var from := block_start(k) + BLOCK
		for side: int in [-1, 1]:
			var end := side_end(from + 4.0, side)
			var xs := _steps(FACE, end - 3.5, 1.2)
			xs.append_array(_steps(end - 3.5, end + 1.5, 0.5).slice(1))
			xs.append_array(_steps(end + 1.5, 70.0, 6.0).slice(1))
			jobs.append(_side_job(xs, side, _steps(from - 0.8, from + CROSSING + 0.8, 1.0)))
	for area: Rect2 in OPEN:
		var left := area.position.x < 0.0
		var near := absf(area.end.x if left else area.position.x)
		var far := absf(area.position.x if left else area.end.x)
		jobs.append(_side_job(_steps(near, far + 0.5, 0.45), -1 if left else 1, _rows(area.position.y - 0.4, area.end.y + 0.4)))
	for ends: Vector2 in [Vector2(TOP, FIRST), Vector2(block_start(STEEP.size()) - CROSSING, BOTTOM)]:
		for side: int in [-1, 1]:
			jobs.append(_side_job(_steps(FACE, SQUARE + 4.0, 0.9), side, _steps(ends.x, ends.y, 1.0)))

	var made: Array = []
	made.resize(jobs.size())
	var task := WorkerThreadPool.add_group_task(func(i: int) -> void: made[i] = _ground_arrays(jobs[i]), jobs.size())
	WorkerThreadPool.wait_for_group_task_completion(task)
	var body := StaticBody3D.new()
	body.name = "Snow"
	body.collision_layer = SNOW_LAYER
	body.collision_mask = 0
	add_child(body)
	for arrays: Array in made:
		var mesh := ArrayMesh.new()
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		var part := MeshInstance3D.new()
		part.mesh = mesh
		part.material_override = LookKit.material("street_snow")
		body.add_child(part)
		var shape := CollisionShape3D.new()
		shape.shape = mesh.create_trimesh_shape()
		body.add_child(shape)


static func _side_job(out: PackedFloat32Array, side: int, ds: PackedFloat32Array) -> Dictionary:
	var xs := PackedFloat32Array()
	for x in out:
		xs.append(x * side)
	if side < 0:
		xs.reverse()
	return {"xs": xs, "ds": ds}


static func _ground_arrays(job: Dictionary) -> Array:
	var xs: PackedFloat32Array = job.xs
	var ds: PackedFloat32Array = job.ds
	var w := xs.size()
	var n := ds.size()
	var points := PackedVector3Array()
	var normals := PackedVector3Array()
	points.resize(w * n)
	normals.resize(w * n)
	var fresh := PackedColorArray()
	fresh.resize(w * n)
	fresh.fill(Color(0.0, 0.0, 0.0))
	# The same sums as height(), with whatever a whole row shares done once.
	var paved: Array[float] = []
	for x in xs:
		paved.append(PAVEMENT * smoothstep(KERB - 0.15, KERB + 0.35, absf(x)))
	for r in n:
		var d := ds[r]
		var middle := profile(d)
		var kept := 1.0 - crossing(d)
		var ramps := _has_ramp(d)
		for c in w:
			var x := xs[c]
			var off := absf(x)
			var heap := 0.0
			if ramps or off > 18.0 or (off > KERB - 1.6 and off < KERB + 1.2):
				heap = piled(x, d)
				fresh[r * w + c] = Color(clampf(heap * 4.0, 0.0, 1.0), 0.0, 0.0)
			points[r * w + c] = Vector3(x, middle + paved[c] * kept + heap, -d)
	for r in n:
		# Never average across a lip, or it would look soft.
		var r0 := r - 1 if r > 0 and ds[r] - ds[r - 1] > 0.04 else r
		var r1 := r + 1 if r < n - 1 and ds[r + 1] - ds[r] > 0.04 else r
		if r0 == r1:
			r1 = mini(r + 1, n - 1)
			r0 = maxi(r - 1, 0)
		for c in w:
			var across := points[r * w + mini(c + 1, w - 1)] - points[r * w + maxi(c - 1, 0)]
			var down := points[r1 * w + c] - points[r0 * w + c]
			normals[r * w + c] = across.cross(down).normalized()
	var indices := PackedInt32Array()
	indices.resize((w - 1) * (n - 1) * 6)
	var k := 0
	for r in n - 1:
		for c in w - 1:
			var a := r * w + c
			indices[k] = a
			indices[k + 1] = a + w
			indices[k + 2] = a + 1
			indices[k + 3] = a + 1
			indices[k + 4] = a + w
			indices[k + 5] = a + w + 1
			k += 6
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = points
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_COLOR] = fresh
	arrays[Mesh.ARRAY_INDEX] = indices
	return arrays


func _build_decks() -> void:
	var tops := StaticBody3D.new()
	tops.name = "DeckTops"
	tops.collision_layer = SNOW_LAYER
	tops.collision_mask = 0
	add_child(tops)
	var sides := StaticBody3D.new()
	sides.name = "DeckSides"
	sides.collision_layer = WALL_LAYER
	sides.collision_mask = 0
	add_child(sides)
	for title: String in decks:
		var deck: Dictionary = decks[title]
		var faces := PackedVector3Array()
		for p: Dictionary in deck.pieces:
			var a := Vector3(deck.x.x, p.y0, -p.d0)
			var b := Vector3(deck.x.y, p.y0, -p.d0)
			var c := Vector3(deck.x.y, p.y1, -p.d1)
			var e := Vector3(deck.x.x, p.y1, -p.d1)
			faces.append_array([a, e, b, b, e, c])
			# What stops you riding into its side. Just under the top, so it never
			# catches a board that is on it.
			var hull := ConvexPolygonShape3D.new()
			var down := Vector3.DOWN * 0.04
			var deep := Vector3(0.0, minf(profile(p.d1), p.y1) - 1.0, 0.0)
			hull.points = PackedVector3Array([a + down, b + down, c + down, e + down,
					Vector3(a.x, deep.y, a.z), Vector3(b.x, deep.y, b.z), Vector3(c.x, deep.y, c.z), Vector3(e.x, deep.y, e.z)])
			var block := CollisionShape3D.new()
			block.shape = hull
			sides.add_child(block)
		var top := ConcavePolygonShape3D.new()
		top.set_faces(faces)
		var shape := CollisionShape3D.new()
		shape.shape = top
		tops.add_child(shape)


## The stairs of a deck: which set, or -1 for from the first to the last.
func stairs(title: String, which := 0) -> Vector2:
	var sets: Array[Vector2] = []
	for p: Dictionary in decks[title].pieces:
		if p.kind == "stairs":
			sets.append(Vector2(p.d0, p.d1))
	return Vector2(sets[0].x, sets[-1].y) if which < 0 else sets[which]


func _build_rails() -> void:
	for plan: Dictionary in RAILS:
		var line := PackedVector3Array()
		if plan.has("on"):
			# Level over the edge, down the stairs, and just past the last one.
			var span := stairs(plan.on, plan.get("set", 0))
			var marks: Array[float] = [span.x - (plan.get("lead", 4.0) as float)]
			for p: Dictionary in decks[plan.on].pieces:
				if p.d0 >= span.x - 0.01 and p.d0 <= span.y - 0.01:
					marks.append(p.d0)
			marks.append(span.y)
			for d in marks:
				line.append(Vector3(plan.x, surface(plan.x, minf(d, span.y - 0.001)) + (plan.high as float), -d))
		else:
			for at: Vector3 in plan.at:
				line.append(Vector3(at.x, surface(at.x, at.z) + at.y, -at.z))
		var rail := Rail.new()
		rail.name = plan.name
		rail.drawn = plan.kind == "rail"
		rail.material = LookKit.material("steel_plain")
		rail.post_length = 0.9
		rail.post_spacing = 2.6
		rail.points = line
		rail.set_meta("kind", plan.kind)
		rail.set_meta("wide", plan.get("wide", 0.4))
		add_child(rail)
		rails[plan.name] = rail


## Everything else that stops you. The dressing puts buildings behind these.
func _build_walls() -> void:
	var body := StaticBody3D.new()
	body.name = "Walls"
	body.collision_layer = WALL_LAYER | RideCamera.SOLID_LAYER
	body.collision_mask = 0
	add_child(body)
	var parked := StaticBody3D.new()
	parked.name = "Parked"
	parked.collision_layer = WALL_LAYER
	parked.collision_mask = 0
	add_child(parked)
	for k in STEEP.size():
		for side: int in [-1, 1]:
			for lot: Dictionary in lots(k, side):
				var y := (profile(lot.d0) + profile(lot.d1)) * 0.5
				_box(body, Vector3(lot.x + side * lot.deep * 0.5, y, -(lot.d0 + lot.d1) * 0.5), Vector3(lot.deep, 80.0, lot.d1 - lot.d0))
			if k < STEEP.size() - 1:
				var mid := block_start(k) + BLOCK + CROSSING * 0.5
				_box(body, Vector3(side * (side_end(mid, side) + 3.0), profile(mid), -mid), Vector3(2.0, 60.0, CROSSING))
	for car: Array in CARS:
		var size: Vector2 = CAR_SIZES[car[2]]
		_lying(parked, Vector3(car[0], 0.0, car[1]), Vector3(1.75, size.y + 0.5, size.x * 2.0 - 0.1), size.y)
	_lying(parked, Vector3(0.0, 0.0, PLOUGH_AT), Vector3(2.4, 3.0, 9.0), 2.45)
	# Behind the start, around the square, and across the open ends.
	for side: int in [-1, 1]:
		_box(body, Vector3(side * (SQUARE + 1.0), profile(TOP), -(TOP + 25.0)), Vector3(2.0, 40.0, 54.0))
		_box(body, Vector3(side * (SQUARE + 1.0), profile(BOTTOM), -(BOTTOM - 38.0)), Vector3(2.0, 40.0, 84.0))
	_box(body, Vector3(0.0, profile(TOP), -(TOP + 1.0)), Vector3(80.0, 40.0, 2.0))
	_box(body, Vector3(0.0, profile(BOTTOM), -(BOTTOM - 1.0)), Vector3(80.0, 40.0, 2.0))


## The rows of buildings on one side of a block: where the fronts are, how deep.
static func lots(k: int, side: int) -> Array[Dictionary]:
	var a := block_start(k)
	var row := func(x: float, deep: float) -> Dictionary:
		return {"x": x, "deep": deep, "d0": a, "d1": a + BLOCK}
	match [k, side]:
		[2, 1]:
			return [row.call(12.6, 40.0)]
		[3, -1]:
			return [row.call(-34.0, 30.0)]
		[4, 1]:
			return [row.call(20.0, 40.0)]
		[5, -1]:
			return [row.call(-FACE, 20.0 - FACE), row.call(-26.0, 30.0)]
	return [row.call(FACE * side, 40.0)]


## A block standing on the street, tipped with the hill. `at` is x, unused, d.
static func _lying(body: StaticBody3D, at: Vector3, size: Vector3, top: float) -> void:
	var box := BoxShape3D.new()
	box.size = size
	var shape := CollisionShape3D.new()
	shape.shape = box
	shape.transform = on_street(at.x, at.z) * Transform3D(Basis.IDENTITY, Vector3(0.0, top - size.y * 0.5, 0.0))
	body.add_child(shape)


## Standing on the street at x, d, tipped with the hill and pointing down it.
static func on_street(x: float, d: float) -> Transform3D:
	var down := Vector3(0.0, profile(d + 1.5) - profile(d - 1.5), -3.0)
	return Transform3D(Basis.looking_at(down), Vector3(x, profile(d), -d))


static func _box(body: StaticBody3D, at: Vector3, size: Vector3) -> void:
	var box := BoxShape3D.new()
	box.size = size
	var shape := CollisionShape3D.new()
	shape.shape = box
	shape.position = at
	body.add_child(shape)
