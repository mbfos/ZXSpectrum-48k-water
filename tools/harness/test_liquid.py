"""Check the Z80 liquid against its Python reference model.

Runs the finished program. After every update it compares every drop and
the whole screen byte for byte, and times each stage with contended
memory included. It can save the screens, and how long each was shown.
"""
import json
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
sys.path[:0] = [str(ROOT / 'tools' / 'liquid'), str(Path(__file__).parent)]

import liquid_model as lm  # noqa: E402
from spectrum import FRAME, Spectrum, read_symbols  # noqa: E402

STAGES = ('Sort_Drops', 'Push_Drops', 'Move_Drops', 'Liquid_Draw', 'Show')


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
        return zx.mem[start:start + lm.COUNT]

    out = []
    for low, high in ((page('Drop_XL'), page('Drop_X')),
                      (page('Drop_YL'), page('Drop_Y')),
                      (page('Drop_VX'), page('Drop_VX', 256)),
                      (page('Drop_VY'), page('Drop_VY', 256))):
        out += [a + 256 * b for a, b in zip(low, high)]
    return out + list(page('Drop_Level'))


def model_drops(liquid):
    """Return the model's drops in the same order as drops()."""
    return [getattr(p, name) % 65536 for name in
            ('x', 'y', 'vx', 'vy', 'level') for p in liquid.drops]


def main():
    """test_liquid.py program.bin symbols updates [frames times.json]"""
    sym = read_symbols(sys.argv[2])
    updates = int(sys.argv[3])
    zx = Spectrum(sys.argv[1], sym['Start'], sym['Start'])
    zx.run_to(sym['Main_Loop'])
    liquid, frames, costs, totals = lm.Liquid(), bytearray(), {}, []
    for update in range(updates):
        if liquid.time == lm.END_AT:
            liquid = lm.Liquid()
        liquid.tick()
        begin = zx.time
        times = [zx.run_to(sym[stage]) for stage in STAGES]
        compare('drops', drops(zx, sym), model_drops(liquid), update)
        ended = liquid.time == lm.END_AT        # then it plays again
        times.append(zx.run_to(sym['Start' if ended else 'Main_Loop']))
        for i, stage in enumerate(STAGES):
            costs.setdefault(stage, []).append(times[i + 1] - times[i])
        totals.append(times[-1] - begin)
        screen = zx.screen()
        compare('screen', screen[:-1], lm.draw(liquid), update)
        frames += screen
        lines = 8 * (lm.LAST_ROW + 1)   # the mark below them stays
        if any(any(zx.mem[page:page + lines]) for page in range(
                sym['Buffer'], sym['Buffer'] + 32 * 256, 256)):
            sys.exit(f'FAIL update {update}: buffer was not cleared')
        if ended and update + 1 < updates:
            zx.run_to(sym['Main_Loop'])
    print(f'PASS {updates} updates: every drop and the picture identical')
    for stage, values in costs.items():
        print(f'  from {stage:13s} mean {sum(values) / updates:7.0f} T, '
              f'worst {max(values):6d} T')
    mean = sum(totals) / updates
    print(f'  whole update: mean {mean:.0f} T = {mean / FRAME:.2f} frames, '
          f'worst {max(totals) / FRAME:.2f} (update '
          f'{totals.index(max(totals))}) -> {50 * FRAME / mean:.1f} fps')
    if len(sys.argv) > 4:
        Path(sys.argv[4]).write_bytes(frames)
        Path(sys.argv[5]).write_text(json.dumps(totals))


if __name__ == '__main__':
    main()
