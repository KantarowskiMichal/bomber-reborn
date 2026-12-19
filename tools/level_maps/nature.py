"""Out in the wild: swamps and rivers, deserts and volcanoes, ice and
snow, a canyon, a meadow."""

from level_kit import *  # noqa: F401,F403

# Bog everywhere: sticky goo, deep holes in it, a poison haze hanging over
# the worst of it and swamp gas (it burns) bubbling up from the middle.
# Moss on the firm ground.
SWAMP = [
    "#########",
    "#P..s.g.Q",
    "#.#sggo#.",
    "#s.gg.s.s",
    "#.gg#.#gg",
    "#..s.gg.s",
    "#R.s.ggoo",
]
SWAMP_MIST = [
    ".........",
    ".........",
    "....xx...",
    "...xx....",
    ".........",
    ".....%%..",
    ".....%%..",
]
level("Swamp", "swamp", mirror(SWAMP), mirror(SWAMP_MIST),
      paint=mirror_plain(where(SWAMP, lambda x, y, c: floor_ok(c), "m")), legend={"m": MOSS})

# Slow channels wind through the bayou (holes - deep water), the banks
# muddy. The ferries (pads) cross them; goo shallows wade across.
BAYOU = [
    "#############",
    "#P..s.s.oo..Q",
    "#.#s#.#.oo#.#",
    "#s.s.s.ggs.s.",
    "#oooo.#oo.#.s",
    "#.s.g.ooos.A.",
    "#R.s.s.s.oo.s",
]
level("Bayou", "bayou", mirror(BAYOU),
      paint=mirror_plain(layered(where(BAYOU, lambda x, y, c: floor_ok(c), "m"),
                                 where(BAYOU, lambda x, y, c: floor_ok(c) and near(BAYOU, x, y, "o"), "w"))),
      legend={"m": MOSS, "w": SHALLOWS})

# Thick jungle: crates all over, paths through the undergrowth, and an
# overgrown ruin in the middle - its courtyard poisonous.
JUNGLE = [
    "##########",
    "#P.ss.ss.Q",
    "#.#ss#ss#.",
    "#ss.sss.ss",
    "#s#s#.#s#s",
    "#ss.ss.s.s",
    "#s#s#s####",
    "#ss.sss#s.",
    "#.#s.s.#..",
    "#R.ss.s..s",
]
JUNGLE_MIST = [".........." for _ in range(8)] + ["........xx", ".......xxx"]
level("Jungle", "jungle", mirror(JUNGLE), mirror(JUNGLE_MIST),
      paint=mirror_plain(layered(where(JUNGLE, lambda x, y, c: floor_ok(c), "g"),
                                 where(JUNGLE, lambda x, y, c: x >= 8 and y >= 7 and floor_ok(c), "k"))),
      legend={"g": GRASS, "k": STONE})

# A pool in the desert ringed by palms (pillars), the sand round it soft
# going (goo) - and a hot wind (speed mist) blowing past.
OASIS = [
    "########",
    "#P..s.s.",
    "#.#s.s#s",
    "#s.s+++.",
    "#.s.#ggg",
    "#s.s.goo",
]
level("Oasis", "oasis", mirror(unmisted(OASIS)), mirror(mists(OASIS)),
      paint=mirror_plain(layered(where(OASIS, lambda x, y, c: floor_ok(c), "s"),
                                 where(OASIS, lambda x, y, c: floor_ok(c) and near(OASIS, x, y, "g"), "w"))),
      legend={"s": SAND, "w": SHALLOWS})

# Endless dunes: wind (speed mist) sweeps along the troughs between them,
# and the crests are piled with crates.
DUNES = [
    "############",
    "#P..s.ss.s.Q",
    "#.#ssss.ss#.",
    "#++++++++++.",
    "#s.sss.sss.s",
    "#.ss.#sss.ss",
    "#R+++++++++.",
]
level("Dunes", "dunes", mirror(unmisted(DUNES)), mirror(mists(DUNES)),
      paint=mirror_plain(where(DUNES, lambda x, y, c: floor_ok(c), "d")), legend={"d": DUNE})

# The crater's rim is a ring of molten holes round the vent, a gap on each
# side to get in. The vent's a launcher that throws whatever falls in
# anywhere at all, and ash (poison) drifts in the crater.
VOLCANO = [
    "#########",
    "#P..s.s.Q",
    "#.#s#s#.#",
    "#s.s.s.s.",
    "#.#s.ooo.",
    "#s.s.o.x.",
    "#.#.so.s.",
    "#..s.o.x.",
    "#R.s....L",
]
level("Volcano", "volcano", mirror(unmisted(VOLCANO)), mirror(mists(VOLCANO)),
      paint=mirror_plain(layered(where(VOLCANO, lambda x, y, c: floor_ok(c), "c"),
                                 where(VOLCANO, lambda x, y, c: floor_ok(c) and near(VOLCANO, x, y, "o"), "l"))),
      legend={"c": SCORCH, "l": LAVA})

# Two snow forts across a frozen pond. Each fort has a catapult that lobs
# only into the other fort - and the pond between is slick.
SNOWBALL = [
    "##########",
    "#P..s..iiQ",
    "#.#.s.#iii",
    "#s.sss.iii",
    "#.s...s.ii",
    "#@.s.s..ii",
    "#.s...s.ii",
    "#s.sss.iii",
    "#.#.s.#iii",
    "#P..s..iiQ",
    "##########",
]
_fort = lambda x, y, c: 1 <= x <= 6 and floor_ok(c)
level("Snowball Fight", "snowball_fight", mirror_x(SNOWBALL),
      paint=mirror_x_plain(where(SNOWBALL, _fort, "s")), legend={"s": SNOW},
      zones=mirror_x_zones(where(SNOWBALL, _fort, "o")))

# A river down the middle: an old bridge across (it gives way under you,
# then grows back), a ford (goo) to wade, and a ferry (pads) - the banks
# wet, the fields green.
RIVER = [
    "############",
    "#P..s.s.s.oo",
    "#.#s#.#s#.oo",
    "#s.s.s.s..gg",
    "#.#s#s#.#.oo",
    "#s.s.s.s.soo",
    "#.s.s.A.s.bb",
]
level("River Crossing", "river_crossing", mirror(RIVER),
      paint=mirror_plain(layered(where(RIVER, lambda x, y, c: floor_ok(c), "g"),
                                 where(RIVER, lambda x, y, c: floor_ok(c) and near(RIVER, x, y, "og"), "w"),
                                 where(RIVER, lambda x, y, c: y == 6 and x >= 9 and floor_ok(c), "p"))),
      legend={"g": GRASS, "w": SHALLOWS, "p": PLANKS})

# The river rushes down the middle (belts) into the plunge pool - wade
# across quick, or go over the edge with it.
WATERFALL = [
    "######",
    "#P.s.v",
    "#.#s.v",
    "#s.s#v",
    "#.s..v",
    "#s#s.v",
    "#.s.sv",
    "#s#..v",
    "#.s.sv",
    "#.#s.v",
    "#R.s.v",
    "#.#.sv",
    "#.s.sv",
    "#s#s.v",
    "#.s..v",
    "#s#s.v",
    "#..s.v",
    "#s#.oo",
    "#.s.oo",
    "#P..s.",
    "######",
]
level("Waterfall", "waterfall", mirror_x(WATERFALL),
      paint=mirror_x_plain(layered(where(WATERFALL, lambda x, y, c: floor_ok(c), "r"),
                                   where(WATERFALL, lambda x, y, c: floor_ok(c) and near(WATERFALL, x, y, "vo"), "w"))),
      legend={"r": GRAVEL, "w": SHALLOWS}, turned=True)

# A long, narrow canyon, chasms in its floor. The arrows at either end
# send a kicked bomb the whole length of it.
level("Canyon", "canyon", rot180([
    "#########################",
    "#1.s.s.ss.oo.oo.ss.s.s.3#",
    "#.#s.#s.s.s.s.s.s.s#.s#.#",
    "#s.s.ss.#s.s.s.#.ss.s.s.#",
    "#..→s.s..s..s..s.s..s←..#",
]), paint=rot180_plain(where([
    "#########################",
    "#1.s.s.ss.oo.oo.ss.s.s.3#",
    "#.#s.#s.s.s.s.s.s.s#.s#.#",
    "#s.s.ss.#s.s.s.#.ss.s.s.#",
    "#..→s.s..s..s..s.s..s←..#",
], lambda x, y, c: floor_ok(c) or c in "123", "s")), legend={"s": paint("b5653a", "lines", "a0552e")})

# A meadow in bloom: the classic grid on grass, flowers here and there.
MEADOW = [
    "########",
    "#P..s.s.",
    "#.#s#.#s",
    "#s.s.s.s",
    "#.#.#s#.",
    "#s.s.s.s",
    "#.s.s...",
]
level("Meadow", "meadow", mirror(MEADOW),
      paint=mirror_plain(layered(where(MEADOW, lambda x, y, c: floor_ok(c), "g"),
                                 where(MEADOW, lambda x, y, c: (x, y) in ((3, 4), (2, 6)), "f"),
                                 where(MEADOW, lambda x, y, c: (x, y) in ((7, 4), (5, 1)), "y"))),
      legend={"g": GRASS, "f": with_icon(GRASS, "heart", "ff7fb0"), "y": with_icon(GRASS, "star", "ffd84a")})

# A ring of lava round an island. The island's launchers shell the rim
# round it, each its own quarter; a bridge and a pad lead over.
CALDERA = [
    "###################",
    "#P..s.s..s.s..s.s.Q",
    "#.#s#.#s#.#s#.#s#..",
    "#s.s.s..s.s..s.s.s.",
    "#.#s#.#ooooooooooo.",
    "#s.s.s.ooooooooooo.",
    "#.#.#s.ooooooooooo.",
    "#s.A.s.ooooooooooo.",
    "#.#s#.#oooo.s.s.s.s",
    "#s.s.s.oooos.s..s.s",
    "#.#s#.#oooo.#@#.#s.",
    "#s.s.s.oooos..s.A.s",
    "#.#.#s#oooo.#s#.#..",
    "#..s.s.oooo.s.s.s.s",
    "#R.s.s......s.s.s..",
]
_rim = lambda x, y, c: (x <= 6 or y <= 3) and floor_ok(c)
level("Caldera", "caldera", mirror(CALDERA),
      paint=mirror_plain(layered(where(CALDERA, _rim, "c"),
                                 where(CALDERA, lambda x, y, c: x >= 11 and y >= 8 and floor_ok(c), "k"),
                                 where(CALDERA, lambda x, y, c: floor_ok(c) and near(CALDERA, x, y, "o")
                                       and (x <= 6 or y <= 3 or (x >= 11 and y >= 8)), "l"),
                                 where(CALDERA, lambda x, y, c: floor_ok(c) and ((y == 14 and 7 <= x <= 10)
                                                                                  or (x == 18 and 4 <= y <= 7)), "k"))),
      legend={"c": SCORCH, "k": STONE, "l": LAVA},
      zones=mirror_zones(where(CALDERA, _rim, "h")), extra_large=True)

# A frozen lake, fishing holes cut in it and huts out on the ice (a crate
# in each). Snowy banks all round.
FROZEN = [
    "####################",
    "#P..s.s..s..s.s..s.Q",
    "#.#s#.#s#.#s#.#s#.#.",
    "#s.s.s.s..s..s.s.s.s",
    "#.#s#.#.#s#.#s#.#.#.",
    "#s.s..iiiiiiiiiiiiii",
    "#.#s.iiiiioiiiiiiiii",
    "#s.s.ii###iiiiiioiii",
    "#.#..ii#s.iiiiiiiiii",
    "#s.s.ii###iiioiiiiii",
    "#.#s.iiiiiiiiii###ii",
    "#s.s.iiiioiiiii#s.ii",
    "#.#..iiiiiiiiii###ii",
    "#R.s.iiiiiiiiiiiiiio",
]
level("Frozen Lake", "frozen_lake", mirror(FROZEN),
      paint=mirror_plain(where(FROZEN, lambda x, y, c: floor_ok(c), "s")), legend={"s": SNOW},
      extra_large=True)
