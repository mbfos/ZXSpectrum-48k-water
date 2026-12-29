"""Check the Z80 liquid against its Python reference model.

Runs the finished program. After every update it compares every drop and
the whole screen byte for byte, and times each stage with contended
memory included. An update must be done before its frames are up, or the
picture would be late. It can save the screens, and how long each was
shown.
"""
import faulthandler
import json
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
sys.path[:0] = [str(ROOT / 'tools' / 'liquid'), str(Path(__file__).parent)]

import liquid_model as lm  # noqa: E402
from spectrum import FRAME, Spectrum, read_symbols  # noqa: E402

STAGES = ('Sort_Drops', 'Push_Drops', 'Move_Drops', 'Liquid_Draw',
          'Wait_Frame', 'Show_Now')

ON_TIME = 1000                          # T into a frame a picture may start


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


def model_drops(liquid):
    """Return the model's drops in the same order as drops()."""
    return [getattr(p, name) % 65536 for name in
            ('x', 'y', 'vx', 'vy', 'level') for p in liquid.drops]


def check_tables(zx, sym):
    """Compare every table in memory, as the scene does not read it all."""
    levels = [sym['LEVEL_BASE'] + level for level in lm.LEVEL]
    want = [v % 256 for table in lm.PUSH_X + lm.PUSH_Y +
            [lm.WEIGHT, levels, lm.FIRST_SWAYS, lm.SWAYS,
             lm.LEFT, lm.RIGHT, lm.FLOOR] for v in table]
    compare('tables', zx.mem[sym['Pages']:sym['Pages'] + len(want)], want, 0)


def glass_data(zx, sym):
    """Return the glass in memory, without the counts that change.

    An interrupt while SP reads the data could damage it.
    """
    data = {i: zx.mem[i] for first, last in (
        ('Glass_List', 'High_End'), ('Glass_Middle', 'Middle_End'),
        ('Low_Start', 'Low_End')) for i in range(sym[first], sym[last])}
    for shift in range(4):
        glass = sym[f'Glass_{shift}']
        for n in range(zx.mem[glass + sym['GLASS_COLUMNS']]):
            del data[glass + sym['GLASS_SIZE'] + n * sym['SIDE_SIZE']
                     + sym['SIDE_WET']]
    return list(data.values())


def main():
    """test_liquid.py program.bin symbols updates [frames times.json]"""
    sym = read_symbols(sys.argv[2])
    updates = int(sys.argv[3])
    zx = Spectrum(sys.argv[1], sym['Low_Start'], sym['Start'])
    zx.run_to(sym['Main_Loop'])
    check_tables(zx, sym)
    glass = glass_data(zx, sym)
    liquid, frames, costs = lm.Liquid(), bytearray(), {}
    work, shown, late = [], [], 0
    for update in range(updates):
        if liquid.time == lm.END_AT:
            liquid = lm.Liquid()
        liquid.tick()
        begin = zx.time
        times = [zx.run_to(sym[stage]) for stage in STAGES]
        compare('drops', drops(zx, sym), model_drops(liquid), update)
        ended = liquid.time == lm.END_AT        # then it plays again
        times.append(zx.run_to(sym['Restart' if ended else 'Main_Loop']))
        for i, stage in enumerate(STAGES):
            costs.setdefault(stage, []).append(times[i + 1] - times[i])
        idle = times[5] - times[4]      # waiting for the television
        work.append(times[-1] - begin - idle)
        if shown:
            late += times[5] % FRAME > ON_TIME
        shown.append(times[5])
        screen = zx.screen()
        compare('screen', screen[:-1], lm.draw(liquid), update)
        frames += screen
        if any(zx.mem[sym['Buffer']:sym['Buffer'] + 32 * 256]):
            sys.exit(f'FAIL update {update}: buffer was not cleared')
        if ended and update + 1 < updates:
            zx.run_to(sym['Main_Loop'])
    compare('glass data', glass_data(zx, sym), glass, updates)
    print(f'PASS {updates} updates: every drop and the picture identical')
    for stage, values in costs.items():
        if stage != 'Wait_Frame':
            print(f'  from {stage:13s} mean {sum(values) / updates:7.0f} T, '
                  f'worst {max(values):6d} T')
    mean, most = sum(work) / updates, max(work)
    print(f'  work in an update: mean {mean:.0f} T = {mean / FRAME:.2f} '
          f'frames, worst {most} T = {most / FRAME:.2f} (update '
          f'{work.index(most)})')
    gaps = [b - a for a, b in zip(shown, shown[1:])]
    print(f'  {50 * FRAME * len(gaps) / sum(gaps):.1f} fps; late pictures: '
          f'{late}; most push {liquid.most_push}, density '
          f'{liquid.most_density}')
    over = [w for w in work if w > sym['PACE'] * FRAME]
    print(f'  updates over {sym["PACE"]} frames: {len(over)}')
    if len(sys.argv) > 4:
        Path(sys.argv[4]).write_bytes(frames)
        Path(sys.argv[5]).write_text(json.dumps(gaps + gaps[-1:]))
    if late:
        sys.exit('FAIL: some pictures were late')


if __name__ == '__main__':
    faulthandler.dump_traceback_later(60, exit=True)    # if it hangs
    main()
