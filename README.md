# SLUSH

A snowboard game with the weight of a skate game. Built in Godot 4.8.

This is step one: a grey-box slope for getting the ride to feel right before
any real art goes in. One slope to carve, one jump, one rail.

## Play it

1. Install [Godot 4.8](https://godotengine.org/download) (the standard build).
2. Open this folder as a project. The first open takes a moment to import.
3. Press F5. Plug in a gamepad first if you have one, since it is built for one.

| | Gamepad | Keyboard |
|---|---|---|
| Carve | Left stick left and right | A D |
| Tuck, or push off when slow | Left stick forward | W |
| Brake | Left stick back | S |
| Pop | Pull right stick back, flick it forward | Hold Space, let go |
| Pop with spin | Flick diagonally | Hold A or D as you let go |
| Nollie | Push right stick forward, flick it back | Up, then Down |
| Spin in the air | Left stick left and right | A D |
| Flip in the air | Right stick back or forward | Down or Up |
| Grab | LT or RT | Q or E |
| Pick the grab | Right stick while grabbing | Arrow keys while grabbing |
| Turn on a rail | Left stick | A D |
| Set the marker, go back to it | D-pad up, D-pad down | T, R |
| Next feel, previous feel | D-pad right, D-pad left | P |
| Back to the top | Back / View | Backspace |

Tab opens the tuning sliders, H shows the controls, G swaps regular and goofy.

The marker remembers your speed as well as your place. Set it on the way to the
jump and you can hit it again and again at the same pace.

Flips only work off real jumps, so crouching for a landing never throws you over.

## Tune the feel

Start by comparing the three built-in feels. Set the marker on the way to the
jump, ride it, press D-pad right to change feel, then D-pad down to ride the same
line again.

- **Balanced**: the default. Quick to answer, with some weight.
- **Playful**: snaps edge to edge, bigger pop, faster spins, more help.
- **Heavy**: slow to roll over, long turns, less air, little help.

Once you move a slider, your own values join the list as **Yours**.

Every number that shapes the ride is in `src/ride/ride_tuning.gd`, with a note on
what it does. Press Tab in game to drag them live. Changed values turn coral.
Save writes `tuning/ride_tuning.tres`, which you can commit.

Good ones to start with:

- **Quick Steer**: how much of a turn starts at once, before the body leans over.
- **Edge Response**: how heavy it feels to roll from one edge to the other.
- **Carve Force**: how hard you can turn at speed.
- **Pop Max** and **Gravity**: how big and how floaty jumps are.
- **Landing Help** and **Rail Pull**: how much the game helps. 0 is none.

## Watch it ride itself

```bash
godot --path . -- --demo
```

## Tests

These ride the real board down the real slope with scripted sticks.

```bash
godot --headless --path . --script res://tests/test_ride.gd
```

Run `godot --headless --path . --import` once first on a fresh clone. The tests
use the default tuning, not your saved sliders.

## Where things are

| Path | What |
|---|---|
| `src/ride/board_body.gd` | The physics: snow, air, rail, crashing |
| `src/ride/ride_tuning.gd` | Every feel setting |
| `src/ride/trick_stick.gd` | Reads the flick of the right stick |
| `src/ride/rider_rig.gd` | The stand-in rider, posed by the physics |
| `src/ride/ride_camera.gd` | The camera |
| `src/ride/trick_tracker.gd` | Trick names and style points |
| `src/world/test_slope.gd` | The slope, jump and rail, as one height function |
| `tools/make_audio.py` | Makes the stand-in sounds |

The rider, trees and sounds are placeholders. Fonts are Barlow Condensed, under
the Open Font License in `fonts/OFL.txt`.
