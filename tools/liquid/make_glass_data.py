"""Make the data that draw the tumbler: upright, and tipped.

Upright, it is a picture, a column of the screen at a time. Tipped, it is
drawn with lines. There is a list of them for each pose, and for every
column that they cross, the first and last line on the screen that they
use. Lines count from lm.HIDDEN lines above the screen, for the first
update of the pose; it only rises after that. From SHIFT_POSE on it also
goes left, by a little more in each update.
"""
import liquid_model as lm

ART_TOP, ART_END = 8, 184               # lines of the picture that are kept
SIDE_ROWS = range(lm.BELOW_RIM >> 3, (lm.WATER_END >> 3) - 1)
CODE = 'Steep_Right', 'Steep_Left', 'Flat_Right', 'Flat_Left'    # by way
SIZE = 'STEEP_SIZE', 'FLAT_SIZE'
SHIFT_POSE = next(n for n, left in enumerate(lm.LEFT_GONE)
                  if left) // lm.HOLD   # the first that goes left


def art():
    """Return (first column, [bytes from the top down] by column)."""
    lines = [line.to_bytes(32, 'big') for line in lm.glass_lines()]
    used = [col for col in range(32) if any(line[col] for line in lines)]
    assert not any(any(line) for line in lines[:ART_TOP] + lines[ART_END:])
    return used[0], [[line[col] for line in lines[ART_TOP:ART_END]]
                     for col in range(used[0], used[-1] + 1)]


def spans(strokes, lifted):
    """Return {column: (first, last line)} for some lines of the glass."""
    out = {}
    for stroke in strokes:
        for x, line in lm.stroke_pixels(stroke, lifted):
            first, last = out.get(x >> 3, (line, line))
            out[x >> 3] = min(first, line), max(last, line)
    return out


def shifted(columns):
    """Return spans that hold wherever in a column the glass has got to.

    Moved left by less than a column, a column shows parts of two.
    """
    out = {}
    for col in range(min(columns) - 1, max(columns) + 1) if columns else ():
        both = [columns[c] for c in (col, col + 1) if c in columns]
        out[col] = min(a for a, _ in both), max(b for _, b in both)
    return out


def guard_from():
    """Return the update from which places count from the guard's edge.

    A place must fit in a byte, so before that none may be left of the
    screen, and afterwards none may be too far right.
    """
    reach = [[x - left for stroke in lm.STROKES[n // lm.HOLD]
              for x, _ in lm.stroke_pixels(stroke, lm.LIFTED[n])]
             for n, left in enumerate(lm.LEFT_GONE)]
    first = next(n for n, xs in enumerate(reach) if xs and min(xs) < 0)
    assert all(-lm.GUARD <= x < 256 - lm.GUARD
               for xs in reach[first:] for x in xs)
    return first


def data_bytes(values):
    """Return a line of data for the assembler."""
    return f'        DB      {", ".join(map(str, values))}'


def span_lines(columns):
    """Return data: the first column, how many, and their spans."""
    if not columns:
        return [data_bytes((0, 0))]
    cols = range(min(columns), max(columns) + 1)
    out = [data_bytes((cols[0] % 256, len(cols)))]
    return out + [data_bytes(columns[col]) for col in cols]     # no gaps


def tables():
    """Return the text of the poses, their lines and their spans."""
    strokes, columns, listing = [], [], ['Poses:']
    for n in range(lm.POSES):
        lifted = lm.LIFTED[n * lm.HOLD]
        listing += [f'        DW      Strokes_{n}, Spans_{n}',
                    data_bytes((lm.ACROSS[n] % 256, lm.PULL_ALONG[n],
                                lm.PULL_DOWN[n], 0))]
        kept = [stroke for stroke in lm.STROKES[n]
                if stroke[1] >= lifted]         # others are off the screen
        strokes.append(f'Strokes_{n}:             ; ' + (
            'page, line, length, step, code' if n < SHIFT_POSE else
            'x, line, length, step'))
        for way in range(4):
            some = [stroke for stroke in kept if stroke[4] == way]
            strokes.append(data_bytes((len(some),)))
            for x, line, length, step, _ in some:
                if n >= SHIFT_POSE:
                    strokes.append(data_bytes((x, line - lifted, length,
                                               step)))
                    continue
                pixel = 7 - x % 8 if way % 2 else x % 8
                strokes.append(data_bytes((
                    f'HIGH Buffer + {x >> 3}', line - lifted, length, step,
                    f'LOW ({CODE[way]} + {pixel} * {SIZE[way >> 1]})')))
        rim = [s for s in kept if s in lm.STROKES[n][:lm.RIM_PARTS]]
        body = [s for s in kept if s not in rim]
        columns.append(f'Spans_{n}:')
        for part in body, rim:
            used = spans(part, lifted)
            columns += span_lines(used if n < SHIFT_POSE else shifted(used))
    guard = guard_from()
    listing.append('Rises:                  ; up for balls, in all; for the '
                   'glass, in this pose;')
    listing.append('                        ; left; page of the column that '
                   'was at the left')
    for n, lifted in enumerate(lm.LIFTED):
        pose = n // lm.HOLD
        listing.append(data_bytes((
            min(255, lm.UP[pose] + lifted),
            lifted - lm.LIFTED[pose * lm.HOLD],
            (lm.LEFT_GONE[n] - lm.GUARD * (n >= guard)) % 256,
            f'HIGH Buffer - {lm.LEFT_GONE[n] >> 3}')))
    for name, below in ('Belows', lm.BELOW), ('Belows_Tip', lm.BELOW_TIP):
        listing += [f'{name}:'] + [data_bytes(below[at:at + 14])
                                   for at in range(0, len(below), 14)]
    listing.append('Turns:                  ; sine and cosine, times 256')
    for sine, cosine in zip(lm.SINES, lm.COSINES):
        listing.append(f'        DW      {sine}, {cosine}')
    return listing, strokes, columns


def make(out):
    """Write the files; return the settings that go with them."""
    first, picture = art()
    (out / 'glass_art.bin').write_bytes(bytes(sum(picture, [])))
    for name, text in zip(('poses', 'strokes', 'spans'), tables()):
        (out / f'glass_{name}.inc').write_text('\n'.join(text) + '\n')
    sides = [any(col[row * 8 - ART_TOP + n] for row in SIDE_ROWS
                 for n in range(8)) for col in picture]
    left, right = sides.index(False), sides[::-1].index(False)
    assert not any(sides[left:-right])
    return [f'SHIFT_FROM      EQU     {SHIFT_POSE * lm.HOLD}',
            f'GUARD_FROM      EQU     {guard_from()}',
            f'GUARD_COLUMNS   EQU     {lm.GUARD >> 3}',
            f'ART_LEFT        EQU     {left}',
            f'ART_RIGHT       EQU     {right}',
            f'ART_FIRST       EQU     {first}',
            f'ART_COLUMNS     EQU     {len(picture)}',
            f'ART_LINE        EQU     {ART_TOP + lm.HIDDEN}',
            f'ART_LINES       EQU     {ART_END - ART_TOP}',
            '        MACRO   ART_SIDES       ; is a side in the column?',
            data_bytes(map(int, sides)), '        ENDM']
