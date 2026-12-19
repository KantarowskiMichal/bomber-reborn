"""Expeditions: extra large levels for eight - a great wall, an island
chain, a megacity, the tundra. The camera follows each player."""

from level_kit import *  # noqa: F401,F403


def _clear_round_spawns(x, y, spawns, reach=2):
    return any(abs(x - sx) + abs(y - sy) <= reach for sx, sy in spawns)


# --- Great Wall --------------------------------------------------------------

def _wall(x, y):
    """A quarter of the Great Wall (23 x 14): the classic grid on either
    side of a wall down the middle, two gates through it, and a watchtower
    (launcher) on each side of it that shells the far side."""
    spawns = {(1, 1): "P", (22, 1): "Q", (1, 13): "R"}
    if x == 0 or y == 0:
        return "#"
    if (x, y) in spawns:
        return spawns[(x, y)]
    if x == 22 and 3 <= y <= 13 and y not in (8, 13):
        return "#"  # the wall, gates at 8 and in the middle
    if (x, y) == (19, 5):
        return "@"
    if x % 2 == 0 and y % 2 == 0:
        return "#"
    if _clear_round_spawns(x, y, spawns) or (x, y) in ((21, 8), (20, 5), (19, 6), (19, 4)):
        return "."
    return "s" if (x * 7 + y * 3) % 10 < 6 else "."


WALL = ["".join(_wall(x, y) for x in range(23)) for y in range(14)]
level("Great Wall", "great_wall", mirror(WALL),
      paint=mirror_plain(layered(where(WALL, lambda x, y, c: floor_ok(c), "g"),
                                 where(WALL, lambda x, y, c: floor_ok(c) and x >= 20, "k"))),
      legend={"g": GRASS, "k": STONE},
      zones=mirror_zones(where(WALL, lambda x, y, c: floor_ok(c) and 3 <= x <= 16, "x")),
      extra_large=True)


# --- Island Chain ------------------------------------------------------------

_ISLANDS_X = (3, 12, 21)
_ISLANDS_Y = (3, 12)


def _islands(x, y):
    """A quarter of the Island Chain (22 x 15): islands in the void, rope
    bridges (they give way) between them across, light bridges (they come
    and go) up and down, and a pad on every middle island."""
    spawns = {(1, 1): "P", (21, 1): "Q", (1, 14): "R"}
    if x == 0 or y == 0:
        return "#"
    if (x, y) in spawns:
        return spawns[(x, y)]
    island = next(((cx, cy) for cx in _ISLANDS_X for cy in _ISLANDS_Y
                   if abs(x - cx) <= 2 and abs(y - cy) <= 2 + (2 if cy == 12 else 0)), None)
    if island:
        cx, cy = island
        if (x, y) == (12, 12):
            return "A"
        if _clear_round_spawns(x, y, spawns):
            return "."
        if (x - cx, y - cy) in ((-1, -1), (1, 1)):
            return "#"
        return "s" if (x + 2 * y) % 3 != 0 else "."
    if y in _ISLANDS_Y and any(a + 3 <= x <= b - 3 for a, b in zip(_ISLANDS_X, _ISLANDS_X[1:])):
        return "b"
    if x in _ISLANDS_X and 6 <= y <= 9:
        return "t"
    return "o"


ISLANDS = ["".join(_islands(x, y) for x in range(22)) for y in range(15)]
level("Island Chain", "island_chain", mirror(ISLANDS),
      paint=mirror_plain(layered(where(ISLANDS, lambda x, y, c: floor_ok(c), "s"),
                                 where(ISLANDS, lambda x, y, c: floor_ok(c) and near(ISLANDS, x, y, "o"), "g"))),
      legend={"s": SAND, "g": GRASS}, extra_large=True)


# --- Megacity ----------------------------------------------------------------

def _city(x, y):
    """A quarter of the Megacity (23 x 16): blocks of towers on a street
    grid, wrecked cars (crates) in the streets, a metro station (pad) in
    each district - and the ring road (a belt, drawn after) round downtown."""
    spawns = {(1, 1): "P", (22, 1): "Q", (1, 15): "R"}
    if x == 0 or y == 0:
        return "#"
    if (x, y) in spawns:
        return spawns[(x, y)]
    street = x % 5 == 1 or y % 5 == 1 or x == 22 or y == 15
    if (x, y) == (11, 11):
        return "A"
    if _clear_round_spawns(x, y, spawns):
        return "."
    if street:
        return "s" if (x * 3 + y * 7) % 11 == 0 else "."
    bx, by = x % 5, y % 5  # 2..4 / 0 inside a block
    if bx in (3,) and by in (3,):
        return "#"
    if bx in (2, 3, 4) and by in (2, 3, 4) and (bx, by) != (3, 3):
        return "#" if (x // 5 + y // 5) % 3 == 0 else "s"
    return "s" if (x + y) % 2 == 0 else "."


CITY = loop(mirror(["".join(_city(x, y) for x in range(23)) for y in range(16)]), 6, 6, 38, 24)
level("Megacity", "megacity", CITY,
      paint=layered(where(CITY, lambda x, y, c: floor_ok(c) or c in "12345678", "a"),
                    where(CITY, lambda x, y, c: floor_ok(c) and (x % 5 == 1) and (y % 5 == 1), "x")),
      legend={"a": ASPHALT, "x": CROSSWALK}, extra_large=True)


# --- Tundra ------------------------------------------------------------------

def _tundra(x, y):
    """A quarter of the Tundra (21 x 15): snowfields, frozen lakes (ice),
    crevasses (holes) to skirt round, igloos (a ring of walls round a crate),
    and the blizzard (speed mist) blowing along two lanes."""
    spawns = {(1, 1): "P", (20, 1): "Q", (1, 14): "R"}
    if x == 0 or y == 0:
        return "#"
    if (x, y) in spawns:
        return spawns[(x, y)]
    if _clear_round_spawns(x, y, spawns):
        return "."
    for ix, iy in ((6, 5), (15, 10)):  # igloos
        if (x, y) == (ix, iy):
            return "s"
        if abs(x - ix) <= 1 and abs(y - iy) <= 1:
            return "." if (x, y) == (ix, iy + 1) else "#"
    if (x, y) in ((11, 3), (12, 3), (13, 3), (3, 9), (3, 10), (3, 11), (18, 6), (18, 7), (9, 12), (10, 12)):
        return "o"  # crevasses
    if ((x - 11) ** 2 + (y - 8) ** 2) <= 6 or ((x - 17) ** 2 + (y - 3) ** 2) <= 3:
        return "i"  # frozen lakes
    if y == 7 and 2 <= x <= 20:
        return "+"
    if x % 4 == 0 and y % 4 == 0:
        return "#"
    return "s" if (x * 5 + y * 3) % 7 < 3 else "."


TUNDRA = ["".join(_tundra(x, y) for x in range(21)) for y in range(15)]
level("Tundra", "tundra", mirror(unmisted(TUNDRA)), mirror(mists(TUNDRA)),
      paint=mirror_plain(where(TUNDRA, lambda x, y, c: floor_ok(c), "s")), legend={"s": SNOW},
      extra_large=True)
