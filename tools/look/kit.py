"""Small modelling helpers shared by the look-test scripts (Blender Python)."""
import math
import bpy
import bmesh
import numpy as np
from scipy.ndimage import gaussian_filter, map_coordinates


def reset():
    bpy.ops.wm.read_factory_settings(use_empty=True)


def material(name, colour=(0.8, 0.8, 0.8, 1)):
    m = bpy.data.materials.get(name)
    if not m:
        m = bpy.data.materials.new(name)
        m.diffuse_color = colour
        m.use_nodes = True
        b = m.node_tree.nodes.get("Principled BSDF")
        if b:
            b.inputs["Base Color"].default_value = colour
    return m


def smooth(a, b, v):
    t = np.clip((np.asarray(v, float) - a) / (b - a), 0, 1)   # b may be below a
    return t * t * (3 - 2 * t)


_grids = {}


def noise(x, y, size, seed=0):
    """Smooth noise about 0, features about `size` metres across."""
    if seed not in _grids:
        g = gaussian_filter(np.random.default_rng(seed).standard_normal((512, 512)), 2.0, mode="wrap")
        _grids[seed] = g / g.std()
    k = 5.0 / size
    x, y = np.broadcast_arrays(np.asarray(x, float), np.asarray(y, float))
    return map_coordinates(_grids[seed], [np.mod(y * k, 512), np.mod(x * k, 512)],
                           order=1, mode="grid-wrap")


class Build:
    """Collects boxes, tubes and sheets, then makes one object per material."""

    def __init__(self, name):
        self.name = name
        self.parts = {}

    def add(self, mat, verts, faces, uvs=None, soft=False, colours=None):
        self.parts.setdefault((mat, soft), []).append((np.asarray(verts, float), faces, uvs, colours))

    def box(self, mat, lo, hi, yaw=0.0, about=None, tilt=None):
        x0, y0, z0 = lo
        x1, y1, z1 = hi
        v = np.array([[x0, y0, z0], [x1, y0, z0], [x1, y1, z0], [x0, y1, z0],
                      [x0, y0, z1], [x1, y0, z1], [x1, y1, z1], [x0, y1, z1]], float)
        self.prism(mat, v, yaw, about)

    def prism(self, mat, v, yaw=0.0, about=None):
        v = np.asarray(v, float)
        f = [(0, 3, 2, 1), (4, 5, 6, 7), (0, 1, 5, 4), (1, 2, 6, 5), (2, 3, 7, 6), (3, 0, 4, 7)]
        uv = box_uv(v, f)
        self.add(mat, turn(v, yaw, about), f, uv)

    def tube(self, mat, path, radius, sides=12, caps=True):
        path = np.asarray(path, float)
        n = len(path)
        radius = np.broadcast_to(radius, n)
        verts, up = [], None
        length = np.concatenate([[0], np.cumsum(np.linalg.norm(np.diff(path, axis=0), axis=1))])
        for i in range(n):
            t = path[min(i + 1, n - 1)] - path[max(i - 1, 0)]
            t /= np.linalg.norm(t)
            if up is None:
                up = np.array([0, 0, 1.0]) if abs(t[2]) < 0.9 else np.array([1.0, 0, 0])
            side = np.cross(t, up)
            side /= np.linalg.norm(side)
            up = np.cross(side, t)
            a = np.arange(sides) / sides * 2 * math.pi
            verts.append(path[i] + radius[i] * (np.cos(a)[:, None] * side + np.sin(a)[:, None] * up))
        faces, uvs = [], []
        around = 2 * math.pi * float(radius.mean())
        for i in range(n - 1):
            for k in range(sides):
                j = (k + 1) % sides
                faces.append((i * sides + k, i * sides + j, (i + 1) * sides + j, (i + 1) * sides + k))
                u0, u1 = k / sides * around, (k + 1) / sides * around
                uvs.append([(u0, length[i]), (u1, length[i]), (u1, length[i + 1]), (u0, length[i + 1])])
        if caps:
            faces.append(tuple(range(sides))[::-1])
            uvs.append([(0, 0)] * sides)
            faces.append(tuple((n - 1) * sides + k for k in range(sides)))
            uvs.append([(0, 0)] * sides)
        self.add(mat, np.concatenate(verts), faces, uvs, True)

    def sheet(self, mat, X, Y, Z, colours=None):
        """A grid surface from three equal 2D arrays, up-facing for growing x then y."""
        h, w = np.shape(X)
        i = np.arange(h * w).reshape(h, w)
        f = np.stack([i[:-1, :-1], i[:-1, 1:], i[1:, 1:], i[1:, :-1]], -1).reshape(-1, 4)
        v = np.stack([X, Y, Z], -1).reshape(-1, 3)
        self.add(mat, v, f, v[f][:, :, :2], True, colours)

    def snow_cap(self, along, width, thick, seed, end_round=0.12, mat="snow", lift=0.0, step=0.07):
        """A pillow of snow along a line of [x, y, z] points, `width` metres wide."""
        along = np.asarray(along, float)
        seg = np.linalg.norm(np.diff(along, axis=0), axis=1)
        s = np.concatenate([[0], np.cumsum(seg)])
        n = max(int(s[-1] / step), 4)
        t = np.linspace(0, s[-1], n)
        p = np.stack([np.interp(t, s, along[:, k]) for k in range(3)], 1)
        d = np.gradient(p, axis=0)
        d /= np.linalg.norm(d, axis=1, keepdims=True)
        side = np.stack([d[:, 1], -d[:, 0], np.zeros(n)], 1)
        side /= np.linalg.norm(side, axis=1, keepdims=True)
        m = max(9, int(width / step) | 1)
        a = np.linspace(-1, 1, m + 6)
        ends = np.minimum(1, np.sqrt(np.clip(np.minimum(t, s[-1] - t) / max(end_round, 1e-3), 0, 1)))
        X, Y, Z = (np.zeros((n, len(a))) for _ in range(3))
        for j, q in enumerate(a):
            over = 1.06 + 0.05 * noise(t, seed * 7.0 + (3 if q > 0 else 0), 0.5, 3)
            offs = np.sign(q) * min(abs(q) * 1.12, 1.0) * width * 0.5 * over
            round_ = (1 - min(abs(q), 1) ** 5) ** 0.5
            lump = 1 + 0.22 * noise(t + seed * 11, np.full(n, q * width), 0.55, 1) + 0.10 * noise(t, np.full(n, q * width + seed), 0.18, 2)
            hgt = thick * round_ * lump * ends
            q3 = p + side * offs[:, None]
            X[:, j], Y[:, j], Z[:, j] = q3[:, 0], q3[:, 1], q3[:, 2] + hgt - 0.015 + lift
        self.sheet(mat, X, Y, Z)

    def finish(self, bevel=None, collection=None):
        made = []
        for (mat, soft), parts in self.parts.items():
            verts, faces, uvs, cols, base = [], [], [], [], 0
            for v, f, uv, c in parts:
                verts.append(v)
                f = [tuple(int(k) + base for k in q) for q in f]
                faces += f
                if uv is None:
                    uv = box_uv(v, [tuple(k - base for k in q) for q in f])
                uvs += [tuple(p) for q in uv for p in q]
                cols.append(np.ones((len(v), 4)) if c is None else c)
                base += len(v)
            me = bpy.data.meshes.new(f"{self.name}_{mat}{'_soft' if soft else ''}")
            me.from_pydata(np.concatenate(verts).tolist(), [], faces)
            me.materials.append(material(mat))
            layer = me.uv_layers.new(name="UVMap")
            layer.uv.foreach_set("vector", np.asarray(uvs, np.float32).ravel())
            if any(c is not None for _, _, _, c in parts):
                attr = me.color_attributes.new("Color", "FLOAT_COLOR", "POINT")
                attr.data.foreach_set("color", np.concatenate(cols).astype(np.float32).ravel())
            if not soft:      # hand-built boxes can be wound either way
                bm = bmesh.new()
                bm.from_mesh(me)
                bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
                bm.to_mesh(me)
                bm.free()
            me.update()
            ob = bpy.data.objects.new(me.name, me)
            bpy.context.scene.collection.objects.link(ob)
            for p in me.polygons:
                p.use_smooth = soft
            if bevel and not soft and mat in bevel:
                mod = ob.modifiers.new("Bevel", "BEVEL")
                mod.width, mod.segments, mod.limit_method = bevel[mat], 2, "ANGLE"
                mod.harden_normals = True
                for p in me.polygons:
                    p.use_smooth = True
            made.append(ob)
        return made


def turn(v, yaw, about=None):
    if not yaw:
        return v
    c, s = math.cos(yaw), math.sin(yaw)
    o = np.array([about[0], about[1], 0.0]) if about is not None else np.zeros(3)
    q = v - o
    return np.stack([q[:, 0] * c - q[:, 1] * s, q[:, 0] * s + q[:, 1] * c, q[:, 2]], 1) + o


def box_uv(v, faces):
    """Flat projection in metres, by the way each face points."""
    out = []
    for f in faces:
        p = v[list(f)]
        n = np.abs(np.cross(p[1] - p[0], p[2] - p[0]))
        k = int(np.argmax(n))
        a, b = [(1, 2), (0, 2), (0, 1)][k]
        out.append([(q[a], q[b]) for q in p])
    return out


def export(path, objects=None):
    bpy.ops.object.select_all(action="DESELECT")
    for o in objects or bpy.context.scene.objects:
        o.select_set(True)
    bpy.ops.export_scene.gltf(filepath=path, export_format="GLB", use_selection=True, export_apply=True,
                              export_yup=True, export_tangents=False, export_vertex_color="ACTIVE",
                              export_materials="EXPORT", export_image_format="NONE")
