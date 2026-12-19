#!/usr/bin/env python3
"""Builds the built-in levels (levels/*.json) from the drawings in
tools/level_maps/ (see tools/level_kit.py for how they're drawn), lists them
in LevelLibrary.PRESETS, and checks every level in levels/ is fair and
playable.

    python3 tools/generate_levels.py          write the levels, then check all
    python3 tools/generate_levels.py --check  only check
"""

import importlib
import json
import os
import pkgutil
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))

from level_kit import *  # noqa: E402,F401,F403
import level_maps  # noqa: E402

# Every map file in level_maps/, originals first.
for _module in ["originals"] + sorted(m.name for m in pkgutil.iter_modules(level_maps.__path__) if m.name != "originals"):
    importlib.import_module("level_maps." + _module)


# =============================================================================
# CHECKS
# =============================================================================

def check(name, rows, mists=None):
    """rows: each cell's solid tile, or its floor if nothing stands on it.
    mists: the effect layer, drawn the same way."""
    problems = []
    h, w = len(rows), len(rows[0])
    if any(len(r) != w for r in rows):
        return ["rows aren't all the same length"]
    for y in range(h):
        for x in range(w):
            if (x in (0, w - 1) or y in (0, h - 1)) and rows[y][x] != "#":
                problems.append("the outer wall has a gap at %d,%d" % (x, y))
    spawns = {}
    for y in range(h):
        for x in range(w):
            if rows[y][x] in "12345678":
                spawns[int(rows[y][x])] = (x, y)
    count = sum(c in "12345678" for r in rows for c in r)
    if count != len(spawns) or sorted(spawns) != list(range(1, count + 1)) or count not in (2, 4, 6, 8):
        problems.append("spawns should be numbered 1..4, 1..6 or 1..8, got %s" % sorted(spawns))
    for pad in {c for r in rows for c in r if is_pad(c)}:
        if sum(r.count(pad) for r in rows) == 1:
            problems.append("teleporter %s has no twin" % pad)
    crates = sum(r.count("s") for r in rows)
    if crates < MIN_CRATES:
        problems.append("only %d crates (power-ups come from crates)" % crates)

    def neighbors(x, y):
        for dx, dy in ((1, 0), (-1, 0), (0, 1), (0, -1)):
            if 0 <= x + dx < w and 0 <= y + dy < h:
                yield x + dx, y + dy

    # A spawn needs room to drop a bomb and step out of its line of fire:
    # open floor round it (not belts, holes or crates) that turns a corner.
    for number, (sx, sy) in spawns.items():
        seen, frontier = {(sx, sy)}, [(sx, sy)]
        for _ in range(3):
            frontier = [n for c in frontier for n in neighbors(*c)
                        if n not in seen and rows[n[1]][n[0]] in ".i12345678"]
            seen.update(frontier)
        xs, ys = {c[0] for c in seen}, {c[1] for c in seen}
        if len(seen) < 3 or len(xs) < 2 or len(ys) < 2:
            problems.append("spawn %d has no room to dodge its own first bomb" % number)
        if mists and mists[sy][sx] in "x!":
            problems.append("spawn %d is in %s mist" % (number, "poison" if mists[sy][sx] == "x" else "storm"))

    # Everything you could walk on (once the crates are gone) is reachable.
    open_cells = {(x, y) for y in range(h) for x in range(w) if rows[y][x] in WALKABLE or rows[y][x] == "s"}
    # Teleporter pads take you to the others with their id too.
    pads = {}
    for y in range(h):
        for x in range(w):
            if is_pad(rows[y][x]):
                pads.setdefault(rows[y][x], []).append((x, y))
    start = next(iter(spawns.values()))
    seen, todo = {start}, [start]
    while todo:
        x, y = todo.pop()
        links = pads.get(rows[y][x], []) if is_pad(rows[y][x]) else []
        for n in list(neighbors(x, y)) + links:
            if n in open_cells and n not in seen:
                seen.add(n)
                todo.append(n)
    cut_off = open_cells - seen
    if cut_off:
        problems.append("can't reach %s" % sorted(cut_off)[:5])
    return problems


def tile_value(c):
    return SPAWN_BASE + int(c) - 1 if c in "12345678" else TILE[c]


def to_json(*drawings, paint=None, legend=None, zones=None, configs=None, wires=None):
    """The level file's data from a drawing and any drawings laid over it,
    its floor paint, its launchers' landing zones, its tiles' settings and
    its wiring (see level())."""
    configs = configs or {}
    wires = wires or {}
    h, w = len(drawings[0]), len(drawings[0][0])
    layers = {key: [[0] * h for _ in range(w)] for key in LAYERS}
    taken = {}  # (x, y) -> {layer: the tile taking it up}
    config = []
    for rows in drawings:
        if len(rows) != h or any(len(r) != w for r in rows):
            raise ValueError("a drawing laid over another must be the same size")
        for y in range(h):
            for x in range(w):
                c = rows[y][x]
                if c == ".":
                    continue
                cell = taken.setdefault((x, y), {})
                clash = [cell[layer] for layer in covers(c) if layer in cell]
                if clash:
                    raise ValueError("%s at %d,%d overlaps %s" % (c, x, y, clash[0]))
                for layer in covers(c):
                    cell[layer] = c
                layers[layer_of(c)][x][y] = tile_value(c)
                if c in PADS:
                    i = PADS.index(c)
                    config.append({"x": x, "y": y, "layer": "floor", "id": i + 1, "color": PAD_COLORS[i]})
                elif c in LAUNCHERS:
                    config.append({"x": x, "y": y, "layer": "floor", "id": LAUNCHERS.index(c) + 1})
    # Settings and wiring: merged into what's there (a pad's id...).
    entries = {(e["x"], e["y"], e["layer"]): e for e in config}
    def tile_at(x, y):
        return [e for e in taken.get((x, y), {}).values()]

    def setting(x, y, c, values):
        key = (x, y, layer_of(c))
        entries.setdefault(key, {"x": x, "y": y, "layer": layer_of(c)}).update(values)

    def walkable(x, y):
        here = tile_at(x, y) if 0 <= x < w and 0 <= y < h else ["#"]
        return not here or all(c in WALKABLE or c in "s12345678" or c in MIST for c in here)
    for (x, y), cell in sorted(taken.items()):
        for c in set(cell.values()):
            if c in configs:
                setting(x, y, c, configs[c])
            # A bridge goes up and down where nothing to its sides can be
            # walked on (else left to right, the default).
            if c in "bt" and not walkable(x - 1, y) and not walkable(x + 1, y):
                setting(x, y, c, {"vertical": True})
    for key, values in configs.items():
        if isinstance(key, tuple):
            x, y = key
            ends = [c for c in tile_at(x, y) if c not in MIST]
            if not ends:
                raise ValueError("settings for %d,%d: nothing there" % key)
            setting(x, y, ends[0], values)
    for (x, y), channel in wires.items():
        ends = [c for c in tile_at(x, y) if c == "u" or c in WIREABLE]
        if not ends:
            raise ValueError("wire at %d,%d: no button or wireable tile there" % (x, y))
        setting(x, y, ends[0], {"channel": channel})
    config = sorted(entries.values(), key=lambda e: (e["y"], e["x"], e["layer"]))
    out = {"width": w, "height": h, **layers, "config": config}
    floor_of = lambda x, y: taken.get((x, y), {}).get("floor", ".")
    if paint:
        if len(paint) != h or any(len(r) != w for r in paint):
            raise ValueError("the paint drawing must be the map's size")
        painted = []
        for y in range(h):
            for x in range(w):
                c = paint[y][x]
                if c == ".":
                    continue
                if c not in legend:
                    raise ValueError("paint %r at %d,%d isn't in the legend" % (c, x, y))
                if floor_of(x, y) not in ".12345678":
                    raise ValueError("paint at %d,%d is on %s - only plain floor takes paint" % (x, y, floor_of(x, y)))
                painted.append(dict({"x": x, "y": y}, **legend[c]))
        out["paint"] = painted
    if zones:
        launchers = {LAUNCHERS.index(e) + 1 for (x, y), cell in taken.items() for e in cell.values() if e in LAUNCHERS}
        # A gas vent can fill a zone too.
        launchers.update(e["zone"] for e in config if e.get("zone"))
        # A player launch pad (J) flings into zone 1.
        if any(e == "J" for cell in taken.values() for e in cell.values()):
            launchers.add(1)
        listed = []
        # Never right by a spawn: nobody's shelled where they start.
        spawns = [(x, y) for (x, y), cell in taken.items() if cell.get("floor", ".") in "12345678"]
        zones = {p: ids for p, ids in zones.items()
                 if not any(abs(p[0] - sx) + abs(p[1] - sy) <= 2 for sx, sy in spawns)}
        for (x, y) in sorted(zones, key=lambda p: (p[1], p[0])):
            if not (0 <= x < w and 0 <= y < h):
                raise ValueError("landing zone cell %d,%d is off the map" % (x, y))
            ids = sorted(zones[(x, y)])
            for i in ids:
                if i not in launchers:
                    raise ValueError("landing zone %d at %d,%d has no launcher" % (i, x, y))
            listed.append({"x": x, "y": y, "ids": ids})
        out["launch_zones"] = listed
    return out


def check_wiring(data):
    """Every channel has a button and something it switches; nothing that
    puts out bombs or gas right by a spawn."""
    problems = []
    rows, _ = from_json(data)
    w, h = data["width"], data["height"]
    channels = {}  # channel -> [buttons, things switched]
    settings = {(e["x"], e["y"]): e for e in data.get("config", [])}
    for y in range(h):
        for x in range(w):
            c = rows[y][x]
            config = settings.get((x, y), {})
            if c == "u":
                channels.setdefault(config.get("channel", 1), [0, 0])[0] += 1
            elif c == "=":
                channels.setdefault(config.get("channel", 1), [0, 0])[1] += 1
            elif config.get("channel", 0) > 0:
                channels.setdefault(config["channel"], [0, 0])[1] += 1
            if c == "X" and near(rows, x, y, "12345678", 3):
                problems.append("a bomb spawner at %d,%d is by a spawn" % (x, y))
            if c == "V" and near(rows, x, y, "12345678", 3):
                problems.append("a gas vent at %d,%d is by a spawn" % (x, y))
    for channel, (buttons, switched) in sorted(channels.items()):
        if not buttons:
            problems.append("channel %d has no button" % channel)
        if not switched:
            problems.append("channel %d's buttons switch nothing" % channel)
    return problems


def from_json(data):
    """(rows, mists): what stands in each cell or else its floor, and the
    mists over them. Reads older one-layer files too."""
    names = {v: k for k, v in TILE.items() if k not in PADS and k not in LAUNCHERS}
    names.update(OLD_PADS)
    names[27] = "L"
    names[TELEPORTER] = "A"
    for spawn in range(8):
        names[SPAWN_BASE + spawn] = str(spawn + 1)
    w, h = data["width"], data["height"]
    # Pads by id: A-H for 1-8, other symbols for the rest (only twins matter).
    pad_ids = {(e["x"], e["y"]): int(e.get("id", 1)) for e in data.get("config", [])
               if e.get("layer") == "floor" and "id" in e}

    def pad(x, y):
        i = pad_ids.get((x, y), 1)
        return PADS[i - 1] if 1 <= i <= len(PADS) else chr(0x2460 + i)
    cells = {key: [["."] * w for _ in range(h)] for key in LAYERS}
    sources = [data["tiles"]] if "tiles" in data else []
    sources += [data[key] for key in LAYERS if key in data]
    for columns in sources:
        for x in range(w):
            for y in range(h):
                c = names[columns[x][y]]
                if columns[x][y] == TELEPORTER:
                    c = pad(x, y)
                if c != ".":
                    cells[layer_of(c)][y][x] = c
    for y in range(h):
        for x in range(w):
            here = [cells[key][y][x] for key in LAYERS if cells[key][y][x] != "."]
            for i, a in enumerate(here):
                for b in here[i + 1:]:
                    if covers(a) & covers(b):
                        raise ValueError("%s and %s overlap at %d,%d" % (a, b, x, y))
    rows = ["".join(cells["solid"][y][x] if cells["solid"][y][x] != "." else cells["floor"][y][x]
                    for x in range(w)) for y in range(h)]
    return rows, ["".join(r) for r in cells["effect"]]


def write_json(path, data):
    # One column per line, one layer after another.
    lines = ['{', '\t"width": %d,' % data["width"], '\t"height": %d,' % data["height"]]
    for key in LAYERS:
        lines.append('\t"%s": [' % key)
        columns = data[key]
        for j, column in enumerate(columns):
            lines.append("\t\t[" + ",".join(str(t) for t in column) + "]" + ("," if j < len(columns) - 1 else ""))
        lines.append("\t],")
    # One tile's settings per line.
    entries = data.get("config", [])
    lines.append('\t"config": [')
    for j, entry in enumerate(entries):
        lines.append("\t\t" + json.dumps(entry) + ("," if j < len(entries) - 1 else ""))
    extra = [key for key in ("paint", "launch_zones") if data.get(key)]
    after = [line for line in [
        '\t"settings": ' + json.dumps(data["settings"], sort_keys=True) if data.get("settings") else None,
        '\t"extra_large": true' if data.get("extra_large") else None] if line]
    lines.append("\t]," if extra or after else "\t]")
    for k, key in enumerate(extra):
        lines.append('\t"%s": [' % key)
        for j, entry in enumerate(data[key]):
            lines.append("\t\t" + json.dumps(entry) + ("," if j < len(data[key]) - 1 else ""))
        lines.append("\t]," if k < len(extra) - 1 or after else "\t]")
    for j, line in enumerate(after):
        lines.append(line + ("," if j < len(after) - 1 else ""))
    lines += ["}", ""]
    with open(path, "w") as f:
        f.write("\n".join(lines))


# Hand-made files (not drawn here), listed first.
HAND_MADE = [("Classic", "classic"), ("Open Arena", "open_arena")]
LIBRARY = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "core", "level_library.gd")


def write_presets():
    """LevelLibrary.PRESETS: the hand-made levels, every drawn one in order -
    the extra large ones last."""
    entries = HAND_MADE + [(name, l["file"]) for name, l in LEVELS.items() if not l["extra_large"]]
    large = [(name, l["file"]) for name, l in LEVELS.items() if l["extra_large"]]
    lines = ['\t{ "name": "%s", "path": "res://levels/%s.json" },' % e for e in entries]
    lines.append("\t# Extra large (LevelData.extra_large): the camera follows each player.")
    lines += ['\t{ "name": "%s", "path": "res://levels/%s.json" },' % e for e in large]
    with open(LIBRARY) as f:
        text = f.read()
    start = text.index("const PRESETS: Array[Dictionary] = [\n") + len("const PRESETS: Array[Dictionary] = [\n")
    end = text.index("\n]\n", start)
    with open(LIBRARY, "w") as f:
        f.write(text[:start] + "\n".join(lines) + text[end:])


def show(name):
    """Prints a level: its map, then its paint and zones over it."""
    l = LEVELS[name]
    base = l["drawings"][0]
    print("\n".join(base))
    for over in l["drawings"][1:]:
        print()
        print("\n".join(over))
    if l["paint"]:
        print()
        print("\n".join("".join(p if p != "." else b for p, b in zip(pr, br)) for pr, br in zip(l["paint"], base)))
    if l["zones"]:
        print()
        rows = [list(r) for r in base]
        for (x, y), ids in l["zones"].items():
            rows[y][x] = str(min(ids)) if len(ids) == 1 else "%"
        print("\n".join("".join(r) for r in rows))
    data = to_json(*l["drawings"], paint=l["paint"], legend=l["legend"], zones=l["zones"],
                   configs=l["configs"], wires=l["wires"])
    print(name, "%dx%d" % (data["width"], data["height"]), check(name, *from_json(data)))


def main():
    if "--show" in sys.argv:
        for name in sys.argv[sys.argv.index("--show") + 1:]:
            show(name)
        return
    if "--check" not in sys.argv:
        for name, l in LEVELS.items():
            data = to_json(*l["drawings"], paint=l["paint"], legend=l["legend"], zones=l["zones"],
                           configs=l["configs"], wires=l["wires"])
            if l["extra_large"]:
                data["extra_large"] = True
            if l["rules"]:
                data["settings"] = l["rules"]
            write_json(os.path.join(LEVEL_DIR, l["file"] + ".json"), data)
            print("wrote %-18s %dx%d" % (name, data["width"], data["height"]))
        write_presets()
        print("%d built-in levels" % (len(LEVELS) + len(HAND_MADE)))
    failed = False
    for file_name in sorted(os.listdir(LEVEL_DIR)):
        if not file_name.endswith(".json"):
            continue
        path = os.path.join(LEVEL_DIR, file_name)
        with open(path) as f:
            data = json.load(f)
        rows, mists = from_json(data)
        wiring = check_wiring(data)
        if ("tiles" in data or "config" not in data) and "--check" not in sys.argv:
            # An older one-layer file (drawn by hand): saved in layers.
            write_json(path, to_json(rows, mists))
            print("upgraded %s to layers" % file_name)
        problems = check(file_name, rows, mists) + wiring
        players = sum(c in "12345678" for r in rows for c in r)
        print("%-22s %dx%-3d %d players  %s" % (file_name, len(rows[0]), len(rows), players,
                                               "ok" if not problems else "PROBLEMS"))
        for p in problems:
            print("    - " + p)
        failed = failed or bool(problems)
    sys.exit(1 if failed else 0)


if __name__ == "__main__":
    main()
