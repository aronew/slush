class_name DowntownDressing
extends Node3D
## Everything you see downtown. Downtown says where the hill, ramps, stairs, rails
## and cars are; this puts a city around them out of the pieces in
## art/models/street_kit.glb (made by tools/look/make_street.py).
##
## Pieces are collected first and drawn as one batch per kind per block, so what is
## out of view costs nothing.

const STOREY := 3.3
const BAY := 3.6
const DEEP := 13.5
const FIRST := Downtown.FIRST
const PITCH := Downtown.PITCH
const BLOCK := Downtown.BLOCK

## wall, window, trim colour, shop colour, top, storeys low-high
const STYLES: Array = [
	["brick_red", "win_sash", Color(0.86, 0.80, 0.74), Color(0.12, 0.17, 0.20), "cornice", 2, 4],
	["brick_dark", "win_loft", Color(0.42, 0.42, 0.45), Color(0.09, 0.09, 0.10), "coping", 3, 5],
	["brick_pale", "win_arch", Color(0.80, 0.75, 0.70), Color(0.34, 0.10, 0.08), "cornice", 2, 4],
	["plaster_slate", "win_bay", Color(0.78, 0.76, 0.74), Color(0.62, 0.58, 0.53), "cornice", 2, 3],
	["brick_brown", "win_loft", Color(0.62, 0.55, 0.49), Color(0.10, 0.20, 0.18), "cornice", 3, 4],
	["plaster_coral", "win_bay", Color(0.90, 0.84, 0.78), Color(0.72, 0.68, 0.62), "cornice", 2, 3],
	["brick_old", "win_sash", Color(0.52, 0.50, 0.50), Color(0.40, 0.13, 0.08), "coping", 3, 4],
	["plaster_sand", "win_arch", Color(0.88, 0.80, 0.70), Color(0.17, 0.22, 0.29), "cornice", 2, 3],
	["plaster_bone", "win_bay", Color(0.66, 0.60, 0.55), Color(0.22, 0.27, 0.32), "cornice", 2, 3],
	["plaster_sage", "win_sash", Color(0.86, 0.82, 0.74), Color(0.13, 0.12, 0.13), "coping", 2, 4],
]
## Ways to share out the 22 bays along a block.
const SPLITS: Array = [[4, 5, 3, 6, 4], [3, 4, 5, 4, 6], [5, 3, 4, 3, 4, 3], [6, 4, 3, 5, 4], [4, 3, 5, 3, 3, 4], [3, 6, 3, 4, 6]]
const PAINTS: Array[Color] = [Color(0.62, 0.17, 0.10), Color(0.80, 0.77, 0.72), Color(0.13, 0.19, 0.25), Color(0.62, 0.42, 0.16),
		Color(0.10, 0.22, 0.21), Color(0.34, 0.36, 0.39)]
const CLOTHS: Array[Color] = [Color(0.76, 0.23, 0.14), Color(0.13, 0.24, 0.30), Color(0.13, 0.28, 0.20), Color(0.78, 0.50, 0.16), Color(0.20, 0.20, 0.23)]
## How far off each small thing is still drawn. Anything not here always is.
const REACH := {"air_con": 130.0, "pipe": 120.0, "wall_lamp": 170.0, "news_box": 110.0, "hydrant": 110.0, "bin": 110.0, "cone": 130.0,
		"crates": 110.0, "sign_blade": 200.0, "fire_escape": 240.0, "roof_vent": 220.0, "band": 260.0, "person_0": 190.0, "person_1": 190.0,
		"person_2": 190.0, "person_3": 190.0, "person_4": 190.0, "person_5": 190.0, "person_6": 190.0, "person_7": 190.0, "person_8": 190.0,
		"fence": 200.0, "bench_seat": 160.0, "awning": 260.0, "tree_a": 260.0, "tree_b": 260.0}
const NO_SHADOW := ["win_sash", "win_arch", "win_loft", "shop_middle", "shop_side", "doorway", "shutter", "sign_tall", "fence", "air_con", "pipe", "band", "festoon", "news_box", "cone", "wall_lamp"]
## What still casts a shadow in a browser.
const LITE_SHADOW := ["snowplough", "car_saloon", "car_hatch", "car_wagon", "van", "street_lamp", "tree_a", "tree_b", "bench_seat", "barrier"]
## How far off a browser still draws a piece. Lit windows and shops carry furthest.
const LITE_REACH := {"win_sash": 430.0, "win_arch": 430.0, "win_loft": 430.0, "win_bay": 430.0, "shop_middle": 330.0, "shop_side": 330.0,
		"finish_arch": 500.0, "festoon": 330.0, "cornice": 330.0, "sign_tall": 330.0, "water_tower": 330.0}

const SUN_TURN := 7.5
const SUN_HEIGHT := 12.5

var town: Downtown
var _meshes := {}
var _pools := {}
var _walls := {}
var _rng := RandomNumberGenerator.new()
var _solid: StaticBody3D
var _sign := 0


func dress(place: Downtown) -> void:
	town = place
	_rng.seed = 5
	_solid = StaticBody3D.new()
	_solid.name = "Props"
	_solid.collision_layer = Spot.WALL_LAYER
	_solid.collision_mask = 0
	add_child(_solid)
	_load_kit()
	for k in Downtown.STEEP.size():
		for side: int in [-1, 1]:
			_dress_side(k, side)
	_dress_ends()
	_dress_decks()
	_dress_rails()
	_dress_street()
	_dress_special()
	_place_people()
	_flush()
	_far_country()
	_set_sky()


# --- Collecting pieces -------------------------------------------------------

func _load_kit() -> void:
	var model := (load("res://art/models/street_kit.glb") as PackedScene).instantiate()
	for node in model.find_children("*", "MeshInstance3D", true, false):
		var mesh := (node as MeshInstance3D).mesh as ArrayMesh
		for i in mesh.get_surface_count():
			var theirs := mesh.surface_get_material(i)
			var ours := LookKit.material(theirs.resource_name if theirs else "")
			if ours:
				mesh.surface_set_material(i, ours)
		_meshes[String(node.name)] = mesh
	model.free()


## `colour` is a piece's own paint, `pick` chooses its picture.
func _put(piece: String, at: Transform3D, colour := Color.WHITE, pick := 0) -> void:
	var chunk := int(floorf((-at.origin.z - FIRST) / PITCH))
	var pool: Dictionary = _pools.get_or_add(Vector2i(chunk, hash(piece)), {"piece": piece, "at": [], "colour": [], "pick": []})
	pool.at.append(at)
	pool.colour.append(colour)
	pool.pick.append(Color(pick / 255.0, 0.0, 0.0, 0.0))


func _flush() -> void:
	for pool: Dictionary in _pools.values():
		var many := MultiMesh.new()
		many.transform_format = MultiMesh.TRANSFORM_3D
		many.use_colors = true
		many.use_custom_data = true
		many.mesh = _meshes[pool.piece]
		many.instance_count = pool.at.size()
		for i: int in many.instance_count:
			many.set_instance_transform(i, pool.at[i])
			many.set_instance_color(i, pool.colour[i])
			many.set_instance_custom_data(i, pool.pick[i])
		var node := MultiMeshInstance3D.new()
		node.multimesh = many
		if REACH.has(pool.piece):
			node.visibility_range_end = REACH[pool.piece]
		if Lite.on():
			node.visibility_range_end = (REACH[pool.piece] as float) * 0.7 if REACH.has(pool.piece) else LITE_REACH.get(pool.piece, 210.0)
			if pool.piece not in LITE_SHADOW:
				node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		if pool.piece in NO_SHADOW:
			node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(node)
	_pools.clear()
	for key: Array in _walls:
		var st: SurfaceTool = _walls[key]
		st.generate_tangents()
		var part := MeshInstance3D.new()
		part.mesh = st.commit()
		part.material_override = LookKit.material(key[1])
		add_child(part)
	_walls.clear()


## A flat four-sided face, corners counterclockwise seen from outside, UVs in metres.
func _quad(chunk: int, material: String, a: Vector3, b: Vector3, c: Vector3, d: Vector3) -> void:
	var key := [chunk, material]
	if not _walls.has(key):
		var made := SurfaceTool.new()
		made.begin(Mesh.PRIMITIVE_TRIANGLES)
		_walls[key] = made
	var st: SurfaceTool = _walls[key]
	var normal := (b - a).cross(d - a).normalized()
	var u := (b - a).normalized()
	var v := normal.cross(u)
	for p: Vector3 in [a, c, b, a, d, c]:
		st.set_normal(normal)
		st.set_uv(Vector2(u.dot(p), -v.dot(p)))
		st.add_vertex(p)


## A box from its eight corners: four below, four above, both counterclockwise from
## above. `skip` leaves faces out: 0-3 the sides, 4 the top, 5 the bottom.
func _hull(chunk: int, material: String, low: Array[Vector3], high: Array[Vector3], skip: Array = [5]) -> void:
	for i in 4:
		if i not in skip:
			_quad(chunk, material, low[i], low[(i + 1) % 4], high[(i + 1) % 4], high[i])
	if 4 not in skip:
		_quad(chunk, material, high[0], high[1], high[2], high[3])
	if 5 not in skip:
		_quad(chunk, material, low[3], low[2], low[1], low[0])


static func _chunk(d: float) -> int:
	return int(floorf((d - FIRST) / PITCH))


# --- Buildings ---------------------------------------------------------------

## One side of one block: the row facing the street, and what stands behind it.
func _dress_side(k: int, side: int) -> void:
	var from := Downtown.block_start(k)
	var kinds := {Vector2i(2, 1): "dock", Vector2i(3, -1): "cafe", Vector2i(4, 1): "blank", Vector2i(5, -1): "shop"}
	var kind: String = kinds.get(Vector2i(k, side), "shop")
	for lot: Dictionary in Downtown.lots(k, side):
		var alley: bool = k == 5 and side == -1
		if alley and lot.x < -20.0:
			kind = "alley"
		var split: Array = SPLITS[(k * 5 + (0 if side < 0 else 3) + (2 if kind == "alley" else 0)) % SPLITS.size()]
		var total := 0
		for n: int in split:
			total += n
		var wide := BLOCK / total
		var d := from
		var style := (k * 3 + (0 if side < 0 else 5)) % STYLES.size()
		if alley:
			style = 4
		for i in split.size():
			var long: float = split[i] * wide
			var deep: float = lot.deep if alley and kind == "shop" else DEEP
			_house(lot.x, side, d, d + long, deep, split[i], STYLES[style], kind, i == 0, i == split.size() - 1, alley and kind == "shop")
			d += long
			style = [4, 6, 1][(i + 1) % 3] if alley else (style + 3 + i % 2) % STYLES.size()
		# Behind, seen from the side streets.
		if not alley or kind == "alley":
			var x: float = lot.x + side * (DEEP + 1.0)
			for piece: Vector2 in [Vector2(from, from + 26.0), Vector2(from + 27.0, from + 51.0), Vector2(from + 52.0, from + BLOCK)]:
				_house(x, side, piece.x, piece.y, 17.0, 7, STYLES[_rng.randi() % STYLES.size()], "none", piece.x == from, piece.y == from + BLOCK, false)


## x is the front, `deep` how far back it goes. `ends`: whether the uphill and
## downhill walls face a side street.
func _house(x: float, side: int, d0: float, d1: float, deep: float, bays: int, style: Array, kind: String,
		up_end: bool, down_end: bool, back_too: bool) -> void:
	var chunk := _chunk((d0 + d1) * 0.5)
	var bay := (d1 - d0) / bays
	var out := x - side * 0.9
	# Where each ground floor bay stands, and the floor above them all.
	var bases: Array[float] = []
	var lowest := INF
	for i in bays:
		var a := d0 + bay * i
		bases.append(maxf(town.surface(out, a + 0.2), town.surface(out, a + bay - 0.2)))
		lowest = minf(lowest, minf(town.surface(out, a), town.surface(out, a + bay)))
	if kind == "none":
		bases.fill(Downtown.profile(d0))
		lowest = Downtown.profile(d1)
	var first: float = bases.max() + (3.95 if kind != "blank" else 0.9)
	var storeys := _rng.randi_range(style[5], style[6])
	if side > 0:
		storeys = mini(storeys, 3)          # lets the evening sun in
	if kind == "blank":
		storeys = 2
	var top := first + storeys * STOREY + 0.75
	var back := x + side * deep
	var floor_y := lowest - 3.0
	# Its four walls and roof.
	var x0 := minf(x, back)
	var x1 := maxf(x, back)
	var low: Array[Vector3] = [Vector3(x0, floor_y, -d0), Vector3(x1, floor_y, -d0), Vector3(x1, floor_y, -d1), Vector3(x0, floor_y, -d1)]
	var high: Array[Vector3] = [Vector3(x0, top, -d0), Vector3(x1, top, -d0), Vector3(x1, top, -d1), Vector3(x0, top, -d1)]
	_hull(chunk, style[0], low, high, [4, 5])
	for i in 4:
		high[i].y = top - 0.35
	_quad(chunk, "snow", high[0], high[1], high[2], high[3])
	if kind != "none":
		_face(Vector3(x, 0.0, -d0), Vector3(-side, 0, 0), bays, bay, bases, first, storeys, top, style, kind)
	if back_too:
		var there: Array[float] = []
		for i in bays:
			there.append(maxf(town.surface(back - 0.6, d0 + bay * i + 0.2), town.surface(back - 0.6, d0 + bay * (i + 1) - 0.2)))
		_face(Vector3(back, 0.0, -d0), Vector3(side, 0, 0), bays, bay, there, first, storeys, top, style, "alley")
	var across := maxi(1, int(roundf(deep / BAY)))
	for end: int in ([1] if up_end else []) + ([-1] if down_end else []):
		var z := -d0 if end > 0 else -d1
		var y: float = town.surface(x + side * 2.0, (d0 - 0.5) if end > 0 else (d1 + 0.5))
		var level: Array[float] = []
		level.resize(across)
		level.fill(y)
		var from := Vector3(x0, 0.0, z)
		_face(from, Vector3(0, 0, end), across, deep / across, level, maxf(first, y + 3.95) if end > 0 else first, storeys, top, style,
				"shop" if kind not in ["blank", "none"] and _rng.randf() < 0.75 else "bare")
	_roof(x, side, d0, d1, deep, top - 0.35, kind)


## Puts windows, shops and trim on one wall. `from` is its corner at the uphill
## (or left-hand x) end and `out` the way it faces.
func _face(from: Vector3, out: Vector3, bays: int, bay: float, bases: Array[float], first: float, storeys: int, top: float,
		style: Array, kind: String) -> void:
	var along := Vector3(0, 0, -1) if absf(out.x) > 0.5 else Vector3(1, 0, 0)
	var turn := Basis(Vector3.UP.cross(out), Vector3.UP, out)
	var fit := turn * Basis.from_scale(Vector3(bay / BAY, 1.0, 1.0))
	var at := func(i: float, y: float) -> Vector3:
		return Vector3(from.x, y, from.z) + along * bay * (i + 0.5)
	var trim: Color = style[2]
	var skip := _rng.randi_range(0, bays - 1) if kind == "shop" and bays > 3 and _rng.randf() < 0.6 else -1
	var escape := _rng.randi_range(0, bays - 1) if (style[1] in ["win_loft", "win_sash"] and _rng.randf() < 0.55) or kind == "alley" else -1
	for i in bays:
		_put(style[4], Transform3D(fit, at.call(i, top)), trim)
		if kind in ["shop", "cafe", "dock"]:
			_put("band", Transform3D(fit, at.call(i, first - 0.05)), trim)
		if kind != "none":
			_ground_bay(kind, i == skip, Transform3D(turn, at.call(i, bases[i])), first - bases[i], style)
		for s in storeys:
			var spot: Vector3 = at.call(i, first + s * STOREY)
			if style[1] == "win_bay" and i % 2 == 0 and kind != "bare":
				_put("win_bay", Transform3D(turn, spot), trim)
				if s == storeys - 1:
					_put("bay_cap", Transform3D(turn, spot + Vector3.UP * STOREY * 0.97), trim)
				continue
			if kind == "bare" and _rng.randf() < 0.45:
				continue
			_put("win_sash" if style[1] == "win_bay" else style[1], Transform3D(turn, spot))
			if i == escape:
				_put("fire_escape", Transform3D(turn, spot))
			elif style[1] != "win_arch" and _rng.randf() < 0.10:
				_put("air_con", Transform3D(turn, spot))
	if kind == "alley":
		for i in range(0, bays + 1, 2):
			for y in range(int(bases.min()), int(top)):
				_put("pipe", Transform3D(turn, at.call(i - 0.45, y)))
	if kind == "shop" and _rng.randf() < 0.30 and storeys > 2:
		_put("sign_tall", Transform3D(turn, at.call(bays * 0.5 - 0.5 if bays % 2 == 0 else 0.5, first + 0.6)), CLOTHS[_rng.randi() % CLOTHS.size()].darkened(0.4), _rng.randi() % 4)


func _ground_bay(kind: String, door: bool, at: Transform3D, room: float, style: Array) -> void:
	var up := Vector3.UP
	match kind:
		"dock":
			_put("shutter", at, PAINTS[_rng.randi() % PAINTS.size()].darkened(0.25))
			_put("wall_lamp", at.translated(up * 3.35))
		"alley":
			var r := _rng.randf()
			if r < 0.30:
				_put("shutter", at, Color(0.24, 0.25, 0.27))
			elif r < 0.5:
				_put("doorway", at, Color(0.20, 0.10, 0.08))
			if _rng.randf() < 0.45:
				_put("wall_lamp", at.translated(up * 3.45))
		"shop", "cafe":
			if door:
				_put("doorway", at, (style[3] as Color).lightened(0.05))
			else:
				var sign := _next_sign()
				_put("shop_middle" if _rng.randf() < 0.5 else "shop_side", at, style[3], sign)
				if _rng.randf() < (0.32 if kind == "shop" else 0.8):
					_put("awning", at, CLOTHS[_rng.randi() % CLOTHS.size()])
				if _rng.randf() < 0.38 and room < 5.6:
					_put("sign_blade", at.translated_local(Vector3(1.75, 3.85, 0.0)), Color.WHITE, _rng.randi() % 8)
				if _rng.randf() < 0.55:
					_light(at * Vector3(0.0, 1.7, 1.7), Color(1.0, 0.60, 0.30), 3.0, 7.0, 60.0)
	# On a hill the lower bays leave a lot of wall above the shop.
	if room > 6.4:
		_put("win_sash", at.translated(up * (room - STOREY)))


func _next_sign() -> int:
	_sign = (_sign + 7) % 24
	return _sign


func _roof(x: float, side: int, d0: float, d1: float, deep: float, y: float, kind: String) -> void:
	var middle := (d0 + d1) * 0.5
	var spot := func(back: float, d: float) -> Transform3D:
		return Transform3D(Basis(Vector3.UP, -PI * 0.5 * side), Vector3(x + side * back, y, -d))
	var r := _rng.randf()
	if r < 0.26:
		_put("water_tower", spot.call(deep * 0.55, middle + _rng.randf_range(-2.0, 2.0)))
	elif r < 0.40 and kind == "shop" and d1 - d0 > 10.0:
		_put("billboard", spot.call(1.6, middle), Color.WHITE, _rng.randi() % 2)
	elif r < 0.75:
		_put("roof_door", spot.call(deep * 0.5, middle), Color(0.25, 0.12, 0.09))
	for i in _rng.randi_range(1, 3):
		_put("roof_vent", spot.call(_rng.randf_range(2.0, deep - 2.0), _rng.randf_range(d0 + 1.0, d1 - 1.0)))
	if _rng.randf() < 0.6:
		_put("chimney", spot.call(deep - 1.2, d0 + 1.4))
	if _rng.randf() < 0.45:
		_put("roof_unit", spot.call(deep * 0.35, d1 - 2.4))


## The squares at the top and the bottom.
func _dress_ends() -> void:
	var edge := Downtown.SQUARE
	for end: Vector2 in [Vector2(Downtown.TOP, FIRST), Vector2(Downtown.block_start(9) - Downtown.CROSSING, Downtown.BOTTOM)]:
		var parts := 3 if end.x < 0.0 else 5
		for side: int in [-1, 1]:
			for i in parts:
				var a := lerpf(end.x, end.y, float(i) / parts)
				var b := lerpf(end.x, end.y, float(i + 1) / parts)
				_house(side * edge, side, a, b, DEEP, int(roundf((b - a) / BAY)), STYLES[(i * 3 + side + 4) % STYLES.size()], "shop", false, false, false)
	# Closing the view behind you at the top, and the station at the bottom.
	for i in 5:
		var x := -edge + i * edge * 0.4
		_across(x, x + edge * 0.4, Downtown.TOP, 1, STYLES[(i * 3 + 1) % STYLES.size()], 2 + i % 3)
	for i in 5:
		var x := -edge + i * edge * 0.4
		_across(x, x + edge * 0.4, Downtown.BOTTOM, -1, STYLES[2] if i % 2 == 0 else STYLES[7], 2 if i != 2 else 3)
	_clock_tower()


## A house facing up or down the hill rather than across it.
func _across(x0: float, x1: float, d: float, way: int, style: Array, storeys: int) -> void:
	# `way` 1 stands behind the top and faces downhill, -1 the other way about.
	var y := town.surface((x0 + x1) * 0.5, d + way * 0.6)
	var back := d - way * DEEP
	var near := maxf(d, back)
	var far := minf(d, back)
	var first := y + 3.95
	var top := first + storeys * STOREY + 0.75
	var low: Array[Vector3] = [Vector3(x0, y - 4.0, -far), Vector3(x1, y - 4.0, -far), Vector3(x1, y - 4.0, -near), Vector3(x0, y - 4.0, -near)]
	var high: Array[Vector3] = [Vector3(x0, top, -far), Vector3(x1, top, -far), Vector3(x1, top, -near), Vector3(x0, top, -near)]
	_hull(_chunk(d), style[0], low, high, [4, 5])
	for i in 4:
		high[i].y = top - 0.35
	_quad(_chunk(d), "snow", high[0], high[1], high[2], high[3])
	var bays := int(roundf((x1 - x0) / BAY))
	var bases: Array[float] = []
	bases.resize(bays)
	bases.fill(y)
	_face(Vector3(x0, 0.0, -d), Vector3(0, 0, -way), bays, (x1 - x0) / bays, bases, first, storeys, top, style, "cafe")


func _clock_tower() -> void:
	var d := Downtown.BOTTOM + 6.0
	var y := Downtown.profile(Downtown.BOTTOM)
	var chunk := _chunk(d)
	var box := func(half: float, from: float, to: float, material: String) -> void:
		var low: Array[Vector3] = [Vector3(-half, y + from, -d + half), Vector3(half, y + from, -d + half), Vector3(half, y + from, -d - half), Vector3(-half, y + from, -d - half)]
		var high: Array[Vector3] = []
		for p in low:
			high.append(p + Vector3.UP * (to - from))
		# Seen from outside the corners run the other way round.
		low.reverse()
		high.reverse()
		_hull(chunk, material, [low[3], low[2], low[1], low[0]], [high[3], high[2], high[1], high[0]], [])
	box.call(3.4, 8.0, 30.0, "brick_pale")
	box.call(3.8, 30.0, 31.0, "stone")
	box.call(3.2, 31.0, 36.0, "brick_pale")
	box.call(3.7, 36.0, 36.7, "stone")
	var roof := CylinderMesh.new()
	roof.top_radius = 0.05
	roof.bottom_radius = 5.0
	roof.height = 8.0
	roof.radial_segments = 4
	_mesh(roof, "snow", Transform3D(Basis(Vector3.UP, PI * 0.25), Vector3(0.0, y + 40.7, -d)))
	for side: Vector3 in [Vector3(0, 0, 1), Vector3(1, 0, 0), Vector3(-1, 0, 0)]:
		var turn := Basis(Vector3.UP.cross(side), Vector3.UP, side)
		for k in 5:
			for x: float in [-1.6, 1.6]:
				_put("win_arch", Transform3D(turn, Vector3(0.0, y + 11.0 + k * STOREY, -d) + side * 3.4 + turn.x * x))
		var dial := CylinderMesh.new()
		dial.top_radius = 1.9
		dial.bottom_radius = 1.9
		dial.height = 0.12
		_mesh(dial, "lamp", Transform3D(turn * Basis(Vector3.RIGHT, PI * 0.5), Vector3(0.0, y + 33.5, -d) + side * 3.24))
		for hand: Vector2 in [Vector2(1.5, -0.6), Vector2(1.05, 2.2)]:
			var bar := BoxMesh.new()
			bar.size = Vector3(0.16, hand.x, 0.05)
			_mesh(bar, "frame", Transform3D(turn * Basis(Vector3.BACK, hand.y), Vector3(0.0, y + 33.5, -d) + side * 3.34 + turn * Basis(Vector3.BACK, hand.y) * Vector3(0, hand.x * 0.42, 0)))


func _mesh(mesh: Mesh, material: String, at: Transform3D) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	node.mesh = mesh
	node.material_override = LookKit.material(material)
	node.transform = at
	add_child(node)
	return node


# --- What you ride on --------------------------------------------------------

func _dress_decks() -> void:
	for title: String in town.decks:
		var deck: Dictionary = town.decks[title]
		var brick: bool = deck.of == "roof"
		var wall := "brick_brown" if brick else "concrete_wall"
		var a: float = deck.x.x
		var b: float = deck.x.y
		# Edges against a building need no kerb.
		var open_left := a > -11.4 and a != -34.0
		var open_right := b < 11.4 and b < 12.5
		for p: Dictionary in deck.pieces:
			var chunk := _chunk(p.d0)
			var under := minf(Downtown.profile(p.d1), p.y1) - 1.2
			var low: Array[Vector3] = [Vector3(a, under, -p.d0), Vector3(b, under, -p.d0), Vector3(b, under, -p.d1), Vector3(a, under, -p.d1)]
			if p.kind == "stairs":
				_stairs(chunk, a, b, p)
				var high: Array[Vector3] = [Vector3(a, p.y0, -p.d0), Vector3(b, p.y0, -p.d0), Vector3(b, p.y1, -p.d1), Vector3(a, p.y1, -p.d1)]
				# Low walls the steps run between.
				for x: Vector2 in [Vector2(a - 0.02, a + 0.24), Vector2(b - 0.24, b + 0.02)]:
					var l: Array[Vector3] = []
					var h: Array[Vector3] = []
					for i in 4:
						l.append(Vector3(x.x if i in [0, 3] else x.y, low[i].y, low[i].z))
						h.append(Vector3(x.x if i in [0, 3] else x.y, high[i].y + 0.015, high[i].z))
					_hull(chunk, "concrete", l, h)
				continue
			var top: Array[Vector3] = [Vector3(a, p.y0, -p.d0), Vector3(b, p.y0, -p.d0), Vector3(b, p.y1, -p.d1), Vector3(a, p.y1, -p.d1)]
			_hull(chunk, wall, low, top, [4, 5])
			var rim := 0.30
			var x0 := a + (rim if open_left else 0.0)
			var x1 := b - (rim if open_right else 0.0)
			var last := lerpf(p.y0, p.y1, 1.0 - rim / (p.d1 - p.d0))
			var up := Vector3.UP * 0.012
			_quad(chunk, "street_snow", Vector3(x0, p.y0, -p.d0) + up, Vector3(x1, p.y0, -p.d0) + up, Vector3(x1, last, -(p.d1 - rim)) + up, Vector3(x0, last, -(p.d1 - rim)) + up)
			_quad(chunk, "steel" if deck.of == "dock" else "concrete", Vector3(a, last, -(p.d1 - rim)) + up, Vector3(b, last, -(p.d1 - rim)) + up, Vector3(b, p.y1, -p.d1) + up, Vector3(a, p.y1, -p.d1) + up)
			if open_left:
				_quad(chunk, "concrete", Vector3(a, p.y0, -p.d0) + up, Vector3(x0, p.y0, -p.d0) + up, Vector3(x0, last, -(p.d1 - rim)) + up, Vector3(a, last, -(p.d1 - rim)) + up)
			if open_right:
				_quad(chunk, "concrete", Vector3(x1, p.y0, -p.d0) + up, Vector3(b, p.y0, -p.d0) + up, Vector3(b, last, -(p.d1 - rim)) + up, Vector3(x1, last, -(p.d1 - rim)) + up)


## Real steps, their noses just touching the slope that is ridden.
func _stairs(chunk: int, a: float, b: float, p: Dictionary) -> void:
	var count := maxi(1, int(roundf((p.y0 - p.y1) / 0.17)))
	for i in count:
		var d0 := lerpf(p.d0, p.d1, float(i) / count)
		var d1 := lerpf(p.d0, p.d1, float(i + 1) / count)
		var y := lerpf(p.y0, p.y1, float(i + 1) / count) - 0.02
		var before := lerpf(p.y0, p.y1, float(i) / count) - 0.02
		_quad(chunk, "concrete", Vector3(a, y, -d0), Vector3(b, y, -d0), Vector3(b, y, -d1), Vector3(a, y, -d1))
		_quad(chunk, "concrete", Vector3(a, before, -d0), Vector3(b, before, -d0), Vector3(b, y, -d0), Vector3(a, y, -d0))
		# Snow that has gathered at the back of each step.
		_quad(chunk, "snow", Vector3(a, y + 0.10, -d0 + 0.01), Vector3(b, y + 0.10, -d0 + 0.01), Vector3(b, y + 0.012, -lerpf(d0, d1, 0.82)), Vector3(a, y + 0.012, -lerpf(d0, d1, 0.82)))


func _dress_rails() -> void:
	for plan: Dictionary in Downtown.RAILS:
		var rail: Rail = town.rails[plan.name]
		if plan.kind == "ledge":
			var half: float = (plan.wide as float) * 0.5
			for i in rail.points.size() - 1:
				var a := rail.points[i]
				var b := rail.points[i + 1]
				var chunk := _chunk(-a.z)
				var x := Vector3(half, 0, 0)
				var foot := func(p: Vector3) -> Vector3: return Vector3(p.x, town.surface(p.x, -p.z) - 0.8, p.z)
				var low: Array[Vector3] = [foot.call(a) - x, foot.call(a) + x, foot.call(b) + x, foot.call(b) - x]
				var drop := Vector3.DOWN * 0.035
				var high: Array[Vector3] = [a - x + drop, a + x + drop, b + x + drop, b - x + drop]
				_hull(chunk, "concrete", low, high)
				# Steel along both edges, polished by boards.
				for s: float in [-1.0, 1.0]:
					var o := Vector3(s * (half - 0.025), -0.03, 0)
					var w := Vector3(0.035, 0, 0)
					var t := Vector3.UP * 0.035
					_hull(chunk, "steel_plain", [a + o - w, a + o + w, b + o + w, b + o - w], [a + o - w + t, a + o + w + t, b + o + w + t, b + o - w + t])
				if half > 0.3:
					var u := Vector3.UP * 0.02
					var s := Vector3(half - 0.12, 0, 0)
					_quad(chunk, "snow", a - s + drop + u, a + s + drop + u, b + s + drop + u, b - s + drop + u)
		elif plan.kind == "barrier":
			var a := rail.points[0]
			var b := rail.points[-1]
			var count := int(roundf(a.distance_to(b) / 3.0))
			for i in count:
				var t := (i + 0.5) / count
				_put("barrier", Transform3D(Basis.looking_at(b - a), a.lerp(b, t)))
	for x: float in [-13.5, -28.5]:
		for d: float in [345.2, 349.8]:
			_put("bench_seat", Transform3D(Basis.IDENTITY, Vector3(x, Downtown.height(x, d) + 0.02, -d)))
	# Sprayed edges and wands, so ramps can be read at speed.
	for k: Array in Downtown.KICKERS:
		var half: float = k[4]
		var lip: float = k[1] - 0.05
		_spray(Vector2(k[0] - half, lip), Vector2(k[0] + half, lip), 8, Vector2(0.0, 0.16))
		for s: float in [-1.0, 1.0]:
			_spray(Vector2(k[0] + s * half, k[1] - k[2]), Vector2(k[0] + s * half, lip), 16, Vector2(0.10, 0.0))
			for d: float in [k[1] - k[2], lip - 0.1]:
				var x: float = k[0] + s * (half + 0.55)
				var stick := CylinderMesh.new()
				stick.top_radius = 0.016
				stick.bottom_radius = 0.016
				stick.height = 1.1
				_mesh(stick, "dye", Transform3D(Basis.IDENTITY, Vector3(x, Downtown.height(x, d) + 0.45, -d))).visibility_range_end = 120.0


func _spray(from: Vector2, to: Vector2, steps: int, wide: Vector2) -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLE_STRIP)
	for i in steps + 1:
		var p := from.lerp(to, float(i) / steps)
		for side: float in [-0.5, 0.5]:
			var at := p + wide * side
			st.set_normal(Vector3.UP)
			st.add_vertex(Vector3(at.x, Downtown.height(at.x, minf(at.y, to.y)) + 0.014, -at.y))
	var line := _mesh(st.commit(), "dye", Transform3D.IDENTITY)
	line.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	line.visibility_range_end = 160.0


# --- In the street -----------------------------------------------------------

## Whether nothing that is ridden is within r metres of x, d. Whoever comes off
## stairs or a landing also needs `after` metres to steer.
func _clear(x: float, d: float, r: float, after := 8.0) -> bool:
	for deck: Dictionary in town.decks.values():
		if x > deck.x.x - r and x < deck.x.y + r and d > deck.pieces[0].d0 - r and d < deck.pieces[-1].d1 + r + after:
			return false
	for rail: Rail in town.rails.values():
		if absf(x - rail.points[0].x) < r + 0.4 and d > -rail.points[0].z - 9.0 and d < -rail.points[-1].z + 7.0:
			return false
	for k: Array in Downtown.KICKERS:
		if absf(x - k[0]) < (k[4] as float) + r and d > (k[1] as float) - 14.0 and d < (k[1] as float) + 8.0:
			return false
	for l: Array in Downtown.LANDINGS:
		if absf(x - l[0]) < (l[4] as float) + (l[5] as float) + r and d > (l[1] as float) - (l[6] as float) - r and d < (l[3] as float) + after:
			return false
	return true


func _stand(x: float, d: float, turn := 0.0) -> Transform3D:
	return Transform3D(Basis(Vector3.UP, turn), Vector3(x, town.surface(x, d), -d))


func _post(at: Vector3, radius: float) -> void:
	var tube := CylinderShape3D.new()
	tube.radius = radius
	tube.height = 2.6
	var shape := CollisionShape3D.new()
	shape.shape = tube
	shape.position = at + Vector3.UP * 0.9
	_solid.add_child(shape)


func _crate(at: Transform3D, size: Vector3) -> void:
	var box := BoxShape3D.new()
	box.size = size
	var shape := CollisionShape3D.new()
	shape.shape = box
	shape.transform = at.translated_local(Vector3.UP * size.y * 0.5)
	_solid.add_child(shape)


func _light(at: Vector3, colour: Color, energy: float, reach: float, seen: float) -> void:
	var lamp := OmniLight3D.new()
	lamp.light_color = colour
	lamp.light_energy = energy
	lamp.omni_range = reach
	lamp.omni_attenuation = 1.3
	lamp.light_specular = 0.4
	lamp.distance_fade_enabled = true
	lamp.distance_fade_begin = seen
	lamp.distance_fade_length = seen * 0.35
	if Lite.on():
		lamp.distance_fade_begin = seen * 0.6
	lamp.position = at
	add_child(lamp)


func _dress_street() -> void:
	for car: Array in Downtown.CARS:
		_put(car[2], Downtown.on_street(car[0], car[1]), PAINTS[car[3]])
	_put("snowplough", Downtown.on_street(0.0, Downtown.PLOUGH_AT))
	for k in Downtown.STEEP.size():
		var from := Downtown.block_start(k)
		for i in 6:
			var side := -1 if i % 2 == 0 else 1
			var d := from + 3.0 + i * 14.4
			var x := side * 7.55
			if not _clear(x, d, 0.5, 28.0):
				continue
			var at := _stand(x, d, 0.0 if side < 0 else PI)
			_put("street_lamp", at)
			_post(at.origin, 0.11)
			_light(at * Vector3(2.05, 6.9, 0.0), Color(1.0, 0.68, 0.38), 9.0, 14.0, 130.0)
			if i % 3 != 1:
				_put("lamp_banner", at)
		if k < 8:
			var d := from + BLOCK - 0.6
			var at := _stand(-7.7, d)
			_put("traffic_light", at)
			_post(at.origin, 0.10)
		# Bits and pieces against the buildings, out of the way.
		for i in 9:
			var side := -1 if _rng.randf() < 0.5 else 1
			var d := from + _rng.randf_range(3.0, BLOCK - 3.0)
			var x := side * 10.75
			if not _clear(x, d, 0.4) or absf(Downtown.lots(k, side)[0].x) > 12.0:
				continue
			var piece: String = ["bin", "news_box", "bin", "hydrant", "crates"][_rng.randi() % 5]
			_put(piece, _stand(x, d, -side * PI * 0.5))
			_post(_stand(x, d).origin, 0.4)
		if k in [0, 1, 2, 5, 6, 7, 8]:
			for into: float in [22.0, 58.0]:
				var y := Downtown.profile(from + into) + 7.4
				_put("festoon", Transform3D(Basis.IDENTITY, Vector3(0.0, y, -(from + into))))
		for i in 3:
			var side := 1 if (i + k) % 2 == 0 else -1
			var d := from + 9.5 + i * 26.0
			var x := side * 8.1
			if _clear(x, d, 1.2, 36.0) and k != 8:
				_put("tree_a" if i % 2 == 0 else "tree_b", _stand(x, d, _rng.randf() * TAU))
				_post(_stand(x, d).origin, 0.14)
	for spot: Vector2 in [Vector2(1.8, 97.0), Vector2(-3.2, 195.0), Vector2(3.0, 292.0), Vector2(-1.6, 388.0), Vector2(2.4, 484.0), Vector2(-2.8, 577.0),
			Vector2(-20.7, 499.0), Vector2(-25.3, 551.0), Vector2(1.5, 676.0), Vector2(-2.0, 771.0)]:
		_steam(Vector3(spot.x, Downtown.height(spot.x, spot.y) + 0.05, -spot.y), 1.0)


func _steam(at: Vector3, size: float) -> void:
	var puff := QuadMesh.new()
	puff.size = Vector2.ONE * 1.7 * size
	puff.material = LookKit.material("steam")
	var how := ParticleProcessMaterial.new()
	how.direction = Vector3(0.25, 1.0, 0.1)
	how.spread = 9.0
	how.initial_velocity_min = 0.9
	how.initial_velocity_max = 1.6
	how.gravity = Vector3(0.22, 0.10, 0.05)
	how.damping_min = 0.15
	how.damping_max = 0.3
	var grow := Curve.new()
	grow.max_value = 3.0
	grow.add_point(Vector2(0, 0.35))
	grow.add_point(Vector2(1, 2.4))
	how.scale_curve = CurveTexture.new()
	how.scale_curve.curve = grow
	var fade := Gradient.new()
	fade.offsets = PackedFloat32Array([0.0, 0.12, 0.5, 1.0])
	fade.colors = PackedColorArray([Color(1, 1, 1, 0), Color(1, 1, 1, 0.34), Color(1, 1, 1, 0.16), Color(1, 1, 1, 0)])
	how.color_ramp = GradientTexture1D.new()
	how.color_ramp.gradient = fade
	var steam := GPUParticles3D.new()
	steam.amount = 14
	steam.lifetime = 4.2
	steam.preprocess = 4.2
	steam.process_material = how
	steam.draw_pass_1 = puff
	steam.position = at
	steam.visibility_aabb = AABB(Vector3(-3, -1, -3), Vector3(7, 10, 7))
	steam.visibility_range_end = 150.0
	add_child(steam)


## Things that belong to one place.
func _dress_special() -> void:
	# The plaza.
	_put("fountain", _stand(-27.0, 364.0))
	_post(_stand(-27.0, 364.0).origin, 2.5)
	for spot: Vector2 in [Vector2(-32.2, 306.0), Vector2(-32.2, 318.0), Vector2(-32.0, 340.0), Vector2(-32.0, 356.0), Vector2(-10.2, 306.0), Vector2(-10.2, 319.0)]:
		var at := _stand(spot.x, spot.y)
		_put("planter_box", at)
		_put("tree_b" if spot.y > 310.0 else "tree_a", at.translated(Vector3.UP * 0.5).rotated_local(Vector3.UP, spot.y))
		_crate(at, Vector3(1.5, 1.4, 1.5))
	# Docks, roofs and the empty lot.
	for spot: Vector3 in [Vector3(18.4, 402.5, 0), Vector3(18.2, 413.0, 1), Vector3(18.6, 428.0, 0), Vector3(18.3, 438.0, 2)]:
		var at := _stand(spot.x, spot.y, PI * 0.5)
		_put(["roof_unit", "roof_door", "roof_vent"][int(spot.z)], at, Color(0.25, 0.12, 0.09))
		_crate(at, Vector3(2.2, 2.0, 2.0))
	for d: float in [448.5, 453.5]:
		_put("dumpster", _stand(18.9, d + 16.0, PI * 0.5))
		_crate(_stand(18.9, d + 16.0, PI * 0.5), Vector3(2.2, 1.3, 1.5))
	for d: float in [402.0, 408.5, 415.0, 428.0, 434.5, 441.0]:
		var y := Downtown.profile(d)
		var front := Basis(Vector3.UP, -PI * 0.5)
		var room: float = town.surface(9.0, d) - y
		if room > 3.3:
			_put("shutter", Transform3D(front, Vector3(8.0, y + 0.1, -d)), Color(0.42, 0.13, 0.08))
			_put("wall_lamp", Transform3D(front, Vector3(8.0, y + 3.3, -d)))
	# The alley.
	var bin_at := Downtown.on_street(-21.7, 539.6)
	bin_at.origin.y = Downtown.height(-21.7, 539.6)
	_put("dumpster", bin_at.rotated_local(Vector3.UP, PI * 0.5))
	_crate(bin_at.rotated_local(Vector3.UP, PI * 0.5), Vector3(2.2, 1.2, 1.5))
	for spot: Vector2 in [Vector2(-20.6, 497.5), Vector2(-20.7, 505.0), Vector2(-25.3, 547.0), Vector2(-20.7, 560.0)]:
		_put("crates", _stand(spot.x, spot.y, spot.y))
		_post(_stand(spot.x, spot.y).origin, 0.55)
	for d: float in [500.0, 524.0, 548.0]:
		_light(Vector3(-23.0, Downtown.profile(d) + 4.2, -d), Color(1.0, 0.62, 0.32), 2.6, 11.0, 90.0)
	for d: float in [495.0, 512.0, 529.0, 546.0, 563.0]:
		var wire := Transform3D(Basis.from_scale(Vector3(6.0 / 22.9, 0.5, 1.0)), Vector3(-23.0, Downtown.profile(d) + 5.6, -d))
		_put("festoon", wire)
	# Roadworks: cones to lead you round, and an arrow for those who look.
	for s: float in [-1.0, 1.0]:
		for i in 7:
			var d := 585.0 + i * 3.0
			var x := s * lerpf(2.2, 4.4, i / 6.0)
			_put("cone", Transform3D(Downtown.on_street(x, d).basis, Vector3(x, Downtown.height(x, d) + 0.02, -d)))
		_put("road_sign", _stand(s * 10.5, 601.0))
		_post(_stand(s * 10.5, 601.0).origin, 0.5)
	# The bus stop.
	var stop := _stand(10.4, 719.0)
	_put("bus_stop", stop, Color.WHITE, 2)
	_crate(stop.translated(Vector3(0.66, 0.0, 0.0)), Vector3(0.2, 2.4, 4.3))
	_light(stop.origin + Vector3(-0.2, 2.1, 0.0), Color(1.0, 0.86, 0.70), 1.6, 5.0, 60.0)
	# The last jump and the finish.
	for s: float in [-1.0, 1.0]:
		var d := 795.0
		while d < 912.0:
			if d < 854.0 or d > 860.0:
				var x := s * (7.5 if d < 876.0 else 7.5 + (d - 876.0) * 0.18)
				var at := Transform3D(Downtown.on_street(x, d).basis, Vector3(x, Downtown.height(x, d) + 0.02, -d))
				_put("fence", at)
				if int(d) % 3 != 0:
					_put("fence_banner", at)
			d += 2.42
		_wall(Vector2(s * 7.5, 794.0), Vector2(s * 7.5, 876.0))
		_wall(Vector2(s * 7.5, 876.0), Vector2(s * 14.0, 912.0))
		_wall(Vector2(s * 11.5, 783.0), Vector2(s * 7.5, 794.0))
		for i in 5:
			var a := Vector2(s * 11.2, 784.0).lerp(Vector2(s * 7.6, 794.0), i / 4.0)
			_put("fence", Transform3D(Basis(Vector3.UP, s * 0.35), _stand(a.x, a.y).origin))
	_put("finish_arch", _stand(0.0, Downtown.FINISH))
	for s: float in [-1.0, 1.0]:
		_crate(_stand(s * 7.6, Downtown.FINISH), Vector3(0.9, 5.0, 0.9))
		_light(_stand(s * 4.0, Downtown.FINISH - 1.5).origin + Vector3.UP * 5.0, Color(1.0, 0.78, 0.55), 3.0, 12.0, 160.0)
	for x: float in [-22.0, -11.0, 11.0, 22.0]:
		for d: float in [890.0, 918.0]:
			if absf(x) > 15.0 or d > 915.0:
				_put("planter_box", _stand(x, d))
				_put("tree_a", _stand(x, d).translated(Vector3.UP * 0.5))
				_crate(_stand(x, d), Vector3(1.5, 1.4, 1.5))
	# The top: a gate to drop in through.
	for s: float in [-1.0, 1.0]:
		for d: float in [-30.0, -27.5, -25.0, -22.5, -20.0]:
			_put("fence", _stand(s * 4.6, d))
			_put("fence_banner", _stand(s * 4.6, d))
		_crate(_stand(s * 4.6, -25.0), Vector3(0.15, 1.6, 12.4))
	for d: float in [-34.0, -14.0, 4.0]:
		_put("festoon", Transform3D(Basis.from_scale(Vector3(2.9, 1.6, 1.0)), Vector3(0.0, Downtown.profile(-20.0) + 8.4, -d)))
	for x: float in [-16.0, 16.0, -26.0, 26.0]:
		_put("planter_box", _stand(x, -18.0))
		_put("tree_a" if x > 0 else "tree_b", _stand(x, -18.0).translated(Vector3.UP * 0.5))
		_crate(_stand(x, -18.0), Vector3(1.5, 1.4, 1.5))
	# Paint.
	_mural("mural", Vector3(-11.45, Downtown.profile(184.0) + 6.0, -186.0), 0.0, 7.0)
	_mural("mural", Vector3(-19.95, Downtown.profile(540.0) + 3.6, -546.0), -PI * 0.5, 5.6)
	_mural("tag", Vector3(-25.95, Downtown.profile(520.0) + 1.7, -520.0), PI * 0.5, 2.8)
	_mural("tag", Vector3(-7.05, Downtown.profile(126.0) + 1.3, -124.5), PI * 0.5, 2.6)
	_mural("tag", Vector3(7.55, Downtown.profile(232.0) + 1.5, -232.0), -PI * 0.5, 2.6)


## A long low wall, for fences.
func _wall(from: Vector2, to: Vector2) -> void:
	var a := Vector3(from.x, Downtown.profile(from.y), -from.y)
	var b := Vector3(to.x, Downtown.profile(to.y), -to.y)
	var pieces := maxi(1, int(a.distance_to(b) / 8.0))
	for i in pieces:
		var p := a.lerp(b, float(i) / pieces)
		var q := a.lerp(b, float(i + 1) / pieces)
		p.y = Downtown.profile(-p.z)
		q.y = Downtown.profile(-q.z)
		_crate(Transform3D(Basis.looking_at(q - p), (p + q) * 0.5), Vector3(0.12, 1.5, p.distance_to(q) + 0.1))


## Paint on a wall. `turn` faces it out: 0 looks uphill, half pi to the right.
func _mural(art: String, at: Vector3, turn: float, size: float) -> void:
	var paint := Decal.new()
	paint.texture_albedo = load("res://art/textures/%s.png" % art)
	var shape := paint.texture_albedo.get_size()
	paint.size = Vector3(size, 0.6, size * shape.y / shape.x)
	paint.albedo_mix = 0.92
	paint.upper_fade = 0.0001
	paint.lower_fade = 0.0001
	paint.transform = Transform3D(Basis(Vector3.UP, turn) * Basis(Vector3.RIGHT, PI * 0.5), at)
	paint.distance_fade_enabled = true
	paint.distance_fade_begin = 160.0
	add_child(paint)


# --- People ------------------------------------------------------------------

func _place_people() -> void:
	# Along the pavements, backs to the shops, watching the hill.
	for k in Downtown.STEEP.size() - 1:
		for i in 11:
			var side := -1 if _rng.randf() < 0.5 else 1
			var d := Downtown.block_start(k) + _rng.randf_range(4.0, BLOCK - 2.0)
			var lot: Dictionary = Downtown.lots(k, side)[0]
			if absf(lot.x) > 12.0:
				continue
			for j in _rng.randi_range(1, 3):
				var x := side * _rng.randf_range(10.6, 11.0)
				if _clear(x, d + j * 0.85, 0.1, 14.0):
					_person(x, d + j * 0.85, -side, _rng.randi() % 9)
	# Knots of friends where something is likely to happen.
	for spot: Array in [[-11.1, 149.0, 1], [-11.0, 151.0, 1], [10.6, 156.0, -1], [10.7, 158.0, -1], [-31.0, 344.0, 1], [-31.2, 347.0, 1], [-10.6, 354.0, -1],
			[18.8, 455.0, -1], [18.9, 457.0, -1], [-10.9, 447.0, 1], [10.8, 534.0, -1], [10.7, 536.0, -1], [-25.4, 541.0, 1], [-25.3, 543.0, 1],
			[10.7, 617.0, -1], [10.8, 620.0, -1], [-10.7, 619.0, 1], [-10.8, 623.0, 1], [-10.9, 738.0, 1], [10.2, 718.0, -1], [10.3, 720.5, -1]]:
		for j in 2:
			_person(spot[0], spot[1] + j * 0.9, spot[2], _rng.randi() % 9)
	# The crowd at the bottom, two and three deep behind the fences.
	for s: int in [-1, 1]:
		var d := 797.0
		while d < 908.0:
			if d < 853.0 or d > 862.0:
				for row in 3:
					if _rng.randf() < (0.9 if row == 0 else 0.6):
						var at_x := 8.35 + row * 0.85 + maxf(d - 876.0, 0.0) * 0.18
						_person(s * at_x, d + _rng.randf_range(-0.25, 0.25), -s, [1, 2, 4, 8, 1, 4, 3, 0, 2][_rng.randi() % 9], false)
			d += 0.95
	for x: float in [-6.4, -7.2, -5.6, 5.8, 6.7, 7.5]:
		_person(x, -24.0 + absf(x), -signi(int(x)), _rng.randi() % 9)


## `facing` 1 looks to the right across the street, -1 to the left.
func _person(x: float, d: float, facing: int, who: int, solid := true) -> void:
	var at := _stand(x, d, -facing * (PI * 0.5) + _rng.randf_range(-0.5, 0.5) + facing * 0.35)
	at.basis = at.basis.scaled(Vector3.ONE * _rng.randf_range(0.93, 1.04))
	_put("person_%d" % who, at)
	if solid:
		_post(at.origin, 0.26)


# --- The rest of the city ----------------------------------------------------

func _far_country() -> void:
	# The hill either side, then flat ground out to the mountains.
	var foot := Downtown.profile(Downtown.BOTTOM)
	var ground := SurfaceTool.new()
	ground.begin(Mesh.PRIMITIVE_TRIANGLES)
	var xs: Array[float] = [-900.0, -420.0, -200.0, -70.0, -39.0, 39.0, 70.0, 200.0, 420.0, 900.0]
	var ds: Array[float] = [-420.0]
	var d := -40.0
	while d < 950.0:
		ds.append(d)
		d += 24.0
	ds.append_array([1000.0, 1600.0, 3200.0])
	for row in ds:
		for x in xs:
			ground.set_uv(Vector2(x, row))
			var under := 3.5 if row < 945.0 else 1.0
			ground.add_vertex(Vector3(x, _far_height(x, row) - under, -row))
	for r in ds.size() - 1:
		for c in xs.size() - 1:
			if c == 4 and ds[r] < 940.0 and ds[r + 1] > -60.0:
				continue
			var a := r * xs.size() + c
			var w := xs.size()
			for i: int in [a, a + w, a + 1, a + 1, a + w, a + w + 1]:
				ground.add_index(i)
	ground.generate_normals()
	_mesh(ground.commit(), "snow_ground", Transform3D.IDENTITY)

	var walls: Array[Color] = [Color(0.17, 0.085, 0.07), Color(0.10, 0.075, 0.075), Color(0.24, 0.20, 0.18), Color(0.12, 0.14, 0.17), Color(0.20, 0.12, 0.09), Color(0.27, 0.23, 0.20), Color(0.07, 0.075, 0.085)]
	var spots: Array[Transform3D] = []
	var paints: Array[Color] = []
	var add := func(x: float, at_d: float, wide: float, long: float, tall: float) -> void:
		var y := _far_height(x, at_d)
		spots.append(Transform3D(Basis.from_scale(Vector3(wide, tall + 12.0, long)), Vector3(x, y + (tall - 12.0) * 0.5, -at_d)))
		paints.append(walls[_rng.randi() % walls.size()])
	# Hillside streets keep the same crossings.
	for k in range(-3, 9):
		for side: int in [-1, 1]:
			for column in 7:
				for row in 4:
					var x := side * (55.0 + column * 34.0 + (column / 2) * 16.0 + _rng.randf_range(-3, 3))
					var at_d := FIRST + k * PITCH + 10.0 + row * 19.5
					if k < 0 and absf(x) < 50.0:
						continue
					add.call(x, at_d, _rng.randf_range(20, 30), 18.4, _rng.randf_range(9, 17) + (_rng.randf_range(6, 16) if _rng.randf() < 0.10 else 0.0))
	# Beyond the square: downtown proper, tallest in the middle distance.
	for row in 24:
		for column in 44:
			var x := (column - 21.5) * 34.0 + _rng.randf_range(-5, 5)
			var at_d := 985.0 + row * 36.0 + _rng.randf_range(-5, 5)
			if absf(x) < 10.0 or _rng.randf() < 0.10:
				continue
			var heart := exp(-pow((x + 190.0) / 170.0, 2.0) - pow((at_d - 1330.0) / 190.0, 2.0)) + 0.7 * exp(-pow((x - 290.0) / 130.0, 2.0) - pow((at_d - 1260.0) / 160.0, 2.0))
			var tall := _rng.randf_range(9, 20) + heart * _rng.randf_range(10, 95)
			add.call(x, at_d, _rng.randf_range(16, 27), _rng.randf_range(16, 29), tall)
	var box := BoxMesh.new()
	box.size = Vector3.ONE
	var bands := {}
	for i in spots.size():
		(bands.get_or_add(int(-spots[i].origin.z / 250.0), []) as Array).append(i)
	for band: Array in bands.values():
		var many := MultiMesh.new()
		many.transform_format = MultiMesh.TRANSFORM_3D
		many.use_colors = true
		many.mesh = box
		many.instance_count = band.size()
		for i in band.size():
			many.set_instance_transform(i, spots[band[i]])
			many.set_instance_color(i, paints[band[i]])
		var node := MultiMeshInstance3D.new()
		node.multimesh = many
		node.material_override = LookKit.material("far_town")
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(node)
	Scenery.add_mountains(self, Vector3(0.0, foot - 14.0, -1500.0))
	Scenery.add_forest(self, Vector3(0.0, foot - 14.0, -1500.0))


static func _far_height(_x: float, d: float) -> float:
	if d < Downtown.TOP:
		return Downtown.profile(Downtown.TOP) + (Downtown.TOP - d) * 0.10
	return Downtown.profile(minf(d, Downtown.BOTTOM))


## The same dusk as Northline, turned so the sun goes down along the street.
func _set_sky() -> void:
	var turn := deg_to_rad(SUN_TURN)
	var up := deg_to_rad(SUN_HEIGHT)
	town.sun.look_at_from_position(Vector3(sin(turn) * cos(up), sin(up), -cos(turn) * cos(up)) * 100.0, Vector3.ZERO)
	var world := town.get_node("Environment") as WorldEnvironment
	var ours := world.environment.duplicate(true) as Environment
	var sky := ours.sky.sky_material as ShaderMaterial
	sky.set_shader_parameter("sun_turn", turn)
	sky.set_shader_parameter("sun_height", deg_to_rad(9.0))
	ours.fog_density = 0.00042
	ours.fog_sun_scatter = 0.30
	# Later in the evening than Northline: dimmer, so the lamps and windows show.
	ours.ambient_light_energy = 0.92
	ours.ambient_light_color = Color(0.64, 0.72, 0.95)
	ours.ambient_light_sky_contribution = 0.12
	ours.background_energy_multiplier = 0.55
	town.sun.light_energy = 1.15
	town.sun.light_color = Color(1.0, 0.68, 0.46)
	town.sun.directional_shadow_max_distance = 150.0
	if Lite.on():
		town.sun.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
		town.sun.directional_shadow_max_distance = 42.0
	world.environment = ours
