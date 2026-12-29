"""Shake the balls far harder than the tumbler does, and look for trouble.

The balls are poured in as usual. Then the Z80 and the model get the
same random shoves for two thirds of the test, in a glass that stands
still. After that the scene plays on, with shoves while the glass tips.
After every update all balls and the picture must match, no total may
overflow (the model stops if one does), every ball must be inside the
glass, and no two balls may stay in the same place. It also times the
updates.
"""
import faulthandler
import random
import sys

from test_liquid import PACE, compare, drops, glass_data, model_drops, part

import liquid_model as lm
from spectrum import FRAME, Spectrum, read_symbols

STUCK = 25                              # updates together that is too long
POURED = lm.POUR_GAP * lm.COUNT         # all balls are there
HOLD = POURED + 10, POURED + 40         # these updates repeat
LID = lm.BELOW_RIM + lm.HIDDEN          # none is thrown out of the glass


def main():
    """test_shaking.py program.bin symbols updates hardest_shove seed"""
    sym = read_symbols(sys.argv[2])
    updates, hardest, seed = map(int, sys.argv[3:6])
    rng = random.Random(seed)
    zx = Spectrum(sys.argv[1], sym['Image'], sym['Start'])
    zx.run_to(sym['Main_Loop'])
    glass = glass_data(zx, sym)
    liquid, work, together, longest = lm.Liquid(), [], {}, 0
    shove = left = 0
    liquid.tick()                       # the first picture is ready
    picture = lm.draw(liquid)
    for update in range(updates):
        if liquid.time == HOLD[1] and update < updates * 2 // 3:
            liquid.time = zx.mem[sym['Step']] = HOLD[0]
        now = liquid.time % lm.END_AT
        hold = update < updates * 2 // 3 and HOLD[0] <= now < lm.RISE_AT
        shaken = hold or lm.TIP_AT <= now < lm.RISE_AT
        if shaken:
            if not left:                # a new shove, for a random time
                shove = rng.randint(-hardest, hardest)
                left = rng.randint(3, 40)
            left -= 1
        begin = zx.run_to(sym['Frame_Start'])
        # While it tips, the balls only move in every other update
        moves = now < lm.TIP_AT or (now - lm.TIP_AT) % 2
        if now < lm.RISE_AT and moves:
            zx.run_to(sym['Move_One'])
            force = sym['Tilt_Force'] + 1
            lid = now >= HOLD[0]        # some may still be in the air
            if not shaken:              # it stands still
                shove = left = 0
            zx.mem[force], zx.mem[force + 1] = shove & 255, shove >> 8 & 255
            zx.mem[sym['Ceiling'] + 1] = LID if lid else 0
            liquid.tick(shove if lid else None)
        else:
            liquid.tick()
        zx.run_to(sym['Show_Now'])
        compare('balls', drops(zx, sym)[:part(liquid)],
                model_drops(liquid)[:part(liquid)], update)
        zx.run_to(sym['Shown_Now'])     # the picture before
        compare('screen', zx.screen()[:-1], picture, update)
        picture = lm.draw(liquid)
        work.append((zx.run_to(sym['Main_Loop']) - begin) / FRAME / PACE)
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
    late = sum(cost > 1 for cost in work)
    print(f'PASS shaking up to {hardest}, seed {seed}: {updates} updates '
          f'match; most push {liquid.most_push} of 127, density '
          f'{liquid.most_density} of 255; two together for {longest} at '
          f'most; slowest {max(work):.0%} of its time, {late} late')


if __name__ == '__main__':
    faulthandler.dump_traceback_later(100, exit=True)   # if it hangs
    main()
