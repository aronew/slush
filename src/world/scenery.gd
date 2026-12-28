class_name Scenery
## The far country both places share: the peaks, their forest, and near firs.


## The peaks around the village, from real survey data.
static func add_mountains(to: Node3D, at := Vector3.ZERO) -> void:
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
	(model as Node3D).position = at
	to.add_child(model)


## Tens of thousands of firs, drawn in a handful of calls.
static func add_forest(to: Node3D, at := Vector3.ZERO) -> void:
	# Exported builds must include *.f32 (see README).
	var data := FileAccess.get_file_as_bytes("res://art/terrain/forest.f32").to_float32_array()
	if data.is_empty():
		return
	var look := ShaderMaterial.new()
	look.shader = preload("res://shaders/look/tree_card.gdshader")
	look.set_shader_parameter("cards", load("res://art/textures/fir_cards.png"))
	var many := MultiMesh.new()
	many.transform_format = MultiMesh.TRANSFORM_3D
	many.use_custom_data = true
	many.mesh = tree_mesh(look)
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
	forest.position = at
	to.add_child(forest)


## Big snowy firs close by. `picks` chooses one of the four trees for each.
static func firs(spots: Array[Transform3D], picks: PackedInt32Array, cards := 5) -> MultiMeshInstance3D:
	var look := ShaderMaterial.new()
	look.shader = preload("res://shaders/look/tree_card.gdshader")
	look.set_shader_parameter("cards", load("res://art/textures/fir_cards.png"))
	look.set_shader_parameter("tint", Color(1.25, 1.30, 1.35))
	var many := MultiMesh.new()
	many.transform_format = MultiMesh.TRANSFORM_3D
	many.use_custom_data = true
	many.mesh = tree_mesh(look, cards)
	many.instance_count = spots.size()
	for i in spots.size():
		many.set_instance_transform(i, spots[i])
		many.set_instance_custom_data(i, Color(picks[i], 0, 0, 0))
	var node := MultiMeshInstance3D.new()
	node.name = "Firs"
	node.multimesh = many
	return node


static func tree_mesh(look: Material, cards := 3) -> ArrayMesh:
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
