"""Header banner and feature card for the CurseForge description."""
from PIL import Image, ImageDraw, ImageFilter, ImageFont
from pathlib import Path
import math, sys
sys.path.insert(0, str(Path(__file__).resolve().parent))
import logos as L

HERE = Path(__file__).resolve().parent
SC = 2
BOLD = "/System/Library/Fonts/Supplemental/Arial Bold.ttf"
REG = "/System/Library/Fonts/Supplemental/Arial.ttf"
def F(p, s): return ImageFont.truetype(p, s * SC)

def backdrop(w, h, seed):
    import random
    random.seed(seed)
    img = Image.new("RGB", (w * SC, h * SC), (14, 28, 32))
    d = ImageDraw.Draw(img)
    for _ in range(90):
        x, y, r = random.randint(0, w * SC), random.randint(0, h * SC), random.randint(40, 120) * SC
        d.ellipse([x - r, y - r, x + r, y + r], fill=random.choice([(20, 42, 46), (26, 50, 50), (12, 24, 28)]))
    img = img.filter(ImageFilter.GaussianBlur(40 * SC))
    d = ImageDraw.Draw(img)
    for cx, cy in [(w * .78, h * .6), (w * .2, h * 1.1)]:
        for k in range(12):
            pts = []
            for t in range(0, 361, 5):
                a = math.radians(t); r = (50 + k * 34 + 12 * math.sin(3 * a + k)) * SC
                pts.append((cx * SC + r * math.cos(a), cy * SC + r * math.sin(a) * .7))
            d.line(pts, fill=(30, 58, 60), width=2 * SC)
    return img

def banner():
    w, h = 1600, 480
    img = backdrop(w, h, 4)
    d = ImageDraw.Draw(img)
    pts = [(1290, 450), (1340, 400), (1320, 350), (1390, 320), (1430, 270), (1410, 220), (1470, 170)]
    q = [(x * SC, y * SC) for x, y in pts]
    d.line(q, fill=L.DARK, width=30 * SC, joint="curve"); d.line(q, fill=L.TURQ, width=14 * SC, joint="curve")
    for x, y in q:
        d.ellipse([x - 15 * SC, y - 15 * SC, x + 15 * SC, y + 15 * SC], fill=L.DARK)
        d.ellipse([x - 7 * SC, y - 7 * SC, x + 7 * SC, y + 7 * SC], fill=L.TURQ)
    logo = Image.open(HERE / "logos" / "logo-4-epingle.png").resize((300 * SC, 300 * SC), Image.LANCZOS)
    m = Image.new("L", logo.size, 0); ImageDraw.Draw(m).rounded_rectangle([0, 0, *logo.size], 34 * SC, fill=255)
    img.paste(logo, (90 * SC, 90 * SC), m)
    d.rounded_rectangle([90 * SC, 90 * SC, 390 * SC, 390 * SC], 34 * SC, outline=(70, 110, 112), width=3 * SC)
    d.text((440 * SC, 120 * SC), "EZpex", font=F(BOLD, 96), fill=(255, 236, 170))
    d.text((444 * SC, 240 * SC), "Walkable quest routes for WoW Forever", font=F(BOLD, 34), fill=(235, 245, 245))
    d.text((444 * SC, 292 * SC), "Quest log tour · map and minimap routes · direction arrow · 10 languages",
           font=F(REG, 24), fill=(160, 200, 200))
    # golden destination ring at the end of the route
    x, y = 1470 * SC, 170 * SC
    for r, c in [(50, L.DARK), (43, L.GOLD), (30, L.DARK)]:
        d.ellipse([x - r * SC, y - r * SC, x + r * SC, y + r * SC], fill=c)
    d.ellipse([x - 11 * SC, y - 11 * SC, x + 11 * SC, y + 11 * SC], fill=L.GOLD)
    return img.resize((w, h), Image.LANCZOS)

def icon(kind, cx, cy, d):
    s = SC
    if kind == "route":
        pts = [(-50, 34), (-20, 6), (6, 18), (30, -14), (52, -36)]
        q = [((cx + x) * s, (cy + y) * s) for x, y in pts]
        d.line(q, fill=L.DARK, width=18 * s, joint="curve"); d.line(q, fill=L.TURQ, width=9 * s, joint="curve")
        for r, c in [(20, L.DARK), (16, L.GOLD), (9, L.DARK)]:
            d.ellipse([(cx + 52 - r) * s, (cy - 36 - r) * s, (cx + 52 + r) * s, (cy - 36 + r) * s], fill=c)
    elif kind == "arrow":
        P = [(0, -48), (36, 40), (0, 18), (-36, 40)]
        d.polygon([((cx + x) * s, (cy + y) * s) for x, y in P], fill=L.DARK)
        d.polygon([((cx + x * .82) * s, (cy + y * .82 + 4) * s) for x, y in [P[0], P[2], P[3]]], fill=(220, 252, 255))
        d.polygon([((cx + x * .82) * s, (cy + y * .82 + 4) * s) for x, y in [P[0], P[1], P[2]]], fill=L.TURQ)
    elif kind == "log":
        # A quest log page: gold quest marks, two of them ticked off.
        d.rounded_rectangle([(cx - 44) * s, (cy - 50) * s, (cx + 44) * s, (cy + 50) * s], 8 * s, fill=L.DARK)
        d.rectangle([(cx - 38) * s, (cy - 44) * s, (cx + 38) * s, (cy + 44) * s], fill=(236, 220, 178))
        for k in range(3):
            y = cy - 24 + k * 24
            d.rectangle([(cx - 30) * s, (y - 8) * s, (cx - 14) * s, (y + 8) * s], fill=L.DARK)
            if k < 2:
                d.line([((cx - 27) * s, y * s), ((cx - 23) * s, (y + 5) * s), ((cx - 16) * s, (y - 6) * s)], fill=L.GOLD, width=3 * s)
            d.line([((cx - 6) * s, y * s), ((cx + 30) * s, y * s)], fill=(150, 120, 80), width=4 * s)
    elif kind == "gps":
        d.ellipse([(cx - 34) * s, (cy - 50) * s, (cx + 34) * s, (cy + 18) * s], fill=L.DARK)
        d.polygon([((cx - 30) * s, (cy - 6) * s), ((cx + 30) * s, (cy - 6) * s), (cx * s, (cy + 50) * s)], fill=L.DARK)
        d.ellipse([(cx - 27) * s, (cy - 43) * s, (cx + 27) * s, (cy + 11) * s], fill=L.TURQ)
        d.polygon([((cx - 23) * s, (cy - 4) * s), ((cx + 23) * s, (cy - 4) * s), (cx * s, (cy + 40) * s)], fill=L.TURQ)
        d.ellipse([(cx - 11) * s, (cy - 27) * s, (cx + 11) * s, (cy - 5) * s], fill=L.DARK)
    elif kind == "styles":
        cols = [L.TURQ, (255, 255, 255), (150, 30, 20)]
        for k, c in enumerate(cols):
            y = cy - 26 + k * 26
            d.line([((cx - 48) * s, y * s), ((cx + 48) * s, y * s)], fill=L.DARK, width=14 * s)
            d.line([((cx - 46) * s, y * s), ((cx + 46) * s, y * s)], fill=c, width=7 * s)
    elif kind == "lang":
        d.ellipse([(cx - 46) * s, (cy - 46) * s, (cx + 46) * s, (cy + 46) * s], fill=L.DARK)
        d.ellipse([(cx - 40) * s, (cy - 40) * s, (cx + 40) * s, (cy + 40) * s], outline=L.TURQ, width=5 * s)
        d.ellipse([(cx - 18) * s, (cy - 40) * s, (cx + 18) * s, (cy + 40) * s], outline=L.TURQ, width=4 * s)
        for y in (-20, 0, 20):
            half = math.sqrt(max(0, 40 ** 2 - y ** 2))
            d.line([((cx - half) * s, (cy + y) * s), ((cx + half) * s, (cy + y) * s)], fill=L.TURQ, width=4 * s)

def features():
    w, h = 1600, 760
    img = backdrop(w, h, 9)
    d = ImageDraw.Draw(img)
    d.text((w / 2 * SC, 70 * SC), "What EZpex does", font=F(BOLD, 52), fill=(255, 236, 170), anchor="mm")
    cards = [("route", "Walkable routes", "The path to your next objective\nor turn-in, around cliffs and\nwater, on map and minimap."),
             ("arrow", "Direction arrow", "Optional arrow that follows the\nroute and shows the walking\ndistance left."),
             ("log", "Your quest log", "Orders the objectives and turn-ins\nof the quests you have, nearby\nfirst, within a level gap."),
             ("gps", "Manual GPS", "Shift-click the map to set your\nown destination, ahead of\nyour quests."),
             ("styles", "Six route styles", "Outline, Breadcrumbs, Neon,\nTreasure map, Arrows, Fade."),
             ("lang", "10 languages", "Follows your client language,\nincluding quest and NPC names.")]
    cw, ch, gx, gy, top = 470, 290, 35, 30, 130
    left = (w - 3 * cw - 2 * gx) / 2
    for i, (k, title, body) in enumerate(cards):
        x, y = left + (i % 3) * (cw + gx), top + (i // 3) * (ch + gy)
        d.rounded_rectangle([x * SC, y * SC, (x + cw) * SC, (y + ch) * SC], 22 * SC, fill=(10, 24, 28), outline=(44, 80, 82), width=2 * SC)
        icon(k, x + 80, y + 90, d)
        d.text(((x + 150) * SC, (y + 72) * SC), title, font=F(BOLD, 32), fill=(240, 248, 248))
        d.multiline_text(((x + 40) * SC, (y + 160) * SC), body, font=F(REG, 24), fill=(170, 205, 205), spacing=8 * SC)
    return img.resize((w, h), Image.LANCZOS)

if __name__ == "__main__":
    banner().save(HERE / "banner.png")
    features().save(HERE / "features.png")
    # CurseForge descriptions take images up to 850 px wide.
    for name in ("banner", "features"):
        img = Image.open(HERE / f"{name}.png")
        img.resize((850, round(img.height * 850 / img.width)), Image.LANCZOS).save(HERE / "web" / f"{name}.png")
    print("ok")
