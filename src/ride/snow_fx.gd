class_name SnowFx
extends Node3D
## The track carved into the snow, the spray off the edge, and rail sparks.

@export var board: BoardBody

const POINT_GAP := 0.22
const CHUNK_POINTS := 48
const MAX_CHUNKS := 26

var _track_material := ShaderMaterial.new()
var _chunks: Array[MeshInstance3D] = []
var _rows: Array[Dictionary] = []
var _last := Vector3.INF
var _was_down := false
var _spray := GPUParticles3D.new()
var _spray_push := ParticleProcessMaterial.new()
var _burst := GPUParticles3D.new()
var _sparks := GPUParticles3D.new()


func _ready() -> void:
	_track_material.shader = preload("res://shaders/track.gdshader")
	_make_spray()
	_make_burst()
	_make_sparks()
	board.teleported.connect(_break_track)
	board.landed.connect(_on_landed)


func _process(_dt: float) -> void:
	var t := board.drawn_transform()
	var down := board.mode == BoardBody.Mode.GROUND or board.mode == BoardBody.Mode.BAIL
	_update_track(t, down)
	_update_spray(t, down)
	_sparks.emitting = board.mode == BoardBody.Mode.GRIND and absf(board.rail_speed) > 3.0
	_sparks.global_position = t.origin


# --- Track ------------------------------------------------------------------

func _update_track(t: Transform3D, down: bool) -> void:
	if not down:
		if _was_down:
			_break_track()
		return
	if not _was_down or _last == Vector3.INF:
		_start_chunk()
	_was_down = true
	if _last != Vector3.INF and _last.distance_to(t.origin) < POINT_GAP:
		return
	var v := board.velocity
	if v.length() < 0.3:
		return
	var n := board.ground_normal
	var going := v.slide(n).normalized()
	var across := going.cross(n).normalized()
	# On edge it is a thin line. Sideways, it is as wide as the board is long.
	var sideways := absf(board.nose().dot(across))
	var flat_width := lerpf(0.26, 0.09, minf(1.0, absf(board.edge) * 1.3))
	var width := maxf(flat_width, sideways * 1.45)
	var press := clampf(absf(board.side_force) / 16.0, 0.0, 1.0)
	var shift := across * board.edge * 0.08
	_rows.append({
		"at": t.origin + n * 0.014 + shift, "across": across * width * 0.5, "up": n,
		"press": lerpf(0.25, 1.0, press),
	})
	_last = t.origin
	_rebuild_chunk()
	if _rows.size() >= CHUNK_POINTS:
		var carry: Dictionary = _rows[-1]
		_start_chunk()
		_rows.append(carry)


func _break_track() -> void:
	_was_down = false
	_last = Vector3.INF


func _start_chunk() -> void:
	_rows.clear()
	var node: MeshInstance3D
	if _chunks.size() >= MAX_CHUNKS:
		node = _chunks.pop_front()
		node.mesh = ArrayMesh.new()
	else:
		node = MeshInstance3D.new()
		node.mesh = ArrayMesh.new()
		node.material_override = _track_material
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		node.top_level = true
		add_child(node)
	_chunks.append(node)


func _rebuild_chunk() -> void:
	if _rows.size() < 2:
		return
	var points := PackedVector3Array()
	var normals := PackedVector3Array()
	var colours := PackedColorArray()
	var uvs := PackedVector2Array()
	for i in _rows.size():
		var row := _rows[i]
		for s: float in [-1.0, 1.0]:
			points.append(row.at + row.across * s)
			normals.append(row.up)
			colours.append(Color(row.press, 0.0, 0.0))
			uvs.append(Vector2(s * 0.5 + 0.5, i))
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = points
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_COLOR] = colours
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	var mesh := _chunks[-1].mesh as ArrayMesh
	mesh.clear_surfaces()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLE_STRIP, arrays)


# --- Particles --------------------------------------------------------------

func _update_spray(t: Transform3D, down: bool) -> void:
	var v := board.velocity
	var pace := clampf(v.length() / 16.0, 0.0, 1.0)
	var bite := clampf(absf(board.side_force) / 14.0, 0.0, 1.3)
	var amount := pace * pow(bite, 1.1) * 1.15 + (0.05 * pace)
	if board.mode == BoardBody.Mode.BAIL:
		amount = pace * 1.2
		bite = 1.0
	_spray.emitting = down and amount > 0.02
	_spray.amount_ratio = clampf(amount, 0.0, 1.0)
	if not _spray.emitting:
		return
	var n := board.ground_normal
	# The snow pushes the board one way, so the spray goes the other.
	var out := -t.basis.x * signf(board.side_force) if absf(board.side_force) > 0.5 else Vector3.ZERO
	var edge_at := out * BoardBody.HALF_WIDTH
	_spray.global_transform = Transform3D(Basis.looking_at(-t.basis.z, n), t.origin + edge_at + n * 0.03)
	var fling := (out * lerpf(1.2, 4.6, bite) + n * lerpf(0.8, 2.8, bite)) * pace + v * 0.42
	_spray_push.direction = _spray.global_basis.inverse() * fling.normalized()
	_spray_push.initial_velocity_min = fling.length() * 0.55
	_spray_push.initial_velocity_max = fling.length() * 1.15


func _on_landed(report: BoardBody.Landing) -> void:
	if report.air_time < 0.3:
		return
	var push := _burst.process_material as ParticleProcessMaterial
	var hit := clampf(report.impact / 9.0, 0.25, 1.3)
	_burst.global_transform = Transform3D(Basis.IDENTITY, board.global_position + Vector3.UP * 0.05)
	push.direction = (board.velocity * 0.4 + Vector3.UP * 3.0).normalized()
	push.initial_velocity_min = 1.0 + hit * 1.5
	push.initial_velocity_max = 3.0 + hit * 5.0 + board.velocity.length() * 0.2
	_burst.amount_ratio = clampf(hit, 0.3, 1.0)
	_burst.restart()


func _make_spray() -> void:
	_spray.amount = 1400
	_spray.lifetime = 1.05
	_spray.randomness = 0.5
	_spray.local_coords = false
	_spray.fixed_fps = 0
	_spray.interpolate = true
	_spray.visibility_aabb = AABB(Vector3(-15, -10, -15), Vector3(30, 25, 30))
	_spray_push.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	_spray_push.emission_box_extents = Vector3(0.05, 0.01, 0.62)
	_setup_snow(_spray, _spray_push, 20.0, 0.075)
	add_child(_spray)


func _make_burst() -> void:
	_burst.amount = 420
	_burst.lifetime = 1.1
	_burst.one_shot = true
	_burst.explosiveness = 0.96
	_burst.emitting = false
	_burst.local_coords = false
	_burst.visibility_aabb = AABB(Vector3(-12, -8, -12), Vector3(24, 20, 24))
	var push := ParticleProcessMaterial.new()
	push.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	push.emission_box_extents = Vector3(0.35, 0.03, 0.6)
	_setup_snow(_burst, push, 62.0, 0.075)
	add_child(_burst)


func _setup_snow(node: GPUParticles3D, push: ParticleProcessMaterial, spread: float, size: float) -> void:
	push.spread = spread
	push.gravity = Vector3(0.0, -6.5, 0.0)
	push.damping_min = 1.0
	push.damping_max = 3.2
	push.scale_min = 0.25
	push.scale_max = 1.5
	var grow := Curve.new()
	grow.add_point(Vector2(0.0, 0.45))
	grow.add_point(Vector2(0.25, 1.0))
	grow.add_point(Vector2(1.0, 0.5))
	var grow_texture := CurveTexture.new()
	grow_texture.curve = grow
	push.scale_curve = grow_texture
	var fade := Gradient.new()
	fade.colors = PackedColorArray([Color(1, 1, 1, 0.85), Color(1, 1, 1, 0.55), Color(1, 1, 1, 0.0)])
	fade.offsets = PackedFloat32Array([0.0, 0.45, 1.0])
	var fade_texture := GradientTexture1D.new()
	fade_texture.gradient = fade
	push.color_ramp = fade_texture
	node.process_material = push
	var quad := QuadMesh.new()
	quad.size = Vector2.ONE * size
	var look := ShaderMaterial.new()
	look.shader = preload("res://shaders/spray.gdshader")
	quad.material = look
	node.draw_pass_1 = quad
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


func _make_sparks() -> void:
	_sparks.amount = 40
	_sparks.lifetime = 0.35
	_sparks.local_coords = false
	_sparks.emitting = false
	_sparks.visibility_aabb = AABB(Vector3(-6, -6, -6), Vector3(12, 12, 12))
	var push := ParticleProcessMaterial.new()
	push.direction = Vector3(0.0, 0.5, 1.0)
	push.spread = 38.0
	push.initial_velocity_min = 1.0
	push.initial_velocity_max = 4.5
	push.gravity = Vector3(0.0, -9.0, 0.0)
	push.scale_min = 0.4
	_sparks.process_material = push
	var quad := QuadMesh.new()
	quad.size = Vector2(0.010, 0.05)
	var glow := StandardMaterial3D.new()
	glow.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	glow.albedo_color = Color(1.0, 0.62, 0.30)
	glow.emission_enabled = true
	glow.emission = Color(1.0, 0.45, 0.15)
	glow.emission_energy_multiplier = 3.0
	glow.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	quad.material = glow
	_sparks.draw_pass_1 = quad
	add_child(_sparks)
