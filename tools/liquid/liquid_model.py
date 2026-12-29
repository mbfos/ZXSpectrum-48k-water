"""Reference model of the liquid (the definition of "correct").

Physics: a one-pass form of double density relaxation (Clavet, Beaudoin
and Poulin 2005). Each ball carries a pressure level from the last
update, so density and forces come out of a single visit to each pair.

Positions and velocities are 8.8 fixed point pixels. A position is that
of the top left corner of the ball's picture. Pushes add up in signed
bytes of 1/16 pixel. The Z80 must reproduce every value exactly.
"""
import math

COUNT = 36
ACROSS = 5                              # balls in a row of the first block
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

WALL_1, WALL_2, WALL_TOP = 46, 200, 24  # glass, 2 pixels thick, in mid-screen
LAST_ROW = 20                           # screen row at the bottom of the tank
WATER_END = (LAST_ROW + 1) * 8          # first line below the balls
LEFT, RIGHT = WALL_1 + 2, WALL_2 - SIZE         # limits for places
CEILING, FLOOR = WALL_TOP, WATER_END - SIZE

GRAVITY = 24                            # 0.09 pixels per update squared
TOP_SPEED = 3                           # pixels per update; seen: 2.5
SLIDE_AT, END_AT = 54, 426              # timetable, in updates
SWAY = 44                               # pixels either way

STIFFNESS, NEAR, REST = 1.0, 12.0, 1.0
FORCE = 2.0                             # overall strength of the pushes
MOST = 32                               # largest push of one ball on another
PULL, STEP = 0.3, 0.35                  # weakest pressure; one level
TOUCHING = 16                           # density from a touching ball
GLASS = 0x47                            # bright white, for balls and glass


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
PUSH_X = [[_push(n, i & 15, i >> 4) for i in range(256)] for n in range(16)]
PUSH_Y = [[_push(n, i >> 4, i & 15) for i in range(256)] for n in range(16)]
WEIGHT = [math.floor(TOUCHING * nearness(i & 15, i >> 4) ** 2 + 0.5)
          for i in range(256)]
LEVEL = [max(0, min(7, math.floor(
    (max(-PULL, STIFFNESS * (n / TOUCHING - REST)) + PULL) / STEP + 0.5)))
    for n in range(256)]
# How far the tank is from the middle, by phase; even, so that a wall
# never lies across two bytes. It starts at the left.
SWAYS = [2 * math.floor(-SWAY / 2 * math.cos(n * math.pi / 128) + 0.5)
         for n in range(256)]


class Particle:
    """One ball: position, velocity and pressure level."""

    def __init__(self, x, y):
        self.x, self.y = x, y
        self.vx = self.vy = self.level = 0


def start_particles():
    """Return a tall block of balls, held at the left, sorted by x."""
    drops = []
    for i in range(COUNT):
        row, col = divmod(i, ACROSS)
        x = LEFT + 2 + (SIZE + 1) * col + 4 * (row % 2)
        y = FLOOR - 1 - SIZE * row
        drops.append(Particle(x * 256, y * 256))
    drops.sort(key=lambda p: p.x >> 8)
    return drops


class Liquid:
    """The whole tank."""

    def __init__(self):
        self.drops = start_particles()
        self.time = 0
        self.offset = SWAYS[0]
        self.most_push = self.most_density = 0  # the worst so far

    def sort(self):
        """Stable insertion sort by whole pixels of x."""
        self.drops.sort(key=lambda p: p.x >> 8)

    def forces(self):
        """Visit each close pair once; return pushes and new levels."""
        px, py, density = [0] * COUNT, [0] * COUNT, [0] * COUNT
        for i, p in enumerate(self.drops):
            for j in range(i + 1, COUNT):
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
        self.sort()
        px, py, density = self.forces()
        # The tank slides like a weight on a spring. In the tank, that is
        # felt as a force that follows its distance from the middle.
        push = 0
        if self.time >= SLIDE_AT:
            self.offset = SWAYS[(self.time - SLIDE_AT) % 256]
            push = self.offset >> 1
        if shove is not None:
            push = shove
        for n, p in enumerate(self.drops):
            p.level = LEVEL[density[n]]
            p.vx, p.x = self.slide(p.vx, p.x, px[n], push, LEFT, RIGHT)
            p.vy, p.y = self.slide(p.vy, p.y, py[n], GRAVITY, CEILING, FLOOR)
        self.time += 1

    @staticmethod
    def slide(speed, place, push, force, low, high):
        """Move along one axis; hitting a wall stops the ball."""
        speed = s16(speed + 16 * push + force)
        speed = s16(speed - 4 * (speed >> 8))
        if speed >> 8 >= TOP_SPEED:
            speed = TOP_SPEED * 256
        elif speed >> 8 < -TOP_SPEED:
            speed = -TOP_SPEED * 256
        place = (place + speed) % 65536
        if place >> 8 < low:
            return 0, low * 256
        if place >> 8 >= high:
            return 0, high * 256
        return speed, place


def draw(liquid):
    """Return the display file and colours for one frame."""
    lines = [0] * 192                   # 256-bit numbers, one per line
    for p in liquid.drops:              # where balls overlap, both show
        x, y = (p.x >> 8) + liquid.offset, p.y >> 8
        for dy, row in enumerate(BALL):
            bits = int(row.replace('.', '0').replace('#', '1'), 2)
            lines[y + dy] |= bits << 256 - SIZE - x
    walls = WALL_1 + liquid.offset, WALL_2 + liquid.offset
    for y in range(WALL_TOP, WATER_END):
        for wall in walls:
            lines[y] |= 3 << 254 - wall
    width = walls[1] + 2 - walls[0]
    for y in (WATER_END, WATER_END + 1):
        lines[y] = ((1 << width) - 1) << 256 - walls[0] - width
    screen = bytearray(6144)
    for y, line in enumerate(lines):
        start = (y & 0xC0) << 5 | (y & 7) << 8 | (y & 0x38) << 2
        screen[start:start + 32] = line.to_bytes(32, 'big')
    return bytes(screen) + bytes((GLASS,)) * 768
