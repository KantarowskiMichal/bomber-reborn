"""Artillery: launchers that shell the other side's ground - forts,
trenches, a besieged castle. Where a side's bombs land is painted."""

from level_kit import *  # noqa: F401,F403

# Two forts face each other across open ground. Each fort's launcher lobs
# only into the other fort (its shelled ground painted) - get a bomb into
# yours and their crates come down.
DUEL = [
    "############",
    "#P.ss#.s.s.Q",
    "#.#s.#s.#.s.",
    "#ss.s..s.s.s",
    "#s#s.#.s#.s.",
    "#@ss.#s.s.s.",
    "#s#s.#.s#.s.",
    "#ss.s..s.s.s",
    "#.#s.#s.#.s.",
    "#P.ss#.s.s.Q",
    "############",
]
_fort = lambda x, y, c: 1 <= x <= 4 and floor_ok(c)
level("Artillery Duel", "artillery_duel", mirror_x(DUEL),
      paint=mirror_x_plain(where(DUEL, _fort, "r")), legend={"r": SHELLED},
      zones=mirror_x_zones(where(DUEL, _fort, "o")))

# Each trench has a launcher that shells the trench across no-man's land
# (cratered, wired with goo). Duckboards in the trenches, mud between.
TRENCHES = [
    "##########",
    "#P.s.s.s.Q",
    "#.#s#.#s#.",
    "#ss.s@s.s.",
    "##.###.###",
    "#.s.gg.s.s",
    "#..o.s.go.",
    "#R..s.s.s.",
]
level("Trenches", "trenches", mirror(TRENCHES),
      paint=mirror_plain(layered(where(TRENCHES, lambda x, y, c: y <= 3 and floor_ok(c), "p"),
                                 where(TRENCHES, lambda x, y, c: y >= 4 and floor_ok(c), "d"))),
      legend={"p": PLANKS, "d": DIRT},
      zones=mirror_zones(where(TRENCHES, lambda x, y, c: 1 <= y <= 3 and floor_ok(c), "y")))

# A castle behind a moat, gates only on the sides. Siege engines outside
# lob into the courtyard; the castle's own launcher, in the middle of it,
# throws back into the camps.
SIEGE = [
    "###########",
    "#P..s.s...Q",
    "#.#s#.#s#..",
    "#s.L.s..s.s",
    "#.#s#oooooo",
    "#s..so#####",
    "#.#.so#s.s.",
    "#..s.o#.ss.",
    "#R.s....s.M",
]
level("Siege", "siege", mirror(SIEGE),
      paint=mirror_plain(layered(where(SIEGE, lambda x, y, c: x >= 7 and y >= 6 and floor_ok(c), "k"),
                                 where(SIEGE, lambda x, y, c: 1 <= y <= 3 and floor_ok(c), "g"))),
      legend={"k": STONE, "g": GRASS},
      zones=mirror_zones(layered(where(SIEGE, lambda x, y, c: x >= 7 and y >= 6 and floor_ok(c), "a"),
                                 where(SIEGE, lambda x, y, c: 1 <= y <= 3 and floor_ok(c), "b"))))

# Everyone starts shut in a concrete bunker with a launcher, a crate for a
# door. Every launcher shells the plaza in the middle - where the crates are.
BUNKER = [
    "#######",
    "#P.#s.s",
    "#.@#.#.",
    "#..s.s.",
    "###.#s#",
    "#s.s.ss",
    "#.s.s.s",
]
_plaza = lambda x, y, c: x >= 4 and y >= 4 and floor_ok(c)
level("Bunker", "bunker", mirror(BUNKER),
      paint=mirror_plain(layered(where(BUNKER, lambda x, y, c: x <= 2 and y <= 3 and floor_ok(c), "c"),
                                 where(BUNKER, _plaza, "t"))),
      legend={"c": CONCRETE, "t": TARGET},
      zones=mirror_zones(where(BUNKER, _plaza, "*")))

# Holes everywhere, the ground round each one marked. Pick your way across,
# and mind where a kick sends a bomb.
MINES = [
    "#########",
    "#P.s.o..Q",
    "#.#s.s#.s",
    "#s.o.s.os",
    "#.os.#.s.",
    "#s.s.o.s.",
]
level("Minefield", "minefield", mirror(MINES),
      paint=mirror_plain(layered(
          where(MINES, lambda x, y, c: floor_ok(c) and c not in "PQR", "g"),
          where(MINES, lambda x, y, c: floor_ok(c) and near(MINES, x, y, "o"), "s"),
          where(MINES, lambda x, y, c: c == "." and near(MINES, x, y, "o"), "w"))),
      legend={"g": GRASS, "s": SAND, "w": with_icon(SAND, "warning", "c83a32")})

# A whole war: two armies either side of a river, three bridges across.
# Every battery shells the far side's rear lines - so the safest place is
# right up at the river.
FRONT = [
    "########################",
    "#P..s.s..s....s..s.s.ooo",
    "#.#s#.#s#.#s#.#s#.#s.ooo",
    "#s.s.s..s..s..s..s.s.ooo",
    "#.#s#.#.#s#.#.#s#.#..ooo",
    "#ss.s.@.s.s.s.s.s.s.....",
    "#.#.#.#s#.#s#.#s#.#..ooo",
    "#s.s.s.s..s..s.s..s.sooo",
    "#.#s#.#.#s#.#.#s#.#s.ooo",
    "#.s.s..s..s.s.@s.s..sooo",
    "#.#s#s#.#.#s#.#.#.#s.ooo",
    "#..s.s..s.s..s.s.s.s....",
]
_rear = lambda x, y, c: 1 <= x <= 9 and floor_ok(c)
# Four to a side: the corners, and halfway to the river along the edges.
FRONT_MAP = put(mirror(FRONT), {(11, 1): "5", (35, 21): "6", (35, 1): "7", (11, 21): "8"})
level("Front Line", "front_line", FRONT_MAP,
      paint=mirror_plain(layered(where(FRONT, _rear, "r"),
                                 where(FRONT, lambda x, y, c: floor_ok(c) and near(FRONT, x, y, "o"), "s"))),
      legend={"r": SHELLED, "s": SAND},
      zones=mirror_zones(where(FRONT, _rear, "x")), extra_large=True)
