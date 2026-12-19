"""The city: blocks and streets, a highway, a parking lot, a roundabout,
rooftops, back alleys and the metro."""

from level_kit import *  # noqa: F401,F403

# City blocks (walls) on a street grid, abandoned cars (crates) in the
# streets, crosswalks at the junctions - and metro stations (pads) on the
# avenues.
DOWNTOWN = [
    "###########",
    "#P..s.....Q",
    "#.##.###.##",
    "#.##s###s##",
    "#s..s.s.B..",
    "#s##.###.##",
    "#.##.###s##",
    "#R..A..s...",
]
_street = lambda x, y, c: floor_ok(c)
_junction = lambda x, y, c: floor_ok(c) and x in (1, 4, 8) and y in (1, 4, 7)
level("Downtown", "downtown", mirror(DOWNTOWN),
      paint=mirror_plain(layered(where(DOWNTOWN, _street, "a"), where(DOWNTOWN, _junction, "x"))),
      legend={"a": ASPHALT, "x": CROSSWALK})

# Six lanes: traffic (belts) races east on one side and west on the other,
# a fast lane (speed mist) beside each. The median's crates are the only
# cover, and the sidewalks the only calm.
HIGHWAY = [
    "#########################",
    "#1.s.s.ss.s.5.s.ss.s.s.3#",
    "#.#s#.#.#s#.#.#s#.#.#s#.#",
    "#>>>>>>>>>>>>>>>>>>>>>>>#",
    "#.......................#",
    "#ssssss.ss.s.s.ss.ssssss#",
]
HIGHWAY_MIST = [
    ".........................",
    ".........................",
    ".........................",
    ".........................",
    ".+++++++++++++++++++++++.",
    ".........................",
]
level("Highway", "highway", rot180(HIGHWAY), rot180(HIGHWAY_MIST),
      paint=rot180_plain(layered(where(HIGHWAY, lambda x, y, c: y <= 2 and floor_ok(c), "c"),
                                 where(HIGHWAY, lambda x, y, c: y >= 4 and floor_ok(c), "l"))),
      legend={"c": CONCRETE, "l": LANE})

# Parked cars in painted bays, a curb down the middle of each double row,
# and the aisles between to run down.
LOT = [
    "#########",
    "#P......Q",
    "#.s.ss.s.",
    "#.#####.#",
    "#.ss.s.s.",
    "#........",
    "#R..ss.ss",
]
level("Parking Lot", "parking_lot", mirror(LOT),
      paint=mirror_plain(layered(where(LOT, lambda x, y, c: floor_ok(c), "a"),
                                 where(LOT, lambda x, y, c: y in (2, 4, 6) and x >= 2 and floor_ok(c), "p"))),
      legend={"a": ASPHALT, "p": PARKING})

# Four streets meet at a roundabout. Its arrows send any bomb kicked into
# it round and round the cannon in the middle - which fires anywhere.
ROUNDABOUT = [
    "########",
    "#1..s.s.",
    "#.#ss#.s",
    "#s.s.s.s",
    "#.#s#s#.",
    "#s.s.s..",
    "#.s.s.→→",
]
level("Roundabout", "roundabout", pinwheel(ROUNDABOUT, "L"),
      paint=pinwheel(layered(where(ROUNDABOUT, lambda x, y, c: floor_ok(c), "s"),
                             where(ROUNDABOUT, lambda x, y, c: (x >= 6 or y >= 5) and floor_ok(c), "a"),
                             where(ROUNDABOUT, lambda x, y, c: (x, y) in ((6, 3), (6, 4), (3, 6), (4, 6)), "x")),
                     ".", plain=True),
      legend={"s": CONCRETE, "a": ASPHALT, "x": CROSSWALK})

# Rooftops with sheer drops between them: a plank across here and there,
# and a stairwell pad down one roof and up another.
ROOFTOPS = [
    "##########",
    "#P.s.so..Q",
    "#.#s.so.#s",
    "#s.s.s..s.",
    "#ooo.oo.oo",
    "#..s.so.s.",
    "#R..A.o.s.",
]
level("Rooftops", "rooftops", mirror(ROOFTOPS),
      paint=mirror_plain(layered(where(ROOFTOPS, lambda x, y, c: floor_ok(c), "r"),
                                 where(ROOFTOPS, lambda x, y, c: floor_ok(c) and (x, y) in ((6, 3), (4, 4), (7, 4)), "p"))),
      legend={"r": GRAVEL, "p": PLANKS})

# Back alleys, narrow and dirty: puddles of goo, bins (crates), and only a
# few ways from one alley to the next.
ALLEYS = [
    "#######",
    "#P.s#.Q",
    "#.#s#s.",
    "#s..s..",
    "###.###",
    "#s.s.#s",
    "#.#.#s.",
    "#s.g..s",
    "##.####",
    "#.s.s.s",
    "#R.#g..",
]
level("Alleyways", "alleyways", mirror(ALLEYS),
      paint=mirror_plain(where(ALLEYS, lambda x, y, c: floor_ok(c), "a")), legend={"a": paint("3b3a3f", "bricks", "333237")}, turned=True)


def _row(*parts):
    return "".join(parts)


# The metro under the city: eastbound and westbound tunnels (belts), the
# trains' walkways beside them, stations with stairs up to the street - and
# pads between stations along the line. Extra large: eight start here.
SUBWAY = [
    "#" * 43,
    _row("#1..s.s..s.s.s..s.s..", "5", "..s.s..s.s.s..s.s..3#"),
    _row("#.#s#.#s#.#s#.#s#.#s", "#.#", "s#.#s#.#s#.#s#.#s#.#"),
    _row("#s.s..s.A.s.s..s..s.", "s.s", ".s..s..s.s.B.s..s.s#"),
    _row("#######.#########.##", "#.#", "##.#########.#######"),
    "#" + ">" * 41 + "#",
    _row("#.s..s.s..s..s.s..s.", "...", ".s..s..s.s..s..s.s.#"),
    _row("###.#######.#######.", "#.#", ".#######.#######.###"),
    _row("#s.s.s.C.s.s.s.s.s.s", "s.s", "s.s.s.s.s.s.D.s.s.s#"),
    _row("#.#s#.#s#.#.#s#.#s#.", "#.#", ".#s#.#.#s#.#s#.#s#.#"),
    _row("#7.s.s.s.s.s.s.s.s.s", ".s.", "s.s.s.s.s.s.s.s.s.8#"),
]
level("Subway", "subway", rot180(SUBWAY),
      paint=rot180_plain(layered(where(SUBWAY, lambda x, y, c: y <= 3 and floor_ok(c), "t"),
                                 where(SUBWAY, lambda x, y, c: y in (4, 6, 7) and floor_ok(c), "h"),
                                 where(SUBWAY, lambda x, y, c: y >= 8 and floor_ok(c), "c"))),
      legend={"t": TILES, "h": HAZARD, "c": CONCRETE}, extra_large=True)

# A metro map you can walk: four lines' stations (numbered on the floor),
# each pad going to the others on its line.
METRO = [
    "########",
    "#P..s..Q",
    "#.#s#A#.",
    "#s.s.s.s",
    "#.#B#.#.",
    "#s...s.s",
    "#.#s#.#C",
    "#s.s.s..",
    "#.#.#D#.",
    "#R.s....",
]
_numbers = {(5, 1): "1", (3, 5): "2", (7, 7): "3", (5, 9): "4"}
level("Metro", "metro", mirror(METRO),
      paint=mirror_plain(layered(where(METRO, lambda x, y, c: floor_ok(c), "t"),
                                 *[where(METRO, lambda x, y, c, p=p: (x, y) == p, n) for p, n in _numbers.items()])),
      legend={"t": TILES, "1": with_icon(TILES, "1", "ff9f1c"), "2": with_icon(TILES, "2", "2ec4f1"),
              "3": with_icon(TILES, "3", "ff4fa3"), "4": with_icon(TILES, "4", "7bd84a")}, turned=True)
