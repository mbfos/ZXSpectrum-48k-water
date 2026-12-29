# Water Tank

36 glass balls that slosh like water in a sliding tank, simulated live at a
steady 25 frames a second on a stock 48K ZX Spectrum.

A block of balls collapses in the tank. The tank then slides from side to side,
and the balls heap up against the wall that pushes them. After 426 updates, 17
seconds, it plays again. There is no input and no sound.

It began as the liquid scene of my-demo (commit 0ff6640): 80 drops that joined
into one flat body of cyan water, at 9.3 frames a second.

**Tested in emulation only.** Nothing here has been run on a real Spectrum.

## Build and run

```powershell
powershell -ExecutionPolicy Bypass -File build.ps1 -Run
```

This makes the tables, assembles, runs the tests, makes the tape and the
pictures, and opens the tape in Speccy. Leave out `-Run` to only build. In VS
Code, Ctrl+Shift+B does the same as the command above. The build stops at the
first error, warning or failed test.

| Output | What it is |
|---|---|
| `builds/water-tank.tap` | The program. 77 s to load at normal tape speed |
| `builds/water-tank.gif`, `.png` | Every update at its measured speed; a sheet of 16 |

It needs these tools, at the paths set at the top of `build.ps1`:

- sjasmplus 1.21.0
- Python 3.12 with SkoolKit 9.6
- a Python with Pillow (3.14 here)
- `bin2tap.exe`, which is in this folder
- Speccy, only for `-Run`

## How it works

- **Live:** 36 balls that push and drag on each other, gravity, the push of the
  moving tank, drawing.
- **Prepared:** force tables, ball-drawing code, the starting block, the path of
  the tank.
- **Method:** *Particle-based Viscoelastic Fluid Simulation*, simplified to visit
  each pair of balls once per update. Each ball uses its pressure from the update
  before. The paper's springs, which make a fluid elastic, are left out.
- **Balls, not water:** the paper's "near" push, which keeps particles apart, is
  much stronger here than for water, so that the balls touch and do not pile up
  on each other. The pressure from crowding does little: in the scene the balls
  never crowd past the density at which it would push.
- **The tank** moves like a weight on a spring, so the push on the balls follows
  its distance from the middle.
- **Drawing:** each ball is 12 pixels wide, with an outline, a highlight and a
  sparkle. Where two overlap, both show. Everything is white, so there is no
  colour clash.

An update sorts the balls by x, visits each close pair, moves the balls and draws
them into a buffer. It then waits for the start of a TV frame and copies the
buffer to the screen. The copy takes half a frame and starts ahead of the beam
that draws the picture, but the beam may pass it near the right-hand side.

## Speed

An update must fit in 2 TV frames, 139,776 T-states (T), for 25 a second. Measured
over 426 updates, with contended memory counted:

| Part of an update | Mean T | Share | In the slowest update |
|---|---|---|---|
| Push: look for neighbours | 11,574 | 9.7% | 21,357 |
| Push: work out a pair | 16,673 | 14.0% | 22,365 |
| Push: set up and end each ball | 5,137 | 4.3% | 5,137 |
| Move: along and down | 24,057 | 20.1% | 22,884 |
| Draw: the pixels of the balls | 22,163 | 18.6% | 22,286 |
| Draw: set up each ball | 5,042 | 4.2% | 5,042 |
| Copy to the screen, clear the buffer | 21,558 | 18.1% | 22,838 |
| Glass | 6,407 | 5.4% | 6,571 |
| Set up the copy, by column | 4,180 | 3.5% | 3,481 |
| Sort | 2,143 | 1.8% | 1,592 |
| Interrupt, main loop | 491 | 0.4% | 491 |
| **Whole update** | **119,424** | | **134,044** |
| **TV frames** | **1.71** | | **1.92** |

No picture was late. The number of balls was chosen by measuring, before the last
limits on speed and push were set:

| Balls | Mean frames | Slowest | Late pictures |
|---|---|---|---|
| 34 | 1.61 | 1.81 | 0 |
| **36** | **1.71** | **1.92** | **0** |
| 38 | 1.81 | 2.04 | 5 |
| 40 | 1.91 | 2.18 | 53 |

With a wider starting block, 38 would just fit (1.97), but with nothing to spare.

To measure the parts again after a build, use Python 3.12:

```powershell
& "$env:LOCALAPPDATA\Programs\Python\Python312\python.exe" tools/harness/profile_liquid.py builds/water-tank.bin builds/water-tank.sym 426
```

## Memory

| Address | Use | Bytes |
|---|---|---|
| 4000-5AFF | Screen | 6,912 |
| 5B00-7FFF | Free but slow (contended) | 9,472 |
| 8000-8796 | Code | 1,943 |
| 8797-87DE | Where the balls start | 72 |
| 87DF-8B78 | Code that draws a ball, for 8 positions in a byte | 922 |
| 8B79-95FF | Free once running; the tape loads tables at 8B79-AE78 | 2,695 |
| 9600-B5FF | Picture buffer, a page per column | 8,192 |
| B600-BFFF | Free | 2,560 |
| C000-DFFF | Push tables, 16 pages each for x and y | 8,192 |
| E000-E2FF | Density, pressure and tank path tables | 768 |
| E300-E3FF | Top of the picture in each column, 32 bytes used | 256 |
| E400-F1FF | Balls, a page per property, 36 bytes of each used | 3,584 |
| F200-F2FF | Variables, tops of the last picture | 256 |
| F300-F6FF | Tables of 16 times a push, with and without gravity | 1,024 |
| F700-F9FF | Where to draw a ball, by place across the screen | 768 |
| FA00-FDEF | Free, but for the stack at the top | 1,008 |
| FDFD-FF00 | Interrupt jump and table | 260 |

## How it is tested

`tools/liquid/liquid_model.py` defines the right answer, in the same integer
arithmetic as the Z80.

- **Every update:** the place, speed and pressure of every ball and the whole
  screen are compared with the model. No difference is allowed. Every table is
  compared too, and every picture must start with its TV frame.
- **Shaking:** 3 runs of 3,000 updates with random shoves of up to 60, 120 and
  250; the tank itself pushes with 22 at most. The Z80 must match the model, and
  no ball may leave the tank, stay in the same place as another or make a total
  overflow.
- **Tape:** the Spectrum's ROM loads the tape in the emulator, and the scene plays
  twice. Every screen must be the one from the first test.

| Shoves up to | Largest push total (limit 127) | Density (limit 255) | Two balls in one place | Slowest update | Late |
|---|---|---|---|---|---|
| The scene, 22 | 37 | 14 | never | 1.92 frames | 0 |
| 60 | 71 | 23 | 1 update | 2.07 | 3 of 3,000 |
| 120 | 80 | 28 | 1 update | 2.24 | 327 |
| 250 | 90 | 32 | 3 updates | 2.57 | 1,193 |

The emulator is SkoolKit's simulator, which counts T-states and models contended
memory.

## Known limits

- When shaken much harder than the tank shakes them, some pictures are late, so
  the movement would hesitate.
- The bottom row overlaps a little when the balls are thrown to one side.
- It looks like a tank of glass balls, not one body of water.

## Changes

- **Baseline:** the liquid scene of my-demo, byte for byte. Its pushes could
  overflow and kick a drop the wrong way, in 17 of its 144 updates.
- **Stage 1, glass balls at 25 fps:** 36 white balls of 12 pixels, after a chosen
  picture, in place of 80 cyan drops. An update takes 119,000 T, not
  377,000. Pushes no longer overflow. The tape leaves out blank memory, so it
  loads in 77 s, not 127. `baseline/stage1_before_after.gif` shows both.

## Files

| Path | What it holds |
|---|---|
| `main.asm` | Memory map, main loop, variables |
| `src/liquid.asm` | The balls and the tank |
| `src/interrupt.asm` | Counts television frames |
| `src/gen/` | Generated tables; rebuilt every time |
| `tools/liquid/liquid_model.py` | Reference model, and all settings |
| `tools/liquid/make_liquid_tables.py` | Writes the tables |
| `tools/harness/` | Emulator, tests, profile and pictures |
| `baseline/` | Pictures of the baseline and of each stage |

## Credits

- Simon Clavet, Philippe Beaudoin and Pierre Poulin, *Particle-based Viscoelastic
  Fluid Simulation*, 2005: the method behind the movement
