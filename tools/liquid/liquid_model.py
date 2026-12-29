"""Reference model of the liquid (the definition of "correct").

Physics: a one-pass form of double density relaxation (Clavet, Beaudoin
and Poulin 2005). Each ball carries a pressure level from the last
update, so density and forces come out of a single visit to each pair.

Positions and velocities are 8.8 fixed point pixels. A position is that
of the top left corner of the ball's picture. Pushes add up in signed
bytes of 1/16 pixel. Lines of balls count from HIDDEN lines above the
screen, so that a ball can come in from there. The Z80 must reproduce
every value exactly.
"""
import math

COUNT = 30
REACH = 16                              # balls closer than this interact
BALL = """
....####....
..##....##..
.#....##..#.
.#...####.#.
#......#...#
#..........#
#.#........#
#..........#
.#.#......#.
.###.#....#.
..##....##..
....####....
""".split()
SIZE = len(BALL)

# The tumbler, seen a little from above. It is wider at the rim, and its
# floor curves. Lengths are in pixels, and lines count from the top.
MIDDLE = 128                            # when it is half way
RIM, EDGE = 18, 160                     # line of the rim; of the floor's ends
RIM_RADIUS, FLOOR_RADIUS = 70, 55       # inside the glass
RIM_DIP, FLOOR_DIP = 7, 7               # how much the curves dip in front
THICK, BASE = 4, 11                     # glass at the sides, and below
BELOW_RIM = 32                          # first row under the rim's front
WATER_END = 168                         # first line below the balls
HIDDEN = 16                             # lines above the screen

GRAVITY = 24                            # 0.09 pixels per update squared
TOP_SPEED, TOP_FALL = 3, 5              # pixels per update, along and down

# The scene, in updates, goes round for ever. The balls are poured in from
# the left, one every POUR_GAP updates, and settle. The glass then tips and
# rises off the top of the screen with them, and an empty one comes up from
# below. It starts there the first time.
POUR_GAP = 4
POUR_X = [79 + n * 7 % 3 for n in range(COUNT)]             # not too regular
POUR_VX = [385 + n * 11 % 31 for n in range(COUNT)]         # 1/256 pixel
POUR_Y, POUR_VY = HIDDEN - 12, 4 * 256
POSES, TURN = 21, 3                     # how it can be tipped; degrees apart
HOLD = 4                                # updates in each pose
DRIFT = 1.5                             # pixels to the left for each pose
TIP_AT = POUR_GAP * COUNT + 50
RIM_PARTS = 12                          # lines that make the tipped rim
RISE_AT = TIP_AT + POSES * HOLD
RISE_FROM, RISE_BY = 184, 70            # lines below its place; updates
END_AT = RISE_AT + RISE_BY
# While it tips, updates are slower, so the balls fall faster. What pulls
# them turns further than the glass, or else they hardly slide.
TIP_GRAVITY, LEAD = 60, 2.0
PIVOT = MIDDLE, 95 + HIDDEN             # the glass turns about this place

STIFFNESS, NEAR, REST = 1.0, 12.0, 1.0
FORCE = 2.0                             # overall strength of the pushes
MOST = 32                               # largest push of one ball on another
PULL, STEP = 0.3, 0.35                  # weakest pressure; one level
MOST_LEVEL = 3                          # so two add up to less than 8
TOUCHING = 16                           # density from a touching ball
WHITE = 0x47                            # bright, for balls and glass


def s8(v):
    """Wrap to a signed byte."""
    return (v + 128) % 256 - 128


def s16(v):
    """Wrap to a signed 16-bit word."""
    return (v + 32768) % 65536 - 32768


def nearness(dx, dy):
    """Return 1 for balls in the same place, falling to 0 at REACH."""
    return max(0.0, 1 - math.hypot(dx, dy) / REACH)


def _push(level, along, across):
    """Return one ball's push along an axis, in 1/16 pixel."""
    q = nearness(along, across)
    pressure = level * STEP - 2 * PULL
    size = (pressure * q + NEAR * q * q) / 2
    if along or across:
        size *= along / math.hypot(along, across)
    else:                               # in the same place: part diagonally
        size *= math.sqrt(0.5)
    return max(-MOST, min(MOST, math.floor(8 * FORCE * size + 0.5)))


# Tables indexed by |dy| * 16 + dx.
PUSH_X = [[_push(n, i & 15, i >> 4) for i in range(256)] for n in range(8)]
PUSH_Y = [[_push(n, i >> 4, i & 15) for i in range(256)] for n in range(8)]
WEIGHT = [math.floor(TOUCHING * nearness(i & 15, i >> 4) ** 2 + 0.5)
          for i in range(256)]
LEVEL = [max(0, min(MOST_LEVEL, math.floor(
    (max(-PULL, STIFFNESS * (n / TOUCHING - REST)) + PULL) / STEP + 0.5)))
    for n in range(256)]


def radius(line):
    """Return the radius inside the glass at a line."""
    up = max(0, min(1, (EDGE - line) / (EDGE - RIM)))
    return FLOOR_RADIUS + (RIM_RADIUS - FLOOR_RADIUS) * up


def _sides(top):
    """Return the limits across for a ball whose top is at a line."""
    room = min(radius(top + 2), radius(top + SIZE - 2))
    return math.ceil(MIDDLE - room), math.floor(MIDDLE + room) - SIZE


def _floor(left):
    """Return the lowest line for the top of a ball at a place across."""
    out = min(1, abs(left + SIZE / 2 - MIDDLE) / FLOOR_RADIUS)
    return int(EDGE + FLOOR_DIP * math.sqrt(1 - out * out)) - SIZE


def _limits():
    """Return the limits left, right and down, as the balls count lines."""
    left, right = [], []
    for line in range(256):
        top = line - HIDDEN
        if top < RIM:                   # above the glass: free to go
            sides = 0, 240 - SIZE
        else:
            sides = _sides(top)
        left.append(sides[0])
        right.append(sides[1])
    return left, right, [_floor(x) + HIDDEN for x in range(256)]


LEFT, RIGHT, FLOOR = _limits()          # by line, by line, by place across


def glass():
    """Return the pixels of the tumbler, as (x, line), half way along."""
    pixels = set()

    def arc(across, dip, line, lower=True, first=0.0, last=1.0):
        """Draw the front or back of an oval, or part of it."""
        for i in range(int(first * 720), int(last * 720) + 1):
            turn = math.pi * i / 720
            pixels.add((round(MIDDLE - 0.5 - (across - 0.5) * math.cos(turn)),
                        round(line + (dip if lower else -dip)
                              * math.sin(turn))))

    def side(sign, out, first, last):
        """Draw a line down one side, that far outside the inner face."""
        for line in range(first, last + 1):
            pixels.add((round(MIDDLE - 0.5
                              + sign * (radius(line) + out - 0.5)), line))

    for lower in (False, True):         # the rim: outer and inner edge
        arc(RIM_RADIUS + THICK, RIM_DIP + 2, RIM, lower)
        arc(RIM_RADIUS, RIM_DIP, RIM, lower)
    for sign in (-1, 1):
        side(sign, THICK, RIM, EDGE + BASE)
        side(sign, 0, RIM, EDGE)
    for line in (0, 1):                 # the floor, and under the base
        arc(FLOOR_RADIUS, FLOOR_DIP, EDGE + line)
        arc(FLOOR_RADIUS + THICK, FLOOR_DIP + 2, EDGE + BASE + line)
    inside = FLOOR_RADIUS - 3           # light caught in the base,
    arc(inside, FLOOR_DIP, EDGE + 5, first=0.10, last=0.38)
    arc(inside, FLOOR_DIP, EDGE + 6, first=0.14, last=0.30)
    arc(inside, FLOOR_DIP, EDGE + 5, first=0.72, last=0.86)
    for out in (1.5, 2.5):              # in the sides,
        side(-1, out, RIM + 14, RIM + 70)
        side(1, out, EDGE - 56, EDGE - 14)
    for out in (-9, -10, -11):          # and long reflections in front
        side(-1, out, RIM + 24, RIM + 66)
    side(-1, -10, RIM + 72, RIM + 80)
    side(-1, -14, RIM + 24, RIM + 58)
    side(1, -9, RIM + 24, RIM + 50)
    return pixels


GLASS = glass()


def _round(value):
    """Round to the nearest whole number."""
    return math.floor(value + 0.5)


# Tipping. A place (x, line) in the upright glass goes to
#     x * cos - line * sin + ACROSS,  x * sin + line * cos - UP - lifted
# The Z80 adds up x * sin in steps of 1/256, so do the same here.
SINES = [_round(256 * math.sin(math.radians(n * TURN))) for n in range(POSES)]
COSINES = [_round(256 * math.cos(math.radians(n * TURN)))
           for n in range(POSES)]


def times(n, step):
    """Return n * step / 256 to the nearest whole number."""
    return n * step + 128 >> 8


def _pose(n):
    """Return ACROSS and UP for the top left corner of a ball."""
    x, line = PIVOT[0] - SIZE // 2, PIVOT[1] - SIZE // 2
    return (x - times(x, COSINES[n]) + times(line, SINES[n])
            - _round(DRIFT * n),
            times(x, SINES[n]) + times(line, COSINES[n]) - line)


ACROSS, UP = zip(*map(_pose, range(POSES)))
_PULL = [math.radians(min(90, n * TURN * LEAD)) for n in range(POSES)]
PULL_ALONG = [_round(TIP_GRAVITY * math.sin(a)) for a in _PULL]
PULL_DOWN = [_round(TIP_GRAVITY * math.cos(a)) for a in _PULL]
# How far the glass has risen, by update while it tips; and how far below
# its place the next one still is. Even, as the Z80 copies two lines at once
_ALL = POSES * HOLD
LIFTED = [_round(205 * (n / _ALL) ** 2.1) for n in range(1, _ALL + 1)]
BELOW = [2 * _round(RISE_FROM / 4 * (1 + math.cos(math.pi * n / RISE_BY)))
         for n in range(1, RISE_BY + 1)]


def _outline():
    """Return the plain tumbler that tips, as lists of joined places."""
    def arc(across, dip, line, parts, first=0.0, last=1.0):
        """Return places along the front of an oval; or all round it."""
        turns = [math.pi * (first + (last - first) * i / parts)
                 for i in range(parts + 1)]
        return [(MIDDLE - 0.5 - across * math.cos(a),
                 line + dip * math.sin(a)) for a in turns]

    wide, low = RIM_RADIUS + THICK - 0.5, FLOOR_RADIUS + THICK - 0.5
    base = EDGE + BASE
    return [arc(wide, RIM_DIP + 2, RIM, RIM_PARTS, 0, 2),
            arc(low, FLOOR_DIP + 2, base, 6),
            arc(low - THICK / 2, FLOOR_DIP + 1, EDGE, 6),
            [(MIDDLE - 0.5 - wide, RIM), (MIDDLE - 0.5 - low, base)],
            [(MIDDLE - 0.5 + wide, RIM), (MIDDLE - 0.5 + low, base)]]


def _strokes(n):
    """Return the lines of a pose: (x, line, length, step, way).

    Each goes up from its lower end, one pixel at a time: up if steep, or
    else along. The other direction moves by step / 256. way is 0 for steep
    and to the right, 1 steep and left, 2 flat and right, 3 flat and left.
    """
    sine, cosine = SINES[n] / 256, COSINES[n] / 256
    strokes = []
    for places in _outline():
        turned = []
        for x, line in places:
            x, line = x - PIVOT[0], line + HIDDEN - PIVOT[1]
            turned.append((_round(PIVOT[0] - DRIFT * n
                                  + x * cosine - line * sine),
                           _round(PIVOT[1] + x * sine + line * cosine)))
        for (x1, y1), (x2, y2) in zip(turned, turned[1:]):
            if y1 < y2:
                x1, y1, x2, y2 = x2, y2, x1, y1
            along, up = abs(x2 - x1), y1 - y2
            length = max(along, up)
            if length:                  # it always is, so far
                step = min(255, _round(256 * min(along, up) / length))
                strokes.append((x1, y1, length, step,
                                2 * (along > up) + (x2 < x1)))
    return strokes


STROKES = [_strokes(n) for n in range(POSES)]


def stroke_pixels(stroke, lifted):
    """Return the places of a line that are in the buffer, x and line."""
    x, line, length, step, way = stroke
    line -= lifted
    part, out = 128, []
    for _ in range(length):
        if line < 0:
            break
        out.append((x, line))
        part += step
        more, part = divmod(part, 256)
        side = -1 if way & 1 else 1
        if way < 2:
            line -= 1
            x += side * more
        else:
            x += side
            line -= more
    return out


def glass_lines(below=0):
    """Return the upright tumbler as 192 numbers of 256 bits, by line."""
    lines = [0] * 192
    for x, line in GLASS:
        if line + below < 192:
            lines[line + below] |= 1 << 255 - x
    return lines


class Particle:
    """One ball: position, velocity and pressure level."""

    def __init__(self, x, y):
        self.x, self.y = x, y
        self.vx = self.vy = self.level = 0


def poured(number):
    """Return a ball that is just coming in above the screen."""
    ball = Particle(POUR_X[number] * 256, POUR_Y * 256)
    ball.vx, ball.vy = POUR_VX[number], POUR_VY
    return ball


class Liquid:
    """The whole tumbler."""

    def __init__(self):
        self.drops = []
        self.time = RISE_AT
        self.most_push = self.most_density = 0  # the worst so far

    def sort(self):
        """Stable insertion sort by whole pixels of x."""
        self.drops.sort(key=lambda p: p.x >> 8)

    def forces(self):
        """Visit each close pair once; return pushes and new levels."""
        count = len(self.drops)
        px, py, density = [0] * count, [0] * count, [0] * count
        for i, p in enumerate(self.drops):
            for j in range(i + 1, count):
                q = self.drops[j]
                dx = (q.x >> 8) - (p.x >> 8)
                if dx >= REACH:
                    break
                dy = (q.y >> 8) - (p.y >> 8)
                if abs(dy) >= REACH:
                    continue
                index = abs(dy) * 16 + dx
                if not WEIGHT[index]:
                    continue
                level = p.level + q.level
                along = PUSH_X[level][index]
                down = PUSH_Y[level][index] * (1 if dy >= 0 else -1)
                # Friction: neighbours share some of their speed difference.
                along -= (q.vx >> 7) - (p.vx >> 7)
                down -= (q.vy >> 7) - (p.vy >> 7)
                px[i], px[j] = px[i] - along, px[j] + along
                py[i], py[j] = py[i] - down, py[j] + down
                density[i] += WEIGHT[index]
                density[j] += WEIGHT[index]
        self.most_push = max(self.most_push, *map(abs, px + py))
        self.most_density = max(self.most_density, *density)
        # The Z80 adds up in bytes and does not check
        assert max(density) < 256, 'density overflows'
        assert all(-128 <= v <= 127 for v in px + py), 'a push overflows'
        return px, py, density

    def tick(self, shove=None):
        """One update. A test can shove the balls along itself."""
        if self.time == END_AT:
            self.time = 0
        number, wait = divmod(self.time, POUR_GAP)
        if number < COUNT and not wait:
            self.drops.append(poured(number))
        if self.time == RISE_AT:        # out of sight: use them again
            self.drops = []
        self.time += 1
        if not self.drops:
            return
        self.sort()
        px, py, density = self.forces()
        # The balls are simulated as if the glass stood still and upright.
        # When it tips, what turns is the direction in which they fall.
        push, down, ceiling = 0, GRAVITY, 0
        if self.time > TIP_AT:
            pose = (self.time - 1 - TIP_AT) // HOLD
            push, down = PULL_ALONG[pose], PULL_DOWN[pose]
            ceiling = BELOW_RIM + HIDDEN    # no ball falls out
            assert all(p.y >> 8 >= ceiling for p in self.drops)
        if shove is not None:
            push = shove
            ceiling = BELOW_RIM + HIDDEN
        for n, p in enumerate(self.drops):
            p.level = LEVEL[density[n]]
            line = p.y >> 8
            p.vx, p.x = self.slide(p.vx, p.x, px[n], push,
                                   LEFT[line], RIGHT[line], TOP_SPEED)
            p.vy, p.y = self.slide(p.vy, p.y, py[n], down,
                                   ceiling, FLOOR[p.x >> 8], TOP_FALL)

    @staticmethod
    def slide(speed, place, push, force, low, high, top):
        """Move along one axis; hitting the glass stops the ball."""
        speed = s16(speed + 16 * push + force)
        speed = s16(speed - 4 * (speed >> 8))
        if speed >> 8 >= top:
            speed = top * 256
        elif speed >> 8 < -top:
            speed = -top * 256
        place = (place + speed) % 65536
        if place >> 8 < low:
            return 0, low * 256
        if place >> 8 >= high:
            return 0, high * 256
        return speed, place


def places(liquid):
    """Return where each ball is on the screen; line counts from HIDDEN."""
    done = liquid.time - 1              # the update that has been made
    if not TIP_AT <= done < RISE_AT:
        return [(p.x >> 8, p.y >> 8) for p in liquid.drops]
    tipped = done - TIP_AT
    n = tipped // HOLD
    return [(times(p.x >> 8, COSINES[n]) - times(p.y >> 8, SINES[n])
             + ACROSS[n],
             times(p.x >> 8, SINES[n]) + times(p.y >> 8, COSINES[n])
             - UP[n] - LIFTED[tipped]) for p in liquid.drops]


def draw(liquid):
    """Return the display file and colours for one frame."""
    done = liquid.time - 1
    if TIP_AT <= done < RISE_AT:
        lines = [0] * 192
        tipped = done - TIP_AT
        for stroke in STROKES[tipped // HOLD]:
            for x, line in stroke_pixels(stroke, LIFTED[tipped]):
                assert 0 <= x < 256 and line < 192 + HIDDEN
                if line >= HIDDEN:
                    lines[line - HIDDEN] |= 1 << 255 - x
    else:
        lines = glass_lines(BELOW[done - RISE_AT] if done >= RISE_AT else 0)
    for x, y in places(liquid):         # where balls overlap, both show
        if y < 0:                       # out of the buffer
            continue
        assert 0 <= x <= 256 - SIZE and y <= 192 + HIDDEN - SIZE
        for line, row in enumerate(BALL, y - HIDDEN):
            if line >= 0:
                bits = int(row.replace('.', '0').replace('#', '1'), 2)
                lines[line] |= bits << 256 - SIZE - x
    screen = bytearray(6144)
    for y, line in enumerate(lines):
        start = (y & 0xC0) << 5 | (y & 7) << 8 | (y & 0x38) << 2
        screen[start:start + 32] = line.to_bytes(32, 'big')
    return bytes(screen) + bytes((WHITE,)) * 768
