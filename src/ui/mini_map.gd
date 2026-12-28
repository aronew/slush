class_name MiniMap
extends Control
## The round map from the mockups: dark ground, a coral line to follow, and the
## rider as a white arrow. The ground is drawn from the spot's own contours.

const RADIUS := 104.0
const CORAL := Color(0.96, 0.38, 0.26)
const BONE := Color(0.94, 0.92, 0.88)

@export var board: BoardBody
## Metres from the middle of the map to its edge.
@export var reach := 46.0

## Ground plan in metres, x right and y toward +Z.
var route := PackedVector2Array()
## Dark-to-light patches: [colour, polygon].
var patches: Array = []

var _at := Vector2.ZERO
var _heading := 0.0
var _bold: Font = preload("res://fonts/BarlowCondensed-BoldItalic.woff2")


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	custom_minimum_size = Vector2.ONE * RADIUS * 2.0
	set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	offset_left = -RADIUS * 2.0 - 52.0
	offset_right = -52.0
	offset_top = -RADIUS * 2.0 - 48.0
	offset_bottom = -48.0


func look_at_place(at: Vector3, forward: Vector3) -> void:
	_at = Vector2(at.x, at.z)
	var flat := Vector2(forward.x, forward.z)
	if flat.length() > 0.2:
		_heading = flat.angle() + PI * 0.5
	queue_redraw()


func _process(_dt: float) -> void:
	if board:
		look_at_place(board.global_position, board.velocity if board.speed() > 1.0 else -board.facing.z)


func _to_map(p: Vector2) -> Vector2:
	return Vector2.ONE * RADIUS + (p - _at) * RADIUS / reach


func _draw() -> void:
	var middle := Vector2.ONE * RADIUS
	draw_circle(middle + Vector2(0, 3), RADIUS + 3.0, Color(0.03, 0.03, 0.04, 0.30), true, -1.0, true)
	draw_circle(middle, RADIUS, Color(0.105, 0.11, 0.115, 0.90), true, -1.0, true)
	var disc := PackedVector2Array()
	for i in 64:
		disc.append(middle + Vector2.from_angle(TAU * i / 64.0) * (RADIUS - 1.0))
	for patch: Array in patches:
		var shape := PackedVector2Array()
		for p: Vector2 in patch[1]:
			shape.append(_to_map(p))
		for piece in Geometry2D.intersect_polygons(shape, disc):
			if piece.size() > 2:
				draw_colored_polygon(piece, patch[0])
	if route.size() > 1:
		var line := PackedVector2Array()
		for p in route:
			line.append(_to_map(p))
		for piece in Geometry2D.intersect_polyline_with_polygon(line, disc):
			draw_polyline(piece, CORAL, 6.0, true)
	draw_arc(middle, RADIUS, 0.0, TAU, 96, Color(BONE, 0.85), 2.5, true)
	draw_string(_bold, middle + Vector2(-7, 28 - RADIUS), "N", HORIZONTAL_ALIGNMENT_LEFT, -1, 24, BONE)
	draw_set_transform(middle, _heading)
	draw_colored_polygon(PackedVector2Array([Vector2(0, -19), Vector2(13, 14), Vector2(0, 7), Vector2(-13, 14)]), BONE)
	draw_set_transform(Vector2.ZERO)
