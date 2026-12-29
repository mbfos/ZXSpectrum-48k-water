"""Write the liquid's tables, ball code and settings for the assembler."""
import sys
from pathlib import Path

import liquid_model as lm
import make_glass_code

INC_L, INC_H, DEC_L, RET = 0x2C, 0x24, 0x2D, 0xC9
LOAD_A_HL, LOAD_HL_A, OR_BYTE = 0x7E, 0x77, 0xF6
LOAD_L_D, LOAD_A_D, AND_BYTE = 0x6A, 0x7A, 0xE6
LOAD_L_H, LOAD_H_BYTE, CP_HL, JR_NC = 0x6C, 0x26, 0xBE, 0x30
BIT_CODES = 0xCB                        # then 0xC6 + 8 * bit: SET bit,(HL)

TOPS_PAGE = 0xE3                        # first wet line, by buffer page
LEVEL_BASE = 0x60                       # two of these make HIGH Push_X


def ball_code(shift):
    """Return Z80 code that adds a ball to the column-ordered buffer.

    On entry H is the page of the first column; L and D are the top line.
    Then it notes the ball's top cell in the list of tops, for each column.
    """
    code = bytearray()
    columns = (shift + lm.SIZE + 7) >> 3
    for col in range(columns):
        if col:
            code += bytes((INC_H, LOAD_L_D))
        skipped = 0
        for row in lm.BALL:
            mask = sum(128 >> x for x in range(8)
                       if 0 <= col * 8 + x - shift < lm.SIZE
                       and row[col * 8 + x - shift] == '#')
            if mask:
                code += bytes((INC_L,)) * skipped
                skipped = 0
                if mask & mask - 1:
                    code += bytes((LOAD_A_HL, OR_BYTE, mask, LOAD_HL_A))
                else:                   # one pixel: quicker
                    bit = mask.bit_length() - 1
                    code += bytes((BIT_CODES, 0xC6 + 8 * bit))
            skipped += 1
    code += bytes((LOAD_A_D, AND_BYTE, 0xF8, LOAD_L_H, LOAD_H_BYTE,
                   TOPS_PAGE))
    for col in range(columns):
        code += bytes((DEC_L,)) * bool(col)
        code += bytes((CP_HL, JR_NC, 1, LOAD_HL_A))
    code.append(RET)
    return bytes(code)


def main():
    """make_liquid_tables.py output_folder"""
    out = Path(sys.argv[1])
    out.mkdir(exist_ok=True)
    pages = []
    levels = [LEVEL_BASE + level for level in lm.LEVEL]
    for table in lm.PUSH_X + lm.PUSH_Y + [
            lm.WEIGHT, levels, lm.FIRST_SWAYS, lm.SWAYS, lm.LEFT,
            lm.RIGHT, lm.FLOOR]:
        pages += table
    (out / 'liquid_pages.bin').write_bytes(bytes(v % 256 for v in pages))
    (out / 'liquid_pour.bin').write_bytes(
        bytes(lm.POUR_X) + bytes(v % 256 for v in lm.POUR_VX))
    assert all(v >> 7 == 3 for v in lm.POUR_VX), 'Add_Ball needs 384 to 511'
    balls = [ball_code(shift) for shift in range(8)]
    lines = [f'{name:15s} EQU     {getattr(lm, name)}' for name in (
        'COUNT', 'REACH', 'SIZE', 'BELOW_RIM', 'GRAVITY', 'TOP_SPEED',
        'TOP_FALL', 'POUR_GAP', 'POUR_Y', 'POUR_VY', 'SLIDE_AT', 'END_AT',
        'SWAY', 'WATER_END', 'HIDDEN', 'WHITE')]
    lines += [f'TOPS_PAGE       EQU     {TOPS_PAGE}',
              f'LEVEL_BASE      EQU     {LEVEL_BASE}']
    offset = 0
    for shift, code in enumerate(balls):
        lines.append(f'{f"BALL_{shift}":15s} EQU     {offset}')
        offset += len(code)
    (out / 'liquid_balls.bin').write_bytes(b''.join(balls))
    for name, text in zip(('ends', 'left', 'right'),
                          make_glass_code.make()):
        (out / f'glass_{name}.inc').write_text('\n'.join(text) + '\n')
    (out / 'liquid_set.inc').write_text('\n'.join(lines) + '\n')


if __name__ == '__main__':
    main()
