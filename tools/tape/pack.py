"""Pack the program so that it loads faster.

pack.py program.bin symbols packed.bin settings.inc

Bytes that repeat earlier ones become (distance, length).

The format follows the ideas of ZX0 by Einar Saukas, but is not the same.
It is a string of bits, with whole bytes in between where they are first
needed. n in G(n) is written with its bits below the first one, each
after a 0; a 1 ends it. A packed file is a chain of these:

    literals    G(length), then the bytes
    repeat      G(length), from the same distance as the last one
    match       G((distance - 1) // 128 + 1), a byte with the rest of
                distance - 1 times two, plus the first bit of
                G(length - 1), and then the rest of that

It starts with literals. After literals, 0 is a repeat and 1 a match;
after the others, 0 is literals and 1 a match. A match with 256 in place
of its distance is the end. src/unpack.asm is the other half.

Before that, tables that change evenly become differences, and one that
can be made from another is left out. The lines of the glass in each
picture become differences from the picture before.
"""
import re
import sys
from pathlib import Path

FAR = 32640                             # largest distance
LOOK = 400                              # earlier places tried for a match
LONG = 160                              # of such a match, only use all


def gamma_bits(n):
    """Return the length of G(n) in bits."""
    return 2 * n.bit_length() - 1


def matches(data):
    """Return for each place the matches: (distance, longest), by length.

    A longer one is only kept if it is further away.
    """
    seen, found, size = {}, [], len(data)
    for at in range(size):
        best, some = 1, []
        for before in reversed(seen.get(data[at:at + 2], ())):
            if at - before > FAR:
                break
            if best > 1 and (at + best >= size or
                             data[before + best] != data[at + best]):
                continue
            length = 2
            while (at + length < size and
                   data[before + length] == data[at + length]):
                length += 1
            if length > best:
                some.append((at - before, length))
                best = length
        found.append(some)
        places = seen.setdefault(data[at:at + 2], [])
        places.append(at)
        if len(places) > 2 * LOOK:
            del places[:LOOK]
    return found


def choose(data):
    """Return the cheapest chain found: [(kind, length, distance)]."""
    size, far = len(data), float('inf')
    found = matches(data)
    # The best way to each place that ends with literals, and with a copy:
    # (bits, last distance, start of this step, kind)
    lit = [(far, 0, 0, '')] * (size + 1)
    copy = [(far, 0, 0, '')] * (size + 1)
    copy[0] = (-1, 1, 0, '')            # no bit before the first literals
    runs = []                           # literals not yet ended
    for at in range(size + 1):
        for bits, last, start in runs:  # extend them by a byte
            cost = bits + gamma_bits(at - start) + 8 * (at - start)
            if cost < lit[at][0]:
                lit[at] = cost, last, start, 'literals'
        if at == size:
            break
        if copy[at][0] < far:
            runs.append((copy[at][0] + 1, copy[at][1], at))
            runs = sorted(runs, key=lambda run: (
                run[0] + 8 * (at + 1 - run[2])
                + gamma_bits(at + 1 - run[2])))[:12]
        bits, last = lit[at][:2]
        if bits < far and at >= last:   # the same distance again
            length = 0
            while (at + length < size and
                   data[at + length] == data[at + length - last]):
                length += 1
                if length <= LONG:
                    cost = bits + 1 + gamma_bits(length)
                    if cost < copy[at + length][0]:
                        copy[at + length] = cost, last, at, 'repeat'
            if length > LONG:
                cost = bits + 1 + gamma_bits(length)
                if cost < copy[at + length][0]:
                    copy[at + length] = cost, last, at, 'repeat'
        bits = min(lit[at][0], copy[at][0])
        shortest = 2
        for distance, longest in found[at]:
            base = bits + 9 + gamma_bits((distance - 1 >> 7) + 1) - 1
            lengths = range(shortest, longest + 1)
            if longest > LONG:
                lengths = [longest]
            for length in lengths:
                cost = base + gamma_bits(length - 1)
                if cost < copy[at + length][0]:
                    copy[at + length] = cost, distance, at, 'match'
            shortest = longest + 1
    chain, at = [], size
    table = lit if lit[size][0] < copy[size][0] else copy
    while at:
        _, distance, start, kind = table[at]
        chain.append((kind, at - start, distance))
        at = start
        if kind == 'literals':
            table = copy
        elif kind == 'repeat':
            table = lit
        else:
            table = lit if lit[at][0] <= copy[at][0] else copy
    return chain[::-1]


class Writer:
    """Put bits into bytes, and whole bytes in between."""

    def __init__(self):
        self.out, self.place, self.left = bytearray(), 0, 0

    def bit(self, value):
        """Add one bit."""
        if not self.left:
            self.place, self.left = len(self.out), 8
            self.out.append(0)
        self.left -= 1
        self.out[self.place] |= value << self.left

    def gamma(self, n, first=True):
        """Add G(n); its first bit may be written already."""
        for shift in range(n.bit_length() - 2, -1, -1):
            if first:
                self.bit(0)
            first = True
            self.bit(n >> shift & 1)
        if first:
            self.bit(1)


def pack(data):
    """Return (packed bytes, bytes it needs beyond the end).

    It can be unpacked over itself, if it ends that far after the place
    where the unpacked data will end.
    """
    writer, at, spare, kind = Writer(), 0, [], 'repeat'
    data = bytes(data)
    for number, (step, length, distance) in enumerate(choose(data)):
        if number:
            writer.bit(int(step == 'match'))
        if step == 'literals':
            writer.gamma(length)
            writer.out += data[at:at + length]
        elif step == 'repeat':
            writer.gamma(length)
        else:
            writer.gamma((distance - 1 >> 7) + 1)
            writer.out.append((distance - 1 & 127) << 1 | (length == 2))
            writer.gamma(length - 1, first=False)
        at += length
        spare.append((at, len(writer.out)))
    writer.bit(1)
    writer.gamma(256)
    need = max(0, max((len(writer.out) - read) - (len(data) - done)
                      for done, read in spare))
    return bytes(writer.out), need + 8


def unpack(packed):
    """Return the data again; the reference for src/unpack.asm."""
    at, bits, left = 0, 0, 0
    out, last = bytearray(), 1

    def bit():
        """Read a bit."""
        nonlocal at, bits, left
        if not left:
            bits, left, at = packed[at], 8, at + 1
        left -= 1
        return bits >> left & 1

    def gamma(first=None):
        """Read a number."""
        n = 1
        while not (bit() if first is None else first):
            first = None
            n = 2 * n + bit()
        return n

    kind = 0
    while True:
        if kind == 0:
            length = gamma()
            out += packed[at:at + length]
            at += length
            if not bit():
                for _ in range(gamma()):
                    out.append(out[-last])
                kind = bit()
                continue
        high = gamma()
        if high == 256:
            return bytes(out)
        low, at = packed[at], at + 1
        last = ((high - 1) << 7 | low >> 1) + 1
        for _ in range(gamma(low & 1) + 1):
            out.append(out[-last])
        kind = bit()


def differences(data, step):
    """Return each byte less the one that many places before it."""
    return bytes((value - (data[at - step] if at >= step else 0)) % 256
                 for at, value in enumerate(data))


def list_differences(image, base, tips, count):
    """Take from each picture's lines those of the picture before.

    tips is where the table of pictures is; its first word is the place of
    the lines. This goes backwards, as the Z80 adds them up forwards: then
    both find the same bytes, also where the list before is shorter.
    """
    def place(number):
        """Return where the lines of a picture are in the image."""
        at = tips - base + 8 * number
        return int.from_bytes(image[at:at + 2], 'little') - base

    for number in range(count - 1, 0, -1):
        at, before, size = place(number), place(number - 1), 0
        for _ in range(4):              # a count, then 4 bytes for each
            size += 1 + 4 * image[at + size]
        image[at:at + size] = bytes(
            (image[at + n] - image[before + n]) % 256 for n in range(size))


def main():
    """pack.py program.bin symbols packed.bin settings.inc"""
    image = bytearray(Path(sys.argv[1]).read_bytes())
    sym = {name: int(value, 16) for name, value in re.findall(
        r'^(\S+): EQU 0x([0-9A-F]+)', Path(sys.argv[2]).read_text(), re.M)}
    base = sym['Image']
    list_differences(image, base, sym['Tips'], sym['TIP_BY'])
    parts = {'SPANS': ('Spans', 'Tips', 2), 'TIPS': ('Tips', 'Poses', 8),
             'POSES': ('Poses', 'Belows', 4)}
    names = {'IMAGE': base, 'IMAGE_END': sym['High_End'],
             'START': sym['Start'], 'STACK_TOP': sym['Stack_Top'],
             'PICTURES': sym['TIP_BY'], 'PUSH_X': sym['Push_X'],
             'PUSH_Y': sym['Push_Y']}
    for name, (first, end, step) in parts.items():
        part = slice(sym[first] - base, sym[end] - base)
        image[part] = differences(image[part], step)
        names[name] = sym[first]
        names[name + '_SIZE'] = sym[end] - sym[first]
    along, down = sym['Push_X'] - base, sym['Push_Y'] - base
    for at in range(8 * 256):
        swapped = at & 0x700 | (at & 15) << 4 | at >> 4 & 15
        assert image[down + at] == image[along + swapped]
    image[down:down + 8 * 256] = bytes(8 * 256)
    packed, spare = pack(image)
    assert unpack(packed) == image
    names['PACKED'] = sym['High_End'] + spare - len(packed)
    names['SPARE'] = spare
    Path(sys.argv[3]).write_bytes(packed)
    Path(sys.argv[4]).write_text(''.join(
        f'{name:15s} EQU     {value}\n' for name, value in names.items()))
    print(f'{len(image)} bytes packed into {len(packed)}')


if __name__ == '__main__':
    main()
