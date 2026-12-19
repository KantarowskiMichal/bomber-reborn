"""Science fiction: a space station, an orbital ring, a reactor, a circuit
board, a hangar, a teleporter lab, a neon grid, an asteroid field."""

from level_kit import *  # noqa: F401,F403

# Four modules round a hub, hull breaches (holes) open to space near the
# middle, and a pad either side of the hub to cross it.
STATION = [
    "###########",
    "#P..s#s.s.Q",
    "#.#s.#.s#.s",
    "#s.s...s.s.",
    "###.###.###",
    "#s.s.#.s.s.",
    "#.#s.#s#o#.",
    "#R.s.s.A.s.",
]
level("Space Station", "space_station", mirror(STATION),
      paint=mirror_plain(layered(where(STATION, lambda x, y, c: floor_ok(c), "m"),
                                 where(STATION, lambda x, y, c: floor_ok(c) and (x == 3 or y == 3 or x == 7), "g"),
                                 where(STATION, lambda x, y, c: floor_ok(c) and near(STATION, x, y, "o"), "h"))),
      legend={"m": METAL, "g": GRATE, "h": HAZARD})

# The reactor: a poison core, a coolant belt running round it, hazard
# stripes all the way in. Get a bomb onto the belt and it goes round and
# round past everyone.
REACTOR = [
    "########",
    "#P..s.s.",
    "#.#s#.#s",
    "#s.s.s.s",
    "#.#s#...",
    "#s.s..s.",
    "#.#s..xx",
    "#s.s.sxx",
]
REACTOR_MAP = loop(mirror(unmisted(REACTOR)), 4, 4, 10, 10)
level("Reactor", "reactor", REACTOR_MAP, mirror(mists(REACTOR)),
      paint=layered(where(REACTOR_MAP, lambda x, y, c: floor_ok(c) or c in "1234", "m"),
                    where(REACTOR_MAP, lambda x, y, c: floor_ok(c) and 5 <= x <= 9 and 5 <= y <= 9, "h")),
      legend={"m": METAL, "h": HAZARD})

# A circuit board: chips (wall blocks) with their pins (crates) round them,
# gold traces painted between, and vias (pads) through the board.
CIRCUIT_BOARD = [
    "############",
    "#P..s.s..s.Q",
    "#.###.s.###.",
    "#s###...###s",
    "#...s.s.s...",
    "#..A.s.s.s.s",
    "#.###.s.###.",
    "#R###...###.",
]
level("Circuit Board", "circuit_board", mirror(CIRCUIT_BOARD),
      paint=mirror_plain(layered(where(CIRCUIT_BOARD, lambda x, y, c: floor_ok(c), "g"),
                                 where(CIRCUIT_BOARD, lambda x, y, c: floor_ok(c) and (y in (1, 4) or x in (1, 5, 7)), "t"))),
      legend={"g": CIRCUIT, "t": TRACE})

# A hangar: ships parked (walls), and a crane (launcher) by each one that
# lobs cargo onto the landing pad diagonally across.
HANGAR = [
    "###########",
    "#P..s.s.s.Q",
    "#.##..s.##.",
    "#s##.@..##s",
    "#...s...s..",
    "#..s....s.s",
    "#R.s....s..",
]
_pad = lambda x, y, c: 5 <= x and 5 <= y and floor_ok(c) and c != "s"
level("Hangar", "hangar", mirror(HANGAR),
      paint=mirror_plain(layered(where(HANGAR, lambda x, y, c: floor_ok(c), "c"), where(HANGAR, _pad, "t"))),
      legend={"c": CONCRETE, "t": TARGET}, zones=mirror_zones(where(HANGAR, _pad, "o")))

# A teleporter lab: pads everywhere, four of each color - step on one and
# you're at another of its color, anywhere in the lab.
LAB = [
    "#######",
    "#P.s.A.",
    "#.#s#s#",
    "#s.B.s.",
    "#C#s#.#",
    "#s.s.D.",
    "#.s.s.s",
]
level("Teleport Lab", "teleport_lab", mirror(LAB),
      paint=mirror_plain(where(LAB, lambda x, y, c: floor_ok(c), "t")), legend={"t": TILES})

# Neon lights and fast lanes: speed mist runs the length of the grid, the
# floor glows pink and blue.
NEON_ROWS = [
    "#########",
    "#P..s.s.Q",
    "#.#s#.#.#",
    "#s+++++++",
    "#.#.#s#.#",
    "#s.s.s.s.",
]
level("Neon Grid", "neon_grid", mirror(unmisted(NEON_ROWS)), mirror(mists(NEON_ROWS)),
      paint=mirror_plain(layered(where(NEON_ROWS, lambda x, y, c: floor_ok(c), "p"),
                                 where(NEON_ROWS, lambda x, y, c: floor_ok(c) and y % 2 == 1, "b"))),
      legend={"p": NEON, "b": NEON_BLUE})


def _orbital(x, y):
    """A blade of the Orbital Ring (see pinwheel): the ring round the
    outside, the hull inside it, space (holes) - and a spoke to the hub."""
    d = max(abs(x - 17), abs(y - 17))
    if x == 0 or y == 0:
        return "#"
    if (x, y) == (1, 1):
        return "1"
    if (x, y) == (17, 1):
        return "5"  # (and, turned, 8 6 7: the middle of every side)
    if d >= 12:
        if x % 2 == 0 and y % 2 == 0:
            return "#"
        if x + y <= 4 or abs(x - 17) + abs(y - 1) <= 2:
            return "."
        return "s" if (x * 3 + y * 5) % 7 < 3 else "."
    if d >= 10:
        return "." if x in (16, 17) else "#"  # the hull, a door to the spoke
    if d <= 3:
        return "A" if (x, y) == (15, 15) else "."  # the hub
    return "." if x in (16, 17) else "o"  # the spoke over the void


ORBITAL = ["".join(_orbital(x, y) for x in range(18)) for y in range(17)]
ORBITAL_MAP = pinwheel(ORBITAL, "L")
level("Orbital Ring", "orbital_ring", ORBITAL_MAP,
      paint=layered(where(ORBITAL_MAP, lambda x, y, c: floor_ok(c) or c in "12345678", "m"),
                    where(ORBITAL_MAP, lambda x, y, c: floor_ok(c) and max(abs(x - 17), abs(y - 17)) < 10, "g")),
      legend={"m": METAL, "g": GRATE}, extra_large=True)

# Drifting rocks (walls, crates on them) in open space, black holes to
# steer round, and wormholes (pads) between the corners.
ASTEROIDS = [
    "#######################",
    "#P..s....s...s...s....Q",
    "#.....##s.....s.##s....",
    "#..s.#ss...o...#s#..s..",
    "#.s...##...........s...",
    "#...s.....s.##s..o.....",
    "#.o......s.#ss..s...s..",
    "#....s.....s##.....s...",
    "#.##s...A....s..s......",
    "#.#s...s...o.....##s...",
    "#..##.s....s..s.#ss...s",
    "#...s..##s.......##....",
    "#.s...#s.....s.......o.",
    "#..s...#..s..#s..s.....",
    "#.o..s....s.#ss#...s...",
    "#R....s.......#.....s..",
]
level("Asteroid Field", "asteroid_field", mirror(ASTEROIDS),
      paint=mirror_plain(layered(where(ASTEROIDS, lambda x, y, c: floor_ok(c), "k"),
                                 where(ASTEROIDS, lambda x, y, c: floor_ok(c) and near(ASTEROIDS, x, y, "o"), "r"))),
      legend={"k": paint("0d0f1c", "dots", "2a2f4a"), "r": paint("1a0f2c", "rings", "5a2d8a")}, extra_large=True)
