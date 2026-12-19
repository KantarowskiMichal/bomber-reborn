"""Everyday places: a harbor, a farm, a library, a graveyard, a train
yard, a kitchen."""

from level_kit import *  # noqa: F401,F403

# The harbor: town at the top, piers out into the water below. The cranes
# swing cargo (bombs) out onto the piers.
HARBOR = [
    "############",
    "#P..s.s..s.s",
    "#.#s#.#s#.#.",
    "#s.s.s.s.s.s",
    "#.#s#.#.#s#.",
    "#s..@..s.s..",
    "#.#s#.#s#.#s",
    "#s.s.s.s.s..",
    "#s.oosoo.oo.",
    "#..oo.oo.oos",
    "#s.oo.oo.oo.",
    "#s.oo.oosoo.",
    "#..oosoo.oo.",
    "#P.oo.oo.oos",
    "############",
]
_pier = lambda x, y, c: y >= 8 and floor_ok(c)
level("Harbor", "harbor", mirror_x(HARBOR),
      paint=mirror_x_plain(layered(where(HARBOR, lambda x, y, c: floor_ok(c), "k"), where(HARBOR, _pier, "p"))),
      legend={"k": STONE, "p": PLANKS}, zones=mirror_x_zones(where(HARBOR, _pier, "*")))

# A farm: rows of crops (crates) on tilled dirt, grass paths between, the
# barn in the middle with something in it.
FARM = [
    "##########",
    "#P.......Q",
    "#.ssss.s..",
    "#s.......s",
    "#.ssss.ss.",
    "#s.......s",
    "#.ssss.##.",
    "#.......#.",
    "#.s.s.s...",
    "#R.s.s.s.*",
]
level("Farm", "farm", mirror(FARM),
      paint=mirror_plain(layered(where(FARM, lambda x, y, c: floor_ok(c), "g"),
                                 where(FARM, lambda x, y, c: floor_ok(c) and y in (2, 4, 6) and x <= 5, "d"),
                                 where(FARM, lambda x, y, c: floor_ok(c) and x >= 9 and y >= 7, "w"))),
      legend={"g": GRASS, "d": DIRT, "w": PLANKS})

# Long bookshelves (walls), books fallen everywhere (crates), a carpeted
# reading room in the middle - and a secret passage (pads).
LIBRARY = [
    "#########",
    "#P..s.s.Q",
    "#.######.",
    "#s.s.s.s.",
    "#.######s",
    "#s.s..s..",
    "#.####.##",
    "#..s..s..",
    "#R.s.s.A.",
]
level("Library", "library", mirror(LIBRARY),
      paint=mirror_plain(layered(where(LIBRARY, lambda x, y, c: floor_ok(c), "w"),
                                 where(LIBRARY, lambda x, y, c: floor_ok(c) and x >= 5 and y >= 7, "c"))),
      legend={"w": WOOD, "c": CARPET})

# Headstones in rows, a fog hanging over the graves (poison), an open
# grave in the middle.
GRAVES = [
    "###########",
    "#P..s.s.s.Q",
    "#.#s.#.s#.s",
    "#s..x.s..x.",
    "#.#.s#.#s.#",
    "#s.x..s..s.",
    "#.#s.#.s#..",
    "#R.s.x.s.so",
]
level("Graveyard", "graveyard", mirror(unmisted(GRAVES)), mirror(mists(GRAVES)),
      paint=mirror_plain(layered(where(GRAVES, lambda x, y, c: floor_ok(c), "m"),
                                 where(GRAVES, lambda x, y, c: (x, y) in ((3, 1), (7, 5)), "k"))),
      legend={"m": MOSS, "k": with_icon(MOSS, "skull", "e8e0cc")})

# A train yard: tracks (belts) run the length of it, carriages (walls)
# parked between, gravel everywhere.
TRAINS = [
    "#########################",
    "#1..s.s.s...5..s..s.s..3#",
    "#.#s#.#s#.#.#.#s#.#s#.#.#",
    "#s.s.s..s.s.s.s.s..s.s.s#",
    "#>>>>>>>>>>>>>>>>>>>>>>>#",
    "#.s.s.##.s.s.s.s.##.s.s.#",
    "#7..s.s.s.s.#.s.s.s.s..8#",
]
level("Train Yard", "train_yard", rot180(TRAINS),
      paint=rot180_plain(where(TRAINS, lambda x, y, c: floor_ok(c) or c in "13578", "r")), legend={"r": GRAVEL})

# A kitchen, no middle line: counters (walls), tiled floor, and the hot
# stove rings marked out in red.
KITCHEN = [
    "#######",
    "#P..s.s",
    "#.##.s.",
    "#s##.s.",
    "#s.s.ss",
]
level("Kitchen", "kitchen", mirror(KITCHEN, even=True),
      paint=mirror_plain(layered(where(KITCHEN, lambda x, y, c: floor_ok(c), "t"),
                                 where(KITCHEN, lambda x, y, c: floor_ok(c) and near(KITCHEN, x, y, "#") and 2 <= x <= 4 and 1 <= y <= 4, "h")), even=True),
      legend={"t": TILES, "h": HAZARD_RED})
