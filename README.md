# Water Tank

20 glass balls, poured from tumbler to tumbler without end, simulated live on a
stock 48K ZX Spectrum at a steady 25 frames a second.

One round takes 278 updates, 11.1 seconds:

1. **The balls are poured in** from the side, one every 4 updates, and settle (130
   updates).
2. **The glass tips and rises** and swings to the left, off the top left of the screen,
   and the balls run into its low corner (121). Its lip ends up where the next pour
   comes from, so that the balls fall into the middle of the next glass. An empty
   glass follows it up from below, so the screen is never empty.
3. **The new glass gets to its place** (27), and the same 20 balls are poured into it.

The first glass comes up alone, in 82 updates.

There is no input and no sound.

It began as the liquid scene of my-demo (commit 0ff6640): 80 drops that joined
into one flat body of cyan water, at 9.3 frames a second.

**Tested in emulation only.** Nothing here has been run on a real Spectrum.

## Run it

Open `water-tank.tap` in any emulator set to a 48K Spectrum. It loads and starts by
itself.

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
| `builds/water-tank.tap` | The program, packed. 79 s to load at normal tape speed |
| `builds/water-tank.gif`, `.png` | One round at its measured speed; a sheet of 16 |

The build is set up for the author's PC. It needs these tools, at the paths set in
`build.ps1` (and, for Speccy, in `.vscode/tasks.json`):

- sjasmplus 1.21.0
- Python 3.12 with SkoolKit 9.6
- a Python with Pillow (3.14 here)
- `bin2tap.exe`, in this folder. It is someone else's program, so it is not in the
  repository: you need your own copy
- Speccy, only for `-Run`

## How it works

- **Live:** 20 balls that push and drag on each other, gravity that turns
  as the glass tips, the balls and the tipped glass drawn at each angle.
- **Prepared:** force tables, ball-drawing code, the picture of the tumbler, the
  limits its sides and floor set, where each ball comes in, and for each of 121
  pictures of the tip where the lines of the glass start, how long and how steep they are.
- **Method:** *Particle-based Viscoelastic Fluid Simulation*, simplified to visit
  each pair of balls once per update. Each ball uses its pressure from the update
  before. The paper's springs, which make a fluid elastic, are left out.
- **Balls, not water:** the paper's "near" push, which keeps particles apart, is
  much stronger here than for water, so that the balls touch and do not pile up
  on each other. The pressure from crowding does little: in the scene the balls
  never crowd past the density at which it would push.
- **Bounce:** a ball that hits the glass turns round with 3/4 of its speed, or stops if
  it is slow. Neighbours share only 1/32 of the difference in their speeds in each
  update; with more, a ball would hardly hop.
- **The tumbler:** its sides slope and its floor curves. Two tables give how far left
  and right a ball can go at each line, and one how far down it can go at each place
  across. The balls move in a flat layer, not in depth.
- **The tip:** the balls are always simulated in a glass that stands upright. What
  turns is the direction in which they fall. Each ball's place is then turned with the
  glass, by tables of sines made as they are needed. The angle of the glass changes in
  every picture, by 0.6 degrees at most, up to 60. It starts slowly, so that there is no
  jerk. That of the balls changes in every other picture; they are then off by less than
  half a pixel. The fall turns twice as far as the glass, or the balls would
  hardly slide.
- **Two pictures for each move:** while the glass tips, the balls move in every other
  update. The one between shows each ball half way to its next place, and the glass
  tips, rises and swings in every one. The pushes are worked out partly in one update
  and partly in the next, so that both take about as long. As the balls move half as
  often, they are pulled harder.
- **The pour:** each ball starts just above the screen, moving down and to the
  right, and from then on it is simulated like the others. Two rows of the picture
  buffer lie above the screen for this. A ball can fall at up to 5 pixels per
  update, and move along at up to 3.
- **Drawing:** each ball is 12 pixels wide, with an outline, a highlight and a
  sparkle. Where two overlap, both show. Everything is white, so there is no
  colour clash.

An update takes two TV frames. It sorts the balls by x, visits each close pair and moves
the balls. Then it copies the last picture to the screen, and draws the next one into a
buffer. The glass is the same plain outline of 20 lines all
the way round. Upright, it is a ready-made picture. Tipped, its lines are drawn anew in
every update.
Lists say which lines of the screen each column uses, in two parts, so that the space
between the left side and the balls is not copied.

The glass can be partly off the left of the screen, so the picture buffer has 7 spare
columns there that are never shown. The new glass is a copy of the ready-made picture,
further up each time. While the old one is still leaving, the new one is always below
it, so the two can be copied one after the other.

**No tearing:** the TV draws the screen from the top down, 50 times a second. If a line is
changed before the TV gets to it, that line is seen one TV frame before the rest. So each
line is changed only after the TV has drawn it, and before it is drawn again. The balls are
moved first, while the TV draws the top. The copy then starts with the columns that end
highest: first the rim, then the rest, then the next glass below. Moving the balls takes a
different time in every picture, but the same in every round, so
`tools/harness/make_waits.py` measures in the finished program how long each copy must
wait, and the program is assembled again with those waits.

## Speed

A picture is due every 2 TV frames of 69,888 T-states (T). In that time the
balls are moved, the last picture is copied and the next is drawn. Measured over a whole
round, with contended memory and the waits for the TV counted:

| Phase | Frames a second | Mean | Slowest | Limit |
|---|---|---|---|---|
| New glass gets to its place | 25 | 1.22 frames | 1.76 | 2 |
| Pour and settle | 25 | 1.43 | 1.78 | 2 |
| Tip and rise, with the next glass | 25 | 1.75 | 1.93 | 2 |

No picture is late. The one with least time to spare has about 5,000 T, or 3.6%.

| Mean T in each part | Pour and settle | Tip and rise |
|---|---|---|
| Push the balls apart | 8,398 | 10,416 |
| Move the balls | 11,295 | 9,515 |
| Draw the balls | 10,741 | 15,961 |
| Draw the glass | 12,937 | 24,471 |
| Wait for the TV | 29,850 | 2,191 |
| Copy to the screen, clear the buffer | 24,652 | 54,684 |
| Pour, sort, settings, sines | 2,067 | 4,626 |
| Interrupt, main loop | 497 | 497 |
| **Whole update** | **100,437** | **122,363** |

To measure the parts again after a build, use Python 3.12. The numbers at the end are
the first update, and how many: 0 82 is the first glass, 82 130 the pour, 212 121 the
tip.

```powershell
& "$env:LOCALAPPDATA\Programs\Python\Python312\python.exe" tools/harness/profile_liquid.py builds/water-tank.bin builds/water-tank.sym 212 121
```

## Memory

| Address | Use | Bytes |
|---|---|---|
| 4000-5AFF | Screen | 6,912 |
| 5B00-5BFF | Free but slow (contended) | 256 |
| 5C00-6BFF | Picture of the glass, a page per column; slow | 4,096 |
| 6C00-7F83 | Tipped glass: lines used in each column, settings, places, some of its lines; slow | 4,996 |
| 7F84-7FFF | Free but slow | 124 |
| 8000-844B | Code: main loop, balls | 1,100 |
| 844C-8473 | Where the balls come in, and how fast | 40 |
| 8474-880D | Code that draws a ball, for 8 positions in a byte | 922 |
| 880E-94E0 | Code: the glass, the copy to the screen | 3,283 |
| 94E1-94FF | Free | 31 |
| 9500-9BFF | Spare columns to the left of the buffer, never shown | 1,792 |
| 9C00-BBFF | Picture buffer, a page per column | 8,192 |
| BC00-BFFF | Sines and cosines, for this angle and the next; the waits for the TV in the gaps | 1,024 |
| C000-CFFF | Push tables, 8 pages each for x and y | 4,096 |
| D000-D1FF | Density and pressure tables | 512 |
| D200-D4FF | Where the glass stops a ball: left, right, floor | 768 |
| D500-E2FF | Tipped glass: its lines, by picture | 3,584 |
| E300-E3FF | Top of the picture in each column | 256 |
| E400-F1FF | Balls, a page per property, 21 bytes of each used; more lines of the glass in the gaps | 3,584 |
| F200-F2FF | Variables, tops of the last picture | 256 |
| F300-F4FF | Table of 16 times a push | 512 |
| F500-F6FF | End of the picture in each column, now and last time | 512 |
| F700-F9FF | Where to draw a ball, by place across the screen | 768 |
| FA00-FAFF | Columns of the buffer, counted from its spare ones | 256 |
| FB00-FCFF | What to copy of each column of the tipped glass | 512 |
| FD00-FDEF | Free, but for the stack at the top | 240 |
| FDFD-FF00 | Interrupt jump and table | 260 |

## Loading

The program fills 5C00-F1FF, 38,400 bytes with the gaps. `tools/tape/pack.py` packs it
into 10,140, by replacing bytes that repeat earlier ones; its format borrows ideas from
ZX0 by Einar Saukas. Tables that change evenly are packed as differences, the lines of
the glass as differences from the picture before, and the pushes down are made from the
pushes along. `src/unpack.asm` adds 225 bytes that unpack it over itself, in 1.01 s. Both
load as one block at CA6E.

## How it is tested

`tools/liquid/liquid_model.py` defines the right answer, in the same integer
arithmetic as the Z80.

- **Every update** of the first glass and two rounds: the place, speed and pressure of every ball and the
  whole screen are compared with the model. No difference is allowed. Every table is
  compared too, and every update must start with its TV frame. The data for the
  glass must be unharmed at the end, as an interrupt during a read could damage it.
- **Shaking:** 3 runs of 3,000 updates. Once the balls are poured, they get random
  shoves of up to 60, 120 and 250 for 2,000 updates; then the scene goes on, with
  shoves while the glass tips. The tipping glass itself pulls with 107 at most. The Z80
  must match the model, and no ball may leave the glass, stay in the same place as
  another or make a total overflow.
- **Tearing:** for the first glass and a whole round, every line of the screen is read just
  when the TV would draw it. In the frame of a copy all of the old picture must be seen,
  and in the next all of the new one. With the waits set to 0, 144 of the 278 pictures
  of a round fail. It still passes if the TV is 450 T (two lines) late.
- **Tape:** the Spectrum's ROM loads the tape in the emulator, all other memory is filled
  with junk, and it must unpack to the same bytes. Two rounds then play, and every
  screen must be the one from the first test.

| Shoves up to | Largest push total (limit 127) | Density (limit 255) | Two balls in one place | Late |
|---|---|---|---|---|
| None: the scene | 64 | 23 | never | 0 |
| 60 | 51 | 22 | never | 0 of 3,000 |
| 120 | 66 | 25 | 2 updates | 0 |
| 250 | 92 | 28 | 2 updates | 5 |

The emulator is SkoolKit's simulator, which counts T-states and models contended
memory.

## Known limits

- While the glass tips there is little time to spare, so anything more to draw then
  would need fewer balls or a plainer glass.
- While it tips, the balls are simulated 12.5 times a second, and shown 25 times.
- Every round is exactly the same, as nothing in it is random.
- The balls are still moving a little when the glass starts to tip.
- The balls overlap in the low corner of the tipped glass.
- The waits for the TV fit this scene and the timing of a 48K Spectrum. After a change to
  the scene the build measures them again. On a machine with other timing, such as a
  128K, the picture could tear.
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
- **25 fps throughout:** the glass now tips at 25 frames a second, not 16.7. There are 24
  balls, not 30, and one line for the base, not two. The tape takes 125 s.
  `baseline/fast_before_after.gif` shows both.
- **Bounce:** the balls hop off the glass and drag less on each other. They used to stop
  dead. `baseline/bounce_before_after.gif` shows both.
- **Faster loading:** the tape is packed, and takes 66 s, not 125. The scene is the same.
- **Smoother tip:** the angle changes in every picture, not in every sixth one by 3
  degrees, and the glass starts to tip gently. To make room, the glass is 80% of the
  size, with 20 balls, not 24. The edge of the rim used to jump by up to 6 pixels at
  each change. The tape takes 76 s. `baseline/smooth_before_after.gif` shows both.
- **No tearing:** each picture is copied behind the TV's beam, so it is seen all at once. In
  242 of 250 TV frames of the tip and rise the TV used to show parts of two pictures; now
  in none. The pictures are the same, with the same 20 balls. The tape takes 79 s.
  `baseline/tearing_before_after.gif` shows what the TV draws, at a quarter of the speed.

## Files

| Path | What it holds |
|---|---|
| `water-tank.tap` | The finished tape; the build replaces it once every test has passed |
| `main.asm` | Memory map, main loop, variables |
| `src/liquid.asm` | The balls |
| `src/glass.asm` | The tumbler, turning the balls with it, and the copy to the screen |
| `src/interrupt.asm` | Counts television frames |
| `src/unpack.asm` | Unpacks the program after loading |
| `src/gen/` | Generated tables; rebuilt every time |
| `tools/liquid/liquid_model.py` | Reference model, and all settings |
| `tools/liquid/make_liquid_tables.py` | Writes the tables |
| `tools/liquid/make_glass_data.py` | Writes the data that draw the tumbler |
| `tools/tape/pack.py` | Packs the program for the tape |
| `tools/harness/` | Emulator, tests, profile and pictures |
| `baseline/` | Pictures of the baseline and of each stage |

## Credits

- Simon Clavet, Philippe Beaudoin and Pierre Poulin, *Particle-based Viscoelastic
  Fluid Simulation*, 2005: the method behind the movement
- [mbfos](https://github.com/mbfos): the goals, the choices and the judging by eye
- Claude, Anthropic's AI model: the code, the tests and this page
