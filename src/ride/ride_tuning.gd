class_name RideTuning
extends Resource
## Every number that decides how the board feels, in one place.
##
## Press Tab in game to change these live, then Save to keep them. Units are
## metres, seconds and degrees.

## Feels to compare while riding. Each lists only what differs from the defaults.
const PRESETS := {
	"BALANCED": {},
	# Light and quick: snaps edge to edge, floats, spins fast, forgives.
	"PLAYFUL": {
		"gravity": 11.0, "edge_response": 15.0, "quick_steer": 0.6,
		"carve_radius": 5.5, "carve_force": 19.0, "turn_response": 26.0,
		"load_time": 0.3, "pop_min": 3.0, "pop_max": 5.3,
		"spin_speed": 500.0, "spin_accel": 1600.0, "spin_settle": 6.5,
		"landing_help": 34.0, "bail_yaw": 70.0,
		"catch_radius": 0.6, "rail_pull": 14.0, "rail_pull_range": 1.2,
	},
	# Weight first: slow to roll over, long turns, fast falls, little help.
	"HEAVY": {
		"gravity": 13.5, "air_drag": 0.0068, "edge_response": 7.5, "quick_steer": 0.15,
		"carve_radius": 7.5, "turn_response": 12.0,
		"load_time": 0.45, "spin_speed": 380.0, "spin_accel": 850.0, "spin_settle": 3.5,
		"landing_help": 10.0, "bail_yaw": 54.0,
		"catch_radius": 0.4, "rail_pull": 7.0, "rail_pull_range": 0.8,
	},
}

@export_group("Speed")
## Pull of gravity. Above 9.8 makes the rider feel heavier and less floaty.
@export_range(6.0, 20.0, 0.1) var gravity := 12.0
## Drag of the base on snow. Higher is slower on gentle slopes.
@export_range(0.0, 0.15, 0.001) var glide_friction := 0.035
## Wind resistance. This is what sets top speed.
@export_range(0.001, 0.02, 0.0001) var air_drag := 0.006
## How much of the wind is left when tucked.
@export_range(0.2, 1.0, 0.01) var tuck_drag := 0.55
## Shove from pushing forward when nearly stopped.
@export_range(0.0, 10.0, 0.1) var push_accel := 4.0
@export_range(0.0, 10.0, 0.1) var push_max_speed := 5.0

@export_group("Carving")
## How quickly the rider rolls from edge to edge.
@export_range(2.0, 25.0, 0.1) var edge_response := 11.0
## Share of the stick that turns the board at once, before the body has rolled
## over. 0 is all body weight and slow to answer, 1 is instant and weightless.
@export_range(0.0, 1.0, 0.01) var quick_steer := 0.4
## Tightest turn the board can carve, at full lean.
@export_range(2.0, 20.0, 0.1) var carve_radius := 6.5
## Hardest cornering force. This limits turning at high speed.
@export_range(4.0, 40.0, 0.5) var carve_force := 17.0
## How fast the board answers a change of lean. Lower feels heavier.
@export_range(2.0, 40.0, 0.5) var turn_response := 20.0
## Foot-steering speed when moving slowly.
@export_range(0.0, 360.0, 1.0) var pivot_rate := 150.0
@export_range(1.0, 20.0, 0.1) var pivot_max_speed := 8.0
## Sideways hold when flat on the base.
@export_range(1.0, 40.0, 0.5) var grip_flat := 8.0
## Sideways hold on a hard edge. Below carve_force, hard turns wash out.
@export_range(1.0, 60.0, 0.5) var grip_edge := 24.0
## Speed lost to hard turns.
@export_range(0.0, 0.3, 0.005) var carve_scrub := 0.05
## How strongly the board swings back to point where it is going.
@export_range(0.0, 12.0, 0.1) var self_align := 3.0

@export_group("Braking")
@export_range(1.0, 25.0, 0.1) var brake_force := 9.5
@export_range(30.0, 90.0, 1.0) var skid_angle := 84.0
@export_range(2.0, 25.0, 0.1) var skid_response := 9.0
## Side-to-side control while sliding.
@export_range(0.0, 15.0, 0.1) var skid_steer := 5.0

@export_group("Pop")
## Time to reach a full crouch.
@export_range(0.05, 1.5, 0.01) var load_time := 0.38
@export_range(0.0, 8.0, 0.1) var pop_min := 2.7
@export_range(1.0, 12.0, 0.1) var pop_max := 4.9
## 0 pops straight up, 1 pops straight off the slope.
@export_range(0.0, 1.0, 0.01) var pop_off_slope := 0.45
## You can still pop this long after riding off a lip.
@export_range(0.0, 0.4, 0.01) var late_pop := 0.12
## A pop this long before touching down still counts.
@export_range(0.0, 0.4, 0.01) var early_pop := 0.14
## How hard the legs hold the board onto rolling ground.
@export_range(0.0, 40.0, 0.5) var leg_absorb := 7.0

@export_group("Air")
@export_range(90.0, 900.0, 5.0) var spin_speed := 430.0
@export_range(200.0, 4000.0, 10.0) var spin_accel := 1150.0
## How quickly a spin slows once you let go of the stick.
@export_range(0.0, 10.0, 0.1) var spin_settle := 4.5
## Spin given by flicking the stick diagonally.
@export_range(0.0, 600.0, 5.0) var pop_spin := 250.0
@export_range(90.0, 900.0, 5.0) var flip_speed := 370.0
@export_range(200.0, 4000.0, 10.0) var flip_accel := 1300.0
## Flips are ignored on hops shorter than this.
@export_range(0.0, 3.0, 0.05) var flip_min_air := 0.95
## How strongly the rider levels out for the landing.
@export_range(0.0, 15.0, 0.1) var level_out := 5.0
## Most the game will turn the board to save a landing, in degrees. 0 is off.
@export_range(0.0, 90.0, 1.0) var landing_help := 22.0
@export_range(0.0, 8.0, 0.1) var air_steer := 1.6

@export_group("Landing")
@export_range(0.0, 90.0, 1.0) var clean_yaw := 24.0
@export_range(0.0, 90.0, 1.0) var bail_yaw := 62.0
@export_range(0.0, 90.0, 1.0) var clean_tilt := 24.0
@export_range(0.0, 90.0, 1.0) var bail_tilt := 52.0
## Falling speed into the snow that turns a landing sketchy, then a bail.
@export_range(1.0, 30.0, 0.1) var hard_impact := 11.5
@export_range(1.0, 40.0, 0.1) var bail_impact := 16.5

@export_group("Rail")
## How close the board must pass to catch the rail.
@export_range(0.1, 2.0, 0.01) var catch_radius := 0.5
## Gentle pull toward a rail you are already lined up with. 0 is off.
@export_range(0.0, 30.0, 0.5) var rail_pull := 12.0
## A miss wider than this gets no help.
@export_range(0.0, 4.0, 0.05) var rail_pull_range := 1.0
@export_range(0.0, 0.3, 0.005) var rail_friction := 0.03
@export_range(60.0, 720.0, 5.0) var rail_spin := 300.0
## How firmly the board settles into a 50-50 or a boardslide.
@export_range(0.0, 200.0, 1.0) var rail_settle := 75.0

@export_group("Camera")
@export_range(1.5, 10.0, 0.05) var cam_distance := 2.9
@export_range(0.0, 4.0, 0.05) var cam_height := 0.60
@export_range(40.0, 100.0, 0.5) var cam_fov := 62.0
## Extra field of view at top speed.
@export_range(0.0, 50.0, 0.5) var cam_fov_speed := 16.0
@export_range(0.5, 20.0, 0.1) var cam_turn := 5.0
@export_range(0.0, 12.0, 0.1) var cam_roll := 3.5
@export_range(0.0, 2.0, 0.05) var cam_shake := 1.0


static func preset(title: String) -> RideTuning:
	var made := RideTuning.new()
	for property: String in PRESETS[title]:
		made.set(property, PRESETS[title][property])
	return made


## Every slider value, by name.
func values() -> Dictionary[String, float]:
	var all: Dictionary[String, float] = {}
	for p in get_property_list():
		if p.usage & PROPERTY_USAGE_SCRIPT_VARIABLE and p.type == TYPE_FLOAT:
			all[p.name] = get(p.name)
	return all


func matches(other: RideTuning) -> bool:
	var mine := values()
	for property in mine:
		if not is_equal_approx(mine[property], other.get(property)):
			return false
	return true
