class_name HeroShot
extends Node3D
## The mockup's top picture, held still: the rider on the rail, the snow
## they knock loose, and the lens. Used for side-by-side checks and the menu.

const EYE := Vector3(0.0, 1.4, 0.0)
const TILT := 5.6
const LENS := 64.9
const RAIL_SPOT := Vector3(-0.44, 1.20, -4.62)
const RIDE_SPEED := 7.0


func _ready() -> void:
	add_child(_rider())
	add_child(_loose_snow())
	add_child(_mist())
	add_child(falling_snow(Vector3(0.4, 2.6, -4.2), Vector3(5.5, 3.0, 4.6), 620, 5))
	add_child(falling_snow(Vector3(3.0, 5.0, -20.0), Vector3(18.0, 6.0, 12.0), 1500, 6))
	add_child(_rider_light())


## The rider from the game, held in a boardslide by the same rig that rides.
func _rider() -> Node3D:
	var held := Node3D.new()
	var board := BoardBody.new()
	held.add_child(board)
	var rig := RiderRig.new()
	rig.board = board
	rig.ready.connect(func() -> void:
		rig.set_process(false)
		# Nose to the left, toes and chest down the rail, tipped toward the camera's right.
		board.facing = Basis(Vector3.FORWARD, 0.10) * Basis(Vector3.UP, PI * 0.5)
		board.global_position = RAIL_SPOT + Vector3(0.0, 0.03, 0.0)
		board._remember()
		board.mode = BoardBody.Mode.GRIND
		board.velocity = Vector3(3.4, -1.4, -4.6)
		for i in 90:
			rig.pose(1.0 / 60.0)
		# Caught at the top of a balancing swing.
		rig._on_rail_for = 0.0
		for i in 38:
			rig.pose(1.0 / 60.0))
	held.add_child(rig)
	return held


## Points a camera the way the mockup's artist did.
static func frame(cam: Camera3D) -> void:
	cam.keep_aspect = Camera3D.KEEP_WIDTH
	cam.fov = LENS
	cam.near = 0.1
	cam.far = 20000.0
	cam.position = EYE
	cam.rotation_degrees = Vector3(TILT, 0, 0)
	var lens := CameraAttributesPractical.new()
	lens.dof_blur_far_enabled = true
	lens.dof_blur_far_distance = 16.0
	lens.dof_blur_far_transition = 160.0
	lens.dof_blur_near_enabled = true
	lens.dof_blur_near_distance = 2.6
	lens.dof_blur_near_transition = 1.4
	lens.dof_blur_amount = 0.007
	cam.attributes = lens


## Snow scraped off the rail and the board, thrown forward and left behind.
func _loose_snow() -> MultiMeshInstance3D:
	var rng := RandomNumberGenerator.new()
	rng.seed = 11
	var places: Array[Transform3D] = []
	for i in 7500:
		var age := pow(rng.randf(), 0.75) * 0.62
		var from := RAIL_SPOT + Vector3(rng.randfn(0.0, 0.10), rng.randfn(0.0, 0.025), rng.randf_range(-0.12, 0.20))
		if i % 3 == 0:
			from += Vector3(rng.randf_range(-0.55, 0.35), 0.03, 0.0)
		var push := Vector3(rng.randfn(-0.35, 0.95), rng.randfn(0.55, 0.85), -RIDE_SPEED * rng.randf_range(0.42, 0.95))
		var drag := exp(-1.6 * age)
		var at := from + push * age * drag + Vector3(0, -4.9 * age * age, RIDE_SPEED * age)
		var going := push * drag + Vector3(0, -9.8 * age, RIDE_SPEED)
		var grain := clampf(0.0027 * exp(rng.randfn(0.0, 0.60)), 0.0010, 0.011)
		var smear := 1.0 + clampf(going.length() * 0.0021 / grain, 0.0, 2.6)
		places.append(_grain(at, going, grain, smear, rng))
	return _grains(places)


## Snow still coming down. Lives in a box around `centre`.
static func falling_snow(centre: Vector3, half: Vector3, count: int, salt: int) -> MultiMeshInstance3D:
	var rng := RandomNumberGenerator.new()
	rng.seed = salt
	var places: Array[Transform3D] = []
	for i in count:
		var at := centre + Vector3(rng.randf_range(-1, 1), rng.randf_range(-1, 1), rng.randf_range(-1, 1)) * half
		if at.distance_to(EYE) < 0.9:
			continue
		var grain := rng.randf_range(0.0022, 0.0062) * (1.0 if half.x < 10.0 else 2.6)
		places.append(_grain(at, Vector3(0.5, -1.3, 0.25), grain, rng.randf_range(1.0, 1.9), rng))
	return _grains(places)


static func _grain(at: Vector3, going: Vector3, radius: float, smear: float, rng: RandomNumberGenerator) -> Transform3D:
	var way := going.normalized()
	var side := way.cross(Vector3(rng.randf(), rng.randf(), rng.randf() + 0.1)).normalized()
	var b := Basis(side, way, side.cross(way))
	return Transform3D(b * Basis.from_scale(Vector3(radius, radius * smear, radius * rng.randf_range(0.6, 1.0))), at)


static func _grains(places: Array[Transform3D]) -> MultiMeshInstance3D:
	var ball := SphereMesh.new()
	ball.radius = 1.0
	ball.height = 2.0
	ball.radial_segments = 7
	ball.rings = 4
	var look := StandardMaterial3D.new()
	look.albedo_color = Color(0.95, 0.93, 0.94)
	look.roughness = 0.9
	look.backlight_enabled = true
	look.backlight = Color(0.75, 0.68, 0.66)
	look.emission_enabled = true
	look.emission = Color(0.30, 0.28, 0.30)
	ball.material = look
	var many := MultiMesh.new()
	many.transform_format = MultiMesh.TRANSFORM_3D
	many.mesh = ball
	many.instance_count = places.size()
	for i in places.size():
		many.set_instance_transform(i, places[i])
	var node := MultiMeshInstance3D.new()
	node.multimesh = many
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return node


## The powder too fine to see as grains.
func _mist() -> Node3D:
	var rng := RandomNumberGenerator.new()
	rng.seed = 4
	var look := ShaderMaterial.new()
	look.shader = preload("res://shaders/look/mist.gdshader")
	look.set_shader_parameter("noise_map", load("res://art/textures/noise.png"))
	var all := Node3D.new()
	for i in 46:
		var age := rng.randf()
		var quad := QuadMesh.new()
		quad.size = Vector2.ONE * lerpf(0.30, 1.15, age)
		quad.material = look
		var puff := MeshInstance3D.new()
		puff.mesh = quad
		puff.position = RAIL_SPOT + Vector3(rng.randfn(-0.15, 0.30) - age * 0.25, rng.randfn(-0.20, 0.13) - age * age * 0.70, 0.30 + age * 1.5)
		puff.set_instance_shader_parameter("pick", rng.randf())
		puff.set_instance_shader_parameter("thick", lerpf(0.085, 0.030, age))
		puff.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		all.add_child(puff)
	return all


## A soft kick of sky so the clothes keep their shape against the light.
func _rider_light() -> OmniLight3D:
	var fill := OmniLight3D.new()
	fill.position = Vector3(1.9, 3.3, -1.7)
	fill.light_color = Color(1.0, 0.86, 0.78)
	fill.light_energy = 1.1
	fill.omni_range = 5.5
	fill.light_size = 1.2
	fill.light_specular = 0.35
	return fill
