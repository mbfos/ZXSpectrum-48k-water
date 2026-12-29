"""Run assembled code in a cycle-counted 48K Spectrum.

Uses SkoolKit's simulator with contended memory switched on. This is
emulation: nothing here has been checked on a real machine.
"""
import re
from pathlib import Path

from skoolkit import ROM48, CCMIOSimulator, read_bin_file

FRAME = 69888                           # T-states in a television frame
CLOCK = 3500000                         # and in a second
PC, SP, T = 24, 12, 25


def read_symbols(path):
    """Return {label: address} from an sjasmplus symbol file."""
    text = Path(path).read_text()
    return {name: int(value, 16) for name, value in
            re.findall(r'^(\S+): EQU 0x([0-9A-F]+)', text, re.M)}


class Spectrum:
    """A 48K Spectrum with a program loaded and ready to start.

    Give it SkoolKit's CSimulator to see the speed without contention.
    """

    def __init__(self, binary, origin, start, simulator=CCMIOSimulator):
        memory = [0] * 65536
        memory[:16384] = read_bin_file(ROM48)
        code = Path(binary).read_bytes()
        memory[origin:origin + len(code)] = code
        self.cpu = simulator(memory, {'PC': start, 'SP': 0x7FF0},
                             {'iff': 0, 'im': 1, 'tstates': 0})
        self.mem = self.cpu.memory
        self.reg = self.cpu.registers

    @property
    def time(self):
        """Return T-states since the start."""
        return self.reg[T]

    def run_to(self, address):
        """Run, with interrupts, until PC reaches address."""
        self.cpu.run(self.reg[PC], address, True)
        return self.time

    def screen(self, border=0):
        """Return the display file, attributes and border colour."""
        return bytes(self.mem[0x4000:0x5B00]) + bytes((border,))
