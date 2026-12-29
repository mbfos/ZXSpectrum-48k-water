"""Check that the TV never shows a mix of two pictures.

test_tearing.py program.bin symbols first updates

The TV draws line n of the screen 14336 + 224 * n T after a frame begins.
Each picture is copied during one frame. This looks at every line just
when the TV draws it, in that frame and in the next. In the first, all of
the old picture must still be there; in the second, all of the new one.
"""
import faulthandler
import sys

from spectrum import FRAME, PC, T, Spectrum, read_symbols

IFF = 26                                # register: interrupts are on
INT_LENGTH = 32                         # T-states the interrupt is asked for
FIRST_LINE, LINE = 14336, 224           # T until the TV draws; T for each


def line_place(line):
    """Return where a line is in the display file."""
    return 0x4000 | (line & 0xC0) << 5 | (line & 7) << 8 | (line & 0x38) << 2


def picture(zx):
    """Return the screen as 192 lines."""
    return [bytes(zx.mem[at:at + 32]) for at in map(line_place, range(192))]


def one_step(zx):
    """Run one instruction, and the interrupt if one is due."""
    zx.cpu.run()
    if zx.reg[IFF] and zx.reg[T] % FRAME < INT_LENGTH:
        zx.cpu.accept_interrupt(zx.reg, zx.mem, zx.reg[PC])


def seen(zx, frame, at_end=True):
    """Return the lines that the TV draws in a frame.

    A line takes 128 T to draw. While the old picture should be there, look
    at the end of that, or else at the beginning.
    """
    lines = []
    for line in range(192):
        due = frame + FIRST_LINE + LINE * line + 128 * at_end
        while zx.time < due:
            one_step(zx)
        at = line_place(line)
        lines.append(bytes(zx.mem[at:at + 32]))
    return lines


def main():
    """test_tearing.py program.bin symbols first updates"""
    sym = read_symbols(sys.argv[2])
    first, updates = map(int, sys.argv[3:5])
    zx = Spectrum(sys.argv[1], sym['Image'], sym['Start'])
    for _ in range(first + 1):
        zx.run_to(sym['Main_Loop'])
    torn, early, late = [], 0, 0
    for update in range(first, first + updates):
        frame = zx.run_to(sym['Frame_Start']) // FRAME * FRAME
        old = picture(zx)
        now = seen(zx, frame)
        then = seen(zx, frame + FRAME, False)
        new = picture(zx)               # nothing more changes in it
        before = sum(a != b for x, y in zip(now, old) for a, b in zip(x, y))
        after = sum(a != b for x, y in zip(then, new) for a, b in zip(x, y))
        early, late = early + before, late + after
        if before or after:
            torn.append(update)
    if torn:
        sys.exit(f'FAIL tearing: {len(torn)} of {updates} pictures from '
                 f'{first} are mixed ({early} bytes too early, {late} too '
                 f'late), the first is {torn[0]}, the last {torn[-1]}')
    print(f'PASS tearing: {updates} pictures from {first} are never mixed')


if __name__ == '__main__':
    faulthandler.dump_traceback_later(100, exit=True)   # if it hangs
    main()
