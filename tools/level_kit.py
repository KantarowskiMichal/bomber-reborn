#!/usr/bin/env python3
"""Drawing the built-in levels: the characters, the helpers (mirror, spin,
...), the paints - and level(), which every map file in level_maps/ calls.
tools/generate_levels.py writes them out and checks them.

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
    A-H  teleporter pads, ids 1-8 (to the others with that id)
    .  floor        o  hole (bottomless)       i  ice
    ^ v < >  belt pushing that way     ↑ ↓ ← →  arrow kicking bombs that way
    g  sticky goo   w  warp field
    L M N K  bomb launchers, ids 1-4 (shoot bombs dropped in out onto a
       random tile - of their landing zone, if they have one), @ a launcher
       with each quarter's own id (mirror) or half's (rot180)
    J  player launch pad (flings a player who steps on it - into the landing
       zone with id 1, if there is one)
    +  speed mist (over anything)      x  poison mist (over anything)
    z  daze mist   %  gas mist   !  storm mist (over anything)
    *  a power-up lying there (an extra bomb)
    b  brittle bridge (over the void: gives way under you)
    t  timed bridge (over the void: comes and goes)
    X  bomb spawner (a block that puts bombs out of its sides)
    V  gas vent (puffs explosive gas round it)
    u  button (players and bombs press it)    =  gate (opens while its
       channel is on)
    P  corner spawn, Q  spawn in the middle of the top/bottom edge,
    R  spawn in the middle of the left/right edge (quarter drawings), or
    1-8  numbered spawns (whole maps)

Spawn order: 1 top-left, 2 bottom-right, 3 top-right, 4 bottom-left, then
5/6 top/bottom middle, 7/8 left/right middle - so 2 players start in
opposite corners, 4 in all corners.

Floor paint (level(paint=..., legend=...)): a drawing of its own, each
character a paint from the legend (. = none) - plain floor only (nothing or
a spawn on the floor layer; a crate may stand on it). Draw it with
mirror_plain() etc: those keep every character as it is.

Landing zones (level(zones=...)): which cells each launcher's bombs come
down on. Draw them with mirror_zones() / rot180_zones() / zone_rows().

Tile settings (level(configs=...)): {character: settings} for every tile
drawn with it, {(x, y): settings} for one - e.g. {"X": {"sequence": ...},
"V": {"radius": 1.5}}. Bridges go over the way their void is (sideways
where it's above and below them) by themselves.

Wiring (level(wires=...)): {(x, y): channel} for buttons and what they
switch (gates, bridges, spawners, vents, belts, pads, launchers) - a
button not listed is on channel 1, as is a gate. Draw them with
wire_rows() / mirror_wires() / mirror_x_wires() / rot180_wires(): digits
are channels, h each quarter's (or half's) own.
"""

import os

LEVEL_DIR = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "levels")

TILE = {".": 0, "#": 1, "s": 2, "o": 3, "i": 4, "^": 5, "v": 6, "<": 7, ">": 8,
        "↑": 17, "↓": 18, "←": 19, "→": 20, "g": 21, "w": 22, "A": 23, "B": 23, "C": 23, "D": 23,
        "E": 23, "F": 23, "G": 23, "H": 23, "L": 27, "M": 27, "N": 27, "K": 27,
        "+": 28, "x": 29, "*": 30, "J": 31, "z": 32, "%": 33, "!": 34,
        "b": 35, "t": 36, "X": 37, "V": 38, "u": 39, "=": 40}
TELEPORTER = 23
# Pads A-H: teleporter ids 1-8, in the editor's first colors (then more).
PADS = "ABCDEFGH"
PAD_COLORS = ["ff9f1c", "2ec4f1", "ff4fa3", "7bd84a", "b48cff", "f2e14c", "ff6b4a", "4ae0c2"]
# Launchers L M N K: launcher ids 1-4 (their landing zones go by the id).
LAUNCHERS = "LMNK"
OLD_PADS = {24: "B", 25: "C", 26: "D"}  # older files: one tile per color
# The layers (LevelData.Layer) and their keys in the file; anything not
# solid or a mist is floor.
LAYERS = ("solid", "floor", "effect")
SOLID = set("#sw*X=")
MIST = set("+xz%!")


def layer_of(c):
    return "solid" if c in SOLID else "effect" if c in MIST else "floor"


def is_pad(c):
    return c in PADS or "\u2460" <= c <= "\u24ff"


def covers(c):
    """The layers a tile takes up (LevelData.covers)."""
    if c in "obt":
        return set(LAYERS)
    if c in "^v<>":
        return {"solid", "floor"}
    return {layer_of(c)}

SPAWN_BASE = 9  # SPAWN_1
# (A gate counts: its button opens it.)
WALKABLE = set(".i^v<>12345678↑↓←→gwABCDEFGHLMNK*JbtVu=")
# Tiles that can be wired to a button (LevelData.is_wireable).
WIREABLE = set("t=XVABCDEFGHLMNKJ^v<>")
FLIP_X = {"<": ">", ">": "<", "←": "→", "→": "←"}
FLIP_Y = {"^": "v", "v": "^", "↑": "↓", "↓": "↑"}
MIN_CRATES = 12
# A quarter turn clockwise: belts, arrows - and spawns, so each turned copy
# of a spawn gets the next number round (corners 1 3 2 4, edges 5 8 6 7).
SPUN = {"^": ">", ">": "v", "v": "<", "<": "^", "↑": "→", "→": "↓", "↓": "←", "←": "↑",
        "1": "3", "3": "2", "2": "4", "4": "1", "5": "8", "8": "6", "6": "7", "7": "5"}


def mirror(quarter, even=False):
    """The full map from its top-left quarter (middle row/column included -
    or, even=True, a map with no middle line: the quarter is mirrored whole).
    @ is a launcher with each quarter's own id (L top-left, M top-right,
    N bottom-left, K bottom-right) - see mirror_zones."""
    rows = []
    for row in quarter:
        right = "".join(FLIP_X.get(c, c) for c in reversed(row if even else row[:-1]))
        rows.append(row + right)
    bottom = ["".join(FLIP_Y.get(c, c) for c in row) for row in reversed(rows if even else rows[:-1])]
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
            elif c == "@":
                grid[y][x] = quarter_launcher(x, y, w, h)
    return ["".join(r) for r in grid]


def _number_spawns(grid):
    """P/Q/R spawns numbered by where they ended up (see mirror)."""
    w, h = len(grid[0]), len(grid)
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


def mirror_x(half, even=False):
    """The full map from its left half (middle column included - or, even,
    none): the right is its mirror image. @ is a launcher: L on the left,
    M on the right (see mirror_x_zones). Spawns P: 1/4 left, 3/2 right."""
    rows = []
    for row in half:
        right = "".join(FLIP_X.get(c, c) for c in reversed(row if even else row[:-1]))
        rows.append(row.replace("@", "L") + right.replace("@", "M"))
    return _number_spawns([list(r) for r in rows])


def mirror_y(half, even=False):
    """The full map from its top half (middle row included - or, even,
    none): the bottom is its mirror image. @: L on top, M below."""
    bottom = ["".join(FLIP_Y.get(c, c) for c in row) for row in reversed(half if even else half[:-1])]
    return _number_spawns([list(r.replace("@", "L")) for r in half] + [list(r.replace("@", "M")) for r in bottom])


def mirror_x_plain(half, even=False):
    return [row + "".join(reversed(row if even else row[:-1])) for row in half]


def mirror_y_plain(half, even=False):
    return list(half) + list(reversed(half if even else half[:-1]))


def _side_zones(full, own_of):
    out = {}
    for y, row in enumerate(full):
        for x, c in enumerate(row):
            if c == ".":
                continue
            own = own_of(x, y)
            ids = {"h": [own], "o": [3 - own], "*": [1, 2]}.get(c, [ord(c) - ord("a") + 1])
            out.setdefault((x, y), set()).update(ids)
    return out


def mirror_x_zones(half, even=False):
    """Zones drawn on the left half: h the side's own launcher (@: L left,
    M right), o the other side's, * both, a-g fixed ids."""
    full = mirror_x_plain(half, even)
    w = len(full[0])
    return _side_zones(full, lambda x, y: 1 if x < w // 2 else 2)


def mirror_y_zones(half, even=False):
    """Zones drawn on the top half: h the half's own launcher (@: L on top,
    M below), o the other half's, * both, a-g fixed ids."""
    full = mirror_y_plain(half, even)
    h = len(full)
    return _side_zones(full, lambda x, y: 1 if y < h // 2 else 2)


def quarter_launcher(x, y, w, h):
    return LAUNCHERS[(0 if x < w // 2 else 1) + (0 if y < h // 2 else 2)]


def mirror_plain(quarter, even=False):
    """mirror() for paint and zone drawings: every character kept as it is."""
    rows = [row + "".join(reversed(row if even else row[:-1])) for row in quarter]
    return rows + list(reversed(rows if even else rows[:-1]))


def rot180(top, even=False):
    """The full map from its top half (middle row included - or, even=True,
    no middle row), turned round onto the bottom half - for maps that play
    the same from either end without being mirror images (belts and arrows
    keep flowing round). @ is a launcher: L in the top half, M the bottom."""
    def turned(c):
        return SPUN.get(SPUN.get(c, c), SPUN.get(c, c))
    bottom = ["".join(turned(c) for c in reversed(row)) for row in reversed(top if even else top[:-1])]
    return [r.replace("@", "L") for r in top] + [r.replace("@", "M") for r in bottom]


def rot180_plain(top, even=False):
    """rot180() for paint and zone drawings: characters kept as they are."""
    return list(top) + ["".join(reversed(row)) for row in reversed(top if even else top[:-1])]


def spin(rows, plain=False):
    """Fills in the cells drawn as ? by turning the rest of a square map a
    quarter round (and round again): draw one arm of a four-armed map and
    the other three are the same, each a quarter turn on. plain: characters
    kept as they are (paint and zone drawings)."""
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
            for _ in range(0 if plain else turns):
                c = SPUN.get(c, c)
            out[y][x] = c
    return ["".join(r) for r in out]


def pinwheel(blade, center, plain=False):
    """A square map turned a quarter round four times about its middle cell
    `center`: `blade` is its top-left (h rows of h + 1 - the cells x 0..h,
    y 0..h-1), and the other three blades are it turned (see spin)."""
    h = len(blade)
    n = 2 * h + 1
    if any(len(r) != h + 1 for r in blade):
        raise ValueError("a blade is %d rows of %d" % (h, h + 1))
    rows = [r + "?" * (n - h - 1) for r in blade]
    rows.append("?" * h + center + "?" * h)
    rows += ["?" * n for _ in range(h)]
    return spin(rows, plain)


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
# PAINT (see FloorPaint)
# =============================================================================

def paint(color=None, pattern=None, pattern_color=None, icon=None, icon_color=None):
    out = {}
    for key, value in (("color", color), ("pattern", pattern), ("pattern_color", pattern_color),
                       ("icon", icon), ("icon_color", icon_color)):
        if value is not None:
            out[key] = value
    return out


def with_icon(base, icon, color="ffffff"):
    """`base` paint with an icon on top ("star", "skull", "3", "KICK"...)."""
    if icon.isdigit():
        icon = "digit:" + icon
    elif icon.isupper():
        icon = "pickup:" + icon
    else:
        icon = "shape:" + icon
    return dict(base, icon=icon, icon_color=color)


HAZARD = paint("f2c12e", "stripes", "141414")
HAZARD_RED = paint("c83a32", "stripes", "f2eee6")
TARGET = paint("b8322f", "rings", "f2e6d8")
DIRT = paint("6e5038", "dots", "57402c")
GRAVEL = paint("7d7872", "dots", "625e59")
SAND = paint("c9a86a", "dots", "b08f55")
DUNE = paint("d4b27a", "waves", "bf9a5f")
GRASS = paint("3f7d3a", "lines", "4a8c45")
TURF = paint("3d8b3d")
TURF_LINE = paint("3d8b3d", "frame", "eef2ea")
MOSS = paint("4b6a3a", "dots", "3a5530")
SHALLOWS = paint("2a6f97", "waves", "55a6d4")
SNOW = paint("e9f0f5", "dots", "d0dce6")
ASPHALT = paint("33363d")
LANE = paint("33363d", "lines", "8a8d94")
CROSSWALK = paint("33363d", "stripes", "e6e6e6")
PARKING = paint("33363d", "frame", "e6e6e6")
CONCRETE = paint("8d8f93", "grid", "7a7c80")
METAL = paint("5d6470", "diamonds", "4b515c")
GRATE = paint("3a404a", "grid", "262a31")
WOOD = paint("8b5a2b", "bricks", "6e4520")
PLANKS = paint("a0703f", "lines", "85592e")
TILES = paint("d6cfc0", "grid", "b5ae9f")
MARBLE = paint("e3ded3", "diamonds", "cfc8ba")
CARPET = paint("7c1d2b", "diamonds", "962b3a")
FELT = paint("1f6b45")
GOLD = paint("c9971a", "diamonds", "e8b93a")
LAVA = paint("d4501c", "waves", "f2a33a")
SHELLED = paint("6e2a26", "rings", "8c3a33")
SCORCH = paint("3a2a22", "dots", "56392a")
CHECK_LIGHT = paint("e4dcc8")
CHECK_DARK = paint("4a3a30")
FINISH = paint("f2f2f2", "checker", "141414")
NEON = paint("15102e", "grid", "ff3fb4")
NEON_BLUE = paint("0f1830", "grid", "35d4ff")
CIRCUIT = paint("1d4d2e", "grid", "3c9658")
TRACE = paint("1d4d2e", "plus", "d8b04a")
RUNE = paint("2c2640", "frame", "8f74d8")
STONE = paint("6d665c", "bricks", "5a544b")
CANVAS_RED = paint("b03030")
CANVAS_BLACK = paint("202020")
ICE_LINE = paint("dcedf5", "frame", "c43c3c")
COURT = paint("3570b0")
COURT_LINE = paint("3570b0", "frame", "f2f2f2")
CLAY = paint("c0623a")
CLAY_LINE = paint("c0623a", "frame", "f2f2f2")


def where(rows, test, char="a"):
    """A drawing the size of `rows` with `char` wherever test(x, y, c) - c
    the map's character there - and . elsewhere: paint or zones that follow
    the map (every crate in the fort, every floor tile by the river...)."""
    return ["".join(char if test(x, y, c) else "." for x, c in enumerate(row)) for y, row in enumerate(rows)]


def unmisted(rows):
    """A drawing with its mists (+ x z % !) taken out: the floor under them."""
    return ["".join("." if c in MIST else c for c in r) for r in rows]


def mists(rows):
    """Only the mists (+ x z % !) of a drawing - to lay over unmisted(rows)."""
    return ["".join(c if c in MIST else "." for c in r) for r in rows]


def layered(*drawings):
    """Drawings of the same size laid over each other (later ones win where
    they draw something)."""
    out = [list(r) for r in drawings[0]]
    for d in drawings[1:]:
        for y, row in enumerate(d):
            for x, c in enumerate(row):
                if c != ".":
                    out[y][x] = c
    return ["".join(r) for r in out]


def put(rows, cells):
    """A drawing with some cells changed: {(x, y): character} - e.g. the
    spawns 5-8 of a mirrored map that has them somewhere other than the
    middles of its edges."""
    out = [list(r) for r in rows]
    for (x, y), c in cells.items():
        out[y][x] = c
    return ["".join(r) for r in out]


def near(rows, x, y, chars, reach=1):
    """True if any cell within `reach` steps (4 ways) of x, y is in chars."""
    for dy in range(-reach, reach + 1):
        for dx in range(-reach, reach + 1):
            if abs(dx) + abs(dy) <= reach and 0 <= y + dy < len(rows) and 0 <= x + dx < len(rows[0]):
                if rows[y + dy][x + dx] in chars:
                    return True
    return False


PLAIN = set(".PQR12345678")  # floor paint can go on these (and under crates)


def floor_ok(c):
    """Paint can go on a cell drawn c (plain floor, a spawn, a crate - or
    a mist, over plain floor)."""
    return c in PLAIN or c == "s" or c in MIST


# =============================================================================
# LANDING ZONES
# =============================================================================

def zone_rows(rows, legend=None):
    """{(x, y): {ids}} from a drawing: a-h are ids 1-8 (or `legend`: char ->
    an id or a list of them)."""
    legend = legend or {c: i + 1 for i, c in enumerate("abcdefgh")}
    out = {}
    for y, row in enumerate(rows):
        for x, c in enumerate(row):
            if c == ".":
                continue
            ids = legend[c]
            out.setdefault((x, y), set()).update(ids if isinstance(ids, (list, tuple, set)) else [ids])
    return out


def mirror_zones(quarter, even=False):
    """Zones drawn on a quarter (mirrored like the map): a-h fixed ids, h
    the quarter's own launcher (@: see mirror), o the one diagonally across,
    x the one across left to right, y top to bottom, * all four."""
    full = mirror_plain(quarter, even)
    h, w = len(full), len(full[0])
    out = {}
    fixed = {c: i + 1 for i, c in enumerate("abcdefg")}
    for y in range(h):
        for x in range(w):
            c = full[y][x]
            if c == ".":
                continue
            home = LAUNCHERS.index(quarter_launcher(x, y, w, h))  # 0 TL, 1 TR, 2 BL, 3 BR
            ids = {"h": [home], "o": [3 - home], "x": [home ^ 1], "y": [home ^ 2], "*": [0, 1, 2, 3]}
            if c in ids:
                out.setdefault((x, y), set()).update(i + 1 for i in ids[c])
            else:
                out.setdefault((x, y), set()).add(fixed[c])
    return out


def rot180_zones(top, even=False):
    """Zones drawn on the top half (turned round like the map): h the half's
    own launcher (@: L on top, M below), o the other half's, * both."""
    full = rot180_plain(top, even)
    half = len(top)
    out = {}
    for y, row in enumerate(full):
        for x, c in enumerate(row):
            if c == ".":
                continue
            own = 1 if y < half else 2
            ids = {"h": [own], "o": [3 - own], "*": [1, 2]}.get(c, [ord(c) - ord("a") + 1])
            out.setdefault((x, y), set()).update(ids)
    return out


# =============================================================================
# WIRING
# =============================================================================

def _channels(full, own_of):
    out = {}
    for y, row in enumerate(full):
        for x, c in enumerate(row):
            if c == ".":
                continue
            out[(x, y)] = own_of(x, y) if c == "h" else int(c)
    return out


def wire_rows(rows):
    """{(x, y): channel} from a whole drawing of digits."""
    return _channels(rows, None)


def mirror_wires(quarter, even=False):
    """Wiring drawn on a quarter: digits fixed channels, h the quarter's own
    (1 top-left, 2 top-right, 3 bottom-left, 4 bottom-right)."""
    full = mirror_plain(quarter, even)
    h, w = len(full), len(full[0])
    return _channels(full, lambda x, y: LAUNCHERS.index(quarter_launcher(x, y, w, h)) + 1)


def mirror_x_wires(half, even=False):
    """Wiring drawn on the left half: h the half's own (1 left, 2 right)."""
    full = mirror_x_plain(half, even)
    w = len(full[0])
    return _channels(full, lambda x, y: 1 if x < w // 2 else 2)


def rot180_wires(top, even=False):
    """Wiring drawn on the top half: h the half's own (1 top, 2 bottom)."""
    full = rot180_plain(top, even)
    return _channels(full, lambda x, y: 1 if y < len(top) else 2)


# =============================================================================
# THE LEVELS
# =============================================================================

## Every level: name -> { file, drawings, paint, legend, zones, extra_large }.
LEVELS = {}


# Turning a map on its side (sideways()): x and y swap, so a belt or arrow
# pointing up points left, and the spawns are renumbered by where they end
# up (top-right becomes bottom-left; the middle of the top edge, the left).
TRANSPOSED = {"^": "<", "<": "^", "v": ">", ">": "v", "↑": "←", "←": "↑", "↓": "→", "→": "↓",
              "3": "4", "4": "3", "5": "7", "7": "5", "6": "8", "8": "6"}


def sideways(rows, plain=False):
    """A drawing turned on its side (mirrored across its top-left to
    bottom-right diagonal): a tall map becomes a wide one. plain: characters
    kept as they are (paint)."""
    return ["".join(c if plain else TRANSPOSED.get(c, c) for c in column) for column in zip(*rows)]


def level(name, file_name, *drawings, paint=None, legend=None, zones=None, extra_large=False, rules=None,
          turned=False, configs=None, wires=None):
    """Adds a built-in level: the map drawing and any laid over it (see the
    top), its floor paint (a drawing and its legend), its launchers'
    landing zones ({(x, y): {ids}}), whether it's extra large, and the match
    rules it brings along (LevelData.settings: {"starting_has_kick": True}),
    its tiles' settings and its wiring (see the top).
    turned: drawn tall, played on its side (see sideways) - screens are
    wide, so only extra large levels are taller than wide."""
    if name in LEVELS:
        raise ValueError("two levels called " + name)
    drawings = list(drawings)
    if turned:
        drawings = [sideways(d) for d in drawings]
        paint = sideways(paint, plain=True) if paint else paint
        zones = {(y, x): ids for (x, y), ids in (zones or {}).items()}
        wires = {(y, x): c for (x, y), c in (wires or {}).items()}
        configs = {(k[1], k[0]) if isinstance(k, tuple) else k: v for k, v in (configs or {}).items()}
    LEVELS[name] = {"file": file_name, "drawings": drawings, "paint": paint, "legend": legend or {},
                    "zones": zones or {}, "extra_large": extra_large, "rules": rules or {},
                    "configs": configs or {}, "wires": wires or {}}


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
