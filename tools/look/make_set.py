"""Models the Northline stairs, rail and walls. python make_set.py <repo>

x is right, y is ahead, z is up, in metres. The mockup's camera sits at (0, 0, 1.4)
and the plaza is z = 0.
"""
import sys, os
sys.path.insert(0, os.path.dirname(__file__))
import numpy as np
import bpy
from kit import *

REPO = sys.argv[-1]
reset()
rng = np.random.default_rng(7)

# --- Steps: seven broad ones down from the camera, five up to the plaza.
DOWN = [(2.6 + i * 1.25, 0.40 - 0.143 * i) for i in range(8)]   # (start, height)
UP0, UP_TREAD, UP_RISE = 12.5, 0.78, 0.12
LOW = -0.60
UP = [(UP0 + i * UP_TREAD, LOW + UP_RISE * (i + 1)) for i in range(5)]
LEFT, RIGHT = -2.2, 8.4


def step_height(y):
    y = np.asarray(y, float)
    h = np.full(y.shape, 0.40)
    for y0, z in DOWN[1:]:
        h = np.where(y >= y0, z, h)
    h = np.where(y >= DOWN[-1][0], LOW, h)
    for y0, z in UP:
        h = np.where(y >= y0, z, h)
    return h


stone = Build("stairs")
edges = [-6.0] + [d[0] for d in DOWN[1:]] + [u[0] for u in UP] + [17.6]
for a, b in zip(edges[:-1], edges[1:]):
    z = float(step_height((a + b) / 2))
    x = LEFT
    while x < RIGHT - 0.1:      # poured in sections, with a joint between
        w = min(rng.uniform(2.3, 2.9), RIGHT - x)
        if RIGHT - x - w < 0.8:
            w = RIGHT - x
        stone.box("concrete", (x + 0.006, a, z - 0.7), (x + w - 0.006, b + 0.03, z))
        x += w

# --- The tall wall on the left, in panels.
W = -2.2
y = -4.2
for i in range(5):
    h = 3.34 - 0.0 * i
    stone.box("concrete_wall", (W - 0.5, y + 0.008, -1.2), (W, y + 2.24 - 0.008, h))
    for zz in (0.75, 2.1):
        for yy in (0.45, 1.79):
            c = np.array([W + 0.001, y + yy, zz])
            stone.tube("dark", [c - [0.02, 0, 0], c + [0.002, 0, 0]], 0.017, 10)
    y += 2.24
TALL_END = y            # 7.0
# Behind the camera the wall turns the corner and closes off the run-in.
for x0 in np.arange(-36.88, -2.8, 2.86):
    stone.box("concrete_wall", (x0 + 0.008, -4.7, -1.2), (min(x0 + 2.852, W - 0.008), -4.2, 3.34))
low_top = [(y0, 2.50 - 0.05 * i) for i, y0 in enumerate(np.linspace(TALL_END, TALL_END + 5.6, 4)[:-1])]
for y0, top in low_top:
    stone.box("concrete_wall", (W - 0.42, y0 + 0.008, -1.4), (W + 0.02, y0 + 5.6 / 3 - 0.008, top))
LOW_END = TALL_END + 5.6

# --- The Northline Village wall on the right.
a, b = np.array([5.55, 11.2]), np.array([4.25, 6.1])
yaw = math.atan2(*(b - a)[::-1])
L = float(np.linalg.norm(b - a))


def along(s, back, z):
    d = (b - a) / L
    n = np.array([-d[1], d[0]])
    p = a + d * s + n * back
    return [p[0], p[1], z]


def slab(build, mat, s0, s1, t0, t1, z0, z1):
    v = [along(s0, t0, z0), along(s1, t0, z0), along(s1, t1, z0), along(s0, t1, z0),
         along(s0, t0, z1), along(s1, t0, z1), along(s1, t1, z1), along(s0, t1, z1)]
    v = np.array(v)
    f = [(0, 1, 2, 3), (4, 7, 6, 5), (0, 4, 5, 1), (1, 5, 6, 2), (2, 6, 7, 3), (3, 7, 4, 0)]
    uv = []
    flat = np.array([[s0, z0], [s1, z0], [s1, z0], [s0, z0], [s0, z1], [s1, z1], [s1, z1], [s0, z1]])
    for q in f:
        uv.append([tuple(flat[k]) if q not in (f[0], f[1]) else (v[k][0], v[k][1]) for k in q])
    build.add(mat, v, f, uv)


for i in range(3):
    slab(stone, "concrete_wall", i * L / 3 + 0.006, (i + 1) * L / 3 - 0.006, 0, 0.5, -1.4, 2.30)
slab(stone, "concrete_wall", -1.5, -0.02, 0.12, 1.1, -1.4, 1.22)
stone.box("concrete_wall", (8.4, 11.6, -1.4), (8.95, 17.2, 0.34))

objs = stone.finish(bevel={"concrete": 0.018, "concrete_wall": 0.02})

# --- The rail: down along the steps, then up with them.
steel = Build("rail")


def bend(points, r=0.22, n=8):
    out = [np.array(points[0], float)]
    for p, q, s in zip(points[:-2], points[1:-1], points[2:]):
        p, q, s = (np.array(k, float) for k in (p, q, s))
        u, v = (p - q) / np.linalg.norm(p - q), (s - q) / np.linalg.norm(s - q)
        for t in np.linspace(0, 1, n):
            out.append((1 - t) ** 2 * (q + u * r) + 2 * t * (1 - t) * q + t * t * (q + v * r))
    out.append(np.array(points[-1], float))
    return np.array(out)


def rail_at(y):
    if y <= 12:
        k = (y - 1.5) / 10.5
        return np.array([-0.89 + 1.15 * k, y, 1.50 - 0.75 * k])
    k = (y - 12) / 5
    return np.array([0.26 + 1.48 * k, y, 0.75 + 0.37 * k])


def dense(path, gap=0.25):
    out = [path[0]]
    for p, q in zip(path[:-1], path[1:]):
        n = max(1, int(np.linalg.norm(q - p) / gap))
        out += [p + (q - p) * (i + 1) / n for i in range(n)]
    return np.array(out)


top = bend([rail_at(1.5) - [0, 0, 1.4], rail_at(1.5), rail_at(12), rail_at(17), rail_at(17) - [0, 0, 1.4]], 0.13)
steel.tube("steel", dense(top), 0.046, 24)
for y0 in (2.77, 4.5, 6.9, 9.3, 11.95):
    p = rail_at(y0)
    steel.tube("steel", [p - [0, 0, 0.01], [p[0], p[1], step_height(y0) - 0.05]], 0.034, 16)
    steel.tube("steel", [[p[0], p[1], step_height(y0) - 0.05], [p[0], p[1], step_height(y0) + 0.012]], 0.085, 20)
    steel.tube("steel", [p - [0, 0, 0.075], p - [0, 0, 0.045]], 0.043, 16)
low = [rail_at(y0) - [0, 0, 0.78] for y0 in (12.1, 16.95)]
steel.tube("steel", low, 0.018, 10)
for y0 in np.arange(12.6, 17.0, 0.62):
    p = rail_at(y0)
    steel.tube("steel", [p, [p[0], p[1], step_height(y0) - 0.05]], 0.02, 10)
# Handrail on the left wall.
h0, h1 = np.array([W + 0.22, TALL_END + 0.15, 2.25]), np.array([W + 0.22, LOW_END + 1.0, 1.98])
steel.tube("steel", dense(bend([h0 - [0, 0, 1.9], h0, h1, h1 - [0, 0, 2.0]], 0.14)), 0.034, 16)
for k in np.linspace(0.27, 0.8, 3):
    p = h0 + (h1 - h0) * k
    steel.tube("steel", [p, [p[0], p[1], step_height(p[1]) - 0.05]], 0.024, 12)
objs += steel.finish()

# --- Snow on everything.
snow = Build("snow")
snow.snow_cap([[-36.8, -4.45, 3.34], [W + 0.02, -4.45, 3.34]], 0.62, 0.20, 5)
snow.snow_cap([[W - 0.25, -4.2, 3.34], [W - 0.25, TALL_END, 3.34]], 0.62, 0.21, 1)
for i, (y0, t) in enumerate(low_top):
    snow.snow_cap([[W - 0.2, y0, t], [W - 0.2, y0 + 5.6 / 3, t]], 0.54, 0.19, 2 + i)
snow.snow_cap([along(-0.03, 0.25, 2.30), along(L + 0.03, 0.25, 2.30)], 0.62, 0.20, 6)
snow.snow_cap([along(-1.52, 0.6, 1.22), along(0.0, 0.6, 1.22)], 1.06, 0.17, 7)
snow.snow_cap([[8.68, 11.6, 0.34], [8.68, 17.2, 0.34]], 0.62, 0.16, 8)
# A thin crust left on the climbing part of the rail.
snow.snow_cap([rail_at(12.4) + [0, 0, 0.038], rail_at(16.6) + [0, 0, 0.038]], 0.07, 0.022, 9, step=0.03)

near = list(np.arange(2.0, 11.6, 0.055)) + list(np.arange(11.6, 18.5, 0.045))
far = list(18.5 + np.cumsum(np.geomspace(0.05, 1.3, 210)))
ys = [-6, -5.8, -5, -4.72, -4.5, -4, -2, 0, 1] + near + [v for v in far if v < 100]
for y0, _ in UP:                    # keep the risers bare
    ys = [v for v in ys if not y0 - 0.04 < v < y0 + 0.075] + [y0 - 0.006, y0 + 0.03, y0 + 0.07]
ys = np.array(sorted(ys))
xs = np.concatenate([-np.cumsum(np.geomspace(0.09, 3.0, 52))[::-1] - 3.0, np.arange(-3.0, 9.2, 0.05),
                     9.2 + np.cumsum(np.geomspace(0.07, 2.6, 62))])
X, Y = np.meshgrid(xs, ys)
S = step_height(Y)
lumps = 0.6 * noise(X, Y, 0.9, 11) + 0.4 * noise(X, Y, 0.33, 12)
thick = 0.055 + 0.030 * lumps
# Boots and wind clear the front of each step.
for y0, _ in UP + DOWN[1:]:
    edge = np.exp(-np.clip(Y - y0, 0, 9) / 0.10) * (Y >= y0)
    thick -= edge * (0.075 + 0.030 * noise(X, Y, 0.5, 13))
# A trodden line down the middle, deeper drifts at the sides.
path = np.exp(-((X - 3.6 - 0.5 * np.sin(Y * 0.5)) / 1.5) ** 2) * (Y > 11)
thick -= 0.030 * path
drift = 0.42 * np.exp(-np.clip(X - LEFT, 0, 9) / 0.34) + 0.36 * np.exp(-np.clip(7.9 - X, 0, 9) / 0.5) * (Y > 11.5)
edge_x = np.interp(Y, [b[1], a[1]], [b[0], a[0]])
drift += 0.62 * np.exp(-np.clip(edge_x - X, 0, 9) / 0.42) * (Y < 12.3) * (Y > 5)
thick += 0.72 * drift * (1 + 0.16 * noise(X, Y, 1.6, 24) + 0.07 * lumps)
stairs = S + thick
# The plaza: lumpy, trodden, with soft wheel and boot lines.
flat = 0.07 + 0.024 * noise(X, Y, 2.4, 14) + 0.018 * noise(X, Y, 0.55, 15) + 0.012 * noise(X, Y, 0.2, 16)
for k, (x0, bendy) in enumerate([(2.5, 5.0), (4.5, -3.0), (8.5, 4.0), (14, -7), (-1.0, 3.0), (20, 5)]):
    line = x0 + bendy * np.sin(Y / 21 + k) + 0.25 * noise(Y, Y * 0 + k * 9, 3.0, 17)
    flat -= (0.038 + 0.018 * noise(X, Y, 0.4, 18)) * np.exp(-((X - line) / 0.55) ** 2)
    flat += 0.024 * np.exp(-((np.abs(X - line) - 0.95) / 0.28) ** 2) * (1 + 0.5 * noise(X, Y, 0.5, 19))
flat += 0.25 * smooth(40, 95, Y) * 0
Z = np.where(Y < 17.0, stairs, flat)
mix = smooth(16.4, 17.6, Y)
Z = np.where((Y > 16.4) & (Y < 17.6), stairs * (1 - mix) + flat * mix, Z)
# Banks behind the walls.
bank_l = 2.52 + 0.30 * (W - 0.4 - X) + 0.14 * noise(X, Y, 3.0, 20) + 0.05 * noise(X, Y, 0.8, 21)
bank_l = np.minimum(bank_l, 9 + 0.4 * noise(X, Y, 3.0, 20)) * (0.12 + 0.88 * smooth(30, 12.4, Y))
bank_l = np.minimum(bank_l, 3.15 + 6 * smooth(1, 14, Y))      # stay below the wall behind the camera
Z = np.where(X < W - 0.38, np.where(Y < 60, np.maximum(bank_l, flat), flat), Z)
right = np.interp(Y, [-6, b[1], a[1], a[1] + 0.05, 11.7, 17.2], [b[0], b[0] + .25, a[0] + .25, 6.9, 8.6, 8.6])
bank_r = (1.0 - 0.75 * smooth(9, 17, Y)) + 0.10 * noise(X, Y, 2.0, 22) + 0.05 * noise(X, Y, 0.6, 23)
Z = np.where((X > right) & (Y < 17.6), bank_r, Z)
# Behind the camera the run-in takes over (northline.gd): tuck this edge under it.
Z = np.where((X < W - 0.1) & (Y < -4.6), 0.1, Z)
Z = np.where(Y < -5.9, Z - 0.5, Z)
snow.sheet("snow_ground", X, Y, Z)

# Loose lumps kicked up along the walls and steps.
ico = bpy.data.meshes.new("ico")
bm = bmesh.new()
bmesh.ops.create_icosphere(bm, subdivisions=2, radius=1)
iv = np.array([v.co[:] for v in bm.verts])
jf = [tuple(v.index for v in f.verts) for f in bm.faces]
bm.free()
for i in range(520):
    kind = rng.random()
    if kind < 0.45:
        px, py = LEFT + abs(rng.normal(0.25, 0.4)), rng.uniform(5, 17)
    elif kind < 0.75:
        px, py = rng.uniform(5.2, 8.0), rng.uniform(11.5, 18.5)
    else:
        px, py = rng.uniform(-2, 9), rng.uniform(12, 24)
    r = rng.lognormal(-3.5, 0.55)
    ix, iy = np.searchsorted(xs, px), np.searchsorted(ys, py)
    z = Z[min(iy, len(ys) - 1), min(ix, len(xs) - 1)]
    v = iv * (1 + 0.22 * noise(iv[:, 0] * 2 + i * 3, iv[:, 1] * 2 + iv[:, 2] * 3, 1.3, 5))[:, None]
    v = v * r * np.array([rng.uniform(0.8, 1.3), rng.uniform(0.8, 1.3), 0.75]) + [px, py, z + r * 0.3]
    snow.add("snow", v, jf, None, True)
objs += snow.finish()
bpy.ops.wm.save_as_mainfile(filepath=REPO + "/art/blender/stairs.blend", compress=True)
export(REPO + "/art/models/stairs.glb")
print("stairs", sum(len(o.data.polygons) for o in objs), "faces")
