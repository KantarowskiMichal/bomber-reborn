"""Levels built round the newer tiles: storm, gas and daze mists, player
launch pads - and a level that brings its own rules."""

from level_kit import *  # noqa: F401,F403

# A mountain top under a thunderhead: the storm hangs over the middle, where
# the most crates are - lightning keeps striking in it. The ground under it
# is scorched.
THUNDERHEAD = [
    "#########",
    "#P.s.s..Q",
    "#.#s#s#.#",
    "#s.ss.s.s",
    "#.#s#s#s#",
    "#.s.s.sss",
    "#R.s#.s.s",
]
THUNDERHEAD_STORM = [
    ".........",
    ".........",
    ".........",
    ".....!!!!",
    "....!!!!!",
    "...!!!!!!",
    "...!!!!!!",
]
level("Thunderhead", "thunderhead", mirror(THUNDERHEAD), mirror(THUNDERHEAD_STORM),
      paint=mirror_plain(layered(where(THUNDERHEAD, lambda x, y, c: floor_ok(c), "r"),
                                 where(THUNDERHEAD_STORM, lambda x, y, c: c == "!" and floor_ok(THUNDERHEAD[y][x]), "c"))),
      legend={"r": GRAVEL, "c": SCORCH})

# Pipe runs (walls) with gas leaking along two long corridors: one bomb in
# there and the whole corridor goes up. The leaks fill up again after a
# while - and a vent in the middle keeps puffing more into the middle one.
REFINERY = [
    "########",
    "#P.s.s.s",
    "#.###s#.",
    "#s.s.s.s",
    "#s#s###s",
    "#.s.s.sV",
]
REFINERY_GAS = [
    "........",
    "........",
    "........",
    "..%%%%%%",
    "........",
    "...%%%%%",
]
level("Refinery", "refinery", mirror(REFINERY), mirror(REFINERY_GAS),
      paint=mirror_plain(layered(where(REFINERY, lambda x, y, c: floor_ok(c), "m"),
                                 where(REFINERY_GAS, lambda x, y, c: c == "%" and floor_ok(REFINERY[y][x]), "g"))),
      legend={"m": METAL, "g": GRATE},
      rules={"gas_mist_regrow": 10.0},
      configs={"V": {"radius": 3.0, "interval": 1.5}})

# Mirrors (warp fields, one tile each) and a haze in the middle that turns
# you round: up is down in there.
MIRRORS = [
    "########",
    "#P.s.s.s",
    "#.#s#w#s",
    "#s.s.s.s",
    "#w#s#.#s",
    "#s.s.s.w",
]
MIRRORS_DAZE = [
    "........",
    "........",
    "........",
    "...zz...",
    "..zzzzz.",
    "..zz.zzz",
]
level("Hall of Mirrors", "hall_of_mirrors", mirror(MIRRORS), mirror(MIRRORS_DAZE),
      paint=mirror_plain(where(MIRRORS, lambda x, y, c: floor_ok(c), "m")), legend={"m": MARBLE})

# Islands in the sky, a plank bridge between neighbours (it gives way
# under you, then grows back) - and in every corner a launch pad that
# flings you onto the middle island, where the crates are.
_SKY = [
    "#########",
    "#P.s.os.Q",
    "#.#J..s..",
    "#s.s.os.s",
    "#o.oooo.o",
    "#.s.sos.s",
    "#R.s..s..",
]
SKY = layered(_SKY, where(_SKY, lambda x, y, c: c == "." and near(_SKY, x, y, "o") and (x == 5 or y == 4), "b"))
level("Sky Islands", "sky_islands", mirror(SKY),
      paint=mirror_plain(where(SKY, lambda x, y, c: floor_ok(c), "g")),
      legend={"g": GRASS},
      zones=zone_rows(mirror_plain(where(SKY, lambda x, y, c: x >= 6 and y >= 5 and floor_ok(c), "a"))))

# Everyone starts with a clone of their own: two of each in a small arena,
# one half blue and one red.
TWINS = [
    "########",
    "#P.s.s.s",
    "#.#s#s#.",
    "#s.s...s",
    "#.#.#.#s",
    "#s.s.s.s",
]
_twins = mirror(TWINS)
level("Double Trouble", "double_trouble", _twins,
      paint=[
          "".join(("a" if x < len(row) // 2 else "b" if x > len(row) // 2 else "m") if floor_ok(c) else "."
                  for x, c in enumerate(row)) for row in _twins],
      legend={"a": COURT, "b": CARPET, "m": TILES},
      rules={"starting_clones": 1})
