"""Crowd pleasers for eight: a ballroom, catacombs, a pirate cove, a
carnival, an ice palace, crop circles, a fireworks factory, a coral reef."""

from level_kit import *  # noqa: F401,F403

# A ballroom: a polished dance floor (ice) under the chandeliers (pillars),
# marble all round it.
BALLROOM = [
    "##########",
    "#P.s.s...Q",
    "#.#s#s#.#.",
    "#s.s.s.s.s",
    "#.#s.iiiii",
    "#s.s.i#.ii",
    "#.#s.i.iii",
    "#R.s.i.ii.",
]
level("Ballroom", "ballroom", mirror(BALLROOM),
      paint=mirror_plain(layered(where(BALLROOM, lambda x, y, c: floor_ok(c) and (x + y) % 2 == 0, "l"),
                                 where(BALLROOM, lambda x, y, c: floor_ok(c) and (x + y) % 2 == 1, "d"))),
      legend={"l": MARBLE, "d": paint("bfb6a6", "diamonds", "a89f8f")})

# Catacombs: narrow tunnels between the bones (walls), a deathly air
# (poison) in the burial niches, and secret passages (pads) between the
# four crypts.
CATACOMBS = [
    "###########",
    "#P..s#.s..Q",
    "#.##.#.##..",
    "#s...s.#s.s",
    "#.#####.#.#",
    "#s.x.s.A#.s",
    "###.#.###.#",
    "#.s.#.s..x.",
    "#R..s.#.s.s",
]
level("Catacombs", "catacombs", mirror(unmisted(CATACOMBS)), mirror(mists(CATACOMBS)),
      paint=mirror_plain(layered(where(CATACOMBS, lambda x, y, c: floor_ok(c), "k"),
                                 where(CATACOMBS, lambda x, y, c: (x, y) in ((3, 3), (6, 7)), "b"))),
      legend={"k": STONE, "b": with_icon(STONE, "skull", "e8e0cc")})

# A pirate cove: two ships at anchor either side of a sandbar, their
# cannons (launchers) shelling only the other ship's deck - and gangplanks
# (they give way under you) out to the sandbar.
_COVE_TOP = [
    "############",
    "#P.s.s..oo.Q",
    "#.#s#s#.oo..",
    "#s.s.s.soos.",
    "#.#s#@#.oo.s",
    "#s.s.s.sbb.s",
    "#.#s#.#.oos.",
]
COVE = _COVE_TOP + ["#R.s.s.soo.s"] + _COVE_TOP[::-1]
_deck = lambda x, y, c: 1 <= x <= 7 and floor_ok(c)
level("Pirate Cove", "pirate_cove", mirror_x(COVE),
      paint=mirror_x_plain(layered(where(COVE, lambda x, y, c: floor_ok(c), "s"),
                                   where(COVE, _deck, "p"))),
      legend={"s": SAND, "p": PLANKS},
      zones=mirror_x_zones(where(COVE, _deck, "o")))

# A carnival: bumper cars (ice) in every corner, and the human cannonball
# (a launch pad) that fires you into the big top in the middle.
CARNIVAL = [
    "###########",
    "#P.s.s.s..Q",
    "#.#s#.#s#..",
    "#s.iii.s.s.",
    "#.#iii#.J.s",
    "#s.iii.s#s#",
    "#.#s.s.#...",
    "#..s.s.#.s.",
    "#R.s.s..s.*",
]
_big_top = lambda x, y: x >= 8 and y >= 6
level("Carnival", "carnival", mirror(CARNIVAL),
      paint=mirror_plain(layered(where(CARNIVAL, lambda x, y, c: floor_ok(c), "g"),
                                 where(CARNIVAL, lambda x, y, c: floor_ok(c) and _big_top(x, y), "t"))),
      legend={"g": GRASS, "t": HAZARD_RED},
      zones=zone_rows(mirror_plain(where(CARNIVAL, lambda x, y, c: floor_ok(c) and _big_top(x, y), "a"))))

# An ice palace: halls of ice, crystal pillars, and frozen portals (warp
# fields) that throw you out the far side.
ICE_PALACE = [
    "##########",
    "#P.s.ii..Q",
    "#.#s#ii#.i",
    "#s.iiiiisi",
    "#.#i#w#i#i",
    "#s.iiiiisi",
    "#.#s#i#s#i",
    "#R.siiisiw",
]
level("Ice Palace", "ice_palace", mirror(ICE_PALACE),
      paint=mirror_plain(where(ICE_PALACE, lambda x, y, c: floor_ok(c), "s")), legend={"s": SNOW})


# Crop circles: a field of wheat (crates, nothing else) with rings cut in
# it, and whatever made them (a launcher) in the middle.
def _crops(x, y):
    """A blade of the field (see pinwheel): a ring cut round (5, 5), a path
    in from the edge - wheat everywhere else."""
    if x == 0 or y == 0:
        return "#"
    if (x, y) == (1, 1):
        return "1"
    if (x, y) == (9, 1):
        return "5"  # (and, turned, 8 6 7)
    if x + y <= 3 or abs(x - 9) + abs(y - 1) <= 1:
        return "."
    d = ((x - 5) ** 2 + (y - 5) ** 2) ** 0.5
    if 2.5 <= d < 3.5 or d < 0.8:
        return "."
    return "s"


CROPS = ["".join(_crops(x, y) for x in range(10)) for y in range(9)]
CROPS_MAP = pinwheel(CROPS, "L")
level("Crop Circles", "crop_circles", CROPS_MAP,
      paint=layered(where(CROPS_MAP, lambda x, y, c: floor_ok(c) or c in "12345678", "w"),
                    where(CROPS_MAP, lambda x, y, c: c == "." and max(abs(x - 9), abs(y - 9)) > 1, "c")),
      legend={"w": paint("c9a640", "lines", "b08f33"), "c": GRASS})

# A fireworks factory: the mortar in the middle (a bomb spawner) lets off a
# volley down all four lanes every time somebody steps on a button.
FIREWORKS = [
    "##########",
    "#P.s.s...Q",
    "#.#s#s#.#.",
    "#s.s.u.s.s",
    "#.#s#.#s#.",
    "#s.s.s....",
    "#.#s#.#.#.",
    "#R.s.s...X",
]
level("Fireworks Factory", "fireworks_factory", mirror(FIREWORKS),
      paint=mirror_plain(layered(where(FIREWORKS, lambda x, y, c: floor_ok(c), "c"),
                                 where(FIREWORKS, lambda x, y, c: floor_ok(c) and (x == 9 or y == 7), "h"))),
      legend={"c": CONCRETE, "h": HAZARD_RED},
      configs={"X": {"channel": 1, "wire_mode": "round",
                     "sequence": "open all 0.6s; arm kick 0.4s; fire 0.3s; close all 0.6s"}})

# A coral reef: currents (warp fields) that sweep you along, deep trenches
# (holes), kelp (goo) to wade through, and giant clams (pads) that snap you
# off to another.
REEF = [
    "###########",
    "#P.s.s.s..Q",
    "#.#s.w.s#..",
    "#s.gg.s.oo.",
    "#.#gg#.s.os",
    "#s.s.w.A.s.",
    "#.#s.s.#s.s",
    "#R.s.g.s.w.",
]
level("Coral Reef", "coral_reef", mirror(REEF),
      paint=mirror_plain(layered(where(REEF, lambda x, y, c: floor_ok(c), "w"),
                                 where(REEF, lambda x, y, c: floor_ok(c) and near(REEF, x, y, "g"), "c"))),
      legend={"w": paint("1f6f8b", "waves", "2a86a6"), "c": paint("d9645a", "dots", "f2a08a")})
