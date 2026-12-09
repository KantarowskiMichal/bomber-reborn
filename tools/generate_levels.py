#!/usr/bin/env python3
"""Builds the built-in levels (levels/*.json) from the drawings below, and
checks every level in levels/ is fair and playable.

    python3 tools/generate_levels.py          write the levels, then check all
    python3 tools/generate_levels.py --check  only check

A drawing is either a whole map, or one quarter (top-left, including the
middle row and column) that is mirrored into the other three - every corner
then plays the same. rot180() turns a top half round onto the bottom, and
spin() fills a four-armed map (cells drawn ?) from one arm. Mirroring
flips belts (> becomes < on the right, ^ becomes v at the bottom), so belt
loops are drawn on top with loop().

Every cell has three layers (see LevelData): a floor, something solid
standing on it, and a mist hanging over both. A drawing's character goes
in its own layer; to put two or three things in one cell, give the level a
second drawing laid over the first (. = nothing there) - e.g. "i" over "s"
is a crate on ice, "x" over "s" a crate in poison mist. A hole takes the
whole cell and a belt the solid layer too (nothing stands on a belt, but a
mist can hang over it); drawing over those is an error. Both drawings go
through mirror()/rot180()/spin() the same way.

    #  wall         s  crate (breaks, may drop a power-up)
    .  floor        o  hole (bottomless)       i  ice
    ^ v < >  belt pushing that way     ↑ ↓ ← →  arrow kicking bombs that way
    g  sticky goo   w  warp field      A B C D  teleporter pads, ids 1-4 (to the others with that id)
    L  bomb launcher (shoots bombs dropped in out onto a random tile)
    +  speed mist (over anything)      x  poison mist (over anything)
    *  a power-up lying there (an extra bomb)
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
        "↑": 17, "↓": 18, "←": 19, "→": 20, "g": 21, "w": 22, "A": 23, "B": 23, "C": 23, "D": 23, "L": 27,
        "+": 28, "x": 29, "*": 30}
TELEPORTER = 23
# Pads A-D: teleporter ids 1-4, in the editor's first colors.
PADS = "ABCD"
PAD_COLORS = ["ff9f1c", "2ec4f1", "ff4fa3", "7bd84a"]
OLD_PADS = {24: "B", 25: "C", 26: "D"}  # older files: one tile per color
# The layers (LevelData.Layer) and their keys in the file; anything not
# solid or a mist is floor.
LAYERS = ("solid", "floor", "effect")
SOLID = set("#sw*")
MIST = set("+x")


def layer_of(c):
    return "solid" if c in SOLID else "effect" if c in MIST else "floor"


def is_pad(c):
    return c in PADS or "\u2460" <= c <= "\u24ff"


def covers(c):
    """The layers a tile takes up (LevelData.covers)."""
    if c == "o":
        return set(LAYERS)
    if c in "^v<>":
        return {"solid", "floor"}
    return {layer_of(c)}

SPAWN_BASE = 9  # SPAWN_1
WALKABLE = set(".i^v<>12345678↑↓←→gwABCDL*")
FLIP_X = {"<": ">", ">": "<", "←": "→", "→": "←"}
FLIP_Y = {"^": "v", "v": "^", "↑": "↓", "↓": "↑"}
MIN_CRATES = 12
# A quarter turn clockwise: belts, arrows - and spawns, so each turned copy
# of a spawn gets the next number round (corners 1 3 2 4, edges 5 8 6 7).
SPUN = {"^": ">", ">": "v", "v": "<", "<": "^", "↑": "→", "→": "↓", "↓": "←", "←": "↑",
        "1": "3", "3": "2", "2": "4", "4": "1", "5": "8", "8": "6", "6": "7", "7": "5"}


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


def rot180(top):
    """The full map from its top half (middle row included), turned round
    onto the bottom half - for maps that play the same from either end
    without being mirror images (belts and arrows keep flowing round)."""
    def turned(c):
        return SPUN.get(SPUN.get(c, c), SPUN.get(c, c))
    return top + ["".join(turned(c) for c in reversed(row)) for row in reversed(top[:-1])]


def spin(rows):
    """Fills in the cells drawn as ? by turning the rest of a square map a
    quarter round (and round again): draw one arm of a four-armed map and
    the other three are the same, each a quarter turn on."""
    n = len(rows)
    out = [list(r) for r in rows]
    for y in range(n):
        for x in range(n):
            if rows[y][x] != "?":
                continue
            sx, sy, turns = x, y, 0
            while rows[sy][sx] == "?":
                sx, sy, turns = sy, n - 1 - sx, turns + 1  # a quarter turn back
            c = rows[sy][sx]
            for _ in range(turns):
                c = SPUN.get(c, c)
            out[y][x] = c
    return ["".join(r) for r in out]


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


# --- Gimmick maps, all shapes and sizes -------------------------------------------

# Kick a bomb and watch it go: arrows turn it as it slides, round and round
# the roundabout in each corner, or down a rail into the launcher in the
# middle - which lobs it anywhere.
LEVELS["Pinball"] = ("pinball", mirror([
    "########",
    "#P.ssss.",
    "#.#s#s#s",
    "#ss→→↓s↓",
    "#s#↑#↓#s",
    "#ss↑←←s.",
    "#.ss.→.L",
]))

# Four rooms walled off from each other (crates in the doorways). The red
# pads hop you on round the rooms one way, the blue ones the other way.
LEVELS["Switchboard"] = ("switchboard", [
    "###############",
    "#1.ssss#ssss.3#",
    "#.#sAss#ssAs#.#",
    "#ss.s#sss#s.ss#",
    "#s#s.s.#.s.sBs#",
    "#sBs.ss#ss.sss#",
    "###s#######s###",
    "#sss.ss#ss.sBs#",
    "#sBs.s.#.s.s#s#",
    "#ss.s#sss#s.ss#",
    "#.#sAss#ssAs#.#",
    "#4.ssss#ssss.2#",
    "###############",
])

# Two banks with a chasm between: one slow goo bridge across, pads that
# take you over (each to the next one round), and launchers to shell the
# other side.
LEVELS["Trench"] = ("trench", mirror([
    "###########",
    "#P.ssss.Aoo",
    "#.#s#s#s.oo",
    "#ss.ss.sLoo",
    "#s#s#.#s.oo",
    "#ss.ss.sggg",
]))

# A racetrack: a belt lane round an ice lane round a pit. Out in the middle
# of the pit is a little island with a launcher on it - only the pads at
# the top and bottom of the track get you there.
LEVELS["Speedway"] = ("speedway", loop([
    "###################",
    "#1.sss.ssAss.sss.3#",
    "#.#s#s#s#.#s#s#s#.#",
    "#ss.............ss#",
    "#s#.iiiiiiiiiii.#s#",
    "#ss.ioooooooooi.ss#",
    "#.s.ioooALBoooi.s.#",
    "#ss.ioooooooooi.ss#",
    "#s#.iiiiiiiiiii.#s#",
    "#ss.............ss#",
    "#.#s#s#s#.#s#s#s#.#",
    "#4.sss.ssBss.sss.2#",
    "###################",
], 3, 3, 15, 9))

# Four arms and a warp field where they meet: walk in and you're out the
# far side. The pads at the arms' ends go on round to the next arm.
LEVELS["Compass"] = ("compass", spin([
    "#################",
    "######1.s.5######",
    "######.#s#.######",
    "######ssAss######",
    "######s#s#s######",
    "######s.s.s######",
    "#?????.s.s.?????#",
    "#?????swwws?????#",
    "#?????.www.?????#",
    "#?????swwws?????#",
    "#?????.s.s.?????#",
    "######?????######",
    "######?????######",
    "######?????######",
    "######?????######",
    "######?????######",
    "#################",
]))

# Small and sticky: a goo pit round a launcher, and no room to run.
LEVELS["Tar Pit"] = ("tar_pit", mirror([
    "######",
    "#P.ss.",
    "#.#s#g",
    "#ssggg",
    "#s.ggL",
]))

# Two chambers joined by a narrow neck: a belt down one side, a belt up the
# other, a warp down the middle - and a pad in each chamber to the other.
LEVELS["Hourglass"] = ("hourglass", rot180([
    "#############",
    "#1.sssssss.3#",
    "#.#s#s#s#s#.#",
    "#sss.sAs.sss#",
    "#s#s#s#s#s#s#",
    "#ss.ssgss.ss#",
    "##ss.v.^.ss##",
    "#####vw^#####",
    "#####vw^#####",
]))

# Two warp bands fold the arena: step into one and you're straight out the
# far side. Arrows either side of a band bat a bomb back and forth across
# it until it goes off.
LEVELS["Fold"] = ("fold", mirror([
    "###########",
    "#P.sswwwss.",
    "#.#s.www.#s",
    "#ss→.www←s.",
    "#s#s.www.#s",
    "#ss.swwwss.",
]))


# --- Layered maps -----------------------------------------------------------------

# A poison cloud hangs over the crates in the middle - dig in quick, get out
# before it gets you. Speed mist blows along the edges, and some of the
# crates round the cloud stand on ice.
LEVELS["Miasma"] = ("miasma", mirror([
    "########",
    "#P.ssss.",
    "#.#s#s#s",
    "#ss.ss.s",
    "#s#s#.#s",
    "#sss.ss.",
    "#.s.s.s.",
]), mirror([
    "........",
    "...++++.",
    "........",
    "........",
    ".....xxx",
    "....xxxx",
    "....xxxx",
]), mirror([
    "........",
    "........",
    "........",
    "....ii..",
    "........",
    ".iii....",
    "........",
]))


# --- Extra large: far bigger than the screen ---------------------------------------
# The camera follows each player (LevelData.extra_large) - so these are only
# played when every player has a machine of their own. Drawn by field():
# too big to draw by hand.

EXTRA_LARGE = set()


def field(w, h, crate_at, special=lambda x, y: None, spawns="PQR"):
    """A quarter (w x h, middle row and column included) of the classic
    grid: an outer wall, a pillar on every even x and y, crates where
    crate_at(x, y) says - but none near a spawn, so each has room to start.
    special(x, y) can put anything else in a cell (None: the grid's own).
    The spawns go in the corner (P), the middle of the top (Q) and of the
    left (R)."""
    places = {"P": (1, 1), "Q": (w - 1, 1), "R": (1, h - 1)}
    starts = [places[s] for s in spawns]
    rows = []
    for y in range(h):
        row = ""
        for x in range(w):
            other = special(x, y)
            if x == 0 or y == 0:
                c = "#"
            elif (x, y) in starts:
                c = spawns[starts.index((x, y))]
            elif other is not None:
                c = other
            elif x % 2 == 0 and y % 2 == 0:
                c = "#"
            elif any(abs(x - sx) + abs(y - sy) <= 2 for sx, sy in starts):
                c = "."
            else:
                c = "s" if crate_at(x, y) else "."
            row += c
        rows.append(row)
    return rows


# The classic grid, stretched far past the screen: hunt each other down.
EXTRA_LARGE.add("expanse")
LEVELS["Expanse"] = ("expanse", mirror(field(21, 16, lambda x, y: (x * 7 + y * 13) % 10 < 7)))


def _frontier(x, y):
    # A lake round an island in the middle (bridges across it on the middle
    # lines), an icy field in each quarter, and a teleporter pad in each
    # quarter - all four go to each other.
    cx, cy = 22, 16
    ring = max(abs(x - cx), abs(y - cy) * 1.25)
    if (x == cx or y == cy) and 5 <= ring < 8:
        return "."  # a bridge, and a way onto it
    if 5 <= ring < 7:
        return "o"
    if ring < 5:
        return "#" if (x, y) in ((cx - 2, cy - 2),) else None
    if 12 <= x <= 16 and 4 <= y <= 8:
        return "i"
    if (x, y) == (8, 9):
        return "A"
    return None


# Wide open country: a lake round an island in the middle, icy fields, and
# pads that take you to the other side.
EXTRA_LARGE.add("frontier")
LEVELS["Frontier"] = ("frontier", mirror(field(23, 17, lambda x, y: (x * 5 + y * 11) % 9 < 5, _frontier)))


# =============================================================================
# CHECKS
# =============================================================================

def check(name, rows, mists=None):
    """rows: each cell's solid tile, or its floor if nothing stands on it.
    mists: the effect layer, drawn the same way."""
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
    for pad in {c for r in rows for c in r if is_pad(c)}:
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
        if mists and mists[sy][sx] == "x":
            problems.append("spawn %d is in poison mist" % number)

    # Everything you could walk on (once the crates are gone) is reachable.
    open_cells = {(x, y) for y in range(h) for x in range(w) if rows[y][x] in WALKABLE or rows[y][x] == "s"}
    # Teleporter pads take you to the others with their id too.
    pads = {}
    for y in range(h):
        for x in range(w):
            if is_pad(rows[y][x]):
                pads.setdefault(rows[y][x], []).append((x, y))
    start = next(iter(spawns.values()))
    seen, todo = {start}, [start]
    while todo:
        x, y = todo.pop()
        links = pads.get(rows[y][x], []) if is_pad(rows[y][x]) else []
        for n in list(neighbors(x, y)) + links:
            if n in open_cells and n not in seen:
                seen.add(n)
                todo.append(n)
    cut_off = open_cells - seen
    if cut_off:
        problems.append("can't reach %s" % sorted(cut_off)[:5])
    return problems


def tile_value(c):
    return SPAWN_BASE + int(c) - 1 if c in "12345678" else TILE[c]


def to_json(*drawings):
    """The level file's data from a drawing and any drawings laid over it."""
    h, w = len(drawings[0]), len(drawings[0][0])
    layers = {key: [[0] * h for _ in range(w)] for key in LAYERS}
    taken = {}  # (x, y) -> {layer: the tile taking it up}
    config = []
    for rows in drawings:
        if len(rows) != h or any(len(r) != w for r in rows):
            raise ValueError("a drawing laid over another must be the same size")
        for y in range(h):
            for x in range(w):
                c = rows[y][x]
                if c == ".":
                    continue
                cell = taken.setdefault((x, y), {})
                clash = [cell[layer] for layer in covers(c) if layer in cell]
                if clash:
                    raise ValueError("%s at %d,%d overlaps %s" % (c, x, y, clash[0]))
                for layer in covers(c):
                    cell[layer] = c
                layers[layer_of(c)][x][y] = tile_value(c)
                if c in PADS:
                    i = PADS.index(c)
                    config.append({"x": x, "y": y, "layer": "floor", "id": i + 1, "color": PAD_COLORS[i]})
    config.sort(key=lambda e: (e["y"], e["x"]))
    return {"width": w, "height": h, **layers, "config": config}


def from_json(data):
    """(rows, mists): what stands in each cell or else its floor, and the
    mists over them. Reads older one-layer files too."""
    names = {v: k for k, v in TILE.items() if k not in PADS}
    names.update(OLD_PADS)
    names[TELEPORTER] = "A"
    for spawn in range(8):
        names[SPAWN_BASE + spawn] = str(spawn + 1)
    w, h = data["width"], data["height"]
    # Pads by id: A-D for 1-4, other symbols for the rest (only twins matter).
    pad_ids = {(e["x"], e["y"]): int(e.get("id", 1)) for e in data.get("config", [])
               if e.get("layer") == "floor" and "id" in e}

    def pad(x, y):
        i = pad_ids.get((x, y), 1)
        return PADS[i - 1] if 1 <= i <= 4 else chr(0x2460 + i)
    cells = {key: [["."] * w for _ in range(h)] for key in LAYERS}
    sources = [data["tiles"]] if "tiles" in data else []
    sources += [data[key] for key in LAYERS if key in data]
    for columns in sources:
        for x in range(w):
            for y in range(h):
                c = names[columns[x][y]]
                if columns[x][y] == TELEPORTER:
                    c = pad(x, y)
                if c != ".":
                    cells[layer_of(c)][y][x] = c
    for y in range(h):
        for x in range(w):
            here = [cells[key][y][x] for key in LAYERS if cells[key][y][x] != "."]
            for i, a in enumerate(here):
                for b in here[i + 1:]:
                    if covers(a) & covers(b):
                        raise ValueError("%s and %s overlap at %d,%d" % (a, b, x, y))
    rows = ["".join(cells["solid"][y][x] if cells["solid"][y][x] != "." else cells["floor"][y][x]
                    for x in range(w)) for y in range(h)]
    return rows, ["".join(r) for r in cells["effect"]]


def write_json(path, data):
    # One column per line, one layer after another.
    lines = ['{', '\t"width": %d,' % data["width"], '\t"height": %d,' % data["height"]]
    for key in LAYERS:
        lines.append('\t"%s": [' % key)
        columns = data[key]
        for j, column in enumerate(columns):
            lines.append("\t\t[" + ",".join(str(t) for t in column) + "]" + ("," if j < len(columns) - 1 else ""))
        lines.append("\t],")
    # One tile's settings per line.
    entries = data.get("config", [])
    lines.append('\t"config": [')
    for j, entry in enumerate(entries):
        lines.append("\t\t" + json.dumps(entry) + ("," if j < len(entries) - 1 else ""))
    lines.append("\t]," if data.get("extra_large") else "\t]")
    if data.get("extra_large"):
        lines.append('\t"extra_large": true')
    lines += ["}", ""]
    with open(path, "w") as f:
        f.write("\n".join(lines))


def main():
    if "--check" not in sys.argv:
        for name, (file_name, *drawings) in LEVELS.items():
            data = to_json(*drawings)
            if file_name in EXTRA_LARGE:
                data["extra_large"] = True
            write_json(os.path.join(LEVEL_DIR, file_name + ".json"), data)
            print("wrote %-15s %dx%d" % (name, len(drawings[0][0]), len(drawings[0])))
    failed = False
    for file_name in sorted(os.listdir(LEVEL_DIR)):
        if not file_name.endswith(".json"):
            continue
        path = os.path.join(LEVEL_DIR, file_name)
        with open(path) as f:
            data = json.load(f)
        rows, mists = from_json(data)
        if ("tiles" in data or "config" not in data) and "--check" not in sys.argv:
            # An older one-layer file (drawn by hand): saved in layers.
            write_json(path, to_json(rows, mists))
            print("upgraded %s to layers" % file_name)
        problems = check(file_name, rows, mists)
        players = sum(c in "12345678" for r in rows for c in r)
        print("%-22s %dx%-3d %d players  %s" % (file_name, len(rows[0]), len(rows), players,
                                               "ok" if not problems else "PROBLEMS"))
        for p in problems:
            print("    - " + p)
        failed = failed or bool(problems)
    sys.exit(1 if failed else 0)


if __name__ == "__main__":
    main()
