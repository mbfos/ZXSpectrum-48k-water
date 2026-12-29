"""Reference model of the liquid (the definition of "correct").

Physics: a one-pass form of double density relaxation (Clavet, Beaudoin
and Poulin 2005). Each particle carries a pressure level from the last
update, so density and forces come out of a single visit to each pair.

Positions and velocities are 8.8 fixed point pixels. Pushes add up in
signed bytes of 1/16 pixel. The Z80 must reproduce every value exactly.
"""
import math

COUNT = 80
REACH = 14                              # particles closer than this interact
LEFT, RIGHT, FLOOR = 54, 194, 171       # limits for particle centres
CEILING = 16
ACROSS = 8                              # drops in a row of the first block
GRAVITY = 70                            # 0.27 pixels per update squared
TOP_SPEED = 6                           # pixels per update
BLOB, RISE = 6.5, 14                    # radius of a drop; how far above its
                                        # place its top line is drawn
SLIDE_AT, END_AT = 20, 144              # timetable, in updates
SWAY, PACE = 44, 3                      # pixels either way; turn per update
WALL_1, WALL_2, WALL_TOP = 46, 200, 24  # glass, 2 pixels thick, in mid-screen

STIFFNESS, NEAR, REST = 1.0, 3.5, 1.0
FORCE = 1.0                             # overall strength of the pushes
PULL, STEP = 0.3, 0.35                  # weakest pressure; one level

LAST_ROW = 20                           # screen row of the deepest water

TOUCHING = 16                           # density from a touching drop
GLASS, WATER = 0x47, 0x45               # white, and one flat cyan


def s8(v):
    """Wrap to a signed byte."""
    return (v + 128) % 256 - 128


def s16(v):
    """Wrap to a signed 16-bit word."""
    return (v + 32768) % 65536 - 32768


def nearness(dx, dy):
    """Return 1 for particles touching, falling to 0 at REACH."""
    return max(0.0, 1 - math.hypot(dx, dy) / REACH)


def _push(level, along, across):
    """Return one particle's push along an axis, in 1/16 pixel."""
    q = nearness(along, across)
    pressure = level * STEP - 2 * PULL
    size = (pressure * q + NEAR * q * q) / 2
    if along or across:
        size *= along / math.hypot(along, across)
    else:                               # in the same place: part diagonally
        size *= math.sqrt(0.5)
    return max(-60, min(60, math.floor(8 * FORCE * size + 0.5)))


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
    """One drop: position, velocity and pressure level."""

    def __init__(self, x, y):
        self.x, self.y = x, y
        self.vx = self.vy = self.level = 0


def start_particles():
    """Return a tall block of liquid, held at the left, sorted by x."""
    drops = []
    for i in range(COUNT):
        row, col = divmod(i, ACROSS)
        x = LEFT + 2 + (11 * col + 3 * (row % 2)) * REACH // 16
        y = FLOOR - 1 - 10 * row * REACH // 16
        drops.append(Particle(x * 256, y * 256))
    drops.sort(key=lambda p: p.x >> 8)
    return drops


class Liquid:
    """The whole tank."""

    def __init__(self):
        self.drops = start_particles()
        self.time = 0
        self.offset = SWAYS[0]
        self.pairs = self.looks = self.swaps = 0

    def sort(self):
        """Stable insertion sort by whole pixels of x."""
        drops = self.drops
        for i in range(1, COUNT):
            while i and drops[i - 1].x >> 8 > drops[i].x >> 8:
                drops[i - 1], drops[i] = drops[i], drops[i - 1]
                i -= 1
                self.swaps += 1

    def forces(self):
        """Visit each close pair once; return pushes and new levels."""
        px, py, density = [0] * COUNT, [0] * COUNT, [0] * COUNT
        for i, p in enumerate(self.drops):
            for j in range(i + 1, COUNT):
                q = self.drops[j]
                dx = (q.x >> 8) - (p.x >> 8)
                if dx >= REACH:
                    break
                self.looks += 1
                dy = (q.y >> 8) - (p.y >> 8)
                if abs(dy) >= REACH:
                    continue
                index = abs(dy) * 16 + dx
                if not WEIGHT[index]:
                    continue
                self.pairs += 1
                level = p.level + q.level
                along = PUSH_X[level][index]
                down = PUSH_Y[level][index] * (1 if dy >= 0 else -1)
                # Friction: neighbours share some of their speed difference.
                along -= (q.vx >> 7) - (p.vx >> 7)
                down -= (q.vy >> 7) - (p.vy >> 7)
                px[i], px[j] = s8(px[i] - along), s8(px[j] + along)
                py[i], py[j] = s8(py[i] - down), s8(py[j] + down)
                density[i] += WEIGHT[index]
                density[j] += WEIGHT[index]
        assert max(density) < 256       # the Z80 does not check
        return px, py, density

    def tick(self):
        """One update."""
        self.sort()
        px, py, density = self.forces()
        # The tank slides like a weight on a spring. In the tank, that is
        # felt as a force that follows its distance from the middle.
        push = 0
        if self.time >= SLIDE_AT:
            far = SWAYS[(self.time - SLIDE_AT) * PACE % 256]
            self.offset = far
            push = far + (far >> 2) + (far >> 3)
        for n, p in enumerate(self.drops):
            p.level = LEVEL[density[n]]
            p.vx, p.x = self.slide(p.vx, p.x, px[n], push, LEFT, RIGHT)
            p.vy, p.y = self.slide(p.vy, p.y, py[n], GRAVITY, CEILING, FLOOR)
        self.time += 1

    @staticmethod
    def slide(speed, place, push, force, low, high):
        """Move along one axis; hitting a wall stops the drop."""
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


def blob_rows():
    """Return (first, last) pixel offsets for each line of a drop."""
    halves = [math.floor(math.sqrt(BLOB ** 2 - dy ** 2))
              for dy in range(-int(BLOB), int(BLOB) + 1)]
    return [(-half, half - 1) for half in halves]


BLOB_ROWS = blob_rows()


def draw(liquid):
    """Return the display file and colours for one frame."""
    lines = [0] * 192                   # 256-bit numbers, one per line
    for p in liquid.drops:
        x, y = (p.x >> 8) + liquid.offset, (p.y >> 8) - RISE
        for dy, (first, last) in enumerate(BLOB_ROWS):
            width = last - first + 1
            lines[y + dy] |= ((1 << width) - 1) << (255 - x - last)
    bottom = (LAST_ROW + 1) * 8
    lines[bottom:] = [0] * (192 - bottom)
    colours = [WATER] * (32 * (LAST_ROW + 1)) + [GLASS] * 32 + [0] * 64
    walls = WALL_1 + liquid.offset, WALL_2 + liquid.offset
    for wall in walls:                  # white down to the water
        for row in range(WALL_TOP // 8, LAST_ROW + 1):
            if any(line >> 248 - (wall & 0xF8) & 255
                   for line in lines[row * 8:row * 8 + 8]):
                break
            colours[row * 32 + (wall >> 3)] = GLASS
    for y in range(WALL_TOP, bottom):
        for wall in walls:
            lines[y] |= 3 << 254 - wall
    width = walls[1] + 2 - walls[0]
    for y in (bottom, bottom + 1):
        lines[y] = ((1 << width) - 1) << 256 - walls[0] - width
    screen = bytearray(6144)
    for y, line in enumerate(lines):
        start = (y & 0xC0) << 5 | (y & 7) << 8 | (y & 0x38) << 2
        screen[start:start + 32] = line.to_bytes(32, 'big')
    return bytes(screen) + bytes(colours)
