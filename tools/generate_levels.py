#!/usr/bin/env python3
"""Builds the built-in levels (levels/*.json) from the drawings below, and
checks every level in levels/ is fair and playable.

    python3 tools/generate_levels.py          write the levels, then check all
    python3 tools/generate_levels.py --check  only check

A drawing is either a whole map, or one quarter (top-left, including the
middle row and column) that is mirrored into the other three - every corner
then plays the same. Mirroring flips belts (> becomes < on the right, ^
becomes v at the bottom), so belt loops are drawn on top with loop().

    #  wall         s  crate (breaks, may drop a power-up)
    .  floor        o  hole (bottomless)       i  ice
    ^ v < >  belt pushing that way     ↑ ↓ ← →  arrow kicking bombs that way
    g  sticky goo   w  warp field      A B C D  teleporter pads (each to its twin)
    L  bomb launcher (shoots bombs dropped in out onto a random tile)
    P  corner spawn, Q  spawn in the middle of the top/bottom edge,
    R  spawn in the middle of the left/right edge (quarter drawings), or
    1-8  numbered spawns (whole maps)

Spawn order: 1 top-left, 2 bottom-right, 3 top-right, 4 bottom-left, then
5/6 top/bottom middle, 7/8 left/right middle - so 2 players start in
opposite corners, 4 in all corners.
"""

import json
import os
import sys

LEVEL_DIR = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "levels")

TILE = {".": 0, "#": 1, "s": 2, "o": 3, "i": 4, "^": 5, "v": 6, "<": 7, ">": 8,
        "↑": 17, "↓": 18, "←": 19, "→": 20, "g": 21, "w": 22, "A": 23, "B": 24, "C": 25, "D": 26, "L": 27}
SPAWN_BASE = 9  # SPAWN_1
WALKABLE = set(".i^v<>12345678↑↓←→gwABCDL")
FLIP_X = {"<": ">", ">": "<", "←": "→", "→": "←"}
FLIP_Y = {"^": "v", "v": "^", "↑": "↓", "↓": "↑"}
MIN_CRATES = 12


def mirror(quarter):
    """The full map from its top-left quarter (middle row/column included)."""
    rows = []
    for row in quarter:
        right = "".join(FLIP_X.get(c, c) for c in reversed(row[:-1]))
        rows.append(row + right)
    bottom = ["".join(FLIP_Y.get(c, c) for c in row) for row in reversed(rows[:-1])]
    grid = [list(r) for r in rows + bottom]
    w, h = len(grid[0]), len(grid)
    # Number the spawns by where they ended up.
    for y in range(h):
        for x in range(w):
            c = grid[y][x]
            left, top = x < w // 2, y < h // 2
            if c == "P":
                grid[y][x] = "1" if left and top else "2" if not left and not top else "3" if top else "4"
            elif c == "Q":
                grid[y][x] = "5" if top else "6"
            elif c == "R":
                grid[y][x] = "7" if left else "8"
    return ["".join(r) for r in grid]


def loop(rows, x0, y0, x1, y1, clockwise=True):
    """Draws a belt running round the rectangle (x0, y0)-(x1, y1)."""
    grid = [list(r) for r in rows]
    for x in range(x0, x1 + 1):
        grid[y0][x] = ">" if clockwise else "<"
        grid[y1][x] = "<" if clockwise else ">"
    for y in range(y0, y1 + 1):
        grid[y][x0] = "^" if clockwise else "v"
        grid[y][x1] = "v" if clockwise else "^"
    # Corners turn the corner.
    if clockwise:
        grid[y0][x0], grid[y0][x1], grid[y1][x1], grid[y1][x0] = ">", "v", "<", "^"
    else:
        grid[y0][x0], grid[y0][x1], grid[y1][x1], grid[y1][x0] = "v", "<", "^", ">"
    return ["".join(r) for r in grid]


# =============================================================================
# THE LEVELS
# =============================================================================
# name -> (file name, rows). Classic and Open Arena are kept as they were.

LEVELS = {}

# Ice in the middle, crates round the edge: break out onto the ice and slide.
LEVELS["Frost Garden"] = ("frost_garden", mirror([
    "#######",
    "#P.ssss",
    "#.#s#ss",
    "#ss.iii",
    "#s#i#ii",
    "#ssiiii",
]))

# A belt runs round the middle - bombs dropped on it ride round and round.
LEVELS["Carousel"] = ("carousel", loop(mirror([
    "#######",
    "#P.ssss",
    "#.#s#s#",
    "#ss....",
    "#s#.#s#",
    "#ss.sss",
]), 3, 3, 9, 7))

# Holes all over: a careless step (or a kicked bomb) and it's gone.
LEVELS["Sinkholes"] = ("sinkholes", mirror([
    "#######",
    "#P.ss.s",
    "#.#o#s#",
    "#ss.sso",
    "#o#s#.#",
    "#ss.oss",
]))

# Ice avenues cross the arena: long open sightlines to slide down.
LEVELS["Crossroads"] = ("crossroads", mirror([
    "#######",
    "#P.sssi",
    "#.#s#si",
    "#ssssss",
    "#s#s#si",
    "#iisiii",
]))

# An island in a moat, four bridges in - and a narrow shore all round.
LEVELS["Moat"] = ("moat", mirror([
    "#######",
    "#P.ssss",
    "#.#ooo.",
    "#ssos.s",
    "#s#o#s.",
    "#ss..s.",
]))

# Two belts run the length of the arena in opposite directions.
LEVELS["Assembly Line"] = ("assembly_line", [
    "#############",
    "#1.sssssss.3#",
    "#.#s#s#s#s#.#",
    "#s>>>>>>>>>s#",
    "#s#s#s#s#s#s#",
    "#ss.sssss.ss#",
    "#s#s#s#s#s#s#",
    "#s<<<<<<<<<s#",
    "#.#s#s#s#s#.#",
    "#4.sssssss.2#",
    "#############",
])

# A walled keep in the middle with a gate on each side - and crates inside.
LEVELS["Fortress"] = ("fortress", mirror([
    "#######",
    "#P.ssss",
    "#.#s#ss",
    "#ss###.",
    "#s##ss.",
    "#ss.ss.",
]))

# Few pillars, lots of crates: a slow dig out, then nowhere to hide.
LEVELS["Quarry"] = ("quarry", mirror([
    "#######",
    "#P.ssss",
    "#.sssss",
    "#ss#sss",
    "#sssss.",
    "#sss.#.",
]))

# A bit of everything: a warp field in the middle, teleporter pairs across
# the sides, kick arrows and goo.
LEVELS["Funhouse"] = ("funhouse", [
    "#############",
    "#1.ssgggss.3#",
    "#.#s#ggg#s#.#",
    "#ss→.sss.←ss#",
    "#A#s#www#s#B#",
    "#sss.www.sss#",
    "#B#s#www#s#A#",
    "#ss→.sss.←ss#",
    "#.#s#ggg#s#.#",
    "#4.ssgggss.2#",
    "#############",
])

# --- For up to 8 players (17 x 13) ----------------------------------------------

# The classic grid, big enough for eight.
LEVELS["Grand Arena"] = ("grand_arena", mirror([
    "#########",
    "#P.ssss.Q",
    "#.#s#s#.#",
    "#ssssssss",
    "#s#s#s#s#",
    "#.sssssss",
    "#R.ssssss",
]))

# A big belt loop round a plaza of ice; crates in every corner.
LEVELS["Grand Carousel"] = ("grand_carousel", loop(mirror([
    "#########",
    "#P.ssss.Q",
    "#.#s#s#.#",
    "#sss....s",
    "#s#.#iiii",
    "#.s.siiii",
    "#R..siiii",
]), 3, 3, 13, 9))

# An island ringed by water with a bridge on each side, and a shore all
# round for the rest - eight can start here.
LEVELS["Archipelago"] = ("archipelago", mirror([
    "#########",
    "#P.ssss.Q",
    "#.#s#s#.#",
    "#sssoooo.",
    "#s#so.ss.",
    "#.sso.#s.",
    "#R.s.s.s.",
]))


# Holes and ice: slide too far and you're gone.
LEVELS["Glacier Rift"] = ("glacier_rift", mirror([
    "#########",
    "#P.ssss.Q",
    "#.#s#is#.",
    "#ssiiioss",
    "#s#i#o#s#",
    "#.siios.s",
    "#R.sisss.",
]))


# =============================================================================
# CHECKS
# =============================================================================

def check(name, rows):
    problems = []
    h, w = len(rows), len(rows[0])
    if any(len(r) != w for r in rows):
        return ["rows aren't all the same length"]
    for y in range(h):
        for x in range(w):
            if (x in (0, w - 1) or y in (0, h - 1)) and rows[y][x] != "#":
                problems.append("the outer wall has a gap at %d,%d" % (x, y))
    spawns = {}
    for y in range(h):
        for x in range(w):
            if rows[y][x] in "12345678":
                spawns[int(rows[y][x])] = (x, y)
    count = sum(c in "12345678" for r in rows for c in r)
    if count != len(spawns) or sorted(spawns) != list(range(1, count + 1)) or count not in (2, 4, 8):
        problems.append("spawns should be numbered 1..4 or 1..8, got %s" % sorted(spawns))
    for pad in "ABCD":
        if sum(r.count(pad) for r in rows) == 1:
            problems.append("teleporter %s has no twin" % pad)
    crates = sum(r.count("s") for r in rows)
    if crates < MIN_CRATES:
        problems.append("only %d crates (power-ups come from crates)" % crates)

    def neighbors(x, y):
        for dx, dy in ((1, 0), (-1, 0), (0, 1), (0, -1)):
            if 0 <= x + dx < w and 0 <= y + dy < h:
                yield x + dx, y + dy

    # A spawn needs room to drop a bomb and step out of its line of fire:
    # open floor round it (not belts, holes or crates) that turns a corner.
    for number, (sx, sy) in spawns.items():
        seen, frontier = {(sx, sy)}, [(sx, sy)]
        for _ in range(3):
            frontier = [n for c in frontier for n in neighbors(*c)
                        if n not in seen and rows[n[1]][n[0]] in ".i12345678"]
            seen.update(frontier)
        xs, ys = {c[0] for c in seen}, {c[1] for c in seen}
        if len(seen) < 3 or len(xs) < 2 or len(ys) < 2:
            problems.append("spawn %d has no room to dodge its own first bomb" % number)

    # Everything you could walk on (once the crates are gone) is reachable.
    open_cells = {(x, y) for y in range(h) for x in range(w) if rows[y][x] in WALKABLE or rows[y][x] == "s"}
    start = next(iter(spawns.values()))
    seen, todo = {start}, [start]
    while todo:
        for n in neighbors(*todo.pop()):
            if n in open_cells and n not in seen:
                seen.add(n)
                todo.append(n)
    cut_off = open_cells - seen
    if cut_off:
        problems.append("can't reach %s" % sorted(cut_off)[:5])
    return problems


def to_json(rows):
    h, w = len(rows), len(rows[0])
    tiles = []
    for x in range(w):
        column = []
        for y in range(h):
            c = rows[y][x]
            column.append(SPAWN_BASE + int(c) - 1 if c in "12345678" else TILE[c])
        tiles.append(column)
    return {"width": w, "height": h, "tiles": tiles}


def from_json(data):
    names = {v: k for k, v in TILE.items()}
    for spawn in range(8):
        names[SPAWN_BASE + spawn] = str(spawn + 1)
    return ["".join(names[data["tiles"][x][y]] for x in range(data["width"])) for y in range(data["height"])]


def write_json(path, data):
    # One column per line, like the editor writes it.
    lines = ['{', '\t"width": %d,' % data["width"], '\t"height": %d,' % data["height"], '\t"tiles": [']
    columns = data["tiles"]
    for i, column in enumerate(columns):
        lines.append("\t\t[" + ",".join(str(t) for t in column) + "]" + ("," if i < len(columns) - 1 else ""))
    lines += ["\t]", "}", ""]
    with open(path, "w") as f:
        f.write("\n".join(lines))


def main():
    if "--check" not in sys.argv:
        for name, (file_name, rows) in LEVELS.items():
            write_json(os.path.join(LEVEL_DIR, file_name + ".json"), to_json(rows))
            print("wrote %-15s %dx%d" % (name, len(rows[0]), len(rows)))
    failed = False
    for file_name in sorted(os.listdir(LEVEL_DIR)):
        if not file_name.endswith(".json"):
            continue
        with open(os.path.join(LEVEL_DIR, file_name)) as f:
            rows = from_json(json.load(f))
        problems = check(file_name, rows)
        players = sum(c in "12345678" for r in rows for c in r)
        print("%-22s %dx%-3d %d players  %s" % (file_name, len(rows[0]), len(rows), players,
                                               "ok" if not problems else "PROBLEMS"))
        for p in problems:
            print("    - " + p)
        failed = failed or bool(problems)
    sys.exit(1 if failed else 0)


if __name__ == "__main__":
    main()
