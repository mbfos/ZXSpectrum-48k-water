"""Write the Z80 code and data that draw the tumbler.

Lines in the buffer count from lm.HIDDEN lines above the screen.

The glass moves two pixels at a time, so it has four ways to lie across
the bytes of the screen. For each there is:

- Code that writes the bytes of the rim and the base that change when the
  glass moves there from the place on either side.
- The sides, a column of the screen at a time, from the bottom up. The
  rows where there are balls are added to the buffer; the rows above go
  straight to the screen.
- Code that adds the glass around the floor to the buffer.

The rim in its first place is there once more, to go into the buffer
while the balls are poured in past it.
"""
import liquid_model as lm

SHIFTS = 4
TOP_ROW = lm.BELOW_RIM >> 3             # the first row of the sides
FLOOR_ROW = (lm.WATER_END >> 3) - 1     # the last; always drawn
CENTRE = lm.MIDDLE >> 3                 # splits the data into two halves


def picture(place):
    """Return 192 rows of 32 bytes, for the glass at a place along."""
    lines = lm.glass_lines(place - lm.SWAY)
    return [line.to_bytes(32, 'big') for line in lines]


def changes(place):
    """Return {(line, column): byte} for what a move to here changes."""
    here = picture(place)
    beside = picture(place - 2), picture(place + 2)
    return {(line, col): here[line][col]
            for line in range(192) for col in range(32)
            if any(other[line][col] != here[line][col] for other in beside)}


def cells_of(places):
    """Return {(row, column): [lines]} for places on the screen."""
    cells = {}
    for line, col in sorted(places):
        cells.setdefault((line >> 3, col), []).append(line)
    return cells


def write_cell(changed, col, lines):
    """Return code to write some bytes of one cell. C = column of the glass.

    E is 0 and D is 255. A value used three times or more goes in B.
    """
    first = lines[0]
    code = [f'LD A, {(first & 0x38) << 2 | col}', 'ADD A, C', 'LD L, A',
            f'LD H, {0x40 | (first & 0xC0) >> 3 | first & 7}']
    values = [changed[line, col] for line in lines]
    common = max(set(values) - {0, 255}, key=values.count, default=None)
    if values.count(common) < 3:
        common = None
    else:
        code.append(f'LD B, {common}')
    names = {0: 'E', 255: 'D', common: 'B'}
    for before, line, value in zip([first] + lines, lines, values):
        code += ['INC H'] * (line - before)
        code.append(f'LD (HL), {names.get(value, value)}')
    return code


def add_code(places, here):
    """Return code to add bytes to the buffer. B = page of the glass."""
    code = []
    for (_, col), lines in cells_of(places).items():
        code += [f'LD A, {col}', 'ADD A, B', 'LD H, A',
                 f'LD L, {lines[0] + lm.HIDDEN}']
        for before, line in zip([lines[0]] + lines, lines):
            code += ['INC L'] * (line - before)
            value = here[line][col]
            if value & value - 1:
                code += ['LD A, (HL)', f'OR {value}', 'LD (HL), A']
            else:                       # one pixel: quicker
                code.append(f'SET {value.bit_length() - 1}, (HL)')
    return code


def indent(code):
    """Return lines of code for the assembler."""
    return [f'        {line}' for line in code]


def make():
    """Return the text of glass_ends, glass_left and glass_right."""
    ends, structs, left, right = [], [], [], []
    for shift in range(SHIFTS):
        changed, here = changes(2 * shift), picture(2 * shift)
        lit = {(line, col) for line in range(192) for col in range(32)
               if here[line][col]}
        ends.append(f'Ends_{shift}:')
        for (row, col), lines in cells_of(changed).items():
            if row < TOP_ROW or row > FLOOR_ROW:
                ends += indent(write_cell(changed, col, lines))
        ends.append('        RET')
        floor = [place for place in lit if place[0] >> 3 == FLOOR_ROW]
        half = left if shift < 2 else right     # to fit in memory
        half += [f'Floor_{shift}:'] + indent(add_code(floor, here))
        half.append('        RET')
        middle = [cell for cell in cells_of(lit | set(changed))
                  if TOP_ROW <= cell[0] <= FLOOR_ROW]
        cols = sorted({col for _, col in middle})
        sides = {}                      # column: rows, without the floor
        for row, col in middle:
            if row < FLOOR_ROW:
                sides.setdefault(col, []).append(row)
        structs += [f'Glass_{shift}:',
                    f'        DW      Ends_{shift}, Floor_{shift}',
                    f'        DB      {cols[0]}, {cols[-1] + 1}, {len(sides)}']
        for col, rows in sorted(sides.items()):
            label = f'Side_{shift}_{col}'
            low, count = max(rows), max(rows) + 1 - min(rows)
            structs += [f'        DB      {col}, {low * 8 + 8 + lm.HIDDEN}, '
                        f'{count}',
                        f'        DW      {label}', '        DB      0']
            half = left if col < CENTRE else right
            half.append(f'{label}:')
            for row in range(low, low - count, -1):
                values = [here[line][col]
                          for line in range(row * 8, row * 8 + 8)]
                half.append(f'        DB      {", ".join(map(str, values))}')
    # Bytes that no move from the start changes: they are drawn once
    first, changed = picture(lm.SWAY), changes(lm.SWAY)
    ends.append('Glass_Fixed:              ; screen address, byte; 0 ends')
    for line in range(192):
        for col in range(32):
            if (first[line][col] and (line, col) not in changed
                    and not TOP_ROW <= line >> 3 <= FLOOR_ROW):
                at = (0x4000 | (line & 0xC0) << 5 | (line & 7) << 8
                      | (line & 0x38) << 2 | col)
                ends.append(f'        DW      {at}\n'
                            f'        DB      {first[line][col]}')
    ends.append('        DW      0')
    rim = [col for col in range(32)
           if any(first[line][col] for line in range(8, lm.BELOW_RIM))]
    right += [f'RIM_FIRST       EQU     {rim[0]}',
              f'RIM_COLUMNS     EQU     {rim[-1] + 1 - rim[0]}',
              'Rim:                    ; rows 1 to 3 of each column']
    for col in range(rim[0], rim[-1] + 1):
        values = [first[line][col] for line in range(8, lm.BELOW_RIM)]
        right.append(f'        DB      {", ".join(map(str, values))}')
    listing = ['Glass_List:', '        DW      '
               + ', '.join(f'Glass_{shift}' for shift in range(SHIFTS))]
    return ends, listing + structs + left, right
