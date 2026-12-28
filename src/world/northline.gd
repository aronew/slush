class_name Northline
extends Spot
## The urban spot: Northline village at dusk, matched to the top of the mockup.
##
## The models are made by the scripts in tools/look and dressed here. The mockup's
## camera sits at (0, 1.4, 0) looking down -Z, and everything behind it is the
## run-in: a short hill and a ramp that lines you up with the rail. "d" is metres
## ahead of that camera.

## The rail's near end: x, top of the bar, metres ahead.
const RAIL_FROM := Vector3(-0.89, 1.50, 1.5)
const LINE_SLANT := 0.1095
const LANDING := 0.47         # the snow you stand on above the stairs
const PLAZA := 0.075
const STEP_EDGE := 3.6
const HILL_TOP := -37.0
const HILL_FOOT := -9.0
const HILL_SLOPE := 0.31
const RAMP_FROM := -8.6
const LIP := -0.7
const RAMP_RISE := 1.02
const RAMP_HALF := 1.05

const SUN_TURN := 17.8
const SUN_HEIGHT := 10.0

var rail: Rail

@onready var sun: DirectionalLight3D = $Sun


func _ready() -> void:
	_build_run_in()
	_build_ride_surface()
	_build_walls()
	_build_rails()
	for path: String in ["res://art/models/stairs.glb", "res://art/models/village.glb"]:
		if ResourceLoader.exists(path):
			var model := (load(path) as PackedScene).instantiate()
			LookKit.dress(model)
			add_child(model)
	Scenery.add_mountains(self)
	Scenery.add_forest(self)
	_add_near_firs()
	_paint("res://art/textures/tag.png", Vector3(-2.2, 1.80, -4.72), Vector3(2.55, 0.3, 1.30), PI * 0.5, 0.86)
	_paint("res://art/textures/wall_name.png", Vector3(4.93, 1.66, -8.76), Vector3(2.75, 0.3, 1.1), -deg_to_rad(104.3), 0.9)
	var turn := deg_to_rad(SUN_TURN)
	var up := deg_to_rad(SUN_HEIGHT)
	sun.look_at_from_position(Vector3(sin(turn) * cos(up), sin(up), -cos(turn) * cos(up)) * 100.0, Vector3.ZERO)


# --- Riding it --------------------------------------------------------------

func start_transform() -> Transform3D:
	var d := HILL_TOP + 2.0
	var x := line_x(d)
	return Transform3D(Basis(Vector3.UP, -atan(LINE_SLANT)), Vector3(x, height(x, d), -d))


func is_outside(at: Vector3) -> bool:
	return at.x < -13.0 or at.x > 21.0 or -at.z > 46.0 or -at.z < HILL_TOP - 5.0 or at.y < -4.0


func title() -> String:
	return "NORTHLINE"


## The run-in points straight along the rail.
static func line_x(d: float) -> float:
	return RAIL_FROM.x + LINE_SLANT * (d - RAIL_FROM.z)


## Snow height at x metres right and d metres ahead.
static func height(x: float, d: float) -> float:
	var h := 0.0
	if d < STEP_EDGE:
		h = LANDING + _hill(d) + _ramp(x, d)
	elif d < 12.0:
		h = maxf(LANDING - (d - STEP_EDGE) * 0.1144, -0.53)
	elif d < 15.7:
		h = lerpf(-0.53, PLAZA, clampf((d - 12.2) / 3.4, 0.0, 1.0))
	else:
		h = PLAZA
	# Banks either side: soft on the hill, up to the walls by the stairs.
	var right := _right_edge(d)
	if d < 17.4:
		var tall := 1.05 if d < 9.0 else lerpf(1.05, 0.30, clampf((d - 9.0) / 8.0, 0.0, 1.0))
		h = maxf(h, lerpf(h, tall + _hill(d) + 0.45 * (1.0 - smoothstep(-14.0, -7.0, d)), smoothstep(right - 0.5, right + 0.6, x)))
	if d < -4.0:
		var out := maxf(0.0, line_x(d) - 5.0 - x)
		h += 0.05 * out * out / (1.0 + out * 0.06)
	return h


static func _right_edge(d: float) -> float:
	if d < -4.0:
		return lerpf(4.6, 11.0, clampf((-4.0 - d) / 12.0, 0.0, 1.0))
	if d < 6.1:
		return 4.6
	if d < 11.2:
		return lerpf(4.5, 5.8, (d - 6.1) / 5.1)
	return 8.7


static func _hill(d: float) -> float:
	if d > HILL_FOOT:
		return 0.0
	# Eases out at the bottom, steady in the middle, rolls over at the top.
	var run := HILL_FOOT - maxf(d, HILL_TOP)
	var ease_in := 7.0
	var climbed := run * run / (2.0 * ease_in) if run < ease_in else run - ease_in * 0.5
	var over := maxf(0.0, run - (HILL_FOOT - HILL_TOP - 5.0))
	return HILL_SLOPE * (climbed - over * over / 10.0)


## Up to just above the start of the rail, so riding straight off sets you on it.
static func _ramp(x: float, d: float) -> float:
	if d < RAMP_FROM or d > LIP:
		return 0.0
	var t := (d - RAMP_FROM) / (LIP - RAMP_FROM)
	var off := absf(x - line_x(d))
	return RAMP_RISE * pow(t, 1.25) * (1.0 - smoothstep(RAMP_HALF, RAMP_HALF + 0.55, off))


## Rows of height samples over a rectangle, turned into a mesh.
func _snow_mesh(xs: PackedFloat32Array, ds: PackedFloat32Array, sink: Callable) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for d in ds:
		for x in xs:
			st.set_uv(Vector2(x, d))
			st.add_vertex(Vector3(x, height(x, d) - (sink.call(x, d) as float), -d))
	var w := xs.size()
	for r in ds.size() - 1:
		for c in w - 1:
			var a := r * w + c
			for i: int in [a, a + w, a + 1, a + 1, a + w, a + w + 1]:
				st.add_index(i)
	st.generate_normals()
	return st.commit()


static func _steps(from: float, to: float, gap: float) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	var n := int(ceilf((to - from) / gap))
	for i in n + 1:
		out.append(lerpf(from, to, float(i) / n))
	return out


## Distances with a crisp edge at the ramp's lip.
static func _rows(from: float, to: float, gap: float) -> PackedFloat32Array:
	var out := _steps(from, RAMP_FROM, gap)
	out.append_array(_steps(RAMP_FROM, LIP, minf(gap, 0.25)).slice(1))
	out.append_array(_steps(LIP + 0.03, to, gap))
	return out


## The hill and ramp you see. Past the lip the modelled snow takes over, so this
## tucks underneath it.
func _build_run_in() -> void:
	var hidden := func(x: float, d: float) -> float:
		var shown := maxf(_ramp(x, d) * 5.0, 1.0 - smoothstep(-5.7, -5.0, d))
		if x < -2.3:
			shown = maxf(shown, 1.0 - smoothstep(-4.5, -4.3, d))
		return 0.22 * (1.0 - clampf(shown, 0.0, 1.0))
	var snow := MeshInstance3D.new()
	snow.name = "RunIn"
	snow.mesh = _snow_mesh(_steps(-34.0, 40.0, 0.4), _rows(HILL_TOP - 24.0, 0.6, 0.4), hidden)
	snow.material_override = LookKit.material("snow_ground")
	add_child(snow)
	# Open ground out to where the mountains start.
	var field := PlaneMesh.new()
	field.size = Vector2(560.0, 230.0)
	var around := MeshInstance3D.new()
	around.name = "Field"
	around.mesh = field
	around.material_override = LookKit.material("snow_ground")
	around.position = Vector3(0.0, -0.75, 20.0)
	add_child(around)
	# Sprayed lines, so the ramp can be read against all that white.
	var across := PackedVector2Array()
	for i in 9:
		across.append(Vector2(line_x(LIP - 0.05) + lerpf(-RAMP_HALF, RAMP_HALF, i / 8.0), LIP - 0.05))
	_spray_line(across, Vector2(0.0, 0.16))
	for side: float in [-1.0, 1.0]:
		var edge := PackedVector2Array()
		for i in 33:
			var d := lerpf(RAMP_FROM, LIP - 0.05, i / 32.0)
			edge.append(Vector2(line_x(d) + side * RAMP_HALF, d))
		_spray_line(edge, Vector2(0.11, 0.0))
		_add_marker(line_x(LIP - 0.2) + side * (RAMP_HALF + 0.35), LIP - 0.2)
		_add_marker(line_x(RAMP_FROM) + side * (RAMP_HALF + 0.35), RAMP_FROM)
	for side: float in [-1.0, 1.0]:
		_add_marker(line_x(HILL_TOP + 5.0) + side * 3.0, HILL_TOP + 5.0)


## Dye on the snow along points of (x, d), `wide` metres across.
func _spray_line(points: PackedVector2Array, wide: Vector2) -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLE_STRIP)
	for p in points:
		for side: float in [-0.5, 0.5]:
			var at := p + wide * side
			st.set_normal(Vector3.UP)
			st.add_vertex(Vector3(at.x, height(at.x, minf(at.y, LIP)) + 0.012, -at.y))
	var dye := StandardMaterial3D.new()
	dye.albedo_color = Color(0.88, 0.36, 0.25)
	dye.roughness = 0.9
	dye.cull_mode = BaseMaterial3D.CULL_DISABLED
	var line := MeshInstance3D.new()
	line.mesh = st.commit()
	line.material_override = dye
	line.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(line)


## A coral wand, for reading the ramp's edges at speed.
func _add_marker(x: float, d: float) -> void:
	var stick := CylinderMesh.new()
	stick.top_radius = 0.016
	stick.bottom_radius = 0.016
	stick.height = 1.1
	var look := StandardMaterial3D.new()
	look.albedo_color = Color(0.90, 0.30, 0.18)
	look.roughness = 0.6
	var wand := MeshInstance3D.new()
	wand.mesh = stick
	wand.material_override = look
	wand.position = Vector3(x, height(x, d) + 0.45, -d)
	add_child(wand)


func _build_ride_surface() -> void:
	var flat := func(_x: float, _d: float) -> float: return 0.0
	var body := StaticBody3D.new()
	body.name = "RideSurface"
	body.collision_layer = SNOW_LAYER
	body.collision_mask = 0
	var shape := CollisionShape3D.new()
	shape.shape = _snow_mesh(_steps(-18.0, 26.0, 0.25), _rows(HILL_TOP - 10.0, 52.0, 0.25), flat).create_trimesh_shape()
	body.add_child(shape)
	add_child(body)


## Things that stop you. Positions follow tools/look/make_set.py and make_village.py.
func _build_walls() -> void:
	var body := StaticBody3D.new()
	body.name = "Walls"
	body.collision_layer = WALL_LAYER
	body.collision_mask = 0
	add_child(body)
	_block(body, Vector3(-2.45, 1.1, -1.4), Vector3(0.5, 4.6, 11.2))
	_block(body, Vector3(-2.40, 0.6, -9.8), Vector3(0.42, 3.8, 5.6))
	_block(body, Vector3(-19.4, 1.1, 4.45), Vector3(34.4, 4.6, 0.5))
	_block(body, Vector3(5.14, 0.5, -8.59), Vector3(0.5, 3.6, 5.3), atan2(-1.3, 5.1))
	_block(body, Vector3(8.68, -0.5, -14.4), Vector3(0.5, 1.7, 5.6))
	for p: Array in [[1012, 32.0, 1.45], [1060, 43.0, 1.5], [1290, 23.5, 1.7]]:
		_block(body, on_plaza(p[0], p[1]) + Vector3.UP * 0.45, Vector3(p[2], 0.9, p[2]))
	_block(body, on_plaza(1215, 34.0) + Vector3.UP * 0.45, Vector3(1.9, 0.9, 0.5))
	for p: Array in [[1070, 46.0], [1186, 40.0], [1330, 24.5], [1027, 34.0]]:
		_post(body, on_plaza(p[0], p[1]), 0.10)
	for p: Array in [[1140, 27.5], [1215, 30.0], [1203, 42.0], [1049, 41.0]]:
		_post(body, on_plaza(p[0], p[1]), 0.26)


## Where something stands, from its place in the mockup (pixels across, metres off).
static func on_plaza(px: float, d: float) -> Vector3:
	return Vector3((px - 768.0) / 1191.0 * d, 0.0, -d)


func _block(body: StaticBody3D, at: Vector3, size: Vector3, turn := 0.0) -> void:
	var box := BoxShape3D.new()
	box.size = size
	var shape := CollisionShape3D.new()
	shape.shape = box
	shape.transform = Transform3D(Basis(Vector3.UP, turn), at)
	body.add_child(shape)


func _post(body: StaticBody3D, at: Vector3, radius: float) -> void:
	var tube := CylinderShape3D.new()
	tube.radius = radius
	tube.height = 2.4
	var shape := CollisionShape3D.new()
	shape.shape = tube
	shape.position = at + Vector3.UP * 1.0
	body.add_child(shape)


func _build_rails() -> void:
	rail = Rail.new()
	rail.name = "StairRail"
	rail.drawn = false          # the Blender model is what you see
	rail.points = PackedVector3Array([RAIL_FROM * Vector3(1, 1, -1) + Vector3(0.02, 0.040, -0.15),
			Vector3(0.26, 0.796, -12.0), Vector3(1.72, 1.162, -16.9)])
	add_child(rail)
	var ledge := Rail.new()
	ledge.name = "Ledge"
	ledge.drawn = false
	ledge.points = PackedVector3Array([Vector3(8.58, 0.50, -11.7), Vector3(8.58, 0.50, -17.1)])
	add_child(ledge)
	# One on the hill to warm up on, clear of the line to the ramp.
	var first := Rail.new()
	first.name = "HillRail"
	first.material = LookKit.material("steel_plain")
	var from := Vector2(line_x(-27.0) + 4.6, -27.0)
	var to := Vector2(line_x(-17.0) + 4.6, -17.0)
	first.points = PackedVector3Array([Vector3(from.x, height(from.x, from.y) + 0.52, -from.y),
			Vector3(to.x, height(to.x, to.y) + 0.60, -to.y)])
	add_child(first)


## The ground plan the round map draws.
func fill_map(map: MiniMap) -> void:
	map.reach = 46.0
	var dim := Color(0.20, 0.205, 0.21)
	var mid := Color(0.27, 0.275, 0.28)
	var pale := Color(0.36, 0.365, 0.37)
	map.patches = [
		[dim, _outline(Vector2(14, -34), 44.0, 1.0)], [mid, _outline(Vector2(12, -30), 27.0, 2.0)],
		[dim, _outline(Vector2(-26, 8), 17.0, 3.0)],
		[mid, PackedVector2Array([Vector2(-2.2, 8), Vector2(8.4, 8), Vector2(8.4, -17), Vector2(-2.2, -17)])],
		[pale, PackedVector2Array([Vector2(3, -48), Vector2(24, -52), Vector2(26, -62), Vector2(4, -58)])],
		[pale, PackedVector2Array([Vector2(30, -40), Vector2(41, -36), Vector2(37, -26), Vector2(28, -30)])],
	]
	map.route = PackedVector2Array([Vector2(-5.5, 44), Vector2(-3.6, 30), Vector2(-1.8, 14), Vector2(-0.9, -1.5), Vector2(0.3, -12),
			Vector2(1.7, -17), Vector2(5.0, -24), Vector2(12, -30), Vector2(20, -33), Vector2(34, -36), Vector2(48, -42)])


## A ragged blob, like a contour line.
static func _outline(centre: Vector2, radius: float, salt: float) -> PackedVector2Array:
	var shape := PackedVector2Array()
	for i in 28:
		var a := TAU * i / 28.0
		var r := radius * (1.0 + 0.16 * sin(a * 3.0 + salt) + 0.10 * sin(a * 7.0 + salt * 2.3) + 0.06 * sin(a * 11.0 + salt))
		shape.append(centre + Vector2.from_angle(a) * r)
	return shape


## Paint on a wall. `size` is width, depth, height; `turn` faces it outward.
func _paint(art: String, at: Vector3, size: Vector3, turn: float, strength: float) -> void:
	var paint := Decal.new()
	paint.texture_albedo = load(art)
	paint.size = size
	paint.albedo_mix = strength
	paint.upper_fade = 0.0001
	paint.lower_fade = 0.0001
	paint.transform = Transform3D(Basis(Vector3.UP, turn) * Basis(Vector3.RIGHT, PI * 0.5), at)
	add_child(paint)


## The big snowy firs just behind the left wall: x, z, height, turn, which card.
const NEAR_FIRS := [
	[-5.4, -15.0, 15.5, 0.3, 0], [-7.8, -19.0, 14.0, 1.1, 2], [-6.4, -30.0, 11.0, 0.7, 1], [-4.6, -37.0, 9.5, 0.2, 3],
	[-8.8, -41.0, 11.5, 1.4, 0], [-5.8, -48.0, 9.0, 0.9, 2], [-11.5, -34.0, 13.0, 0.5, 1], [-3.4, -58.0, 8.5, 0.0, 1],
	[-13.0, -52.0, 12.0, 1.0, 3], [-9.4, -64.0, 11.0, 0.4, 0], [30.0, -58.0, 14.0, 0.6, 2], [36.0, -50.0, 15.0, 0.1, 0],
]


func _add_near_firs() -> void:
	var spots: Array[Transform3D] = []
	var picks := PackedInt32Array()
	for t: Array in NEAR_FIRS:
		spots.append(Transform3D(Basis(Vector3.UP, t[3]).scaled(Vector3.ONE * float(t[2])), Vector3(t[0], 0.6, t[1])))
		picks.append(t[4])
	add_child(Scenery.firs(spots, picks))
