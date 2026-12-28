"""Builds the mountains behind Northline from real Teton elevation data.

Elevation: USGS 3DEP (public domain) from the AWS "Terrain Tiles" open data set,
stitched into dem.npy (metres, Web Mercator zoom 14). The mesh is a fan around the
village, so the detail goes where the camera can see it.

python make_terrain.py <dem.npy> <repo>
"""
import sys
import numpy as np
import trimesh
from scipy.ndimage import gaussian_filter, map_coordinates

DEM, REPO = sys.argv[1], sys.argv[2]
METRES = 6.903           # one elevation pixel
EAST, SOUTH = 7600, -3800  # village, relative to the summit of the Grand Teton
FACING = np.radians(-121)
TALLER = 1.17

height = np.load(DEM)
top = np.unravel_index(height.argmax(), height.shape)
vx, vy = top[1] + EAST / METRES, top[0] + SOUTH / METRES
base = height[int(vy), int(vx)]
rng = np.random.default_rng(4)


def fbm(shape, scales, seed):
    r = np.random.default_rng(seed)
    out = np.zeros(shape, np.float32)
    for s, a in scales:
        n = gaussian_filter(r.standard_normal(shape).astype(np.float32), s, mode="wrap")
        out += a * n / n.std()
    return out


noise = fbm((1024, 1024), [(48, 1.0), (18, 0.5), (6, 0.22)], 1)
fine = fbm((1024, 1024), [(5, 1.0), (1.6, 0.5)], 2)


def look(grid, x, d, metres):
    return map_coordinates(grid, [np.mod(d / metres, 1024), np.mod(x / metres, 1024)], order=1, mode="wrap")


def step(a, b, v):
    t = np.clip((v - a) / (b - a), 0, 1)
    return t * t * (3 - 2 * t)


# How far each point stands out of its surroundings: ridges above 0, gullies below.
bulge = np.clip((height - gaussian_filter(height, 9)) / 45, -1, 1) * 0.6 \
        + np.clip((height - gaussian_filter(height, 45)) / 220, -1, 1) * 0.4


def at_dem(grid, x, d):
    e = x * np.cos(FACING) + d * np.sin(FACING)
    n = -x * np.sin(FACING) + d * np.cos(FACING)
    return map_coordinates(grid, [vy - n / METRES, vx + e / METRES], order=1, mode="nearest")


SUN_TURN, SUN_HEIGHT = np.radians(17.8), np.radians(10.0)


def sunlit(x, d, z):
    """1 where the low sun clears the ridges, 0 in their shadow."""
    clear = np.full(x.shape, 9.0)
    for t in np.geomspace(25, 9000, 56):
        over = z + t * np.tan(SUN_HEIGHT) - ground(x + np.sin(SUN_TURN) * t, d + np.cos(SUN_TURN) * t)
        clear = np.minimum(clear, over / (t * 0.030 + 3))
    return np.clip(clear * 0.5 + 0.5, 0, 1)


def ground(x, d):
    """Height above the plaza at x metres right and d metres ahead."""
    e = x * np.cos(FACING) + d * np.sin(FACING)
    n = -x * np.sin(FACING) + d * np.cos(FACING)
    z = map_coordinates(height, [vy - n / METRES, vx + e / METRES], order=1, mode="nearest") - base
    r = np.hypot(x, d)
    out = np.maximum(z, 0) * TALLER * step(500, 2600, r)
    hill = 34 * step(95, 900, r) * (1 + 0.45 * look(noise, x, d, 3.0))
    # Higher to the right, where the upper lodge stands.
    hill += 15 * step(26, 110, x) * step(60, 170, d) * (1 - step(300, 900, r))
    hill += 16 * step(-26, -190, x) * step(40, 170, d) * (1 - step(500, 1200, r))
    out += hill + look(noise, x, d, 0.8) * 2.2 * step(110, 260, r)
    out += look(fine, x, d, 4.0) * 5.0 * step(1500, 4000, r)
    return out


def main():
    ang = np.radians(np.concatenate([np.linspace(-100, -38, 90, endpoint=False),
                                     np.linspace(-38, 38, 720, endpoint=False), np.linspace(38, 100, 90)]))
    dist = np.geomspace(78, 14500, 430)
    A, D = np.meshgrid(ang, dist)
    X, F = np.sin(A) * D, np.cos(A) * D
    Z = ground(X, F)
    e = 5.0
    nx, nd = (ground(X - e, F) - ground(X + e, F)) / (2 * e), (ground(X, F - e) - ground(X, F + e)) / (2 * e)
    N = np.stack([nx, np.ones_like(nx), -nd], -1)
    N /= np.linalg.norm(N, axis=-1, keepdims=True)
    V = np.stack([X, Z, -F], -1).reshape(-1, 3).astype(np.float32)
    h, w = X.shape
    i = np.arange(h * w).reshape(h, w)
    a, b, c, d = i[:-1, :-1].ravel(), i[:-1, 1:].ravel(), i[1:, :-1].ravel(), i[1:, 1:].ravel()
    faces = np.concatenate([np.stack([a, b, c], 1), np.stack([b, d, c], 1)])
    m = trimesh.Trimesh(V, faces, vertex_normals=N.reshape(-1, 3), process=False)
    lit = sunlit(X, F, Z)
    shape = at_dem(bulge, X, F) * step(1200, 2600, D) * 0.5 + 0.5
    # How wooded the ground is, so far slopes darken where trees blur together.
    steep = np.sqrt(np.maximum(1 / N[..., 1] ** 2 - 1, 0))
    woods = np.clip(1.45 - Z / 1150 - np.clip(steep - 1.05, 0, 9) * 1.1 + 0.55 * (look(noise, X + 900, F, 2.2) + 0.5 * look(fine, X, F, 9.0)), 0, 1)
    woods *= step(160, 420, D)
    paint = np.stack([lit, shape, woods, np.ones_like(lit)], -1).reshape(-1, 4)
    m.visual = trimesh.visual.ColorVisuals(m, vertex_colors=(paint * 255).astype(np.uint8))
    m.export(REPO + "/art/terrain/mountains.glb")

    # Trees: thick on the lower slopes, thinning with height and steepness.
    n = 700000
    u = rng.random(n)
    r = 118 * (5200 / 118) ** (u ** 0.62)
    t = np.radians(rng.uniform(-62, 62, n))
    x, f = np.sin(t) * r, np.cos(t) * r
    z = ground(x, f)
    s = np.hypot(ground(x + 6, f) - z, ground(x, f + 6) - z) / 6
    clump = look(noise, x + 900, f, 2.2) + 0.5 * look(fine, x, f, 9.0)
    keep = 1.45 - z / 1150 - np.clip(s - 1.05, 0, 9) * 1.1 + 0.55 * clump
    # Ski runs cut through the forest.
    for run_x, sway, wide in [(120, 60, 24), (560, 150, 40), (-260, 120, 34)]:
        mid = run_x * f / 700 + sway * np.sin(f / 210 + run_x)
        keep -= 2.5 * np.exp(-((x - mid) / wide) ** 2) * (f > 160)
    # And the village itself.
    keep -= 4 * np.exp(-((x - 32) / 44) ** 4) * (f < 150)
    ok = keep > rng.random(n) * 1.1
    x, f, z, r = x[ok], f[ok], z[ok], r[ok]
    # Spread the count over the view, not over the ground.
    pick = rng.random(len(r)) < np.clip(0.12 + r / 2200, 0, 1.4) * 0.34
    x, f, z = x[pick], f[pick], z[pick]
    tall = rng.uniform(7, 15.5, len(x)) * (1 + 0.9 * np.clip((np.hypot(x, f) - 900) / 2500, 0, 1)) * (1 - 0.35 * np.clip(z / 900, 0, 1))
    out = np.stack([x, z - 0.6, -f, tall, rng.random(len(x)) * 6.283, rng.integers(0, 4, len(x))], 1)
    out.astype(np.float32).tofile(REPO + "/art/terrain/forest.f32")
    print("terrain", V.shape, "trees", len(out), "near 300 m", int((np.hypot(x, f) < 300).sum()))


main()
