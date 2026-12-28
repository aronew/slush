"""Cuts the rider's jacket and trousers, and lets them settle in each pose.

python rider_clothes.py cut <work>            garments as quads, with bone weights
python rider_clothes.py settle <pose> <work>  how they hang in that pose

make_player.py runs these for you. "bind" has to settle before the other poses:
they start from its folds, so the folds slide from pose to pose instead of popping.
"""
import os, sys
sys.path.insert(0, os.path.dirname(__file__))
import numpy as np
import bpy, bmesh
from skimage import measure
from kit import reset, material, smooth, noise
from people import capsule, melt
from rider_pose import *

# How much longer and wider than the body each part is cut, so the cloth has to fold.
CUT = {"pelvis": (1.20, 1.10), "belly": (1.22, 1.10), "chest": (1.13, 1.09), "delt": (1.20, 1.08), "twist": (1.20, 1.09), "arm": (1.20, 1.09), "fore": (1.30, 1.07),
       "thigh": (1.16, 1.08), "shin": (1.27, 1.08)}


# ---------------------------------------------------------------- body
def torso_limbs(F, fat=0.0):
    p, b, c, n = (F[k][0] for k in ("pelvis", "belly", "chest", "hood"))
    out = []
    # Two columns side by side: a chest is wider than it is deep.
    for s in (-1, 1):
        r = [F[k][1][:, 0] * s for k in ("pelvis", "belly", "chest")]
        out += [(p + r[0] * 0.055, b + r[1] * 0.045, 0.122 + fat, 0.114 + fat, 0.06),
                (b + r[1] * 0.045, c + r[2] * 0.062, 0.114 + fat, 0.122 + fat, 0.06),
                (c + r[2] * 0.062, n + r[2] * 0.075 - F["chest"][1][:, 1] * 0.085, 0.122 + fat, 0.092 + fat, 0.06)]
    right, up = F["chest"][1][:, 0], F["chest"][1][:, 1]
    sh = lambda s: F["arm" + s][0]
    out += [(sh("_l"), sh("_r"), 0.074 + fat, 0.074 + fat, 0.07), (n - up * 0.09, n + up * 0.02, 0.095 + fat, 0.064 + fat * 0.6, 0.06)]
    return out


def arm_limbs(F, fat=0.0, cuff=0.0):
    out = []
    for s in ("_l", "_r"):
        a, e, w = F["arm" + s][0], F["fore" + s][0], F["hand" + s][0]
        out += [(a, e, 0.068 + fat, 0.054 + fat, 0.05), (e, w, 0.054 + fat, 0.044 + (cuff or fat), 0.05)]
    return out


def leg_limbs(F, r=(0.112, 0.090, 0.082), low=0.0):
    out = []
    for s in ("_l", "_r"):
        h, k, a = F["thigh" + s][0], F["shin" + s][0], F["foot" + s][0]
        out += [(h, k, r[0], r[1], 0.05), (k, a - V(0, 0, low), r[1], r[2], 0.05)]
    return out


# ---------------------------------------------------------------- meshes
def melted(limbs, cell):
    pts = np.array([q for l in limbs for q in l[:2]])
    pad = max(max(l[2:4]) for l in limbs) + 3 * cell
    lo, hi = pts.min(0) - pad, pts.max(0) + pad
    p = np.stack(np.meshgrid(*[np.arange(lo[i], hi[i] + cell, cell) for i in range(3)], indexing="ij"), -1).astype(np.float32)
    f = None
    for a, b, ra, rb, k in limbs:
        c = capsule(p, a, b, ra, rb)
        f = c if f is None else melt(f, c, k)
    v, t, _, _ = measure.marching_cubes(f, 0.0, spacing=(cell,) * 3)
    return v + lo, t


def mesh_object(name, v, faces, mat="dark"):
    me = bpy.data.meshes.new(name)
    me.from_pydata(np.asarray(v).tolist(), [], [tuple(int(i) for i in f) for f in faces])
    me.materials.append(material(mat))
    me.update()
    for p in me.polygons:
        p.use_smooth = True
    ob = bpy.data.objects.new(name, me)
    bpy.context.scene.collection.objects.link(ob)
    return ob


def coords(me, what="vertices", field="co"):
    seq = getattr(me, what)
    a = np.empty(len(seq) * 3, np.float32)
    seq.foreach_get(field, a)
    return a.reshape(-1, 3).astype(float)


def quads_of(me):
    return np.array([tuple(p.vertices) for p in me.polygons])


def edges_of(faces):
    e = np.concatenate([np.stack([faces[:, i], faces[:, (i + 1) % faces.shape[1]]], 1) for i in range(faces.shape[1])])
    return np.unique(np.sort(e, 1), axis=0)


def spread(x, e, times):
    """Average each vertex with its neighbours."""
    n = len(x)
    deg = np.bincount(e.ravel(), minlength=n).clip(1)[:, None]
    for _ in range(times):
        s = np.zeros_like(x)
        np.add.at(s, e[:, 0], x[e[:, 1]])
        np.add.at(s, e[:, 1], x[e[:, 0]])
        x = x * 0.5 + 0.5 * s / deg
    return x


def tailor(name, limbs, cuts, count):
    """Melt the limbs, cut the openings, and weave the rest into even quads."""
    ob = mesh_object(name, *melted(limbs, 0.0135))
    me = ob.data
    bm = bmesh.new()
    bm.from_mesh(me)
    for _ in range(5):
        bmesh.ops.smooth_vert(bm, verts=bm.verts, factor=0.5, use_axis_x=True, use_axis_y=True, use_axis_z=True)
    for at, keep, near in cuts:
        some = [v for v in bm.verts if near(np.array(v.co))]
        geom = some + list({e for v in some for e in v.link_edges}) + list({f for v in some for f in v.link_faces})
        bmesh.ops.bisect_plane(bm, geom=geom, plane_co=at, plane_no=keep, clear_inner=True, dist=1e-4)
    bmesh.ops.triangulate(bm, faces=bm.faces)
    bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=2.5e-3)
    bmesh.ops.dissolve_degenerate(bm, edges=bm.edges, dist=1e-3)
    # Keep the main piece only.
    left, best = set(bm.verts), []
    while left:
        stack, piece = [left.pop()], []
        while stack:
            q = stack.pop()
            piece.append(q)
            for e in q.link_edges:
                o = e.other_vert(q)
                if o in left:
                    left.discard(o)
                    stack.append(o)
        best = max(best, piece, key=len)
    keep = set(best)
    bmesh.ops.delete(bm, geom=[v for v in bm.verts if v not in keep], context="VERTS")
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    bm.to_mesh(me)
    bm.free()
    bpy.ops.object.select_all(action="DESELECT")
    bpy.context.view_layer.objects.active = ob
    ob.select_set(True)
    done = bpy.ops.object.quadriflow_remesh(target_faces=count, use_preserve_boundary=True, use_mesh_symmetry=False, seed=2)
    assert "FINISHED" in done, name + " could not be woven into quads"
    v, q = coords(ob.data), quads_of(ob.data)
    e = edges_of(q)
    print(name, len(v), "verts", len(q), "quads", "mean edge mm", round(1000 * float(np.linalg.norm(v[e[:, 0]] - v[e[:, 1]], axis=1).mean()), 1))
    return v, q


# ---------------------------------------------------------------- weights
def segment_distance(v, a, b):
    d = b - a
    t = np.clip((v - a) @ d / max(d @ d, 1e-9), 0, 1)
    return np.linalg.norm(v - a - t[:, None] * d, axis=1)


def along(v, a, b):
    """0 at a, 1 at b."""
    d = b - a
    return (v - a) @ d / (d @ d)


def weigh(v, e, parts, sharp=3.2, soften=10):
    """parts: {bone: [(a, b, radius)]}. Each point follows the bones it is wrapped around."""
    r = np.full((len(v), len(BONES)), 1e3)
    for bone, segs in parts.items():
        for a, b, rad in segs:
            i = BONES.index(bone)
            r[:, i] = np.minimum(r[:, i], segment_distance(v, a, b) / rad)
    s = np.exp(-sharp * (r ** 2 - r.min(1)[:, None] ** 2))
    w = spread(s / s.sum(1)[:, None], e, soften)
    # Four bones each, which is what the graphics card takes.
    w[w < np.sort(w, 1)[:, -4][:, None]] = 0
    w[w < 0.01] = 0
    return w / w.sum(1)[:, None]


def jacket_parts(F):
    p, b, c, n = (F[k][0] for k in ("pelvis", "belly", "chest", "hood"))
    x = F["chest"][1][:, 0]
    out = {"pelvis": [(p + F["pelvis"][1][:, 0] * s * 0.07 - F["pelvis"][1][:, 1] * 0.06, p + F["pelvis"][1][:, 0] * s * 0.05 + F["pelvis"][1][:, 1] * 0.05, 0.155) for s in (-1, 1)],
           "belly": [(b + x * s * 0.05, b * 0.4 + c * 0.6 + x * s * 0.05, 0.145) for s in (-1, 1)],
           "chest": [(c + x * s * 0.055, n + x * s * 0.05 - F["chest"][1][:, 1] * 0.06, 0.150) for s in (-1, 1)] + [(n - F["chest"][1][:, 1] * 0.05, n, 0.11)]}
    for s in ("_l", "_r"):
        a, e, w = F["arm" + s][0], F["fore" + s][0], F["hand" + s][0]
        h, k = F["thigh" + s][0], F["shin" + s][0]
        out["delt" + s] = [(a + (e - a) * 0.10, a + (e - a) * 0.28, 0.098)]
        out["twist" + s] = [(a + (e - a) * 0.40, a + (e - a) * 0.60, 0.090)]
        out["arm" + s] = [(a + (e - a) * 0.72, e, 0.085)]
        out["fore" + s] = [(e, w, 0.078)]
        # The front of the hem lies on the thighs and swings with them.
        out["thigh" + s] = [(h * 0.72 + k * 0.28, h * 0.45 + k * 0.55, 0.128)]
    return out


def trouser_parts(F):
    p, b = F["pelvis"][0], F["belly"][0]
    x = F["pelvis"][1][:, 0]
    out = {"pelvis": [(p + x * s * 0.06, b + x * s * 0.05, 0.150) for s in (-1, 1)]}
    for s in ("_l", "_r"):
        h, k, a = F["thigh" + s][0], F["shin" + s][0], F["foot" + s][0]
        out["thigh" + s] = [(h * 0.80 + k * 0.20, k, 0.142)]
        out["shin" + s] = [(k, a, 0.130)]
    return out


# ---------------------------------------------------------------- cutting
HEM_UP = unit(V(0, -0.36, 1.0))      # higher in front, where it meets the thighs
HEM_AT = BIND["pelvis"][0] + V(0, -0.20, -0.105)
WAIST = BIND["pelvis"][0] + BIND["pelvis"][1][:, 1] * 0.075
CUFF_Z = 0.066


def cut(work):
    F = BIND
    p, pr, pu = F["pelvis"][0], F["pelvis"][1][:, 0], F["pelvis"][1][:, 1]
    c, n, cx, cu = F["chest"][0], F["hood"][0], F["chest"][1][:, 0], F["chest"][1][:, 1]
    j = arm_limbs(F, 0.027, 0.020) + [(F["arm_l"][0], F["arm_r"][0], 0.100, 0.100, 0.06), (n - cu * 0.08, n + cu * 0.09, 0.112, 0.086, 0.05)]
    for s, sign in (("_l", -1), ("_r", 1)):
        h, k = F["thigh" + s][0], F["shin" + s][0]
        # A straight, boxy body from the chest to the hem.
        j += [(p + pr * 0.084 * sign - pu * 0.20, c + cx * 0.082 * sign, 0.160, 0.150, 0.06),
              (c + cx * 0.082 * sign, n + cx * 0.084 * sign - cu * 0.085, 0.150, 0.116, 0.06),
              (h, h * 0.66 + k * 0.34, 0.152, 0.154, 0.07)]
    cuts = [(HEM_AT, HEM_UP, lambda q: abs(q[0]) < 0.40)]
    for s in ("_l", "_r"):
        w, e = F["hand" + s][0], F["fore" + s][0]
        cuts.append((w + unit(w - e) * 0.012, unit(e - w), lambda q, w=w: np.linalg.norm(q - w) < 0.15))
    # The collar opening, where the neck and hood come out.
    nu = F["chest"][1][:, 1]
    cuts.append((F["hood"][0] + nu * 0.062, -nu, lambda q: np.linalg.norm(q - F["hood"][0]) < 0.19))
    jv, jq = tailor("jacket", j, cuts, 8200)
    t = leg_limbs(F, (0.142, 0.124, 0.122), 0.10)
    t += [(F["thigh_l"][0], F["thigh_r"][0], 0.150, 0.150, 0.07), (p - pr * 0.05, F["belly"][0] - pr * 0.045, 0.146, 0.132, 0.06),
          (p + pr * 0.05, F["belly"][0] + pr * 0.045, 0.146, 0.132, 0.06)]
    everywhere = lambda q: True
    tv, tq = tailor("trousers", t, [(WAIST, -pu, everywhere), (V(0, 0, CUFF_Z), V(0, 0, 1), everywhere)], 8600)
    np.savez(work + "/cut.npz", jv=jv, jq=jq, tv=tv, tq=tq, jw=weigh(jv, edges_of(jq), jacket_parts(F)), tw=weigh(tv, edges_of(tq), trouser_parts(F)))


# ---------------------------------------------------------------- settling
def cut_shape(v, w):
    """The garment laid out on a longer, wider skeleton: its size before it is worn."""
    F = BIND
    at = {b: F[b][0] for b in BONES}
    parent = {"belly": "pelvis", "chest": "belly", "hood": "chest", "head": "hood"}
    end = {"pelvis": "belly", "belly": "chest", "chest": "hood"}
    for s in ("_l", "_r"):
        parent.update({"delt" + s: "chest", "twist" + s: "chest", "arm" + s: "chest", "fore" + s: "arm" + s, "thigh" + s: "pelvis", "shin" + s: "thigh" + s})
        end.update({"delt" + s: "fore" + s, "twist" + s: "fore" + s, "arm" + s: "fore" + s, "fore" + s: "hand" + s, "thigh" + s: "shin" + s, "shin" + s: "foot" + s})
    done = {}

    def spread_out(b):
        if b not in done:
            d = unit(at[end[b]] - at[b]) if b in end else V(0, 0, 1)
            long, wide = CUT.get(b.split("_")[0], (1.0, 1.0))
            M = np.eye(3) * wide + np.outer(d, d) * (long - wide)
            here = at[b]
            if b in parent:
                P, o0, o1 = spread_out(parent[b])
                here = o1 + P @ (at[b] - o0)
            done[b] = (M, at[b], here)
        return done[b]

    out = np.zeros_like(v)
    for i, b in enumerate(BONES):
        if w[:, i].max() > 0:
            M, o0, o1 = spread_out(b)
            out += w[:, i:i + 1] * ((v - o0) @ M.T + o1)
    return out


def creases(v, normals, w):
    """Shallow ripples that tell the cloth where to buckle: rings around the limbs,
    slanting where they please, and looser drapes on the body."""
    F, s, limb = BIND, np.zeros(len(v)), np.zeros(len(v))
    for b, e, before in (("delt", "fore", 0.0), ("twist", "fore", 0.0), ("arm", "fore", 0.0), ("fore", "hand", UPPER_ARM), ("thigh", "shin", 0.0), ("shin", "foot", THIGH)):
        for side in ("_l", "_r"):
            i = BONES.index(b + side)
            d = unit(F[e + side][0] - F[b + side][0])
            s += w[:, i] * ((v - F[b + side][0]) @ d + before)
            limb += w[:, i]
    wander = noise(v[:, 0] + v[:, 1], v[:, 2] - v[:, 1] * 0.6, 0.20, 7)
    rings = np.sin(2 * math.pi * s / 0.095 + 2.6 * wander) * np.clip(0.55 + 0.6 * noise(v[:, 0] * 0.8 - v[:, 1], v[:, 2], 0.10, 8), 0, 1)
    # On the body: long drapes from the shoulders, turning level near the hem.
    low = 1 - smooth(0.0, 0.22, (v - F["pelvis"][0]) @ F["belly"][1][:, 1])
    drapes = noise(v[:, 0] + v[:, 1] * 0.8, v[:, 2] * 0.28 + v[:, 0] * 0.12, 0.060, 9) * (1 - low) + noise((v[:, 0] + v[:, 1]) * 0.30, v[:, 2], 0.050, 10) * low
    return normals * ((rings * limb + drapes * (1 - limb)) * 0.0055)[:, None]


def sew(name, v0, faces, cut_v, weights, pins, stiff, frames, gravity, stiffness_bend, ripple):
    """Cloth that remembers its cut shape, dropped onto the body from v0."""
    ob = mesh_object(name, v0, faces)
    if ripple:
        v0 = v0 + creases(cut_v, coords(ob.data, field="normal"), weights)
        ob.data.vertices.foreach_set("co", v0.astype(np.float32).ravel())
    g = ob.vertex_groups.new(name="pin")
    w = np.zeros(len(v0))
    for at, inner, outer, most in pins:
        w = np.maximum(w, most * (1 - smooth(inner, outer, np.linalg.norm(cut_v - at, axis=1))))
    for i in np.nonzero(w > 0.01)[0]:
        g.add([int(i)], float(w[i]), "REPLACE")
    ob.shape_key_add(name="worn")
    key = ob.shape_key_add(name="cut")
    key.data.foreach_set("co", cut_shape(cut_v, weights).astype(np.float32).ravel())
    key.value = 0.0
    c = ob.modifiers.new("Cloth", "CLOTH")
    k = c.settings
    k.quality, k.mass, k.air_damping = 5, 0.25, 2.0
    k.tension_stiffness = k.compression_stiffness = stiff
    k.shear_stiffness, k.bending_stiffness = stiff * 0.4, stiffness_bend
    k.tension_damping = k.compression_damping = 12
    k.effector_weights.gravity = gravity
    k.vertex_group_mass, k.pin_stiffness = "pin", 1.0
    k.rest_shape_key = key
    c.collision_settings.distance_min = 0.006
    c.collision_settings.collision_quality = 2
    c.collision_settings.use_self_collision = False
    c.point_cache.frame_start, c.point_cache.frame_end = 1, frames
    sc = bpy.context.scene
    sc.frame_start, sc.frame_end = 1, frames
    for f in range(1, frames + 1):
        sc.frame_set(f)
    out = coords(ob.evaluated_get(bpy.context.evaluated_depsgraph_get()).to_mesh())
    moved = np.linalg.norm(out - v0, axis=1)
    print(name, "settled; moved mm mean", round(1000 * moved.mean(), 1), "most", round(1000 * moved.max(), 1), flush=True)
    ob.modifiers.clear()
    ob.shape_key_clear()
    ob.data.vertices.foreach_set("co", out.astype(np.float32).ravel())
    ob.data.update()
    return ob, out


def solid(limbs):
    ob = mesh_object("body", *melted(limbs, 0.028))
    ob.modifiers.new("Collision", "COLLISION")
    ob.collision.thickness_outer = 0.008
    ob.collision.cloth_friction = 12
    return ob


def settle(name, work):
    reset()
    c = np.load(work + "/cut.npz")
    F = BIND if name == "bind" else pose(**SIMS[name])
    start = {"j": c["jv"], "t": c["tv"]}
    if name != "bind":
        s = np.load(work + "/bind.npz")
        start = {"j": bend(s["j"], c["jw"], F), "t": bend(s["t"], c["tw"], F)}
    frames = 40 if name == "bind" else 26
    # Boots, so the trouser legs have something to stack up on.
    boots = [(F["foot" + s][0] + V(0, -0.02, -0.07), F["foot" + s][0] + V(0, 0.09, -0.07), 0.082, 0.070, 0.04) for s in ("_l", "_r")]
    body = solid(torso_limbs(F) + arm_limbs(F) + leg_limbs(F) + boots)
    ankles = [(BIND["foot" + s][0] - V(0, 0, 0.05), 0.08, 0.15, 0.5) for s in ("_l", "_r")]
    trousers, tv = sew("trousers", start["t"], c["tq"], c["tv"], c["tw"], [(WAIST, 0.17, 0.24, 1.0)] + ankles, 40, frames, 1.0, 0.5, name == "bind")
    # The jacket hangs over the trousers themselves.
    trousers.modifiers.new("Collision", "COLLISION")
    trousers.collision.thickness_outer = 0.010
    wrists = [(BIND["hand" + s][0], 0.04, 0.08, 1.0) for s in ("_l", "_r")]
    jacket, jv = sew("jacket", start["j"], c["jq"], c["jv"], c["jw"], [(BIND["hood"][0], 0.10, 0.18, 1.0)] + wrists, 40, frames, 0.55, 0.5, name == "bind")
    np.savez(work + "/" + name + ".npz", j=jv, t=tv)


if __name__ == "__main__":
    if sys.argv[1] == "cut":
        reset()
        cut(sys.argv[2])
    else:
        settle(sys.argv[2], sys.argv[3])
