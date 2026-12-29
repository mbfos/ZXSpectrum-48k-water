"""Load the finished tape as a real Spectrum would, then watch it.

The ROM's own loader reads the tape. The rest of memory is filled with
junk, as it may hold anything, and the program unpacks itself and runs.
Every screen must be what test_liquid.py recorded, and those already
match the Python model. They cover two rounds, to check that the scene
goes on properly.
"""
import contextlib
import faulthandler
import io
import os
import random
import sys
import tempfile
from pathlib import Path

from skoolkit import CCMIOSimulator, tap2sna
from skoolkit.snapshot import Snapshot

from spectrum import CLOCK, FRAME, Spectrum, read_symbols

RECORD = 6913                           # bytes in one saved screen


def tape_seconds(tape):
    """Return how long the tape lasts at normal speed."""
    data, at, total = tape.read_bytes(), 0, 0
    while at < len(data):
        size = int.from_bytes(data[at:at + 2], 'little')
        block = data[at + 2:at + 2 + size]
        ones = sum(byte.bit_count() for byte in block)
        pilot = 8063 if block[0] < 128 else 3223
        total += pilot * 2168 + 1402 + 2 * (
            1710 * ones + 855 * (8 * size - ones)) + CLOCK
        at += 2 + size
    return total / CLOCK


def load_tape(tape, program, sym, own):
    """Return a Spectrum that has just loaded the tape."""
    home = os.getcwd()
    with tempfile.TemporaryDirectory() as folder:
        Path(folder, 'tank.tap').write_bytes(tape.read_bytes())
        os.chdir(folder)                # it takes C: for a web address
        try:
            with contextlib.redirect_stdout(io.StringIO()):
                tap2sna.main(['--start', str(own['Unpack']),
                              'tank.tap', 'tank.z80'])
            state = Snapshot.get('tank.z80')
        finally:
            os.chdir(home)
    zx = Spectrum(program, sym['Image'], own['Unpack'])
    memory = list(zx.mem[:16384]) + list(state.ram(-1))
    junk = random.Random(1)
    for at in range(0x5B00, 0x10000):   # all but what the tape loaded
        if not own['Packed'] <= at < own['Unpack_End']:
            memory[at] = junk.randrange(256)
    zx.cpu = CCMIOSimulator(
        memory, {'PC': state.pc, 'SP': state.sp, 'I': state.i,
                 'R': state.r, 'IX': state.ix, 'IY': state.iy},
        {'iff': state.iff1, 'im': state.im, 'tstates': state.tstates})
    zx.mem, zx.reg = zx.cpu.memory, zx.cpu.registers
    zx.unpacking = -zx.time
    zx.unpacking += zx.run_to(sym['Start'])
    code = Path(program).read_bytes()
    if bytes(zx.mem[sym['Image']:sym['Image'] + len(code)]) != code:
        sys.exit('FAIL: the program did not load or unpack correctly')
    return zx


def main():
    """test_tape.py tape program.bin symbols frames tape_symbols"""
    tape = Path(sys.argv[1])
    sym = read_symbols(sys.argv[3])
    zx = load_tape(tape, sys.argv[2], sym, read_symbols(sys.argv[5]))
    begin = zx.time
    film = Path(sys.argv[4]).read_bytes()
    count = len(film) // RECORD
    zx.run_to(sym['Main_Loop'])
    for n in range(count):
        zx.run_to(sym['Main_Loop'])
        if zx.screen() != film[n * RECORD:(n + 1) * RECORD]:
            sys.exit(f'FAIL tape: update {n} is different')
    print(f'PASS tape: loads in {tape_seconds(tape):.0f} s, unpacks in '
          f'{zx.unpacking / CLOCK:.2f} s, and '
          f'{count} updates look right '
          f'({(zx.time - begin) / FRAME / 50:.0f} s)')


if __name__ == '__main__':
    faulthandler.dump_traceback_later(170, exit=True)   # if it hangs
    main()
