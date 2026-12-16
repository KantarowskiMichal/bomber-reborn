"""Industry: belts that feed machines, presses that fire, molten pits -
painted metal, concrete and hazard stripes."""

from level_kit import *  # noqa: F401,F403

# Feeder belts carry bombs into the presses (launchers), and each press
# fires into the quarter diagonally across. Drop a bomb on a belt and walk
# away - it's someone else's problem.
FACTORY = [
    "##########",
    "#P..s.s.s.",
    "#.#s#s#.#.",
    "#s>>>>@.s.",
    "#.#.#.#s#s",
    "#s.s.s.s.s",
    "#.ss.s.s..",
]
level("Factory Floor", "factory_floor", mirror(FACTORY),
      paint=mirror_plain(layered(where(FACTORY, lambda x, y, c: floor_ok(c), "m"),
                                 where(FACTORY, lambda x, y, c: floor_ok(c) and near(FACTORY, x, y, "@>"), "h"))),
      legend={"m": METAL, "h": HAZARD},
      zones=mirror_zones(where(FACTORY, lambda x, y, c: y >= 4 and floor_ok(c), "o")))

# Pools of molten metal in every corner, scorched floor. Belts down the
# middle lines pour into the crucible at the center, which flings bombs
# anywhere at all.
FOUNDRY = [
    "########",
    "#P..s.s.",
    "#.#s#.#s",
    "#s.oo.s.",
    "#.#oo#.s",
    "#s..s.sv",
    "#.#s#.#v",
    "#s.s.>>L",
]
level("Foundry", "foundry", mirror(FOUNDRY),
      paint=mirror_plain(layered(where(FOUNDRY, lambda x, y, c: floor_ok(c), "c"),
                                 where(FOUNDRY, lambda x, y, c: floor_ok(c) and near(FOUNDRY, x, y, "o"), "l"))),
      legend={"c": SCORCH, "l": LAVA})

# Everything on the belts goes to the shredders - bombs, and anyone who
# doesn't step off in time.
RECYCLING = [
    "###########",
    "#P..s.s.s..",
    "#.#s#.#s#.#",
    "#s.s>>>>>oo",
    "#.#s#.#.#s#",
    "#ss.s.s.s.s",
    "#.s.s.ss.s.",
]
level("Recycling Plant", "recycling_plant", mirror(RECYCLING),
      paint=mirror_plain(layered(where(RECYCLING, lambda x, y, c: floor_ok(c), "c"),
                                 where(RECYCLING, lambda x, y, c: floor_ok(c) and near(RECYCLING, x, y, "o>"), "h"))),
      legend={"c": CONCRETE, "h": HAZARD})

# Long shelving (walls) with crates stacked along the aisles, a forklift
# belt down the main aisle each way into the loader in the middle, which
# flings what it gets anywhere.
WAREHOUSE = [
    "############",
    "#P..s.s.s.s.",
    "#.########.#",
    "#s.s.ss.s.s.",
    "#.###.####.#",
    "#ss.s.s.ss.s",
    "#.########.#",
    "#>>>>>>>>>>v",
    "#.s.s.ss.s.L",
]
level("Warehouse", "warehouse", mirror(WAREHOUSE),
      paint=mirror_plain(layered(where(WAREHOUSE, lambda x, y, c: floor_ok(c), "c"),
                                 where(WAREHOUSE, lambda x, y, c: floor_ok(c) and near(WAREHOUSE, x, y, "L", 2), "h"))),
      legend={"c": CONCRETE, "h": HAZARD})

# Trucks backed up to the dock, crates in their trailers. Freight rides
# the belt across the dock into the loader at the end, which lobs it back
# into the trailers. Pads link the bays top and bottom.
DOCK = [
    "#################",
    "#P.s#sss#sss#s.P#",
    "#.#.#sss#sss#.#.#",
    "#s.s#s.s#s.s#s.s#",
    "#.s..A.....B..s.#",
    "#s>>>>>>>>>>>>>L#",
]
_trailer = lambda x, y, c: 1 <= y <= 3 and (5 <= x <= 7 or 9 <= x <= 11) and floor_ok(c)
level("Loading Dock", "loading_dock", mirror_y(DOCK),
      paint=mirror_y_plain(layered(where(DOCK, lambda x, y, c: floor_ok(c), "c"),
                                   where(DOCK, _trailer, "t"),
                                   where(DOCK, lambda x, y, c: floor_ok(c) and near(DOCK, x, y, "L"), "h"))),
      legend={"c": CONCRETE, "t": PLANKS, "h": HAZARD},
      zones=mirror_y_zones(where(DOCK, _trailer, "a")))

# A turbine hall: a turbine (a belt loop round a pillar) in every corner,
# and the reactor's warp core in the middle - walk in, get thrown out the
# far side. Sparks (a storm) arc round the core.
PLANT = [
    "#########",
    "#P..s.s.s",
    "#.#s#.#.#",
    "#s.>>v.s.",
    "#.#^#v#.s",
    "#s.^<<.s.",
    "#.#.#.#.#",
    "#s.s.s.ww",
    "#.s.s.sww",
]
PLANT_ARCS = [
    ".........",
    ".........",
    ".........",
    ".........",
    ".........",
    ".........",
    ".......!!",
    "......!..",
    "......!..",
]
level("Power Plant", "power_plant", mirror(PLANT), mirror(PLANT_ARCS),
      paint=mirror_plain(layered(where(PLANT, lambda x, y, c: floor_ok(c), "m"),
                                 where(PLANT, lambda x, y, c: floor_ok(c) and near(PLANT, x, y, "w"), "h"),
                                 where(PLANT, lambda x, y, c: (x, y) == (6, 3), "b"))),
      legend={"m": METAL, "h": HAZARD, "b": with_icon(METAL, "bolt", "f2c12e")})
