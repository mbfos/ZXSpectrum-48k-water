"""Turn saved Spectrum screens into PNG and GIF files (needs Pillow).

Input is a file of 6913-byte records: 6912 screen bytes, then the border.
"""
import json
import sys

from PIL import Image

RECORD = 6913
CLOCK = 3500000                         # T-states in a second
DIM, FULL = 205, 255


def colour(index, bright):
    """Return the RGB colour of a Spectrum colour number."""
    level = FULL if bright else DIM
    return (level if index & 2 else 0, level if index & 4 else 0,
            level if index & 1 else 0)


def decode(record, border=16):
    """Return one record as an RGB image with a border."""
    image = Image.new('RGB', (256 + 2 * border, 192 + 2 * border),
                      colour(record[6912] & 7, False))
    pixels = image.load()
    for y in range(192):
        line = (y & 0xC0) << 5 | (y & 7) << 8 | (y & 0x38) << 2
        for col in range(32):
            attr = record[6144 + (y >> 3) * 32 + col]
            ink = colour(attr & 7, attr & 64)
            paper = colour(attr >> 3 & 7, attr & 64)
            bits = record[line + col]
            for i in range(8):
                pixels[border + col * 8 + i, border + y] = (
                    ink if bits & (128 >> i) else paper)
    return image


def durations(costs):
    """Return how long to show each frame, in ms, from its T-states.

    A GIF counts in hundredths of a second, so what is lost by rounding
    one frame is carried to the next, and the whole runs at true speed.
    """
    shown, total, out = 0, 0, []
    for cost in costs:
        total += cost
        until = round(100 * total / CLOCK)
        out.append(10 * (until - shown))
        shown = until
    return out


def main():
    """images.py frames.bin sheet.png first step count [movie.gif times from n]

    The movie has n frames, starting with frame from.
    """
    with open(sys.argv[1], 'rb') as file:
        raw = file.read()
    frames = [raw[i:i + RECORD] for i in range(0, len(raw), RECORD)]
    first, step, count = map(int, sys.argv[3:6])
    picked = [decode(f) for f in frames[first::step][:count]]
    width, height = picked[0].size
    cols = 4 if count > 1 else 1
    rows = (len(picked) + cols - 1) // cols
    sheet = Image.new('RGB', (cols * width, rows * height))
    for i, image in enumerate(picked):
        sheet.paste(image, (i % cols * width, i // cols * height))
    sheet.save(sys.argv[2])
    if len(sys.argv) > 6:
        with open(sys.argv[7], encoding='ascii') as file:
            costs = json.load(file)
        start = int(sys.argv[8])
        end = start + int(sys.argv[9])
        movie = [decode(f).resize((2 * width, 2 * height), Image.NEAREST)
                 .quantize(16) for f in frames[start:end]]
        movie[0].save(sys.argv[6], save_all=True, append_images=movie[1:],
                      duration=durations(costs[start:end]), loop=0)


if __name__ == '__main__':
    main()
