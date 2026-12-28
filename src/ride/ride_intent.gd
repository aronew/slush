class_name RideIntent
extends RefCounted
## What the player wants this tick. The gamepad, the keyboard, the demo and the
## tests all fill in one of these, so they all ride the same board.

## Left stick. x: -1 left, 1 right. y: -1 forward (tuck), 1 back (brake).
var steer := Vector2.ZERO
## Right stick. Pull back (y = 1) to crouch, flick forward (y = -1) to pop.
var trick := Vector2.ZERO
## Hold to crouch, let go to pop. The keyboard way to do the flick.
var pop_button := false
var grab_left := false
var grab_right := false
