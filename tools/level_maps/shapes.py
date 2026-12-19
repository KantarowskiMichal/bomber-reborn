"""Small rooms and odd shapes: a cage, a closet, a spiral, a donut, a
diamond, a hallway, a tower, a cross."""

from level_kit import *  # noqa: F401,F403

# The smallest arena there is: nowhere to hide, nowhere to run.
CAGE = [
    "#####",
    "#P..s",
    "#.#s.",
    "#.s.s",
    "#s.s.",
]
level("Cage", "cage", mirror(CAGE),
      paint=mirror_plain(where(CAGE, lambda x, y, c: floor_ok(c), "g")), legend={"g": GRATE})

# A cramped broom closet - no middle line, every wall doubled.
CLOSET = [
    "######",
    "#P..s.",
    "#.#s#s",
    "#s.s..",
    "#.s.s.",
]
level("Broom Closet", "broom_closet", mirror(CLOSET, even=True),
      paint=mirror_plain(where(CLOSET, lambda x, y, c: floor_ok(c), "w"), even=True), legend={"w": PLANKS})

# Four walls curling in to the middle: a long way round or a bomb through.
SPIRAL = [
    "########",
    "#1..s.s.",
    "#.######",
    "#s.s.s.s",
    "#.#s..s.",
    "#s.s#.s.",
    "#.s.s...",
]
SPIRAL_MAP = pinwheel(SPIRAL, ".")
level("Spiral", "spiral", SPIRAL_MAP,
      paint=where(SPIRAL_MAP, lambda x, y, c: floor_ok(c) or c in "1234", "k"), legend={"k": STONE})

# A ring round a solid middle, frosted and sprinkled.
DONUT = [
    "#########",
    "#P..s.s.Q",
    "#.#s#.#..",
    "#s.s.s.s.",
    "#.#s#####",
    "#s.s#####",
    "#.s.#####",
    "#..s#####",
    "#R.s#####",
]
level("Donut", "donut", mirror(DONUT),
      paint=mirror_plain(where(DONUT, lambda x, y, c: floor_ok(c), "f")),
      legend={"f": paint("e89ac7", "dots", "fff0a0")})


def _diamond(x, y):
    d = abs(x - 9) + abs(y - 9)
    spawns = {(5, 5): "1", (13, 13): "2", (13, 5): "3", (5, 13): "4"}
    if (x, y) in spawns:
        return spawns[(x, y)]
    if d > 8:
        return "#"
    if x % 2 == 0 and y % 2 == 0:
        return "#"
    if min(abs(x - sx) + abs(y - sy) for sx, sy in spawns) <= 2:
        return "."
    return "s" if (abs(x - 9) + 2 * abs(y - 9)) % 3 != 0 else "."


# A cut gem: walls all round the diamond, gold inside it.
DIAMOND = ["".join(_diamond(x, y) for x in range(19)) for y in range(19)]
level("Diamond", "diamond", DIAMOND,
      paint=where(DIAMOND, lambda x, y, c: floor_ok(c) or c in "1234", "g"), legend={"g": GOLD})

# A school hallway, lockers down both sides, classroom doors between.
level("Hallway", "hallway", rot180([
    "#########################",
    "#1..s.s.s..s.s.s..s.s..3#",
    "#.###s###.#####.###s###.#",
    "#s.s...s.s.s.s.s.s...s.s#",
    "#.s.#.s.s.##.##.s.s.#.s.#",
]), paint=rot180_plain(where([
    "#########################",
    "#1..s.s.s..s.s.s..s.s..3#",
    "#.###s###.#####.###s###.#",
    "#s.s...s.s.s.s.s.s...s.s#",
    "#.s.#.s.s.##.##.s.s.#.s.#",
], lambda x, y, c: floor_ok(c) or c in "13", "t")), legend={"t": TILES})

# A tall, thin tower, a lift (pads) at its middle floor.
TOWER = [
    "#####",
    "#P..s",
    "#.#s.",
    "#s.s.",
    "#.#.#",
    "#s.s.",
    "##.s#",
    "#s.s.",
    "#.#s.",
    "#..s.",
    "#R.A.",
]
level("Tower", "tower", mirror(TOWER),
      paint=mirror_plain(where(TOWER, lambda x, y, c: floor_ok(c), "b")), legend={"b": paint("6a4b3a", "bricks", "5a3e30")}, turned=True)


def _cross(x, y):
    spawns = {(7, 1): "1", (13, 19): "2", (19, 7): "3", (1, 13): "4",
              (13, 1): "5", (7, 19): "6", (1, 7): "7", (19, 13): "8"}
    if (x, y) in spawns:
        return spawns[(x, y)]
    if x in (0, 20) or y in (0, 20):
        return "#"
    if (x < 7 or x > 13) and (y < 7 or y > 13):
        return "#"  # the corners: solid
    if x % 2 == 0 and y % 2 == 0:
        return "#"
    if min(abs(x - sx) + abs(y - sy) for sx, sy in spawns) <= 2:
        return "."
    return "s" if (abs(x - 10) + abs(y - 10)) % 3 != 1 else "."


# A plus sign: two spawns at the tip of each arm, the fight in the middle.
CROSS = ["".join(_cross(x, y) for x in range(21)) for y in range(21)]
level("Cross", "cross", CROSS,
      paint=layered(where(CROSS, lambda x, y, c: floor_ok(c) or c in "12345678", "k"),
                    where(CROSS, lambda x, y, c: floor_ok(c) and 7 <= x <= 13 and 7 <= y <= 13, "r")),
      legend={"k": CONCRETE, "r": CANVAS_RED})
