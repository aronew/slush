class_name Spring
extends RefCounted
## A spring-damped value. Low damping overshoots, which is what makes a stand-in
## body look like it has weight.

var value := Vector3.ZERO
var velocity := Vector3.ZERO
var stiffness := 120.0
var damping := 0.7


func _init(start := Vector3.ZERO, spring_stiffness := 120.0, damping_ratio := 0.7) -> void:
	value = start
	stiffness = spring_stiffness
	damping = damping_ratio


func toward(target: Vector3, dt: float) -> Vector3:
	# Small fixed steps keep it stable when the frame rate drops.
	var steps := clampi(ceili(dt / 0.008), 1, 12)
	var h := minf(dt, 0.1) / steps
	var drag := 2.0 * damping * sqrt(stiffness)
	for i in steps:
		velocity += ((target - value) * stiffness - velocity * drag) * h
		value += velocity * h
	return value


func snap(target: Vector3) -> void:
	value = target
	velocity = Vector3.ZERO
