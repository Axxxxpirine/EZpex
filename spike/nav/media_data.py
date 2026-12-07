"""Draw the route textures as uncompressed 32-bit TGA files.

White parts are tinted in game; dark outlines stay dark under any tint.
"""

from math import exp, hypot
from pathlib import Path
import struct

SIZE, SAMPLES = 64, 4
DARK = (8, 22, 28)
WHITE = (255, 255, 255, 255)


def banded(d):
    # Open centre for the quest giver's icon, white band, dark outlines.
    if d <= 18 or d > 31:
        return None
    return WHITE if 21 < d <= 27.5 else (*DARK, 235)


def disc(x, y):
    return WHITE if hypot(x, y) <= 30 else None


def ring(x, y):
    return banded(hypot(x, y))


def diamond(x, y):
    return banded((abs(x) + abs(y)) * .98)


def echo(x, y):
    a = 255 * exp(-((hypot(x, y) - 27) / 2.6) ** 2)
    return (255, 255, 255, round(a)) if a >= 1 else None


def glow(x, y):
    a = 255 * exp(-(hypot(x, y) / 15) ** 2)
    return (255, 255, 255, round(a)) if a >= 1 else None


def segment_distance(x, y, ax, ay, bx, by):
    dx, dy = bx - ax, by - ay
    t = max(0, min(1, ((x - ax) * dx + (y - ay) * dy) / (dx * dx + dy * dy)))
    return hypot(x - ax - t * dx, y - ay - t * dy)


def cross(x, y):
    # A circled X, as an ink mark on a treasure map.
    r = hypot(x, y)
    if 23 <= r <= 29:
        return WHITE
    if r <= 20 and min(segment_distance(x, y, -14, -14, 14, 14), segment_distance(x, y, -14, 14, 14, -14)) <= 4:
        return WHITE
    return None


def chevron(x, y):
    # Points to +x, the direction of travel before rotation.
    d = min(segment_distance(x, y, -12, -18, 10, 0), segment_distance(x, y, 10, 0, -12, 18))
    if d <= 5:
        return WHITE
    return (*DARK, 235) if d <= 8.5 else None


def pin_inside(x, y, grow):
    # Head centred above, tip at the bottom edge of the texture.
    if hypot(x, y + 10) <= 17 + grow:
        return True
    return -10 <= y <= 28 + grow and abs(x) <= (15 + grow) * (28 + grow - y) / (38 + grow)


def pin(x, y):
    if not pin_inside(x, y, 3):
        return None
    if not pin_inside(x, y, 0) or hypot(x, y + 10) <= 6:
        return (*DARK, 240)
    return WHITE


ARROW = ((0, -29), (23, 22), (0, 9), (-23, 22))


def inside(x, y, poly):
    hit = False
    for (ax, ay), (bx, by) in zip(poly, poly[1:] + poly[:1]):
        if (ay > y) != (by > y) and x < ax + (y - ay) * (bx - ax) / (by - ay):
            hit = not hit
    return hit


def arrow(x, y):
    # Navigation arrowhead pointing up. The right facet is greyer, so the
    # tint reads as a bevel; the dark rim keeps it visible on any ground.
    edge = min(segment_distance(x, y, *a, *b) for a, b in zip(ARROW, ARROW[1:] + ARROW[:1]))
    if inside(x, y, ARROW):
        if edge <= 1.5:
            return (*DARK, 240)
        return WHITE if x < 0 else (178, 178, 178, 255)
    return (*DARK, 240) if edge <= 2.5 else None


def part_distance(x, y, part):
    # Distance to a polygon or a ("circle", cx, cy, r) part, 0 inside it.
    if part[0] == "circle":
        _, cx, cy, r = part
        return max(0, hypot(x - cx, y - cy) - r)
    if inside(x, y, part):
        return 0
    return min(segment_distance(x, y, *a, *b) for a, b in zip(part, part[1:] + part[:1]))


def silhouette(parts, x, y, detail=None):
    # White parts with a dark rim, tinted in game; detail(x, y) darkens inner lines.
    d = min(part_distance(x, y, part) for part in parts)
    if d == 0:
        return (*DARK, 240) if detail and detail(x, y) else WHITE
    return (*DARK, 235) if d <= 3.2 else None


SWORD = (
    ((0, -28), (5, -20), (5, 8), (-5, 8), (-5, -20)),  # blade
    ((-14, 8), (14, 8), (14, 14), (-14, 14)),  # guard
    ((-3, 14), (3, 14), (3, 24), (-3, 24)),  # grip
    ("circle", 0, 27, 4.5),  # pommel
)


def sword(x, y):
    # Quest creature to defeat: a sword leaning to the right, tip up.
    c = s = 0.7071
    u, v = x * c + y * s, -x * s + y * c
    return silhouette(SWORD, u, v, lambda u, v: abs(u) <= 1 and -18 <= v <= 5)


BAG = (
    ("circle", 0, 10, 19),  # sack
    ((-7, -14), (7, -14), (8, -6), (-8, -6)),  # neck
    ((-14, -27), (14, -27), (6, -14), (-6, -14)),  # gathered top
)


def bag(x, y):
    # Quest creature to loot: a tied sack.
    return silhouette(BAG, x, y, lambda x, y: -15 <= y <= -11.5 and abs(x) <= 8)


SHAPES = {"disc": disc, "ring": ring, "diamond": diamond, "echo": echo, "glow": glow,
          "cross": cross, "chevron": chevron, "pin": pin, "arrow": arrow,
          "sword": sword, "bag": bag}


def render(shape):
    pixels = bytearray()
    for y in range(SIZE):
        for x in range(SIZE):
            acc, alpha = [0, 0, 0], 0
            for sy in range(SAMPLES):
                for sx in range(SAMPLES):
                    c = shape(x + (sx + .5) / SAMPLES - SIZE / 2, y + (sy + .5) / SAMPLES - SIZE / 2)
                    if c:
                        alpha += c[3]
                        for i in range(3):
                            acc[i] += c[i] * c[3]
            # Straight (non-premultiplied) colour, BGRA order.
            rgb = [round(v / alpha) if alpha else 255 for v in acc]
            pixels += bytes((rgb[2], rgb[1], rgb[0], round(alpha / SAMPLES ** 2)))
    header = struct.pack("<BBBHHBHHHHBB", 0, 0, 2, 0, 0, 0, 0, 0, SIZE, SIZE, 32, 0x28)
    return header + bytes(pixels)


def build_media(target):
    target = Path(target) / "media"
    target.mkdir(parents=True, exist_ok=True)
    for name, shape in SHAPES.items():
        (target / f"{name}.tga").write_bytes(render(shape))
    return target


if __name__ == "__main__":
    print(build_media(Path(__file__).resolve().parent))
