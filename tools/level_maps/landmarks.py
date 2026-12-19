"""Landmarks big enough for a crowd: a beehive, a clocktower, a castle keep,
an airport, a greenhouse, a toxic dump, a lighthouse, a bazaar - eight
can start in every one."""

from level_kit import *  # noqa: F401,F403

# Inside a beehive: walls of comb, cells of honey (goo) to wade through,
# and the queen's chamber in the middle, a treasure (power-up) in it.
HIVE = [
    "##########",
    "#P.s.ss..Q",
    "#.##s##s#.",
    "#s.gg.s.gg",
    "#.s##s##s#",
    "#s.s.gg.s.",
    "#.##.##s##",
    "#R..s.g.s*",
]
level("Beehive", "beehive", mirror(HIVE),
      paint=mirror_plain(layered(where(HIVE, lambda x, y, c: floor_ok(c), "c"),
                                 where(HIVE, lambda x, y, c: floor_ok(c) and near(HIVE, x, y, "g"), "h"),
                                 where(HIVE, lambda x, y, c: floor_ok(c) and x >= 7 and y >= 6, "q"))),
      legend={"c": paint("8a5a12", "diamonds", "a06c1a"), "h": paint("d9a21b", "dots", "f2c14e"),
              "q": GOLD})


# The face of a great clock: the hours painted round the dial, a belt
# running round it clockwise (drop a bomb on it and it comes round to
# everyone), and the works in the middle flinging bombs anywhere at all.
CLOCK = [
    "##########",
    "#1.s.s.s.5",
    "#.#s#s#s#.",
    "#s.s.s.s.s",
    "#.#s......",
    "#s.s.s.s.s",
    "#.#s.#.#.s",
    "#s.s.s.s.s",
    "#.#s.#.s..",
]
CLOCK_MAP = loop(pinwheel(CLOCK, "L"), 4, 4, 14, 14)
_hours = {(9, 5): ("a", "star"), (13, 9): ("b", "3"), (9, 13): ("c", "6"), (5, 9): ("e", "9")}
level("Clocktower", "clocktower", CLOCK_MAP,
      paint=layered(where(CLOCK_MAP, lambda x, y, c: floor_ok(c) or c in "12345678", "s"),
                    where(CLOCK_MAP, lambda x, y, c: floor_ok(c) and 5 <= x <= 13 and 5 <= y <= 13, "d"),
                    *[where(CLOCK_MAP, lambda x, y, c, p=p: (x, y) == p and floor_ok(c), key)
                      for p, (key, _) in _hours.items()]),
      legend=dict({"s": STONE, "d": MARBLE},
                  **{key: with_icon(MARBLE, icon, "2b2b3a") for key, icon in _hours.values()}))

# A castle keep, its treasure behind four gates. A pressure plate (button)
# outside each gate opens them all for a few seconds - and one inside lets
# you back out.
KEEP = [
    "###########",
    "#P.ss.s.s.Q",
    "#.#s#s#s#..",
    "#ss.s.s.s.u",
    "#s#s#.####=",
    "#ss.s.#s.s.",
    "#.#s#.#.*.s",
    "#.s.s.#s.s.",
    "#R.s.u=u.s.",
]
_inside_keep = lambda x, y: x >= 7 and y >= 5
level("Castle Keep", "castle_keep", mirror(KEEP),
      paint=mirror_plain(layered(where(KEEP, lambda x, y, c: floor_ok(c), "g"),
                                 where(KEEP, lambda x, y, c: floor_ok(c) and _inside_keep(x, y), "k"),
                                 where(KEEP, lambda x, y, c: c == "*", "t"))),
      legend={"g": GRASS, "k": STONE, "t": GOLD},
      configs={"u": {"mode": "timer", "time": 3.0}})

# An airport: baggage carousels (belt loops) in the terminals, and in the
# middle the runway - where the launch pads by the gates fling you.
AIRPORT = [
    "############",
    "#P..s.s.s..Q",
    "#.#s#.#s#.#.",
    "#s......s.s.",
    "#.#.##.J.s..",
    "#s......s.s.",
    "#..s.s..s.s.",
    "#R.s.s......",
]
_runway = lambda x, y: 6 <= y <= 8
AIRPORT_MAP = mirror(AIRPORT)
for _x0, _y0 in ((3, 3), (16, 3), (3, 9), (16, 9)):
    AIRPORT_MAP = loop(AIRPORT_MAP, _x0, _y0, _x0 + 3, _y0 + 2)
level("Airport", "airport", AIRPORT_MAP,
      paint=layered(where(AIRPORT_MAP, lambda x, y, c: floor_ok(c) or c in "12345678", "t"),
                    where(AIRPORT_MAP, lambda x, y, c: (floor_ok(c) or c in "78") and _runway(x, y), "a"),
                    where(AIRPORT_MAP, lambda x, y, c: floor_ok(c) and y == 7 and x % 2 == 0, "l")),
      legend={"t": TILES, "a": ASPHALT, "l": paint("33363d", "plus", "e6e6e6")},
      zones=zone_rows(where(AIRPORT_MAP, lambda x, y, c: floor_ok(c) and _runway(x, y) and 3 <= x <= 19, "a")))

# A greenhouse: beds of flowers (crates) under clouds of pollen that set
# your head spinning (daze), muddy paths (goo), and a fountain in the
# middle.
GREENHOUSE = [
    "###########",
    "#P.s.s.s..Q",
    "#.#s#.#s#..",
    "#s.sss.sss.",
    "#.#sss#sss#",
    "#s.g.g.g.g.",
    "#.#s#.#s#.o",
    "#R.s.s.s.oo",
]
POLLEN = [
    "...........",
    "...........",
    "...........",
    "...zzz.zzz.",
    "...zzz.zzz.",
    "...........",
    "...........",
    "...........",
]
level("Greenhouse", "greenhouse", mirror(GREENHOUSE), mirror(POLLEN),
      paint=mirror_plain(layered(where(GREENHOUSE, lambda x, y, c: floor_ok(c), "g"),
                                 where(GREENHOUSE, lambda x, y, c: floor_ok(c) and 3 <= y <= 4, "m"),
                                 where(GREENHOUSE, lambda x, y, c: floor_ok(c) and near(GREENHOUSE, x, y, "o"), "w"))),
      legend={"g": GRASS, "m": MOSS, "w": SHALLOWS})

# A toxic dump: barrels (crates) piled everywhere, sludge (goo) round the
# leaking vents (they puff explosive gas), and a poison cloud over the heap
# in the middle.
DUMP = [
    "###########",
    "#P.s.s.ss.Q",
    "#.#s#.#s#..",
    "#s.ss.sss.s",
    "#.#ggg#.#s#",
    "#s.gVg.s.s.",
    "#.#ggg#s#.s",
    "#s.s.s.sss.",
    "#R.s.s.s.s.",
]
DUMP_CLOUD = [
    "...........",
    "...........",
    "...........",
    "...........",
    "...........",
    "...........",
    ".........xx",
    "........xxx",
    "........xx.",
]
level("Toxic Dump", "toxic_dump", mirror(DUMP), mirror(DUMP_CLOUD),
      paint=mirror_plain(layered(where(DUMP, lambda x, y, c: floor_ok(c), "d"),
                                 where(DUMP, lambda x, y, c: floor_ok(c) and near(DUMP, x, y, "gV", 2), "h"))),
      legend={"d": paint("4a4a3a", "dots", "5c5c48"), "h": HAZARD},
      configs={"V": {"radius": 1.5, "interval": 3.0}})

# A lighthouse on a rock out in the sea, a storm (storm mist) raging over
# it. Old planks (they give way under you) are the only way across, and
# the lamp at the top flings bombs anywhere at all.
LIGHTHOUSE = [
    "##########",
    "#P.s.s.s.Q",
    "#.#s#s#.#.",
    "#s.s.s.s.s",
    "#.#s.oooob",
    "#s.s.o.s.s",
    "#.#s.o.#..",
    "#R.s.b.s.L",
]
STORM = [
    "..........",
    "..........",
    "..........",
    "..........",
    "..........",
    "......!!!!",
    "......!.!!",
    "......!!!.",
]
level("Lighthouse", "lighthouse", mirror(LIGHTHOUSE), mirror(STORM),
      paint=mirror_plain(layered(where(LIGHTHOUSE, lambda x, y, c: floor_ok(c), "r"),
                                 where(LIGHTHOUSE, lambda x, y, c: floor_ok(c) and near(LIGHTHOUSE, x, y, "o"), "s"),
                                 where(LIGHTHOUSE, lambda x, y, c: floor_ok(c) and x >= 6 and y >= 5, "k"))),
      legend={"r": GRAVEL, "s": SAND, "k": paint("e8e2d6", "stripes", "c83a32")})

# A bazaar: stalls under striped awnings (crates), narrow lanes between,
# and flying carpets (pads) that whisk you to the market's other corners.
BAZAAR = [
    "############",
    "#P..s.ss.s.Q",
    "#.#ss#ss#s#.",
    "#s.ss.ss.A.s",
    "#.#..#..#.#.",
    "#s.ss.ss.s.s",
    "#.#ss#ss#.#.",
    "#R..s.B..s..",
]
level("Bazaar", "bazaar", mirror(BAZAAR),
      paint=mirror_plain(layered(where(BAZAAR, lambda x, y, c: floor_ok(c), "s"),
                                 where(BAZAAR, lambda x, y, c: c == "s" and 2 <= x <= 7 and y in (2, 3, 5, 6), "a"),
                                 where(BAZAAR, lambda x, y, c: floor_ok(c) and near(BAZAAR, x, y, "AB"), "c"))),
      legend={"s": SAND, "a": HAZARD_RED, "c": CARPET})
