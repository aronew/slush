"""Models the hero rider in the mockup's boardslide, with simulated clothes.

python make_rider.py <repo>
x right, y ahead, z up, in metres, already placed on the rail of make_set.py.
The jacket and trousers are cut from a melted-limb body, given spare cloth, and
dropped onto that body so they crease the way fabric does.
"""
import sys, os
sys.path.insert(0, os.path.dirname(__file__))
import numpy as np
import bpy
import bmesh
from mathutils import Vector
from skimage import measure
from kit import *
from people import capsule, melt

REPO = sys.argv[-1]
reset()
V3 = lambda *a: np.array(a, float)
DROP = V3(0, 0, -0.050)

J = {k: V3(*v) + DROP for k, v in {
    "head": (0.005, 4.99, 2.775), "neck": (-0.115, 4.93, 2.655), "chest": (-0.165, 4.87, 2.53), "belly": (-0.275, 4.74, 2.33),
    "hip": (-0.365, 4.62, 2.17),
    "l_sh": (-0.345, 4.90, 2.675), "l_el": (-0.625, 4.80, 2.745), "l_wr": (-0.885, 4.69, 2.690), "l_ha": (-0.985, 4.65, 2.640),
    "r_sh": (0.035, 4.85, 2.500), "r_el": (0.275, 4.74, 2.305), "r_wr": (0.500, 4.69, 2.140), "r_ha": (0.585, 4.68, 2.070),
    "l_hip": (-0.465, 4.63, 2.150), "l_kn": (-0.545, 4.92, 1.870), "l_an": (-0.507, 4.72, 1.530),
    "r_hip": (-0.275, 4.60, 2.140), "r_kn": (-0.085, 4.87, 1.840), "r_an": (-0.117, 4.66, 1.400)}.items()}

# The board lies under both feet.
across = J["r_an"] - J["l_an"]
across /= np.linalg.norm(across)
toe = V3(0, 1, 0.02)
toe -= across * (toe @ across)
toe /= np.linalg.norm(toe)
deck_up = np.cross(across, toe)
deck_up /= np.linalg.norm(deck_up)
mid = (J["r_an"] + J["l_an"]) / 2 - deck_up * 0.150


def on_board(a, b, c):
    """a along the board to the right, b toward the toes, c up off the deck."""
    return mid + across * a + toe * b + deck_up * c


# ---------------------------------------------------------------- solid shapes
def grid_of(points, pad, cell):
    lo, hi = np.min(points, 0) - pad, np.max(points, 0) + pad
    ax = [np.arange(lo[i], hi[i] + cell, cell) for i in range(3)]
    return lo, np.stack(np.meshgrid(*ax, indexing="ij"), -1).astype(np.float32)


def skin(limbs, cell, k=0.05, grow=0.0, extra=None):
    pts = np.array([q for l in limbs for q in l[:2]])
    lo, p = grid_of(pts, max(max(l[2:4]) for l in limbs) + grow + 3 * cell, cell)
    f = None
    for l in limbs:
        c = capsule(p, l[0], l[1], l[2] + grow, l[3] + grow)
        f = c if f is None else melt(f, c, l[4] if len(l) > 4 else k)
    if extra:
        f = extra(p, f)
    v, t, _, _ = measure.marching_cubes(f, 0.0, spacing=(cell,) * 3)
    return v + lo, t


def mesh_object(name, v, faces, mat, smooth_=True):
    me = bpy.data.meshes.new(name)
    me.from_pydata(np.asarray(v).tolist(), [], [tuple(int(i) for i in f) for f in faces])
    me.materials.append(material(mat))
    me.update()
    for p in me.polygons:
        p.use_smooth = smooth_
    ob = bpy.data.objects.new(name, me)
    bpy.context.scene.collection.objects.link(ob)
    return ob


def coords(me):
    a = np.empty(len(me.vertices) * 3, np.float32)
    me.vertices.foreach_get("co", a)
    return a.reshape(-1, 3)


def tidy(ob, iters=6):
    """Even out marching-cubes triangles so cloth behaves the same everywhere."""
    bm = bmesh.new()
    bm.from_mesh(ob.data)
    for _ in range(iters):
        bmesh.ops.smooth_vert(bm, verts=bm.verts, factor=0.5, use_axis_x=True, use_axis_y=True, use_axis_z=True)
    bm.to_mesh(ob.data)
    bm.free()


T = J
torso = [(T["hip"] + V3(-0.06, 0, 0.0), T["hip"] + V3(0.06, 0, 0.0), 0.150, 0.150), (T["hip"], T["belly"], 0.165, 0.168, 0.08),
         (T["belly"], T["chest"], 0.168, 0.178, 0.08), (T["l_sh"], T["r_sh"], 0.100, 0.100, 0.09), (T["chest"], T["neck"], 0.13, 0.068, 0.07)]
arms = [(T["l_sh"], T["l_el"], 0.074, 0.058), (T["l_el"], T["l_wr"], 0.058, 0.044), (T["r_sh"], T["r_el"], 0.074, 0.058), (T["r_el"], T["r_wr"], 0.058, 0.044)]
# Fuller than a real leg, for the air inside baggy trousers.
legs = [(T["l_hip"], T["l_kn"], 0.122, 0.100), (T["l_kn"], T["l_an"], 0.100, 0.088), (T["r_hip"], T["r_kn"], 0.122, 0.100), (T["r_kn"], T["r_an"], 0.100, 0.088),
        (T["l_hip"], T["r_hip"], 0.142, 0.142)]


def dummy(limbs):
    ob = mesh_object("body", *skin(limbs, 0.022), "dark")
    tidy(ob, 2)
    ob.modifiers.new("Collision", "COLLISION")
    ob.collision.thickness_outer = 0.008
    ob.collision.cloth_friction = 12
    return ob


def along_limb(p, a, b):
    d = b - a
    return ((p - a) @ d) / (d @ d)


# ---------------------------------------------------------------- jacket
spine = T["neck"] - T["hip"]
spine /= np.linalg.norm(spine)
hem_at = T["hip"] - spine * 0.085


def jacket_cut(p, f):
    # Flat ends: the hem, and the cuffs at each wrist.
    f = np.maximum(f, -((p - hem_at) @ spine))
    for e, w in (("l_el", "l_wr"), ("r_el", "r_wr")):
        d = T[w] - T[e]
        d /= np.linalg.norm(d)
        near = np.linalg.norm(p - T[w], axis=-1) < 0.16
        f = np.where(near, np.maximum(f, (p - T[w]) @ d - 0.015), f)
    return f


jacket_limbs = [(T["hip"] - spine * 0.10 + V3(-0.07, 0, 0), T["hip"] - spine * 0.10 + V3(0.07, 0, 0), 0.208, 0.208, 0.10),
                (T["hip"] + V3(-0.05, 0, 0), T["hip"] + V3(0.05, 0, 0), 0.200, 0.200, 0.08)] + \
               [(a, b, ra + 0.026, rb + 0.026, *(k or [0.06])) for a, b, ra, rb, *k in torso] + \
               [(a, b, ra + 0.026, rb + (0.026 if rb > 0.05 else 0.020), 0.06) for a, b, ra, rb in arms]
jacket = mesh_object("jacket", *skin(jacket_limbs, 0.0135, extra=jacket_cut), "jacket")
tidy(jacket)

# ---------------------------------------------------------------- trousers
waist_up = spine
trouser_limbs = [(T["l_hip"], T["l_kn"], 0.154, 0.142, 0.05), (T["l_kn"], T["l_an"] + deck_up * 0.02, 0.142, 0.126, 0.05),
                 (T["r_hip"], T["r_kn"], 0.154, 0.142, 0.05), (T["r_kn"], T["r_an"] + deck_up * 0.02, 0.142, 0.126, 0.05),
                 (T["l_hip"], T["r_hip"], 0.166, 0.166, 0.07), (T["hip"], T["belly"], 0.168, 0.140, 0.06)]
waist = T["hip"] + spine * 0.10


def trouser_cut(p, f):
    f = np.maximum(f, (p - waist) @ spine)
    for a in ("l_an", "r_an"):
        near = np.linalg.norm(p - T[a], axis=-1) < 0.27
        f = np.where(near, np.maximum(f, -((p - T[a]) @ deck_up) - 0.010), f)
    return f


trousers = mesh_object("trousers", *skin(trouser_limbs, 0.0145, extra=trouser_cut), "trousers_near")
tidy(trousers)


def open_ends(ob, planes):
    """Remove the flat caps the cuts left, so garments are open like real ones."""
    bm = bmesh.new()
    bm.from_mesh(ob.data)
    gone = []
    for f in bm.faces:
        c = f.calc_center_median()
        for at, n, reach in planes:
            if abs((c - Vector(at)).dot(Vector(n))) < 0.022 and f.normal.dot(Vector(n)) > 0.62 and (c - Vector(at)).length < reach:
                gone.append(f)
                break
    bmesh.ops.delete(bm, geom=gone, context="FACES")
    # Keep the main piece only.
    seen, best = set(), []
    for v in bm.verts:
        if v in seen:
            continue
        stack, piece = [v], []
        seen.add(v)
        while stack:
            q = stack.pop()
            piece.append(q)
            for e in q.link_edges:
                o = e.other_vert(q)
                if o not in seen:
                    seen.add(o)
                    stack.append(o)
        if len(piece) > len(best):
            best = piece
    keep = set(best)
    bmesh.ops.delete(bm, geom=[v for v in bm.verts if v not in keep], context="VERTS")
    bm.to_mesh(ob.data)
    bm.free()


def unit(v):
    return v / np.linalg.norm(v)


open_ends(jacket, [(hem_at, -spine, 0.4)] + [(T[w] + unit(T[w] - T[e]) * 0.015, unit(T[w] - T[e]), 0.13) for e, w in (("l_el", "l_wr"), ("r_el", "r_wr"))])
open_ends(trousers, [(waist, spine, 0.3)] + [(T[a] - deck_up * 0.010, -deck_up, 0.24) for a in ("l_an", "r_an")])


SLACK = 0.27


def sew(ob, pins, spare, stiff, frames, weight, bend_=2.0):
    """Give the cloth spare length, pin the parts that are held, let it settle."""
    v = coords(ob.data)
    ob["rest"] = 0
    rest = ob.data.attributes.new("rest", "FLOAT_VECTOR", "POINT")
    rest.data.foreach_set("vector", v.ravel())
    g = ob.vertex_groups.new(name="pin")
    w = np.zeros(len(v))
    for at, inner, outer, most in pins:
        w = np.maximum(w, most * (1 - smooth(inner, outer, np.linalg.norm(v - at, axis=1))))
    for i in np.nonzero(w > 0.01)[0]:
        g.add([int(i)], float(w[i]), "REPLACE")
    # Spare cloth: the fabric remembers being bigger than the shape it is worn in.
    mid_ = v.mean(0)
    ob.shape_key_add(name="worn")
    key = ob.shape_key_add(name="cut")
    big = mid_ + (v - mid_) * (1 + SLACK * spare(v))[:, None]
    key.data.foreach_set("co", big.astype(np.float32).ravel())
    key.value = 0.0
    c = ob.modifiers.new("Cloth", "CLOTH")
    k = c.settings
    k.quality, k.mass, k.air_damping = 7, 0.25, 2.0
    k.tension_stiffness = k.compression_stiffness = stiff
    k.shear_stiffness, k.bending_stiffness = stiff * 0.4, bend_
    k.tension_damping = k.compression_damping = 12
    k.effector_weights.gravity = weight
    k.vertex_group_mass, k.pin_stiffness = "pin", 1.0
    k.rest_shape_key = key
    c.collision_settings.distance_min = 0.006
    c.collision_settings.collision_quality = 3
    c.collision_settings.use_self_collision = False
    c.point_cache.frame_start, c.point_cache.frame_end = 1, frames
    sc = bpy.context.scene
    sc.frame_start, sc.frame_end = 1, frames
    for f in range(1, frames + 1):
        sc.frame_set(f)
    dg = bpy.context.evaluated_depsgraph_get()
    out = coords(ob.evaluated_get(dg).to_mesh())
    ob.modifiers.remove(c)
    ob.shape_key_clear()
    ob.data.vertices.foreach_set("co", out.astype(np.float32).ravel())
    ob.data.update()
    print(ob.name, len(v), "verts moved", float(np.linalg.norm(out - v, axis=1).mean()), float(np.linalg.norm(out - v, axis=1).max()))


def jacket_spare(v):
    lower = 1 - smooth(-0.05, 0.42, (v - T["hip"]) @ spine)
    sleeve = np.maximum(smooth(0.0, 0.5, along_limb(v, T["l_sh"], T["l_el"])) * (v[:, 0] < -0.42), smooth(0.0, 0.5, along_limb(v, T["r_sh"], T["r_el"])) * (v[:, 0] > 0.10))
    calm = np.ones(len(v))
    for w in ("l_wr", "r_wr"):
        calm *= smooth(0.03, 0.16, np.linalg.norm(v - T[w], axis=1))
    hem = smooth(0.0, 0.10, (v - hem_at) @ spine)
    return np.clip(0.55 + 0.25 * lower + 0.35 * sleeve, 0, 1)


def trouser_spare(v):
    shin = np.maximum(smooth(0.35, 1.0, along_limb(v, T["l_kn"], T["l_an"])) * (v[:, 0] < -0.32), smooth(0.35, 1.0, along_limb(v, T["r_kn"], T["r_an"])) * (v[:, 0] > -0.32))
    return np.clip(0.55 + 0.45 * shin, 0, 1)


FRAMES = 12 if "--quick" in sys.argv else 30
body = dummy(torso + arms + legs)
sew(trousers, [(waist, 0.17, 0.24, 1.0), (T["l_an"], 0.06, 0.12, 0.3), (T["r_an"], 0.06, 0.12, 0.3)], trouser_spare, 15, FRAMES, 1.0, 0.8)
bpy.data.objects.remove(body)
# The jacket hangs over the trousers themselves.
body = dummy(torso + arms)
over = trousers.modifiers.new("Collision", "COLLISION")
trousers.collision.thickness_outer = 0.010
sew(jacket, [(T["neck"], 0.10, 0.20, 1.0), (T["l_wr"], 0.05, 0.09, 1.0), (T["r_wr"], 0.05, 0.09, 1.0)], jacket_spare, 18, FRAMES, 0.55, 0.8)
trousers.modifiers.remove(over)


# ---------------------------------------------------------------- paint and finish
def finish_cloth(ob, thick, seams):
    """Smooth, thicken, and mark seams, cavities and caught snow in the colours."""
    m = ob.modifiers.new("sub", "SUBSURF")
    m.levels = m.render_levels = 1
    s = ob.modifiers.new("solid", "SOLIDIFY")
    s.thickness, s.offset, s.use_rim_only = thick, 1.0, True
    dg = bpy.context.evaluated_depsgraph_get()
    me = bpy.data.meshes.new_from_object(ob.evaluated_get(dg))
    ob.modifiers.clear()
    ob.data = me
    v = coords(me)
    rest = np.empty(len(v) * 3, np.float32)
    me.attributes["rest"].data.foreach_get("vector", rest)
    rest = rest.reshape(-1, 3)
    n = np.empty(len(v) * 3, np.float32)
    me.vertices.foreach_get("normal", n)
    n = n.reshape(-1, 3)
    e = np.empty(len(me.edges) * 2, np.int32)
    me.edges.foreach_get("vertices", e)
    e = e.reshape(-1, 2)
    deg = np.bincount(e.ravel(), minlength=len(v)).clip(1)
    cav = np.zeros(len(v))
    mean = v.copy()
    total = np.zeros(len(v))
    for step_ in range(9):
        acc = np.stack([np.bincount(e[:, 0], mean[e[:, 1], k], len(v)) + np.bincount(e[:, 1], mean[e[:, 0], k], len(v)) for k in range(3)], 1)
        mean = acc / deg[:, None]
        if step_ in (2, 8):
            total += ((mean - v) * n).sum(1)
    cav = np.clip(total / 0.007, -1, 1)
    seam = seams(rest)
    catch = np.clip(n[:, 2] * 0.5 + 0.42 * noise(v[:, 0], v[:, 1] + v[:, 2] * 1.3, 0.10, 41) + 0.30 * noise(v[:, 0], v[:, 2] - v[:, 1], 0.030, 42), 0, 1)
    rgba = np.stack([np.clip(cav * 0.5 + 0.5, 0, 1), seam, catch, np.ones(len(v))], 1).astype(np.float32)
    for old in list(me.color_attributes):
        me.color_attributes.remove(old)
    c = me.color_attributes.new("Color", "FLOAT_COLOR", "POINT")
    c.data.foreach_set("color", rgba.ravel())
    me.attributes.remove(me.attributes["rest"])
    uv = me.uv_layers.new(name="UVMap") if not me.uv_layers else me.uv_layers[0]
    lv = np.empty(len(me.loops), np.int32)
    me.loops.foreach_get("vertex_index", lv)
    r = rest[lv]
    uv.uv.foreach_set("vector", np.stack([r[:, 0] + r[:, 1] * 0.5, r[:, 2]], 1).astype(np.float32).ravel())
    for p in me.polygons:
        p.use_smooth = True


line = lambda d, w=0.0032: np.exp(-(d / w) ** 2)
side = unit(np.cross(spine, unit(T["r_sh"] - T["l_sh"])))


def jacket_seams(p):
    up = (p - T["hip"]) @ spine
    over = (p - T["hip"]) @ unit(np.cross(side, spine))
    back = ((p - T["chest"]) @ side)
    torso_only = (np.abs(p[:, 0] + 0.17) < 0.30).astype(float)
    s = line(up - 0.40 - 0.02 * np.cos(over * 9)) * torso_only            # yoke
    s = np.maximum(s, line(up + 0.045) * torso_only)                       # hem
    s = np.maximum(s, line(np.abs(over) - 0.115 - up * 0.05) * torso_only * (up < 0.40))
    for a, b in (("l_sh", "l_el"), ("r_sh", "r_el")):
        t = along_limb(p, T[a], T[b])
        s = np.maximum(s, line((t - 0.18) * 0.31) * (np.linalg.norm(p - T[a], axis=1) < 0.24))
    for a, b in (("l_el", "l_wr"), ("r_el", "r_wr")):
        t = along_limb(p, T[a], T[b])
        s = np.maximum(s, line((t - 0.84) * 0.27) * (np.linalg.norm(p - T[b], axis=1) < 0.2))
    return np.clip(s, 0, 1)


def trouser_seams(p):
    s = np.zeros(len(p))
    for h, k, a in (("l_hip", "l_kn", "l_an"), ("r_hip", "r_kn", "r_an")):
        mine = np.linalg.norm(p - T[h], axis=1) + np.linalg.norm(p - T[a], axis=1) < 0.95
        t = along_limb(p, T[k], T[a])
        s = np.maximum(s, line((t - 0.12) * 0.39) * mine * (t < 0.3))
        out = (p - (T[k] + T[a]) / 2) @ V3(1, 0, 0)
        s = np.maximum(s, line(p[:, 1] - T[k][1] + 0.14) * mine * 0.8)
    return np.clip(s, 0, 1)


finish_cloth(jacket, 0.005, jacket_seams)
finish_cloth(trousers, 0.005, trouser_seams)

# ---------------------------------------------------------------- hood, head, hands
face = unit(V3(0.86, 0.42, -0.28))                    # looking down the rail
crown = unit(V3(0.06, -0.02, 1.0) - face * (V3(0.06, -0.02, 1.0) @ face))
cheek = np.cross(crown, face)
H = T["head"]


HOOD_OUT = 0.035 if side[1] > 0 else -0.035     # toward the camera, off the back


def hood_shape(p, f):
    q = (p - (T["neck"] + spine * 0.030 - side * HOOD_OUT)) / 1.22
    u, w, z = q @ unit(np.cross(side, spine)), q @ side, q @ spine
    ring = np.sqrt((np.sqrt(u * u + (w * 1.05) ** 2) - 0.105) ** 2 + (z * 1.0 + 0.25 * w) ** 2) - 0.047
    pouch = np.sqrt((u / 1.15) ** 2 + ((w + 0.135) / 0.78) ** 2 + ((z + 0.075 - 0.4 * u * u) / 1.25) ** 2) - 0.105
    g = melt(ring, pouch, 0.05)
    fold = 0.0085 * np.sin(z * 95 + 26 * np.sqrt(u * u + 0.004) + 3 * np.sin(u * 22)) + 0.006 * np.sin(u * 60 + z * 40)
    return (g + fold * 0.9) * 1.22


lo_hi = [(T["neck"] - 0.30, T["neck"] + 0.26, 0.02, 0.02)]
hood = mesh_object("hood", *skin(lo_hi, 0.009, extra=lambda p, f: hood_shape(p, f)), "jacket")
tidy(hood, 3)
hood.data.attributes.new("rest", "FLOAT_VECTOR", "POINT").data.foreach_set("vector", coords(hood.data).ravel())
finish_cloth(hood, 0.002, lambda p: np.zeros(len(p)))


def ellipsoid(p, at, axes, radii):
    q = np.stack([(p - at) @ a / r for a, r in zip(axes, radii)], -1)
    return (np.linalg.norm(q, axis=-1) - 1) * min(radii)


AX = (cheek, face, crown)
head_limbs = [(H - 0.05, H + 0.05, 0.11, 0.11)]
gaiter = mesh_object("gaiter", *skin(head_limbs, 0.009, extra=lambda p, f: melt(
    ellipsoid(p, H - crown * 0.03 + face * 0.012, AX, (0.079, 0.100, 0.118)), capsule(p, H - crown * 0.05, T["neck"], 0.066, 0.075), 0.03)), "gaiter")
tidy(gaiter, 2)


def beanie(p, f):
    q = p - H
    a, z = np.arctan2(q @ cheek, q @ face), q @ crown
    g = ellipsoid(p, H + crown * 0.030, AX, (0.098, 0.115, 0.108))
    cuff = np.abs(z - 0.030) < 0.030
    g = g - 0.0075 * smooth(0.034, 0.028, np.abs(z - 0.028))
    g = g + 0.0016 * np.cos(a * 46) * smooth(0.125, 0.09, z)
    return np.maximum(g, -(z + 0.002 + 0.02 * (q @ face) / 0.1))


mesh_object("beanie", *skin(head_limbs, 0.0055, extra=beanie), "knit")


def strap_path(z, grow=0.004, a0=-2.55, a1=2.55, n=60):
    out = []
    for a in np.linspace(a0, a1, n):
        d = cheek * math.sin(a) + face * math.cos(a)
        r = 0.1 + grow
        out.append(H + cheek * math.sin(a) * (0.100 + grow) + face * math.cos(a) * (0.117 + grow) + crown * (z - 0.012 * math.cos(a)))
    return np.array(out)


def ribbon(b, mat, path, normal_of, wide, thick, wide_dir):
    n = len(path)
    vs = []
    for i, p in enumerate(path):
        o, w = normal_of(i), wide_dir(i)
        vs += [p - w * wide / 2, p + w * wide / 2, p + w * wide / 2 + o * thick, p - w * wide / 2 + o * thick]
    fs = []
    for i in range(n - 1):
        for k in range(4):
            fs.append((i * 4 + k, i * 4 + (k + 1) % 4, i * 4 + 4 + (k + 1) % 4, i * 4 + 4 + k))
    fs += [(3, 2, 1, 0), tuple((n - 1) * 4 + k for k in range(4))]
    b.add(mat, np.array(vs), fs)


kit = Build("kit")
sp = strap_path(0.028, 0.010, -math.pi, math.pi, 80)
ribbon(kit, "strap", sp, lambda i: unit(sp[i] - H - crown * ((sp[i] - H) @ crown)), 0.036, 0.003, lambda i: crown)


def goggles(p, f, grow=0.0):
    g = ellipsoid(p, H + face * 0.058 + crown * 0.008, AX, (0.089 + grow, 0.072 + grow, 0.048 + grow))
    return np.maximum(g, -((p - H) @ face - 0.050))


mesh_object("goggle_frame", *skin(head_limbs, 0.006, extra=lambda p, f: goggles(p, f)), "goggle_frame")
lens = lambda p, f: np.maximum(ellipsoid(p, H + face * 0.064 + crown * 0.008, AX, (0.080, 0.074, 0.040)), -((p - H) @ face - 0.080))
mesh_object("lens", *skin(head_limbs, 0.006, extra=lens), "lens")


def glove(wr, hand, spread, palm):
    d = unit(hand - wr)
    s = unit(np.cross(d, palm))
    up = np.cross(s, d)
    c = hand - d * 0.01
    L = [(wr - d * 0.05, wr + d * 0.035, 0.056, 0.052, 0.012), (wr + d * 0.03, c, 0.043, 0.040, 0.03)]
    L += [(c - s * 0.026, c + s * 0.026 + d * 0.01, 0.031, 0.031, 0.03)]
    for i, (o, l) in enumerate([(-0.042, 0.062), (-0.014, 0.074), (0.015, 0.072), (0.043, 0.058)]):
        a = c + s * o + d * 0.025
        fan = unit(d + s * o * 6 * spread + up * -0.25)
        b = a + fan * l * 0.55
        e = b + unit(fan - up * 0.75) * l * 0.55
        L += [(a, b, 0.0195, 0.0185, 0.010), (b, e, 0.0185, 0.0160, 0.008)]
    t0 = c - s * 0.040 - d * 0.03
    t1 = t0 - s * 0.034 + d * 0.030
    L += [(t0, t1, 0.020, 0.017, 0.015), (t1, t1 + d * 0.036 - s * 0.006, 0.017, 0.0145, 0.012)]
    ob = mesh_object("glove", *skin(L, 0.0052), "glove")
    tidy(ob, 2)


glove(T["l_wr"], T["l_ha"], 1.0, V3(0.1, -0.2, 1))
glove(T["r_wr"], T["r_ha"], 0.8, V3(0.75, 0.1, 0.65))

# ---------------------------------------------------------------- boots, bindings, board
for ank, turn_out in (("l_an", -0.20), ("r_an", 0.22)):
    a0 = float((T[ank] - mid) @ across)
    d = unit(toe + across * turn_out)
    s = np.cross(d, deck_up)
    P = lambda f, o, z: mid + across * a0 + d * f + s * o + deck_up * z
    shin = unit(T[ank.replace("an", "kn")] - T[ank])
    L = [(P(-0.050, 0, 0.075), P(-0.050, 0, 0.085) + shin * 0.17, 0.062, 0.068, 0.03), (P(-0.055, 0, 0.060), P(0.11, 0, 0.058), 0.056, 0.050, 0.05),
         (P(-0.02, 0, 0.16), P(0.05, 0, 0.10), 0.060, 0.052, 0.05), (P(0.11, -0.014, 0.052), P(0.135, 0.014, 0.050), 0.047, 0.044, 0.03)]

    def boot(p, f):
        q = p - (mid + across * a0)
        z, x = q @ deck_up, q @ d
        f = f + 0.0022 * np.cos(z * 150 + x * 60) * (z > 0.10)
        return np.maximum(f, -(z - 0.030))

    ob = mesh_object("boot", *skin(L, 0.0065, extra=boot), "boot")
    tidy(ob, 1)
    sole = []
    for q in np.linspace(0, 2 * math.pi, 40, endpoint=False):
        x, o = 0.155 * math.cos(q), 0.054 * math.sin(q) * (1 + 0.12 * math.cos(q))
        sole.append((x + 0.035, o))
    n = len(sole)
    vs = [P(x, o, 0.020) for x, o in sole] + [P(x, o, 0.046) for x, o in sole]
    kit.add("sole", np.array(vs), [tuple(range(n))[::-1], tuple(range(n, 2 * n))] + [(i, (i + 1) % n, n + (i + 1) % n, n + i) for i in range(n)])
    kit.prism("binding", [P(-0.12, -0.068, 0.004), P(0.13, -0.066, 0.004), P(0.13, 0.066, 0.004), P(-0.12, 0.068, 0.004),
                          P(-0.12, -0.064, 0.020), P(0.13, -0.060, 0.020), P(0.13, 0.060, 0.020), P(-0.12, 0.064, 0.020)])
    # Heel loop and a slim highback, on the camera's side.
    def back_plate(rows_, gap):
        for z0, z1, w0, w1, l0, l1 in rows_:
            for a0_, a1_ in gap:
                A2 = np.linspace(a0_, a1_, 9)
                for r_in, flip in ((0.0, 1), (0.007, -1)):
                    G = np.array([[P(-0.050 - l - (0.078 - r_in) * math.cos(a_ * w_), (0.074 - r_in) * math.sin(a_ * w_), z_) for a_ in A2[::flip]]
                                  for z_, w_, l in ((z0, w0, l0), (z1, w1, l1))])
                    kit.sheet("binding", G[..., 0], G[..., 1], G[..., 2])
                for a_ in (a0_, a1_):
                    G = np.array([[P(-0.050 - l - (0.078 - r) * math.cos(a_ * w_), (0.074 - r) * math.sin(a_ * w_), z_) for r in (0, 0.007)]
                                  for z_, w_, l in ((z0, w0, l0), (z1, w1, l1))])
                    kit.sheet("edge_dark", G[..., 0], G[..., 1], G[..., 2])
    back_plate([(0.012, 0.050, 1.25, 1.2, 0.0, 0.0)], [(-1.4, 1.4)])
    back_plate([(0.050, 0.085, 0.95, 0.90, 0.002, 0.006)], [(-1.0, 1.0)])
    back_plate([(0.085, 0.175, 0.90, 0.80, 0.006, 0.020)], [(-1.0, -0.42), (0.42, 1.0)])
    back_plate([(0.175, 0.205, 0.80, 0.70, 0.020, 0.026), (0.205, 0.222, 0.70, 0.48, 0.026, 0.029)], [(-1.0, 1.0)])
    # Two ratchet straps over the boot.
    for f0, z0, r0, lift_ in ((0.012, 0.135, 0.070, 0.058), (0.105, 0.052, 0.058, 0.050)):
        path = np.array([P(f0 + 0.018 * math.cos(a), r0 * 1.02 * math.sin(a), z0 - 0.055 + (lift_ + 0.058) * math.cos(a) ** 1.0) for a in np.linspace(-1.62, 1.62, 26)])
        c0 = P(f0, 0, z0 - 0.05)
        wd = unit(d - deck_up * 0.35) if f0 < 0.05 else unit(d - deck_up * 0.2)
        ribbon(kit, "strap", path, lambda i: unit(path[i] - c0), 0.040, 0.007, lambda i: wd)
        ribbon(kit, "buckle", path[4:8], lambda i: unit(path[4 + i] - c0) , 0.026, 0.015, lambda i: wd)

n = 90
t = np.linspace(-1, 1, n)
half = 0.77
wide = (0.148 - 0.022 * (1 - t ** 2) ** 1.0 + 0.0 * t) * np.sqrt(np.clip(1 - np.clip((np.abs(t) - 0.80) / 0.20, 0, 1) ** 2.2, 0, 1))
rise = 0.075 * np.clip((np.abs(t) - 0.74) / 0.26, 0, 1) ** 1.9
cols = np.linspace(-1, 1, 15)
A_, B_ = np.meshgrid(t, cols, indexing="ij")
for z, mat, flip in ((0.004, "topsheet", False), (-0.006, "base", True)):
    P_ = mid + across * (A_ * half)[..., None] + toe * (B_ * wide[:, None])[..., None] + deck_up * (np.repeat(rise[:, None], 15, 1) + z)[..., None]
    X, Y, Z = P_[..., 0], P_[..., 1], P_[..., 2]
    h, w = X.shape
    i = np.arange(h * w).reshape(h, w)
    q = np.stack([i[:-1, :-1], i[1:, :-1], i[1:, 1:], i[:-1, 1:]], -1).reshape(-1, 4)
    if flip:
        q = q[:, ::-1]
    uv = np.stack([B_ * 0.5 + 0.5, A_ * 0.5 + 0.5], -1).reshape(-1, 2)
    kit.add(mat, P_.reshape(-1, 3), q, uv[q], True)
for sgn in (-1, 1):
    a_ = mid + across * (t * half)[:, None] + toe * (sgn * wide)[:, None] + deck_up * (rise + 0.004)[:, None]
    b_ = a_ - deck_up * 0.010
    kit.add("edge", np.concatenate([a_, b_]), [(i, i + 1, n + i + 1, n + i) if sgn > 0 else (i, n + i, n + i + 1, i + 1) for i in range(n - 1)], None, True)

kit.finish()
body.hide_render = True
bpy.data.objects.remove(body)
objs = [o for o in bpy.context.scene.objects if o.type == "MESH"]
bpy.ops.wm.save_as_mainfile(filepath=REPO + "/art/blender/rider.blend", compress=True)
export(REPO + "/art/models/rider.glb")
print("side", side.round(2)); print("rider", sum(len(o.data.polygons) for o in objs), "faces", "board centre", mid.round(3), "up", deck_up.round(3))
