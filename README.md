# Water Tank

30 glass balls, poured into a tumbler and sloshing like water, simulated live at a
steady 25 frames a second on a stock 48K ZX Spectrum.

The balls are poured in from the side, one every 4 updates, into a still glass.
They settle, and after 180 updates the glass starts to slide from side to side, a
little further each time at first. The balls heap up against the side that pushes
them. After 564 updates, 23 seconds, it plays again. There is no input and no
sound.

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
| `builds/water-tank.tap` | The program. 113 s to load at normal tape speed |
| `builds/water-tank.gif`, `.png` | Every update at its measured speed; a sheet of 16 |

It needs these tools, at the paths set at the top of `build.ps1`:

- sjasmplus 1.21.0
- Python 3.12 with SkoolKit 9.6
- a Python with Pillow (3.14 here)
- `bin2tap.exe`, which is in this folder
- Speccy, only for `-Run`

## How it works

- **Live:** 30 balls that push and drag on each other, gravity, the push of the
  moving glass, drawing.
- **Prepared:** force tables, ball-drawing code, the picture of the tumbler, the
  limits its sides and floor set, where each ball comes in, the path it slides
  along.
- **Method:** *Particle-based Viscoelastic Fluid Simulation*, simplified to visit
  each pair of balls once per update. Each ball uses its pressure from the update
  before. The paper's springs, which make a fluid elastic, are left out.
- **Balls, not water:** the paper's "near" push, which keeps particles apart, is
  much stronger here than for water, so that the balls touch and do not pile up
  on each other. The pressure from crowding does little: in the scene the balls
  never crowd past the density at which it would push.
- **The tumbler** moves like a weight on a spring, so the push on the balls follows
  its distance from the middle. Its sides slope and its floor curves. Two tables
  give how far left and right a ball can go at each line, and one how far down it
  can go at each place across. The balls move in a flat layer, not in depth.
- **The pour:** each ball starts just above the screen, moving down and to the
  right, and from then on it is simulated like the others. Two rows of the picture
  buffer lie above the screen for this. A ball can fall at up to 5 pixels per
  update, and move along at up to 3.
- **Drawing:** each ball is 12 pixels wide, with an outline, a highlight and a
  sparkle. Where two overlap, both show. Everything is white, so there is no
  colour clash.

An update sorts the balls by x, visits each close pair, moves the balls and draws
them into a buffer. It then waits for the start of a TV frame and copies the
buffer to the screen. The rim, the base and the sides
above the balls go straight to the screen, and only when the glass has moved. While balls
are poured past the rim, it goes through the buffer with them. The
copy takes up to 0.7 of a frame and starts ahead of the beam
that draws the picture, but the beam may pass it near the right-hand side.

## Speed

An update must fit in 2 TV frames, 139,776 T-states (T), for 25 a second. Measured
over 564 updates, with contended memory counted:

| Part of an update | Mean T | Share | In the slowest update |
|---|---|---|---|
| Push: look for neighbours | 8,765 | 8.2% | 12,060 |
| Push: work out a pair | 12,547 | 11.7% | 17,884 |
| Push: set up and end each ball | 3,873 | 3.6% | 4,311 |
| Move: along and down | 20,860 | 19.4% | 23,247 |
| Draw: the pixels of the balls | 16,589 | 15.5% | 18,595 |
| Draw: set up each ball | 3,734 | 3.5% | 4,157 |
| Copy to the screen, clear the buffer | 21,404 | 20.0% | 19,569 |
| Glass beside the balls | 8,438 | 7.9% | 8,420 |
| Glass above the balls, rim and base | 4,617 | 4.3% | 20,739 |
| Set up the copy, by column | 3,791 | 3.5% | 3,904 |
| Pour and sort | 2,151 | 2.0% | 2,995 |
| Interrupt, main loop | 508 | 0.5% | 508 |
| **Whole update** | **107,277** | | **136,389** |
| **TV frames** | **1.53** | | **1.95** |

No picture was late. The slowest updates are those in which the glass moves, as it
must then be drawn again. The number of balls was chosen by measuring the scene
before the pour was added, without its first update:

| Balls | Slowest | Updates over 2 frames |
|---|---|---|
| **30** | **1.92** | **0** |
| 31 | 1.99 | 1 |
| 32 | 2.03 | 28 |

To measure the parts again after a build, use Python 3.12:

```powershell
& "$env:LOCALAPPDATA\Programs\Python\Python312\python.exe" tools/harness/profile_liquid.py builds/water-tank.bin builds/water-tank.sym 564
```

## Memory

| Address | Use | Bytes |
|---|---|---|
| 4000-5AFF | Screen | 6,912 |
| 5B00-6FFF | Free but slow (contended) | 5,376 |
| 7000-7EEF | Code that draws the rim and base, for 4 positions in a byte (contended) | 3,824 |
| 7EF0-7FFF | Free but slow | 272 |
| 8000-899C | Code | 2,461 |
| 899D-89D8 | Where the balls come in, and how fast | 60 |
| 89D9-8D72 | Code that draws a ball, for 8 positions in a byte | 922 |
| 8D73-95FF | Free once running; the tape loads tables at 8D73-B767 | 2,189 |
| 9600-B5FF | Picture buffer, a page per column | 8,192 |
| B600-BFB1 | Glass: right side, half of the floor, the rim for the pour | 2,482 |
| BFB2-BFFF | Free | 78 |
| C000-CFFF | Push tables, 8 pages each for x and y | 4,096 |
| D000-D3FF | Density, pressure and path tables | 1,024 |
| D400-D6FF | Where the glass stops a ball: left, right, floor | 768 |
| D700-E042 | Glass: settings, left side, half of the floor | 2,371 |
| E043-E2FF | Free | 701 |
| E300-E3FF | Top of the picture in each column, 32 bytes used | 256 |
| E400-F1FF | Balls, a page per property, 30 bytes of each used | 3,584 |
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
  compared too, and every picture must start with its TV frame. The data for the
  glass must be unharmed at the end, as an interrupt during a read could damage it.
- **Shaking:** 3 runs of 3,000 updates; once the balls are poured, random
  shoves of up to 60, 120 and 250. The glass itself pushes with 22 at most. The Z80
  must match the model, and
  no ball may leave the glass, stay in the same place as another or make a total
  overflow.
- **Tape:** the Spectrum's ROM loads the tape in the emulator, and the scene plays
  twice. Every screen must be the one from the first test.

| Shoves up to | Largest push total (limit 127) | Density (limit 255) | Two balls in one place | Slowest update | Late |
|---|---|---|---|---|---|
| The scene, 22 | 38 | 11 | never | 1.95 frames | 0 |
| 60 | 56 | 21 | 1 update | 2.17 | 130 of 3,000 |
| 120 | 75 | 24 | 1 update | 2.30 | 392 |
| 250 | 89 | 28 | 1 update | 2.59 | 848 |

The emulator is SkoolKit's simulator, which counts T-states and models contended
memory.

## Known limits

- When shaken much harder than the scene shakes them, some pictures are late, so
  the movement would hesitate.
- The bottom row overlaps a little when the balls are thrown to one side.
- The sloping sides are slightly stepped, as the pixels are large.
- It looks like a glass of balls, not one body of water.

## Changes

- **Baseline:** the liquid scene of my-demo, byte for byte. Its pushes could
  overflow and kick a drop the wrong way, in 17 of its 144 updates.
- **Stage 1, glass balls at 25 fps:** 36 white balls of 12 pixels, after a chosen
  picture, in place of 80 cyan drops. An update takes 119,000 T, not
  377,000. Pushes no longer overflow. The tape leaves out blank memory, so it
  loads in 77 s, not 127. `baseline/stage1_before_after.gif` shows both.
- **Tumbler:** a tapered glass with an oval rim, a thick base and reflections, in
  place of the plain box. The balls follow its sides and floor. The glass takes
  longer to draw than the box, so there are 30 balls, not 36, to stay at 25 fps,
  and the tape takes 108 s, not 77. `baseline/tumbler_before_after.gif` shows both.
- **Pour:** the balls are poured in from the side, where a block of them used to
  collapse, and the glass slides only once they have settled. The tape takes 113 s.
  `baseline/pour_before_after.gif` shows both.

## Files

| Path | What it holds |
|---|---|
| `main.asm` | Memory map, main loop, variables |
| `src/liquid.asm` | The balls and the tumbler |
| `src/interrupt.asm` | Counts television frames |
| `src/gen/` | Generated tables; rebuilt every time |
| `tools/liquid/liquid_model.py` | Reference model, and all settings |
| `tools/liquid/make_liquid_tables.py` | Writes the tables |
| `tools/liquid/make_glass_code.py` | Writes the code and data that draw the tumbler |
| `tools/harness/` | Emulator, tests, profile and pictures |
| `baseline/` | Pictures of the baseline and of each stage |

## Credits

- Simon Clavet, Philippe Beaudoin and Pierre Poulin, *Particle-based Viscoelastic
  Fluid Simulation*, 2005: the method behind the movement
