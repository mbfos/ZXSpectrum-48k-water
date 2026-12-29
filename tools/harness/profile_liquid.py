"""Show which parts of the program take the time.

Steps through part of the scene an instruction at a time, and adds up the
T-states by label. The same updates without contended memory show how
much of that is the wait for the screen.
"""
import bisect
import sys

from skoolkit import CCMIOSimulator, CSimulator

from spectrum import FRAME, PC, T, Spectrum, read_symbols

IFF = 26                                # register: interrupts are on
INT_LENGTH = 32                         # T-states the interrupt is asked for

# The first label of each part. A part ends where the next one begins.
PARTS = {
    'Start': 'main loop',
    'Main_Loop': 'wait for the television',
    'Frame_Start': 'main loop',
    'Interrupt': 'interrupt',
    'Liquid_Init': 'main loop',
    'Liquid_Tick': 'move: places half way',
    'Start_Balls': 'start a phase',
    'Add_Ball': 'sort',
    'Sort_Drops': 'sort',
    'Push_Drops': 'push: set up and end each ball',
    'Look': 'push: look for neighbours',
    'Near': 'push: work out a pair',
    'Move_Drops': 'move: set up',
    'Move_One': 'move: along',
    'Move_Down': 'move: down',
    'Balls': 'draw: the pixels of the balls',
    'Liquid_Draw': 'draw: set up each ball',
    'Draw_Glass': 'glass: beside balls',
    'Tip_Settings': 'tip: settings and sine tables',
    'Tip_Draw': 'tip: columns the glass uses',
    'Turn_Drop': 'draw: turn and set up each ball',
    'Tip_Lines': 'tip: lines of the glass',
    'Set_Spans': 'tip: columns the glass uses',
    'Show': 'show: set up columns',
    'Show_Hidden': 'show: copy cells to the screen',
    'Fill_Done': 'show: set up columns',
    'Wait_Step': 'show: wait for the beam',
    'Show_Tip': 'show: set up columns',
    'Phase_Start': 'start a phase',
    'Clear_Lines': 'show: clear the buffer',
}
# What is counted: how often the instruction at any of the labels runs
COUNTS = {
    'neighbours looked at': ('Look',),
    'near enough to look up': ('Near',),
    'pairs that push': ('Down_Pair', 'Up_Pair'),
    'swaps in the sort': ('Sort_Drops.again',),
}
WAIT = 'wait for the television'


def run(program, sym, first, updates, simulator):
    """Return the T-states and the visits of every address, by update."""
    zx = Spectrum(program, sym['Image'], sym['Start'],
                  simulator)
    for _ in range(first + 1):
        zx.run_to(sym['Main_Loop'])
    step, reg = zx.cpu.run, zx.reg
    routine = sym['Interrupt']
    rounds = []
    for _ in range(updates):
        costs, visits = {}, {}
        while True:
            pc, before = reg[PC], reg[T]
            step()
            costs[pc] = costs.get(pc, 0) + reg[T] - before
            if reg[IFF] and reg[T] % FRAME < INT_LENGTH:
                before = reg[T]         # a single step leaves this to us
                zx.cpu.accept_interrupt(reg, zx.mem, pc)
                costs[routine] = costs.get(routine, 0) + reg[T] - before
            visits[pc] = visits.get(pc, 0) + 1
            if reg[PC] == sym['Main_Loop']:
                break
        rounds.append((costs, visits))
    return rounds


def by_part(costs, starts, names):
    """Add up costs by address into costs by part."""
    totals = dict.fromkeys(names, 0)
    for pc, cost in costs.items():
        totals[names[bisect.bisect_right(starts, pc) - 1]] += cost
    return totals


def main():
    """profile_liquid.py program.bin symbols first updates"""
    sym = read_symbols(sys.argv[2])
    first, updates = map(int, sys.argv[3:5])
    marks = sorted((sym[label], name) for label, name in PARTS.items())
    starts = [at for at, _ in marks]
    names = [name for _, name in marks]
    real = run(sys.argv[1], sym, first, updates, CCMIOSimulator)
    ideal = run(sys.argv[1], sym, first, updates, CSimulator)
    parts = [by_part(costs, starts, names) for costs, _ in real]
    quick = [by_part(costs, starts, names) for costs, _ in ideal]
    whole = [sum(part.values()) - part[WAIT] for part in parts]
    slowest = whole.index(max(whole))
    mean = sum(whole) / updates
    print(f'{"part":35s}{"mean T":>8s}{"share":>7s}{"waiting":>9s}'
          f'{"slowest":>9s}')
    for name in dict.fromkeys(names):
        if name == WAIT:
            continue
        cost = sum(part[name] for part in parts) / updates
        wait = cost - sum(part[name] for part in quick) / updates
        print(f'{name:35s}{cost:8.0f}{cost / mean:7.1%}{wait:9.0f}'
              f'{parts[slowest][name]:9d}')
    wait = mean - sum(sum(part.values()) - part[WAIT]
                      for part in quick) / updates
    print(f'{"whole update":35s}{mean:8.0f}{"":7s}{wait:9.0f}'
          f'{whole[slowest]:9d}  (update {first + slowest})')
    print(f'{mean / FRAME:.2f} frames, slowest {whole[slowest] / FRAME:.2f}\n')
    for name, labels in COUNTS.items():
        seen = [sum(visits.get(sym[label], 0) for label in labels)
                for _, visits in real]
        print(f'{name:35s}{sum(seen) / updates:8.1f} mean{max(seen):7d} most')


if __name__ == '__main__':
    main()
