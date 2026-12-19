"""Long levels for six: two start in the middle of the long sides as well as
the four in the corners - an aqueduct, a ski slope, a suspension bridge, a
tram line, a row of dominoes, a sushi bar."""

from level_kit import *  # noqa: F401,F403

# An aqueduct: the water channel (belts) runs in from both ends and pours
# into the cistern (a hole) in the middle - anything dropped in it goes too.
AQUEDUCT = [
    "############",
    "#P..s.s.s..Q",
    "#.#s#.#s#.#.",
    "#s.s.s.s.s.s",
    "#.#.#s#.#s#.",
    "#s>>>>>>>>>o",
]
level("Aqueduct", "aqueduct", mirror(AQUEDUCT),
      paint=mirror_plain(layered(where(AQUEDUCT, lambda x, y, c: floor_ok(c), "k"),
                                 where(AQUEDUCT, lambda x, y, c: floor_ok(c) and near(AQUEDUCT, x, y, ">o"), "w"))),
      legend={"k": STONE, "w": SHALLOWS})

# A ski slope: packed snow at the top and bottom, the piste (ice) in
# between, and a wind (speed mist) down the fall line.
SKI = [
    "###########",
    "#P.s.ii...Q",
    "#.#s#ii#s#.",
    "#s.iiiiis.s",
    "#.#ii#ii#.#",
    "#s.s+++++++",
]
level("Ski Slope", "ski_slope", mirror(unmisted(SKI)), mirror(mists(SKI)),
      paint=mirror_plain(where(SKI, lambda x, y, c: floor_ok(c), "s")), legend={"s": SNOW})

# A suspension bridge over a gorge: the tower in the middle, two
# rope bridges (they give way under you) and the deck in the middle, which
# comes and goes.
SUSPENSION = [
    "#############",
    "#P..s.s.ooo.Q",
    "#.#s#s#.ooo..",
    "#s.s.s.sbbb.s",
    "#.#s#s#.ooo#.",
    "#s.s.s..ttt.s",
]
level("Suspension Bridge", "suspension_bridge", mirror(SUSPENSION),
      paint=mirror_plain(layered(where(SUSPENSION, lambda x, y, c: floor_ok(c), "r"),
                                 where(SUSPENSION, lambda x, y, c: floor_ok(c) and x >= 11, "k"))),
      legend={"r": paint("8a5a3a", "lines", "74492e"), "k": STONE})

# A tram line: trams (belts) run both ways down the street, and the stops
# (pads) take you to the stop at the far end of the line.
TRAM = [
    "#######################",
    "#1..s.s.s..5..s.s.s..3#",
    "#.#s#.#s#.#.#.#s#.#s#.#",
    "#>>>>>>>>>>>>>>>>>>>>>#",
    "#.s.sAs.s.s.s.s.s.sBs.#",
    "#s.s.s.s.s.#.s.s.s.s.s#",
]
level("Tram Line", "tram_line", rot180(TRAM),
      paint=rot180_plain(layered(where(TRAM, lambda x, y, c: floor_ok(c) or c in "135", "a"),
                                 where(TRAM, lambda x, y, c: floor_ok(c) and near(TRAM, x, y, "AB"), "s"))),
      legend={"a": ASPHALT, "s": with_icon(ASPHALT, "circle", "f2c12e")})

# Dominoes: rows of crates standing on end, and arrows at the ends of the
# rows to send a bomb down the line.
DOMINOES = [
    "###########",
    "#P.ssssss.Q",
    "#.#.#.#.#..",
    "#→.ssssss.s",
    "#.#.#.#.#.#",
    "#s.ssssss.→",
]
level("Dominoes", "dominoes", mirror(DOMINOES),
      paint=mirror_plain(layered(where(DOMINOES, lambda x, y, c: floor_ok(c) and (x + y) % 2 == 0, "l"),
                                 where(DOMINOES, lambda x, y, c: floor_ok(c) and (x + y) % 2 == 1, "d"))),
      legend={"l": CHECK_LIGHT, "d": CHECK_DARK})

# A sushi bar: plates (and bombs) go round and round on the belt, the
# chefs' counter in the middle of it, diners all round.
SUSHI = [
    "###########",
    "#P.s.s.s..Q",
    "#.#s#s#s#..",
    "#s.........",
    "#.#.#s#s#s.",
    "#s..s.s.s.s",
]
SUSHI_MAP = loop(mirror(SUSHI), 3, 3, 17, 7)
level("Sushi Bar", "sushi_bar", SUSHI_MAP,
      paint=layered(where(SUSHI_MAP, lambda x, y, c: floor_ok(c) or c in "123456", "w"),
                    where(SUSHI_MAP, lambda x, y, c: floor_ok(c) and 4 <= x <= 16 and 4 <= y <= 6, "c")),
      legend={"w": WOOD, "c": paint("f2eee6", "grid", "d8d0c0")})
