@tool
class_name Rail
extends Node3D
## A grindable rail: a line through space plus simple round-bar geometry.

const GROUP := &"rails"

## Top of the rail, start to finish, in local space.
@export var points: PackedVector3Array = PackedVector3Array():
	set(value):
		points = value
		if is_inside_tree():
			rebuild()
@export var bar_radius := 0.045
@export var post_spacing := 3.2
@export var post_length := 1.2
@export var material: Material
## Off when a model already shows the rail and this only makes it grindable.
@export var drawn := true

var length := 0.0
var _curve := Curve3D.new()


class Contact:
	var rail: Rail
	var offset := 0.0
	var point := Vector3.ZERO
	var tangent := Vector3.FORWARD
	## False when the closest point is one of the two ends.
	var inside := false


func _ready() -> void:
	add_to_group(GROUP)
	rebuild()


func rebuild() -> void:
	for child in get_children():
		child.free()
	_curve = Curve3D.new()
	_curve.bake_interval = 0.1
	for p in points:
		_curve.add_point(p)
	length = _curve.get_baked_length()
	if points.size() < 2:
		return
	for i in points.size() - 1:
		_add_bar(points[i], points[i + 1])
	if not drawn:
		return
	var posts := maxi(2, int(length / post_spacing) + 1)
	for i in posts:
		var inset := 0.35
		var at := lerpf(inset, length - inset, float(i) / float(posts - 1))
		_add_post(_curve.sample_baked(at))


func sample(offset: float) -> Vector3:
	return global_transform * _curve.sample_baked(clampf(offset, 0.0, length))


func tangent_at(offset: float) -> Vector3:
	var a := sample(offset - 0.15)
	var b := sample(offset + 0.15)
	return (b - a).normalized()


func closest(world_point: Vector3) -> Contact:
	var c := Contact.new()
	c.rail = self
	c.offset = _curve.get_closest_offset(global_transform.affine_inverse() * world_point)
	c.point = sample(c.offset)
	c.tangent = tangent_at(c.offset)
	c.inside = c.offset > 0.02 and c.offset < length - 0.02
	return c


func _add_bar(a: Vector3, b: Vector3) -> void:
	var span := b - a
	var frame := Transform3D(Basis.looking_at(span.normalized(), Vector3.UP), (a + b) * 0.5)
	if drawn:
		var mesh := CylinderMesh.new()
		mesh.top_radius = bar_radius
		mesh.bottom_radius = bar_radius
		mesh.height = span.length() + bar_radius
		mesh.radial_segments = 16
		var bar := MeshInstance3D.new()
		bar.mesh = mesh
		bar.material_override = material
		bar.transform = frame * Transform3D(Basis(Vector3.RIGHT, PI * 0.5), Vector3.DOWN * bar_radius)
		add_child(bar)

	# Riding into the side of the rail should hurt, so it blocks the body.
	var body := StaticBody3D.new()
	body.collision_layer = 2
	body.collision_mask = 0
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(bar_radius * 2.0, 0.3, span.length())
	shape.shape = box
	body.add_child(shape)
	body.transform = frame * Transform3D(Basis.IDENTITY, Vector3.DOWN * 0.15)
	add_child(body)


func _add_post(top: Vector3) -> void:
	var mesh := CylinderMesh.new()
	mesh.top_radius = bar_radius * 0.8
	mesh.bottom_radius = bar_radius * 0.8
	mesh.height = post_length
	mesh.radial_segments = 12
	var post := MeshInstance3D.new()
	post.mesh = mesh
	post.material_override = material
	post.position = top + Vector3.DOWN * (post_length * 0.5 + bar_radius)
	add_child(post)
