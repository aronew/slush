class_name LineRider
extends RefCounted
## Rides a written-down line by pushing the same sticks a player would. Used for
## the demo, for filming, and to prove in the tests that every line can be done.

var board: BoardBody
## Where to be: x (right) by y (distance down), in order.
var path := PackedVector2Array()
## From where to where to hold the crouch. The pop comes at the end of each.
var pops := PackedVector2Array()
## What to do off the snow, as [from, to, what, how much]. "spin" takes degrees,
## counterclockwise above zero. "slide" turns across a rail by that many degrees
## and back before its end. "grab_left" and "grab_right" hold a hand down.
var tricks: Array = []


func _init(for_board: BoardBody) -> void:
	board = for_board


func distance() -> float:
	return -board.global_position.z


func x_at(d: float) -> float:
	if path.is_empty():
		return board.global_position.x
	for i in path.size() - 1:
		if d < path[i + 1].y:
			return lerpf(path[i].x, path[i + 1].x, smoothstep(path[i].y, path[i + 1].y, d))
	return path[-1].x


func ride(_dt: float) -> void:
	var i := board.intent
	i.steer = Vector2.ZERO
	i.trick = Vector2.ZERO
	i.pop_button = false
	i.grab_left = false
	i.grab_right = false
	var d := distance()
	for p in pops:
		i.pop_button = i.pop_button or (d > p.x and d < p.y)
	if board.mode == BoardBody.Mode.GROUND:
		if board.speed() > 1.0:
			var ahead := clampf(board.speed() * 0.45, 3.0, 9.0)
			var v := Vector3(board.velocity.x, 0.0, board.velocity.z)
			var to := Vector3(x_at(d + ahead) - board.global_position.x, 0.0, -ahead)
			i.steer.x = clampf(-v.signed_angle_to(to, Vector3.UP) * 2.3, -1.0, 1.0)
		return
	for t: Array in tricks:
		if d < t[0] or d > t[1]:
			continue
		match t[2]:
			"spin":
				if board.mode == BoardBody.Mode.AIR and absf(board.spin_total) < absf(t[3]) - 72.0:
					i.steer.x = -signf(t[3])
			"slide":
				if board.mode == BoardBody.Mode.GRIND:
					var left := (-board.rail.sample(board.rail.length).z - d) / maxf(board.speed(), 1.0)
					var want: float = t[3] if left > 0.45 else 0.0
					i.steer.x = clampf((board.rail_angle() - want) / 25.0, -1.0, 1.0)
			"grab_left":
				i.grab_left = true
			"grab_right":
				i.grab_right = true
