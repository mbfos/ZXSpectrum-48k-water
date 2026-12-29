# Water Tank

80 drops of water in a sliding glass tank, simulated live on a stock 48K
ZX Spectrum.

A block of water collapses in the tank. The tank then slides from side to side,
and the water heaps up against the wall that pushes it. After 144 updates, about
16 seconds, it plays again. There is no input and no sound.

It began as the liquid scene of my-demo (commit 0ff6640). The baseline program
is byte for byte the one that my-demo builds for that scene.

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
| `builds/water-tank.tap` | The program. 127 s to load at normal tape speed |
| `builds/water-tank.gif`, `.png` | Every update at its measured speed; a sheet of 16 |

It needs these tools, at the paths set at the top of `build.ps1`:

- sjasmplus 1.21.0
- Python 3.12 with SkoolKit 9.6
- a Python with Pillow (3.14 here)
- `bin2tap.exe`, which is in this folder
- Speccy, only for `-Run`

## How it works

- **Live:** 80 drops that push and drag on each other, gravity, the push of the
  moving tank, drawing.
- **Prepared:** force tables, drop-drawing code, the starting block, the path of
  the tank.
- **Method:** *Particle-based Viscoelastic Fluid Simulation*, simplified to visit
  each pair of drops once per update. Each drop uses its pressure from the
  update before. The paper's springs, which make a fluid elastic, are left out.
- **The tank** moves like a weight on a spring, so the push on the water follows
  its distance from the middle.
- **Drawing:** each drop is a disc 12 pixels wide in one flat cyan. They go into
  a buffer, and the wet part of each column is copied to the screen.

An update sorts the drops by x, visits each close pair, moves the drops, draws
them and the glass, and copies the picture.

## Speed

Measured over 144 updates, with contended memory counted. One TV frame is 69,888
T-states (T).

| Part of an update | Mean T | Share | In the slowest update |
|---|---|---|---|
| Push: look for neighbours | 78,690 | 20.9% | 97,656 |
| Push: work out a pair | 75,369 | 20.0% | 74,316 |
| Push: set up and end each drop | 29,223 | 7.7% | 29,223 |
| Move: along and down | 54,625 | 14.5% | 54,722 |
| Move: set up, find the highest drop | 5,462 | 1.4% | 5,575 |
| Draw: the pixels of the drops | 49,998 | 13.3% | 49,498 |
| Draw: set up each drop | 16,436 | 4.4% | 16,436 |
| Copy cells to the screen | 25,227 | 6.7% | 24,833 |
| Find the top of the water | 12,035 | 3.2% | 19,948 |
| Set up columns, blank cells | 8,158 | 2.2% | 11,209 |
| Glass | 12,471 | 3.3% | 12,610 |
| Sort | 8,504 | 2.3% | 13,941 |
| Interrupt, main loop | 937 | 0.2% | 1,024 |
| **Whole update** | **377,133** | | **410,991** |
| **TV frames** | **5.40** | | **5.88** |

That is 9.3 updates a second. Contended memory costs 1,268 T of each update.

On average an update looks at 880 neighbours. Of these, 427 are near enough to
look up in a table, and 268 push.

To measure this again after a build, use Python 3.12:

```powershell
& "$env:LOCALAPPDATA\Programs\Python\Python312\python.exe" tools/harness/profile_liquid.py builds/water-tank.bin builds/water-tank.sym 144
```

## Memory

| Address | Use | Bytes |
|---|---|---|
| 4000-5AFF | Screen | 6,912 |
| 5B00-7FFF | Free but slow (contended). A frame counter is at 6006 | 9,470 |
| 8000-85E7 | Code | 1,512 |
| 85E8-8687 | Where the drops start | 160 |
| 8688-8A8F | Code that draws a drop, for 8 positions in a byte | 1,032 |
| 8A90-95FF | Free | 2,928 |
| 9600-B5FF | Picture buffer, a page per column | 8,192 |
| B600-BFFF | Free | 2,560 |
| C000-DFFF | Push tables, 16 pages each for x and y | 8,192 |
| E000-E2FF | Density, pressure and tank path tables | 768 |
| E300-E3FF | Free | 256 |
| E400-F1FF | Drops, a page per property, 80 bytes of each used | 3,584 |
| F200-F22B | Variables | 44 |
| F22C-F2FF | Free | 212 |
| F300-F4FF | Table of 16 times a push | 512 |
| F500-FDEF | Free, but for the stack at the top | 2,288 |
| FDFD-FF00 | Interrupt jump and table | 260 |
| FF01-FFFF | Not used | 255 |

The last page of each push table is never read, as two pressures add up to 14 at
most. That is another 512 bytes.

## How it is tested

`tools/liquid/liquid_model.py` defines the right answer, in the same integer
arithmetic as the Z80.

- **Every update:** the place, speed and pressure of every drop and the whole
  screen are compared with the model. No difference is allowed.
- **Tape:** the Spectrum's ROM loads the tape in the emulator, and the scene
  plays twice. Every screen must be the one from the first test.

The emulator is SkoolKit's simulator, which counts T-states and models contended
memory.

## Known limits

- **Pushes can overflow.** The pushes on a drop add up in a signed byte, and when
  the total passes 127 it wraps, so the drop is kicked the wrong way. In the
  scene this happens to 27 drops, in 17 of the 144 updates. The original does the
  same, and the model matches it.
- **Density can overflow too,** past 255, but has not been seen to. The densest
  drop reached 78 in the scene, 95 in 3,000 updates of normal sliding and 191
  under violent random shoving. These runs were in the model only.
- The surface is slightly lumpy, and small gaps open when it splashes.
- The glass is white where dry, but takes the water's colour where wet, as there
  are two colours per 8 x 8 cell.
- The picture is copied without waiting for the TV, so an update may be seen part
  way through.

## Files

| Path | What it holds |
|---|---|
| `main.asm` | Memory map, main loop, variables |
| `src/liquid.asm` | The water and the tank |
| `src/interrupt.asm` | Counts television frames |
| `src/gen/` | Generated tables; rebuilt every time |
| `tools/liquid/liquid_model.py` | Reference model, and all settings |
| `tools/liquid/make_liquid_tables.py` | Writes the tables |
| `tools/harness/` | Emulator, tests, profile and pictures |
| `baseline/` | Pictures of the baseline |

## Credits

- Simon Clavet, Philippe Beaudoin and Pierre Poulin, *Particle-based Viscoelastic
  Fluid Simulation*, 2005: the method behind the water
