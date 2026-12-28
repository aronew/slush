"""Models the pieces downtown is put together from: windows, shops, lamps, cars, people.

python make_street.py <repo>

Every piece is one object, named, standing at the origin. Things that hang on a
wall have it at y = 0 with the street toward -y. Things that stand in the street
point along +y, which is downhill. src/world/downtown_dressing.gd places them.
"""
import sys, os
sys.path.insert(0, os.path.dirname(__file__))
import numpy as np
import bpy
from kit import *
from people import figure

REPO = sys.argv[-1]
reset()
rng = np.random.default_rng(77)
BEVEL = {"concrete": 0.025, "stone": 0.012, "tinted": 0.022, "timber": 0.008, "hazard": 0.02, "plough": 0.035, "steel_plain": 0.006}
made = []
BAY = 3.6           # one shop, or the wall one window sits in
STOREY = 3.3


class Piece(Build):
    def __init__(self, name, bevel=True):
        super().__init__(name)
        self.bevel = bevel

    def __enter__(self):
        return self

    def __exit__(self, *_):
        parts = self.finish(BEVEL if self.bevel else None)
        bpy.ops.object.select_all(action="DESELECT")
        for o in parts:
            o.select_set(True)
        bpy.context.view_layer.objects.active = parts[0]
        bpy.ops.object.convert(target="MESH")
        bpy.ops.object.join()
        ob = bpy.context.view_layer.objects.active
        ob.name = ob.data.name = self.name
        ob.location = (len(made) % 12 * 7.0, len(made) // 12 * 12.0, 0)      # spread out, for looking at
        made.append(ob)

    def pane(self, mat, x0, x1, z0, z1, y, yaw=0.0, about=None):
        """Glass or a sign facing the street, with UVs from 0 to 1."""
        v = np.array([[x0, y, z0], [x1, y, z0], [x1, y, z1], [x0, y, z1]], float)
        self.add(mat, turn(v, yaw, about), [(0, 1, 2, 3)], [[(0, 0), (1, 0), (1, 1), (0, 1)]], True)

    def snow(self, a, b, wide, thick, seed=0, step=0.08):
        self.snow_cap([a, b], wide, thick, seed, step=step)

    def bulb(self, p, r=0.05, mat="bulb"):
        p = np.asarray(p, float)
        v = [p + [r, 0, 0], p + [0, r, 0], p - [r, 0, 0], p - [0, r, 0], p + [0, 0, r], p - [0, 0, r]]
        self.add(mat, v, [(0, 1, 4), (1, 2, 4), (2, 3, 4), (3, 0, 4), (1, 0, 5), (2, 1, 5), (3, 2, 5), (0, 3, 5)], None, True)


# --- Windows. z = 0 is the floor inside.
with Piece("win_sash", False) as p:
    p.box("stone", (-0.82, -0.10, 2.74), (0.82, 0.02, 3.00))
    p.box("stone", (-0.82, -0.17, 0.72), (0.82, 0.02, 0.85))
    for s in (-1, 1):
        p.box("frame", (min(s * 0.60, s * 0.68), -0.07, 0.85), (max(s * 0.60, s * 0.68), 0.02, 2.74))
    for z in (0.85, 1.78, 2.66):
        p.box("frame", (-0.60, -0.055, z), (0.60, 0.02, z + 0.08))
    p.box("frame", (-0.02, -0.045, 1.86), (0.02, 0.0, 2.66))
    p.pane("room", -0.60, 0.60, 0.93, 2.66, -0.012)
    p.snow([-0.80, -0.09, 0.85], [0.80, -0.09, 0.85], 0.15, 0.08, 1)

with Piece("win_arch", False) as p:
    r, z0 = 0.62, 2.10
    a = np.linspace(0, math.pi, 13)
    rim = lambda q, y: np.stack([q * np.cos(a), np.full(13, y), z0 + q * np.sin(a)], 1)
    for i in range(12):       # a ring of stones
        v = [rim(r, -0.09)[i], rim(r, 0.02)[i], rim(r, 0.02)[i + 1], rim(r, -0.09)[i + 1],
             rim(r + 0.24, -0.09)[i], rim(r + 0.24, 0.02)[i], rim(r + 0.24, 0.02)[i + 1], rim(r + 0.24, -0.09)[i + 1]]
        p.prism("stone", v)
    p.box("stone", (-0.13, -0.14, z0 + r - 0.03), (0.13, 0.02, z0 + r + 0.34))
    p.box("stone", (-0.88, -0.18, 0.52), (0.88, 0.02, 0.66))
    for s in (-1, 1):
        p.box("stone", (min(s * r, s * (r + 0.24)), -0.07, 0.66), (max(s * r, s * (r + 0.24)), 0.02, z0))
    glass = np.concatenate([[[-r, -0.012, 0.66], [r, -0.012, 0.66]], rim(r, -0.012)])
    p.add("room", glass, [tuple(range(len(glass)))], None, True)
    p.box("frame", (-0.025, -0.05, 0.66), (0.025, 0.0, z0 + r - 0.03))
    for z in (0.66, z0 - 0.04):
        p.box("frame", (-r, -0.055, z), (r, 0.0, z + 0.08))
    p.snow([-0.86, -0.09, 0.66], [0.86, -0.09, 0.66], 0.16, 0.09, 2)

with Piece("win_loft", False) as p:
    p.box("stone", (-1.62, -0.19, 0.62), (1.62, 0.02, 0.76))
    p.box("stone", (-1.62, -0.07, 2.86), (1.62, 0.02, 3.06))
    p.pane("room", -1.48, 1.48, 0.76, 2.86, -0.012)
    for x in np.linspace(-1.48, 1.48, 7):
        w = 0.045 if abs(abs(x) - 1.48) < 0.01 or abs(x) < 0.01 else 0.02
        p.box("frame", (x - w, -0.06, 0.76), (x + w, 0.0, 2.86))
    for z in (0.76, 1.44, 2.12, 2.80):
        p.box("frame", (-1.48, -0.05, z), (1.48, 0.0, z + 0.045))
    p.snow([-1.60, -0.10, 0.76], [1.60, -0.10, 0.76], 0.17, 0.09, 3)

with Piece("win_bay", False) as p:        # one storey of a bay that sticks out
    out, w, c = 0.72, 1.35, 0.62
    corner = [(-w, 0.02), (-c - 0.12, -out), (c + 0.12, -out), (w, 0.02)]
    deep = lambda z0, z1, mat, g=0.0: p.prism(mat, [[corner[k][0] * (1 + g), corner[k][1] - g * (0 if k in (0, 3) else 1), z] for z in (z0, z1) for k in range(4)])
    deep(-0.10, 0.10, "tinted", 0.07)
    deep(0.10, 0.75, "tinted")
    deep(2.80, 3.20, "tinted")
    for (x0, y0), (x1, y1) in zip(corner[:-1], corner[1:]):
        yaw, long = math.atan2(y1 - y0, x1 - x0), math.hypot(x1 - x0, y1 - y0)
        at = lambda x0_, x1_, y0_, y1_, z0, z1, mat: p.box(mat, (x0 + x0_, y0 + y0_, z0), (x0 + x1_, y0 + y1_, z1), yaw, (x0, y0))
        p.pane("room", x0 + 0.1, x0 + long - 0.1, 0.75, 2.80, y0 + 0.03, yaw, (x0, y0))
        for u in (0.0, long - 0.11):
            at(u, u + 0.11, 0.0, 0.12, 0.75, 2.80, "tinted")
        at(0.1, long - 0.1, 0.0, 0.05, 1.78, 1.84, "tinted")
        at(0.12, long - 0.12, -0.02, 0.03, 0.22, 0.62, "tinted")
    p.snow([-c - 0.1, -out - 0.02, 0.10], [c + 0.1, -out - 0.02, 0.10], 0.13, 0.05, 6)

with Piece("bay_cap", False) as p:
    v = [[-1.5, 0.02, 0], [-0.84, -0.86, 0], [0.84, -0.86, 0], [1.5, 0.02, 0], [-1.5, 0.02, 0.28], [-0.84, -0.86, 0.28], [0.84, -0.86, 0.28], [1.5, 0.02, 0.28]]
    p.prism("tinted", v)
    p.snow([-1.15, -0.38, 0.28], [1.15, -0.38, 0.28], 0.86, 0.20, 9, 0.12)

# --- Street level. z = 0 is the pavement at the uphill end.
def shop_shell(p, seed):
    p.box("concrete_wall", (-1.75, -0.20, -1.7), (1.75, 0.02, 0.10))
    for x in (-1.68, 1.68):
        p.box("tinted", (x - 0.12, -0.24, 0.10), (x + 0.12, 0.02, 2.92))
        p.box("tinted", (x - 0.15, -0.28, 0.10), (x + 0.15, 0.02, 0.42))
    p.box("tinted", (-1.80, -0.26, 2.78), (1.80, 0.02, 3.44))
    p.box("tinted", (-1.86, -0.40, 3.44), (1.86, 0.02, 3.56))
    p.pane("sign_wide", -1.62, 1.62, 2.85, 3.39, -0.275)
    p.snow([-1.84, -0.20, 3.56], [1.84, -0.20, 3.56], 0.38, 0.13, seed)
    for x in (-1.1, 0, 1.1):         # little lamps that light the sign
        p.tube("dark", [[x, -0.38, 3.50], [x, -0.56, 3.56], [x, -0.66, 3.46]], 0.014, 6)
        p.bulb([x, -0.65, 3.42], 0.05, "lamp")


with Piece("shop_middle", False) as p:
    shop_shell(p, 11)
    p.box("tinted", (-1.56, -0.18, 0.10), (-0.52, 0.02, 0.55))
    p.box("tinted", (0.52, -0.18, 0.10), (1.56, 0.02, 0.55))
    p.pane("shop", -1.56, -0.55, 0.55, 2.78, -0.10)
    p.pane("shop", 0.55, 1.56, 0.55, 2.78, -0.10)
    for x in (-0.55, 0.55):
        p.box("tinted", (x - 0.05, -0.18, 0.10), (x + 0.05, 0.02, 2.78))
    p.pane("shop", -0.5, 0.5, 0.35, 2.78, -0.03)
    p.box("tinted", (-0.5, -0.07, 0.10), (0.5, 0.0, 0.35))
    p.box("tinted", (-0.5, -0.07, 2.22), (0.5, 0.0, 2.30))
    p.box("steel_plain", (0.36, -0.14, 0.95), (0.39, -0.11, 1.45))

with Piece("shop_side", False) as p:
    shop_shell(p, 12)
    p.box("tinted", (-1.56, -0.18, 0.10), (0.50, 0.02, 0.48))
    p.pane("shop", -1.56, 0.50, 0.48, 2.78, -0.10)
    for x in (-0.53, 0.52):
        p.box("tinted", (x - 0.035, -0.16, 0.48), (x + 0.035, 0.0, 2.78))
    p.box("tinted", (-1.56, -0.16, 2.18), (0.50, 0.0, 2.25))
    p.pane("shop", 0.60, 1.56, 0.35, 2.78, -0.03)
    p.box("tinted", (0.56, -0.07, 0.10), (1.56, 0.0, 0.35))
    p.box("tinted", (0.56, -0.07, 2.22), (1.56, 0.0, 2.30))
    p.box("steel_plain", (0.68, -0.14, 0.95), (0.71, -0.11, 1.45))

with Piece("doorway", False) as p:
    p.box("concrete_wall", (-0.95, -0.42, -1.4), (0.95, 0.02, 0.10))
    for s in (-1, 1):
        p.box("stone", (s * 0.75 - 0.13, -0.20, 0.10), (s * 0.75 + 0.13, 0.02, 2.95))
    p.box("stone", (-0.98, -0.26, 2.95), (0.98, 0.02, 3.18))
    p.box("stone", (-1.05, -0.40, 3.18), (1.05, 0.02, 3.28))
    p.box("tinted", (-0.55, -0.06, 0.10), (0.55, 0.0, 2.25))
    for x in (-0.27, 0.27):
        p.box("tinted", (x - 0.19, -0.085, 0.25), (x + 0.19, -0.05, 0.95))
    p.pane("room", -0.42, 0.42, 1.10, 2.10, -0.066)
    p.pane("room", -0.55, 0.55, 2.32, 2.90, -0.03)
    p.box("steel_plain", (0.40, -0.13, 0.95), (0.45, -0.06, 1.12))
    for s in (-1, 1):
        p.tube("dark", [[s * 0.75, -0.2, 2.28], [s * 0.75, -0.34, 2.32]], 0.02, 6)
        p.bulb([s * 0.75, -0.36, 2.2], 0.085, "lamp")
    p.snow([-1.04, -0.2, 3.28], [1.04, -0.2, 3.28], 0.40, 0.14, 13)

with Piece("shutter", False) as p:
    p.box("concrete_wall", (-1.72, -0.12, -1.6), (1.72, 0.02, 0.04))
    for s in (-1, 1):
        p.box("steel_plain", (s * 1.62 - 0.08, -0.12, 0.0), (s * 1.62 + 0.08, 0.02, 2.95))
    p.box("dark", (-1.72, -0.30, 2.72), (1.72, 0.02, 3.10))
    for k in range(22):
        z = 0.04 + k * 0.122
        p.prism("tinted", [[-1.54, -0.015, z], [1.54, -0.015, z], [1.54, 0.02, z], [-1.54, 0.02, z],
                           [-1.54, -0.06, z + 0.115], [1.54, -0.06, z + 0.115], [1.54, 0.02, z + 0.115], [-1.54, 0.02, z + 0.115]])
    p.snow([-1.70, -0.14, 3.10], [1.70, -0.14, 3.10], 0.30, 0.12, 14)

with Piece("awning", False) as p:
    n = 14
    U, V = np.meshgrid(np.linspace(0, 1, 29), np.linspace(0, 1, 9))
    X = -1.72 + U * 3.44
    drop = np.where(V < 0.8, V / 0.8, 1.0)
    Y = -0.10 - 1.22 * drop
    Z = 3.02 - 0.62 * drop - 0.05 * np.sin(drop * math.pi) - np.clip(V - 0.8, 0, 1) / 0.2 * (0.20 + 0.03 * np.cos(U * 14 * math.pi) ** 2)
    i = np.arange(U.size).reshape(U.shape)
    q = np.stack([i[:-1, :-1], i[1:, :-1], i[1:, 1:], i[:-1, 1:]], -1).reshape(-1, 4)
    p.add("awning", np.stack([X, Y, Z], -1).reshape(-1, 3), q, np.stack([U * n / 2, V], -1).reshape(-1, 2)[q], True)
    for s in (-1, 1):
        p.tube("dark", [[s * 1.68, 0, 2.42], [s * 1.68, -1.30, 2.40]], 0.016, 6)
    Xs, Ys = np.meshgrid(np.linspace(-1.68, 1.68, 34), np.linspace(-1.20, -0.12, 10))
    e = np.minimum(1, np.minimum((1.68 - abs(Xs)) / 0.10, np.minimum((Ys + 1.20) / 0.10, 1)).clip(0)) ** 0.5
    p.sheet("snow", Xs, Ys, 3.02 - 0.62 * (-0.10 - Ys) / 1.22 + e * 0.11 * (1 + 0.3 * noise(Xs, Ys, 0.5, 4)) - 0.02)

# --- Trim. These are one bay long and get stretched a little to fit.
h = BAY / 2
with Piece("cornice", False) as p:
    for z0, z1, y in ((-0.75, -0.60, 0.08), (-0.60, -0.22, 0.05), (-0.22, -0.10, 0.34), (-0.10, 0.06, 0.52), (0.06, 0.16, 0.60)):
        p.box("trim", (-h, -y, z0), (h, 0.30, z1))
    for x in np.arange(-h + 0.15, h, 0.30):
        p.box("trim", (x - 0.07, -0.28, -0.42), (x + 0.07, 0.0, -0.22))
    p.snow([-h - 0.06, -0.14, 0.16], [h + 0.06, -0.14, 0.16], 0.86, 0.26, 15, 0.12)
with Piece("coping", False) as p:
    p.box("trim", (-h, -0.12, -0.02), (h, 0.34, 0.12))
    p.box("trim", (-h, -0.05, -0.50), (h, 0.0, -0.40))
    p.snow([-h - 0.05, 0.10, 0.12], [h + 0.05, 0.10, 0.12], 0.46, 0.22, 16, 0.12)
with Piece("band", False) as p:
    p.box("trim", (-h, -0.13, -0.16), (h, 0.0, 0.0))
    p.box("trim", (-h, -0.07, -0.26), (h, 0.0, -0.16))
    p.snow([-h, -0.065, 0.0], [h, -0.065, 0.0], 0.12, 0.05, 17, 0.12)
with Piece("pipe", False) as p:          # one metre of drainpipe
    p.tube("dark", [[0, -0.09, 0], [0, -0.09, 1.0]], 0.055, 8, False)
    p.box("dark", (-0.08, -0.16, 0.45), (0.08, 0.0, 0.49))

with Piece("fire_escape", False) as p:   # one storey, hung on the wall
    x, y, z = 1.55, -1.02, 0.42
    p.box("iron", (-x, y, z - 0.05), (x, 0.0, z))
    for a, b in (((-x, y), (x, y)), ((-x, y), (-x, 0)), ((x, y), (x, 0))):
        for hz in (0.55, 1.02):
            p.tube("iron", [[*a, z + hz], [*b, z + hz]], 0.018, 6)
        n = int(math.dist(a, b) / 0.17)
        for t in np.linspace(0, 1, n + 1):
            q = np.array(a) + (np.array(b) - a) * t
            p.box("iron", (q[0] - 0.009, q[1] - 0.009, z), (q[0] + 0.009, q[1] + 0.009, z + 1.02))
    for s in (-1, 1):
        p.prism("iron", [[s * 1.35 - 0.02, -0.02, z - 0.75], [s * 1.35 + 0.02, -0.02, z - 0.75], [s * 1.35 + 0.02, 0.0, z - 0.75], [s * 1.35 - 0.02, 0.0, z - 0.75],
                         [s * 1.35 - 0.02, y + 0.1, z - 0.05], [s * 1.35 + 0.02, y + 0.1, z - 0.05], [s * 1.35 + 0.02, 0.0, z - 0.05], [s * 1.35 - 0.02, 0.0, z - 0.05]])
    lo, hi = np.array([-1.2, -0.72, z]), np.array([1.05, -0.72, z + STOREY - 0.05])
    for dy in (-0.24, 0.24):
        p.tube("iron", [lo + [0, dy, 0], hi + [0, dy, 0]], 0.028, 6)
        p.tube("iron", [lo + [0, dy, 0.85], hi + [0, dy, 0.85]], 0.014, 6)
    for t in np.linspace(0.04, 0.97, 13):
        q = lo + (hi - lo) * t
        p.box("iron", (q[0] - 0.10, q[1] - 0.24, q[2] - 0.012), (q[0] + 0.10, q[1] + 0.24, q[2] + 0.012))
    p.snow([-x, y * 0.5, z], [x, y * 0.5, z], 0.95, 0.10, 18, 0.14)

with Piece("air_con", False) as p:
    p.box("putty", (-0.38, -0.48, 0.86), (0.38, 0.0, 1.32))
    for z in np.arange(0.92, 1.28, 0.05):
        p.box("dark", (-0.33, -0.49, z), (0.33, -0.47, z + 0.02))
    p.snow([-0.38, -0.24, 1.32], [0.38, -0.24, 1.32], 0.46, 0.13, 19)

with Piece("sign_blade", False) as p:    # sticks out over the pavement
    p.tube("dark", [[0, 0, 1.68], [0, -1.12, 1.68]], 0.022, 8)
    p.box("dark", (-0.075, -1.08, 0.0), (0.075, -0.24, 1.62))
    for s in (-1, 1):
        x = s * 0.08
        v = [[x, -1.04, 0.05], [x, -0.28, 0.05], [x, -0.28, 1.57], [x, -1.04, 1.57]]
        uv = [(0, 0), (1, 0), (1, 1), (0, 1)] if s > 0 else [(1, 0), (0, 0), (0, 1), (1, 1)]
        p.add("sign_blade", v, [(0, 1, 2, 3)] if s > 0 else [(3, 2, 1, 0)], [uv if s > 0 else uv[::-1]], True)
    p.snow([0, -1.08, 1.62], [0, -0.24, 1.62], 0.16, 0.10, 20)
with Piece("sign_tall", False) as p:
    for z in (0.5, 4.3):
        p.tube("dark", [[0, 0, z], [0, -0.4, z]], 0.035, 8)
    p.box("tinted", (-0.16, -1.50, 0.0), (0.16, -0.30, 4.9))
    for s in (-1, 1):
        x = s * 0.17
        v = [[x, -1.42, 0.10], [x, -0.38, 0.10], [x, -0.38, 4.80], [x, -1.42, 4.80]]
        uv = [(0, 0), (1, 0), (1, 1), (0, 1)] if s > 0 else [(1, 0), (0, 0), (0, 1), (1, 1)]
        p.add("sign_tall", v, [(0, 1, 2, 3)] if s > 0 else [(3, 2, 1, 0)], [uv if s > 0 else uv[::-1]], True)
        for z in np.arange(0.08, 4.9, 0.22):
            for y in (-1.47, -0.33):
                p.bulb([x, y, z], 0.03)
    p.snow([0, -1.5, 4.9], [0, -0.3, 4.9], 0.34, 0.20, 21)
with Piece("wall_lamp", False) as p:
    p.tube("dark", [[0, 0, 0], [0, -0.35, 0.18], [0, -0.55, 0.05]], 0.022, 8)
    p.tube("dark", [[0, -0.55, 0.05], [0, -0.55, -0.10]], np.array([0.04, 0.17]), 12)
    p.bulb([0, -0.55, -0.11], 0.08, "lamp")

# --- Rooftops.
with Piece("water_tower") as p:
    for x in (-1.1, 1.1):
        for y in (-1.1, 1.1):
            p.tube("dark", [[x * 1.1, y * 1.1, -0.3], [x, y, 3.0]], 0.09, 8)
    for z in (0.9, 2.1):
        for a, b in (((-1.15, -1.15), (1.15, 1.15)), ((-1.15, 1.15), (1.15, -1.15))):
            p.tube("dark", [[a[0], a[1], z], [b[0], b[1], z + 0.5]], 0.03, 6)
    p.box("dark", (-1.45, -1.45, 3.0), (1.45, 1.45, 3.14))
    a = np.arange(26) / 26 * 2 * math.pi
    for k in a:       # staves
        c, s_ = math.cos(k), math.sin(k)
        q = lambda rr, w, z: [rr * c - w * s_, rr * s_ + w * c, z]
        p.prism("timber", [q(1.38, -0.158, 3.14), q(1.44, -0.158, 3.14), q(1.44, 0.158, 3.14), q(1.38, 0.158, 3.14),
                           q(1.30, -0.150, 5.9), q(1.36, -0.150, 5.9), q(1.36, 0.150, 5.9), q(1.30, 0.150, 5.9)])
    for z in (3.6, 4.4, 5.2):
        p.tube("dark", [[1.47 * math.cos(t), 1.47 * math.sin(t), z] for t in np.linspace(0, 2 * math.pi, 27)], 0.018, 5, False)
    p.tube("dark", [[0, 0, 5.88], [0, 0, 7.0]], np.array([1.55, 0.05]), 26)
    A, Q = np.meshgrid(np.linspace(2 * math.pi, 0, 33), np.array([0.02, 0.3, 0.6, 0.85, 0.96, 1.0, 1.02]))
    p.sheet("snow", Q * 1.6 * np.cos(A), Q * 1.6 * np.sin(A), 7.0 - 1.1 * Q + np.array([1, 1, 1, 0.9, 0.6, 0.25, -0.1])[:, None] * 0.22)
with Piece("roof_vent") as p:
    p.tube("steel_plain", [[0, 0, -0.2], [0, 0, 0.8]], 0.16, 10)
    p.tube("steel_plain", [[0, 0, 0.8], [0, 0, 0.92], [0, 0, 1.12], [0, 0, 1.24]], np.array([0.17, 0.27, 0.27, 0.05]), 12)
    p.snow([-0.2, 0, 1.2], [0.2, 0, 1.2], 0.36, 0.12, 22)
with Piece("chimney") as p:
    p.box("brick_old", (-0.7, -0.4, -1.0), (0.7, 0.4, 1.9))
    p.box("trim", (-0.8, -0.5, 1.9), (0.8, 0.5, 2.05))
    for x in (-0.4, 0, 0.4):
        p.tube("pot", [[x, 0, 2.0], [x, 0, 2.45]], np.array([0.15, 0.12]), 10)
    p.snow([-0.8, 0, 2.05], [0.8, 0, 2.05], 0.95, 0.16, 23)
with Piece("roof_unit") as p:
    p.box("putty", (-1.0, -0.7, -0.1), (1.0, 0.7, 1.05))
    for x in np.arange(-0.9, 0.9, 0.09):
        p.box("dark", (x, -0.72, 0.15), (x + 0.04, -0.69, 0.9))
    p.tube("dark", [[0.4, 0, 1.05], [0.4, 0, 1.18]], 0.42, 16)
    p.snow([-1.0, 0, 1.05], [0.0, 0, 1.05], 1.36, 0.20, 24, 0.12)
with Piece("roof_door") as p:
    p.box("concrete_wall", (-1.3, -1.5, -0.3), (1.3, 1.5, 2.5))
    p.box("tinted", (-0.5, -1.56, 0.0), (0.5, -1.48, 2.05))
    p.bulb([0, -1.6, 2.25], 0.08, "lamp")
    p.box("trim", (-1.45, -1.7, 2.5), (1.45, 1.6, 2.62))
    p.snow([0, -1.7, 2.62], [0, 1.6, 2.62], 2.9, 0.32, 25, 0.16)

# --- In the street.
with Piece("street_lamp") as p:          # the arm reaches out over +x
    p.tube("dark", [[0, 0, -0.6], [0, 0, 0.75]], 0.115, 12)
    p.tube("dark", [[0, 0, 0.75], [0, 0, 0.85], [0, 0, 6.6]], np.array([0.115, 0.07, 0.052]), 12)
    arm = [[0, 0, 6.5]] + [[1.5 * (1 - math.cos(t)), 0, 6.5 + 0.75 * math.sin(t)] for t in np.linspace(0.2, math.pi / 2, 9)] + [[2.0, 0, 7.24]]
    p.tube("dark", arm, 0.036, 8)
    p.box("dark", (1.70, -0.15, 7.17), (2.45, 0.15, 7.29))
    p.box("lamp", (1.76, -0.11, 7.14), (2.39, 0.11, 7.17))
    p.snow([1.72, 0, 7.29], [2.44, 0, 7.29], 0.30, 0.13, 26)
    p.box("dark", (-0.025, -0.36, 4.1), (0.025, -0.05, 4.14))
with Piece("lamp_banner") as p:          # hangs from a street lamp, over the pavement
    p.tube("dark", [[0, 0, 5.0], [-0.95, 0, 5.0]], 0.022, 8)
    p.tube("dark", [[0, 0, 2.95], [-0.95, 0, 2.95]], 0.022, 8)
    U, V = np.meshgrid(np.linspace(0, 1, 8), np.linspace(0, 1, 16))
    i = np.arange(U.size).reshape(U.shape)
    q = np.stack([i[:-1, :-1], i[:-1, 1:], i[1:, 1:], i[1:, :-1]], -1).reshape(-1, 4)
    p.add("banner", np.stack([-0.12 - U * 0.78, 0.04 * np.sin(U * 4 + V * 5), 2.97 + V * 2.0], -1).reshape(-1, 3), q,
          np.stack([U, V], -1).reshape(-1, 2)[q], True)
with Piece("traffic_light") as p:        # faces uphill, the arm reaches out over +x
    p.tube("dark", [[0, 0, -0.6], [0, 0, 6.2]], 0.09, 12)
    p.tube("dark", [[0, 0, 5.9], [4.6, 0, 6.15]], np.array([0.06, 0.04]), 10)
    for x, z in ((0.0, 3.3), (4.3, 5.35)):
        x0 = x + (0.24 if x == 0 else 0)
        p.box("dark", (x0 - 0.17, -0.12, z - 0.10), (x0 + 0.17, 0.12, z + 1.0))
        p.box("dark", (x0 - 0.27, 0.10, z - 0.18), (x0 + 0.27, 0.13, z + 1.08))
        for k, mat in ((0, "light_green"), (1, "light_amber"), (2, "light_red")):
            zz = z + 0.10 + k * 0.33
            p.tube(mat, [[x0, -0.115, zz], [x0, -0.135, zz]], 0.115, 16)
            hood = [[x0 + 0.135 * math.cos(t), -0.20, zz + 0.135 * math.sin(t)] for t in np.linspace(0.1, math.pi - 0.1, 9)]
            back = [[a_, -0.11, c_] for a_, _, c_ in hood]
            p.add("dark", hood + back, [(j, j + 1, j + 10, j + 9) for j in range(8)])
        p.snow([x0 - 0.17, 0, z + 1.0], [x0 + 0.17, 0, z + 1.0], 0.26, 0.12, 27)
    p.snow([0.2, 0, 5.96], [4.0, 0, 6.15], 0.10, 0.06, 28)
with Piece("hydrant") as p:
    p.tube("hydrant", [[0, 0, -0.2], [0, 0, 0.05], [0, 0, 0.08], [0, 0, 0.5]], np.array([0.17, 0.17, 0.12, 0.12]), 14)
    p.tube("hydrant", [[0, 0, 0.5], [0, 0, 0.55], [0, 0, 0.66], [0, 0, 0.72]], np.array([0.155, 0.155, 0.11, 0.02]), 14)
    p.tube("hydrant", [[-0.2, 0, 0.4], [0.2, 0, 0.4]], 0.06, 10)
    p.snow([-0.12, 0, 0.62], [0.12, 0, 0.62], 0.24, 0.15, 29)
with Piece("bin") as p:
    p.tube("dark", [[0, 0, -0.1], [0, 0, 0.95]], np.array([0.26, 0.31]), 18)
    p.tube("steel_plain", [[0, 0, 0.93], [0, 0, 0.98]], 0.325, 18)
    p.snow([-0.29, 0, 0.98], [0.29, 0, 0.98], 0.60, 0.18, 30)
with Piece("news_box") as p:
    for x, w in ((-0.45, 0), (0.05, 1), (0.55, 2)):
        p.box(("coat_red", "coat_slate", "hydrant")[w], (x - 0.22, -0.2, 0.25), (x + 0.22, 0.2, 1.05))
        p.box("dark", (x - 0.17, -0.215, 0.55), (x + 0.17, -0.19, 0.95))
        p.box("dark", (x - 0.05, -0.05, -0.2), (x + 0.05, 0.05, 0.25))
        p.snow([x - 0.22, 0, 1.05], [x + 0.22, 0, 1.05], 0.40, 0.15, 31 + w)
with Piece("bench_seat") as p:           # a bare slab: the grindable edge is drawn in the game
    for y in (-0.8, 0.8):
        p.box("concrete", (-0.28, y - 0.12, -0.5), (0.28, y + 0.12, 0.36))
with Piece("planter_box") as p:
    p.box("concrete", (-0.75, -0.75, -0.6), (0.75, 0.75, 0.62))
    p.snow([0, -0.72, 0.62], [0, 0.72, 0.62], 1.44, 0.26, 34, 0.12)
def tree(p, seed, lights=True, tall=5.2):
    r = np.random.default_rng(seed)
    def grow(a, way, long, thick, left):
        way = way / np.linalg.norm(way)
        pts = [a]
        for _ in range(3):
            way = way + r.normal(0, 0.11, 3) + [0, 0, 0.05]
            way /= np.linalg.norm(way)
            pts.append(pts[-1] + way * long / 3)
        p.tube("bark", pts, np.linspace(thick, thick * 0.68, 4), 7 if left > 2 else 5)
        if left <= 2:
            p.snow_cap(np.array(pts) + [0, 0, thick * 0.6], thick * 2.0, thick * 1.3, int(r.integers(90)), step=0.13)
        if lights and left <= 3:
            for t in np.linspace(0.1, 1, max(3, int(long / 0.20))):
                k = min(int(t * 3), 2)
                p.bulb(pts[k] + (pts[k + 1] - pts[k]) * (t * 3 - k) + r.normal(0, 0.035, 3), 0.020)
        if left:
            for _ in range(3 if left > 1 else 2):
                side = np.cross(way, r.normal(0, 1, 3))
                grow(pts[-1] if r.random() < 0.7 else pts[2], way * 0.95 + side / np.linalg.norm(side) * r.uniform(0.45, 0.8), long * r.uniform(0.62, 0.80), thick * 0.62, left - 1)
    grow(np.array([0, 0, -0.3]), np.array([0, 0, 1.0]), tall * 0.42, 0.095, 4)
with Piece("tree_a", False) as p:
    tree(p, 4)
with Piece("tree_b", False) as p:
    tree(p, 9)
with Piece("bus_stop") as p:             # open toward the road at -x
    for y in (-2.0, 0.0, 2.0):
        p.box("dark", (0.62, y - 0.04, -0.6), (0.70, y + 0.04, 2.45))
    p.box("dark", (-0.62, -2.15, 2.40), (0.78, 2.15, 2.50))
    p.add("glass", [[0.66, -1.95, 0.35], [0.66, 1.95, 0.35], [0.66, 1.95, 2.25], [0.66, -1.95, 2.25]], [(0, 1, 2, 3)], None, True)
    p.box("dark", (-0.32, 2.02, -0.5), (0.70, 2.16, 2.40))
    p.pane("poster", -0.26, 0.64, 0.35, 2.15, 2.01)
    p.box("lamp", (-0.1, -1.9, 2.37), (0.1, 1.9, 2.40))
    p.snow([0.08, -2.15, 2.5], [0.08, 2.15, 2.5], 1.40, 0.28, 35, 0.12)
with Piece("barrier") as p:              # three metres, along y, its top edge at z = 0
    prof = [(-0.30, -0.95), (0.30, -0.95), (0.30, -0.55), (0.14, -0.33), (0.10, 0.0), (-0.10, 0.0), (-0.14, -0.33), (-0.30, -0.55)]
    v = [[x, y, z] for y in (-1.49, 1.49) for x, z in prof]
    f = [tuple(range(8)), tuple(range(15, 7, -1))] + [(k, (k + 1) % 8, (k + 1) % 8 + 8, k + 8) for k in range(8)]
    p.add("concrete", v, f)
    for s in (-1, 1):
        for y in (-0.9, 0.9):
            p.box("hazard", (min(s * 0.115, s * 0.15), y - 0.06, -0.20), (max(s * 0.115, s * 0.15), y + 0.06, -0.10))
with Piece("cone") as p:
    p.box("dark", (-0.19, -0.19, -0.03), (0.19, 0.19, 0.03))
    p.tube("cone", [[0, 0, 0.03], [0, 0, 0.28]], np.array([0.14, 0.095]), 14)
    p.tube("trim", [[0, 0, 0.28], [0, 0, 0.45]], np.array([0.095, 0.065]), 14)
    p.tube("cone", [[0, 0, 0.45], [0, 0, 0.70]], np.array([0.065, 0.025]), 14)
with Piece("road_sign") as p:            # a flashing arrow board, facing uphill
    for x in (-0.55, 0.55):
        p.box("dark", (x - 0.03, -0.03, -0.4), (x + 0.03, 0.03, 1.1))
    p.box("dark", (-0.95, -0.05, 0.85), (0.95, 0.05, 1.75))
    for x, z in [(-0.7, 1.3), (-0.45, 1.3), (-0.2, 1.3), (0.05, 1.3), (0.3, 1.3), (0.55, 1.3), (0.72, 1.3), (0.5, 1.5), (0.5, 1.1), (0.32, 1.63), (0.32, 0.97)]:
        p.bulb([x, -0.07, z], 0.055, "light_amber")
    p.snow([-0.95, 0, 1.75], [0.95, 0, 1.75], 0.14, 0.10, 36)
with Piece("fence") as p:                # crowd barrier, 2.4 m along y
    p.tube("steel_plain", [[0, -1.17, -0.2], [0, -1.17, 1.0], [0, -1.1, 1.08], [0, 1.1, 1.08], [0, 1.17, 1.0], [0, 1.17, -0.2]], 0.024, 8)
    p.tube("steel_plain", [[0, -1.17, 0.22], [0, 1.17, 0.22]], 0.02, 8)
    for y in np.arange(-1.04, 1.1, 0.13):
        p.tube("steel_plain", [[0, y, 0.22], [0, y, 1.08]], 0.010, 5)
    p.snow([0, -1.1, 1.10], [0, 1.1, 1.10], 0.07, 0.05, 37)
with Piece("fence_banner") as p:
    for s in (-1, 1):
        y0, y1 = -1.12 * s, 1.12 * s
        p.add("race", [[0.035 * s, y0, 0.26], [0.035 * s, y1, 0.26], [0.035 * s, y1, 1.02], [0.035 * s, y0, 1.02]], [(0, 1, 2, 3)],
              [[(0, 0), (1, 0), (1, 1), (0, 1)]], True)
with Piece("dumpster") as p:
    p.prism("dump", [[-1.0, -0.62, 0.0], [1.0, -0.62, 0.0], [1.0, 0.62, 0.0], [-1.0, 0.62, 0.0], [-1.1, -0.75, 1.15], [1.1, -0.75, 1.15], [1.1, 0.75, 1.15], [-1.1, 0.75, 1.15]])
    for x in (-0.7, 0, 0.7):
        for s in (-1, 1):
            p.prism("dump", [[x - 0.05, s * 0.64, 0.05], [x + 0.05, s * 0.64, 0.05], [x + 0.05, s * 0.70, 0.05], [x - 0.05, s * 0.70, 0.05],
                             [x - 0.05, s * 0.75, 1.1], [x + 0.05, s * 0.75, 1.1], [x + 0.05, s * 0.81, 1.1], [x - 0.05, s * 0.81, 1.1]])
    p.box("dark", (-1.14, -0.79, 1.13), (1.14, 0.79, 1.22))
    p.snow([-1.12, 0, 1.22], [1.12, 0, 1.22], 1.55, 0.26, 38, 0.12)
with Piece("crates") as p:
    for x, y, z, yaw in ((0, 0, 0, 0.1), (0.75, 0.1, 0, -0.2), (0.35, 0.05, 0.62, 0.35)):
        for k in range(4):
            zz = z + 0.02 + k * 0.155
            p.box("timber", (x - 0.32, y - 0.32, zz), (x + 0.32, y + 0.32, zz + 0.12), yaw, (x, y))
        p.box("dark", (x - 0.29, y - 0.29, z), (x + 0.29, y + 0.29, z + 0.58), yaw, (x, y))
        p.snow([x - 0.3, y, z + 0.62], [x + 0.3, y, z + 0.62], 0.6, 0.12, 39)
with Piece("festoon", False) as p:       # bulbs on a wire, wall to wall
    x = np.linspace(-11.45, 11.45, 41)
    z = -1.25 * (1 - (x / 11.45) ** 2)
    p.tube("dark", np.stack([x, 0 * x, z], 1), 0.012, 4)
    for u in np.arange(-11.0, 11.2, 0.62):
        zz = -1.25 * (1 - (u / 11.45) ** 2)
        p.box("dark", (u - 0.018, -0.018, zz - 0.09), (u + 0.018, 0.018, zz))
        p.bulb([u, 0, zz - 0.13], 0.058)
with Piece("fountain") as p:
    ring = lambda q, z: [[q * math.cos(t), q * math.sin(t), z] for t in np.linspace(0, 2 * math.pi, 25)]
    p.tube("concrete", [[0, 0, -1.0], [0, 0, 0.55]], 2.4, 24)
    p.tube("concrete", ring(2.35, 0.55), 0.16, 8, False)
    p.tube("concrete", [[0, 0, 0.5], [0, 0, 0.9], [0, 0, 1.7], [0, 0, 1.85], [0, 0, 2.1]], np.array([0.5, 0.28, 0.24, 1.0, 1.15]), 20)
    p.tube("concrete", [[0, 0, 2.05], [0, 0, 2.7], [0, 0, 2.8], [0, 0, 2.95]], np.array([0.22, 0.16, 0.5, 0.56]), 16)
    for q, z, thick in ((2.25, 0.56, 0.22), (1.12, 2.1, 0.20), (0.55, 2.95, 0.22)):
        A, Q = np.meshgrid(np.linspace(2 * math.pi, 0, 37), np.array([0.02, 0.3, 0.6, 0.85, 0.96, 1.0, 1.02]))
        p.sheet("snow", Q * q * np.cos(A), Q * q * np.sin(A), z + thick * np.array([1, 1, 1, 0.9, 0.6, 0.25, -0.2])[:, None] * (1 + 0.15 * noise(Q * np.cos(A) * q, Q * np.sin(A) * q, 0.6, 5)))
    for q, z, n in ((1.13, 2.0, 40), (0.54, 2.85, 24)):
        for t in np.arange(n) / n * 2 * math.pi:
            p.tube("ice", [[q * math.cos(t), q * math.sin(t), z], [q * 1.02 * math.cos(t), q * 1.02 * math.sin(t), z - rng.uniform(0.2, 0.85)]], np.array([0.035, 0.004]), 5)
with Piece("finish_arch") as p:          # faces uphill, over a 14 m road
    for s in (-1, 1):
        for dx in (-0.32, 0.32):
            for dy in (-0.32, 0.32):
                p.tube("steel_plain", [[s * 7.6 + dx, dy, -1.0], [s * 7.6 + dx, dy, 6.9]], 0.045, 8)
        for k in range(9):
            z = -0.6 + k * 0.83
            for y in (-0.32, 0.32):
                p.tube("steel_plain", [[s * 7.6 - 0.32 * (-1) ** k, y, z], [s * 7.6 + 0.32 * (-1) ** k, y, z + 0.83]], 0.022, 6)
        p.box("dye", (s * 7.6 - 0.40, -0.40, 0.2), (s * 7.6 + 0.40, 0.40, 2.5))
    p.box("dark", (-8.0, -0.36, 5.35), (8.0, 0.36, 6.95))
    p.pane("finish", -7.9, 7.9, 5.42, 6.88, -0.375)
    for x in np.arange(-7.8, 7.9, 0.4):
        p.bulb([x, -0.40, 6.95], 0.05)
        p.bulb([x, -0.40, 5.35], 0.05)
    p.snow([-8.0, 0, 6.95], [8.0, 0, 6.95], 0.74, 0.24, 40, 0.14)
with Piece("billboard") as p:            # on a roof, facing the street
    for x in (-2.6, 0, 2.6):
        p.tube("dark", [[x, 0, -0.3], [x, 0, 5.0]], 0.06, 8)
        p.tube("dark", [[x, 1.8, -0.3], [x, 0, 3.6]], 0.045, 8)
    p.box("dark", (-3.6, -0.14, 1.6), (3.6, 0.0, 5.1))
    p.pane("poster_wide", -3.5, 3.5, 1.7, 5.0, -0.15)
    for x in (-2.4, 0, 2.4):
        p.tube("dark", [[x, -0.1, 1.55], [x, -0.9, 1.35]], 0.02, 6)
        p.box("lamp", (x - 0.22, -1.02, 1.32), (x + 0.22, -0.86, 1.38))
    p.snow([-3.6, -0.07, 5.1], [3.6, -0.07, 5.1], 0.18, 0.14, 41)


# --- Cars, pointing downhill, up to their hubs in snow.
def skirt(p, w, l, seed):
    """Snow heaped around whatever is standing there."""
    X, Y = np.meshgrid(np.linspace(-w / 2 - 0.75, w / 2 + 0.75, 26), np.linspace(-l / 2 - 0.8, l / 2 + 0.8, 44))
    away = np.hypot(np.maximum(abs(X) - w / 2 + 0.1, 0), np.maximum(abs(Y) - l / 2 + 0.1, 0))
    Z = 0.34 * np.exp(-(away / 0.36) ** 2) * (1 + 0.45 * noise(X + seed, Y, 0.9, 6)) - 0.05 - 0.1 * smooth(0.5, 0.75, away)
    p.sheet("snow", X, Y, Z)


def car(name, L, W, belt, top, nose, tail, roof, seed):
    """nose/tail: heights of bonnet and boot. roof: y of screen foot, roof front, roof back, back glass foot."""
    foot, front, back, end = roof
    w = W / 2
    with Piece(name) as p:
        ys = np.array([-L / 2, -L / 2 + 0.10, -L / 2 + 0.5, end - 0.03, end + 0.05, -0.2, foot - 0.05, foot + 0.05, L / 2 - 0.65, L / 2 - 0.12, L / 2])
        tops = np.interp(ys, [-L / 2, -L / 2 + 0.10, end - 0.03, end + 0.05, foot - 0.05, foot + 0.05, L / 2 - 0.65, L / 2 - 0.12, L / 2],
                         [tail - 0.12, tail, tail + 0.02, belt, belt, belt - 0.02, nose, nose - 0.07, nose - 0.20])
        wide = np.interp(ys, [-L / 2, -L / 2 + 0.10, -L / 2 + 0.5, L / 2 - 0.9, L / 2 - 0.12, L / 2], [0.90, 0.95, 1.0, 1.0, 0.93, 0.86])
        rings = []
        for y, t, k in zip(ys, tops, wide):
            half = [(0.86, 0.26), (0.98, 0.34), (1.0, 0.56), (0.985, t - 0.14), (0.93, t - 0.015), (0.80, t)]
            ring = [(x * w * k, z) for x, z in half] + [(-x * w * k, z) for x, z in half[::-1]]
            rings.append([[x, y, z] for x, z in ring])
        n = 12
        f = [(i * n + k, i * n + (k + 1) % n, (i + 1) * n + (k + 1) % n, (i + 1) * n + k) for i in range(len(ys) - 1) for k in range(n)]
        f += [tuple(range(n)), tuple(range(len(ys) * n - 1, (len(ys) - 1) * n - 1, -1))]
        p.add("tinted", np.concatenate(rings), f)
        a, b = w * 0.92, w * 0.74
        low = [(-a, end), (a, end), (a, foot), (-a, foot)]
        high = [(-b, back), (b, back), (b, front), (-b, front)]
        p.prism("car_glass", [[*q, belt - 0.02] for q in low] + [[*q, top - 0.04] for q in high])
        p.prism("tinted", [[x * 1.02, y, top - 0.05] for x, y in high] + [[x * 0.94, y - 0.05 * np.sign(y - (front + back) / 2), top + 0.01] for x, y in high])
        def pillar(q0, q1, t=0.05):
            q0, q1 = np.array([*q0, belt - 0.02]), np.array([*q1, top - 0.03])
            o = np.array([np.sign(q0[0]) * 0.012, 0, 0.0])
            v = [c + o + [dx, dy, 0] for c in (q0, q1) for dx, dy in ((-t * 0.4, -t), (t * 0.4, -t), (t * 0.4, t), (-t * 0.4, t))]
            p.prism("tinted", v)
        for lo, hi in zip(low, high):
            pillar(lo, hi)
        for s in (-1, 1):
            for t in ((0.5,) if L < 4.3 else (0.36, 0.68)):
                pillar((s * a, end + (foot - end) * t), (s * b, back + (front - back) * t), 0.035)
        for y in (-L / 2 + 0.78, L / 2 - 0.85):
            for s in (-1, 1):
                p.tube("dark", [[s * (w - 0.2), y, 0.33], [s * (w + 0.006), y, 0.33]], 0.40, 20)
                p.tube("rubber", [[s * (w - 0.2), y, 0.31], [s * (w + 0.02), y, 0.31]], 0.32, 20)
                p.tube("steel_plain", [[s * (w - 0.05), y, 0.31], [s * (w + 0.03), y, 0.31]], 0.19, 14)
        p.box("dark", (-w * 0.92, L / 2 - 0.06, 0.30), (w * 0.92, L / 2 + 0.07, 0.50))
        p.box("dark", (-w * 0.94, -L / 2 - 0.07, 0.32), (w * 0.94, -L / 2 + 0.06, 0.52))
        p.box("dark", (-w * 0.45, L / 2 - 0.02, 0.54), (w * 0.45, L / 2 + 0.015, 0.68))
        for s in (-1, 1):
            p.box("headlight", (s * w * 0.66 - 0.17, L / 2 - 0.05, 0.53), (s * w * 0.66 + 0.17, L / 2 + 0.02, 0.69))
            p.box("taillight", (s * w * 0.74 - 0.13, -L / 2 - 0.02, 0.58), (s * w * 0.74 + 0.13, -L / 2 + 0.05, tail - 0.16))
            p.box("dark", (s * (w * 0.93) - 0.02, foot - 0.32, belt), (s * (w + 0.13) + 0.02, foot - 0.18, belt + 0.14))
        p.box("putty", (-0.24, -L / 2 - 0.085, 0.38), (0.24, -L / 2 - 0.065, 0.49))
        p.snow([0, back + 0.02, top], [0, front - 0.02, top], b * 1.96, 0.17, seed, 0.09)
        p.snow([0, foot + 0.10, belt - 0.01], [0, L / 2 - 0.12, nose - 0.06], w * 1.62, 0.12, seed + 1, 0.10)
        if end - (-L / 2) > 0.5:
            p.snow([0, -L / 2 + 0.08, tail - 0.01], [0, end - 0.02, tail + 0.02], w * 1.6, 0.13, seed + 2, 0.10)
        skirt(p, W, L, seed * 3)


car("car_wagon", 4.65, 1.78, 0.96, 1.44, 0.84, 0.96, (0.98, 0.32, -1.95, -2.22), 50)
car("car_saloon", 4.55, 1.78, 0.94, 1.42, 0.83, 0.90, (0.92, 0.28, -0.95, -1.42), 54)
car("car_hatch", 3.75, 1.66, 0.95, 1.46, 0.86, 0.95, (0.95, 0.38, -1.15, -1.72), 58)

with Piece("van") as p:
    L, w = 5.1, 0.98
    side = [(-L / 2, 0.35), (-L / 2, 1.95), (-L / 2 + 0.12, 2.08), (1.15, 2.08), (1.45, 1.98), (2.05, 1.18), (2.40, 1.02), (2.55, 0.88), (2.55, 0.35)]
    for k, (y0, z0) in enumerate(side):
        pass
    v = [[s * (w if 0.3 < z < 1.3 else w * 0.95), y, z] for s in (-1, 1) for y, z in side]
    n = len(side)
    p.add("tinted", v, [tuple(range(n)), tuple(range(2 * n - 1, n - 1, -1))] + [(k, (k + 1) % n, (k + 1) % n + n, k + n) for k in range(n)])
    p.add("car_glass", [[-w * 0.86, 1.49, 1.93], [w * 0.86, 1.49, 1.93], [w * 0.88, 2.04, 1.22], [-w * 0.88, 2.04, 1.22]], [(3, 2, 1, 0)], None, True)
    for s in (-1, 1):
        x = s * (w * 0.965 + 0.012)
        q = [[x, 0.55, 1.20], [x, 1.86, 1.20], [x - s * 0.02, 1.36, 1.86], [x - s * 0.02, 0.55, 1.86]]
        p.add("car_glass", q, [(0, 1, 2, 3)] if s > 0 else [(3, 2, 1, 0)], None, True)
        p.add("van_side", [[x * 1.012, -2.35, 0.75], [x * 1.012, 0.35, 0.75], [x * 0.99, 0.35, 1.85], [x * 0.99, -2.35, 1.85]],
              [(0, 1, 2, 3)] if s > 0 else [(3, 2, 1, 0)], [[(0, 0), (1, 0), (1, 1), (0, 1)] if s > 0 else [(0, 1), (1, 1), (1, 0), (0, 0)]], True)
        for y in (-1.75, 1.72):
            p.tube("dark", [[s * (w - 0.2), y, 0.36], [s * (w + 0.008), y, 0.36]], 0.42, 20)
            p.tube("rubber", [[s * (w - 0.2), y, 0.34], [s * (w + 0.022), y, 0.34]], 0.34, 20)
            p.tube("steel_plain", [[s * (w - 0.05), y, 0.34], [s * (w + 0.032), y, 0.34]], 0.20, 14)
        p.box("headlight", (s * 0.72 - 0.16, 2.52, 0.62), (s * 0.72 + 0.16, 2.57, 0.80))
        p.box("taillight", (s * 0.88 - 0.06, -L / 2 - 0.02, 0.75), (s * 0.88 + 0.06, -L / 2 + 0.02, 1.25))
        p.box("dark", (s * 1.04 - 0.05, 1.55, 1.18), (s * 1.04 + 0.09, 1.66, 1.45))
    p.box("dark", (-0.95, 2.50, 0.32), (0.95, 2.64, 0.54))
    p.box("dark", (-0.95, -L / 2 - 0.08, 0.32), (0.95, -L / 2 + 0.02, 0.52))
    p.box("dark", (-0.012, -L / 2 - 0.006, 0.55), (0.012, -L / 2, 1.95))
    p.snow([0, -L / 2 + 0.05, 2.08], [0, 1.2, 2.08], w * 1.88, 0.20, 62, 0.12)
    p.snow([0, 2.06, 1.17], [0, 2.46, 0.98], w * 1.7, 0.10, 63, 0.10)
    skirt(p, 1.96, L, 64)

with Piece("snowplough") as p:           # y: tail at -4.6, blade at 4.6
    p.box("dark", (-0.95, -4.3, 0.45), (0.95, 3.7, 0.85))
    for y in (-3.3, -2.2, 2.2):
        for s in (-1, 1):
            p.tube("rubber", [[s * 0.72, y, 0.50], [s * 1.16, y, 0.50]], 0.52, 22)
            p.tube("putty", [[s * 1.0, y, 0.50], [s * 1.18, y, 0.50]], 0.24, 14)
    p.box("plough", (-1.12, 1.15, 0.80), (1.12, 2.75, 1.65))
    p.prism("car_glass", [[-1.04, 1.20, 1.65], [1.04, 1.20, 1.65], [1.04, 2.68, 1.65], [-1.04, 2.68, 1.65],
                          [-0.98, 1.25, 2.30], [0.98, 1.25, 2.30], [0.98, 2.38, 2.30], [-0.98, 2.38, 2.30]])
    for x in (-1.03, 1.03):
        for y0, y1 in ((1.22, 1.27), (2.66, 2.36), (1.92, 1.88)):
            p.prism("plough", [[x - 0.05, y0 - 0.06, 1.6], [x + 0.05, y0 - 0.06, 1.6], [x + 0.05, y0 + 0.06, 1.6], [x - 0.05, y0 + 0.06, 1.6],
                               [x * 0.95 - 0.05, y1 - 0.06, 2.32], [x * 0.95 + 0.05, y1 - 0.06, 2.32], [x * 0.95 + 0.05, y1 + 0.06, 2.32], [x * 0.95 - 0.05, y1 + 0.06, 2.32]])
    p.box("plough", (-1.04, 1.17, 2.30), (1.04, 2.46, 2.42))
    p.box("plough", (-1.02, 2.75, 0.80), (1.02, 3.65, 1.42))
    p.box("dark", (-0.75, 3.62, 0.85), (0.75, 3.68, 1.32))
    for s in (-1, 1):
        p.box("headlight", (s * 0.86 - 0.12, 3.62, 0.95), (s * 0.86 + 0.12, 3.70, 1.18))
        p.tube("light_amber", [[s * 0.72, 1.7, 2.42], [s * 0.72, 1.7, 2.60]], 0.10, 14)
        p.box("taillight", (s * 0.95 - 0.10, -4.36, 0.62), (s * 0.95 + 0.10, -4.28, 0.80))
    hop = [(-1.0, -4.3, 0.9), (1.0, -4.3, 0.9), (1.0, 1.0, 0.9), (-1.0, 1.0, 0.9), (-1.18, -4.5, 2.15), (1.18, -4.5, 2.15), (1.18, 1.05, 2.15), (-1.18, 1.05, 2.15)]
    p.prism("plough", hop)
    for y in np.arange(-3.9, 0.9, 0.8):
        for s in (-1, 1):
            p.prism("plough", [[s * 1.02 - 0.03, y - 0.05, 0.92], [s * 1.06 + 0.03, y - 0.05, 0.92], [s * 1.06 + 0.03, y + 0.05, 0.92], [s * 1.02 - 0.03, y + 0.05, 0.92],
                               [s * 1.18 - 0.03, y - 0.05, 2.12], [s * 1.23 + 0.03, y - 0.05, 2.12], [s * 1.23 + 0.03, y + 0.05, 2.12], [s * 1.18 - 0.03, y + 0.05, 2.12]])
    for k in range(6):       # chevrons on the tail
        x = -1.0 + k * 0.34
        p.prism("hazard", [[x, -4.44, 1.05], [x + 0.17, -4.44, 1.05], [x + 0.17, -4.36, 1.05], [x, -4.36, 1.05],
                           [x + 0.30, -4.51, 1.75], [x + 0.47, -4.51, 1.75], [x + 0.47, -4.42, 1.75], [x + 0.30, -4.42, 1.75]])
    t = np.linspace(-1.0, 1.0, 9)
    U, V = np.meshgrid(np.linspace(-1.75, 1.75, 12), t)
    blade = lambda o: np.stack([U, 4.35 - 0.28 * (1 - V ** 2) + o + U * 0.16, 0.72 + V * 0.62], -1).reshape(-1, 3)
    i = np.arange(U.size).reshape(U.shape)
    q = np.stack([i[:-1, :-1], i[:-1, 1:], i[1:, 1:], i[1:, :-1]], -1).reshape(-1, 4)
    p.add("steel", np.concatenate([blade(0.05), blade(0.0)]), np.concatenate([q[:, ::-1], q + U.size]), None, True)
    for x in (-0.5, 0.5):
        p.box("dark", (x - 0.06, 3.6, 0.55), (x + 0.06, 4.15, 0.70))
    p.snow([0, -4.45, 2.10], [0, 1.0, 2.10], 2.25, 0.30, 65, 0.16)
    p.snow([0, 1.2, 2.42], [0, 2.4, 2.42], 1.95, 0.14, 66, 0.14)

# --- People.
def fewer(v, t, keep=0.28):
    """The same shape with fewer faces: there are hundreds of these."""
    me = bpy.data.meshes.new("tmp")
    me.from_pydata(np.asarray(v).tolist(), [], [tuple(int(k) for k in f) for f in t])
    ob = bpy.data.objects.new("tmp", me)
    bpy.context.scene.collection.objects.link(ob)
    ob.modifiers.new("Fewer", "DECIMATE").ratio = keep
    done = ob.evaluated_get(bpy.context.evaluated_depsgraph_get()).to_mesh()
    out = np.array([p.co[:] for p in done.vertices]), [tuple(p.vertices) for p in done.polygons]
    bpy.data.objects.remove(ob)
    return out


def person(name, coat, pose, seed, board=False, legs="trousers"):
    with Piece(name, False) as p:
        parts = figure(pose, seed)
        for part, mat in (("jacket", coat), ("trousers", legs)):
            v, t = parts[part]
            p.add(mat, *fewer(v, t), None, True)
        for v, t in parts["dark"]:
            p.add("coat_black", *fewer(v, t), None, True)
        if board:
            s = pose.get("carry", 1)
            q = []
            for t in np.linspace(-1, 1, 13):
                half = 0.135 * (1 - abs(t) ** 7) ** 0.5 * (0.86 + 0.14 * t * t) + 0.004
                q += [[0.34 * s, 0.10 + 0.76 * t, 0.98 + 0.16 * t + half * k] for k in (-1, 1)]
            q = np.array(q)
            n = len(q)
            f = []
            for i in range(0, n - 2, 2):
                f += [(i, i + 1, i + 3, i + 2), (n + i, n + i + 2, n + i + 3, n + i + 1), (i, i + 2, n + i + 2, n + i), (i + 1, n + i + 1, n + i + 3, i + 3)]
            p.add("board_far", np.concatenate([q - [0.012, 0, 0], q + [0.012, 0, 0]]), f)


person("person_0", "coat_black", {"stride": 0.0}, 1)
person("person_1", "coat_red", {"cheer": 2}, 2)
person("person_2", "coat_slate", {"cheer": 1}, 3)
person("person_3", "coat_sand", {"stride": 0.15}, 4)
person("person_4", "coat_olive", {"cheer": 2}, 5)
person("person_5", "coat_black", {"stride": 0.5}, 6)
person("person_6", "coat_slate", {"stride": -0.55, "carry": 1}, 7, True)
person("person_7", "coat_red", {"stride": 0.45}, 8)
person("person_8", "coat_black", {"cheer": -1}, 9)

bpy.ops.wm.save_as_mainfile(filepath=REPO + "/art/blender/street_kit.blend", compress=True)
export(REPO + "/art/models/street_kit.glb")
for o in made:
    print(f"{o.name:14s}{len(o.data.polygons):7d} faces")
print(sorted({m.name for m in bpy.data.materials if m.users}))
