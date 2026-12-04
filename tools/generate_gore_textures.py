#!/usr/bin/env python3
"""Generates the gore textures in res://game/effects/gore/ (SVG).

    python3 tools/generate_gore_textures.py

- splat_1..4.svg  blood splats, white so the game can tint them (dark red,
                  or rainbow colors in family-friendly mode)
- drop.svg        a single droplet, white
- guts_coil.svg   a loop of intestine
- guts_chunk.svg  a chunk of meat with a bone
- guts_bit.svg    a small bloody bit
- star.svg        family-friendly "guts": a candy star
- heart.svg       family-friendly "guts": a candy heart
"""

import math
import os
import random

OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "game", "effects", "gore")


def svg(size, body):
    return ('<svg xmlns="http://www.w3.org/2000/svg" width="%d" height="%d" viewBox="0 0 %d %d">\n%s\n</svg>\n'
            % (size, size, size, size, body))


def blob_path(cx, cy, radius, lobes, wobble, rng, points=40):
    """A closed, smooth, irregular blob outline."""
    phases = [rng.uniform(0, math.tau) for _ in range(3)]
    pts = []
    for i in range(points):
        a = math.tau * i / points
        r = radius * (1 + wobble * (0.6 * math.sin(lobes * a + phases[0])
                                    + 0.3 * math.sin((lobes + 3) * a + phases[1])
                                    + 0.2 * math.sin((lobes * 2 + 1) * a + phases[2])))
        pts.append((cx + r * math.cos(a), cy + r * math.sin(a)))
    # Smooth closed curve through the points (Catmull-Rom -> cubic Bezier).
    d = "M %.1f %.1f " % pts[0]
    n = len(pts)
    for i in range(n):
        p0, p1, p2, p3 = pts[i - 1], pts[i], pts[(i + 1) % n], pts[(i + 2) % n]
        c1 = (p1[0] + (p2[0] - p0[0]) / 6, p1[1] + (p2[1] - p0[1]) / 6)
        c2 = (p2[0] - (p3[0] - p1[0]) / 6, p2[1] - (p3[1] - p1[1]) / 6)
        d += "C %.1f %.1f %.1f %.1f %.1f %.1f " % (c1 + c2 + p2)
    return d + "Z"


def splat(seed):
    """A big blob with lobes, streaks flung outward and loose droplets."""
    rng = random.Random(seed)
    c = 64
    parts = ['<path d="%s" fill="#fff"/>' % blob_path(c, c, rng.uniform(24, 30), rng.choice([5, 6, 7]), 0.22, rng)]
    for _ in range(rng.randint(5, 8)):  # streaks: thin wedges ending in a drop
        a = rng.uniform(0, math.tau)
        length = rng.uniform(34, 54)
        width = rng.uniform(3, 6)
        ex, ey = c + math.cos(a) * length, c + math.sin(a) * length
        nx, ny = -math.sin(a) * width, math.cos(a) * width
        bx, by = c + math.cos(a) * 18, c + math.sin(a) * 18
        parts.append('<path d="M %.1f %.1f L %.1f %.1f L %.1f %.1f Z" fill="#fff"/>'
                     % (bx + nx, by + ny, ex, ey, bx - nx, by - ny))
        parts.append('<circle cx="%.1f" cy="%.1f" r="%.1f" fill="#fff"/>' % (ex, ey, width * 0.9))
    for _ in range(rng.randint(8, 14)):  # loose droplets
        a = rng.uniform(0, math.tau)
        dist = rng.uniform(36, 60)
        parts.append('<circle cx="%.1f" cy="%.1f" r="%.1f" fill="#fff"/>'
                     % (c + math.cos(a) * dist, c + math.sin(a) * dist, rng.uniform(1.5, 4.5)))
    return svg(128, "\n".join(parts))


def drop():
    return svg(32, '<path d="M 16 3 C 21 12 26 17 26 21 A 10 10 0 0 1 6 21 C 6 17 11 12 16 3 Z" fill="#fff"/>')


def guts_coil():
    path = "M 10 40 C 6 22 26 10 34 22 C 40 31 26 38 22 30 C 18 22 34 14 44 20 C 56 27 52 44 40 48 C 30 51 24 46 30 42"
    return svg(64, "\n".join([
        '<path d="%s" fill="none" stroke="#5e1422" stroke-width="13" stroke-linecap="round"/>' % path,
        '<path d="%s" fill="none" stroke="#c7566b" stroke-width="9" stroke-linecap="round"/>' % path,
        '<path d="%s" fill="none" stroke="#f0a0b0" stroke-width="2.5" stroke-linecap="round" opacity="0.8"/>' % path,
    ]))


def guts_chunk():
    rng = random.Random(7)
    return svg(64, "\n".join([
        '<path d="%s" fill="#6b0f1c"/>' % blob_path(30, 34, 20, 4, 0.2, rng),
        '<path d="%s" fill="#a3202f"/>' % blob_path(29, 33, 16, 4, 0.18, rng),
        '<path d="%s" fill="#d45a66" opacity="0.7"/>' % blob_path(25, 28, 6, 3, 0.2, rng),
        # A bone sticking out.
        '<g transform="rotate(-30 40 26)">',
        '<rect x="30" y="22" width="24" height="7" rx="3" fill="#f2ead8" stroke="#a89c80" stroke-width="1.5"/>',
        '<circle cx="54" cy="22" r="4.5" fill="#f2ead8" stroke="#a89c80" stroke-width="1.5"/>',
        '<circle cx="54" cy="29" r="4.5" fill="#f2ead8" stroke="#a89c80" stroke-width="1.5"/>',
        '<rect x="44" y="23.5" width="10" height="4" fill="#f2ead8"/>',
        '</g>',
    ]))


def guts_bit():
    rng = random.Random(9)
    return svg(32, "\n".join([
        '<path d="%s" fill="#5e1422"/>' % blob_path(16, 16, 11, 3, 0.25, rng),
        '<path d="%s" fill="#b3384a"/>' % blob_path(15, 15, 8, 3, 0.2, rng),
        '<circle cx="12" cy="12" r="2.5" fill="#f0a0b0" opacity="0.8"/>',
    ]))


def star():
    pts = []
    for i in range(10):
        a = -math.pi / 2 + i * math.pi / 5
        r = 26 if i % 2 == 0 else 12
        pts.append("%.1f,%.1f" % (32 + r * math.cos(a), 33 + r * math.sin(a)))
    return svg(64, "\n".join([
        '<polygon points="%s" fill="#ffd84a" stroke="#e08a1e" stroke-width="3" stroke-linejoin="round"/>' % " ".join(pts),
        '<circle cx="26" cy="27" r="4" fill="#fff" opacity="0.8"/>',
    ]))


def heart():
    d = "M 32 54 C 10 40 6 26 14 17 C 21 10 29 13 32 20 C 35 13 43 10 50 17 C 58 26 54 40 32 54 Z"
    return svg(64, "\n".join([
        '<path d="%s" fill="#ff6fae" stroke="#c22f74" stroke-width="3" stroke-linejoin="round"/>' % d,
        '<circle cx="22" cy="22" r="4" fill="#fff" opacity="0.8"/>',
    ]))


def main():
    os.makedirs(OUT, exist_ok=True)
    files = {"drop.svg": drop(), "guts_coil.svg": guts_coil(), "guts_chunk.svg": guts_chunk(),
             "guts_bit.svg": guts_bit(), "star.svg": star(), "heart.svg": heart()}
    for i in range(1, 5):
        files["splat_%d.svg" % i] = splat(100 + i)
    for name, content in files.items():
        with open(os.path.join(OUT, name), "w") as f:
            f.write(content)
        print(name)


if __name__ == "__main__":
    main()
