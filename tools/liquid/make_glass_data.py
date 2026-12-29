"""Make the data that draw the tumbler: upright, and tipped.

Upright, it is a picture, a column of the screen at a time. Tipped, it is
drawn with lines. There is a list of them for each picture, as its angle
changes every time. For every column that they cross there are also the
first and last line on the screen that they use. A list of those serves
for a few pictures. Lines count from lm.HIDDEN lines above the screen.
"""
import liquid_model as lm

ART_TOP, ART_END = 32, 176              # lines of the picture that are kept
SIDE_ROWS = range(lm.BELOW_RIM >> 3, (lm.WATER_END >> 3) - 1)
# Balls whose pushes are worked out in the first of two pictures, by pose.
# It does not change the result, only shares out the time
SPLITS = [18] * 29 + [17] * 6 + [16] * 3 + [15] * 5 + [14] * 5 + [15] * 13
assert max(SPLITS) < lm.COUNT
assert len(SPLITS) == lm.POSES
# Pictures from which a new list of lines used serves. More lists have fewer
# lines in each, so less is copied, but they take memory
CUTS = [0] + list(range(3, lm.TIP_BY, 6))
WALL_FROM = 39                          # it leans to the right from here on
TURN_FROM, TURN_END = 72, 176           # places of balls while it tips
assert TURN_FROM <= lm.BELOW_RIM + lm.HIDDEN
assert TURN_FROM <= min(lm.LEFT[TURN_FROM:TURN_END])
assert TURN_END > max(lm.RIGHT[TURN_FROM:TURN_END] + lm.FLOOR)
# Memory for the lists of lines, fastest first: the rest of the tables, the
# gaps in the pages of the balls, and then slow memory
PLACES = [('Glass_High', 0x0E00)]
PLACES += [(f'Drops + {page * 256 + start}', 96)
           for start in (0x20, 0xA0) for page in range(14)]
assert lm.COUNT < 0x20


def art():
    """Return (first column, [bytes from the top down] by column)."""
    lines = [line.to_bytes(32, 'big') for line in lm.glass_lines()]
    used = [col for col in range(32) if any(line[col] for line in lines)]
    assert not any(any(line) for line in lines[:ART_TOP] + lines[ART_END:])
    return used[0], [[line[col] for line in lines[ART_TOP:ART_END]]
                     for col in range(used[0], used[-1] + 1)]


def spans(steps, wanted, balls):
    """Return {column: (first, last line)} for some lines of the glass.

    They hold in all of those pictures. Lines count as if the glass had not
    risen since the first of its list, and columns as if it had not gone
    left at all. Where balls can be, a column must be cleared above the
    screen too.
    """
    out = {}
    for step in steps:
        start = max(cut for cut in CUTS if cut <= step)
        risen = lm.LIFTED[step] - lm.LIFTED[start]
        for number in wanted:
            for x, line in lm.stroke_pixels(lm.LINES[step][number],
                                            0 if balls else lm.HIDDEN):
                col = (x >> 3) + (lm.LEFT_GONE[step] >> 3)
                line = line + risen
                first, last = out.get(col, (line, line))
                out[col] = min(first, line), max(last, line)
    return out


def guard_from():
    """Return the picture from which places count from the guard's edge.

    A place must fit in a byte, so before that none may be left of the
    screen, and afterwards none may be too far right.
    """
    reach = [[x for stroke in strokes for x, _ in lm.stroke_pixels(stroke)]
             for strokes in lm.STROKES]
    first = next(n for n, xs in enumerate(reach) if xs and min(xs) < 0)
    assert all(-lm.GUARD <= x < 256 - lm.GUARD
               for xs in reach[first:] for x in xs)
    return first


def data_bytes(values):
    """Return a line of data for the assembler."""
    return f'        DB      {", ".join(map(str, values))}'


def spans_name(step):
    """Return the name of the list of lines used in a picture.

    One serves from a cut on while the glass is in the same column.
    """
    start = max(cut for cut in CUTS if cut <= step)
    return f'Spans_{start}_{lm.LEFT_GONE[step] >> 3}'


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


def stroke_lists():
    """Return data: the lines of each picture, where there is room.

    For each way there is how many, then x, line, length and step.
    """
    guard, sizes = guard_from(), [size for _, size in PLACES]
    lists, late = [[] for _ in PLACES], []
    for n, strokes in enumerate(lm.STROKES):
        text = [f'Strokes_{n}:']
        for way in range(4):
            some = [stroke for stroke in strokes if stroke[4] == way]
            text.append(data_bytes((len(some),)))
            text += [data_bytes((x + lm.GUARD * (n >= guard), line, length,
                                 step))
                     for x, line, length, step, _ in some]
        size = 4 + 4 * len(strokes)
        room = next((at for at, left in enumerate(sizes) if left >= size),
                    None)
        if room is None:
            late += text
        else:
            sizes[room] -= size
            lists[room] += text
    out = []
    for (place, size), text, left in zip(PLACES, lists, sizes):
        if text:
            out += [f'        ORG     {place}'] + text
            out.append(f'        ASSERT  $ - ({place}) == {size - left}')
    return out, late


def tables():
    """Return the text of the settings, the lines and their spans."""
    strokes, late = stroke_lists()
    guard, columns = guard_from(), []
    names = [spans_name(n) for n in range(lm.TIP_BY)]
    for name in dict.fromkeys(names):
        steps = [n for n in range(lm.TIP_BY) if names[n] == name]
        # The left side goes with the rim once it leans over the balls, so
        # that the space between is not copied. Before that, balls can be
        # in columns that only the side is in
        apart = list(range(lm.RIM_PARTS))
        if steps[0] >= WALL_FROM:
            apart.append(len(lm.LINES[0]) - 2)
        body = [n for n in range(len(lm.LINES[0])) if n not in apart]
        parts = spans(steps, body, True), spans(steps, apart, False)
        cols = [col for used in parts for col in used] or [0]
        columns += [f'{name}:', data_bytes((min(cols) % 256, max(cols) + 1))]
        for used in parts:
            columns += span_lines(used)
    listing = ['Tips:                   ; by picture: its lines, and those '
               'used; up for balls,',
               '                        ; and for the glass in this list; '
               'left; page of the',
               '                        ; column that was at the left']
    for n, lifted in enumerate(lm.LIFTED):
        start = max(cut for cut in CUTS if cut <= n)
        listing += [f'        DW      Strokes_{n}, {names[n]}', data_bytes((
            min(255, lm.UP[n // 2] + lifted), lifted - lm.LIFTED[start],
            (lm.LEFT_GONE[n] - lm.GUARD * (n >= guard)) % 256,
            f'HIGH Buffer - {lm.LEFT_GONE[n] >> 3}'))]
    listing.append('Poses:                  ; of the balls: across; pull '
                   'along, down; first pushes')
    listing += [data_bytes((across % 256, along, down, split))
                for across, along, down, split in zip(
                    lm.ACROSS, lm.PULL_ALONG, lm.PULL_DOWN, SPLITS)]
    listing += ['Belows:'] + [data_bytes(lm.BELOW[at:at + 14])
                              for at in range(0, lm.RISE_BY, 14)]
    listing.append('Turns:                  ; sine and cosine, times 256')
    for sine, cosine in zip(lm.SINES, lm.COSINES):
        listing.append(f'        DW      {sine}, {cosine}')
    return listing + late, strokes, columns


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
    # Between the sides the picture is empty from the rim to the base
    base = next(line for line in range(lm.BELOW_RIM, 192)
                if any(col[line - ART_TOP] for col in picture[left:-right]))
    return [f'GUARD_FROM      EQU     {guard_from()}',
            f'TURN_FROM       EQU     {TURN_FROM}',
            f'TURN_END        EQU     {TURN_END}',
            f'BASE_LINE       EQU     {base}',
            f'GUARD_COLUMNS   EQU     {lm.GUARD >> 3}',
            f'ART_LEFT        EQU     {left}',
            f'ART_RIGHT       EQU     {right}',
            f'ART_FIRST       EQU     {first}',
            f'ART_COLUMNS     EQU     {len(picture)}',
            f'ART_LINE        EQU     {ART_TOP + lm.HIDDEN}',
            f'ART_LINES       EQU     {ART_END - ART_TOP}',
            '        MACRO   ART_SIDES       ; is a side in the column?',
            data_bytes(map(int, sides)), '        ENDM']
