#!/usr/bin/env python3
"""Draws the ten themes that supporters can put around a card: its edge, its crest and what sweeps across it.

    python3 tools/theme_art.py [THEME ...]    draws these themes, or all, into src/resources/art/themes
    python3 tools/theme_art.py --check        only checks the files that are there

The shapes are in theme_art.js, which Google Chrome turns into pictures and ImageMagick into pixels. --check needs only
Python. It ends with 1, and says why, if a picture is wrong.
"""
import argparse
import json
import struct
import subprocess
import sys
import tempfile
import zlib
from collections import Counter
from concurrent.futures import ProcessPoolExecutor
from pathlib import Path

from flair_art import ART, over, read_gif, read_png, rgb, write_gif, write_png

CHROME = "/Applications/Google Chrome.app/Contents/MacOS/Google Chrome"
DRAWINGS = Path(__file__).with_suffix(".js")
FOLDER = ART / "themes"
MOST_THEME, MOST_ALL = 260 * 1000, 2600 * 1000

INK = "#0a0b0d"
# The three colors of each theme, and what else its edge and what it throws are drawn with.
THEMES = {
    "wildfire": (("#d8432a", "#f7b23b", "#7d1a0d"), (), ()),
    "riptide": (("#2f7fc4", "#a9e0f2", "#123f6b"), (), ()),
    "wildwood": (("#4f8a43", "#b9d77a", "#23451f"), ("#c5402f",), ("#c98a2e", "#b8492c")),
    "gale": (("#a9bfcc", "#f2f7f9", "#54697a"), (), ()),
    "starfall": (("#8a5bc9", "#f0d98a", "#3b2163"), (), ()),
    "winter": (("#7fc3dd", "#f4fdff", "#2f6a86"), ("#9cd2e6", "#bae0ee", "#d7eff7"), ()),
    "warlord": (("#8d97a3", "#e3b64c", "#3e464f"), ("#f3f5f7",), ("#f3f5f7",)),
    "bones": (("#c9bfa3", "#f3ecd6", "#5e5643"), (), ("#ff6a3d",)),
    "clockwork": (("#b5793a", "#f0cf7a", "#56351a"), (), ()),
    "harlequin": (("#c2406f", "#f3c64d", "#2f7d78"), (), ("#f4efe0",)),
}
# In points, and in the files twice that. "x" and "y" say where a step of the loop has the piece on its sheet.
EDGES = {name: dict(zip(("x", "y", "wide", "high"), box)) for name, box in {
    "edge-top": (0, 0, 120, 65), "edge-bottom": (0, 65, 120, 42), "edge-left": (120, 0, 50, 120),
    "edge-right": (170, 0, 50, 120), "corner-top-left": (220, 0, 90, 105), "corner-top-right": (310, 0, 90, 105),
    "corner-bottom-left": (400, 0, 90, 82), "corner-bottom-right": (490, 0, 90, 82)}.items()}
CELL = (580, 120)
# How far a corner reaches over the edges, and how far an edge stands out at each side.
INNER, OUT = 40, {"top": 65, "bottom": 42, "left": 50, "right": 50}
CREST, CARD = (320, 150), (368, 590)
# All pieces of an edge have as many steps, so that they stay together. The delays are in hundredths of a second.
STEPS, DELAY = 16, 12
SPARK_STEPS, SPARK_DELAY = 29, 8
# As it is stored. Mudlet draws a quarter of it as large as the card.
SWEEP = {"across": (736, 148), "up": (184, 592)}
MOST_SWEEP = 0.34


def sweep_of(theme):
    return "up" if theme == "riptide" else "across"


# ---- Drawing ---------------------------------------------------------------------------------------------------------


def shoot(folder, script, width, height, scale):
    """The rows of a page's pixels, four bytes each, that the script fills."""
    page, picture = folder / "page.html", folder / "page.png"
    known = f"const INK = '{INK}', COLORS = {json.dumps({theme: colors[0] for theme, colors in THEMES.items()})};"
    page.write_text("<!DOCTYPE html><meta charset=utf-8><style>*{margin:0}svg,canvas{position:absolute;overflow:hidden}"
                    f"</style><body><script>{known}\n{DRAWINGS.read_text('utf-8')}\n{script}</script>", "utf-8")
    for attempt in range(4):
        # Now and then it draws the page and never ends.
        try:
            subprocess.run([CHROME, "--headless=new", "--disable-gpu", "--hide-scrollbars", "--no-first-run",
                            f"--user-data-dir={folder}/profile-{attempt}", "--default-background-color=00000000",
                            f"--force-device-scale-factor={scale}", f"--window-size={width},{height}",
                            f"--screenshot={picture}", page.as_uri()], check=True, capture_output=True, timeout=25)
            break
        except subprocess.TimeoutExpired:
            continue
    else:
        sys.exit("Chrome did not end four times")
    data = subprocess.run(["magick", str(picture), "-depth", "8", "RGBA:-"], check=True, capture_output=True).stdout
    line = width * scale * 4
    if len(data) != line * height * scale:
        sys.exit(f"Chrome drew {len(data) // 4} pixels, not {width * scale} by {height * scale}")
    return [data[at:at + line] for at in range(0, len(data), line)]


def cut(rows, x, y, wide, high, scale=2):
    return [row[x * scale * 4:(x + wide) * scale * 4] for row in rows[y * scale:(y + high) * scale]]


class Numbers(dict):
    """The number of the nearest color for a pixel, and 0 for one that is more than half see-through."""

    def __init__(self, colors):
        super().__init__()
        self.colors = colors

    def __missing__(self, pixel):
        *color, alpha = struct.pack("=I", pixel)
        self[pixel] = 0 if alpha < 128 else 1 + min(range(len(self.colors)), key=lambda i: sum(
            (a - b) ** 2 for a, b in zip(color, self.colors[i])))
        return self[pixel]


def numbered(rows, numbers):
    return [bytes(map(numbers.__getitem__, memoryview(row).cast("I"))) for row in rows]


def write_small(path, rows):
    """A PNG with at most 256 colors: those that are nearly alike become the one that is there most often."""
    count = Counter(tuple(row[at:at + 4]) for row in rows for at in range(0, len(row), 4))
    for coarse in (1, 2, 4, 8, 16, 32):
        groups = {}
        for color, _ in count.most_common():
            groups.setdefault(tuple(round(value / coarse) for value in color), []).append(color)
        if len(groups) <= 256:
            break
    # What can be seen through comes first, for only so far does the list of alphas go.
    kept = sorted((colors[0] for colors in groups.values()), key=lambda color: color[3])
    number = {color: kept.index(colors[0]) for colors in groups.values() for color in colors}
    numbers = [bytes(number[tuple(row[at:at + 4])] for at in range(0, len(row), 4)) for row in rows]
    write_png(path, len(numbers[0]), numbers, 3, (b"PLTE", b"".join(bytes(color[:3]) for color in kept)),
              (b"tRNS", bytes(color[3] for color in kept)))


def draw_edges(theme, folder, files):
    own, more, _ = THEMES[theme]
    colors, across = [rgb(color) for color in (INK, *own, *more)], 2
    # Every shape has an outline in ink, so between two colors there is ink.
    colors += [tuple(round(v) for v in over(color, 0.5, colors[0])) for color in colors[1:]]
    places = [[name, box["x"], box["y"]] for name, box in EDGES.items()]
    rows = shoot(folder, f"edgePage('{theme}', {STEPS}, {across}, {places}, {CELL[0]}, {CELL[1]})",
                 CELL[0] * across, CELL[1] * STEPS // across, 2)
    numbers = Numbers(colors)
    for name, box in EDGES.items():
        steps = [numbered(cut(rows, step % across * CELL[0] + box["x"], step // across * CELL[1] + box["y"],
                              box["wide"], box["high"]), numbers) for step in range(STEPS)]
        write_gif(files[name], steps, colors, DELAY)


def draw_sparks(theme, folder, files):
    own, _, more = THEMES[theme]
    # What is thrown lies over nothing, so there are no colors between two of these.
    colors, across, (wide, high) = [rgb(color) for color in (*own, *more)], 6, CARD
    down = -(-SPARK_STEPS // across)
    rows = shoot(folder, f"document.body.append(sparks('{theme}', {SPARK_STEPS}, {across}))",
                 wide * across, high * down, 2)
    numbers = Numbers(colors)
    write_gif(files["sparks"], [numbered(cut(rows, step % across * wide, step // across * high, wide, high), numbers)
                                for step in range(SPARK_STEPS)], colors, SPARK_DELAY, False)


def draw_still(theme, folder, files):
    write_small(files["crest"], shoot(folder, f"crestPage('{theme}')", *CREST, 2))
    wide, high = SWEEP[sweep_of(theme)]
    write_small(files["sweep"], shoot(
        folder, f"document.body.append(sweep('{theme}', {wide}, {high}, {MOST_SWEEP}, 1))", wide, high, 1))


def draw(theme):
    with tempfile.TemporaryDirectory(ignore_cleanup_errors=True) as folder:
        for part in (draw_edges, draw_sparks, draw_still):
            part(theme, Path(folder), files(theme))


# ---- Checks ----------------------------------------------------------------------------------------------------------


def files(theme):
    return {name: FOLDER / f"{theme}-{name}{end}" for name, end in
            [(name, "@2x.gif") for name in EDGES] + [("crest", "@2x.png"), ("sweep", ".png"), ("sparks", "@2x.gif")]}


def differences(lines):
    """How many places are not alike in each line and the one after it, and at last in the last line and the first."""
    return [sum(a != b for a, b in zip(line, after)) for line, after in zip(lines, lines[1:] + lines[:1])]


def seam(lines):
    *inside, last = differences(lines)
    return last > 1.2 * max(inside)


def edge_problems(name, steps):
    found, tops = [], {"top": 0, "left": 0, "bottom": -1, "right": -1}
    kind, *sides = name.split("-")
    for rows in steps:
        lines = {"top": rows, "bottom": rows, "left": list(zip(*rows)), "right": list(zip(*rows))}
        if any(any(lines[side][tops[side]]) for side in sides):
            found.append("is cut off at its outer side")
        if kind == "edge":
            along = lines["left" if sides[0] in ("top", "bottom") else "top"]
            if seam(along):
                found.append("does not go on where the next one begins")
            if not any(lines[sides[0]][-1 - tops[sides[0]]]):
                found.append("does not reach the card")
        else:
            inner = {"top": "bottom", "bottom": "top", "left": "right", "right": "left"}
            if any(any(lines[side][tops[side]]) for side in (inner[side] for side in sides)):
                found.append("is cut off over the edge beside it")
            upper, lefty = sides[0] == "top", sides[1] == "left"
            high, wide = 2 * (OUT["top"] if upper else INNER), 2 * (OUT["left"] if lefty else INNER)
            card = [row[wide:] if lefty else row[:wide] for row in (rows[high:] if upper else rows[:high])]
            if any(map(any, card)):
                found.append("covers a part of the card")
    if seam([b"".join(rows) for rows in steps]):
        found.append("jumps when it begins again")
    if len({b"".join(rows) for rows in steps}) < 2:
        found.append("does not move")
    return found


def gif_problems(name, path):
    size, steps = read_gif(path)
    sparks = name == "sparks"
    wide, high = CARD if sparks else (EDGES[name]["wide"], EDGES[name]["high"])
    if size != (2 * wide, 2 * high):
        return [f"is {size[0]} by {size[1]}, not {2 * wide} by {2 * high}"]
    found, (count, delay) = [], (SPARK_STEPS, SPARK_DELAY) if sparks else (STEPS, DELAY)
    if [own for own, _ in steps] != [delay] * count:
        found.append(f"has not {count} steps of {delay} hundredths of a second")
    if (b"NETSCAPE2.0\x03\x01\0\0\0" in path.read_bytes()) == sparks:
        found.append("plays again and again" if sparks else "plays only once")
    if not sparks:
        return found + edge_problems(name, [rows for _, rows in steps])
    if not any(any(map(any, rows)) for _, rows in steps):
        found.append("shows nothing")
    if any(map(any, steps[-1][1])):
        found.append("leaves something over the card")
    return found


def png_problems(theme, name, path):
    rows = read_png(path)
    wide, high = (2 * side for side in CREST) if name == "crest" else SWEEP[sweep_of(theme)]
    if (len(rows[0]), len(rows)) != (wide, high):
        return [f"is {len(rows[0])} by {len(rows)}, not {wide} by {high}"]
    if name == "crest":
        if not any(pixel[3] for row in rows for pixel in row):
            return ["shows nothing"]
        rim = rows[0] + rows[-1] + [row[i] for row in rows for i in (0, -1)]
        return ["is cut off at an edge"] if any(pixel[3] for pixel in rim) else []
    found, alphas = [], [[pixel[3] for pixel in row] for row in rows]
    if max(map(max, alphas)) > 0.35 * 255:
        found.append("hides the card")
    along = alphas if sweep_of(theme) == "up" else list(zip(*alphas))
    quarter = len(along) // 4
    if any(map(any, along[:quarter] + along[-quarter:])):
        found.append("is not empty at both ends")
    if not any(map(any, along)):
        found.append("shows nothing")
    return found


def theme_problems(theme):
    found, total = [], 0
    for name, path in files(theme).items():
        if not path.exists():
            found.append(f"{path.name} is missing")
            continue
        total += path.stat().st_size
        try:
            problems = gif_problems(name, path) if path.suffix == ".gif" else png_problems(theme, name, path)
        except (struct.error, LookupError, ValueError, zlib.error):
            problems = ["is broken"]
        found += [f"{path.name} {problem}" for problem in dict.fromkeys(problems)]
    if total > MOST_THEME:
        found.append(f"{theme}: {total} bytes are more than {MOST_THEME}")
    return found, total


def main():
    parser = argparse.ArgumentParser(description="Draws the themes that supporters can put around a card.")
    parser.add_argument("theme", nargs="*", choices=[*THEMES, []], help="draw only these")
    parser.add_argument("--check", action="store_true", help="only check the files that are there")
    wanted = parser.parse_args()
    if not wanted.check:
        # Each has one browser open at a time.
        with ProcessPoolExecutor(4) as pool:
            list(pool.map(draw, wanted.theme or THEMES))
    with ProcessPoolExecutor() as pool:
        answers = list(pool.map(theme_problems, THEMES))
    found, total = [problem for problems, _ in answers for problem in problems], sum(size for _, size in answers)
    if total > MOST_ALL:
        found.append(f"{total} bytes are more than {MOST_ALL}")
    if found:
        sys.exit("\n".join(found))
    print(f"{len(THEMES) * len(files('all'))} pictures, {total} bytes, as they should be")


if __name__ == "__main__":
    main()
