"""Make the data that draw the tumbler: upright, and tipped.

Upright, it is a picture, a column of the screen at a time. Tipped, it is
drawn with lines. There is a list of them for each pose, and for every
column that they cross, the first and last line on the screen that they
use. Lines count from lm.HIDDEN lines above the screen, for the first
update of the pose; it only rises after that. From SHIFT_POSE on it also
goes left, by a little more in each update.

Until then, the flat lines are kept as bytes, which are quicker to draw.
"""
import liquid_model as lm

ART_TOP, ART_END = 8, 176               # lines of the picture that are kept
SIDE_ROWS = range(lm.BELOW_RIM >> 3, (lm.WATER_END >> 3) - 1)
CODE = 'Steep_Right', 'Steep_Left'      # by way
# Balls whose pushes are worked out in the first of two pictures, by pose.
# It does not change the result, only shares out the time
SPLITS = [23, 22, 22, 22, 22, 22, 22, 22, 19, 20, 19, 18, 18, 17] + [17] * 7
assert max(SPLITS) < lm.COUNT
assert len(SPLITS) == lm.POSES
# Lists of spans in a pose, where time is shortest. The rest have one
LISTS = {12: 3, 13: 6}
WALL_POSE = 4                           # it leans to the right from here on
QUARTERS = 4, 0, 3, 1, 4, 2             # of the next tables, by update of a
                                        # pose; 4 = none
assert len(QUARTERS) == lm.HOLD
SHIFT_POSE = next(n for n, left in enumerate(lm.LEFT_GONE)
                  if left) // lm.HOLD   # the first that goes left


def art():
    """Return (first column, [bytes from the top down] by column)."""
    lines = [line.to_bytes(32, 'big') for line in lm.glass_lines()]
    used = [col for col in range(32) if any(line[col] for line in lines)]
    assert not any(any(line) for line in lines[:ART_TOP] + lines[ART_END:])
    return used[0], [[line[col] for line in lines[ART_TOP:ART_END]]
                     for col in range(used[0], used[-1] + 1)]


def spans(strokes, lifted, steps, balls):
    """Return {column: (first, last line)} for some lines of the glass.

    They hold in all of those updates, while the glass goes left. Columns
    count as if it had gone left by whole columns only, so by less than one
    it can use the column before as well. Steep lines are not drawn above
    the screen, but where balls can be the column must be cleared there.
    """
    out = {}
    for left in {lm.LEFT_GONE[n] for n in steps}:
        for stroke in strokes:
            for x, line in lm.stroke_pixels(stroke, lifted):
                if line < lm.HIDDEN and stroke[4] < 2 and not balls:
                    break
                col = (x - left >> 3) + (left >> 3)
                first, last = out.get(col, (line, line))
                out[col] = min(first, line), max(last, line)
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


def spans_name(step):
    """Return the name of the spans for an update.

    One list serves while the glass is in the same pose and column. Where
    time is shortest there are more in a pose, for fewer lines in each.
    """
    pose, update = divmod(step, lm.HOLD)
    part = update * LISTS.get(pose, 1) // lm.HOLD
    return f'Spans_{pose}_{lm.LEFT_GONE[step] >> 3}_{part}'


def runs(strokes, lifted):
    """Return data for flat lines: how many runs of bytes, and those.

    A run goes down a column: page, line, length, bytes. All of one that
    starts above the buffer is left out, so it must not reach the screen.
    """
    cells = {}
    for stroke in strokes:
        for x, line in lm.stroke_pixels(stroke, lifted):
            place = x >> 3, line
            cells[place] = cells.get(place, 0) | 128 >> (x & 7)
    found = []
    for col, line in sorted(cells):
        if found and found[-1][0] == col and line - found[-1][2] <= 2:
            found[-1][2] = line
        else:
            found.append([col, line, line])
    found = [run for run in found if run[2] >= lm.HIDDEN]
    out = [data_bytes((len(found),))]
    for col, first, last in found:
        assert last - first < lm.HIDDEN
        out.append(data_bytes(
            [f'HIGH Buffer + {col}', first, last + 1 - first]
            + [cells.get((col, n), 0) for n in range(first, last + 1)]))
    return out


def span_lines(columns):
    """Return data: the first column, how many, their ends and first lines."""
    if not columns:
        return [data_bytes((0, 0))]
    cols = range(min(columns), max(columns) + 1)
    out = [data_bytes((cols[0] % 256, len(cols)))]
    for col in cols:                    # 0, 0 = a gap
        first, last = columns.get(col, (0, -1))
        out.append(data_bytes((last + 1, first)))
    return out


def tables():
    """Return the text of the poses, their lines and their spans."""
    strokes, columns, listing = [], [], ['Poses:']
    for n in range(lm.POSES):
        lifted = lm.LIFTED[n * lm.HOLD]
        listing += [f'        DW      Strokes_{n}',
                    data_bytes((lm.ACROSS[n] % 256, lm.PULL_ALONG[n],
                                lm.PULL_DOWN[n], SPLITS[n], 0, 0))]
        # The left side goes with the rim once it leans over the balls, so
        # that the space between is not copied. Before that, balls can be
        # in columns that only the side is in
        apart = lm.STROKES[n][:lm.RIM_PARTS]
        apart += [lm.STROKES[n][-2]] * (n >= WALL_POSE)
        kept = [s for s in lm.STROKES[n] if s[1] >= lifted + lm.HIDDEN]
        strokes.append(f'Strokes_{n}:             ; ' + (
            'page, line, length, step, code' if n < SHIFT_POSE else
            'x, line, length, step'))
        flat = [] if n >= SHIFT_POSE else [s for s in kept if s[4] >= 2]
        for way in range(4):
            some = [stroke for stroke in kept
                    if stroke[4] == way and stroke not in flat]
            strokes.append(data_bytes((len(some),)))
            for x, line, length, step, _ in some:
                if n >= SHIFT_POSE:
                    strokes.append(data_bytes((
                        x, line - lifted - lm.HIDDEN, length, step)))
                    continue
                pixel = 7 - x % 8 if way % 2 else x % 8
                strokes.append(data_bytes((
                    f'HIGH Buffer + {x >> 3}', line - lifted - lm.HIDDEN,
                    length, step,
                    f'LOW ({CODE[way]} + {pixel} * STEEP_SIZE)')))
        strokes += runs(flat, lifted)
        rim = [s for s in kept if s in apart]
        body = [s for s in lm.STROKES[n] if s not in apart]
        updates = [step for step in range(lm.TIP_BY)
                   if step // lm.HOLD == n]
        for name in dict.fromkeys(map(spans_name, updates)):
            columns.append(f'{name}:')
            parts = [spans(part, lifted, [
                step for step in updates if spans_name(step) == name],
                           part is body) for part in (body, rim)]
            cols = [col for used in parts for col in used] or [0]
            columns.append(data_bytes((min(cols) % 256, max(cols) + 1)))
            for used in parts:
                columns += span_lines(used)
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
    listing += ['Belows:'] + [data_bytes(lm.BELOW[at:at + 14])
                              for at in range(0, lm.RISE_BY, 14)]
    listing.append('Steps:                  ; 8 * pose + the quarter to make')
    steps = [8 * (n // lm.HOLD) + (
        QUARTERS[n % lm.HOLD] if n < lm.POSES * lm.HOLD else 4)
             for n in range(lm.TIP_BY + lm.HOLD)]
    listing += [data_bytes(steps[at:at + 14])
                for at in range(0, len(steps), 14)]
    listing.append('Spans_By_Step:')
    listing += [f'        DW      {spans_name(n)}' for n in range(lm.TIP_BY)]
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
