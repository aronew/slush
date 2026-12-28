"""Models the rider you play as: clothes that fold, on bones the game can pose.

python make_player.py <repo> [--work <dir>] [--dress]
Writes art/models/player.glb and art/models/player_folds.json. The clothes are
settled in five poses by rider_clothes.py; --dress skips that and reuses <dir>.
The rider faces +y with their left at -x, standing on a board whose top is z = 0.
"""
import json, os, subprocess, sys, tempfile
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import bpy, bmesh
from kit import *
from rider_clothes import *

HERE = os.path.dirname(os.path.abspath(__file__))
ARGS = sys.argv[1:]
REPO = os.path.abspath(ARGS[0])
WORK = os.path.abspath(ARGS[ARGS.index("--work") + 1]) if "--work" in ARGS else tempfile.mkdtemp()
F = BIND
NECK, SPINE_UP, CHEST_OUT = F["hood"][0], F["chest"][1][:, 1], -F["chest"][1][:, 2]


def settle_all():
    run = lambda *a: subprocess.Popen([sys.executable, HERE + "/rider_clothes.py", *a, WORK])
    for step in (["cut"], ["settle", "bind"]):
        assert run(*step).wait() == 0
    jobs = [run("settle", n) for n in SIMS]
    assert all([j.wait() == 0 for j in jobs])


# ---------------------------------------------------------------- folds that follow the pose
ARM_BONES = ("delt", "twist", "arm", "fore")
Y, Z = 1, 2
# A fold shape fades in as these bone directions near the pose it was settled in.
REGIONS = {
    "jacket": {
        "l": (("stand", "deep", "left", "right"), [("arm_l", "chest", Y), ("fore_l", "arm_l", Y)]),
        "r": (("stand", "deep", "left", "right"), [("arm_r", "chest", Y), ("fore_r", "arm_r", Y)]),
        "body": (("stand", "deep", "left", "right"), [("pelvis", "chest", Y), ("pelvis", "chest", Z), ("thigh_l", "pelvis", Y), ("thigh_r", "pelvis", Y)]),
    },
    "trousers": {
        "l": (("stand", "deep"), [("thigh_l", "pelvis", Y), ("shin_l", "thigh_l", Y)]),
        "r": (("stand", "deep"), [("thigh_r", "pelvis", Y), ("shin_r", "thigh_r", Y)]),
    },
}


def feature(G, wants):
    return np.concatenate([G[ref][1].T @ G[bone][1][:, axis] for bone, ref, axis in wants])


def share(garment, region, v, w):
    """How much of each point belongs to a region. The regions add up to one."""
    own = lambda names: sum(w[:, BONES.index(n)] for n in names)
    if garment == "jacket":
        l, r = (own([b + s for b in ARM_BONES]) for s in ("_l", "_r"))
        return {"l": l, "r": r, "body": 1 - l - r}[region]
    left = smooth(0.06, -0.06, v[:, 0])
    return {"l": left, "r": 1 - left}[region]


def fold_table():
    out = []
    for garment, regions in REGIONS.items():
        for region, (poses, wants) in regions.items():
            x = np.array([feature(G, wants) for G in [BIND] + [pose(**SIMS[n]) for n in poses]])
            d = np.linalg.norm(x[:, None] - x[None], axis=2)
            width = float(np.median(d[np.triu_indices(len(x), 1)])) * 0.75
            k = np.exp(-(d / width) ** 2 / 2)
            c = np.linalg.solve(k + 1e-6 * np.eye(len(x)), np.eye(len(x)))
            out.append({"mesh": garment, "shapes": [n + "_" + region for n in poses], "bones": [[b, r, a] for b, r, a in wants],
                        "samples": x.round(5).tolist(), "width": round(width, 5), "mix": c[:, 1:].round(5).tolist()})
    return out


# ---------------------------------------------------------------- clothes
def refined(v, faces, thick, extra=None):
    """Rounder, and turned in at the openings so the cloth has an edge."""
    ob = mesh_object("tmp", v, faces)
    if extra:
        extra(ob)
    m = ob.modifiers.new("sub", "SUBSURF")
    m.levels = m.render_levels = 1
    s = ob.modifiers.new("solid", "SOLIDIFY")
    s.thickness, s.offset, s.use_rim_only = thick, 1.0, True
    me = bpy.data.meshes.new_from_object(ob.evaluated_get(bpy.context.evaluated_depsgraph_get()), preserve_all_data_layers=True, depsgraph=bpy.context.evaluated_depsgraph_get())
    old = ob.data
    bpy.data.objects.remove(ob)
    bpy.data.meshes.remove(old)
    return me


def per_vertex(me, name):
    a = np.empty(len(me.vertices) * 3, np.float32)
    me.attributes[name].data.foreach_get("vector", a)
    return a.reshape(-1, 3).astype(float)


def paint(me, rest, seams, loose):
    """Colours: r = folds, g = seams, b = where snow catches, a = how freely it flaps.
    The two UV sets hold where each point was on the flat garment, for the weave."""
    v, n = coords(me), coords(me, field="normal")
    e = np.empty(len(me.edges) * 2, np.int32)
    me.edges.foreach_get("vertices", e)
    e = e.reshape(-1, 2)
    deg = np.bincount(e.ravel(), minlength=len(v)).clip(1)
    mean, total = v.copy(), np.zeros(len(v))
    for i in range(9):
        mean = np.stack([np.bincount(e[:, 0], mean[e[:, 1], k], len(v)) + np.bincount(e[:, 1], mean[e[:, 0], k], len(v)) for k in range(3)], 1) / deg[:, None]
        if i in (2, 8):
            total += ((mean - v) * n).sum(1)
    cav = np.clip(total / 0.007, -1, 1)
    catch = np.clip(n[:, 2] * 0.5 + 0.42 * noise(v[:, 0], v[:, 1] + v[:, 2] * 1.3, 0.10, 41) + 0.30 * noise(v[:, 0], v[:, 2] - v[:, 1], 0.030, 42), 0, 1)
    for old in list(me.color_attributes):
        me.color_attributes.remove(old)
    c = me.color_attributes.new("Color", "FLOAT_COLOR", "POINT")
    c.data.foreach_set("color", np.stack([cav * 0.5 + 0.5, np.clip(seams, 0, 1), catch, np.clip(loose, 0, 1)], 1).astype(np.float32).ravel())
    lv = np.empty(len(me.loops), np.int32)
    me.loops.foreach_get("vertex_index", lv)
    for name, uv in (("UVMap", rest[:, :2]), ("Depth", np.stack([rest[:, 2], np.zeros(len(rest))], 1))):
        layer = me.uv_layers.get(name) or me.uv_layers.new(name=name)
        layer.uv.foreach_set("vector", uv[lv].astype(np.float32).ravel())
    for p in me.polygons:
        p.use_smooth = True


def hang(ob, w):
    """Vertex groups from a table of bone weights."""
    for i, b in enumerate(BONES):
        some = np.nonzero(w[:, i] > 0.002)[0]
        if len(some):
            g = ob.vertex_groups.new(name=b)
            for j in some:
                g.add([int(j)], float(w[j, i]), "REPLACE")


line = lambda d, w=0.0048: np.exp(-(d / w) ** 2)


def jacket_seams(p):
    q = p - F["pelvis"][0]
    front = p[:, 1] > NECK[1] - 0.30 + (p[:, 2] - 0.7) * 0.45
    body = (np.abs(p[:, 0]) < 0.235).astype(float)
    s = line(p[:, 0]) * front * body                                                       # zip
    s = np.maximum(s, 0.7 * line(np.abs(p[:, 0]) - 0.020) * front * body)                 # and its flap
    up = q @ SPINE_UP
    s = np.maximum(s, line(up - 0.335 - 0.10 * np.abs(p[:, 0])) * body)                    # yoke
    s = np.maximum(s, line((p - HEM_AT) @ HEM_UP - 0.028) * (np.abs(p[:, 0]) < 0.40))      # hem
    pocket = np.abs(np.abs(p[:, 0]) - 0.115 - (up - 0.10) * 0.25)
    s = np.maximum(s, line(pocket) * front * (up > 0.03) * (up < 0.17))
    for a, e, h in (("arm_l", "fore_l", "hand_l"), ("arm_r", "fore_r", "hand_r")):
        A, E, H = F[a][0], F[e][0], F[h][0]
        near = segment_distance(p, A, E) < 0.13
        s = np.maximum(s, line((along(p, A, E) - 0.16) * UPPER_ARM) * near * (along(p, A, E) < 0.4))
        s = np.maximum(s, line((along(p, E, H) - 0.88) * FOREARM) * (segment_distance(p, E, H) < 0.12))
    return s


def trouser_seams(p):
    s = np.zeros(len(p))
    for t, k, a, sign in (("thigh_l", "shin_l", "foot_l", -1), ("thigh_r", "shin_r", "foot_r", 1)):
        T, K, A = F[t][0], F[k][0], F[a][0]
        mine = p[:, 0] * sign > 0.01
        u, d = along(p, T, K), along(p, K, A)
        out = -F[k][1][:, 0] * -sign
        side_ = (p - (T + (K - T) * np.clip(u, 0, 1)[:, None])) @ out
        s = np.maximum(s, 0.9 * line((d - 0.16) * SHIN) * mine * (d < 0.4) * (u > 0.8))
        s = np.maximum(s, line(p[:, 2] - CUFF_Z - 0.022) * mine)
        # A cargo pocket on the outside of each thigh.
        x, y = (u - 0.58) * THIGH, (p - T) @ F[t][1][:, 2]
        box_ = np.maximum(np.abs(x) - 0.075, np.abs(y) - 0.060)
        s = np.maximum(s, line(box_) * mine * (side_ > 0.05))
        s = np.maximum(s, line(x + 0.042) * mine * (np.abs(y) < 0.060) * (side_ > 0.05))
    return s


def garment(name, mat, letter, seams, thick):
    c = np.load(WORK + "/cut.npz")
    q, w, flat = c[letter + "q"], c[letter + "w"], c[letter + "v"]
    e = edges_of(q)
    worn = np.load(WORK + "/bind.npz")[letter]
    if name == "trousers":
        # Taken in where the jacket covers them, so they never poke through it.
        probe = mesh_object("probe", worn, q)
        tuck = 0.020 * smooth(-0.01, 0.06, (flat - HEM_AT) @ HEM_UP)
        worn = worn - coords(probe.data, field="normal") * tuck[:, None]

    def tag(ob):
        ob.data.attributes.new("rest", "FLOAT_VECTOR", "POINT").data.foreach_set("vector", flat.astype(np.float32).ravel())
        for i in range(0, len(BONES), 3):
            a = np.zeros((len(w), 3), np.float32)
            part = w[:, i:i + 3]
            a[:, :part.shape[1]] = part
            ob.data.attributes.new("w%d" % i, "FLOAT_VECTOR", "POINT").data.foreach_set("vector", a.ravel())

    me = refined(worn, q, thick, tag)
    rest = per_vertex(me, "rest")
    fine = np.concatenate([per_vertex(me, "w%d" % i) for i in range(0, len(BONES), 3)], 1)[:, :len(BONES)]
    fine = np.clip(fine, 0, None)
    fine[fine < np.sort(fine, 1)[:, -4][:, None]] = 0
    fine /= fine.sum(1)[:, None]
    for a in [a.name for a in me.attributes if a.name == "rest" or a.name[0] == "w" and a.name[1:].isdigit()]:
        me.attributes.remove(me.attributes[a])
    free = np.ones(len(rest))
    for at, r in [(NECK, 0.26)] + [(F["hand" + s][0], 0.12) for s in ("_l", "_r")]:
        free *= smooth(r * 0.5, r, np.linalg.norm(rest - at, axis=1))
    paint(me, rest, seams(rest), free)
    me.materials.clear()
    me.materials.append(material(mat))
    ob = bpy.data.objects.new(name, me)
    bpy.context.scene.collection.objects.link(ob)
    hang(ob, fine)
    base = coords(me)
    ob.shape_key_add(name="Basis")
    for region, (poses, _) in REGIONS[name].items():
        mask = share(name, region, worn, w)[:, None]
        for n in poses:
            d = unbend(np.load(WORK + "/" + n + ".npz")[letter], w, pose(**SIMS[n])) - np.load(WORK + "/bind.npz")[letter]
            d = spread(d, e, 1)
            size = np.linalg.norm(d, axis=1)[:, None]
            d *= np.minimum(1, 0.085 / np.maximum(size, 1e-6))
            shape = refined(worn + d * mask, q, thick)
            key = ob.shape_key_add(name=n + "_" + region)
            key.value = 0
            key.data.foreach_set("co", coords(shape).astype(np.float32).ravel())
            print(name, n + "_" + region, "mm", round(1000 * float(np.linalg.norm(coords(shape) - base, axis=1).max())))
    return ob


# ---------------------------------------------------------------- everything else
def solid_shape(name, mat, limbs, cell, shape=None, polish=0):
    pts = np.array([q for l in limbs for q in l[:2]])
    pad = max(max(l[2:4]) for l in limbs) + 3 * cell
    lo, hi = pts.min(0) - pad, pts.max(0) + pad
    p = np.stack(np.meshgrid(*[np.arange(lo[i], hi[i] + cell, cell) for i in range(3)], indexing="ij"), -1).astype(np.float32)
    f = None
    for l in limbs:
        c = capsule(p, *l[:4])
        f = c if f is None else melt(f, c, l[4] if len(l) > 4 else 0.05)
    if shape:
        f = shape(p, f)
    v, t, _, _ = measure.marching_cubes(f, 0.0, spacing=(cell,) * 3)
    ob = mesh_object(name, v + lo, t, mat)
    if polish:
        bm = bmesh.new()
        bm.from_mesh(ob.data)
        for _ in range(polish):
            bmesh.ops.smooth_vert(bm, verts=bm.verts, factor=0.5, use_axis_x=True, use_axis_y=True, use_axis_z=True)
        bm.to_mesh(ob.data)
        bm.free()
    m = ob.modifiers.new("thin", "DECIMATE")
    m.ratio = 0.42
    me = bpy.data.meshes.new_from_object(ob.evaluated_get(bpy.context.evaluated_depsgraph_get()))
    ob.modifiers.clear()
    ob.data = me
    return ob


def on_bones(ob, **share_):
    """share_: bone=weights (a number, or a function of the points)."""
    v = coords(ob.data)
    w = np.zeros((len(v), len(BONES)))
    for b, s in share_.items():
        w[:, BONES.index(b)] = s(v) if callable(s) else s
    hang(ob, w / w.sum(1)[:, None])
    return ob


def hood():
    side_ = np.cross(CHEST_OUT, SPINE_UP)
    at, size = NECK + SPINE_UP * 0.056 - CHEST_OUT * 0.026, 1.16
    flat = lambda p: ((p - at) @ side_ / size, (p - at) @ CHEST_OUT / size, (p - at) @ SPINE_UP / size)

    def shape(p, f):
        u, w, z = flat(p)
        behind = smooth(0.02, -0.10, w)
        # The collar, thinner across the throat than round the back.
        ring = np.sqrt((np.sqrt(u * u + (w * 1.05) ** 2) - 0.103) ** 2 + ((z + 0.25 * w) * (1.25 - 0.25 * behind)) ** 2) - (0.032 + 0.013 * behind)
        pouch = np.sqrt((u / 1.12) ** 2 + ((w + 0.125) / 0.74) ** 2 + ((z + 0.080 - 0.5 * u * u) / 1.32) ** 2) - 0.100
        g = melt(ring, pouch, 0.055)
        # The way in, sagging open behind the neck.
        mouth = np.sqrt((u / 1.25) ** 2 + ((w + 0.118) / 0.52) ** 2 + ((z - 0.052 - 2.2 * u * u) / 0.95) ** 2) - 0.062
        g = -melt(-g, mouth, 0.012)
        # Cloth hanging from both sides of the neck: a few wide swags, deepest low down.
        hang_ = z - 5.5 * u * u + 0.02 * noise(u, w, 0.07, 21)
        swag = np.sin(hang_ * 92 + 1.1) * smooth(0.00, -0.07, z) * smooth(-0.19, -0.13, z) * smooth(0.115, 0.05, np.abs(u))
        return (g - 0.0030 * swag * behind + 0.0016 * noise(u, w + z, 0.045, 22)) * size

    ob = solid_shape("hood_cloth", "jacket", [(NECK - 0.28, NECK + 0.26, 0.02, 0.02)], 0.0085, shape, 3)
    v = coords(ob.data)
    u, w, z = flat(v)
    # Three panels, sewn down the back.
    seams = line(np.abs(u) - 0.042 - 0.10 * np.clip(z + 0.10, 0, 1), 0.0040) * smooth(-0.10, -0.13, w)
    paint(ob.data, v, seams, smooth(-0.02, -0.16, (v - NECK) @ CHEST_OUT))
    # Sewn to the collar in front, loose behind.
    back = lambda p: smooth(0.05, -0.12, (p - NECK) @ CHEST_OUT)
    return on_bones(ob, hood=back, chest=lambda p: 1.001 - back(p))


H, HR = F["head"]
FACE, CROWN = -HR[:, 2], HR[:, 1]
CHEEK = np.cross(CROWN, FACE)
AX = (CHEEK, FACE, CROWN)


def ellipsoid(p, at, axes, radii):
    q = np.stack([(p - at) @ a / r for a, r in zip(axes, radii)], -1)
    return (np.linalg.norm(q, axis=-1) - 1) * min(radii)


def ribbon(b, mat, path, normal_of, wide, thick, wide_dir):
    n = len(path)
    vs = []
    for i, p in enumerate(path):
        o, w = normal_of(i), wide_dir(i)
        vs += [p - w * wide / 2, p + w * wide / 2, p + w * wide / 2 + o * thick, p - w * wide / 2 + o * thick]
    fs = [(i * 4 + k, i * 4 + (k + 1) % 4, i * 4 + 4 + (k + 1) % 4, i * 4 + 4 + k) for i in range(n - 1) for k in range(4)]
    b.add(mat, np.array(vs), fs + [(3, 2, 1, 0), tuple((n - 1) * 4 + k for k in range(4))])


def head():
    limbs = [(H - 0.05, H + 0.05, 0.11, 0.11)]
    made = []
    under = NECK - SPINE_UP * 0.02
    gaiter = solid_shape("gaiter", "gaiter", limbs + [(under, under, 0.09, 0.09)], 0.009, lambda p, f: melt(
        ellipsoid(p, H - CROWN * 0.032 + FACE * 0.010, AX, (0.084, 0.102, 0.116)), capsule(p, H - CROWN * 0.05, under, 0.073, 0.092), 0.03)
        + 0.0028 * np.sin((p - H) @ CROWN * 150 + 2.5 * noise(p[..., 0], p[..., 1], 0.09, 23)) * smooth(-0.045, -0.075, (p - H) @ CROWN), 2)
    up = lambda p: smooth(0.02, 0.14, (p - under) @ unit(H - under))
    made.append(on_bones(gaiter, head=up, chest=lambda p: 1.001 - up(p)))

    def beanie(p, f):
        q = p - H
        # Tipped back: higher over the goggles, lower behind.
        a, z = np.arctan2(q @ CHEEK, q @ FACE), q @ CROWN - 0.20 * (q @ FACE)
        g = ellipsoid(p, H + CROWN * 0.030, AX, (0.098, 0.115, 0.108))
        g = g - 0.0075 * smooth(0.034, 0.028, np.abs(z - 0.028)) + 0.0016 * np.cos(a * 46) * smooth(0.125, 0.09, z)
        return np.maximum(g, -(z + 0.004))

    made.append(on_bones(solid_shape("beanie", "knit", limbs, 0.0055, beanie), head=1))

    def shield(w, h, mid_r, half_t, notch):
        """A rounded plate wrapped around the face: w and h are half its size along the curve."""
        def shape(p, f):
            q = p - H + CROWN * 0.006
            x, y, z = (q @ CHEEK) / 0.87, q @ FACE, q @ CROWN
            arc = np.arctan2(x, y) * 0.125
            tall = h * (1 - 0.10 * (arc / w) ** 2)
            dx, dz = np.abs(arc) - w + 0.030, np.abs(z) - tall + 0.030
            flat = np.sqrt(np.maximum(dx, 0) ** 2 + np.maximum(dz, 0) ** 2) + np.minimum(np.maximum(dx, dz), 0) - 0.030
            flat = np.maximum(flat, notch - np.sqrt((arc / 1.25) ** 2 + (z + h + 0.004) ** 2))
            deep = np.abs(np.hypot(x, y) - mid_r) - half_t
            r = 0.006
            return np.sqrt(np.maximum(flat + r, 0) ** 2 + np.maximum(deep + r, 0) ** 2) + np.minimum(np.maximum(flat + r, deep + r), 0) - r
        return shape

    made.append(on_bones(solid_shape("goggles", "goggle_frame", limbs, 0.005, shield(0.140, 0.050, 0.112, 0.021, 0.022), 1), head=1))
    made.append(on_bones(solid_shape("lens", "lens", limbs, 0.0042, shield(0.127, 0.040, 0.117, 0.0205, 0.024), 1), head=1))
    k = Build("strap")
    path = np.array([H + CHEEK * math.sin(a) * 0.111 + FACE * math.cos(a) * 0.129 + CROWN * (0.010 - 0.016 * math.cos(a)) for a in np.linspace(0.92, 2 * math.pi - 0.92, 80)])
    ribbon(k, "strap", path, lambda i: unit(path[i] - H - CROWN * ((path[i] - H) @ CROWN)), 0.038, 0.003, lambda i: CROWN)
    made += [on_bones(o, head=1) for o in k.finish()]
    return made


def glove(s, sign):
    wr, R = F["hand" + s]
    d, thumb, back = -R[:, 1], R[:, 2], -R[:, 0] * sign      # fingers, thumb side, back of the hand
    c = wr + d * 0.085
    L = [(wr - d * 0.055, wr + d * 0.030, 0.056, 0.052, 0.012), (wr + d * 0.03, c, 0.043, 0.040, 0.03), (c - thumb * 0.026, c + thumb * 0.026 + d * 0.01, 0.031, 0.031, 0.03)]
    for o, l in ((-0.042, 0.058), (-0.014, 0.072), (0.015, 0.074), (0.043, 0.062)):
        a = c + thumb * o + d * 0.025
        fan = unit(d + thumb * o * 4 - back * 0.32)
        b = a + fan * l * 0.55
        L += [(a, b, 0.0195, 0.0185, 0.010), (b, b + unit(fan - back * 0.75) * l * 0.55, 0.0185, 0.0160, 0.008)]
    t0 = c + thumb * 0.038 - d * 0.035
    t1 = t0 + thumb * 0.030 + d * 0.034 - back * 0.006
    L += [(t0, t1, 0.020, 0.017, 0.015), (t1, t1 + d * 0.036 + thumb * 0.004 - back * 0.010, 0.017, 0.0145, 0.012)]
    ob = solid_shape("glove" + s, "glove", L, 0.0054, None, 2)
    out = lambda p: smooth(0.0, 0.035, (p - c) @ d)
    return on_bones(ob, **{"fingers" + s: out, "hand" + s: lambda p: 1.001 - out(p)})


UP, ACROSS, TOE = V(0, 0, 1), V(1, 0, 0), V(0, 1, 0)


def feet():
    """Boots on the foot bones; bindings, which belong to the board."""
    boots, board = [], Build("board")
    for s_, turn_out in (("_l", -0.20), ("_r", 0.22)):
        a0 = F["foot" + s_][0][0]
        d = unit(TOE + ACROSS * turn_out)
        s = np.cross(d, UP)
        P = lambda f, o, z: ACROSS * a0 + d * f + s * o + UP * z
        shin = unit(F["shin" + s_][0] - F["foot" + s_][0])
        L = [(P(-0.050, 0, 0.075), P(-0.050, 0, 0.085) + shin * 0.17, 0.062, 0.068, 0.03), (P(-0.055, 0, 0.060), P(0.11, 0, 0.058), 0.056, 0.050, 0.05),
             (P(-0.02, 0, 0.16), P(0.05, 0, 0.10), 0.060, 0.052, 0.05), (P(0.11, -0.014, 0.052), P(0.135, 0.014, 0.050), 0.047, 0.044, 0.03)]

        def boot(p, f):
            q = p - ACROSS * a0
            z, x = q @ UP, q @ d
            return np.maximum(f + 0.0022 * np.cos(z * 150 + x * 60) * (z > 0.10), -(z - 0.030))

        cuff = lambda p: 0.55 * smooth(0.12, 0.25, p[:, 2])
        boots.append(on_bones(solid_shape("boot" + s_, "boot", L, 0.0068, boot, 1), **{"shin" + s_: cuff, "foot" + s_: lambda p: 1.0 - cuff(p)}))
        k = Build("sole" + s_)
        ring = [(0.155 * math.cos(q) + 0.035, 0.054 * math.sin(q) * (1 + 0.12 * math.cos(q))) for q in np.linspace(0, 2 * math.pi, 40, endpoint=False)]
        n = len(ring)
        k.add("sole", np.array([P(x, o, 0.020) for x, o in ring] + [P(x, o, 0.046) for x, o in ring]),
              [tuple(range(n))[::-1], tuple(range(n, 2 * n))] + [(i, (i + 1) % n, n + (i + 1) % n, n + i) for i in range(n)])
        boots += [on_bones(o, **{"foot" + s_: 1}) for o in k.finish()]
        board.prism("binding", [P(-0.12, -0.068, 0.004), P(0.13, -0.066, 0.004), P(0.13, 0.066, 0.004), P(-0.12, 0.068, 0.004),
                                P(-0.12, -0.064, 0.020), P(0.13, -0.060, 0.020), P(0.13, 0.060, 0.020), P(-0.12, 0.064, 0.020)])

        def back_plate(rows, gaps):
            for z0, z1, w0, w1, l0, l1 in rows:
                edge = lambda a, r, z, w, l: P(-0.050 - l - (0.078 - r) * math.cos(a * w), (0.074 - r) * math.sin(a * w), z)
                for g0, g1 in gaps:
                    A = np.linspace(g0, g1, 9)
                    for r, flip in ((0.0, 1), (0.007, -1)):
                        G = np.array([[edge(a, r, z, w, l) for a in A[::flip]] for z, w, l in ((z0, w0, l0), (z1, w1, l1))])
                        board.sheet("binding", G[..., 0], G[..., 1], G[..., 2])
                    for a in (g0, g1):
                        G = np.array([[edge(a, r, z, w, l) for r in (0, 0.007)] for z, w, l in ((z0, w0, l0), (z1, w1, l1))])
                        board.sheet("edge_dark", G[..., 0], G[..., 1], G[..., 2])

        back_plate([(0.012, 0.050, 1.25, 1.2, 0.0, 0.0)], [(-1.4, 1.4)])
        back_plate([(0.050, 0.085, 0.95, 0.90, 0.002, 0.006)], [(-1.0, 1.0)])
        back_plate([(0.085, 0.175, 0.90, 0.80, 0.006, 0.020)], [(-1.0, -0.42), (0.42, 1.0)])
        back_plate([(0.175, 0.205, 0.80, 0.70, 0.020, 0.026), (0.205, 0.222, 0.70, 0.48, 0.026, 0.029)], [(-1.0, 1.0)])
        for f0, z0, r0, lift in ((0.012, 0.135, 0.070, 0.058), (0.105, 0.052, 0.058, 0.050)):
            path = np.array([P(f0 + 0.018 * math.cos(a), r0 * 1.02 * math.sin(a), z0 - 0.055 + (lift + 0.058) * math.cos(a)) for a in np.linspace(-1.62, 1.62, 26)])
            c0 = P(f0, 0, z0 - 0.05)
            wide = unit(d - UP * (0.35 if f0 < 0.05 else 0.2))
            ribbon(board, "strap", path, lambda i: unit(path[i] - c0), 0.040, 0.007, lambda i: wide)
            ribbon(board, "buckle", path[4:8], lambda i: unit(path[4 + i] - c0), 0.026, 0.015, lambda i: wide)
    return boots, board


def deck(board):
    n, half = 90, 0.78
    t = np.linspace(-1, 1, n)
    wide = (0.148 - 0.022 * (1 - t ** 2)) * np.sqrt(np.clip(1 - np.clip((np.abs(t) - 0.80) / 0.20, 0, 1) ** 2.2, 0, 1))
    rise = 0.075 * np.clip((np.abs(t) - 0.74) / 0.26, 0, 1) ** 1.9
    A_, B_ = np.meshgrid(t, np.linspace(-1, 1, 15), indexing="ij")
    for z, mat, flip in ((0.004, "topsheet", False), (-0.006, "base", True)):
        P_ = np.stack([A_ * half, B_ * wide[:, None], np.repeat(rise[:, None], 15, 1) + z], -1)
        i = np.arange(A_.size).reshape(A_.shape)
        q = np.stack([i[:-1, :-1], i[1:, :-1], i[1:, 1:], i[:-1, 1:]], -1).reshape(-1, 4)
        q = q[:, ::-1] if flip else q
        board.add(mat, P_.reshape(-1, 3), q, np.stack([B_ * 0.5 + 0.5, A_ * 0.5 + 0.5], -1).reshape(-1, 2)[q], True)
    for sgn in (-1, 1):
        a = np.stack([t * half, sgn * wide, rise + 0.004], 1)
        board.add("edge", np.concatenate([a, a - UP * 0.010]), [(i, i + 1, n + i + 1, n + i) if sgn > 0 else (i, n + i, n + i + 1, i + 1) for i in range(n - 1)], None, True)


def skeleton(parts):
    arm = bpy.data.objects.new("Skeleton", bpy.data.armatures.new("Skeleton"))
    bpy.context.scene.collection.objects.link(arm)
    bpy.context.view_layer.objects.active = arm
    bpy.ops.object.mode_set(mode="EDIT")
    from mathutils import Matrix
    for b in BONES:
        o, R = F[b]
        e = arm.data.edit_bones.new(b)
        e.head, e.tail = o, o + R[:, 1] * 0.08
        m = Matrix(np.concatenate([np.concatenate([R, o[:, None]], 1), [[0, 0, 0, 1]]]).tolist())
        e.matrix = m
    bpy.ops.object.mode_set(mode="OBJECT")
    for ob in parts:
        ob.parent = arm
        ob.modifiers.new("Skeleton", "ARMATURE").object = arm
    return arm


def joined(name, obs):
    bpy.ops.object.select_all(action="DESELECT")
    for o in obs:
        o.select_set(True)
    bpy.context.view_layer.objects.active = obs[0]
    bpy.ops.object.join()
    obs[0].name = obs[0].data.name = name
    return obs[0]


if __name__ == "__main__":
    if "--dress" not in ARGS:
        settle_all()
    reset()
    boots, board = feet()
    deck(board)
    kit = joined("kit", head() + [glove("_l", -1), glove("_r", 1)] + boots)
    parts = [garment("jacket", "jacket", "j", jacket_seams, 0.005), garment("trousers", "trousers_near", "t", trouser_seams, 0.005), hood(), kit]
    arm = skeleton(parts)
    under = joined("board", board.finish())
    bpy.ops.wm.save_as_mainfile(filepath=REPO + "/art/blender/player.blend", compress=True)
    bpy.ops.object.select_all(action="DESELECT")
    for o in parts + [arm, under]:
        o.select_set(True)
    bpy.ops.export_scene.gltf(filepath=REPO + "/art/models/player.glb", export_format="GLB", use_selection=True, export_apply=False, export_yup=True, export_tangents=False,
                              export_vertex_color="ACTIVE", export_materials="EXPORT", export_image_format="NONE", export_skins=True, export_morph=True, export_morph_normal=True,
                              export_animations=False, export_rest_position_armature=True)
    with open(REPO + "/art/models/player_folds.json", "w") as f:
        json.dump({"regions": fold_table()}, f, indent=1)
    for o in parts + [under]:
        print(o.name, len(o.data.vertices), "verts", sum(len(p.vertices) - 2 for p in o.data.polygons), "tris")
    print("glb MB", round(os.path.getsize(REPO + "/art/models/player.glb") / 1e6, 1))
