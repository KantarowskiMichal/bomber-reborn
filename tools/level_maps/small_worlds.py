"""Small worlds for four: a pantry, a treehouse, an observatory, a
bathhouse, a mail room, a chemistry lab."""

from level_kit import *  # noqa: F401,F403

# A pantry: shelves (walls) of jars, spilt jam (goo) sticking to your feet,
# and tins (crates) everywhere.
PANTRY = [
    "#######",
    "#P.ss.s",
    "#.#s#s#",
    "#s.gg.s",
    "#.#s#.#",
    "#ss.ssg",
]
level("Pantry", "pantry", mirror(PANTRY),
      paint=mirror_plain(layered(where(PANTRY, lambda x, y, c: floor_ok(c), "t"),
                                 where(PANTRY, lambda x, y, c: floor_ok(c) and near(PANTRY, x, y, "g"), "j"))),
      legend={"t": TILES, "j": paint("d6cfc0", "dots", "a3243a")})

# Treehouses in the canopy, rope bridges between them (they give way under
# you, then grow back) - and a long way down.
TREEHOUSE = [
    "########",
    "#P.s.o.s",
    "#.#s.b..",
    "#s.s.o.s",
    "#oobooob",
    "#s.s.o.s",
    "#.s..b..",
]
level("Treehouse", "treehouse", mirror(TREEHOUSE),
      paint=mirror_plain(where(TREEHOUSE, lambda x, y, c: floor_ok(c), "p")), legend={"p": PLANKS})

# An observatory under the stars: kick arrows round the telescope send a
# bomb circling, and the telescope itself (a launcher) shoots whatever
# falls in anywhere at all.
OBSERVATORY = [
    "########",
    "#1..s.s.",
    "#.#s#s#s",
    "#s.s.s.s",
    "#.#s#...",
    "#s.s.→→→",
    "#.s.s↑..",
]
OBSERVATORY_MAP = pinwheel(OBSERVATORY, "L")
level("Observatory", "observatory", OBSERVATORY_MAP,
      paint=layered(where(OBSERVATORY_MAP, lambda x, y, c: floor_ok(c) or c in "1234", "n"),
                    where(OBSERVATORY_MAP, lambda x, y, c: floor_ok(c) and max(abs(x - 7), abs(y - 7)) <= 2, "r")),
      legend={"n": paint("101633", "dots", "c8d0ff"), "r": RUNE})

# A bathhouse: wet tiles (ice) round the pools, and steam (daze) rising off
# them that leaves you not knowing which way is which.
BATHHOUSE = [
    "########",
    "#P.s.iis",
    "#.#s#ii#",
    "#s.s.s.s",
    "#.#oo#s.",
    "#s.ooz.s",
]
level("Bathhouse", "bathhouse", mirror(unmisted(BATHHOUSE)), mirror(mists(BATHHOUSE)),
      paint=mirror_plain(layered(where(BATHHOUSE, lambda x, y, c: floor_ok(c), "t"),
                                 where(BATHHOUSE, lambda x, y, c: floor_ok(c) and near(BATHHOUSE, x, y, "o"), "w"))),
      legend={"t": paint("e0eef2", "grid", "b8d4dc"), "w": SHALLOWS})

# The mail room: parcels (and bombs) ride the belts to the sorting machine
# in the middle, which sends them off to anywhere at all.
MAIL = [
    "########",
    "#P..s.s.",
    "#.#s#.#s",
    "#s>>>>v.",
    "#.#s#.v#",
    "#s.s.sv.",
    "#.s.s.>L",
]
level("Mail Room", "mail_room", mirror(MAIL),
      paint=mirror_plain(layered(where(MAIL, lambda x, y, c: floor_ok(c), "w"),
                                 where(MAIL, lambda x, y, c: floor_ok(c) and near(MAIL, x, y, "<>^vL"), "h"))),
      legend={"w": PLANKS, "h": HAZARD})

# A chemistry lab: gas vents in the fume cupboards, off until somebody
# presses a button - each press turns them all on, or off again.
CHEM = [
    "#######",
    "#P.s.s.",
    "#.#s#.#",
    "#s.u.sV",
    "#.#s#s#",
    "#s.s.s.",
    "#.#.#s#",
]
level("Chemistry Lab", "chemistry_lab", mirror(CHEM),
      paint=mirror_plain(layered(where(CHEM, lambda x, y, c: floor_ok(c), "t"),
                                 where(CHEM, lambda x, y, c: floor_ok(c) and near(CHEM, x, y, "V", 2), "h"))),
      legend={"t": paint("e8ecef", "grid", "c9d1d8"), "h": HAZARD},
      configs={"u": {"mode": "toggle"}, "V": {"channel": 1, "radius": 1.5, "interval": 2.5}})
