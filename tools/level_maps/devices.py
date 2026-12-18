"""Levels built round the newest tiles: brittle and timed bridges, bomb
spawners, gas vents - and buttons wired to gates, bridges, spawners, vents
and belts."""

from level_kit import *  # noqa: F401,F403

# Gas vents in the pipe runs, puffing a cloud round themselves - while
# nobody's standing on a valve (a button) in the middle. Hold one down (or
# leave a bomb on it) and every vent stops.
GAS_WORKS = [
    "########",
    "#P.s.s.s",
    "#.#s#.#s",
    "#s.V#s.s",
    "#.#s#.#.",
    "#s.s.u.s",
]
level("Gas Works", "gas_works", mirror(GAS_WORKS),
      paint=mirror_plain(layered(where(GAS_WORKS, lambda x, y, c: floor_ok(c), "m"),
                                 where(GAS_WORKS, lambda x, y, c: floor_ok(c) and near(GAS_WORKS, x, y, "Vu"), "g"))),
      legend={"m": METAL, "g": GRATE},
      configs={"V": {"channel": 1, "invert": True, "radius": 1.5, "interval": 2.5}})

# Two castles across a moat. The drawbridges are up only while a button by
# them is held down - by you, or by a bomb you leave on it. In the middle a
# plank bridge that gives way under you.
DRAWBRIDGE = [
    "########",
    "#P.s.s.o",
    "#.#s#.ut",
    "#s.s.s.o",
    "#.#s#s#o",
    "#s.s.s.b",
    "#.#s#s#o",
    "#s.s.s.o",
    "#.#s#.ut",
    "#P.s.s.o",
    "########",
]
level("Drawbridge", "drawbridge", mirror_x(DRAWBRIDGE),
      paint=mirror_x_plain(where(DRAWBRIDGE, lambda x, y, c: floor_ok(c), "k")),
      legend={"k": STONE},
      configs={"t": {"wire_mode": "up"}},
      wires=mirror_x_wires([
          "........",
          "........",
          "......11",
          "........",
          "........",
          "........",
          "........",
          "........",
          "......22",
          "........",
          "........",
      ]))

# A vault in the middle, two treasures inside, gates on either side. A
# button by each gate opens both for a few seconds - and one inside lets
# you out again.
VAULT = [
    "########",
    "#P.s.s.s",
    "#.#s#.#.",
    "#s.s.s.s",
    "#.#s####",
    "#s.su=*u",
]
_vault = mirror(VAULT)
level("Vault", "vault", _vault,
      paint=mirror_plain(layered(where(VAULT, lambda x, y, c: floor_ok(c), "k"),
                                 where(VAULT, lambda x, y, c: c == "*", "g"))),
      legend={"k": MARBLE, "g": GOLD},
      configs={"u": {"mode": "timer", "time": 3.0},
               (6, 5): {"type": 10},   # a blessing: Max Fire
               (8, 5): {"type": 12}})  # a blessing: Pierce

# A sentry gun in the middle, kicking bombs down the four lanes - once
# every time someone steps on one of the buttons.
SENTRY = [
    "########",
    "#P.s.s..",
    "#.#s#s#.",
    "#s.u.s..",
    "#.#s#s#.",
    "#s.s...X",
]
level("Sentry Gun", "sentry_gun", mirror(SENTRY),
      paint=mirror_plain(layered(where(SENTRY, lambda x, y, c: floor_ok(c), "c"),
                                 where(SENTRY, lambda x, y, c: floor_ok(c) and (x == 7 or y == 5), "h"))),
      legend={"c": CONCRETE, "h": HAZARD},
      configs={"X": {"channel": 1, "wire_mode": "round",
                     "sequence": "open all 0.6s; arm kick 0.4s; fire 0.3s; close all 0.6s"}})

# Ruins on islands in the void, joined by old planks that give way under
# you (they grow back) - and in the middle, a bridge of light that comes
# and goes.
RUINS = [
    "########",
    "#P.s.b.s",
    "#.#s.o..",
    "#s.s.oot",
    "#obooo..",
    "#s.sbb.s",
]
level("Crumbling Ruins", "crumbling_ruins", mirror(RUINS),
      paint=mirror_plain(where(RUINS, lambda x, y, c: floor_ok(c), "k")),
      legend={"k": STONE})

# Belts from all four sides carry bombs into a launcher in the middle,
# which lobs them anywhere - but only while the belts are switched on:
# each press of a button switches them on or off.
SWITCHYARD = [
    "########",
    "#P.s.s.s",
    "#.#s#.#.",
    "#s.u.s.v",
    "#.#s#s#v",
    "#s.s.>>L",
]
level("Switchyard", "switchyard", mirror(SWITCHYARD),
      paint=mirror_plain(where(SWITCHYARD, lambda x, y, c: floor_ok(c), "a")),
      legend={"a": ASPHALT},
      configs={"u": {"mode": "toggle"}, "^": {"channel": 1}, "v": {"channel": 1},
               "<": {"channel": 1}, ">": {"channel": 1}})
