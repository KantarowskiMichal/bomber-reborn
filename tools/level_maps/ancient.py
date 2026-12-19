"""Ancient places: temples, tombs, mazes, a pyramid, a wizard's spire, a
ritual circle, a crystal cave."""

from level_kit import *  # noqa: F401,F403

# Pillared halls round a walled sanctum. A shrine (pad) in each corner of
# the sanctum leaps you to another; runes on its floor.
TEMPLE = [
    "#########",
    "#P..s.s.Q",
    "#.#s#s#.#",
    "#s.s.s.s.",
    "#.#.###s#",
    "#s.s#A.s.",
    "#.#s#.s..",
    "#R.s..s..",
]
_sanctum = lambda x, y, c: x >= 5 and y >= 5 and floor_ok(c)
level("Temple", "temple", mirror(TEMPLE),
      paint=mirror_plain(layered(where(TEMPLE, lambda x, y, c: floor_ok(c), "m"), where(TEMPLE, _sanctum, "r"))),
      legend={"m": MARBLE, "r": RUNE})

# Narrow passages, a cursed haze (poison) in the burial chambers, skulls
# on the floor - and treasure (power-ups) by the sarcophagi.
TOMB = [
    "########",
    "#P..#s.s",
    "#.#.#.#s",
    "#s.sxs.s",
    "###.#.##",
    "#s.s.x.s",
    "#.#s#.*.",
]
level("Tomb", "tomb", mirror(unmisted(TOMB)), mirror(mists(TOMB)),
      paint=mirror_plain(layered(where(TOMB, lambda x, y, c: floor_ok(c), "k"),
                                 where(TOMB, lambda x, y, c: (x, y) in ((2, 3), (5, 6)), "d"))),
      legend={"k": STONE, "d": with_icon(STONE, "skull", "e8e0cc")})

# A maze, every wall the same from each corner. At its heart a launcher
# hurls bombs out over the walls anywhere at all.
LABYRINTH = [
    "###########",
    "#P..s#.s..Q",
    "#.##.#.##.#",
    "#s...s.#s..",
    "#.#####.#.#",
    "#s..s...#.s",
    "###.#.###.#",
    "#s..#.s....",
    "#.###.#.###",
    "#..s..#.s..",
    "#R##.##.#.L",
]
level("Labyrinth", "labyrinth", mirror(LABYRINTH),
      paint=mirror_plain(layered(where(LABYRINTH, lambda x, y, c: floor_ok(c), "k"),
                                 where(LABYRINTH, lambda x, y, c: floor_ok(c) and near(LABYRINTH, x, y, "L"), "r"))),
      legend={"k": STONE, "r": RUNE})

# A tall hedge maze in a garden, a fountain (a hole) in the middle.
HEDGES = [
    "#######",
    "#P.s..Q",
    "#.##.#.",
    "#s.#s.s",
    "##.#.##",
    "#s..s..",
    "#.####.",
    "#s.s.#s",
    "###.#..",
    "#s.s.#s",
    "#.#.##.",
    "#R..s.o",
]
level("Hedge Maze", "hedge_maze", mirror(HEDGES),
      paint=mirror_plain(layered(where(HEDGES, lambda x, y, c: floor_ok(c), "g"),
                                 where(HEDGES, lambda x, y, c: floor_ok(c) and near(HEDGES, x, y, "o"), "w"))),
      legend={"g": GRASS, "w": SHALLOWS}, turned=True)

# A stepped pyramid in the sand: an outer wall, an inner one, and the
# treasure chamber at its heart. Each way in is a step round from the last.
PYRAMID = [
    "###########",
    "#P..s.s.s.Q",
    "#.#s.s.s#.s",
    "#s.#####.##",
    "#.s#s.s.s.s",
    "#..s.s####.",
    "#R.#.s#s.*.",
]
level("Pyramid", "pyramid", mirror(PYRAMID),
      paint=mirror_plain(layered(where(PYRAMID, lambda x, y, c: floor_ok(c), "s"),
                                 where(PYRAMID, lambda x, y, c: x >= 4 and y >= 4 and floor_ok(c), "k"),
                                 where(PYRAMID, lambda x, y, c: x >= 7 and y >= 6 and floor_ok(c), "g"))),
      legend={"s": SAND, "k": STONE, "g": GOLD})

# A wizard's spire, floor upon floor: stairs (pads) between them and only
# a gap or two in each floor.
SPIRE = [
    "######",
    "#P.s.s",
    "#.#s#.",
    "#s.s.s",
    "####.#",
    "#A.s.s",
    "#.#s#.",
    "#s.ss.",
    "##.###",
    "#s.s.B",
    "#.#.#s",
    "#..s.s",
    "#R..Cs",
]
level("Spire", "spire", mirror(SPIRE),
      paint=mirror_plain(where(SPIRE, lambda x, y, c: floor_ok(c), "k")), legend={"k": paint("3a3352", "bricks", "312b46")}, turned=True)

# Four circle stones (pads) round a ring of runes: step on one and you're at
# another, a quarter round.
RITUAL = [
    "#########",
    "#1..s.s.5",
    "#.#s#.#s.",
    "#s.s.s.s.",
    "#.#s#.A..",
    "#s.s..s..",
    "#.#s.s...",
    "#..s.s...",
]
RITUAL_MAP = pinwheel(RITUAL, ".")
_r = lambda x, y: max(abs(x - 8), abs(y - 8))
level("Ritual Circle", "ritual_circle", RITUAL_MAP,
      paint=layered(where(RITUAL_MAP, lambda x, y, c: floor_ok(c) or c in "1234", "k"),
                    where(RITUAL_MAP, lambda x, y, c: floor_ok(c) and _r(x, y) == 3, "r"),
                    where(RITUAL_MAP, lambda x, y, c: c == "." and _r(x, y) == 3 and (x == 8 or y == 8), "s")),
      legend={"k": STONE, "r": RUNE, "s": with_icon(RUNE, "star", "b89cff")})

# A cave of crystals: patches of glassy ice, and shimmering portals (warp
# fields) that throw you through.
CRYSTAL = [
    "##########",
    "#P..s.s.##",
    "#.#siis..#",
    "#s.iii.s..",
    "##.s.#iis.",
    "#s..ii.s.s",
    "#.s.s.w.s.",
]
level("Crystal Cave", "crystal_cave", mirror(CRYSTAL),
      paint=mirror_plain(where(CRYSTAL, lambda x, y, c: floor_ok(c), "c")), legend={"c": paint("2a2438", "dots", "3d3354")})
