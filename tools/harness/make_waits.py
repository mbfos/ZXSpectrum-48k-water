"""Measure how long each picture must wait for the TV before it is copied.

make_waits.py program.bin symbols waits.inc

A line of the screen may only be changed once the TV has drawn it. How
long moving the balls takes before that is different in every picture, but
the same in every round. So this runs the finished program and measures
it. There is one wait for a picture that is poured into. A tipped one can
have three: before the rim, before the rest, and before the next glass.
Each depends on those before it, so they are found one after the other.
"""
import sys
from pathlib import Path

from spectrum import FRAME, Spectrum, read_symbols

FIRST_LINE, LINE = 14336, 224           # T until the TV draws; T for each
STEP = 252                              # T in one step of Wait_Beam
SAFE = 200                              # T to stay behind the beam
FIRST = 82                              # updates before the first pour


def drawn(line):
    """Return when the TV has drawn a line, in T from the frame's start."""
    return FIRST_LINE + LINE * (min(line, 191) + 1) + SAFE


class Waits:
    """The program, and what is known so far."""

    def __init__(self, program, sym):
        self.sym = sym
        self.program = program
        self.sizes = {'Pour': sym['TIP_AT'], 'Rim': sym['TIP_BY'],
                      'Body': sym['TIP_BY'],
                      'Follow': sym['TIP_BY'] - sym['RISE_WITH']}
        self.waits = {name: [0] * size for name, size in self.sizes.items()}

    def measure(self, name):
        """Play a round; set one kind of wait to what was missing."""
        sym, short = self.sym, [0] * self.sizes[name]
        zx = Spectrum(self.program, sym['Image'], sym['Start'])
        for kind, values in self.waits.items():
            at = sym[f'{kind}_Waits']
            zx.mem[at:at + len(values)] = values
        for _ in range(FIRST + 1):
            zx.run_to(sym['Main_Loop'])
        for _ in range(sym['TIP_AT'] + sym['TIP_BY']):
            zx.run_to(sym['Show_Now'])
            frame = zx.time // FRAME * FRAME
            phase, step = zx.mem[sym['Showing']:sym['Showing'] + 2]
            if phase == 0 and name == 'Pour':
                zx.run_to(sym['Fill_Done'])     # its first column
                missing = drawn(sym['WATER_END'] - 1) - (zx.time - frame)
                short[step] = missing
            elif phase == 1 and name in ('Rim', 'Body'):
                short[step] = self.parts(zx, frame, name == 'Rim')
            elif name == 'Follow' and phase == 1 and step >= sym['RISE_WITH']:
                zx.run_to(sym['Tip_Follow'])
                zx.run_to(sym['Rise_Done'])     # its first column
                short[step - sym['RISE_WITH']] = drawn(191) - (
                    zx.time - frame)
            zx.run_to(sym['Main_Loop'])
        self.waits[name] = [max(0, -(-t // STEP)) for t in short]

    def parts(self, zx, frame, rim):
        """Return how much too early the rim or the body is copied."""
        sym, worst = self.sym, 0
        ends = sym['Part_Ends'] + (sym['Buffer'] >> 8)
        zx.run_to(sym['Rim_Wait'])
        sizes = zx.mem[ends:ends + 32], zx.mem[ends + 64:ends + 96]
        first, last = (zx.mem[sym[name] + 1] for name in
                       ('Show_From', 'Show_To'))
        rims, bodies = (sum(map(bool, size[first:last]))
                        for size in sizes[::-1])
        for number in range(rims + bodies):
            zx.run_to(sym['Tip_Part'])
            end = zx.reg[4] - sym['HIDDEN']     # D
            zx.run_to(sym['Tip_Done'])
            if (number < rims) == rim and end > 0:
                worst = max(worst, drawn(end - 1) - (zx.time - frame))
        return worst


def main():
    """make_waits.py program.bin symbols waits.inc"""
    found = Waits(sys.argv[1], read_symbols(sys.argv[2]))
    for name in found.sizes:
        found.measure(name)
    out = []
    for name, values in found.waits.items():
        out.append(f'        ORG     {name}_Waits')
        for at in range(0, len(values), 16):
            some = ', '.join(map(str, values[at:at + 16]))
            out.append(f'        DB      {some}    ; {at}')
        used = [value for value in values if value]
        print(f'{name}: {len(used)} of {len(values)} pictures wait, '
              f'{max(values) * STEP} T at most')
    Path(sys.argv[3]).write_text('\n'.join(out) + '\n')


if __name__ == '__main__':
    main()
