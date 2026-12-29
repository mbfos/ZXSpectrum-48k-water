"""Write the liquid's tables, blob code and settings for the assembler."""
import sys
from pathlib import Path

import liquid_model as lm

INC_L, INC_H, RET = 0x2C, 0x24, 0xC9
LOAD_HL_E, LOAD_HL_A, LOAD_L_D = 0x73, 0x77, 0x6A
LOAD_A_HL, OR_BYTE = 0x7E, 0xF6


def blob_code(shift):
    """Return Z80 code that ORs a blob into the column-ordered buffer.

    On entry H is the page of the first byte column, L and D the top
    line and E is 255.
    """
    code = bytearray()
    last_col = (shift + 8 + max(last for _, last in lm.BLOB_ROWS)) >> 3
    for col in range(last_col + 1):
        if col:
            code += bytes((INC_H, LOAD_L_D))
        skipped = 0
        for first, last in lm.BLOB_ROWS:
            mask = sum(128 >> x for x in range(8)
                       if first <= col * 8 + x - shift - 8 <= last)
            if mask:
                code += bytes((INC_L,)) * skipped
                skipped = 0
                if mask == 255:
                    code.append(LOAD_HL_E)
                else:
                    code += bytes((LOAD_A_HL, OR_BYTE, mask, LOAD_HL_A))
            skipped += 1
    code.append(RET)
    return bytes(code)


def main():
    """make_liquid_tables.py output_folder"""
    out = Path(sys.argv[1])
    out.mkdir(exist_ok=True)
    pages = []
    for table in lm.PUSH_X + lm.PUSH_Y + [lm.WEIGHT, lm.LEVEL, lm.SWAYS]:
        pages += table
    (out / 'liquid_pages.bin').write_bytes(bytes(v % 256 for v in pages))
    drops = lm.start_particles()
    (out / 'liquid_start.bin').write_bytes(
        bytes(p.x >> 8 for p in drops) + bytes(p.y >> 8 for p in drops))
    blobs = [blob_code(shift) for shift in range(8)]
    lines = [f'{name:15s} EQU     {getattr(lm, name)}' for name in (
        'COUNT', 'REACH', 'LEFT', 'RIGHT', 'FLOOR', 'CEILING', 'GRAVITY',
        'TOP_SPEED', 'RISE', 'SLIDE_AT', 'END_AT', 'PACE', 'WALL_1',
        'WALL_2', 'WALL_TOP', 'LAST_ROW', 'GLASS', 'WATER')]
    offset = 0
    for shift, code in enumerate(blobs):
        lines.append(f'{f"BLOB_{shift}":15s} EQU     {offset}')
        offset += len(code)
    (out / 'liquid_blobs.bin').write_bytes(b''.join(blobs))
    (out / 'liquid_set.inc').write_text('\n'.join(lines) + '\n')


if __name__ == '__main__':
    main()
