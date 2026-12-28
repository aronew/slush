"""Paints everything downtown has written on it: shop signs, posters, a mural.

python make_signs.py <repo>

Shop names are made up. The lettering is from tools/look/fonts, all under the
SIL Open Font License.
"""
import os, sys, tempfile
from PIL import Image, ImageDraw, ImageFont
import numpy as np
from scipy.ndimage import gaussian_filter
from fontTools.ttLib import TTFont

REPO = sys.argv[-1]
T = REPO + "/art/textures/"
HERE = os.path.dirname(os.path.abspath(__file__)) + "/fonts/"
BARLOW = os.path.join(tempfile.mkdtemp(), "bold.ttf")
f = TTFont(REPO + "/fonts/BarlowCondensed-BoldItalic.woff2")
f.flavor = None
f.save(BARLOW)
FONTS = {"plain": BARLOW, "script": HERE + "Pacifico.ttf", "slab": HERE + "AlfaSlabOne.ttf", "serif": HERE + "PlayfairDisplay.ttf",
         "block": HERE + "Bungee.ttf", "west": HERE + "Rye.ttf", "neon": HERE + "Monoton.ttf"}
CORAL, BONE, INK, SLATE = (222, 84, 58), (238, 230, 220), (24, 25, 30), (52, 66, 84)
TEAL, GOLD, PINE, WINE, SKY = (28, 92, 96), (226, 160, 62), (34, 66, 52), (104, 28, 34), (128, 164, 190)
rng = np.random.default_rng(12)


def words(d, box, text, font, colour, fill=0.86, track=0.0, stacked=False):
    """Text as big as fits in the box, centred."""
    x0, y0, x1, y1 = box
    lines = list(text) if stacked else text.split("\n")
    lo, hi = 8, 900
    while hi - lo > 2:
        size = (lo + hi) // 2
        ft = ImageFont.truetype(FONTS[font], size)
        w = max(ft.getlength(t) + track * size * (len(t) - 1) for t in lines)
        a = ft.getbbox("H" if font != "script" else "Hg")
        tall = (a[3] - a[1]) * (1.0 if font != "script" else 0.86)
        if w < (x1 - x0) * fill and tall * (len(lines) + 0.32 * (len(lines) - 1)) < (y1 - y0) * fill:
            lo = size
        else:
            hi = size
    ft = ImageFont.truetype(FONTS[font], lo)
    a = ft.getbbox("H" if font != "script" else "Hg")
    tall = a[3] - a[1]
    step = tall * 1.32
    y = (y0 + y1) / 2 - (step * (len(lines) - 1) + tall) / 2 - a[1]
    for t in lines:
        w = ft.getlength(t) + track * lo * (len(t) - 1)
        x = (x0 + x1) / 2 - w / 2
        for c in t if track else [t]:
            d.text((x, y), c, font=ft, fill=colour)
            x += ft.getlength(c) + track * lo
        y += step


def aged(im, amount=0.05, seed=3):
    a = np.asarray(im).astype(float)
    r = np.random.default_rng(seed)
    n = gaussian_filter(r.standard_normal(a.shape[:2]), 18)
    s = gaussian_filter(r.standard_normal(a.shape[:2]), (26, 1.4))
    a[..., :3] *= (1 + amount * n / n.std() - amount * 0.6 * np.clip(s / s.std() - 0.8, 0, 3))[..., None]
    return Image.fromarray(a.clip(0, 255).astype("uint8"))


# --- Over the shop windows: 2 across, 12 down.
SHOPS = [
    ("WAX & EDGE", "plain", INK, CORAL, "bar"), ("Lantern Books", "serif", PINE, BONE, "line"),
    ("NOODLE HOUSE", "block", WINE, GOLD, "dots"), ("Cold Brew", "script", BONE, INK, ""),
    ("ALDER HARDWARE", "slab", GOLD, INK, "line"), ("NORTHLINE RECORDS", "plain", CORAL, BONE, "bar"),
    ("BAKERY", "serif", BONE, WINE, "line"), ("ARCADE", "neon", INK, (255, 120, 150), ""),
    ("The Ice Box", "script", TEAL, BONE, ""), ("LAUNDRY", "block", SKY, INK, "dots"),
    ("TACOS", "slab", CORAL, BONE, "dots"), ("PINE ST. PHARMACY", "serif", BONE, PINE, "line"),
    ("SLUSH BAR", "neon", INK, (255, 150, 90), ""), ("BARBER", "slab", SLATE, BONE, "stripe"),
    ("Fern & Fig", "script", PINE, BONE, ""), ("CAMERA", "block", BONE, INK, "bar"),
    ("PAWN", "west", GOLD, WINE, "line"), ("Dina's Diner", "script", WINE, BONE, "dots"),
    ("TAILOR", "serif", INK, GOLD, "line"), ("BOARD SHOP", "plain", BONE, INK, "bar"),
    ("RAMEN", "neon", INK, (255, 190, 90), ""), ("HILL ST. MARKET", "slab", PINE, BONE, "stripe"),
    ("Paper Moon", "script", SLATE, GOLD, ""), ("BIKES", "block", TEAL, BONE, "bar"),
]
W, H = 2048, 341
atlas = Image.new("RGB", (4096, 4096), INK)
for i, (text, font, back, ink, trim) in enumerate(SHOPS):
    c = Image.new("RGB", (W, H), back)
    d = ImageDraw.Draw(c)
    if trim == "line":
        d.rectangle((26, 26, W - 27, H - 27), outline=ink, width=9)
        d.rectangle((44, 44, W - 45, H - 45), outline=ink, width=3)
    elif trim == "bar":
        d.polygon([(0, H), (0, H - 60), (W * 0.24, H - 60), (W * 0.18, H)], fill=ink)
        d.polygon([(W, 0), (W, 60), (W * 0.76, 60), (W * 0.82, 0)], fill=ink)
    elif trim == "dots":
        for x in np.linspace(60, W - 60, 26):
            for y in (30, H - 30):
                d.ellipse((x - 11, y - 11, x + 11, y + 11), fill=ink)
    elif trim == "stripe":
        for k in range(-2, 7):
            for x, s in ((k * 60, 1), (W - k * 60, -1)):
                d.polygon([(x, H), (x + 30 * s, H), (x + 90 * s, 0), (x + 60 * s, 0)], fill=CORAL)
    words(d, (90 if trim != "stripe" else 420, 36, W - (90 if trim != "stripe" else 420), H - 36), text, font, ink, 0.80, 0.03 if font in ("plain", "serif") else 0)
    atlas.paste(c, (i % 2 * W, round(i // 2 * 4096 / 12)))
aged(atlas.resize((2048, 2048), Image.LANCZOS), 0.035).save(T + "signs_wide.png")

# --- Sticking out over the pavement: 4 across, 2 down. Then the tall ones.
BLADES = [("BOOKS", "serif", PINE, BONE), ("BAR", "neon", INK, (255, 130, 90)), ("PIZZA", "slab", CORAL, BONE), ("RECORDS", "plain", INK, CORAL),
          ("TEA", "west", GOLD, INK), ("KEYS", "block", SLATE, GOLD), ("RAMEN", "block", WINE, BONE), ("WAX", "plain", BONE, CORAL)]
atlas = Image.new("RGB", (2048, 2048), INK)
for i, (text, font, back, ink) in enumerate(BLADES):
    c = Image.new("RGB", (512, 1024), back)
    d = ImageDraw.Draw(c)
    d.rectangle((16, 16, 495, 1007), outline=ink, width=8)
    if len(text) <= 5:
        words(d, (70, 70, 442, 954), text, font, ink, 0.96, stacked=True)
    else:
        t = Image.new("RGB", (1024, 512), back)
        words(ImageDraw.Draw(t), (60, 60, 964, 452), text, font, ink, 0.95)
        c.paste(t.rotate(90, expand=True).crop((30, 30, 482, 994)), (30, 30))
    atlas.paste(c, (i % 4 * 512, i // 4 * 1024))
aged(atlas.resize((1024, 1024), Image.LANCZOS), 0.03).save(T + "signs_blade.png")
atlas = Image.new("RGB", (2048, 2048), INK)
for i, (text, font, back, ink) in enumerate([("HOTEL", "block", WINE, (255, 214, 150)), ("CINEMA", "slab", INK, (255, 120, 84)), ("ALDER", "serif", TEAL, BONE), ("GARAGE", "block", SLATE, GOLD)]):
    c = Image.new("RGB", (512, 2048), back)
    d = ImageDraw.Draw(c)
    d.rectangle((20, 20, 491, 2027), outline=ink, width=10)
    words(d, (80, 90, 432, 1958), text, font, ink, 0.98, stacked=True)
    atlas.paste(c, (i * 512, 0))
aged(atlas.resize((1024, 1024), Image.LANCZOS), 0.03).save(T + "signs_tall.png")


# --- Posters, in the style of the village banners.
def shards(d, w, h, colour, seed, n=5):
    r = np.random.default_rng(seed)
    y = -0.1
    for _ in range(n):
        a, b, t = y + r.uniform(0.05, 0.2), y + r.uniform(-0.1, 0.12), r.uniform(0.05, 0.13)
        m = r.uniform(0.35, 0.65)
        d.polygon([(0, a * h), (m * w, (a + b) / 2 * h - t * h * 0.6), (w, b * h), (w, (b + t) * h), (m * 0.9 * w, ((a + b) / 2 + t * 0.4) * h), (0, (a + t * 1.3) * h)], fill=colour)
        y += 1.15 / n


def peaks(d, w, h, base, colour, cap, seed):
    r = np.random.default_rng(seed)
    pts = [(0, h * base)]
    for x in np.linspace(0, 1, 8):
        pts.append((x * w, h * (base - r.uniform(0.05, 0.30) * (1 if len(pts) % 2 else 0.45))))
    d.polygon(pts + [(w, h * base), (w, h), (0, h)], fill=colour)
    for a, b, c in zip(pts[1:-1], pts[2:], pts[3:] + [pts[-1]]):
        if b[1] < a[1] and b[1] < c[1]:
            q = lambda p, t: (b[0] + (p[0] - b[0]) * t, b[1] + (p[1] - b[1]) * t)
            d.polygon([b, q(a, 0.45), (b[0] - w * 0.01, b[1] + abs(a[1] - b[1]) * 0.30), q(c, 0.45)], fill=cap)


atlas = Image.new("RGB", (2048, 1024), INK)
for i, (back, one, text, ink) in enumerate([(CORAL, BONE, "CITY\nTO\nSUMMIT", INK), (INK, CORAL, "NIGHT\nRIDE", BONE), (SKY, BONE, "FIRST\nTRAM\n5:40", INK), (GOLD, WINE, "HILL\nBOMB", INK)]):
    c = Image.new("RGB", (512, 1024), back)
    d = ImageDraw.Draw(c)
    if i % 2:
        shards(d, 512, 1024, one, i + 3)
    else:
        peaks(d, 512, 1024, 0.80, SLATE if i else INK, one, i + 8)
    if i % 2:
        d.rectangle((0, 560, 512, 1024), fill=back)
    words(d, (30, 40, 482, 470) if i % 2 == 0 else (30, 590, 482, 990), text, "plain", ink if i % 2 or i else BONE, 0.95)
    atlas.paste(c, (i * 512, 0))
aged(atlas.resize((1024, 512), Image.LANCZOS), 0.02).save(T + "posters.png")
atlas = Image.new("RGB", (2048, 1936), INK)
for i in range(2):
    c = Image.new("RGB", (2048, 968), CORAL if i == 0 else SLATE)
    d = ImageDraw.Draw(c)
    if i == 0:
        shards(d, 2048, 968, BONE, 5, 4)
        d.polygon([(0, 0), (1240, 0), (980, 968), (0, 968)], fill=INK)
        words(d, (80, 120, 1010, 600), "SLUSH", "plain", BONE, 1.0)
        words(d, (90, 650, 960, 850), "RIDE THE CITY", "plain", CORAL, 0.95, 0.04)
    else:
        peaks(d, 2048, 968, 0.72, INK, BONE, 21)
        words(d, (120, 60, 1928, 420), "NORTHLINE", "plain", BONE, 0.92, 0.02)
        words(d, (120, 780, 1928, 930), "THE MOUNTAIN IS 40 MINUTES AWAY", "plain", CORAL, 0.92, 0.03)
    atlas.paste(c, (0, i * 968))
aged(atlas.resize((1024, 968), Image.LANCZOS), 0.02).save(T + "billboards.png")

c = Image.new("RGB", (4096, 384), INK)
d = ImageDraw.Draw(c)
for k in range(9):       # a coral shard either side
    for x, s in ((k * 92 - 40, 1), (4096 - k * 92 + 40, -1)):
        d.polygon([(x, 384), (x + 52 * s, 384), (x + 160 * s, 0), (x + 108 * s, 0)], fill=CORAL if k % 3 else BONE)
words(d, (1000, 20, 3096, 364), "DOWNTOWN   FINISH", "plain", BONE, 0.95, 0.03)
aged(c.resize((2048, 192), Image.LANCZOS), 0.02).save(T + "finish.png")
c = Image.new("RGB", (2048, 832), BONE)
d = ImageDraw.Draw(c)
d.polygon([(0, 832), (0, 610), (900, 480), (2048, 560), (2048, 832)], fill=CORAL)
d.polygon([(0, 610), (0, 560), (900, 430), (2048, 510), (2048, 560), (900, 480)], fill=INK)
words(d, (120, 40, 1928, 420), "Snowline Bread", "script", INK, 0.92)
aged(c.resize((1024, 416), Image.LANCZOS), 0.03).save(T + "van_side.png")
c = Image.new("RGB", (1024, 352), CORAL)
d = ImageDraw.Draw(c)
words(d, (40, 30, 984, 322), "SLUSH", "plain", BONE, 0.95, 0.02)
d.polygon([(0, 352), (0, 260), (150, 352)], fill=INK)
d.polygon([(1024, 0), (1024, 92), (874, 0)], fill=INK)
aged(c.resize((512, 176), Image.LANCZOS), 0.02).save(T + "race_banner.png")

# --- A mural for a bare wall, worn through to the brick.
S = 2048
c = Image.new("RGB", (S, S), SLATE)
d = ImageDraw.Draw(c)
d.ellipse((S * 0.46, S * 0.10, S * 0.90, S * 0.54), fill=CORAL)
peaks(d, S, S, 0.66, INK, BONE, 33)
shards(d, S, S, CORAL, 14, 2)
peaks(d, S, S, 0.86, (70, 88, 110), BONE, 41)
d.polygon([(0, S), (0, S * 0.86), (S, S * 0.72), (S, S)], fill=BONE)
words(d, (S * 0.05, S * 0.80, S * 0.95, S * 0.99), "SLUSH", "plain", INK, 0.92)
a = np.asarray(c.resize((1024, 1024), Image.LANCZOS)).astype(float)
n = lambda s: (lambda q: q / q.std())(gaussian_filter(rng.standard_normal((1024, 1024)), s))
wear = np.clip(1.08 - 0.75 * np.clip(n(2.0) - 1.1, 0, 1) - 0.6 * np.clip(n(16) - 1.0, 0, 1) - 0.35 * np.clip(n((40, 2)) - 1.2, 0, 1), 0, 1)
a *= (1 + 0.04 * n(20))[..., None]
Image.fromarray(np.dstack([a, wear * 245]).clip(0, 255).astype("uint8")).save(T + "mural.png")
