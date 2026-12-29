"""Check the Z80 liquid against its Python reference model.

Runs the finished program. After every update it compares every drop and
the whole screen byte for byte, and times each stage with contended
memory included. An update moves the balls for the next picture, copies
the last one to the screen, and draws the next. All that must be done
before its two frames are up, or a picture would be late. It can save the
screens, and how long each was shown.
"""
import faulthandler
import json
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
sys.path[:0] = [str(ROOT / 'tools' / 'liquid'), str(Path(__file__).parent)]

import liquid_model as lm  # noqa: E402
from spectrum import FRAME, Spectrum, read_symbols  # noqa: E402

STAGES = ('Frame_Start', 'Show_Now', 'Shown_Now', 'Main_Loop')
WORK = 'move', 'copy', 'draw'           # what is done from each to the next

ON_TIME = 1000                          # T into a frame an update may start
PACE = 2                                # frames for each


def compare(name, got, want, update):
    """Stop with a clear message if two lists differ."""
    where = [i for i, (a, b) in enumerate(zip(got, want)) if a != b]
    if where or len(got) != len(want):
        first = where[0] if where else min(len(got), len(want))
        sys.exit(f'FAIL update {update}: {name} differs in {len(where)} '
                 f'places, first at {first}: Z80 {got[first:first + 1]}, '
                 f'model {want[first:first + 1]}')


def drops(zx, sym):
    """Return x, y, speeds and level of every drop, like the model's."""
    def page(name, offset=0):
        """Return one property of every drop."""
        start = sym[name] + offset
        return zx.mem[start:start + zx.mem[sym['Count']]]

    out = []
    for low, high in ((page('Drop_XL'), page('Drop_X')),
                      (page('Drop_YL'), page('Drop_Y')),
                      (page('Drop_VX'), page('Drop_VX', 256)),
                      (page('Drop_VY'), page('Drop_VY', 256))):
        out += [a + 256 * b for a, b in zip(low, high)]
    return out + [level - sym['LEVEL_BASE'] for level in page('Drop_Level')]


def part(liquid):
    """Return how much of drops() to compare: levels may be half done.

    They are, in the first of two tipped pictures. The last of all is one
    of those, and the balls are not used again after it.
    """
    half_done = liquid.time > lm.TIP_AT and not liquid.halfway
    return -len(liquid.drops) or None if half_done else None


def model_drops(liquid):
    """Return the model's drops in the same order as drops()."""
    return [getattr(p, name) % 65536 for name in
            ('x', 'y', 'vx', 'vy', 'level') for p in liquid.drops]


def check_tables(zx, sym):
    """Compare every table in memory, as the scene does not read it all."""
    levels = [sym['LEVEL_BASE'] + level for level in lm.LEVEL]
    want = [v % 256 for table in lm.PUSH_X + lm.PUSH_Y +
            [lm.WEIGHT, levels, lm.LEFT, lm.RIGHT, lm.FLOOR] for v in table]
    compare('tables', zx.mem[sym['Pages']:sym['Pages'] + len(want)], want, 0)


def glass_data(zx, sym):
    """Return the picture, lines and code of the glass that are in memory.

    An interrupt while SP reads data could damage it, and Show changes its
    own code but must put it back.
    """
    out = zx.mem[sym['Glass_High']:sym['Tops']]
    for page in range(sym['Drops'], sym['High_End'], 256):  # in the gaps
        out += zx.mem[page + 0x20:page + 0x80]
        out += zx.mem[page + 0xA0:page + 0x100]
    out += zx.mem[sym['Spans']:sym['Spans_End']]
    for col in range(sym['ART_COLUMNS']):
        start = sym['Art'] + col * 256 + sym['ART_LINE']
        out += zx.mem[start:start + sym['ART_LINES']]
    return out + zx.mem[sym['Show_Hidden']:sym['FILL_EXIT']]


def main():
    """test_liquid.py program.bin symbols updates [frames times.json]"""
    sym = read_symbols(sys.argv[2])
    updates = int(sys.argv[3])
    zx = Spectrum(sys.argv[1], sym['Image'], sym['Start'])
    zx.run_to(sym['Main_Loop'])
    check_tables(zx, sym)
    glass = glass_data(zx, sym)
    liquid, frames, costs = lm.Liquid(), bytearray(), {}
    liquid.tick()                       # the first picture is ready
    ready, phase, starts, late = lm.draw(liquid), 'rise', [], 0
    for update in range(updates):
        times = [zx.run_to(sym[STAGES[0]]), zx.run_to(sym[STAGES[1]])]
        # The balls are now moved for the next picture
        liquid.tick()
        compare('drops', drops(zx, sym)[:part(liquid)],
                model_drops(liquid)[:part(liquid)], update)
        times.append(zx.run_to(sym[STAGES[2]]))
        screen = zx.screen()
        compare('screen', screen[:-1], ready, update)
        frames += screen
        if any(zx.mem[sym['Buffer']:sym['Buffer'] + 32 * 256]):
            sys.exit(f'FAIL update {update}: buffer was not cleared')
        times.append(zx.run_to(sym[STAGES[3]]))
        ready = lm.draw(liquid)
        for name, a, b in zip(WORK, times, times[1:]):
            costs.setdefault((phase, name), []).append(b - a)
        costs.setdefault((phase, 'all'), []).append(times[-1] - times[0])
        phase = ('pour', 'tip', 'rise')[
            (liquid.time > lm.TIP_AT) + (liquid.time > lm.RISE_AT)]
        starts.append(times[0])
        if update:                      # each on its own frame, on time
            late += (starts[-1] % FRAME > ON_TIME or
                     round((starts[-1] - starts[-2]) / FRAME) != PACE)
    compare('glass data', glass_data(zx, sym), glass, updates)
    print(f'PASS {updates} updates: every drop and the picture identical')
    for phase in 'pour', 'tip', 'rise':
        used = costs[phase, 'all']
        print(f'  {phase:4s} {50 / PACE:4.1f} fps: '
              f'{sum(used) / len(used) / FRAME:.2f} frames mean, '
              f'{max(used) / FRAME:.2f} worst, of {PACE}')
        for name in WORK:
            values = costs[phase, name]
            print(f'       {name}  {sum(values) / len(values):7.0f} T, '
                  f'worst {max(values):6d}')
    gaps = [b - a for a, b in zip(starts, starts[1:])]
    print(f'  late pictures: {late}; most push {liquid.most_push}, density '
          f'{liquid.most_density}')
    if len(sys.argv) > 4:
        Path(sys.argv[4]).write_bytes(frames)
        Path(sys.argv[5]).write_text(json.dumps(gaps + gaps[-1:]))
    if late:
        sys.exit('FAIL: some pictures were late')


if __name__ == '__main__':
    faulthandler.dump_traceback_later(60, exit=True)    # if it hangs
    main()
