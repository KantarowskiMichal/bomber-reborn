"""Magic lakes: an irregular warp field (w) in the middle, rock islands in
it and a shore of rock, crates and a few openings. Walk in and you are
carried across, bouncing off the islands and the shore like light inside
glass (free movement - see Arena.warp_path) until an opening lets you out.
Crates on the shore break as the round goes on, so the ways out change.

Every lake turns onto itself half a turn round (the shape only has even
harmonics, the dice are thrown once per pair of cells), so each start is
as good as the one across from it.
"""

import math

from level_kit import *  # noqa: F401,F403

# Spawn corners and edge middles, by number (see level_kit: the order).
def _spawns(w, h, eight):
    spots = {"1": (1, 1), "2": (w - 2, h - 2), "3": (w - 2, 1), "4": (1, h - 2)}
    if eight:
        spots.update({"5": (w // 2, 1), "6": (w // 2, h - 2), "7": (1, h // 2), "8": (w - 2, h // 2)})
    return spots


def _dice(x, y, w, h, salt):
    """0..1, the same for a cell and the one half a turn round from it."""
    a, b = (x, y), (w - 1 - x, h - 1 - y)
    cx, cy = min(a, b)
    return ((cx * 73856093) ^ (cy * 19349663) ^ (salt * 83492791)) % 10007 / 10007.0


def lake_map(w, h, inside, islands=0.12, shore=(0.3, 0.35), crates=0.55, eight=True, salt=1):
    """The whole map: `inside(x, y)` says which cells are lake. islands: the
    chance an inner lake cell is rock (rocks never touch); shore: the share of shore
    cells left open, then the share that are crates (the rest rock);
    crates: the share of the other open floor with a crate."""
    grid = [["." for _ in range(w)] for _ in range(h)]
    spawns = _spawns(w, h, eight)
    near_spawn = {(x, y) for (sx, sy) in spawns.values() for y in range(h) for x in range(w)
                  if abs(x - sx) + abs(y - sy) <= 2}
    # Kept off the outer wall's lane and out of the spawns' room.
    lake = {(x, y) for y in range(3, h - 3) for x in range(3, w - 3) if inside(x, y)
            and all(abs(x - sx) + abs(y - sy) > 4 for sx, sy in spawns.values())}

    def around(x, y, diagonal=True):
        steps = [(1, 0), (-1, 0), (0, 1), (0, -1)] + ([(1, 1), (1, -1), (-1, 1), (-1, -1)] if diagonal else [])
        return [(x + dx, y + dy) for dx, dy in steps]

    def twin(cell):
        return (w - 1 - cell[0], h - 1 - cell[1])

    # No scraps: a lake tile needs two lake tiles beside it.
    while True:
        scraps = {c for c in lake if sum(n in lake for n in around(*c, diagonal=False)) < 2}
        if not scraps:
            break
        lake -= scraps
    # Rocks in it, never touching each other (so no pocket of lake is walled
    # off) - each with its twin half a turn round.
    rocks = set()
    for cell in sorted(c for c in lake if c <= twin(c)):
        pair = {cell, twin(cell)}
        if all(all(n in lake for n in around(*c, diagonal=False)) for c in pair) \
                and _dice(cell[0], cell[1], w, h, salt + 1) < islands \
                and not any(n in rocks or n in pair - {c} for c in pair for n in around(*c)):
            rocks |= pair

    for y in range(h):
        for x in range(w):
            pillar = x % 2 == 0 and y % 2 == 0
            if x in (0, w - 1) or y in (0, h - 1):
                grid[y][x] = "#"
            elif (x, y) in lake:
                grid[y][x] = "#" if (x, y) in rocks else "w"
            elif any(n in lake for n in around(x, y)):
                roll = _dice(x, y, w, h, salt + 2)
                if pillar:
                    grid[y][x] = "#"
                elif roll < shore[0]:
                    grid[y][x] = "."
                elif roll < shore[0] + shore[1]:
                    grid[y][x] = "s"
                else:
                    grid[y][x] = "#"
            elif pillar:
                grid[y][x] = "#"
            elif (x, y) not in near_spawn and _dice(x, y, w, h, salt + 3) < crates:
                grid[y][x] = "s"
    for number, (x, y) in spawns.items():
        grid[y][x] = number
    return ["".join(r) for r in grid]


def blob(w, h, radius, harmonics):
    """A lake round the middle: radius (in tiles, across x - y is squeezed to
    the map's shape) wobbled by harmonics [(k, size, phase)], k even."""
    cx, cy = (w - 1) / 2.0, (h - 1) / 2.0
    squeeze = (h - 1) / float(w - 1)

    def inside(x, y):
        dx, dy = x - cx, (y - cy) / squeeze
        angle = math.atan2(dy, dx)
        reach = radius * (1.0 + sum(size * math.cos(k * angle + phase) for k, size, phase in harmonics))
        return math.hypot(dx, dy) <= reach
    return inside


def _paint(rows):
    # Grass all round, sand along the shore.
    return layered(where(rows, lambda x, y, c: floor_ok(c), "g"),
                   where(rows, lambda x, y, c: floor_ok(c) and near(rows, x, y, "w", 2), "a"))


LAKE_LEGEND = {"g": GRASS, "a": SAND}

# A small, kidney-shaped pool: four players, a couple of rocks.
MOON_POOL = lake_map(15, 11, blob(15, 11, 4.4, [(2, 0.28, 0.9), (4, 0.1, 2.3)]), islands=0.25, eight=False,
                     salt=8)
level("Moon Pool", "moon_pool", MOON_POOL, paint=_paint(MOON_POOL), legend=LAKE_LEGEND)

# The lake itself: a rounded blob, rocks scattered through it.
MAGIC_LAKE = lake_map(19, 13, blob(19, 13, 6.4, [(2, 0.14, 0.6), (4, 0.12, 1.9), (6, 0.07, 0.4)]),
                      islands=0.35, shore=(0.25, 0.4), eight=False, salt=12)
level("Magic Lake", "magic_lake", MAGIC_LAKE, paint=_paint(MAGIC_LAKE), legend=LAKE_LEGEND)

# A big lake reaching out in four lobes, with plenty of rocks to bounce off.
STARLIT_LAKE = lake_map(25, 15, blob(25, 15, 7.6, [(4, 0.3, 0.0), (2, 0.1, 1.2), (8, 0.05, 0.7)]),
                        islands=0.45, shore=(0.12, 0.45), salt=9)
level("Starlit Lake", "starlit_lake", STARLIT_LAKE, paint=_paint(STARLIT_LAKE), legend=LAKE_LEGEND)
