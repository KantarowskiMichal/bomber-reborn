"""The first built-in levels (Classic and Open Arena are hand-made files)."""

from level_kit import *  # noqa: F401,F403



# A frozen garden: snow round the edges, the pond in the middle frozen
# solid - break out onto the ice and slide. Flowers under the frost.
FROST = [
    "#######",
    "#P.ssss",
    "#.#s#ss",
    "#ss.iii",
    "#s#i#ii",
    "#ssiiii",
]
level("Frost Garden", "frost_garden", mirror(FROST),
      paint=mirror_plain(layered(where(FROST, lambda x, y, c: floor_ok(c), "s"),
                                 where(FROST, lambda x, y, c: (x, y) == (3, 3), "f"))),
      legend={"s": SNOW, "f": with_icon(SNOW, "heart", "9fd8ff")})

# A belt runs round the middle - bombs dropped on it ride round and round.
level("Carousel", "carousel", loop(mirror([
    "#######",
    "#P.ssss",
    "#.#s#s#",
    "#ss....",
    "#s#.#s#",
    "#ss.sss",
]), 3, 3, 9, 7))

# Holes all over a dirt lot, each one ringed with warning stripes: a
# careless step (or a kicked bomb) and it's gone.
SINKHOLES = [
    "#######",
    "#P.ss.s",
    "#.#o#s#",
    "#ss.sso",
    "#o#s#.#",
    "#ss.oss",
]
level("Sinkholes", "sinkholes", mirror(SINKHOLES),
      paint=mirror_plain(layered(where(SINKHOLES, lambda x, y, c: floor_ok(c), "d"),
                                 where(SINKHOLES, lambda x, y, c: floor_ok(c) and near(SINKHOLES, x, y, "o"), "h"))),
      legend={"d": DIRT, "h": HAZARD})

# A city crossroads: fast lanes (speed mist) down the avenues, crosswalks
# where they meet, blocks of crates on the corners.
CROSSROADS = [
    "#######",
    "#P.sss+",
    "#.#s#s+",
    "#ssssss",
    "#s#s#s+",
    "#++s+++",
]
level("Crossroads", "crossroads", mirror(unmisted(CROSSROADS)), mirror(mists(CROSSROADS)),
      paint=mirror_plain(layered(where(CROSSROADS, lambda x, y, c: floor_ok(c), "k"),
                                 where(CROSSROADS, lambda x, y, c: x == 6 or y == 5, "a"),
                                 where(CROSSROADS, lambda x, y, c: x == 6 and y == 5, "w"))),
      legend={"k": CONCRETE, "a": ASPHALT, "w": CROSSWALK})

# A castle on an island in a moat, four drawbridges in (they come and
# go), a sandy shore all round.
MOAT = [
    "#######",
    "#P.ssss",
    "#.#ooot",
    "#ssos.s",
    "#s#o#s.",
    "#sst.s.",
]
level("Moat", "moat", mirror(MOAT),
      paint=mirror_plain(layered(where(MOAT, lambda x, y, c: floor_ok(c), "s"),
                                 where(MOAT, lambda x, y, c: floor_ok(c) and x >= 4 and y >= 3, "k"),
                                 where(MOAT, lambda x, y, c: floor_ok(c) and (x, y) in ((6, 2), (3, 5)), "p"))),
      legend={"s": SAND, "k": STONE, "p": PLANKS})

# Two belts run the length of the arena in opposite directions.
level("Assembly Line", "assembly_line", [
    "#############",
    "#1.sssssss.3#",
    "#.#s#s#s#s#.#",
    "#s>>>>>>>>>s#",
    "#s#s#s#s#s#s#",
    "#ss.sssss.ss#",
    "#s#s#s#s#s#s#",
    "#s<<<<<<<<<s#",
    "#.#s#s#s#s#.#",
    "#4.sssssss.2#",
    "#############",
])

# A walled keep with a gate on each side and a catapult in the middle of
# it, which lobs only out over the walls onto the fields round the keep.
FORTRESS = [
    "#######",
    "#P.ssss",
    "#.#s#ss",
    "#ss###.",
    "#s##ss.",
    "#ss.ssL",
]
_keep = lambda x, y: x >= 4 and y >= 4
level("Fortress", "fortress", mirror(FORTRESS),
      paint=mirror_plain(layered(where(FORTRESS, lambda x, y, c: floor_ok(c), "g"),
                                 where(FORTRESS, lambda x, y, c: floor_ok(c) and _keep(x, y), "k"))),
      legend={"g": GRASS, "k": STONE},
      zones=zone_rows(mirror_plain(where(FORTRESS, lambda x, y, c: floor_ok(c) and not _keep(x, y), "a"))))

# A bit of everything: a warp field in the middle, teleporter pairs across
# the sides, kick arrows, and goo with a haze over it that turns you round.
level("Funhouse", "funhouse", [
    "#############",
    "#1.ssgggss.3#",
    "#.#s#ggg#s#.#",
    "#ss→.sss.←ss#",
    "#A#s#www#s#B#",
    "#sss.www.sss#",
    "#B#s#www#s#A#",
    "#ss→.sss.←ss#",
    "#.#s#ggg#s#.#",
    "#4.ssgggss.2#",
    "#############",
], [
    ".............",
    ".....zzz.....",
    ".....zzz.....",
    ".............",
    ".............",
    ".............",
    ".............",
    ".............",
    ".....zzz.....",
    ".....zzz.....",
    ".............",
])

# --- For up to 8 players (17 x 13) ----------------------------------------------

# The classic grid, big enough for eight.
level("Grand Arena", "grand_arena", mirror([
    "#########",
    "#P.ssss.Q",
    "#.#s#s#.#",
    "#ssssssss",
    "#s#s#s#s#",
    "#.sssssss",
    "#R.ssssss",
]))

# A big belt loop round a plaza of ice; crates in every corner.
level("Grand Carousel", "grand_carousel", loop(mirror([
    "#########",
    "#P.ssss.Q",
    "#.#s#s#.#",
    "#sss....s",
    "#s#.#iiii",
    "#.s.siiii",
    "#R..siiii",
]), 3, 3, 13, 9))

# An island ringed by water with a bridge on each side, sandy shores, the
# shallows round the island - eight can start here.
ARCHIPELAGO = [
    "#########",
    "#P.ssss.Q",
    "#.#s#s#.#",
    "#sssoooo.",
    "#s#so.ss.",
    "#.sso.#s.",
    "#R.s.s.s.",
]
level("Archipelago", "archipelago", mirror(ARCHIPELAGO),
      paint=mirror_plain(layered(where(ARCHIPELAGO, lambda x, y, c: floor_ok(c), "s"),
                                 where(ARCHIPELAGO, lambda x, y, c: floor_ok(c) and near(ARCHIPELAGO, x, y, "o"), "w"),
                                 where(ARCHIPELAGO, lambda x, y, c: floor_ok(c) and x >= 5 and y >= 4, "g"))),
      legend={"s": SAND, "w": SHALLOWS, "g": GRASS})


# A glacier, rifts (holes) cracked open in it: snow to stand on, ice to
# slide on, and the crack lines painted in. Slide too far and you're gone.
GLACIER = [
    "#########",
    "#P.ssss.Q",
    "#.#s#is#.",
    "#ssiiioss",
    "#s#i#o#s#",
    "#.siios.s",
    "#R.sisss.",
]
level("Glacier Rift", "glacier_rift", mirror(GLACIER),
      paint=mirror_plain(layered(where(GLACIER, lambda x, y, c: floor_ok(c), "s"),
                                 where(GLACIER, lambda x, y, c: floor_ok(c) and near(GLACIER, x, y, "o"), "l"))),
      legend={"s": SNOW, "l": ICE_LINE})


# --- Gimmick maps, all shapes and sizes -------------------------------------------

# Kick a bomb and watch it go: arrows turn it as it slides, round and round
# the roundabout in each corner, or down a rail into the launcher in the
# middle - which lobs it anywhere.
level("Pinball", "pinball", mirror([
    "########",
    "#P.ssss.",
    "#.#s#s#s",
    "#ss→→↓s↓",
    "#s#↑#↓#s",
    "#ss↑←←s.",
    "#.ss.→.L",
]))

# Four rooms walled off from each other (crates in the doorways). The red
# pads hop you on round the rooms one way, the blue ones the other way.
level("Switchboard", "switchboard", [
    "###############",
    "#1.ssss#ssss.3#",
    "#.#sAss#ssAs#.#",
    "#ss.s#sss#s.ss#",
    "#s#s.s.#.s.sBs#",
    "#sBs.ss#ss.sss#",
    "###s#######s###",
    "#sss.ss#ss.sBs#",
    "#sBs.s.#.s.s#s#",
    "#ss.s#sss#s.ss#",
    "#.#sAss#ssAs#.#",
    "#4.ssss#ssss.2#",
    "###############",
])

# Two banks with a chasm between: one slow goo bridge across, pads that
# take you over (each to the next one round), and launchers to shell the
# other side.
level("Trench", "trench", mirror([
    "###########",
    "#P.ssss.Aoo",
    "#.#s#s#s.oo",
    "#ss.ss.sLoo",
    "#s#s#.#s.oo",
    "#ss.ss.sggg",
]))

# A racetrack: a belt lane round an ice lane round a pit. Out in the middle
# of the pit is a little island with a launcher on it - only the pads at
# the top and bottom of the track get you there.
level("Speedway", "speedway", loop([
    "###################",
    "#1.sss.ssAss.sss.3#",
    "#.#s#s#s#.#s#s#s#.#",
    "#ss.............ss#",
    "#s#.iiiiiiiiiii.#s#",
    "#ss.ioooooooooi.ss#",
    "#.s.ioooALBoooi.s.#",
    "#ss.ioooooooooi.ss#",
    "#s#.iiiiiiiiiii.#s#",
    "#ss.............ss#",
    "#.#s#s#s#.#s#s#s#.#",
    "#4.sss.ssBss.sss.2#",
    "###################",
], 3, 3, 15, 9))

# Four arms and a warp field where they meet: walk in and you're out the
# far side. The pads at the arms' ends go on round to the next arm.
level("Compass", "compass", spin([
    "#################",
    "######1.s.5######",
    "######.#s#.######",
    "######ssAss######",
    "######s#s#s######",
    "######s.s.s######",
    "#?????.s.s.?????#",
    "#?????swwws?????#",
    "#?????.www.?????#",
    "#?????swwws?????#",
    "#?????.s.s.?????#",
    "######?????######",
    "######?????######",
    "######?????######",
    "######?????######",
    "######?????######",
    "#################",
]))

# Small and sticky: a goo pit round a launcher, and no room to run.
level("Tar Pit", "tar_pit", mirror([
    "######",
    "#P.ss.",
    "#.#s#g",
    "#ssggg",
    "#s.ggL",
]))

# Two chambers joined by a narrow neck: a belt down one side, a belt up the
# other, a warp down the middle - and a pad in each chamber to the other.
level("Hourglass", "hourglass", rot180([
    "#############",
    "#1.sssssss.3#",
    "#.#s#s#s#s#.#",
    "#sss.sAs.sss#",
    "#s#s#s#s#s#s#",
    "#ss.ssgss.ss#",
    "##ss.v.^.ss##",
    "#####vw^#####",
    "#####vw^#####",
]), turned=True)

# Two warp bands fold the arena: step into one and you're straight out the
# far side. Arrows either side of a band bat a bomb back and forth across
# it until it goes off.
level("Fold", "fold", mirror([
    "###########",
    "#P.sswwwss.",
    "#.#s.www.#s",
    "#ss→.www←s.",
    "#s#s.www.#s",
    "#ss.swwwss.",
]))


# --- Layered maps -----------------------------------------------------------------

# A poison cloud hangs over the crates in the middle - dig in quick, get out
# before it gets you. Speed mist blows along the edges, and some of the
# crates round the cloud stand on ice.
level("Miasma", "miasma", mirror([
    "########",
    "#P.ssss.",
    "#.#s#s#s",
    "#ss.ss.s",
    "#s#s#.#s",
    "#sss.ss.",
    "#.s.s.s.",
]), mirror([
    "........",
    "...++++.",
    "........",
    "........",
    ".....xxx",
    "....xxxx",
    "....xxxx",
]), mirror([
    "........",
    "........",
    "........",
    "....ii..",
    "........",
    ".iii....",
    "........",
]))


# --- Extra large: far bigger than the screen ---------------------------------------
# The camera follows each player (LevelData.extra_large) - so these are only
# played when every player has a machine of their own. Drawn by field():
# too big to draw by hand.

# The classic grid, stretched far past the screen: hunt each other down.
level("Expanse", "expanse", mirror(field(21, 16, lambda x, y: (x * 7 + y * 13) % 10 < 7)), extra_large=True)


def _frontier(x, y):
    # A lake round an island in the middle (bridges across it on the middle
    # lines), an icy field in each quarter, and a teleporter pad in each
    # quarter - all four go to each other.
    cx, cy = 22, 16
    ring = max(abs(x - cx), abs(y - cy) * 1.25)
    if (x == cx or y == cy) and 5 <= ring < 8:
        return "."  # a bridge, and a way onto it
    if 5 <= ring < 7:
        return "o"
    if ring < 5:
        return "#" if (x, y) in ((cx - 2, cy - 2),) else None
    if 12 <= x <= 16 and 4 <= y <= 8:
        return "i"
    if (x, y) == (8, 9):
        return "A"
    return None


# Wide open country: a lake round an island in the middle, icy fields, and
# pads that take you to the other side.
level("Frontier", "frontier", mirror(field(23, 17, lambda x, y: (x * 5 + y * 11) % 9 < 5, _frontier)),
      extra_large=True)
