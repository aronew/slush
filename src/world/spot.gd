@tool
class_name Spot
extends Node3D
## Somewhere to ride. The mountain, the village and the streets all answer these.

const SNOW_LAYER := 1
const WALL_LAYER := 2


## Where a run begins, facing the way to go.
func start_transform() -> Transform3D:
	return Transform3D.IDENTITY


## True once the rider has left the part that can be ridden.
func is_outside(_at: Vector3) -> bool:
	return false


## What the corner of the screen calls it.
func title() -> String:
	return ""


## How far down the run ends, or INF where you just ride about.
func finish_line() -> float:
	return INF


## Someone to ride it for show, or null.
func demo_rider(_board: BoardBody) -> RefCounted:
	return null


## Which way to face when getting up here, or zero for straight down the slope.
func way_out(_at: Vector3) -> Vector3:
	return Vector3.ZERO


## Draws the ground plan on the round map.
func fill_map(_map: MiniMap) -> void:
	pass
