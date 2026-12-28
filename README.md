# SLUSH

A snowboard game with the weight of a skate game. Built in Godot 4.8.

Pick where to ride when it starts:

- **Urban**, Downtown: nine steep city blocks at dusk, from the gate at the top to a
  finish arch in the square. A run takes about a minute, on the clock.
- **Village**, Northline: a short hill, a ramp onto the stair rail, the
  stairs themselves, a concrete ledge, and a warm-up rail on the hill.
- **Mountain**, Backcountry: a long open slope to carve, one big jump, one long rail.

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
| Back to the start screen | Start / Menu | Esc |

Tab opens the tuning sliders, H shows the controls, G swaps regular and goofy.

On a touch screen the left thumb carves and spins. Hold POP and let go to jump, hold
GRAB in the air and slide to pick which. AGAIN and PLACES are at the top.

The marker remembers your speed as well as your place. Set it on the way to the
jump and you can hit it again and again at the same pace.

### Down the city

The middle of the street is the fast line: point it and tuck. The trick line leaves it
and comes back again and again. On the way down there are stair sets with handrails and
hubbas, loading docks with a kicker, a plaza with benches, two roofs with a gap between
them, an alley behind the shops, buried cars you can slide, roadworks with a snowplough
to jump, a rail down the middle, and one big last jump into the crowd.

The clock starts when you leave the gate and stops under the finish arch. Your best time
and best style are kept on your computer. Going back to a marker turns the run into
practice, so the clock goes away until you start again from the top.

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
godot --path . res://scenes/streets.tscn -- --demo
```

Use `res://scenes/main.tscn` instead for the mountain.

## Tests

The first three ride the real board with scripted sticks: on the mountain, in the
village and through the start screen, and down the city by every line and every rail.
The fourth puts the rider in every pose the
ride can ask for, and checks that hands reach the board and no joint comes apart.

```bash
godot --headless --path . --script res://tests/test_ride.gd
```

```bash
godot --headless --path . --script res://tests/test_places.gd
```

```bash
godot --headless --path . --script res://tests/test_downtown.gd
```

```bash
godot --headless --path . --script res://tests/test_rider.gd
```

Run `godot --headless --path . --import` once first on a fresh clone. The tests
use the default tuning, not your saved sliders.

## Where things are

| Path | What |
|---|---|
| `src/ride/board_body.gd` | The physics: snow, air, rail, crashing |
| `src/ride/ride_tuning.gd` | Every feel setting |
| `src/ride/trick_stick.gd` | Reads the flick of the right stick |
| `src/ride/rider_rig.gd` | The rider: every bone and cloth fold, posed by the physics each frame |
| `src/ride/ride_camera.gd` | The camera |
| `src/ride/trick_tracker.gd` | Trick names and style points |
| `src/run_clock.gd` | Times a run and keeps the best ones |
| `src/ui/start_screen.gd` | Urban, Village or Mountain |
| `src/ui/touch_controls.gd` | Thumb controls, shown once a screen is touched |
| `src/lite.gd` | Keeps the browser version smooth. Does nothing in the desktop game |
| `src/world/spot.gd` | What every place to ride has to answer |
| `src/world/downtown.gd` | The city as it is ridden: street, stairs, docks, roofs, rails, cars. The tables at the top are the layout |
| `src/world/downtown_dressing.gd` | The city as it is seen: buildings, shops, signs, lamps, people, sky |
| `src/dev/line_rider.gd` | Rides a written-down line, for the demo and the tests |
| `src/world/northline.gd` | The village: run-in, ramp, rails, walls |
| `src/world/test_slope.gd` | The mountain: slope, jump and rail, as one height function |
| `src/world/look_kit.gd` | Every material, by name |
| `src/world/hero_shot.gd` | The mockup's top picture, with the rider from the game |
| `art/look/dusk.tres` | The light and sky the places share |
| `tools/look/` | Blender scripts that build the models |
| `tools/make_audio.py` | Makes the stand-in sounds |

## Rebuild the models

The models in `art/models` come from Python scripts that drive Blender. You only
need this to change them. Use a Python environment with `bpy`, `numpy`, `scipy`,
`scikit-image`, `trimesh`, `pillow` and `fonttools`.

```bash
python tools/look/make_set.py .
```

```bash
python tools/look/make_village.py .
```

```bash
python tools/look/make_street.py .
```

```bash
python tools/look/make_signs.py .
```

```bash
python tools/look/make_player.py .
```

`make_player.py` is the rider. It cuts the jacket and trousers, lets them settle on the
body in five poses with Blender's cloth simulation, and saves the folds as shapes the
game blends between. It takes a minute or two. Body measurements live in both
`tools/look/rider_pose.py` and `src/ride/rider_rig.gd`; `test_rider.gd` fails if they
stop matching.

`make_street.py` is the city: walls, windows, shop fronts, cars, lamps and people, as
about sixty pieces the game puts together into buildings. `make_signs.py` paints the shop
signs, posters and billboards; add a shop by adding a line to its lists.

`make_paint.py` makes the Northline sign, tag, banner, board graphic and jacket print. `make_terrain.py` and
`make_tree_cards.py` also need their source data, which is too big to keep here: the
elevation tiles and the fir model listed in `art/CREDITS.md`.

The model scripts also save `.blend` files in `art/blender`, to open and edit by hand.

## Build the browser version

`tools/web/build.py` makes a smaller copy of the game for a web page and leaves this
project alone. It needs Python with `bpy`, `numpy` and `Pillow`, and Godot's 4.8 export
templates. Give it the project, Godot, and a new empty folder to work in.

```bash
python tools/web/build.py . /path/to/godot /path/to/empty/folder
```

The page lands in `export/web`. It needs a web server, since a browser will not load it
from disk.

A browser only runs Godot's simpler renderer. So this version has smaller pictures,
fewer trees, plainer light and shorter shadows, and it lowers its own sharpness, then
its shadows, when frames come slowly. Judge the look in the desktop game.

## Before you export a build

Add `*.f32` to the export preset's non-resource include filter, or the far forest
will be missing.

The sounds are still placeholders. Art sources are listed in `art/CREDITS.md`.
