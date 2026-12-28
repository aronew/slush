@tool
class_name TestSlope
extends Spot
## The grey-box run: open carving, one jump, one rail, then a runout.
##
## The whole mountain is one height function, so shapes can be changed by
## editing the numbers below. Downhill is -Z, and "d" is distance downhill.

const HALF_WIDTH := 46.0
const RIDEABLE := 17.0
const END := 590.0

const LIP := 238.0
const RAMP_LENGTH := 10.0
const LIP_HEIGHT := 1.4
const TABLE_LENGTH := 12.0
const KICKER_HALF_WIDTH := 3.5

const RAIL_START := 384.0
const RAIL_LENGTH := 20.0
const RAIL_HEIGHT := 0.62

## Steepness in degrees at each distance. Values between are smoothed.
const STEEPNESS: Array[Vector2] = [
	Vector2(-30, 0.0), Vector2(-4, 5.0), Vector2(16, 17.0), Vector2(180, 17.0),
	Vector2(203, 9.0), Vector2(248, 8.0), Vector2(257, 30.0), Vector2(296, 30.0),
	Vector2(334, 9.0), Vector2(425, 10.5), Vector2(470, 13.0), Vector2(510, 5.0),
	Vector2(540, -4.0), Vector2(565, -9.0), Vector2(640, -9.0),
]
const PROFILE_STEP := 0.25
const PROFILE_FROM := -30.0

@export var rebuild_now := false:
	set(_value):
		if is_inside_tree():
			build()

var rail: Rail
var _heights := PackedFloat32Array()


func _ready() -> void:
	build()


func start_transform() -> Transform3D:
	return Transform3D(Basis.IDENTITY, Vector3(0.0, height(0.0, 2.0), -2.0))


func is_outside(at: Vector3) -> bool:
	return absf(at.x) > HALF_WIDTH - 1.0 or -at.z > END - 3.0 or at.z > 26.0


func demo_rider(board: BoardBody) -> RefCounted:
	return DemoRider.new(board, self)


func title() -> String:
	return "BACKCOUNTRY"


func fill_map(map: MiniMap) -> void:
	map.reach = 95.0
	var line := PackedVector2Array()
	var side := -1.0
	line.append(Vector2.ZERO)
	for i in 6:
		line.append(Vector2(side * 9.0, -52.0 - i * 27.0))
		side = -side
	for d: float in [LIP, RAIL_START, RAIL_START + RAIL_LENGTH, 440.0, END]:
		line.append(Vector2(0.0, -d))
	map.route = line
	var woods := Color(0.20, 0.205, 0.21)
	var deep := Color(0.27, 0.275, 0.28)
	for s: float in [-1.0, 1.0]:
		for layer: Array in [[woods, RIDEABLE + 5.0], [deep, RIDEABLE + 18.0]]:
			var edge := PackedVector2Array()
			var d := -120.0
			while d <= END + 120.0:
				edge.append(Vector2(s * ((layer[1] as float) + 5.0 * sin(d * 0.031 + s) + 3.0 * sin(d * 0.083)), -d))
				d += 12.0
			edge.append(Vector2(s * 260.0, -END - 120.0))
			edge.append(Vector2(s * 260.0, 120.0))
			map.patches.append([layer[0], edge])


# --- Shape ------------------------------------------------------------------

func height(x: float, d: float) -> float:
	var h := _profile(d)
	# Banks on both sides that you can ride up and off.
	var out := maxf(0.0, absf(x) - RIDEABLE)
	h += 0.034 * out * out / (1.0 + out * 0.035)
	# Slow rolls, so an open slope is never dead flat.
	var open := smoothstep(20.0, 60.0, d) * (1.0 - smoothstep(170.0, 200.0, d))
	h += open * 0.28 * sin(d * 0.21) * cos(x * 0.13)
	h += _kicker(x, d)
	return h


func _kicker(x: float, d: float) -> float:
	var from := LIP - RAMP_LENGTH
	if d < from or d > LIP + TABLE_LENGTH + 6.0:
		return 0.0
	var h := 0.0
	if d <= LIP:
		var t := (d - from) / RAMP_LENGTH
		h = LIP_HEIGHT * t * t
	else:
		# The deck sits below the lip and blends into the landing.
		h = LIP_HEIGHT * 0.45 * (1.0 - smoothstep(LIP + 5.0, LIP + TABLE_LENGTH + 6.0, d))
	return h * (1.0 - smoothstep(KICKER_HALF_WIDTH, KICKER_HALF_WIDTH + 2.4, absf(x)))


func _profile(d: float) -> float:
	if _heights.is_empty():
		_integrate_profile()
	var f := clampf((d - PROFILE_FROM) / PROFILE_STEP, 0.0, _heights.size() - 1.001)
	var i := int(f)
	return lerpf(_heights[i], _heights[i + 1], f - i)


func _integrate_profile() -> void:
	var count := int((END + 60.0 - PROFILE_FROM) / PROFILE_STEP)
	_heights.resize(count)
	var h := 0.0
	for i in count:
		var d := PROFILE_FROM + i * PROFILE_STEP
		_heights[i] = h
		h -= tan(deg_to_rad(_steepness(d))) * PROFILE_STEP
	var zero := _heights[int(-PROFILE_FROM / PROFILE_STEP)]
	for i in count:
		_heights[i] -= zero


func _steepness(d: float) -> float:
	for i in STEEPNESS.size() - 1:
		var a := STEEPNESS[i]
		var b := STEEPNESS[i + 1]
		if d < b.x:
			return lerpf(a.y, b.y, smoothstep(a.x, b.x, d))
	return STEEPNESS[-1].y


# --- Geometry ---------------------------------------------------------------

func build() -> void:
	for child in get_children():
		child.free()
	_heights.clear()
	_build_snow()
	_build_rail()
	_build_markers()
	_build_trees()
	_build_lumps()
	_build_country()


func _build_snow() -> void:
	var xs := PackedFloat32Array()
	var x := -HALF_WIDTH + 0.13
	while x <= HALF_WIDTH + 0.2:
		xs.append(x)
		x += 0.5 if absf(x + 0.01) < 8.0 else 1.0
	var ds := PackedFloat32Array()
	var d := -28.0
	while d < END:
		ds.append(d)
		var near_jump := d > LIP - RAMP_LENGTH - 4.0 and d < LIP + TABLE_LENGTH + 10.0
		var next := d + (0.2 if near_jump else 0.5)
		if d < LIP and next >= LIP - 0.001:
			# Two rows almost on top of each other make a crisp lip.
			ds.append(LIP)
			next = LIP + 0.03
		d = next

	var columns := xs.size()
	var rows := ds.size()
	var vertices := PackedVector3Array()
	var normals := PackedVector3Array()
	vertices.resize(columns * rows)
	normals.resize(columns * rows)
	for r in rows:
		for c in columns:
			vertices[r * columns + c] = Vector3(xs[c], height(xs[c], ds[r]), -ds[r])
	for r in rows:
		var r0 := maxi(r - 1, 0)
		var r1 := mini(r + 1, rows - 1)
		if absf(ds[r] - LIP) < 0.001:
			r1 = r
		elif absf(ds[r] - LIP - 0.03) < 0.001:
			r0 = r
		for c in columns:
			var left := vertices[r * columns + maxi(c - 1, 0)]
			var right := vertices[r * columns + mini(c + 1, columns - 1)]
			var up_hill := vertices[r0 * columns + c]
			var down_hill := vertices[r1 * columns + c]
			normals[r * columns + c] = (right - left).cross(down_hill - up_hill).normalized()

	var indices := PackedInt32Array()
	indices.resize((columns - 1) * (rows - 1) * 6)
	var k := 0
	for r in rows - 1:
		for c in columns - 1:
			var a := r * columns + c
			var b := a + 1
			var e := a + columns
			var f := e + 1
			# Rows run away from the camera, so this order faces up.
			indices[k] = a
			indices[k + 1] = e
			indices[k + 2] = b
			indices[k + 3] = b
			indices[k + 4] = e
			indices[k + 5] = f
			k += 6

	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_INDEX] = indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	var snow := MeshInstance3D.new()
	snow.name = "Snow"
	snow.mesh = mesh
	snow.material_override = LookKit.material("snow_ground")
	add_child(snow)

	var body := StaticBody3D.new()
	body.name = "SnowBody"
	body.collision_layer = 1
	body.collision_mask = 0
	var shape := CollisionShape3D.new()
	shape.shape = mesh.create_trimesh_shape()
	body.add_child(shape)
	add_child(body)


func _build_rail() -> void:
	rail = Rail.new()
	rail.name = "DownRail"
	rail.material = LookKit.material("steel_plain")
	var line := PackedVector3Array()
	for i in 6:
		var d := RAIL_START + RAIL_LENGTH * i / 5.0
		line.append(Vector3(0.0, height(0.0, d) + RAIL_HEIGHT, -d))
	rail.points = line
	add_child(rail)


## Coral flags: a slalom to carve round, then the jump and the rail.
func _build_markers() -> void:
	var side := 1.0
	var d := 52.0
	while d < 190.0:
		_add_flag(Vector3(side * 6.5, 0.0, -d), 1.5)
		side = -side
		d += 27.0
	for s: float in [-1.0, 1.0]:
		_add_flag(Vector3(s * (KICKER_HALF_WIDTH + 2.6), 0.0, -LIP), 2.6)
		_add_flag(Vector3(s * 2.4, 0.0, -RAIL_START), 2.0)


func _add_flag(at: Vector3, tall: float) -> void:
	at.y = height(at.x, -at.z)
	var pole := MeshInstance3D.new()
	var bar := CylinderMesh.new()
	bar.top_radius = 0.018
	bar.bottom_radius = 0.022
	bar.height = tall
	pole.mesh = bar
	pole.material_override = _flat(Color(0.12, 0.12, 0.13), 0.6)
	pole.position = at + Vector3.UP * tall * 0.5
	add_child(pole)
	var flag := MeshInstance3D.new()
	var cloth := BoxMesh.new()
	cloth.size = Vector3(0.36, tall * 0.5, 0.012)
	flag.mesh = cloth
	flag.material_override = _flat(Color(0.93, 0.33, 0.22), 0.8)
	flag.position = at + Vector3(0.2, tall * 0.72, 0.0)
	add_child(flag)


func _build_trees() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	var spots: Array[Transform3D] = []
	var blockers := StaticBody3D.new()
	blockers.name = "Trunks"
	blockers.collision_layer = 2
	blockers.collision_mask = 0
	add_child(blockers)
	var trunk := CylinderShape3D.new()
	trunk.radius = 0.28
	trunk.height = 5.0
	for i in 620:
		var d := rng.randf_range(-24.0, END - 6.0)
		var out := RIDEABLE + 5.5 + pow(rng.randf(), 1.5) * (HALF_WIDTH - RIDEABLE - 6.5)
		var x := out * (1.0 if rng.randf() > 0.5 else -1.0)
		var at := Vector3(x, height(x, d) - 0.15, -d)
		var tall := rng.randf_range(0.75, 1.5)
		var turn := Basis(Vector3.UP, rng.randf() * TAU)
		spots.append(Transform3D(turn.scaled(Vector3.ONE * tall * 8.2), at - Vector3.UP * 0.3))
		if out < RIDEABLE + 16.0:
			var block := CollisionShape3D.new()
			block.shape = trunk
			block.position = at + Vector3.UP * 2.0
			blockers.add_child(block)
	_plant(spots)


## Firs in bands down the hill, so the ones out of view are not drawn.
func _plant(spots: Array[Transform3D]) -> void:
	var bands := {}
	for t in spots:
		var band := int(floorf(-t.origin.z / 70.0))
		if not bands.has(band):
			bands[band] = [] as Array[Transform3D]
		(bands[band] as Array[Transform3D]).append(t)
	for band: int in bands:
		var picks := PackedInt32Array()
		for i in (bands[band] as Array).size():
			picks.append((i * 7 + band) % 4)
		var stand := Scenery.firs(bands[band], picks, 4)
		stand.name = "Trees%d" % band
		add_child(stand)


## The hillside either side of the run, its forest, and the peaks across the valley.
func _build_country() -> void:
	var valley := Vector3(0.0, height(0.0, END - 20.0) - 6.0, -END + 40.0)
	Scenery.add_mountains(self, valley)
	Scenery.add_forest(self, valley)
	var rng := RandomNumberGenerator.new()
	rng.seed = 21
	var bumps := FastNoiseLite.new()
	bumps.seed = 5
	bumps.frequency = 0.008
	var ground := func(out: float, side: float, d: float) -> float:
		var away := maxf(out - HALF_WIDTH + 1.0, 0.0)
		var rise := away * 0.20 * exp(-away / 260.0) + bumps.get_noise_2d(out * side, d) * minf(away * 0.10, 9.0)
		return height(side * (HALF_WIDTH - 1.0), clampf(d, -28.0, END)) + rise - 0.25
	var spots: Array[Transform3D] = []
	for side: float in [-1.0, 1.0]:
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		var outs: Array[float] = []
		var reach := 0.0
		while reach < 420.0:
			outs.append(HALF_WIDTH - 1.0 + reach)
			reach += 4.0 + reach * 0.12
		var rows := 0
		var d := -90.0
		while d < END + 60.0:
			for out in outs:
				st.set_uv(Vector2(out, d))
				st.add_vertex(Vector3(side * out, ground.call(out, side, d), -d))
			rows += 1
			d += 8.0
		var w := outs.size()
		for r in rows - 1:
			for c in w - 1:
				var a := r * w + c
				var order: Array = [a, a + w, a + 1, a + 1, a + w, a + w + 1] if side > 0.0 \
						else [a, a + 1, a + w, a + 1, a + w + 1, a + w]
				for i: int in order:
					st.add_index(i)
		st.generate_normals()
		var flank := MeshInstance3D.new()
		flank.name = "Flank"
		flank.mesh = st.commit()
		flank.material_override = LookKit.material("snow_ground")
		add_child(flank)
		for i in 1500:
			var out := HALF_WIDTH + pow(rng.randf(), 1.4) * 330.0
			var at_d := rng.randf_range(-80.0, END + 40.0)
			var tall := rng.randf_range(7.0, 14.0)
			spots.append(Transform3D(Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3.ONE * tall),
					Vector3(side * out, (ground.call(out, side, at_d) as float) - 0.4, -at_d)))
	_plant(spots)


## Little clumps of snow. Without something rushing past, speed cannot be felt.
func _build_lumps() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 11
	var spots: Array[Transform3D] = []
	for i in 5200:
		var d := rng.randf_range(-20.0, END - 5.0)
		var x := rng.randf_range(-HALF_WIDTH * 0.62, HALF_WIDTH * 0.62)
		var on_line := absf(x) < 5.0 and d > LIP - 14.0 and d < LIP + 60.0
		if on_line:
			continue
		var s := rng.randf_range(0.02, 0.055) * (1.0 + smoothstep(8.0, 24.0, absf(x)) * 1.6)
		var b := Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3(s * 1.4, s * 0.8, s))
		spots.append(Transform3D(b, Vector3(x, height(x, d), -d)))
	var lump := SphereMesh.new()
	lump.radius = 1.0
	lump.height = 2.0
	lump.radial_segments = 7
	lump.rings = 4
	_scatter("Lumps", lump, spots, _flat(Color(0.88, 0.85, 0.87), 0.95), false)


func _scatter(label: String, mesh: Mesh, spots: Array[Transform3D], material: Material,
		shadows := true) -> void:
	# Split by distance downhill, so whatever is out of view is not drawn.
	var bands := {}
	for t in spots:
		var band := int(floorf(-t.origin.z / 70.0))
		if not bands.has(band):
			bands[band] = []
		bands[band].append(t)
	for band: int in bands:
		var list: Array = bands[band]
		var multi := MultiMesh.new()
		multi.transform_format = MultiMesh.TRANSFORM_3D
		multi.mesh = mesh
		multi.instance_count = list.size()
		for i in list.size():
			multi.set_instance_transform(i, list[i])
		var node := MultiMeshInstance3D.new()
		node.name = "%s%d" % [label, band]
		node.multimesh = multi
		node.material_override = material
		if not shadows:
			node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			node.visibility_range_end = 110.0
		add_child(node)


static func _flat(colour: Color, roughness: float, metallic := 0.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = colour
	m.roughness = roughness
	m.metallic = metallic
	return m
