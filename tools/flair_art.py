#!/usr/bin/env python3
"""Draws what supporters can wear: the frames around a portrait, the banners behind a row of the player list, and the
moving pictures for a card.

    python3 tools/flair_art.py            writes the folders frames, banners and movement in src/resources/art
    python3 tools/flair_art.py --check    only checks the files that are there
    python3 tools/flair_art.py --same     checks them, and that they are what it would write now

The frames and what moves are shapes in this file. The banners are cut from art/scenes. The colors come from
Core_Theme.lua. It needs nothing but Python, and the same sources always give the same pictures. It ends with 1, and says
why, if a picture is wrong.
"""
import argparse
import colorsys
import math
import random
import re
import struct
import sys
import tempfile
import zlib
from concurrent.futures import ProcessPoolExecutor
from pathlib import Path

REPO = Path(__file__).resolve().parent.parent
ART = REPO / "src" / "resources" / "art"
THEME = REPO / "src" / "scripts" / "StickMUD" / "Core_Theme.lua"
# Of the pictures that stand still, and of those that move.
MOST_BYTES, MOST_MOVING = 1024 * 1024, 3 * 1024 * 1024
LEAST_CONTRAST = 4.5

# ---- Colors ---------------------------------------------------------------------------------------------------------


def rgb(color):
    return tuple(int(color[i:i + 2], 16) for i in (1, 3, 5))


def theme_colors():
    """The banners' fills, and the tokens of day and night, from the theme."""
    lua = THEME.read_text("utf-8")
    fills = {name: rgb(color) for name, color in re.findall(r'(\w+)"?\]? = \{ fill = "(#\w{6})"', lua)}
    modes = {mode: {name: rgb(color) for name, color in re.findall(r'(\w+) = "(#\w{6})"', part)}
             for mode, part in re.findall(r"\n  (day|night) = \{(.*?)\n  \}", lua, re.DOTALL)}
    return fills, modes


FILLS, MODES = theme_colors()
# Black on gold, as on the theme's buttons, and the ink of the portraits.
INK = rgb(re.search(r'\["or"\] = \{.*?on = "(#\w{6})"', THEME.read_text("utf-8")).group(1))
GOLD, LIGHT_GOLD, DARK_GOLD = FILLS["or"], MODES["night"]["or_tint"], MODES["day"]["or_tint"]


def luminance(color):
    linear = [v / 12.92 if v <= 0.04045 else ((v + 0.055) / 1.055) ** 2.4 for v in (c / 255 for c in color)]
    return 0.2126 * linear[0] + 0.7152 * linear[1] + 0.0722 * linear[2]


def contrast(a, b):
    a, b = luminance(a), luminance(b)
    return (max(a, b) + 0.05) / (min(a, b) + 0.05)


def over(color, alpha, ground):
    return tuple(alpha * c + (1 - alpha) * g for c, g in zip(color, ground))


# ---- PNG ------------------------------------------------------------------------------------------------------------


def write_png(path, width, rows, kind, *chunks):
    """rows: the bytes of each row, in color of the given kind with 8 bits for a value."""
    parts = [(b"IHDR", struct.pack(">IIBBBBB", width, len(rows), 8, kind, 0, 0, 0)), *chunks,
             (b"IDAT", zlib.compress(b"".join(b"\0" + row for row in rows), 9)), (b"IEND", b"")]
    path.parent.mkdir(parents=True, exist_ok=True)
    written = b"\x89PNG\r\n\x1a\n"
    for name, data in parts:
        written += struct.pack(">I", len(data)) + name + data + struct.pack(">I", zlib.crc32(name + data))
    path.write_bytes(written)


def read_png(path):
    """The rows of (red, green, blue, alpha) of a picture that write_png wrote."""
    data, at, parts = path.read_bytes(), 8, {}
    while at < len(data):
        length = struct.unpack_from(">I", data, at)[0]
        parts[data[at + 4:at + 8]] = data[at + 8:at + 8 + length]
        at += 12 + length
    width, height, _, kind = struct.unpack_from(">IIBB", parts[b"IHDR"])
    step = 4 if kind == 6 else 1
    raw, line = zlib.decompress(parts[b"IDAT"]), 1 + width * step
    rows = [raw[y * line + 1:(y + 1) * line] for y in range(height)]
    if kind == 6:
        return [[tuple(row[x:x + 4]) for x in range(0, len(row), 4)] for row in rows]
    colors = [tuple(parts[b"PLTE"][i * 3:i * 3 + 3]) + (alpha,) for i, alpha in enumerate(parts[b"tRNS"])]
    return [[colors[value] for value in row] for row in rows]


# ---- Frames ---------------------------------------------------------------------------------------------------------

# In pixels of the card, where the portrait is 104 by 116. The files have twice as many, like the portraits.
PORTRAIT, MARGIN, SCALE = (104, 116), 16, 2
LEFT, TOP, RIGHT, BOTTOM = MARGIN, MARGIN, MARGIN + PORTRAIT[0], MARGIN + PORTRAIT[1]
MIDDLE = (LEFT + RIGHT) / 2
FRAME = tuple(side + 2 * MARGIN for side in PORTRAIT)
RAIL = 3
# A line of ink around all gold: without it a gold frame is lost on the gold band of a card, and pale by day.
KEYLINE = 0.9
SAMPLES = 16


def curve(start, *points):
    """The points of a Bézier curve after its start."""
    points = (start, *points)
    last, found = len(points) - 1, []
    for step in range(1, 13):
        t = step / 12
        shares = [math.comb(last, i) * (1 - t) ** (last - i) * t ** i for i in range(last + 1)]
        found.append(tuple(sum(share * point[axis] for share, point in zip(shares, points)) for axis in (0, 1)))
    return found


def outline(start, *curves):
    shape = [start]
    for points in curves:
        shape += curve(shape[-1], *points)
    return shape


# Each stands on (0, 0) and points up, only the star and the diamond have it in their middle.
LEAF = outline((-6, 0), ((-5, -8), (1, -11), (7, -11)), ((7, -5), (2, 0), (-6, 0)))
LEAF_SHADE = outline((-6, 0), ((7, -11),), ((7, -5), (2, 0), (-6, 0)))
THORN = [(-4, 0), (3, -12), (4, 0)]
THORN_SHADE = [(0.6, 0), (3, -12), (4, 0)]
FLAME = outline((-5, 0), ((-7, -6), (-1, -8), (-1, -15)), ((4, -11), (7, -5), (5, 0)))
FLAME_HEART = outline((-1.6, 0), ((-3, -4), (0.4, -4), (0.6, -8.5)), ((3, -5), (3.6, -2), (2.6, 0)))
# A flame at the side of the portrait: it leaves the rail and turns up.
TONGUE = outline((-2, 6), ((5, 6), (11, 0), (10.5, -12)), ((8, -6), (4, -5), (-2, -4)))
TONGUE_HEART = outline((0.5, 3.4), ((4, 3.4), (8, 0), (8.6, -6)), ((6.6, -2.4), (4, -1.6), (0.5, -1.4)))
STAR = [(0, -6), (1.8, -1.8), (6, 0), (1.8, 1.8), (0, 6), (-1.8, 1.8), (-6, 0), (-1.8, -1.8)]
STAR_SHADES = [[(0, 0), STAR[i], STAR[i + 1]] for i in range(0, 8, 2)]
DIAMOND = [(-4, 0), (0, -4), (4, 0), (0, 4)]


def area(shape):
    return sum(a[0] * b[1] - b[0] * a[1] for a, b in zip(shape, shape[1:] + shape[:1])) / 2


def turned(shape):
    """The shape with its points in the order that counts as a filling, not as a hole."""
    return shape if area(shape) > 0 else shape[::-1]


def placed(shape, x, y, angle=0, size=1, mirrored=False):
    side = -size if mirrored else size
    cos, sin = math.cos(math.radians(angle)), math.sin(math.radians(angle))
    return turned([(x + px * side * cos - py * size * sin, y + px * side * sin + py * size * cos) for px, py in shape])


def grown(shape, by):
    """The loops that cover a shape and all that is near it."""
    loops, circle = [shape], [(by * math.cos(i * math.pi / 8), by * math.sin(i * math.pi / 8)) for i in range(16)]
    for (ax, ay), (bx, by_) in zip(shape, shape[1:] + shape[:1]):
        length = math.hypot(bx - ax, by_ - ay)
        if length:
            nx, ny = (by_ - ay) / length * by, (ax - bx) / length * by
            loops.append(turned([(ax + nx, ay + ny), (ax - nx, ay - ny), (bx - nx, by_ - ny), (bx + nx, by_ + ny)]))
            loops.append([(ax + x, ay + y) for x, y in circle])
    return loops


def box(inner, outer):
    """A frame around the portrait, from one distance to another."""
    def rectangle(by):
        return [(LEFT - by, TOP - by), (RIGHT + by, TOP - by), (RIGHT + by, BOTTOM + by), (LEFT - by, BOTTOM + by)]
    return [rectangle(outer), rectangle(inner)[::-1]]


class Canvas:
    def __init__(self, size=FRAME):
        self.width, self.height = (SCALE * side for side in size)
        self.rows = [[(0.0, 0.0, 0.0, 0.0)] * self.width for _ in range(self.height)]

    def fill(self, loops, color):
        edges = []
        for loop in loops:
            for (ax, ay), (bx, by) in zip(loop, loop[1:] + loop[:1]):
                if ay != by:
                    ends = sorted(((ay * SCALE, ax * SCALE), (by * SCALE, bx * SCALE)))
                    edges.append((*ends[0], *ends[1], 1 if ay < by else -1))
        top = max(0, math.floor(min(edge[0] for edge in edges)))
        bottom = min(self.height, math.ceil(max(edge[2] for edge in edges)))
        left = max(0, math.floor(min(min(edge[1], edge[3]) for edge in edges)))
        right = min(self.width, math.ceil(max(max(edge[1], edge[3]) for edge in edges)))
        # Each row looks only at the edges that reach it: a frame has thousands.
        reaching = [[] for _ in range(top, bottom)]
        for edge in edges:
            for y in range(max(top, math.floor(edge[0])), min(bottom, math.ceil(edge[2]))):
                reaching[y - top].append(edge)
        for y in range(top, bottom):
            self.lay(self.rows[y], self.cover(y, reaching[y - top]), color, left, right)

    def cover(self, y, edges):
        """How much of each pixel in a row lies inside the edges: exact across, by samples down."""
        covered = [0.0] * (self.width + 1)
        for sample in range(SAMPLES):
            line = y + (sample + 0.5) / SAMPLES
            inside, start = 0, 0
            for x, way in sorted((ax + (line - ay) * (bx - ax) / (by - ay), way)
                                 for ay, ax, by, bx, way in edges if ay <= line < by):
                if inside == 0:
                    start = x
                inside += way
                a, b = max(0.0, start), min(float(self.width), x)
                if inside == 0 and b > a:
                    first, last = int(a), int(b)
                    if first == last:
                        covered[first] += (b - a) / SAMPLES
                        continue
                    covered[first] += (first + 1 - a) / SAMPLES
                    for i in range(first + 1, last):
                        covered[i] += 1 / SAMPLES
                    covered[last] += (b - last) / SAMPLES
        return covered

    @staticmethod
    def lay(row, covered, color, left, right):
        for x in range(left, right):
            alpha = min(covered[x], 1.0)
            if alpha > 0:
                red, green, blue, under = row[x]
                rest = under * (1 - alpha)
                total = alpha + rest
                row[x] = (*((c * alpha + u * rest) / total for c, u in zip(color, (red, green, blue))), total)

    def save(self, path):
        write_png(path, self.width, [bytes(round(value) for red, green, blue, alpha in row
                                           for value in (red, green, blue, alpha * 255)) for row in self.rows], 6)


def ornaments(kind, bend=None):
    """What a frame has around its rail: (shape, the color and the shape of each detail on it). bend(number, x, y, shape)
    gives the shape of the ornament at x and y at one moment of a moving picture."""
    found = []

    def add(shape, details, x, y, **how):
        if bend:
            number = len(found)
            shape, details = bend(number, x, y, shape), [(color, bend(number, x, y, detail)) for color, detail in details]
        found.append((placed(shape, x, y, **how), [(color, placed(detail, x, y, **how)) for color, detail in details]))

    # Where they stand: just inside the rail's outer edge, so that no gap can show.
    above, below, left, right = TOP - RAIL + 1, BOTTOM + RAIL - 1, LEFT - RAIL + 1, RIGHT + RAIL - 1
    if kind == "line":
        for x in (LEFT - 6, RIGHT + 6):
            for y in (TOP - 6, BOTTOM + 6):
                add(DIAMOND, [], x, y)
    elif kind == "laurel":
        # Two branches, from the middle of the bottom to the middle of the top.
        shade = [(DARK_GOLD, LEAF_SHADE)]
        for i in range(4):
            for mirrored, way in ((True, 1), (False, -1)):
                add(LEAF, shade, MIDDLE + way * (6.2 + i * 12.8), below, angle=180, mirrored=mirrored)
                add(LEAF, shade, MIDDLE + way * (47.2 - i * 12.8), above, mirrored=mirrored)
        for i in range(10):
            y = BOTTOM - 5 - i * 12.2
            add(LEAF, shade, right, y, angle=90, mirrored=True)
            add(LEAF, shade, left, y, angle=270)
    elif kind == "thorns":
        shade = [(DARK_GOLD, THORN_SHADE)]
        for i in range(9):
            add(THORN, shade, LEFT - 1 + i * 13.25, above)
            add(THORN, shade, RIGHT + 1 - i * 13.25, below, angle=180)
        for i in range(10):
            add(THORN, shade, right, TOP - 1 + i * 13.1, angle=90)
            add(THORN, shade, left, BOTTOM + 1 - i * 13.1, angle=270)
    elif kind == "flames":
        heart, tongue = [(LIGHT_GOLD, FLAME_HEART)], [(LIGHT_GOLD, TONGUE_HEART)]
        for i, size in enumerate((0.7, 0.84, 0.68, 0.8, 0.84, 0.66, 0.84, 0.72)):
            add(FLAME, heart, LEFT + 3 + i * 14, above, size=size)
        for i, size in enumerate((0.8, 1.06, 0.86, 1.1, 0.88, 1.1, 0.9)):
            add(TONGUE, tongue, right, BOTTOM - 3 - i * 17.2, size=size)
            add(TONGUE, tongue, left, BOTTOM - 3 - i * 17.2, size=size, mirrored=True)
    elif kind == "stars":
        shade = [(DARK_GOLD, points) for points in STAR_SHADES]
        x0, y0, x1, y1 = LEFT - 8.4, TOP - 8.4, RIGHT + 8.4, BOTTOM + 8.4
        for i in range(9):
            for y in (y0, y1):
                add(STAR, shade, x0 + (x1 - x0) * i / 8, y, size=0.7 if i % 2 else 1)
        for i in range(1, 8):
            for x in (x0, x1):
                add(STAR, shade, x, y0 + (y1 - y0) * i / 8, size=0.7 if i % 2 else 1)
    return found


FRAMES = ("line", "laurel", "thorns", "flames", "stars")


def frame_canvas(kind, bend=None, tone=None):
    """tone(number) is the color of an ornament, if not gold."""
    canvas, rails, shapes = Canvas(), [(0, RAIL)], ornaments(kind, bend)
    if kind == "line":
        rails.append((5.2, 6.8))
    for inner, outer in rails:
        canvas.fill(box(max(inner - KEYLINE, 0), outer + KEYLINE), INK)
    for shape, _ in shapes:
        canvas.fill(grown(shape, KEYLINE), INK)
    for inner, outer in rails:
        canvas.fill(box(inner, outer), GOLD)
    for number, (shape, details) in enumerate(shapes):
        canvas.fill([shape], tone(number) if tone else GOLD)
        for color, detail in details:
            canvas.fill([detail], color)
    # The portrait stays free, whatever stands on the rail.
    for row in canvas.rows[TOP * SCALE:BOTTOM * SCALE]:
        row[LEFT * SCALE:RIGHT * SCALE] = [(0.0, 0.0, 0.0, 0.0)] * (PORTRAIT[0] * SCALE)
    return canvas


# ---- Movement -------------------------------------------------------------------------------------------------------

# A GIF has no half transparent edges, so what moves is drawn like the prints: colors inside a line of ink. Only that
# line's outer edge is hard. And Mudlet scales a GIF to the points of the screen, not to its pixels, so none is scaled:
# "@2x" in the name makes Qt show it at half its size, with all its pixels where the screen has them.
STEPS, DELAY = 24, 10
# What moves over a scene takes only the place it needs: its size, and in it the point that lies on the scene's own.
# Card_Player.lua knows that point too, as every card shows another part of the scene.
PLACES = {
    "fire": ((240, 68), (150, 28)),
    "water": ((144, 32), (72, 14)),
    "earth": ((46, 40), (6, 36)),
    "wind": ((160, 58), (84, 34)),
    "spirit": ((150, 56), (68, 42)),
}


def bright(realm, light, strong):
    """The realm's color with another lightness and saturation."""
    hue = colorsys.rgb_to_hls(*(value / 255 for value in FILLS[realm]))[0]
    return tuple(round(255 * value) for value in colorsys.hls_to_rgb(hue, light, strong))


# As bright as an ember.
HOT = bright("fire", 0.54, 0.9)
RIPPLE, RIPPLE_LIGHT = bright("water", 0.46, 0.75), bright("water", 0.72, 0.8)
FLAG, FLAG_LIGHT = bright("earth", 0.4, 0.5), bright("earth", 0.62, 0.5)
GUST, GUST_EDGE = bright("wind", 0.84, 0.6), bright("wind", 0.32, 0.4)
WISP, WISP_LIGHT = bright("spirit", 0.66, 0.85), bright("spirit", 0.9, 0.9)
SHINE = bright("or", 0.76, 0.85)
# The ink around what moves over a scene.
FINE = 0.45
# How high the glow in the volcano's mouth stands from left to right, by turns.
GLOW = ((0.8, 2.6, 1.2, 4.2, 2, 3.2, 1, 2), (1.8, 1, 3.4, 1.8, 4.6, 1.6, 2.6, 0.8),
        (1, 2.2, 1.6, 3.4, 1.4, 4, 1.8, 1.4))


def lick(step):
    """How the flames of a frame stand at a step: each has its own time, and all are back at the end."""
    def bend(number, _x, _y, shape):
        chance = random.Random(number)
        turns, start, other = chance.choice((2, 3, 3)), chance.random(), chance.random()
        turn = math.tau * (turns * step / STEPS + start)
        high = 0.8 + 0.13 * math.sin(turn) + 0.07 * math.sin(2 * turn + math.tau * other)
        side = 1.5 * math.sin(turn - 1.2)
        # The foot stays where it is, and the tip goes farthest.
        return [(x + side * (min(y, 0) / 15) ** 2, y * high if y < 0 else y) for x, y in shape]
    return bend


def sway(step):
    """A breeze that goes up both branches of the laurel."""
    def bend(_number, x, y, shape):
        along = (BOTTOM - y + abs(x - MIDDLE)) / 170
        turn = math.tau * (step / STEPS - along)
        return placed(shape, 0, 0, 9 * math.sin(turn) + 4 * math.sin(2 * turn + 1))
    return bend


def creep(step):
    """The thorns grow and draw back, in waves that go around the portrait."""
    def bend(_number, x, y, shape):
        around = math.atan2(y - (TOP + BOTTOM) / 2, x - MIDDLE) / math.tau
        high = 0.76 + 0.24 * math.sin(math.tau * (3 * around - step / STEPS))
        return [(px, py * high) for px, py in shape]
    return bend


def star_canvas(step):
    """Each star shines up at its own time, and is small between."""
    def shine(number):
        return max(math.sin(math.tau * (step / STEPS + random.Random(number + 40).random())), 0) ** 2

    def bend(number, _x, _y, shape):
        return placed(shape, 0, 0, size=0.74 + 0.26 * shine(number))

    def tone(number):
        light = shine(number)
        return SHINE if light > 0.85 else LIGHT_GOLD if light > 0.4 else GOLD
    return frame_canvas("stars", bend, tone)


def glint(canvas, step):
    """A band of light that goes over the gold from one corner to the other, and then stays away for a while."""
    reach = canvas.width + canvas.height
    middle = -40 + (reach + 80) * step / (STEPS - 6)
    for y, row in enumerate(canvas.rows):
        for x, (red, green, blue, alpha) in enumerate(row):
            light = ramp(1 - abs(x + y - middle) / 44, 0, 0.5)
            if alpha and light:
                gold = ramp(red, INK[0], GOLD[0]) * light
                row[x] = (*(c + gold * (to - by) for c, to, by in zip((red, green, blue), SHINE, GOLD)), alpha)
    return canvas


def streak(x, y, angle, length, width):
    """A stroke of the burin with its thick end ahead at x and y, and one inside it that is as hot as gold."""
    side = [(0.12, -0.02), (0.36, 0.05), (0.5, 0.2), (0.38, 0.5), (0.2, 0.8)]
    shape = [(w * width, t * length) for w, t in side] + [(0, length)] + \
        [(-w * width, t * length) for w, t in side[::-1]]
    heart = [(px * 0.5, length * 0.12 + py * 0.55) for px, py in shape]
    return placed(shape, x, y, angle), placed(heart, x, y, angle)


def sparks(step):
    """What the volcano throws out: most sails off below its smoke, a few pieces fall on the slopes. Each begins once
    in a round and is gone before the next. Yields where, which way, how long and how wide."""
    chance, count = random.Random(11), 15
    for i in range(count):
        falls, round_one = i % 5 == 3, i % 5 == 1
        life = 0.5 + 0.2 * chance.random() if falls else 0.62 + 0.3 * chance.random()
        # How far it goes to the right, how high at most, and how low it ends.
        far, peak, end = chance.random(), chance.random(), chance.random()
        if falls:
            far, peak, end = (30 + 26 * far) * (1 if i % 2 else -0.7), 9 + 5 * peak, 14 + 10 * end
        else:
            far, peak, end = -48 - 78 * far, 8 + 13 * peak, -6 + 26 * end
        mouth, size = -5 + 10 * chance.random(), 0.85 + 0.3 * chance.random()
        age = ((step / STEPS - (i * 7 % count) / count) % 1) / life
        # The last of it would be more ink than fire.
        if age >= (0.55 if round_one else 0.9):
            continue
        rise = 2 * peak * (1 + math.sqrt(1 + end / peak))

        def at(when):
            # Fast out of the mouth, and slower the longer it is in the air.
            way = (1 - math.exp(-1.9 * when)) / (1 - math.exp(-1.9))
            return mouth + far * way, -rise * way + (rise + end) * way ** 2
        (x, y), (ax, ay) = at(age), at(age + 0.02)
        rest = 1 - age
        width = size * (1.7 + 1.5 * rest) * (1.3 if round_one else 1)
        length = width * 1.1 if round_one else size * (3.8 + 8.0 * rest) * min(1, 0.6 + 5 * age)
        yield x, y, math.degrees(math.atan2(ay - y, ax - x)) + 90, length, width


def spark_canvas(step):
    size, (left, top) = PLACES["fire"]
    canvas = Canvas(size)

    def ink(shape):
        canvas.fill(grown(shape, FINE), INK)
    tips = zip(range(-7, 8, 2), GLOW[step // 2 % len(GLOW)])
    glow = [(-8.5, 0.6), *((x, -high) for x, high in tips), (8.5, 0.6), (4, 1.6), (-4, 1.6)]
    ink(placed(glow, left, top))
    canvas.fill([placed(glow, left, top)], HOT)
    canvas.fill([placed([(x * 0.7, 0.9 + (y - 0.9) * 0.55) for x, y in glow], left, top)], LIGHT_GOLD)
    for x, y, angle, length, width in sparks(step):
        shape, heart = streak(left + x, top + y, angle, length, width)
        ink(shape)
        canvas.fill([shape], HOT)
        if width > 2:
            canvas.fill([heart], LIGHT_GOLD)
    return canvas


def line(points, width, more=0.0):
    """The loops of a stroke along the points. width(share) is how wide it is at each share of its length."""
    loops, last = [], len(points) - 1
    sides = []
    for i, (x, y) in enumerate(points):
        (ax, ay), (bx, by) = points[max(i - 1, 0)], points[min(i + 1, last)]
        length, half = math.hypot(bx - ax, by - ay), width(i / last) / 2 + more
        nx, ny = (by - ay) / length * half, (ax - bx) / length * half
        sides.append(((x + nx, y + ny), (x - nx, y - ny)))
        if more and i in (0, last):
            loops.append([(x + half * math.cos(k * math.pi / 8), y + half * math.sin(k * math.pi / 8)) for k in range(16)])
    for (a, b), (c, d) in zip(sides, sides[1:]):
        loops.append(turned([a, b, d, c]))
    return loops


def ripple_canvas(step):
    """Rings in the water around the boat, as it rocks. Each opens at its front, and gets thinner as it grows."""
    size, (left, top) = PLACES["water"]
    canvas, rings = Canvas(size), 3
    for ring in range(rings):
        age = (step / STEPS + ring / rings) % 1
        wide, thick = 25 + 42 * age, 2.6 * min(1, 0.35 + 4 * age) * (1 - 0.62 * age)
        if age > 0.92:
            continue
        # The parts of the front half of the ring that are drawn, in shares of it. They draw together as it fades.
        for begin, end in ((0.03, 0.25), (0.3, 0.62), (0.68, 0.97)) if ring % 2 else ((0.03, 0.36), (0.42, 0.7), (0.76, 0.97)):
            middle, half = (begin + end) / 2, (end - begin) / 2 * (1 - 0.55 * age ** 2)
            points = []
            for i in range(17):
                angle = math.pi * (middle + half * (i / 8 - 1))
                points.append((left + wide * math.cos(angle), top - 4 + (0.2 + 0.06 * age) * wide * math.sin(angle)))

            def width(share):
                return thick * math.sin(math.pi * min(max(share, 0.04), 0.96)) ** 0.7
            canvas.fill(line(points, width, FINE), INK)
            canvas.fill(line(points, width), RIPPLE)
            if age < 0.6:
                canvas.fill(line(points[4:13], lambda share: 0.4 * width(0.25 + share / 2)), RIPPLE_LIGHT)
    return canvas


def flag_canvas(step):
    """A pennant on the tower, that waves from its pole to its two tails."""
    size, (left, top) = PLACES["earth"]
    canvas, high, long = Canvas(size), 29, 34

    def at(share, across):
        wave = 2.6 * share ** 0.8 * math.sin(math.tau * (1.15 * share - 2 * step / STEPS))
        return left + 0.6 + long * share - 0.5 * abs(wave), top - high + 7.5 + 1.5 * share + wave + across

    def cloth(low, up, end=1.0):
        upper = [at(end * i / 16, low * (1 - 0.35 * end * i / 16)) for i in range(17)]
        lower = [at(end * i / 16, up * (1 - 0.35 * end * i / 16)) for i in range(17)]
        return upper, lower
    upper, lower = cloth(-6, 6)
    shape = turned(upper + [at(0.78, 0)] + lower[::-1])
    stripe = turned(cloth(-1.7, 1.7, 0.76)[0] + cloth(-1.7, 1.7, 0.76)[1][::-1])
    pole = [(left, top + 1), (left, top - high)]
    canvas.fill(line(pole, lambda _: 1.5), INK)
    canvas.fill(grown(shape, 0.7), INK)
    canvas.fill([shape], FLAG)
    canvas.fill([stripe], FLAG_LIGHT)
    canvas.fill(grown(placed(DIAMOND, left, top - high, size=0.55), 0.6), INK)
    canvas.fill([placed(DIAMOND, left, top - high, size=0.55)], FLAG_LIGHT)
    return canvas


def gust_path(long, curl, wave, mirrored):
    """A line of wind that rolls up at its end."""
    way = -1 if mirrored else 1
    points = [(long * i / 30, way * wave * math.sin(math.tau * 0.8 * i / 30)) for i in range(31)]
    (ax, ay), (bx, by) = points[-2:]
    angle = math.atan2(by - ay, bx - ax)
    for i in range(1, 31):
        # The circle gets narrower as it closes.
        angle -= way * math.tau * 1.05 / 30
        length = math.tau * curl * (1 - 0.6 * i / 30) / 30
        bx, by = bx + length * math.cos(angle), by + length * math.sin(angle)
        points.append((bx, by))
    return points


# Where each gust begins, how long it is, how wide it rolls up, how much it waves, whether it rolls down, and when.
GUSTS = ((-74, -9, 88, 9, 2.5, False, 0.0), (-46, 10, 74, 6.5, -2, True, 0.36), (-20, -14, 56, 6, 1.5, False, 0.66))


def gust_canvas(step):
    size, (left, top) = PLACES["wind"]
    canvas = Canvas(size)
    for x, y, long, curl, wave, mirrored, start in GUSTS:
        age = ((step / STEPS - start) % 1) / 0.72
        if age >= 1:
            continue
        points = [(left + x + px, top + y + py) for px, py in gust_path(long, curl, wave, mirrored)]
        count = len(points) - 1
        # The head runs ahead and waits at the end, while the tail comes after it.
        head, tail = min(1, age * 1.7), max(0, age * 1.5 - 0.5)
        first, last = round(count * tail), round(count * head)
        if last - first < 24:
            continue

        def width(share):
            return 2.6 * min(1, share * 3 + 0.1, (1 - share) * 9 + 0.35)
        canvas.fill(line(points[first:last + 1], width, 0.95), GUST_EDGE)
        canvas.fill(line(points[first:last + 1], width), GUST)
    return canvas


WISP_SHAPE = outline((0, 4.2), ((-4.6, 4.2), (-4.4, -1.5), (0.4, -10)), ((1.6, -4), (4.6, -1), (4.4, 1.5)),
                     ((4.2, 3.4), (2.4, 4.2), (0, 4.2)))
# Where each hangs, how large it is, how far it goes to the sides and up, and when.
WISPS = ((0, -5, 1.2, 0.8, 1.2, 0.0), (-34, -17, 0.8, 7, 5, 0.3), (33, -22, 0.95, 5, 4.5, 0.62), (-53, -1, 0.62, 6, 3.5, 0.8),
         (58, -4, 0.7, 6, 5, 0.45))


def wisp_canvas(step):
    """The lights between the graves hang in the air, and lean the way they go."""
    size, (left, top) = PLACES["spirit"]
    canvas = Canvas(size)
    for x, y, large, side, up, start in WISPS:
        turn = math.tau * (step / STEPS + start)
        high = 1 + 0.14 * math.sin(3 * turn)
        lean = -14 * math.cos(turn)
        shape = [(px + 0.5 * math.sin(2 * turn) * (min(py, 0) / 8) ** 2, py * (high if py < 0 else 1))
                 for px, py in WISP_SHAPE]
        where = left + x + side * math.sin(turn), top + y + up * math.sin(2 * turn) / 2, lean
        whole = placed(shape, *where, large)
        canvas.fill(grown(whole, 0.6), INK)
        canvas.fill([whole], WISP)
        canvas.fill([placed([(px * 0.5, 1 + py * 0.55) for px, py in shape], *where, large)], WISP_LIGHT)
    return canvas


MOVING = {
    "scene-fire": (spark_canvas, (INK, HOT, LIGHT_GOLD)),
    "scene-water": (ripple_canvas, (INK, RIPPLE, RIPPLE_LIGHT)),
    "scene-earth": (flag_canvas, (INK, FLAG, FLAG_LIGHT)),
    "scene-wind": (gust_canvas, (GUST_EDGE, GUST)),
    "scene-spirit": (wisp_canvas, (INK, WISP, WISP_LIGHT)),
    "frame-line": (lambda step: glint(frame_canvas("line"), step), (INK, GOLD, SHINE)),
    "frame-laurel": (lambda step: frame_canvas("laurel", sway(step)), (INK, GOLD, DARK_GOLD)),
    "frame-thorns": (lambda step: frame_canvas("thorns", creep(step)), (INK, GOLD, DARK_GOLD)),
    "frame-flames": (lambda step: frame_canvas("flames", lick(step)), (INK, GOLD, LIGHT_GOLD)),
    "frame-stars": (star_canvas, (INK, GOLD, DARK_GOLD, LIGHT_GOLD, SHINE)),
}


def tones(colors):
    """At most 15 colors: those given, and what lies between two of them where one is drawn over the other."""
    pairs = [(a, b) for i, a in enumerate(colors) for b in colors[i + 1:]]
    between = 4 if len(pairs) <= 3 else 1
    return list(colors) + [tuple(round(v) for v in over(b, part / (between + 1), a))
                           for a, b in pairs for part in range(1, between + 1)]


def indexed(canvas, colors):
    """The rows as numbers of colors, 0 for nothing there."""
    known = {}

    def number(red, green, blue, alpha):
        # No sine is the same to its last digit everywhere, so nothing may hang on that digit.
        if alpha < 0.4999:
            return 0
        color = round(red, 2), round(green, 2), round(blue, 2)
        if color not in known:
            known[color] = 1 + min(range(len(colors)),
                                   key=lambda i: sum((a - b) ** 2 for a, b in zip(color, colors[i])))
        return known[color]
    return [bytes(number(*pixel) for pixel in row) for row in canvas.rows]


def lzw(pixels, depth):
    clear, end = 1 << depth, (1 << depth) + 1
    # What is packed but not yet in a whole byte, and how many bits that is. It begins with "clear".
    held, count, packed = clear, depth + 1, bytearray()
    table, size, following, code = {}, depth + 1, end + 1, pixels[0]
    for pixel in (*pixels[1:], None):
        longer = table.get((code, pixel))
        if longer is not None:
            code = longer
            continue
        held |= code << count
        count += size
        if pixel is None:
            break
        if following < 4096:
            table[code, pixel] = following
            size += following >> size
            following += 1
        else:
            held |= clear << count
            count += size
            table, size, following = {}, depth + 1, end + 1
        while count >= 8:
            packed.append(held & 255)
            held, count = held >> 8, count - 8
        code = pixel
    # The reader makes one more entry before it takes the last code.
    size += following >> size if following < 4096 else 0
    held |= end << count
    packed += held.to_bytes((count + size + 7) // 8, "little")
    return bytes(packed)


def write_gif(path, pictures, colors, delay=DELAY, again=True):
    """pictures: for each step the rows of numbers, 0 for transparent, else the number of a color from 1 on."""
    width, height, depth = len(pictures[0][0]), len(pictures[0]), 4
    table = b"".join(bytes(color) for color in [(0, 0, 0), *colors]).ljust(3 << depth, b"\0")
    written = struct.pack("<6sHHBBB", b"GIF89a", width, height, 0xF0 | depth - 1, 0, 0) + table
    if again:
        written += b"\x21\xff\x0bNETSCAPE2.0\x03\x01\0\0\0"
    for rows in pictures:
        # A step with nothing in it keeps one empty pixel.
        used = [y for y, row in enumerate(rows) if any(row)] or [0]
        columns = [x for x, column in enumerate(zip(*rows)) if any(column)] or [0]
        top, bottom, left, right = used[0], used[-1] + 1, columns[0], columns[-1] + 1
        data = lzw(b"".join(row[left:right] for row in rows[top:bottom]), depth)
        # 9: 0 is transparent, and what a step drew goes before the next one.
        written += struct.pack("<BBBBHBB", 0x21, 0xF9, 4, 9, delay, 0, 0)
        written += struct.pack("<BHHHHBB", 0x2C, left, top, right - left, bottom - top, 0, depth)
        written += b"".join(bytes([len(part)]) + part for part in (data[i:i + 255] for i in range(0, len(data), 255)))
        written += b"\0"
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_bytes(written + b"\x3b")


def unpacked(data, depth):
    clear = 1 << depth
    bits, count, size, found, table, last = 0, 0, depth + 1, bytearray(), {}, None
    for byte in data:
        bits, count = bits | byte << count, count + 8
        while count >= size:
            code, bits, count = bits & (1 << size) - 1, bits >> size, count - size
            if code == clear:
                table, size, last = {i: bytes([i]) for i in range(clear)}, depth + 1, None
                following = clear + 2
                continue
            if code == clear + 1:
                return bytes(found)
            if code not in table and last is None:
                raise ValueError("a code before its time")
            entry = table[code] if code in table else last + last[:1]
            found += entry
            if last is not None and following < 4096:
                table[following] = last + entry[:1]
                following += 1
                size = min(size + (following >> size), 12)
            last = entry
    raise ValueError("a step without its end")


def read_gif(path):
    """Its size, and the delay and the rows of numbers of each step, of a picture that write_gif wrote."""
    data = path.read_bytes()
    width, height, flags = struct.unpack_from("<HHB", data, 6)
    at, steps, delay = 13 + (6 << (flags & 7)), [], None
    while data[at] != 0x3B:
        kind = data[at]
        if kind == 0x21:
            delay = struct.unpack_from("<H", data, at + 4)[0] if data[at + 1] == 0xF9 else delay
            at += 2
        elif kind == 0x2C:
            left, top, wide, high = struct.unpack_from("<HHHH", data, at + 1)
            depth, at = data[at + 10], at + 11
        else:
            raise ValueError(f"part {kind:x}")
        parts = []
        while data[at]:
            parts.append(data[at + 1:at + 1 + data[at]])
            at += 1 + data[at]
        at += 1
        if kind == 0x2C:
            pixels, rows = unpacked(b"".join(parts), depth), [bytes(width)] * height
            for y in range(high):
                row = pixels[y * wide:(y + 1) * wide]
                rows[top + y] = bytes(left) + row + bytes(width - left - wide)
            steps.append((delay, rows))
    return (width, height), steps


def picture(kind, step):
    canvas, colors = MOVING[kind]
    return indexed(canvas(step), tones(colors))


def draw_moving(folder):
    # Each step by itself, on all the processors there are: one after the other this would take most of the time.
    with ProcessPoolExecutor() as pool:
        pictures = {kind: pool.map(picture, [kind] * STEPS, range(STEPS)) for kind in MOVING}
        for kind, steps in pictures.items():
            write_gif(folder / "movement" / f"{kind}@2x.gif", list(steps), tones(MOVING[kind][1]))


# ---- Scenes ---------------------------------------------------------------------------------------------------------

ZIGZAG = sorted(range(64), key=lambda i: (i // 8 + i % 8, i // 8 if (i // 8 + i % 8) % 2 else i % 8))
COSINE = [[math.cos((2 * x + 1) * u * math.pi / 16) * (0.5 if u else math.sqrt(0.125)) for u in range(8)]
          for x in range(8)]


def huffman(counts, values):
    """(length, code) -> value"""
    table, code, at = {}, 0, 0
    for length, count in enumerate(counts, 1):
        for value in values[at:at + count]:
            table[length, code] = value
            code += 1
        at += count
        code *= 2
    return table


class Bits:
    def __init__(self, data):
        self.bits = "".join(f"{byte:08b}" for byte in data.replace(b"\xff\0", b"\xff"))
        self.at = 0

    def symbol(self, table):
        code = 0
        for length in range(1, 17):
            code = code * 2 + (self.bits[self.at] == "1")
            self.at += 1
            if (length, code) in table:
                return table[length, code]
        raise ValueError("not a code of this JPEG")

    def number(self, size):
        if not size:
            return 0
        value = int(self.bits[self.at:self.at + size], 2)
        self.at += size
        return value if value >> size - 1 else value - (1 << size) + 1


def coefficients(bits, dc, ac, before):
    """The first value of a block and the others that are not 0, as (place, value)."""
    found, k = [(0, before + bits.number(bits.symbol(dc)))], 1
    while k < 64:
        code = bits.symbol(ac)
        if code == 0:
            break
        k += code >> 4
        if code & 15:
            found.append((k, bits.number(code & 15)))
        k += 1
    return found


def pixels(found, quantizer):
    """The 8 rows of a block."""
    lines = {}
    for k, value in found:
        v, u = divmod(ZIGZAG[k], 8)
        lines.setdefault(v, []).append((u, value * quantizer[k]))
    lines = {v: [sum(value * COSINE[x][u] for u, value in line) for x in range(8)] for v, line in lines.items()}
    return [[128 + sum(COSINE[y][v] * line[x] for v, line in lines.items()) for x in range(8)] for y in range(8)]


def lightness(path):
    """The rows of a baseline JPEG's lightness, 0 to 255. The scenes are all of that kind, and have no color to lose."""
    data, at, quantizers, tables = path.read_bytes(), 2, {}, {}
    if data[:2] + data[-2:] != b"\xff\xd8\xff\xd9":
        raise ValueError("no JPEG from its start to its end")
    while True:
        marker, length = struct.unpack_from(">HH", data, at)
        part = data[at + 4:at + 2 + length]
        at += 2 + length
        if marker == 0xFFDB:
            quantizers[part[0]] = part[1:65]
        elif marker == 0xFFC0:
            height, width = struct.unpack_from(">HH", part, 1)
            planes = [(part[i + 1] >> 4, part[i + 1] & 15, quantizers[part[i + 2]]) for i in range(6, len(part), 3)]
        elif marker == 0xFFC4:
            tables[part[0]] = huffman(part[1:17], part[17:])
        elif marker == 0xFFDA:
            choices = [part[i] for i in range(2, 1 + 2 * part[0], 2)]
            break
        elif marker != 0xFFE0:
            raise ValueError(f"marker {marker:x}")
    across, down, _ = planes[0]
    wide, high = -(-width // (8 * across)), -(-height // (8 * down))
    rows = [[0.0] * (wide * 8 * across) for _ in range(high * 8 * down)]
    bits, last = Bits(data[at:-2]), [0] * len(planes)
    for unit in range(wide * high):
        for plane, (h, v, quantizer) in enumerate(planes):
            for block in range(h * v):
                found = coefficients(bits, tables[choices[plane] >> 4], tables[16 + (choices[plane] & 15)], last[plane])
                last[plane] = found[0][1]
                if plane == 0:
                    left = 8 * (unit % wide * h + block % h)
                    top = 8 * (unit // wide * v + block // h)
                    for y, row in enumerate(pixels(found, quantizer)):
                        rows[top + y][left:left + 8] = row
    return [row[:width] for row in rows[:height]]


def read_scene(realm):
    path = ART / "scenes" / f"{realm}.jpg"
    try:
        return lightness(path)
    except OSError as problem:
        sys.exit(f"{path} cannot be read: {problem.strerror}")
    except (struct.error, LookupError, ValueError):
        sys.exit(f"{path} is not a whole JPEG of the kind that this script reads")


# ---- Banners --------------------------------------------------------------------------------------------------------

# Twice what a row of 52 pixels takes, without the line below it.
BANNER = (480, 102)
# The left edge, the top and the width of what is cut from each scene, so that its landmark is near the right end
# and nothing strong ends at the top. Beyond the scene is bare paper.
CUTS = {
    "fire": (-130, -4, 760),
    "water": (330, 138, 480),
    "earth": (25, 3, 480),
    "wind": (-345, 3, 900),
    "spirit": (-60, -4, 588),
}
# Columns. Left of the first, words of every color can be read. From there the picture comes out, and only ink can.
CALM, FULL = 290, 390
FADE, DOT = 200, 8
# What counts as all ink and as bare paper in a scene.
TONES = (45, 205)
# Every color that words in a row can have.
WORDS = ("ink", "dim", "or_tint", "fire_tint", "water_tint", "earth_tint", "spirit_tint")
# What a row lies on, and what it turns to under the pointer.
GROUNDS = ("field", "raised")
# Rounding to 8 bits must not take a color below the limit.
SAFE_CONTRAST = LEAST_CONTRAST + 0.05


def strong_color(realm, mode):
    """The realm's color, as far from the panel as words in ink allow."""
    hue, _, saturation = colorsys.rgb_to_hls(*(value / 255 for value in FILLS[realm]))
    ink = MODES[mode]["ink"]
    steps = range(1000) if mode == "day" else range(1000, 0, -1)
    for step in steps:
        color = tuple(round(255 * value) for value in colorsys.hls_to_rgb(hue, step / 1000, saturation))
        if contrast(color, ink) >= SAFE_CONTRAST and (luminance(color) > luminance(ink)) == (mode == "day"):
            return color


def calm_alpha(color, mode):
    """How much of that color all other words can stand on."""
    tokens = MODES[mode]
    return max(alpha for alpha in range(256)
               if all(contrast(over(color, alpha / 255, tokens[ground]), tokens[word]) >= SAFE_CONTRAST
                      for ground in GROUNDS for word in WORDS))


def resampled(values, start, step, count):
    """Cuts from a row, each value the mean of what it covers. What lies beyond an end is bare paper."""
    found = []
    for i in range(count):
        a, total = start + i * step, 0.0
        b = a + step
        for x in range(math.floor(a), math.ceil(b)):
            total += (values[x] if 0 <= x < len(values) else 255) * (min(b, x + 1) - max(a, x))
        found.append(total / step)
    return found


def cut(scene, left, top, width):
    step = width / BANNER[0]
    rows = [resampled(row, left, step, BANNER[0]) for row in scene]
    columns = [resampled(column, top, step, BANNER[1]) for column in zip(*rows)]
    return [list(row) for row in zip(*columns)]


def ramp(value, start, end):
    return min(max((value - start) / (end - start), 0.0), 1.0)


def dot(x, y, share):
    """A print's dots, which grow into one another as the share goes from 0 to 1. The scenes end in them at the left."""
    height = (2 + math.cos(math.tau * (x + y) / DOT) + math.cos(math.tau * (x - y) / DOT)) / 4
    return ramp(height, 1.1 - 1.3 * share, 1.3 - 1.3 * share)


def draw_banner(realm, mode, scene, folder):
    color = strong_color(realm, mode)
    calm = calm_alpha(color, mode)
    # 8 steps for the calm part, which none then leaves by rounding, and 24 above: few enough to keep the files small.
    levels = [round(calm * i / 8) for i in range(8)] + [round(calm + (255 - calm) * i / 23) for i in range(24)]
    rows = []
    for y, line in enumerate(cut(scene, *CUTS[realm])):
        row = bytearray()
        for x, value in enumerate(line):
            drawn = (1 - ramp(value, *TONES)) * dot(x, y, ramp(x, 0, FADE))
            alpha = drawn * (calm + (255 - calm) * ramp(x, CALM, FULL))
            row.append(min(range(len(levels)), key=lambda i: abs(levels[i] - alpha)))
        rows.append(bytes(row))
    write_png(folder / "banners" / f"{realm}-{mode}.png", BANNER[0], rows, 3,
              (b"PLTE", bytes(color) * len(levels)), (b"tRNS", bytes(levels)))


# ---- Checks ---------------------------------------------------------------------------------------------------------


def draw(folder):
    # All are read before the first picture is written.
    scenes = {realm: read_scene(realm) for realm in CUTS}
    for kind in FRAMES:
        frame_canvas(kind).save(folder / "frames" / f"{kind}.png")
    draw_moving(folder)
    for realm, scene in scenes.items():
        for mode in MODES:
            draw_banner(realm, mode, scene, folder)


def files():
    return [ART / "frames" / f"{kind}.png" for kind in FRAMES] + \
        [ART / "banners" / f"{realm}-{mode}.png" for realm in CUTS for mode in MODES] + \
        [ART / "movement" / f"{kind}@2x.gif" for kind in MOVING]


def frame_problems(rows):
    width, height = (SCALE * side for side in FRAME)
    if (len(rows[0]), len(rows)) != (width, height):
        return [f"is {len(rows[0])} by {len(rows)}, not {width} by {height}"]
    found = []
    if any(pixel[3] for row in rows[TOP * SCALE:BOTTOM * SCALE] for pixel in row[LEFT * SCALE:RIGHT * SCALE]):
        found.append("covers a part of the portrait")
    if any(pixel[3] for pixel in rows[0] + rows[-1] + [row[i] for row in rows for i in (0, -1)]):
        found.append("is cut off at an edge")
    return found


def moving_problems(path):
    size, steps = read_gif(path)
    kind, name = path.name.removesuffix("@2x.gif").split("-")
    wanted, found = tuple(SCALE * side for side in (PLACES[name][0] if kind == "scene" else FRAME)), []
    if size != wanted:
        return [f"is {size[0]} by {size[1]}, not {wanted[0]} by {wanted[1]}"]
    if [delay for delay, _ in steps] != [DELAY] * STEPS:
        found.append(f"has not {STEPS} steps of {DELAY} hundredths of a second")
    for _, rows in steps:
        if kind == "frame":
            found += frame_problems([[(0, 0, 0, value) for value in row] for row in rows])
        elif any(rows[0] + rows[-1] + bytes(row[i] for row in rows for i in (0, -1))):
            found.append("is cut off at an edge")
    return sorted(set(found))


def banner_problems(rows, mode):
    if (len(rows[0]), len(rows)) != BANNER:
        return [f"is {len(rows[0])} by {len(rows)}, not {BANNER[0]} by {BANNER[1]}"]
    found, tokens = [], MODES[mode]
    if any(pixel[3] for pixel in rows[0][CALM:]):
        found.append("is cut off at its top")
    for part, words, columns in (("calm part", WORDS, slice(0, CALM)), ("right end", ("ink",), slice(CALM, None))):
        colors = {pixel for row in rows for pixel in row[columns]}
        for word in words:
            least = min(contrast(tuple(map(round, over(pixel[:3], pixel[3] / 255, tokens[ground]))), tokens[word])
                        for pixel in colors for ground in GROUNDS)
            if least < LEAST_CONTRAST:
                found.append(f"leaves {word} only {least:.2f}:1 on its {part}")
    return found


def problems():
    found, total, moving = [], 0, 0
    for path in files():
        name = path.relative_to(ART)
        if not path.exists():
            found.append(f"{name} is missing")
            continue
        size = path.stat().st_size
        total += size
        try:
            if path.suffix == ".gif":
                moving += size
                found += [f"{name} {problem}" for problem in moving_problems(path)]
                continue
            rows = read_png(path)
        except (struct.error, LookupError, ValueError, zlib.error):
            found.append(f"{name} is broken")
            continue
        wrong = frame_problems(rows) if name.parts[0] == "frames" else banner_problems(rows, path.stem.split("-")[1])
        found += [f"{name} {problem}" for problem in wrong]
    for size, most in ((total - moving, MOST_BYTES), (moving, MOST_MOVING)):
        if size > most:
            found.append(f"{size} bytes are more than {most}")
    return found, total


def whole(path):
    # zlib does not pack a picture the same way in every version. A GIF is packed by this file.
    return path.read_bytes() if path.suffix == ".gif" else read_png(path)


def changed():
    """The pictures that the sources, or this script, no longer make."""
    with tempfile.TemporaryDirectory() as folder:
        draw(Path(folder))
        return [f"{path.relative_to(ART)} is not what the script draws now: run it without --same" for path in files()
                if whole(path) != whole(folder / path.relative_to(ART))]


def main():
    parser = argparse.ArgumentParser(description="Draws what supporters can wear.")
    parser.add_argument("--check", action="store_true", help="only check the files that are there")
    parser.add_argument("--same", action="store_true", help="also check that they are what would be drawn now")
    wanted = parser.parse_args()
    if not (wanted.check or wanted.same):
        draw(ART)
    found, total = problems()
    if wanted.same and not found:
        found = changed()
    if found:
        sys.exit("\n".join(found))
    print(f"{len(files())} pictures, {total} bytes, as they should be")


if __name__ == "__main__":
    main()
