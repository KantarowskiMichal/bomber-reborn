"""Quarries and mines: crates packed into pits and seams, launchers that
lob bombs only into them (their landing zones painted on the floor)."""

from level_kit import *  # noqa: F401,F403

# The pit in the middle is packed with crates on dirt, a hazard-striped rim
# round it. The four launchers up on the edges lob only into the pit -
# shelling the dig from afar, or keeping whoever's down there busy.
level("Quarry", "quarry", mirror([
    "########",
    "#P.s.L.s",
    "#.#s#.#.",
    "#s......",
    "#.#.ssss",
    "#s..ssss",
    "#.#.sss.",
]), paint=mirror_plain([
    "........",
    "........",
    "........",
    "...hhhhh",
    "...hdddd",
    "...hdddd",
    "...hdddd",
]), legend={"h": HAZARD, "d": DIRT}, zones=mirror_zones([
    "........",
    "........",
    "........",
    "........",
    "....aaaa",
    "....aaaa",
    "....aaaa",
]))

# A long seam of crates runs the width of the mine, two shafts sunk in it.
# Eight launchers along the top and bottom galleries drop bombs onto the
# seam; the galleries themselves stay clear of falling bombs.
level("Strip Mine", "strip_mine", mirror([
    "#############",
    "#P..s.L..s.L.",
    "#.#.#.#.#.#.#",
    "#s.s.s..s.s..",
    "#.#ssssssssss",
    "#..sssosssss.",
]), paint=mirror_plain([
    ".............",
    ".............",
    ".............",
    "...rrrrrrrrrr",
    "...dddddddddd",
    "...ddd.dddddd",
]), legend={"r": GRAVEL, "d": DIRT}, zones=mirror_zones([
    ".............",
    ".............",
    ".............",
    ".............",
    "...aaaaaaaaaa",
    "...aaa.aaaaaa",
]))

# Down the mine: galleries one under another, an elevator belt carrying you
# up the middle, open shafts to fall down. The launcher on the left fills
# the top gallery with bombs, the one on the right the bottom gallery.
level("Mine Shaft", "mine_shaft", [
    "###########",
    "#1.ss.ss.3#",
    "#.#s#^#s#.#",
    "#ss.s^s.ss#",
    "#s#.#^#.#s#",
    "#ss.s^s.ss#",
    "###.#^#.###",
    "#sss.^.sss#",
    "#s#s#^#s#s#",
    "#oo.s^s.oo#",
    "#s#.#^#.#s#",
    "#L.ss^ss.M#",
    "#s#.#^#.#s#",
    "#oo.s^s.oo#",
    "#s#s#^#s#s#",
    "#sss.^.sss#",
    "###.#^#.###",
    "#ss.s^s.ss#",
    "#s#.#^#.#s#",
    "#ss.s^s.ss#",
    "#.#s#^#s#.#",
    "#4.ss^ss.2#",
    "###########",
], paint=[
    "...........",
    ".....r.....",
    "...........",
    ".dd.d.d.dd.",
    ".d.......d.",
    ".dd.d.d.dd.",
    "...........",
    "...........",
    "...........",
    "...h...h...",
    "...........",
    "..h.....h..",
    "...........",
    "...h...h...",
    "...........",
    "...........",
    "...........",
    ".dd.d.d.dd.",
    ".d.......d.",
    ".dd.d.d.dd.",
    "...........",
    "...........",
    "...........",
], legend={"d": DIRT, "h": HAZARD, "r": with_icon(GRAVEL, "arrow_up", "f2c12e")}, zones=zone_rows([
    "...........",
    ".aaaa.aaaa.",
    ".a.a...a.a.",
    ".aaaa.aaaa.",
    ".a.a...a.a.",
    ".aaaa.aaaa.",
    "...........",
    "...........",
    "...........",
    "...........",
    "...........",
    "...........",
    "...........",
    "...........",
    "...........",
    "...........",
    "...........",
    ".bbbb.bbbb.",
    ".b.b...b.b.",
    ".bbbb.bbbb.",
    ".b.b...b.b.",
    ".bbbb.bbbb.",
    "...........",
]), turned=True)

# Mud everywhere - sticky pools with sinkholes in them - and a rock
# crusher in the middle that flings any bomb dropped in it anywhere at all.
level("Gravel Pit", "gravel_pit", mirror([
    "#########",
    "#P..s.s.Q",
    "#.#s#s#.#",
    "#ssggg.s.",
    "#s#ggo#s#",
    "#.sgg.ss.",
    "#R.s.s.sL",
]), paint=mirror_plain([
    ".........",
    "...rr.rrr",
    ".r.r.r.r.",
    ".rr...rrr",
    ".r.....r.",
    ".rr..rrr.",
    ".rrrrrrr.",
]), legend={"r": GRAVEL})

# A vast open-cast mine, terraced down to a flooded pit. Launchers up on
# the rim lob onto the terrace below them, the terrace's own launchers into
# the pit; ramps lead down - and nobody wants to be at the bottom.
OPEN_PIT = [
    "#####################",
    "#P..s.s..L..s.s..s..Q",
    "#.#s#.#s#.#s#.#s#.#..",
    "#s.s.s..s..s..s.s.s.s",
    "#.#.s######.#########",
    "#s.s.#..s..s...s..s..",
    "#.#s.#.#.#.#.#.#.#.#.",
    "#..s.#.s..s.M.s..s..s",
    "#.#s.#.s.s######.####",
    "#L.s.#..s.#.s..s..s..",
    "#.#s.#.#..#s.s.s..s..",
    "#..s...s...s.oooo.s.s",
    "#.#s.#.#.s#.s.oooo...",
    "#s.s.#.s..#s..oooo.s.",
    "#R.s.#.#.s#.s.s..s.s.",
]
_terrace = lambda x, y, c: x >= 6 and y >= 5 and not (x >= 11 and y >= 9) and floor_ok(c)
_pit = lambda x, y, c: x >= 11 and y >= 9 and floor_ok(c)
level("Open Pit", "open_pit", mirror(OPEN_PIT),
      paint=mirror_plain(layered(where(OPEN_PIT, _terrace, "r"), where(OPEN_PIT, _pit, "d"),
                                 where(OPEN_PIT, lambda x, y, c: _pit(x, y, c) and near(OPEN_PIT, x, y, "o"), "h"))),
      legend={"r": GRAVEL, "d": DIRT, "h": HAZARD},
      zones=mirror_zones(layered(where(OPEN_PIT, _terrace, "a"), where(OPEN_PIT, _pit, "b"))),
      extra_large=True)
