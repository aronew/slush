"""Clothed figures from rounded limbs, melted together into one surface."""
import numpy as np
from skimage import measure


def capsule(p, a, b, ra, rb):
    a, b = np.asarray(a, float), np.asarray(b, float)
    d = b - a
    t = np.clip(((p - a) @ d) / max(d @ d, 1e-9), 0, 1)
    return np.linalg.norm(p - a - t[..., None] * d, axis=-1) - (ra + (rb - ra) * t)


def melt(a, b, k):
    h = np.clip(0.5 + 0.5 * (b - a) / k, 0, 1)
    return b + (a - b) * h - k * h * (1 - h)


def surface(limbs, cell=0.03, k=0.05, grow=0.0, extra=None):
    """limbs: list of (a, b, ra, rb). Returns verts and triangle faces."""
    pts = np.array([q for l in limbs for q in (l[0], l[1])], float)
    r = max(max(l[2], l[3]) for l in limbs) + grow + 3 * cell
    lo, hi = pts.min(0) - r, pts.max(0) + r
    axes = [np.arange(lo[i], hi[i] + cell, cell) for i in range(3)]
    p = np.stack(np.meshgrid(*axes, indexing="ij"), -1)
    f = None
    for a, b, ra, rb in limbs:
        c = capsule(p, a, b, ra + grow, rb + grow)
        f = c if f is None else melt(f, c, k)
    if extra:
        f = extra(p, f)
    v, t, _, _ = measure.marching_cubes(f, 0.0, spacing=(cell,) * 3)
    return v + lo, t


def figure(pose, seed=0):
    """A bystander about 1.78 m tall, feet at the origin, facing +y.

    Returns {part: (verts, faces)} for jacket, trousers, dark (boots, gloves, hat).
    """
    r = np.random.default_rng(seed)
    s = pose.get("stride", 0.0)
    hip = np.array([0, 0, 0.93])
    chest = np.array([0, 0.02 + 0.05 * abs(s), 1.40])
    neck = chest + [0, 0.02, 0.14]
    out = {}
    legs, boots, arms, gloves = [], [], [], []
    for side, sw in ((-1, s), (1, -s)):
        h = hip + [0.10 * side, 0, 0]
        knee = np.array([0.12 * side, 0.30 * sw + 0.05, 0.50])
        foot = np.array([0.13 * side, 0.42 * sw - (0.10 if sw < 0 else 0), 0.10 + (0.06 if sw < 0 else 0)])
        legs += [(h, knee, 0.125, 0.105), (knee, foot, 0.105, 0.115)]
        boots += [(foot + [0, -0.05, -0.02], foot + [0, 0.16, -0.045], 0.075, 0.06)]
        sh = chest + [0.20 * side, 0, 0.06]
        if pose.get("carry") == side:
            elbow, hand = sh + [0.09 * side, -0.08, -0.27], sh + [0.12 * side, 0.12, -0.42]
        elif pose.get("cheer", 0) in (side, 2):
            elbow, hand = sh + [0.16 * side, 0.03, 0.22], sh + [0.12 * side, 0.08, 0.50]
        elif pose.get("sit"):
            elbow, hand = sh + [0.06 * side, 0.08, -0.26], sh + [0.02 * side, 0.30, -0.30]
        else:
            elbow, hand = sh + [0.08 * side, -0.22 * sw - 0.03, -0.27], sh + [0.09 * side, -0.32 * sw + 0.10, -0.50]
        arms += [(sh, elbow, 0.075, 0.068), (elbow, hand, 0.068, 0.058)]
        gloves += [(hand, hand + [0, 0.02, -0.07], 0.05, 0.042)]
    if pose.get("sit"):
        legs = []
        boots = []
        for side in (-1, 1):
            h, knee = hip + [0.10 * side, 0, 0], hip + [0.13 * side, 0.42, -0.02]
            foot = knee + [0, 0.05, -0.42]
            legs += [(h, knee, 0.12, 0.10), (knee, foot, 0.10, 0.10)]
            boots += [(foot + [0, -0.04, -0.02], foot + [0, 0.16, -0.05], 0.07, 0.06)]
    body = [(hip + [0, 0, 0.02], chest, 0.185, 0.20), (chest + [-0.13, 0, 0.04], chest + [0.13, 0, 0.04], 0.12, 0.12),
            (neck, neck + [0, 0.01, 0.04], 0.085, 0.085)]
    head = neck + [0, 0.03, 0.17]
    out["jacket"] = surface(body + arms)
    out["trousers"] = surface(legs)
    out["dark"] = surface(boots, 0.025), surface(gloves, 0.022), surface([(head, head + [0, -0.01, 0.05], 0.108, 0.105)], 0.025)
    return out
