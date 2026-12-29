"""Shake the balls far harder than the tumbler does, and look for trouble.

The balls are poured in as usual. From when the glass slides, the Z80
and the model get the same random shoves. After every update all
balls and the picture must match, no total may overflow (the model stops
if one does), every ball must be inside the glass, and no two balls may
stay in the same place. It also times the updates.
"""
import faulthandler
import random
import sys

from test_liquid import compare, drops, glass_data, model_drops

import liquid_model as lm
from spectrum import FRAME, Spectrum, read_symbols

STUCK = 25                              # updates together that is too long
HOLD = lm.SLIDE_AT + 256                # the slide repeats from here


def main():
    """test_shaking.py program.bin symbols updates hardest_shove seed"""
    sym = read_symbols(sys.argv[2])
    updates, hardest, seed = map(int, sys.argv[3:6])
    rng = random.Random(seed)
    zx = Spectrum(sys.argv[1], sym['Low_Start'], sym['Start'])
    zx.run_to(sym['Main_Loop'])
    glass = glass_data(zx, sym)
    liquid, work, together, longest = lm.Liquid(), [], {}, 0
    shove = left = 0
    for update in range(updates):
        if liquid.time >= lm.SLIDE_AT:
            if not left:                # a new shove, for a random time
                shove = rng.randint(-hardest, hardest)
                left = rng.randint(3, 40)
            left -= 1
        if liquid.time == lm.END_AT - 1:    # play on without an end
            liquid.time = HOLD
            zx.mem[sym['Time']] = HOLD & 255
            zx.mem[sym['Time'] + 1] = HOLD >> 8
        begin = zx.time
        zx.run_to(sym['Move_One'])
        force = sym['Tilt_Force'] + 1
        zx.mem[force], zx.mem[force + 1] = shove & 255, shove >> 8 & 255
        liquid.tick(shove)
        ready = zx.run_to(sym['Wait_Frame'])
        compare('balls', drops(zx, sym), model_drops(liquid), update)
        show = zx.run_to(sym['Show_Now'])
        work.append(ready - begin + zx.run_to(sym['Main_Loop']) - show)
        compare('screen', zx.screen()[:-1], lm.draw(liquid), update)
        places = {}
        for p in liquid.drops:
            spot = x, y = p.x >> 8, p.y >> 8
            # It moves down after the sides are checked, so allow a pixel
            assert lm.LEFT[y] - 1 <= x <= lm.RIGHT[y] + 1, 'a ball escaped'
            assert 0 <= y <= lm.FLOOR[x], 'a ball escaped'
            places[spot] = places.get(spot, 0) + 1
        together = {spot: together.get(spot, 0) + 1
                    for spot, count in places.items() if count > 1}
        longest = max(longest, *together.values(), 0)
    compare('glass data', glass_data(zx, sym), glass, updates)
    if longest > STUCK:
        sys.exit(f'FAIL: two balls stayed together for {longest} updates')
    late = sum(cost > sym['PACE'] * FRAME for cost in work)
    print(f'PASS shaking up to {hardest}, seed {seed}: {updates} updates '
          f'match; most push {liquid.most_push} of 127, density '
          f'{liquid.most_density} of 255; two together for {longest} at '
          f'most; slowest {max(work) / FRAME:.2f} frames, {late} late')


if __name__ == '__main__':
    faulthandler.dump_traceback_later(100, exit=True)   # if it hangs
    main()
