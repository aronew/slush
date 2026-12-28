class_name RunClock
extends RefCounted
## Times a run from the gate to the finish and remembers the best ones.

enum State { READY, RIDING, DONE, OFF }

const FILE := "user://best_runs.cfg"

## How far down the hill the clock starts and stops.
var from := 0.0
var to := INF
## Off in tests, which must not overwrite anybody's best run.
var saves := true

var state := State.READY
var time := 0.0
var style := 0
var best_time := INF
var best_style := 0
var beat_time := false
var beat_style := false

var _place := ""


func _init(place: String, start: float, finish: float) -> void:
	_place = place
	from = start
	to = finish
	var file := ConfigFile.new()
	if file.load(FILE) == OK:
		best_time = file.get_value(_place, "time", INF)
		best_style = file.get_value(_place, "style", 0)


## Back at the gate.
func reset() -> void:
	state = State.READY
	time = 0.0
	style = 0
	beat_time = false
	beat_style = false


## Practising from a marker is not a run.
func call_off() -> void:
	if state != State.DONE:
		state = State.OFF


## Returns true on the tick the finish line is crossed.
func tick(dt: float, down: float, points: int) -> bool:
	if state == State.READY and down > from:
		state = State.RIDING
	if state != State.RIDING:
		return false
	time += dt
	style = points
	if down < to:
		return false
	state = State.DONE
	beat_time = time < best_time
	beat_style = style > best_style
	best_time = minf(best_time, time)
	best_style = maxi(best_style, style)
	if saves and (beat_time or beat_style):
		var file := ConfigFile.new()
		file.load(FILE)
		file.set_value(_place, "time", best_time)
		file.set_value(_place, "style", best_style)
		file.save(FILE)
	return true


static func as_text(seconds: float) -> String:
	if seconds == INF:
		return "-"
	var tenths := int(roundf(seconds * 10.0))
	return "%d:%02d.%d" % [tenths / 600, tenths / 10 % 60, tenths % 10]
