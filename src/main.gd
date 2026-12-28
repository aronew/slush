class_name RideMain
extends Node3D
## Ties a ride together, on the mountain or in the village: ticks the board, keeps
## the session marker, and stands the rider back up.
##
## Run with "-- --demo" to watch it ride itself.

const GET_UP_AFTER := 2.8
const START_SCREEN := "res://scenes/start.tscn"

## The mountain run, when that is what is being ridden.
@onready var slope: TestSlope = get_node_or_null("TestSlope")
@onready var spot: Spot = $TestSlope if slope else $Northline
@onready var board: BoardBody = $Board
@onready var rig: RiderRig = $Rig
@onready var tricks: TrickTracker = $Tricks
@onready var input: PlayerInput = $PlayerInput
@onready var hud: Hud = $Ui/Hud
@onready var panel: TuningPanel = $Ui/TuningPanel
@onready var map: MiniMap = $Ui/MiniMap

var demo: DemoRider
var _marker := Transform3D.IDENTITY
var _marker_velocity := Vector3.ZERO


func _enter_tree() -> void:
	# Before the children are ready, so the sliders start on the saved values.
	($Board as BoardBody).tuning = TuningPanel.load_tuning()


func _ready() -> void:
	input.marker_set_pressed.connect(set_marker)
	input.marker_return_pressed.connect(return_to_marker)
	input.restart_pressed.connect(restart)
	input.preset_pressed.connect(panel.step_preset)
	input.leave_pressed.connect(leave)
	panel.noted.connect(hud.note)
	hud.place = spot.title()
	spot.fill_map(map)
	restart()
	if "--demo" in OS.get_cmdline_user_args():
		start_demo()


func _physics_process(dt: float) -> void:
	if demo:
		demo.ride(dt)
	else:
		input.read_into(board.intent)
	board.tick(dt)
	if board.mode == BoardBody.Mode.BAIL:
		var asked := board.stick.popped or board.stick.loading
		var stopped := board.speed() < 0.8 and board.bail_time > 0.9
		if board.bail_time > GET_UP_AFTER or stopped or (asked and board.bail_time > 0.5):
			board.stand_up()
	if spot.is_outside(board.global_position):
		restart()


func _unhandled_key_input(event: InputEvent) -> void:
	var key := event as InputEventKey
	if not key.pressed or key.echo:
		return
	match key.keycode:
		KEY_TAB:
			panel.toggle()
		KEY_H:
			hud.toggle_controls()
		KEY_G:
			board.goofy = not board.goofy
			hud.note("GOOFY" if board.goofy else "REGULAR")


## Back to choosing where to ride.
func leave() -> void:
	get_tree().change_scene_to_file(START_SCREEN)


func start_demo() -> void:
	if not slope:
		return
	demo = DemoRider.new(board, slope)
	input.enabled = false
	hud.show_controls = false


## Back to the top, with the marker there too.
func restart() -> void:
	board.place(spot.start_transform())
	_marker = spot.start_transform()
	_marker_velocity = Vector3.ZERO


## Remembers speed as well as place, so a jump can be hit the same way again.
func set_marker() -> void:
	if board.mode != BoardBody.Mode.GROUND:
		hud.note("SET THE MARKER ON SNOW")
		return
	_marker = Transform3D(board.facing, board.global_position)
	_marker_velocity = board.velocity
	hud.note("MARKER SET")


func return_to_marker() -> void:
	board.place(_marker, _marker_velocity)
