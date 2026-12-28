class_name Northline
extends Node3D
## The urban spot: Northline village at dusk, matched to the top of the mockup.
##
## The models are made by the scripts in tools/look and dressed here. The mockup's
## camera sits at (0, 1.4, 0) looking down -Z.

const SUN_TURN := 17.8
const SUN_HEIGHT := 10.0

@onready var sun: DirectionalLight3D = $Sun


func _ready() -> void:
	for path: String in ["res://art/models/stairs.glb", "res://art/models/village.glb"]:
		if ResourceLoader.exists(path):
			var model := (load(path) as PackedScene).instantiate()
			LookKit.dress(model)
			add_child(model)
	_add_mountains()
	_add_forest()
	_add_near_firs()
	_paint("res://art/textures/tag.png", Vector3(-2.2, 1.80, -4.72), Vector3(2.55, 1.0, 1.30), PI * 0.5, 0.86)
	_paint("res://art/textures/wall_name.png", Vector3(4.93, 1.66, -8.76), Vector3(2.75, 1.0, 1.1), -deg_to_rad(104.3), 0.9)
	var turn := deg_to_rad(SUN_TURN)
	var up := deg_to_rad(SUN_HEIGHT)
	sun.look_at_from_position(Vector3(sin(turn) * cos(up), sin(up), -cos(turn) * cos(up)) * 100.0, Vector3.ZERO)


## The ground plan the round map draws.
func fill_map(map: MiniMap) -> void:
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


func _add_mountains() -> void:
	var model := (load("res://art/terrain/mountains.glb") as PackedScene).instantiate()
	var rock := ShaderMaterial.new()
	rock.shader = preload("res://shaders/look/mountain.gdshader")
	rock.set_shader_parameter("rock_map", load("res://art/textures/concrete_color.jpg"))
	rock.set_shader_parameter("noise_map", load("res://art/textures/noise.png"))
	rock.set_shader_parameter("drift_map", load("res://art/textures/snow_drift_normal.jpg"))
	for node in model.find_children("*", "MeshInstance3D", true, false):
		var part := node as MeshInstance3D
		part.material_override = rock
		part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(model)


## Tens of thousands of firs, drawn in a handful of calls.
func _add_forest() -> void:
	var data := FileAccess.get_file_as_bytes("res://art/terrain/forest.f32").to_float32_array()
	var look := ShaderMaterial.new()
	look.shader = preload("res://shaders/look/tree_card.gdshader")
	look.set_shader_parameter("cards", load("res://art/textures/fir_cards.png"))
	var many := MultiMesh.new()
	many.transform_format = MultiMesh.TRANSFORM_3D
	many.use_custom_data = true
	many.mesh = _tree_mesh(look)
	var count := data.size() / 6
	many.instance_count = count
	for i in count:
		var k := i * 6
		var tall := data[k + 3]
		var b := Basis(Vector3.UP, data[k + 4]).scaled(Vector3(tall, tall, tall))
		many.set_instance_transform(i, Transform3D(b, Vector3(data[k], data[k + 1], data[k + 2])))
		many.set_instance_custom_data(i, Color(data[k + 5], 0, 0, 0))
	var forest := MultiMeshInstance3D.new()
	forest.name = "Forest"
	forest.multimesh = many
	forest.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(forest)


## The big snowy firs just behind the left wall: x, z, height, turn, which card.
const NEAR_FIRS := [
	[-5.4, -15.0, 15.5, 0.3, 0], [-7.8, -19.0, 14.0, 1.1, 2], [-6.4, -30.0, 11.0, 0.7, 1], [-4.6, -37.0, 9.5, 0.2, 3],
	[-8.8, -41.0, 11.5, 1.4, 0], [-5.8, -48.0, 9.0, 0.9, 2], [-11.5, -34.0, 13.0, 0.5, 1], [-3.4, -58.0, 8.5, 0.0, 1],
	[-13.0, -52.0, 12.0, 1.0, 3], [-9.4, -64.0, 11.0, 0.4, 0], [30.0, -58.0, 14.0, 0.6, 2], [36.0, -50.0, 15.0, 0.1, 0],
]


func _add_near_firs() -> void:
	var look := ShaderMaterial.new()
	look.shader = preload("res://shaders/look/tree_card.gdshader")
	look.set_shader_parameter("cards", load("res://art/textures/fir_cards.png"))
	look.set_shader_parameter("tint", Color(1.25, 1.30, 1.35))
	var many := MultiMesh.new()
	many.transform_format = MultiMesh.TRANSFORM_3D
	many.use_custom_data = true
	many.mesh = _tree_mesh(look, 5)
	many.instance_count = NEAR_FIRS.size()
	for i in NEAR_FIRS.size():
		var t: Array = NEAR_FIRS[i]
		var b := Basis(Vector3.UP, t[3]).scaled(Vector3.ONE * float(t[2]))
		many.set_instance_transform(i, Transform3D(b, Vector3(t[0], 0.6, t[1])))
		many.set_instance_custom_data(i, Color(t[4], 0, 0, 0))
	var firs := MultiMeshInstance3D.new()
	firs.name = "NearFirs"
	firs.multimesh = many
	add_child(firs)


static func _tree_mesh(look: Material, cards := 3) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for k in cards:
		var d := Vector3(cos(k * PI / cards), 0, sin(k * PI / cards)) * 0.25
		for c: Array in [[-1, 0], [1, 0], [1, 1], [-1, 0], [1, 1], [-1, 1]]:
			st.set_uv(Vector2(c[0] * 0.5 + 0.5, 1.0 - c[1]))
			st.set_normal(Vector3.UP)
			st.add_vertex(d * c[0] + Vector3(0, c[1], 0))
	st.set_material(look)
	return st.commit()
