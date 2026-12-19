"""Grand versions of the first levels: the same ideas, built big enough for
eight."""

from level_kit import *  # noqa: F401,F403

# The castle on its island, bigger: a sandy shore all round, the moat wide
# enough to need a bridge on each side (they come and go), and a keep in
# the middle with crates piled in it.
GRAND_MOAT = [
    "###########",
    "#P.sss.ss.Q",
    "#.#s#s#s#..",
    "#ss.ss.sss.",
    "#s#s.ooooot",
    "#ss.so.s.s.",
    "#.#s.o.##s.",
    "#.s.so.s.ss",
    "#R..st.s.s.",
]
level("Grand Moat", "grand_moat", mirror(GRAND_MOAT),
      paint=mirror_plain(layered(where(GRAND_MOAT, lambda x, y, c: floor_ok(c), "s"),
                                 where(GRAND_MOAT, lambda x, y, c: floor_ok(c) and x >= 6 and y >= 5, "k"))),
      legend={"s": SAND, "k": STONE})

# A dirt lot riddled with holes, every one ringed in warning stripes - more
# lot, more holes, more ways to lose a bomb (or yourself).
GRAND_SINKHOLES = [
    "##########",
    "#P.ss.s..Q",
    "#.#o#s#s#.",
    "#ss.sso.s.",
    "#o#s#.#o#s",
    "#ss.oss.os",
    "#.#s#o#s#.",
    "#R..s.sso.",
]
level("Grand Sinkholes", "grand_sinkholes", mirror(GRAND_SINKHOLES),
      paint=mirror_plain(layered(
          where(GRAND_SINKHOLES, lambda x, y, c: floor_ok(c), "d"),
          where(GRAND_SINKHOLES, lambda x, y, c: floor_ok(c) and near(GRAND_SINKHOLES, x, y, "o"), "h"))),
      legend={"d": DIRT, "h": HAZARD})

# A walled keep in the fields, a gate in the middle of each wall and a
# catapult in the courtyard that lobs only out over the walls - onto the
# fields where everyone starts.
GRAND_FORTRESS = [
    "###########",
    "#P.sss.ss.Q",
    "#.#s#s#s#..",
    "#ss.ss.s.ss",
    "#s#s#.####.",
    "#ss.s.#s.s.",
    "#.#s#.#.s.s",
    "#.s.s.#s.s.",
    "#R.s.s..s.L",
]
_grand_keep = lambda x, y: x >= 7 and y >= 5
level("Grand Fortress", "grand_fortress", mirror(GRAND_FORTRESS),
      paint=mirror_plain(layered(where(GRAND_FORTRESS, lambda x, y, c: floor_ok(c), "g"),
                                 where(GRAND_FORTRESS, lambda x, y, c: floor_ok(c) and _grand_keep(x, y), "k"))),
      legend={"g": GRASS, "k": STONE},
      zones=zone_rows(mirror_plain(where(GRAND_FORTRESS,
                                         lambda x, y, c: floor_ok(c) and not _grand_keep(x, y) and x + y > 2, "a"))))

# The funhouse, grown: a warp field in the middle, a pad in every corner
# room that leaps you to another, kick arrows along the halls, and goo
# under a dizzying haze (daze) that turns you round.
GRAND_FUNHOUSE = [
    "##########",
    "#P.ssgg..Q",
    "#.#s#gg#..",
    "#ss→.ss.ss",
    "#s#s#s#s#s",
    "#A.s→.s.ww",
    "#.#s#s#.ww",
    "#R..gg.sww",
]
GRAND_FUNHOUSE_HAZE = [
    "..........",
    ".....zz...",
    ".....zz...",
    "..........",
    "..........",
    "..........",
    "..........",
    "....zz....",
]
level("Grand Funhouse", "grand_funhouse", mirror(GRAND_FUNHOUSE), mirror(GRAND_FUNHOUSE_HAZE),
      paint=mirror_plain(where(GRAND_FUNHOUSE, lambda x, y, c: floor_ok(c), "c")),
      legend={"c": paint("3b2a5c", "chevrons", "4a3570")})
