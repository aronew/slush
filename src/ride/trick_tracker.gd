class_name TrickTracker
extends Node
## Watches the board and puts names and style points on what happened.

signal changed(text: String, points: int)
signal banked(text: String, points: int, verdict: String)
signal lost(reason: String)

## Hops shorter than this are just terrain.
const MIN_AIR := 0.4

@export var board: BoardBody
@export var rig: RiderRig

var total := 0

var _parts: PackedStringArray = []
var _points := 0
var _grab_time := {}
var _grind_names: PackedStringArray = []
var _grind_settle := 0.0
var _grind_candidate := ""
var _approach_side := 0.0
var _last_snow := Vector3.ZERO
var _nollie := false


func _ready() -> void:
	board.launched.connect(_on_launched)
	board.popped.connect(func(_c: float, side: float) -> void: _nollie = side < 0.0)
	board.grind_started.connect(_on_grind_started)
	board.grind_ended.connect(_on_grind_ended)
	board.landed.connect(_on_landed)
	board.bailed.connect(_on_bailed)
	board.teleported.connect(_clear)


func _physics_process(dt: float) -> void:
	match board.mode:
		BoardBody.Mode.GROUND:
			_last_snow = board.global_position
		BoardBody.Mode.AIR:
			if rig.grab != "":
				_grab_time[rig.grab] = _grab_time.get(rig.grab, 0.0) + dt
			if board.air_time > MIN_AIR:
				_show_live()
		BoardBody.Mode.GRIND:
			_track_grind(dt)


func _on_launched() -> void:
	_grab_time.clear()
	if board.popped_at_takeoff == false:
		_nollie = false


# --- Air --------------------------------------------------------------------

func _air_name() -> String:
	var words: PackedStringArray = []
	var spin := int(roundf(absf(board.spin_total) / 180.0)) * 180
	var flips := int(roundf(absf(board.flip_total) / 360.0))
	if flips > 0:
		if flips > 1:
			words.append("DOUBLE" if flips == 2 else "TRIPLE")
		words.append("WILDCAT" if board.flip_total > 0.0 else "TAMEDOG")
	if spin > 0:
		# Counterclockwise is frontside for a regular rider. Riding goofy or
		# switch each swap it over.
		var frontside := board.spin_total > 0.0
		if board.goofy:
			frontside = not frontside
		if board.switch_at_takeoff:
			frontside = not frontside
		if board.switch_at_takeoff:
			words.append("CAB" if frontside else "SW BS")
		else:
			words.append("FS" if frontside else "BS")
		words.append(str(spin))
	var best := ""
	var longest := 0.18
	for g: String in _grab_time:
		if _grab_time[g] > longest:
			longest = _grab_time[g]
			best = g
	if best != "":
		words.append(best)
	return " ".join(words)


func _air_points() -> int:
	var p := board.air_time * 60.0
	p += absf(board.spin_total) / 180.0 * 80.0
	p += absf(board.flip_total) / 360.0 * 260.0
	for g: String in _grab_time:
		p += minf(_grab_time[g], 1.5) * 120.0
	return int(p / 10.0) * 10


func _show_live() -> void:
	var name_now := _air_name()
	if name_now == "" and _parts.is_empty():
		return
	var all := _parts.duplicate()
	if name_now != "":
		all.append(name_now)
	changed.emit(" + ".join(all), _points + _air_points())


# --- Rail -------------------------------------------------------------------

func _on_grind_started(contact: Rail.Contact) -> void:
	if board.spin_total != 0.0 or not _grab_time.is_empty():
		var turned := int(roundf(absf(board.spin_total) / 180.0)) * 180
		if turned >= 180:
			_parts.append(_air_name() + " ON")
			_points += _air_points()
	var across := contact.tangent.cross(Vector3.UP).normalized()
	if board.velocity.dot(contact.tangent) < 0.0:
		across = -across
	_approach_side = (_last_snow - contact.point).dot(across)
	_grind_names.clear()
	_grind_candidate = ""
	_grind_settle = 0.0


func _track_grind(dt: float) -> void:
	var now := _grind_name()
	if now != _grind_candidate:
		_grind_candidate = now
		_grind_settle = 0.0
	_grind_settle += dt
	if _grind_settle > 0.10 and (_grind_names.is_empty() or _grind_names[-1] != now):
		_grind_names.append(now)
	if _grind_names.is_empty():
		return
	var all := _parts.duplicate()
	all.append(" TO ".join(_grind_names))
	changed.emit(" + ".join(all), _points + _grind_points())


func _grind_name() -> String:
	var angle := wrapf(board.rail_angle(), -180.0, 180.0)
	if absf(angle) < 40.0:
		return "50-50"
	if absf(angle) > 140.0:
		return "SWITCH 50-50"
	# Backside slides face where you are going, frontside ones face back.
	var going := board.velocity.normalized()
	var facing_ahead := board.chest().dot(going) > 0.0
	var word := "BS" if facing_ahead else "FS"
	# Coming from the side, a lipslide is when the tail crosses over first.
	if absf(_approach_side) > 0.9:
		var across := going.cross(Vector3.UP).normalized()
		var nose_side := signf(board.nose().dot(across))
		if nose_side == signf(_approach_side):
			return word + " LIPSLIDE"
	return word + " BOARDSLIDE"


func _grind_points() -> int:
	var each := 0
	for n in _grind_names:
		each += 60 if n.ends_with("50-50") else 140
	return int((each + board.grind_time * 110.0) / 10.0) * 10


func _on_grind_ended(_popped: bool) -> void:
	if _grind_names.is_empty():
		_grind_names.append(_grind_name())
	_points += _grind_points()
	_parts.append(" TO ".join(_grind_names))


# --- Endings ----------------------------------------------------------------

func _on_landed(report: BoardBody.Landing) -> void:
	if report.quality == BoardBody.Quality.BAIL:
		return
	var from_rail := not _parts.is_empty()
	var spin := int(roundf(absf(board.spin_total) / 180.0)) * 180
	if from_rail and spin >= 180:
		_parts.append("%d OUT" % spin)
		_points += _air_points()
	elif not from_rail and report.air_time >= MIN_AIR:
		var trick := _air_name()
		if trick == "":
			trick = "NOLLIE" if _nollie else ("OLLIE" if board.popped_at_takeoff else "AIR")
		_parts.append(trick)
		_points += _air_points()
	if _parts.is_empty():
		return
	var verdict := "CLEAN"
	if report.quality == BoardBody.Quality.SKETCHY:
		verdict = "SKETCHY"
		_points = int(_points * 0.5 / 10.0) * 10
	elif report.yaw_error < 8.0 and report.tilt < 10.0 and report.air_time > 0.6:
		verdict = "STOMPED"
		_points = int(_points * 1.25 / 10.0) * 10
	total += _points
	banked.emit(" + ".join(_parts), _points, verdict)
	_clear()


func _on_bailed(reason: String) -> void:
	_clear()
	lost.emit(reason)


func _clear() -> void:
	_parts.clear()
	_points = 0
	_grab_time.clear()
	_grind_names.clear()
