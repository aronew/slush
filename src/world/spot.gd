@tool
class_name Spot
extends Node3D
## Somewhere to ride. The mountain and the village both answer these.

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


## Draws the ground plan on the round map.
func fill_map(_map: MiniMap) -> void:
	pass
