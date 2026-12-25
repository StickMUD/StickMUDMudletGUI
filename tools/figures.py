#!/usr/bin/env python3
"""Makes the package's text font from Vollkorn: figures as high as capitals, under a name of its own.

    python3 tools/figures.py Vollkorn-Regular.ttf src/resources/fonts/StickMUD-Regular.ttf

Vollkorn draws "1" like a small capital I unless a program asks for its lining figures, which a style sheet
cannot. This points the digits at them. The new name keeps a Vollkorn on the player's computer from taking its
place. fonts/SOURCES.txt says where the originals are from.
"""
import struct
import sys
from pathlib import Path

OLD, NEW = "Vollkorn", "StickMUD"
# The glyph of the old-style zero, and that of the lining one. The other digits follow each.
LINING = {1440: 1450, 1058: 1068}
RENAMED = {1, 3, 4, 6, 16}


def u16(data, at):
    return struct.unpack_from(">H", data, at)[0]


def u32(data, at):
    return struct.unpack_from(">I", data, at)[0]


def tables(font):
    """name -> (where its entry is, offset, length)"""
    return {bytes(font[at:at + 4]).decode(): (at, u32(font, at + 8), u32(font, at + 12))
            for at in range(12, 12 + 16 * u16(font, 4), 16)}


def lining(glyph):
    if glyph not in LINING:
        sys.exit(f"figures.py: '0' is glyph {glyph}, which is not Vollkorn's old-style zero")
    return LINING[glyph]


def change_digits(font, cmap):
    places = {cmap + u32(font, cmap + 8 + 8 * i) for i in range(u16(font, cmap + 2))}
    for at in places:
        kind, done = u16(font, at), 0
        if kind == 4:
            count = u16(font, at + 6) // 2
            for i in range(count):
                last, first = at + 14 + 2 * i, at + 16 + 2 * count + 2 * i
                delta, glyphs = first + 2 * count, first + 4 * count
                if (u16(font, first), u16(font, last), u16(font, glyphs)) == (48, 57, 0):
                    zero = (48 + u16(font, delta)) % 65536
                    struct.pack_into(">H", font, delta, (lining(zero) - 48) % 65536)
                    done += 1
        elif kind == 12:
            for group in range(at + 16, at + 16 + 12 * u32(font, at + 12), 12):
                if (u32(font, group), u32(font, group + 4)) == (48, 57):
                    struct.pack_into(">I", font, group + 8, lining(u32(font, group + 8)))
                    done += 1
        if done != 1:
            sys.exit(f"figures.py: found no range of the ten digits alone in a cmap of format {kind}")


def rename(font, name):
    texts = name + u16(font, name + 4)
    records = []
    for at in range(name + 6, name + 6 + 12 * u16(font, name + 2), 12):
        platform, _, _, what, length, offset = struct.unpack_from(">6H", font, at)
        records.append((what, "mac_roman" if platform == 1 else "utf-16-be", texts + offset, length))
    for what, coding, at, length in records:
        if what not in RENAMED:
            continue
        for other, _, start, size in records:
            if other not in RENAMED and start < at + length and at < start + size:
                sys.exit(f"figures.py: name {what} shares its text with name {other}, which must stay")
        text = bytes(font[at:at + length]).decode(coding).replace(OLD, NEW).encode(coding)
        font[at:at + length] = text


def checksum(data):
    data = bytes(data) + bytes(-len(data) % 4)
    return sum(struct.unpack(f">{len(data) // 4}I", data)) % 2 ** 32


def main():
    if len(sys.argv) != 3:
        sys.exit(__doc__)
    font = bytearray(Path(sys.argv[1]).read_bytes())
    parts = tables(font)
    change_digits(font, parts["cmap"][1])
    rename(font, parts["name"][1])
    head = parts["head"][1]
    struct.pack_into(">I", font, head + 8, 0)
    for entry, offset, length in parts.values():
        struct.pack_into(">I", font, entry + 4, checksum(font[offset:offset + length]))
    struct.pack_into(">I", font, head + 8, (0xB1B0AFBA - checksum(font)) % 2 ** 32)
    Path(sys.argv[2]).write_bytes(font)


if __name__ == "__main__":
    main()
