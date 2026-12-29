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

COUNT = 20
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
RIM, EDGE = 46, 160                     # line of the rim; of the floor's ends
RIM_RADIUS, FLOOR_RADIUS = 56, 44       # inside the glass
RIM_DIP, FLOOR_DIP = 6, 6               # how much the curves dip in front
THICK, BASE = 4, 2                      # glass at the sides, and below
BELOW_RIM = 56                          # first row under the rim's front
WATER_END = 168                         # first line below the balls
HIDDEN = 16                             # lines above the screen
GUARD = 56                              # pixels to its left, never shown

GRAVITY = 24                            # 0.09 pixels per update squared
TOP_SPEED, TOP_FALL = 3, 5              # pixels per update, along and down

# The scene, in updates, goes round for ever. The balls are poured in from
# the left, one every POUR_GAP updates, and settle. The glass then tips and
# rises off the top of the screen with them. An empty one follows it up from
# below, and is part of the way when the first has gone.
POUR_GAP = 4
POUR_X = [79 + n * 7 % 3 for n in range(COUNT)]             # not too regular
POUR_VX = [385 + n * 11 % 31 for n in range(COUNT)]         # 1/256 pixel
POUR_Y, POUR_VY = HIDDEN - 12, 4 * 256
TIP_AT = POUR_GAP * COUNT + 50
RIM_PARTS = 12                          # lines that make the tipped rim
TIP_BY = 121                            # the last picture shows no more of it
TILT, EASE = 60, 0.3                    # degrees in all; it turns faster and
                                        # faster for this part of the time
RISE_AT = TIP_AT + TIP_BY
RISE_WITH = 66                          # picture of the tip when one follows
RISE_FROM, RISE_FRAMES = 155, 163       # lines below its place; TV frames
RISE_SEEN = TIP_BY - RISE_WITH          # updates done by then
RISE_BY = (RISE_FRAMES + 1) // 2        # the first glass takes all of these
END_AT = RISE_AT + RISE_BY
# While it tips, the balls are moved in every other picture only, and shown
# half way in between. So they fall faster. What pulls them turns further
# than the glass, or else they hardly slide.
TIP_GRAVITY, LEAD = 107, 2.0
PIVOT = MIDDLE, 109 + HIDDEN            # the glass turns about this place
DRIFT = 30                              # pixels to the left, evenly
LEFT_FROM, LEFT_BY = 57, 85             # update when it goes left faster; how
                                        # far, so that its lip is at the pour

STIFFNESS, NEAR, REST = 1.0, 12.0, 1.0
FORCE = 2.0                             # overall strength of the pushes
DRAG = 9                                # neighbours share 1/32 of the difference
                                        # in their speeds: 2 ** (4 - DRAG)
LEAST_BOUNCE = 96                       # 1/256 pixel; a slower ball stops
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


def _round(value):
    """Round to the nearest whole number."""
    return math.floor(value + 0.5)


def times(n, step):
    """Return n * step / 256 to the nearest whole number."""
    return n * step + 128 >> 8


def _angle(n):
    """Return how far the glass is tipped in a picture, in radians."""
    part = n / (TIP_BY - 1)
    part = part * part / 2 / EASE if part < EASE else part - EASE / 2
    return math.radians(TILT * part / (1 - EASE / 2))


# Tipping. How far the glass has risen, by picture; how far it has gone to
# the left; and how far below its place the next one still is, which slows
# down. The glass is drawn from the exact ones, the balls from whole pixels.
_RISEN = [205 * (n / 126) ** 2.1 for n in range(TIP_BY)]
_GONE = [DRIFT * n / (TIP_BY - 1) + LEFT_BY * (
    max(0, n - LEFT_FROM) / (TIP_BY - 1 - LEFT_FROM)) ** 1.7
         for n in range(TIP_BY)]
LIFTED, LEFT_GONE = [_round(v) for v in _RISEN], [_round(v) for v in _GONE]
BELOW = [_round(RISE_FROM * (1 - (2 * n + 1) / RISE_FRAMES) ** 1.6)
         for n in range(RISE_BY)]

# The angle of the glass changes in every picture. That of the balls changes
# in every other one: they are then off by less than half a pixel. A ball at
# (x, line) in the upright glass goes to
#     x * cos - line * sin + ACROSS - left,
#     x * sin + line * cos - UP - lifted
# The Z80 adds up x * sin in steps of 1/256, so do the same here.
POSES = (TIP_BY + 1) // 2
SINES = [_round(256 * math.sin(_angle(2 * n))) for n in range(POSES)]
COSINES = [_round(256 * math.cos(_angle(2 * n))) for n in range(POSES)]


def _pose(n):
    """Return ACROSS and UP for the top left corner of a ball."""
    x, line = PIVOT[0] - SIZE // 2, PIVOT[1] - SIZE // 2
    return (x - times(x, COSINES[n]) + times(line, SINES[n]),
            times(x, SINES[n]) + times(line, COSINES[n]) - line)


ACROSS, UP = zip(*map(_pose, range(POSES)))
_PULL = [min(math.pi / 2, LEAD * _angle(2 * n)) for n in range(POSES)]
PULL_ALONG = [_round(TIP_GRAVITY * math.sin(a)) for a in _PULL]
PULL_DOWN = [_round(TIP_GRAVITY * math.cos(a)) for a in _PULL]


def _outline():
    """Return the tumbler, a plain outline, as lists of joined places."""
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
            [(MIDDLE - 0.5 - wide, RIM), (MIDDLE - 0.5 - low, base)],
            [(MIDDLE - 0.5 + wide, RIM), (MIDDLE - 0.5 + low, base)]]


def _lines(n):
    """Return the lines of a tipped picture: (x, line, length, step, way).

    Each goes up from its lower end, one pixel at a time: up if steep, or
    else along. The other direction moves by step / 256. way is 0 for steep
    and to the right, 1 steep and left, 2 flat and right, 3 flat and left.
    """
    sine, cosine = math.sin(_angle(n)), math.cos(_angle(n))
    lines = []
    for places in _outline():
        turned = []
        for x, line in places:
            x, line = x - PIVOT[0], line + HIDDEN - PIVOT[1]
            turned.append((
                _round(PIVOT[0] + x * cosine - line * sine - _GONE[n]),
                _round(PIVOT[1] + x * sine + line * cosine - _RISEN[n])))
        for (x1, y1), (x2, y2) in zip(turned, turned[1:]):
            if y1 < y2:
                x1, y1, x2, y2 = x2, y2, x1, y1
            along, up = abs(x2 - x1), y1 - y2
            length = max(along, up)
            step = min(255, _round(256 * min(along, up) / max(1, length)))
            lines.append((x1, y1, length, step,
                          2 * (along > up) + (x2 < x1)))
    return lines


def stroke_pixels(stroke, top=HIDDEN):
    """Return the places of a line, x and line, as far up as top."""
    x, line, length, step, way = stroke
    part, out = 128, []
    for _ in range(length):
        if line < top:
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


def _strokes(lines):
    """Return the lines without what is above the screen."""
    found = [(x, line, len(stroke_pixels((x, line, length, step, way))),
              step, way) for x, line, length, step, way in lines]
    return [stroke for stroke in found if stroke[2]]


LINES = [_lines(n) for n in range(TIP_BY)]
STROKES = [_strokes(lines) for lines in LINES]
# The upright glass is the first of them, so nothing changes when it tips
GLASS = {(x, line - HIDDEN) for stroke in STROKES[0]
         for x, line in stroke_pixels(stroke)}


def glass_lines(below=0):
    """Return the upright tumbler as 192 numbers of 256 bits, by line."""
    lines = [0] * 192
    for x, line in GLASS:
        if line + below < 192:
            lines[line + below] |= 1 << 255 - x
    return lines


def bounce(speed):
    """Return the speed after hitting the glass: 3/4 of it, turned round."""
    return 0 if abs(speed) < LEAST_BOUNCE else (speed >> 2) - speed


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
        self.drops, self.before, self.halfway = [], [], False
        self.pushes = [], [], []
        self.time = RISE_AT             # the first glass comes up alone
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
                along -= (q.vx >> DRAG) - (p.vx >> DRAG)
                down -= (q.vy >> DRAG) - (p.vy >> DRAG)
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
            self.drops = []
        if self.time == RISE_AT and self.drops:     # not the first glass:
            self.time += RISE_SEEN      # it is on its way already
        number, wait = divmod(self.time, POUR_GAP)
        if number < COUNT and not wait:
            self.drops.append(poured(number))
        self.time += 1
        if self.time > RISE_AT:         # out of sight, until used again
            return
        tipping = self.time > TIP_AT
        self.halfway = tipping and (self.time - TIP_AT) % 2 == 0
        if not self.halfway:            # the first of two pictures only
            self.sort()                 # works out the pushes
            self.pushes = self.forces()
            for p, density in zip(self.drops, self.pushes[2]):
                p.level = LEVEL[density]
            if tipping:
                return
        self.before = [(p.x >> 8, p.y >> 8) for p in self.drops]
        px, py, _ = self.pushes
        # The balls are simulated as if the glass stood still and upright.
        # When it tips, what turns is the direction in which they fall.
        push, down, ceiling = 0, GRAVITY, 0
        if tipping:
            pose = (self.time - 1 - TIP_AT) // 2
            push, down = PULL_ALONG[pose], PULL_DOWN[pose]
            ceiling = BELOW_RIM + HIDDEN    # no ball falls out
            assert all(p.y >> 8 >= ceiling for p in self.drops)
        if shove is not None:
            push = shove
            ceiling = BELOW_RIM + HIDDEN
        for n, p in enumerate(self.drops):
            line = p.y >> 8
            p.vx, p.x = self.slide(p.vx, p.x, px[n], push,
                                   LEFT[line], RIGHT[line], TOP_SPEED)
            p.vy, p.y = self.slide(p.vy, p.y, py[n], down,
                                   ceiling, FLOOR[p.x >> 8], TOP_FALL)

    @staticmethod
    def slide(speed, place, push, force, low, high, top):
        """Move along one axis; a ball that hits the glass bounces."""
        speed = s16(speed + 16 * push + force)
        speed = s16(speed - 4 * (speed >> 8))
        if speed >> 8 >= top:
            speed = top * 256
        elif speed >> 8 < -top:
            speed = -top * 256
        place = (place + speed) % 65536
        if place >> 8 < low:
            return bounce(speed), low * 256
        if place >> 8 >= high:
            return bounce(speed), high * 256
        return speed, place


def places(liquid):
    """Return where each ball is on the screen; line counts from HIDDEN."""
    done = liquid.time - 1              # the update that has been made
    spots = [(p.x >> 8, p.y >> 8) for p in liquid.drops]
    if not TIP_AT <= done < RISE_AT:
        return spots
    if liquid.halfway:
        spots = [(x + a >> 1, y + b >> 1)
                 for (x, y), (a, b) in zip(spots, liquid.before)]
    tipped = done - TIP_AT
    n = tipped // 2
    return [(times(x, COSINES[n]) - times(y, SINES[n]) + ACROSS[n]
             - LEFT_GONE[tipped],
             times(x, SINES[n]) + times(y, COSINES[n]) - UP[n]
             - LIFTED[tipped]) for x, y in spots]


def draw(liquid):
    """Return the display file and colours for one frame."""
    done = liquid.time - 1
    if TIP_AT <= done < RISE_AT:
        lines, end = [0] * 192, 192
        tipped = done - TIP_AT
        if tipped >= RISE_WITH:         # the next glass, further down
            below = BELOW[tipped - RISE_WITH]
            lines, end = glass_lines(below), below & ~7
        for stroke in STROKES[tipped]:
            for x, line in stroke_pixels(stroke):
                assert -GUARD <= x < 256 and line < end + HIDDEN
                if x >= 0:
                    lines[line - HIDDEN] |= 1 << 255 - x
    else:
        lines = glass_lines(BELOW[done - RISE_AT] if done >= RISE_AT else 0)
        end = 192
    # Where balls overlap, both show
    for x, y in places(liquid) if done < RISE_AT else []:
        if y < 0:                       # out of the buffer
            continue
        assert -GUARD <= x < 256 - GUARD and y <= end + HIDDEN - SIZE
        for line, row in enumerate(BALL, y - HIDDEN):
            if line >= 0:
                bits = int(row.replace('.', '0').replace('#', '1'), 2)
                lines[line] |= (bits << 256 - SIZE - x) & (1 << 256) - 1
    screen = bytearray(6144)
    for y, line in enumerate(lines):
        start = (y & 0xC0) << 5 | (y & 7) << 8 | (y & 0x38) << 2
        screen[start:start + 32] = line.to_bytes(32, 'big')
    return bytes(screen) + bytes((WHITE,)) * 768
