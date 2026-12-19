"""Sports and games: a stadium, a bowling alley, a rink, a chessboard, a
casino, a pool table, a racetrack, mini golf, a court, a dartboard."""

from level_kit import *  # noqa: F401,F403

# A football field, yard lines painted across it. The goalposts are
# launchers that lob only into the other team's end zone.
_GRID_TOP = [
    "#############",
    "#P.s.s..s.s.Q",
    "#..#.s#.s.#s.",
    "#s..s..s.s..s",
    "#.s.#s.s#.s.s",
    "#..s.s.s.s.s.",
    "#@s.s.#.s.#.s",
]
GRIDIRON = mirror_x(_GRID_TOP + _GRID_TOP[-2::-1])
_W = len(GRIDIRON[0])
level("Gridiron", "gridiron", GRIDIRON,
      paint=layered(where(GRIDIRON, lambda x, y, c: floor_ok(c) or c in "12345678", "t"),
                    where(GRIDIRON, lambda x, y, c: (floor_ok(c) or c in "12345678") and x in (4, 8, 12, 16, 20), "l"),
                    where(GRIDIRON, lambda x, y, c: (floor_ok(c) or c in "12345678") and x <= 3, "b"),
                    where(GRIDIRON, lambda x, y, c: (floor_ok(c) or c in "12345678") and x >= _W - 4, "r")),
      legend={"t": TURF, "l": TURF_LINE, "b": paint("2d5ea8"), "r": paint("b8322f")},
      zones=zone_rows(layered(where(GRIDIRON, lambda x, y, c: floor_ok(c) and x <= 3, "b"),
                              where(GRIDIRON, lambda x, y, c: floor_ok(c) and x >= _W - 4, "a"))))

# Lanes down the alley between gutters, an arrow at the foul line to send
# a bomb rolling - and the pins (crates) waiting at the far end.
level("Bowling Alley", "bowling_alley", rot180([
    "#########################",
    "#1..→...........ss.s.s.3#",
    "#.#oooooooooooooo.s.s.#.#",
    "#s..→...........s.s.s.ss#",
    "#s#.#.#.#.#.#.#.#s#.#.#s#",
]), paint=rot180_plain([
    ".........................",
    ".....wwwwwwwwwww.........",
    ".........................",
    ".....wwwwwwwwwww.........",
    ".........................",
]), legend={"w": PLANKS})

# All ice, the rink's lines painted on the floor (the only grip there is),
# the nets either end.
RINK = [
    "###########",
    "#P.iii.iiiQ",
    "#.#ii#.#ii.",
    "#s.is..sii.",
    "#.#ii#.#is.",
    "#..i.s.iii.",
]
level("Ice Rink", "ice_rink", mirror(RINK),
      paint=mirror_plain(layered(where(RINK, lambda x, y, c: floor_ok(c), "w"),
                                 where(RINK, lambda x, y, c: floor_ok(c) and x == 6, "b"),
                                 where(RINK, lambda x, y, c: floor_ok(c) and x == 10, "r"))),
      legend={"w": paint("dcedf5"), "b": paint("2e5cc8"), "r": paint("c43c3c")})

# A chessboard, light and dark squares - and four knights (pads) that leap
# you to another knight.
CHESS = [
    "#########",
    "#P.s.s..Q",
    "#.#.#s#.#",
    "#s.s.s.s.",
    "#.#s#.#s#",
    "#s.A.s.s.",
    "#.#s#.#.#",
    "#..s.s.s.",
    "#R..s.s..",
]
CHESSBOARD = mirror(CHESS)
_square = lambda x, y: (x // 2 + y // 2) % 2  # 2 x 2 squares: both colors show between the crates
level("Chessboard", "chessboard", CHESSBOARD,
      paint=layered(where(CHESSBOARD, lambda x, y, c: (floor_ok(c) or c in "12345678") and _square(x, y) == 0, "l"),
                    where(CHESSBOARD, lambda x, y, c: (floor_ok(c) or c in "12345678") and _square(x, y) == 1, "d")),
      legend={"l": CHECK_LIGHT, "d": CHECK_DARK})

# The roulette wheel (a belt loop) spins round the jackpot in the middle;
# slot machines (launchers) pay out anywhere on the carpet.
CASINO = [
    "##########",
    "#P..s.s..Q",
    "#.#s#.#.#.",
    "#s.s.L.s..",
    "#.#.#.....",
    "#s.s..ss.s",
    "#.#s#.s.s.",
    "#R.s.s.s.*",
]
CASINO_MAP = loop(mirror(CASINO), 6, 4, 12, 10)
level("Casino", "casino", CASINO_MAP,
      paint=layered(where(CASINO_MAP, lambda x, y, c: floor_ok(c) or c in "12345678", "c"),
                    where(CASINO_MAP, lambda x, y, c: floor_ok(c) and 7 <= x <= 11 and 5 <= y <= 9 and (x + y) % 2 == 0, "r"),
                    where(CASINO_MAP, lambda x, y, c: floor_ok(c) and 7 <= x <= 11 and 5 <= y <= 9 and (x + y) % 2 == 1, "k")),
      legend={"c": CARPET, "r": CANVAS_RED, "k": CANVAS_BLACK})

# A pool table: green felt, pockets (holes) at the corners and sides, and
# cushions (arrows) that turn any kicked bomb back into play.
POOL = [
    "############",
    "#P..s.s..s.Q",
    "#.o↓↓s↓↓↓↓.o",
    "#.→.s.s.s.s.",
    "#s→.s...s.s.",
    "#.→s.s.ss...",
    "#.→..s.s.s.s",
]
level("Pool Hall", "pool_hall", mirror(POOL),
      paint=mirror_plain(layered(where(POOL, lambda x, y, c: floor_ok(c), "w"),
                                 where(POOL, lambda x, y, c: floor_ok(c) and x >= 3 and y >= 3, "f"))),
      legend={"w": WOOD, "f": FELT})

# Mini golf: the cups (holes) flagged, sand traps (goo), a pond, and
# slopes (arrows) that send a bomb off down the fairway.
GOLF = [
    "#########",
    "#P..s.s.Q",
    "#.#s→s#.s",
    "#s.gg.o.s",
    "#.#gg#.↓.",
    "#...s.s.s",
    "#R..oo.s.",
]
level("Mini Golf", "mini_golf", mirror(GOLF),
      paint=mirror_plain(layered(where(GOLF, lambda x, y, c: floor_ok(c), "t"),
                                 where(GOLF, lambda x, y, c: (x, y) == (7, 3), "f"))),
      legend={"t": TURF, "f": with_icon(TURF, "exclamation", "e8463a")})

# A tennis court, the net down the middle (two gaps to slip through), the
# lines painted, crates for the ball machines at the back.
TENNIS = [
    "###########",
    "#P..s...s.#",
    "#.#s..s.#.#",
    "#s..s.s.s..",
    "#.#..s..#.#",
    "#s.s.s.s.s.",
]
level("Tennis Court", "tennis_court", mirror(TENNIS),
      paint=mirror_plain(layered(where(TENNIS, lambda x, y, c: floor_ok(c), "c"),
                                 where(TENNIS, lambda x, y, c: floor_ok(c) and (x in (3, 7) or y == 1), "l"))),
      legend={"c": COURT, "l": COURT_LINE})

# A dartboard: rings round the bull. A launcher in each corner lobs only
# onto the bull and the ring round it.
DART = [
    "########",
    "#1.s.s..",
    "#.Ls#.s.",
    "#s.s.s.s",
    "#.#.s.s.",
    "#s.s.s..",
    "#.s.s...",
]
DARTBOARD = pinwheel(DART, ".")
_ring = lambda x, y: max(abs(x - 7), abs(y - 7))
level("Dartboard", "dartboard", DARTBOARD,
      paint=layered(where(DARTBOARD, lambda x, y, c: (floor_ok(c) or c in "12345678") and _ring(x, y) % 2 == 0, "k"),
                    where(DARTBOARD, lambda x, y, c: (floor_ok(c) or c in "12345678") and _ring(x, y) % 2 == 1, "w"),
                    where(DARTBOARD, lambda x, y, c: floor_ok(c) and _ring(x, y) == 1, "g"),
                    where(DARTBOARD, lambda x, y, c: floor_ok(c) and _ring(x, y) == 0, "r")),
      legend={"k": CANVAS_BLACK, "w": paint("efe3c4"), "g": paint("2f8a4a"), "r": CANVAS_RED},
      zones=zone_rows(where(DARTBOARD, lambda x, y, c: floor_ok(c) and _ring(x, y) <= 2, "a")))

# The arena: a round floor of sand, gates (pads) either side of the middle,
# the crowd behind the walls.
COLOSSEUM = [
    "##########",
    "######...Q",
    "####P..s.s",
    "###..s.s..",
    "##.s.s.s.s",
    "##s.s#s.s.",
    "#..s.s.s.s",
    "#.s.s.s...",
    "#.s.s.s.s.",
    "#R.s.A.s.s",
]
level("Colosseum", "colosseum", mirror(COLOSSEUM),
      paint=mirror_plain(where(COLOSSEUM, lambda x, y, c: floor_ok(c), "s")), legend={"s": SAND})

# A Grand Prix circuit: a belt round the whole track with a fast lane
# (speed mist) inside it, the pits outside - and the infield, where the
# crates are, only reached across the racing line.
PRIX = [
    "#######################",
    "#P..s.s..s.s..s.s..s..Q",
    "#.#s#.#s#.#s#.#s#.#s#..",
    "#s.....................",
    "#.s.+++++++++++++++++++",
    "#s#.+.s.s.s.s.s.s.s.s.s",
    "#...+.#s#s#s#s#s#s#s#s.",
    "#s#.+s.s.ss.s.s.s.ss.s.",
    "#...+.#s#.#.#.#s#.#.#..",
    "#s#.+.s.s.s..s.s.s.s.s.",
    "#...+.#.#s#s#s#.#s#s#.s",
    "#.#.+s.s.s.s.s.s.s.s.s.",
    "#R..+.s.s.s..A.s.s.s.s.",
]
PRIX_MAP = loop(mirror(unmisted(PRIX)), 3, 3, 41, 21)
level("Grand Prix", "grand_prix", PRIX_MAP, mirror(mists(PRIX)),
      paint=layered(where(PRIX_MAP, lambda x, y, c: floor_ok(c) or c in "12345678", "a"),
                    where(PRIX_MAP, lambda x, y, c: floor_ok(c) and 5 <= x <= 39 and 5 <= y <= 19, "g"),
                    where(PRIX_MAP, lambda x, y, c: floor_ok(c) and x == 22 and y in (4, 20), "f")),
      legend={"a": ASPHALT, "g": GRASS, "f": FINISH}, extra_large=True)
