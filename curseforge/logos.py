"""Five logo proposals for the CurseForge page (400x400 PNG)."""
from PIL import Image, ImageDraw, ImageFilter, ImageFont
from pathlib import Path
import math, random

OUT = Path(__file__).resolve().parent / "logos"
S, N = 4, 1600
TURQ, DARK, GOLD, INK, PAPER = (92, 237, 255), (6, 30, 36), (255, 204, 77), (150, 30, 20), (236, 220, 178)

def P(pts): return [(x * S, y * S) for x, y in pts]

def disc(d, x, y, r, c): d.ellipse([x - r, y - r, x + r, y + r], fill=c)

def path(d, pts, w, c, dash=None):
    pts = P(pts)
    if not dash:
        d.line(pts, fill=c, width=w * S, joint="curve")
        for x, y in pts: disc(d, x, y, w * S / 2, c)
        return
    on, left = True, dash[0] * S
    for (ax, ay), (bx, by) in zip(pts, pts[1:]):
        L, s = math.hypot(bx - ax, by - ay), 0
        while s < L:
            step = min(left, L - s)
            if on:
                d.line([(ax + (bx - ax) * s / L, ay + (by - ay) * s / L),
                        (ax + (bx - ax) * (s + step) / L, ay + (by - ay) * (s + step) / L)], fill=c, width=w * S)
            s, left = s + step, left - step
            if left <= 0: on = not on; left = (dash[0] if on else dash[1]) * S

def glow(img, x, y, r, c, a=110, blur=40):
    m = Image.new("L", img.size, 0)
    disc(ImageDraw.Draw(m), x, y, r, a)
    m = m.filter(ImageFilter.GaussianBlur(blur * S))
    return Image.composite(Image.new("RGB", img.size, c), img, m)

def terrain(base, tones, seed, blur=30):
    random.seed(seed)
    t = Image.new("RGB", (N, N), base)
    d = ImageDraw.Draw(t)
    for _ in range(70):
        disc(d, random.randint(0, N), random.randint(0, N), random.randint(30, 80) * S, random.choice(tones))
    return t.filter(ImageFilter.GaussianBlur(blur * S))

def contours(d, cx, cy, c, n=9, step=26):
    for k in range(n):
        pts = []
        for t in range(0, 361, 6):
            a = math.radians(t)
            r = (40 + k * step + 10 * math.sin(3 * a + k)) * S
            pts.append((cx * S + r * math.cos(a), cy * S + r * math.sin(a) * .8))
        d.line(pts, fill=c, width=2 * S)

def ring(d, x, y, sc=1.0):
    for r, c in [(62, DARK), (54, GOLD), (38, DARK)]:
        disc(d, x * S, y * S, r * sc * S, c)

def font(size):
    for f in ["/System/Library/Fonts/Supplemental/Arial Black.ttf", "/System/Library/Fonts/Supplemental/Arial Bold.ttf"]:
        try: return ImageFont.truetype(f, size * S)
        except OSError: pass
    return ImageFont.load_default()

# 1. Route to a golden ring on a dark topographic map.
def route():
    img = terrain((18, 34, 38), [(22, 44, 46), (26, 52, 50), (16, 30, 34)], 7)
    d = ImageDraw.Draw(img); contours(d, 270, 300, (34, 62, 62))
    pts = [(70, 340), (110, 300), (150, 305), (185, 255), (170, 205), (215, 165), (265, 170), (300, 125)]
    path(d, pts, 26, DARK); path(d, pts, 14, TURQ)
    disc(d, 70 * S, 340 * S, 18 * S, DARK); disc(d, 70 * S, 340 * S, 11 * S, (240, 252, 255))
    img = glow(img, 300 * S, 125 * S, 90 * S, GOLD, 90)
    d = ImageDraw.Draw(img); ring(d, 300, 125); disc(d, 300 * S, 125 * S, 14 * S, GOLD)
    return img

# 2. The direction arrow inside a compass dial.
def compass():
    img = terrain((10, 26, 32), [(14, 38, 44), (8, 20, 26), (18, 44, 48)], 3)
    d = ImageDraw.Draw(img)
    c = 200 * S
    disc(d, c, c, 168 * S, DARK); disc(d, c, c, 160 * S, (16, 46, 54)); disc(d, c, c, 150 * S, (11, 33, 40))
    for k in range(72):
        a, long = math.radians(k * 5), k % 18 == 0
        r1, r2 = (122 if long else 136) * S, 148 * S
        d.line([(c + r1 * math.sin(a), c - r1 * math.cos(a)), (c + r2 * math.sin(a), c - r2 * math.cos(a))],
               fill=GOLD if long else (60, 110, 116), width=(5 if long else 2) * S)
    img = glow(img, c, c, 90 * S, TURQ, 70, 30)
    d = ImageDraw.Draw(img)
    turn = math.radians(35)
    def rot(x, y): return (c + (x * math.cos(turn) - y * math.sin(turn)) * S, c + (x * math.sin(turn) + y * math.cos(turn)) * S)
    tip, rw, notch, lw = (0, -100), (70, 70), (0, 32), (-70, 70)
    d.polygon([rot(*p) for p in (tip, rw, notch, lw)], fill=DARK)
    sh = lambda p, k: (p[0] * k, p[1] * k + 6)
    d.polygon([rot(*sh(p, .86)) for p in (tip, notch, lw)], fill=(220, 252, 255))
    d.polygon([rot(*sh(p, .86)) for p in (tip, rw, notch)], fill=TURQ)
    return img

# 3. Treasure map: parchment, red dashed path, circled X.
def treasure():
    img = terrain(PAPER, [(226, 206, 160), (242, 228, 190), (214, 190, 140)], 11, 24)
    d = ImageDraw.Draw(img)
    contours(d, 120, 110, (196, 170, 120), 6, 22)
    random.seed(5)
    for _ in range(9):  # little hills
        x, y = random.randint(200, 360), random.randint(230, 370)
        d.line(P([(x - 14, y), (x, y - 14), (x + 14, y)]), fill=(150, 120, 80), width=3 * S)
    pts = [(60, 350), (95, 300), (80, 250), (140, 215), (205, 235), (250, 185), (230, 140), (290, 105)]
    path(d, pts, 9, INK, dash=(18, 12))
    x, y = 300 * S, 95 * S
    d.ellipse([x - 48 * S, y - 48 * S, x + 48 * S, y + 48 * S], outline=INK, width=9 * S)
    for a, b in [((-24, -24), (24, 24)), ((-24, 24), (24, -24))]:
        d.line([(x + a[0] * S, y + a[1] * S), (x + b[0] * S, y + b[1] * S)], fill=INK, width=11 * S)
    # worn border
    d.rectangle([0, 0, N, N], outline=(120, 90, 50), width=14 * S)
    return img

# 4. Map pin with EZ monogram above a winding route.
def pin():
    img = terrain((20, 36, 30), [(28, 52, 38), (34, 60, 42), (16, 30, 26)], 21)
    d = ImageDraw.Draw(img); contours(d, 200, 330, (40, 70, 52), 8, 24)
    pts = [(40, 370), (110, 340), (90, 300), (170, 290), (200, 318)]
    path(d, pts, 22, DARK); path(d, pts, 11, TURQ)
    img = glow(img, 200 * S, 160 * S, 120 * S, GOLD, 80)
    d = ImageDraw.Draw(img)
    cx, top, r, tipy = 200, 160, 105, 335
    def body(g):
        disc(d, cx * S, top * S, (r + g) * S, DARK if g else GOLD)
        d.polygon(P([(cx - (r + g) * .82, top + (r + g) * .58), (cx + (r + g) * .82, top + (r + g) * .58), (cx, tipy + g)]),
                  fill=DARK if g else GOLD)
    body(9); body(0)
    disc(d, cx * S, top * S, 70 * S, DARK)
    f = font(62)
    d.text((cx * S, top * S + 4 * S), "EZ", font=f, fill=(255, 236, 170), anchor="mm")
    return img

# 5. Minimap: round frame, glowing route with chevrons.
def minimap():
    img = Image.new("RGB", (N, N), (8, 14, 18))
    inner = terrain((30, 56, 44), [(40, 72, 50), (52, 82, 56), (24, 44, 38)], 31, 26)
    d = ImageDraw.Draw(inner); contours(d, 230, 230, (58, 92, 64), 8, 22)
    pts = [(95, 300), (140, 255), (125, 205), (185, 180), (240, 200), (280, 145)]
    lay = Image.new("RGB", (N, N), (0, 0, 0)); ld = ImageDraw.Draw(lay)
    path(ld, pts, 30, (40, 200, 240))
    lay = lay.filter(ImageFilter.GaussianBlur(14 * S))
    inner = Image.composite(lay, inner, lay.convert("L").point(lambda v: min(255, v * 2)))
    d = ImageDraw.Draw(inner)
    path(d, pts, 9, (210, 250, 255))
    q = P(pts)
    for (ax, ay), (bx, by) in zip(q, q[1:]):
        L = math.hypot(bx - ax, by - ay); ux, uy = (bx - ax) / L, (by - ay) / L
        mx, my = (ax + bx) / 2, (ay + by) / 2
        s = 16 * S
        d.line([(mx - ux * s - uy * s, my - uy * s + ux * s), (mx, my), (mx - ux * s + uy * s, my - uy * s - ux * s)],
               fill=DARK, width=7 * S, joint="curve")
    ring(d, 280, 145, .62); disc(d, 280 * S, 145 * S, 9 * S, GOLD)
    disc(d, 95 * S, 300 * S, 13 * S, DARK); disc(d, 95 * S, 300 * S, 8 * S, (240, 252, 255))
    m = Image.new("L", (N, N), 0); disc(ImageDraw.Draw(m), 200 * S, 200 * S, 160 * S, 255)
    img.paste(inner, (0, 0), m)
    d = ImageDraw.Draw(img)
    for r, c, w in [(172, (70, 58, 40), 22), (162, (170, 140, 90), 6), (182, (40, 32, 24), 4)]:
        d.ellipse([200 * S - r * S, 200 * S - r * S, 200 * S + r * S, 200 * S + r * S], outline=c, width=w * S)
    for k in range(4):  # N/E/S/W studs
        a = math.radians(k * 90); x, y = 200 * S + 172 * S * math.sin(a), 200 * S - 172 * S * math.cos(a)
        disc(d, x, y, 13 * S, (40, 32, 24)); disc(d, x, y, 9 * S, GOLD if k == 0 else (170, 140, 90))
    return img

LOGOS = [("1-trace", "Tracé", route), ("2-boussole", "Boussole", compass), ("3-tresor", "Carte au trésor", treasure),
         ("4-epingle", "Épingle EZ", pin), ("5-minicarte", "Minicarte", minimap)]

if __name__ == "__main__":
    OUT.mkdir(exist_ok=True)
    tiles = []
    for slug, name, fn in LOGOS:
        im = fn().resize((400, 400), Image.LANCZOS)
        im.save(OUT / f"logo-{slug}.png")
        tiles.append((name, im))
    W = 5 * 260 + 6 * 20
    sheet = Image.new("RGB", (W, 330), (18, 18, 20)); sd = ImageDraw.Draw(sheet)
    lf = ImageFont.truetype("/System/Library/Fonts/Supplemental/Arial Bold.ttf", 22)
    for i, (name, im) in enumerate(tiles):
        x = 20 + i * 280
        sheet.paste(im.resize((260, 260), Image.LANCZOS), (x, 20))
        sd.text((x + 130, 302), f"{i + 1}  {name}", font=lf, fill=(235, 235, 235), anchor="mm")
    sheet.save(OUT / "planche-logos.png")
    print(OUT / "planche-logos.png")
