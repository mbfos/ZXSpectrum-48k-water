# Water Tank

30 glass balls, poured from tumbler to tumbler without end, simulated live on a
stock 48K ZX Spectrum: 25 frames a second, and 16.7 while the glass tips.

One round takes 280 updates, 12.8 seconds:

1. **The balls are poured in** from the side, one every 4 updates, and settle (170
   updates).
2. **The glass tips and rises** and swings to the left, off the top left of the screen,
   and the balls run into its low corner (81). Its lip ends up where the next pour
   comes from, so that the balls fall into the middle of the next glass. An empty
   glass follows it up from below, so the screen is never empty.
3. **The new glass gets to its place** (29), and the same 30 balls are poured into it.

The first glass comes up alone, in 82 updates.

There is no input and no sound.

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
| `builds/water-tank.tap` | The program. 110 s to load at normal tape speed |
| `builds/water-tank.gif`, `.png` | One round at its measured speed; a sheet of 16 |

It needs these tools, at the paths set at the top of `build.ps1`:

- sjasmplus 1.21.0
- Python 3.12 with SkoolKit 9.6
- a Python with Pillow (3.14 here)
- `bin2tap.exe`, which is in this folder
- Speccy, only for `-Run`

## How it works

- **Live:** 30 balls that push and drag on each other, gravity that turns
  as the glass tips, the balls and the tipped glass drawn at each angle.
- **Prepared:** force tables, ball-drawing code, the picture of the tumbler, the
  limits its sides and floor set, where each ball comes in, and for each of 21 angles
  the ends of the lines that make the tipped glass.
- **Method:** *Particle-based Viscoelastic Fluid Simulation*, simplified to visit
  each pair of balls once per update. Each ball uses its pressure from the update
  before. The paper's springs, which make a fluid elastic, are left out.
- **Balls, not water:** the paper's "near" push, which keeps particles apart, is
  much stronger here than for water, so that the balls touch and do not pile up
  on each other. The pressure from crowding does little: in the scene the balls
  never crowd past the density at which it would push.
- **The tumbler:** its sides slope and its floor curves. Two tables give how far left
  and right a ball can go at each line, and one how far down it can go at each place
  across. The balls move in a flat layer, not in depth.
- **The tip:** the balls are always simulated in a glass that stands upright. What
  turns is the direction in which they fall. Each ball's place is then turned with the
  glass, by tables of sines made as they are needed. The glass tips 3 degrees every 4
  updates, up to 60. The fall turns twice as far as the glass, or the balls would
  hardly slide.
- **The pour:** each ball starts just above the screen, moving down and to the
  right, and from then on it is simulated like the others. Two rows of the picture
  buffer lie above the screen for this. A ball can fall at up to 5 pixels per
  update, and move along at up to 3.
- **Drawing:** each ball is 12 pixels wide, with an outline, a highlight and a
  sparkle. Where two overlap, both show. Everything is white, so there is no
  colour clash.

An update sorts the balls by x, visits each close pair, moves the balls and draws
them into a buffer. It then waits for the start of a TV frame and copies the used
part of each column to the screen. The glass is the same plain outline of 26 lines all
the way round. Upright, it is a ready-made picture; tipped, its lines are drawn anew
in every update. The glass can be partly off the left of the
screen, so the picture buffer has 7 spare columns there that are never shown. The new
glass is a copy of that picture, further up each
time. While the old one is still leaving, the new one is always below it, so the two
can be copied one after the other.
The copy takes up to 1.5 frames, so the TV's beam can pass it, and a moving glass may
then show a slight tear.

## Speed

An update must fit in its TV frames of 69,888 T-states (T): 2 for 25 a second, 3 for
16.7. Measured over a whole round, with contended memory counted:

| Phase | Frames a second | Mean | Slowest | Limit |
|---|---|---|---|---|
| New glass gets to its place | 25 | 0.92 frames | 1.16 | 2 |
| Pour and settle | 25 | 1.28 | 1.92 | 2 |
| Tip and rise, with the next glass | 16.7 | 2.78 | 2.99 | 3 |

**One update in each round is slower on purpose.** The first tipped picture replaces
all of the upright one, which takes 3.56 frames with the update around it, so the next
picture has 4 frames, 0.08 s. No other picture is late.

| Mean T in each part | Pour and settle | Tip and rise |
|---|---|---|
| Push the balls apart | 14,887 | 34,354 |
| Move the balls | 15,819 | 24,120 |
| Draw the balls | 14,786 | 23,386 |
| Draw the glass | 11,493 | 35,949 |
| Copy to the screen, clear the buffer | 29,129 | 70,655 |
| Pour, sort, settings, sines | 3,074 | 4,901 |
| Interrupt, main loop | 616 | 766 |
| **Whole update** | **89,802** | **194,131** |

To measure the parts again after a build, use Python 3.12. The numbers at the end are
the first update, and how many: 0 82 is the first glass, 82 170 the pour, 252 81 the
tip.

```powershell
& "$env:LOCALAPPDATA\Programs\Python\Python312\python.exe" tools/harness/profile_liquid.py builds/water-tank.bin builds/water-tank.sym 252 81
```

## Memory

| Address | Use | Bytes |
|---|---|---|
| 4000-5AFF | Screen | 6,912 |
| 5B00-5BFF | Free but slow (contended) | 256 |
| 5C00-6FFF | Picture of the glass, a page per column; slow | 5,120 |
| 7000-75A5 | Tipped glass: the lines used in each column; slow | 1,446 |
| 75A6-7FFF | Free but slow | 2,650 |
| 8000-83E4 | Code: main loop, balls | 997 |
| 83E5-8420 | Where the balls come in, and how fast | 60 |
| 8421-87BA | Code that draws a ball, for 8 positions in a byte | 922 |
| 87BB-94E4 | Code: the glass, the copy to the screen | 3,370 |
| 94E5-94FF | Free once running; the tape loads data at 94E5-C786 | 27 |
| 9500-9BFF | Spare columns to the left of the buffer, never shown | 1,792 |
| 9C00-BBFF | Picture buffer, a page per column | 8,192 |
| BC00-BFFF | Sines and cosines, for this angle and the next | 1,024 |
| C000-CFFF | Push tables, 8 pages each for x and y | 4,096 |
| D000-D1FF | Density and pressure tables | 512 |
| D200-D4FF | Where the glass stops a ball: left, right, floor | 768 |
| D500-DF3B | Tipped glass: its lines, settings, how far each glass has moved | 2,620 |
| DF3C-E2FF | Free | 964 |
| E300-E3FF | Top of the picture in each column | 256 |
| E400-F1FF | Balls, a page per property, 30 bytes of each used | 3,584 |
| F200-F2FF | Variables, tops of the last picture | 256 |
| F300-F4FF | Table of 16 times a push | 512 |
| F500-F6FF | End of the picture in each column, now and last time | 512 |
| F700-F9FF | Where to draw a ball, by place across the screen | 768 |
| FA00-FAFF | Columns of the buffer, counted from its spare ones | 256 |
| FB00-FDEF | Free, but for the stack at the top | 752 |
| FDFD-FF00 | Interrupt jump and table | 260 |

## How it is tested

`tools/liquid/liquid_model.py` defines the right answer, in the same integer
arithmetic as the Z80.

- **Every update** of the first glass and two rounds: the place, speed and pressure of every ball and the
  whole screen are compared with the model. No difference is allowed. Every table is
  compared too, and every picture must start with its TV frame. The data for the
  glass must be unharmed at the end, as an interrupt during a read could damage it.
- **Shaking:** 3 runs of 3,000 updates. Once the balls are poured, they get random
  shoves of up to 60, 120 and 250 for 2,000 updates; then the scene goes on, with
  shoves while the glass tips. The tipping glass itself pulls with 60 at most. The Z80
  must match the model, and no ball may leave the glass, stay in the same place as
  another or make a total overflow.
- **Tape:** the Spectrum's ROM loads the tape in the emulator, and two rounds play.
  Every screen must be the one from the first test.

| Shoves up to | Largest push total (limit 127) | Density (limit 255) | Two balls in one place | Late |
|---|---|---|---|---|
| None: the scene | 44 | 16 | never | 0 |
| 60 | 60 | 22 | 1 update | 23 of 3,000 |
| 120 | 73 | 24 | 1 update | 74 |
| 250 | 90 | 29 | 3 updates | 561 |

The emulator is SkoolKit's simulator, which counts T-states and models contended
memory.

## Known limits

- While the glass tips, it runs at 16.7 frames a second, not 25.
- Every round is exactly the same, as nothing in it is random.
- The balls overlap in the low corner of the tipped glass.
- When shaken much harder than the scene does, some pictures are late.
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
- **Endless loop:** the glass no longer slides. It tips and rises off the screen with
  the balls, and a new one comes up to be filled. The tape takes 108 s.
  `baseline/loop_before_after.gif` shows both.
- **One glass:** the upright glass is now the same outline as the tipped one. It had
  thicker sides and reflections, which vanished when it tipped.
  `baseline/outline_before_after.gif` shows both.
- **No gap:** the next glass follows the old one up. It used to wait until that one had
  gone. `baseline/follow_before_after.gif` shows both.
- **Swing:** the glass also goes to the left as it leaves, to where the pour comes from.
  The tape takes 110 s. `baseline/swing_before_after.gif` shows both.

## Files

| Path | What it holds |
|---|---|
| `main.asm` | Memory map, main loop, variables |
| `src/liquid.asm` | The balls |
| `src/glass.asm` | The tumbler, turning the balls with it, and the copy to the screen |
| `src/interrupt.asm` | Counts television frames |
| `src/gen/` | Generated tables; rebuilt every time |
| `tools/liquid/liquid_model.py` | Reference model, and all settings |
| `tools/liquid/make_liquid_tables.py` | Writes the tables |
| `tools/liquid/make_glass_data.py` | Writes the data that draw the tumbler |
| `tools/harness/` | Emulator, tests, profile and pictures |
| `baseline/` | Pictures of the baseline and of each stage |

## Credits

- Simon Clavet, Philippe Beaudoin and Pierre Poulin, *Particle-based Viscoelastic
  Fluid Simulation*, 2005: the method behind the movement
