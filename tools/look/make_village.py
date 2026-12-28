"""Models Northline village: lodges, banners, lamps, people and the chairlift.

python make_village.py <repo>    Same axes as make_set.py.
"""
import sys, os
sys.path.insert(0, os.path.dirname(__file__))
import numpy as np
import bpy
from kit import *
from people import figure

REPO = sys.argv[-1]
reset()
rng = np.random.default_rng(21)
FOCAL = 1191.0


def spot(px, py, d):
    """Where a mockup pixel is, d metres ahead."""
    return np.array([(px - 768) / FOCAL * d, d, 1.4 + (405 - py) / FOCAL * d])


town = Build("lodges")
snow = Build("village_snow")


class Frame:
    """Local axes for one building: u along the front, v back into it, z up."""

    def __init__(self, x, y, yaw):
        self.o, self.c, self.s = np.array([x, y]), math.cos(yaw), math.sin(yaw)

    def __call__(self, u, v, z):
        return [self.o[0] + u * self.c - v * self.s, self.o[1] + u * self.s + v * self.c, z]

    def block(self, mat, u0, u1, v0, v1, z0, z1, z1r=None, z0r=None, build=town):
        """A box whose right side may be taller, for sloping roofs."""
        z1r = z1 if z1r is None else z1r
        z0r = z0 if z0r is None else z0r
        v = [self(u0, v0, z0), self(u1, v0, z0r), self(u1, v1, z0r), self(u0, v1, z0),
             self(u0, v0, z1), self(u1, v0, z1r), self(u1, v1, z1r), self(u0, v1, z1)]
        build.prism(mat, v)


def pane(f, u0, u1, v, z0, z1, z1r=None):
    z1r = z1 if z1r is None else z1r
    q = np.array([f(u0, v, z0), f(u1, v, z0), f(u1, v, z1r), f(u0, v, z1)])
    town.add("window", q, [(0, 1, 2, 3)], [[(0, 0), (1, 0), (1, 1), (0, 1)]])


def side_pane(f, u, v0, v1, z0, z1):
    q = np.array([f(u, v0, z0), f(u, v1, z0), f(u, v1, z1), f(u, v0, z1)])
    town.add("window", q, [(0, 1, 2, 3)], [[(0, 0), (1, 0), (1, 1), (0, 1)]])


def bulbs(points):
    for p in points:
        p = np.asarray(p)
        r = 0.055
        v = [p + [r, 0, 0], p + [0, r, 0], p - [r, 0, 0], p - [0, r, 0], p + [0, 0, r], p - [0, 0, r]]
        town.add("bulb", v, [(0, 1, 4), (1, 2, 4), (2, 3, 4), (3, 0, 4), (1, 0, 5), (2, 1, 5), (3, 2, 5), (0, 3, 5)], None, True)


def lodge(x, y, z, w, d, left, right, floors=1, yaw=0.0, over=1.5, bays=None, storey=3.1, lit=0.9, chimney=None):
    """A timber lodge with one low sloping roof, glazed along the front."""
    f = Frame(x, y, yaw)
    top = lambda u: left + (right - left) * (u + w / 2) / w
    a, b = -w / 2, w / 2
    f.block("concrete_wall", a - 0.4, b + 0.4, -0.5, d + 0.4, z - 5, z + 0.35)
    f.block("timber", a, a + 0.3, 0, d, z, z + top(a), z + top(a + 0.3))
    f.block("timber", b - 0.3, b, 0, d, z, z + top(b - 0.3), z + top(b))
    f.block("timber", a, b, d - 0.3, d, z, z + left, z + right)
    f.block("dark", a + 0.3, b - 0.3, 0.9, 1.0, z, z + left - 0.2, z + right - 0.2)
    bays = bays or max(2, round(w / 2.7))
    us = np.linspace(a, b, bays + 1)
    for u in us:
        f.block("timber", u - 0.13, u + 0.13, -0.22, 0.16, z, z + top(u) - 0.05)
    level = z + 0.35
    n = 0
    while level < z + max(left, right) - 1.1:
        hi = level + storey
        for u0, u1 in zip(us[:-1], us[1:]):
            t0, t1 = z + top(u0) - 0.35, z + top(u1) - 0.35
            h0, h1 = min(hi - 0.35, t0), min(hi - 0.35, t1)
            if min(h0, h1) < level + 0.9:
                f.block("timber", u0, u1, 0.0, 0.12, level, t0 + 0.2, t1 + 0.2)
                continue
            f.block("timber", u0, u1, -0.02, 0.10, level, level + (0.75 if n else 0.45))
            sill = level + (0.75 if n else 0.45)
            if rng.random() < lit:
                pane(f, u0 + 0.14, u1 - 0.14, 0.05, sill, h0, h1)
            else:
                f.block("timber", u0, u1, 0.0, 0.12, sill, h0, h1)
            m = (u0 + u1) / 2
            f.block("dark", m - 0.035, m + 0.035, -0.03, 0.06, sill, (h0 + h1) / 2)
            bar = sill + (min(h0, h1) - sill) * 0.68
            f.block("dark", u0, u1, -0.03, 0.06, bar - 0.03, bar + 0.03)
        end = us[-1] if z + right > hi else None
        reach = b if z + right > hi - 0.2 else a + w * (hi - z - left) / max(right - left, 1e-3)
        start = a if z + left > hi - 0.2 else max(a, a + w * (hi - z - left) / max(right - left, 1e-3))
        if start < b - 1 and hi < z + max(left, right) - 1:
            f.block("timber", start, b, -0.30, 0.2, hi - 0.35, hi)
            f.block("timber", start, b, -1.5, 0.0, hi - 0.12, hi + 0.02)       # balcony
            f.block("timber", start, b, -1.52, -1.44, hi + 0.92, hi + 1.0)
            for u in np.arange(start, b, 0.42):
                f.block("dark", u, u + 0.05, -1.5, -1.46, hi, hi + 0.95)
            snow.snow_cap([f(start, -1.48, hi + 1.0), f(b, -1.48, hi + 1.0)], 0.16, 0.10, int(x * 7) % 90, step=0.3)
        level = hi
        n += 1
    for v0 in np.arange(1.8, d - 1.5, 3.0):       # side windows
        side_pane(f, b + 0.02, v0, v0 + 1.7, z + 1.1, z + 2.7)
        side_pane(f, a - 0.02, v0 + 1.7, v0, z + 1.1, z + 2.7)
    # Roof slab, fascia, rafters and a deep quilt of snow.
    s = (right - left) / w
    lo, hi_ = left - s * over, right + s * over
    f.block("timber", a - over, b + over, -over, d + 0.8, z + lo, z + lo + 0.34, z + hi_ + 0.34, z + hi_)
    f.block("dark", a - over - 0.03, b + over + 0.03, -over - 0.06, -over, z + lo - 0.05, z + lo + 0.38, z + hi_ + 0.38, z + hi_ - 0.05)
    for u in np.linspace(a - over + 0.3, b + over - 0.3, int(w / 1.1)):
        zz = z + left + s * (u - a)
        f.block("timber", u - 0.07, u + 0.07, -over + 0.05, 0.1, zz - 0.2, zz + 0.02)
    quilt(f, a - over, b + over, -over, d + 0.8, z + lo + 0.34, z + hi_ + 0.34, 0.55, seed=int(abs(x * 13)) % 500)
    bulbs([f(u, -over + 0.12, z + left + s * (u - a) - 0.16) for u in np.arange(a - over + 0.4, b + over - 0.3, 0.9)])
    if chimney is not None:
        t = z + left + s * (chimney - a)
        f.block("concrete_wall", chimney - 0.6, chimney + 0.6, d * 0.5, d * 0.5 + 1.0, t, t + 2.1)
        snow.snow_cap([f(chimney - 0.62, d * 0.5 + 0.5, t + 2.1), f(chimney + 0.62, d * 0.5 + 0.5, t + 2.1)], 1.05, 0.3, 5, step=0.15)


def quilt(f, u0, u1, v0, v1, zl, zr, thick, seed=0, step=0.45):
    """Roof snow, rolled over at the eaves."""
    nu, nv = max(8, int((u1 - u0) / step)), max(8, int((v1 - v0) / step))
    ease = lambda n: np.concatenate([[0, 0.004, 0.018, 0.05], np.linspace(0.09, 0.91, n), [0.95, 0.982, 0.996, 1]])
    U, V = np.meshgrid(ease(nu), ease(nv))
    lu, lv = (u1 - u0), (v1 - v0)
    edge = np.minimum(np.minimum(U, 1 - U) * lu, np.minimum(V, 1 - V) * lv)
    r = thick * 1.0
    puff = np.sqrt(np.clip(1 - (1 - np.clip(edge / r, 0, 1)) ** 2, 0, 1))
    X, Y = u0 - 0.10 + U * (lu + 0.2), v0 - 0.16 + V * (lv + 0.2)
    H = thick * puff * (1 + 0.20 * noise(X + seed, Y, 3.2, 31) + 0.09 * noise(X + seed, Y, 0.9, 32))
    H = np.where(edge <= 0, -0.05, H)
    Z = zl + (zr - zl) * U + H
    P = np.array([f(p, q, 0) for p, q in zip(X.ravel(), Y.ravel())])
    snow.sheet("snow", P[:, 0].reshape(X.shape), P[:, 1].reshape(X.shape), Z)


def pavilion(x, y, z, r, h, sides=8, rise=1.5, over=1.4, turn_=0.2, storeys=1):
    """A many-sided glazed room with a low pointed roof."""
    ang = np.arange(sides + 1) / sides * 2 * math.pi + turn_
    ring = lambda rr, zz: np.stack([x + rr * np.cos(ang), y + rr * np.sin(ang), np.full(sides + 1, zz)], 1)
    town.tube("concrete_wall", [[x, y, z - 6], [x, y, z + 0.4]], r + 0.35, sides)
    for a0, a1 in zip(ang[:-1], ang[1:]):
        p, q = np.array([math.cos(a0), math.sin(a0)]) * r, np.array([math.cos(a1), math.sin(a1)]) * r
        yaw = math.atan2(*(q - p)[::-1])
        f = Frame(x + p[0], y + p[1], yaw)
        L = float(np.linalg.norm(q - p))
        for k in range(storeys):
            base = z + 0.4 + k * (h / storeys)
            t = z + 0.4 + (k + 1) * (h / storeys)
            f.block("timber", 0, L, -0.08, 0.08, base, base + 0.55)
            for i in range(2):
                u0, u1 = L * i / 2 + 0.1, L * (i + 1) / 2 - 0.1
                town.add("window", np.array([f(u1, 0, base + 0.55), f(u0, 0, base + 0.55), f(u0, 0, t - 0.4), f(u1, 0, t - 0.4)]),
                         [(0, 1, 2, 3)], [[(0, 0), (1, 0), (1, 1), (0, 1)]])
            f.block("dark", L / 2 - 0.05, L / 2 + 0.05, -0.10, 0.10, base, t)
            f.block("timber", 0, L, -0.14, 0.14, t - 0.42, t)
            f.block("timber", -0.15, 0.15, -0.18, 0.18, base, t)
    e, top = z + 0.4 + h, z + 0.4 + h + rise
    ro = r + over
    outer, under, tip = ring(ro, e), ring(ro, e + 0.34), np.array([[x, y, top + 0.3]])
    inner = ring(r - 0.2, e + 0.12)
    for i in range(sides):
        town.add("timber", [outer[i], outer[i + 1], inner[i + 1], inner[i]], [(0, 1, 2, 3)])
        town.add("dark", [outer[i], outer[i + 1], under[i + 1], under[i]], [(0, 3, 2, 1)])
    rr = np.array([0, 0.25, 0.5, 0.75, 0.88, 0.95, 0.985, 1.0, 1.005])
    lift = np.array([1, 1, 1, 1, 0.95, 0.8, 0.5, 0.2, -0.1]) * 0.5
    aa = np.linspace(0, 2 * math.pi, 49)
    A, Q = np.meshgrid(aa + turn_, rr)
    flat = np.cos(math.pi / sides) / np.cos(np.mod(A - turn_, 2 * math.pi / sides) - math.pi / sides)
    R_ = Q * (ro + 0.12) * flat
    X, Y = x + R_ * np.cos(A), y + R_ * np.sin(A)
    Z = e + 0.34 + (rise) * (1 - Q) + lift[:, None] * (1 + 0.16 * noise(X, Y, 2.4, 33))
    snow.sheet("snow", X[::-1], Y[::-1], Z[::-1])
    bulbs([[x + (ro - 0.15) * math.cos(t), y + (ro - 0.15) * math.sin(t), e - 0.08] for t in np.linspace(0, 6.28, sides * 6)])


# --- The lodges, left to right as the mockup shows them.
lodge(16.2, 74, 0.3, 21, 13, 5.2, 9.4, yaw=0.10, chimney=4.0)
lodge(27.0, 84, 1.6, 15, 12, 6.0, 9.2, yaw=0.02)
pavilion(19.0, 60, 0.2, 5.0, 3.5, turn_=0.35)
lodge(39.0, 92, 5.0, 23, 14, 9.6, 12.2, yaw=-0.10, chimney=-5.0, storey=3.3)
lodge(38.5, 78, 3.0, 17, 11, 4.6, 7.0, yaw=-0.06)
lodge(27.2, 61, 0.4, 9.5, 8, 4.3, 5.1, yaw=-0.12, over=1.2)
pavilion(28.6, 49.5, 6.9, 5.2, 4.2, sides=8, rise=1.7, over=1.7, turn_=0.1)
lodge(-9.5, 92, 0.6, 15, 10, 4.2, 5.6, yaw=0.15)

# The bell tower.
tx, ty = 45.5, 97.0
f = Frame(tx, ty, 0.2)
f.block("timber", -1.4, 1.4, -1.4, 1.4, 4, 19.0)
f.block("dark", -1.7, 1.7, -1.7, 1.7, 19.0, 19.35)
town.add("dark", [f(-1.5, -1.5, 19.3), f(1.5, -1.5, 19.3), f(1.5, 1.5, 19.3), f(-1.5, 1.5, 19.3), f(0, 0, 25.0)],
         [(0, 1, 4), (1, 2, 4), (2, 3, 4), (3, 0, 4)])
town.tube("dark", [f(0, 0, 24.6), f(0, 0, 26.6)], 0.07, 6)


# --- Banners, lamps and planters on the plaza.
def banner(x, y, w, h, low, yaw=0.0, seed=0):
    f = Frame(x, y, yaw)
    town.tube("dark", [f(0, 0, -0.2), f(0, 0, low + h + 0.5)], 0.055, 10)
    for z in (low + h + 0.05, low - 0.02):
        town.tube("dark", [f(0, 0, z), f(w + 0.1, 0, z)], 0.025, 8)
    U, V = np.meshgrid(np.linspace(0, 1, 14), np.linspace(0, 1, 30))
    wave = 0.10 * np.sin(U * 5 + V * 4 + seed) * U + 0.05 * np.sin(V * 11 + seed * 2) * U
    P = np.array([f(0.08 + u * w, o, low + v * h) for u, v, o in zip(U.ravel(), V.ravel(), wave.ravel())])
    n = np.arange(U.size).reshape(U.shape)
    q = np.stack([n[:-1, :-1], n[:-1, 1:], n[1:, 1:], n[1:, :-1]], -1).reshape(-1, 4)
    uv = np.stack([U, V], -1).reshape(-1, 2)
    town.add("banner", P, q, uv[q], True)


p = spot(1330, 0, 24.5); banner(p[0], p[1], -0.86, 2.45, 2.1, 0.05, 1)
p = spot(1027, 0, 34); banner(p[0], p[1], -0.72, 2.9, 3.3, 0.35, 2)
p = spot(818, 0, 58); banner(p[0], p[1], 0.62, 2.6, 3.9, 0.1, 3)
p = spot(690, 0, 66); banner(p[0], p[1], 0.62, 2.6, 3.9, -0.1, 4)


def lamp(x, y, h=6.6):
    town.tube("dark", [[x, y, -0.2], [x, y, 0.5]], 0.10, 12)
    town.tube("dark", [[x, y, 0.5], [x, y, h]], 0.055, 10)
    for s in (-1, 1):
        town.tube("dark", [[x, y, h - 0.05], [x + 0.85 * s, y, h + 0.05]], 0.03, 8)
        town.box("dark", (x + 0.85 * s - 0.34, y - 0.12, h - 0.02), (x + 0.85 * s + 0.34, y + 0.12, h + 0.09))
        town.box("lamp", (x + 0.85 * s - 0.28, y - 0.09, h - 0.05), (x + 0.85 * s + 0.28, y + 0.09, h - 0.02))
        snow.snow_cap([[x + 0.85 * s - 0.34, y, h + 0.09], [x + 0.85 * s + 0.34, y, h + 0.09]], 0.24, 0.10, 3, step=0.06)


for px, d in [(1070, 46), (1186, 40), (1246, 52), (942, 64), (870, 78)]:
    p = spot(px, 0, d)
    lamp(p[0], p[1], 6.2 if d < 60 else 5.6)


def planter(x, y, w, h, yaw=0.0):
    f = Frame(x, y, yaw)
    f.block("concrete_wall", -w / 2, w / 2, -w / 2, w / 2, -0.3, h)
    snow.snow_cap([f(-w / 2 - 0.02, 0, h), f(w / 2 + 0.02, 0, h)], w + 0.06, 0.22, int(x * 10) % 60, step=0.09)


for px, d, w in [(1012, 32, 1.45), (1060, 43, 1.5), (1155, 50, 1.6), (905, 60, 1.5), (1290, 23.5, 1.7), (780, 70, 1.5)]:
    p = spot(px, 0, d)
    planter(p[0], p[1], w, 0.85, rng.uniform(-0.15, 0.15))
for px, d in [(852, 52), (700, 56), (1215, 34)]:      # benches
    p = spot(px, 0, d)
    f = Frame(p[0], p[1], rng.uniform(-0.3, 0.3))
    f.block("timber", -0.95, 0.95, -0.25, 0.25, 0.42, 0.50)
    f.block("timber", -0.95, 0.95, 0.22, 0.28, 0.55, 0.95)
    for u in (-0.8, 0.75):
        f.block("dark", u, u + 0.06, -0.22, 0.28, -0.2, 0.42)
    snow.snow_cap([f(-0.95, 0, 0.5), f(0.95, 0, 0.5)], 0.46, 0.13, 4, step=0.07)

# --- People.
crowd = Build("crowd")
COATS = ["coat_black", "coat_slate", "coat_red", "coat_olive", "coat_sand"]


def person(x, y, z, yaw, coat, pose, seed=0, size=1.0, board=False, legs="trousers"):
    parts = figure(pose, seed)
    place = lambda v: turn(np.asarray(v) * size, yaw) + [x, y, z]
    for name, mat in (("jacket", coat), ("trousers", legs)):
        v, t = parts[name]
        crowd.add(mat, place(v), [tuple(k) for k in t], None, True)
    for v, t in parts["dark"]:
        crowd.add("coat_black", place(v), [tuple(k) for k in t], None, True)
    if board:
        s = pose.get("carry", 1)
        c = np.array([0.34 * s, 0.10, 0.98])
        pts = []
        for t in np.linspace(-1, 1, 13):
            half = 0.135 * (1 - abs(t) ** 7) ** 0.5 * (0.86 + 0.14 * t * t) + 0.004
            for q in (-1, 1):
                pts.append(c + [0.02 * q * 0, 0.76 * t, 0.16 * t + half * q])
        pts = np.array(pts)
        thick = np.concatenate([pts - [0.012, 0, 0], pts + [0.012, 0, 0]])
        n = len(pts)
        fs = []
        for i in range(0, n - 2, 2):
            fs += [(i, i + 1, i + 3, i + 2), (n + i, n + i + 2, n + i + 3, n + i + 1),
                   (i, i + 2, n + i + 2, n + i), (i + 1, n + i + 1, n + i + 3, i + 3)]
        crowd.add("board_far", place(thick), fs, None, False)


walk = [{"stride": 0.8}, {"stride": -0.7}, {"stride": 0.25}, {"stride": 0.0}]
who = [  # mockup x, distance, heading, coat, pose, board
    (1140, 27.5, 0.25, "coat_black", {"stride": 0.45, "carry": -1}, True),
    (1240, 26.0, -0.5, "coat_black", {"stride": -0.5, "carry": 1}, True),
    (1203, 42.0, 0.4, "coat_red", {"stride": 0.5}, False),
    (913, 50.0, 0.2, "coat_black", {"stride": 0.5}, False),
    (1003, 49.0, 2.6, "coat_slate", {"stride": 0.2}, False),
    (1049, 41.0, 0.1, "coat_black", {"stride": 0.0}, False),
    (814, 58.0, 0.6, "coat_slate", {"stride": 0.6}, False),
    (780, 61.0, -0.4, "coat_olive", {"stride": 0.4}, False),
    (825, 58.5, 3.4, "coat_black", {"stride": -0.3}, False),
    (884, 66.0, 1.2, "coat_sand", {"stride": 0.2}, False),
    (930, 69.0, -1.0, "coat_black", {"stride": 0.7}, False),
    (962, 70.0, 0.3, "coat_red", {"stride": 0.4}, False),
    (985, 66.0, 2.0, "coat_slate", {"stride": 0.0}, False),
    (1105, 62.0, 0.8, "coat_black", {"stride": 0.5}, False),
    (720, 63.0, 0.2, "coat_black", {"stride": 0.5}, False),
    (655, 52.0, 0.5, "coat_slate", {"stride": 0.4, "carry": 1}, True),
]
for i, (px, d, yaw, coat, pose, board) in enumerate(who):
    p = spot(px, 0, d)
    person(p[0], p[1], 0.06, yaw, coat, pose, i, rng.uniform(0.95, 1.04), board)

# --- The chairlift.
lift = Build("lift")
base, tower2 = np.array([16.6, 45.0, 15.6]), np.array([28.5, 150.0, 33.0])
way = (tower2 - base) / np.linalg.norm(tower2 - base)
side = np.array([way[1], -way[0], 0])
side /= np.linalg.norm(side)
line = lambda t, s: base + way * t + side * s * 2.7
for s in (-1, 1):
    a, b_, c = line(-60, s), line(np.linalg.norm(tower2 - base), s), None
    ts = np.linspace(0, 1, 40)
    path = a + (b_ - a) * ts[:, None]
    path[:, 2] -= 3.0 * 4 * ts * (1 - ts) * 0.35
    lift.tube("dark", path, 0.045, 6)
    far_ = b_ + np.array([90, 480, 175])
    path = b_ + (far_ - b_) * ts[:, None]
    path[:, 2] -= 14 * 4 * ts * (1 - ts) * 0.5
    lift.tube("dark", path, 0.09, 5)


def pylon(p, h):
    lift.tube("lift_steel", [p - [0, 0, h], p + [0, 0, 0.4]], np.array([0.95, 0.70]), 14)
    lift.tube("lift_steel", [p - side * 3.6 + [0, 0, 0.35], p + side * 3.6 + [0, 0, 0.35]], 0.42, 8)
    for s in (-1, 1):
        c = p + side * 2.7 * s
        lift.tube("dark", [c - way * 1.9 - [0, 0, 0.05], c + way * 1.9 - [0, 0, 0.05]], 0.12, 8)
        for k in np.linspace(-1.7, 1.7, 6):
            lift.tube("dark", [c + way * k - side * 0.09 - [0, 0, 0.12], c + way * k + side * 0.09 - [0, 0, 0.12]], 0.21, 12)


pylon(tower2, 26)
pylon(tower2 + np.array([90, 480, 175]) * 0.42 + [0, 0, -3.5], 24)


def chair(at, riders, yaw):
    """A four-seat chair hanging from the cable."""
    f = Frame(at[0], at[1], yaw)
    z = at[2]
    t = lambda m, pts, r: lift.tube(m, bend_(np.array([f(*q[:2], z + q[2]) for q in pts])), r, 10)
    lift.tube("dark", [f(0, -0.25, z), f(0, 0.25, z)], 0.09, 10)
    t("dark", [(0, 0, 0), (0, 0.05, -0.5), (0, 0.55, -1.0), (0, 0.5, -1.75)], 0.05)
    t("dark", [(-1.15, 0.45, -3.05), (-1.15, 0.5, -1.75), (1.15, 0.5, -1.75), (1.15, 0.45, -3.05)], 0.042)
    for u in (-1.15, 1.15):
        t("dark", [(u, 0.45, -2.95), (u, -0.15, -3.0)], 0.035)
        t("dark", [(u, 0.42, -2.35), (u, -0.42, -2.55), (u, -0.5, -3.35)], 0.024)
    t("dark", [(-1.15, -0.44, -2.56), (1.15, -0.44, -2.56)], 0.026)
    t("dark", [(-0.95, -0.52, -3.38), (0.95, -0.52, -3.38)], 0.026)
    seat = lambda u0, u1, v0, v1, z0, z1: lift.prism("seat", [f(*q[:2], z + q[2]) for q in (
        (u0, v0, z0), (u1, v0, z0), (u1, v1, z0), (u0, v1, z0), (u0, v0, z1), (u1, v0, z1), (u1, v1, z1), (u0, v1, z1))])
    seat(-1.1, 1.1, -0.15, 0.45, -3.08, -2.98)
    seat(-1.1, 1.1, 0.40, 0.50, -2.98, -2.42)
    for i in range(riders):
        u = (i - (riders - 1) / 2) * 0.60
        q = f(u, 0.22, z - 3.0 - 0.80)
        person(q[0], q[1], q[2], yaw + math.pi, COATS[(i * 2 + 1) % 5], {"sit": True}, 30 + i)


def bend_(p, r=0.16):
    if len(p) < 3:
        return p
    out = [p[0]]
    for a, b, c in zip(p[:-2], p[1:-1], p[2:]):
        u, v = (a - b) / np.linalg.norm(a - b), (c - b) / np.linalg.norm(c - b)
        for t in np.linspace(0, 1, 6):
            out.append((1 - t) ** 2 * (b + u * r) + 2 * t * (1 - t) * b + t * t * (b + v * r))
    return np.array(out + [p[-1]])


toward = math.atan2(way[1], way[0]) - math.pi / 2
chair(line(1.5, 1) - [0, 0, 0.9], 3, toward)
for t, s, n in [(38, -1, 0), (70, 1, 2), (72, -1, 0), (100, 1, 0)]:
    chair(line(t, s) - [0, 0, 0.9], n, toward)

objs = town.finish(bevel=None) + snow.finish() + crowd.finish() + lift.finish()
bpy.ops.wm.save_as_mainfile(filepath=REPO + "/art/blender/village.blend", compress=True)
export(REPO + "/art/models/village.glb")
print("village", sum(len(o.data.polygons) for o in objs), "faces,", sorted({m.name for m in bpy.data.materials}))
