"""Renders snowy fir cards from Poly Haven's CC0 "fir_sapling_medium".

python make_tree_cards.py <folder with fir.gltf> <repo>
Writes art/textures/fir_cards.png: four trees side by side, lit evenly, with alpha.
"""
import sys, os, math
sys.path.insert(0, os.path.dirname(__file__))
import bpy
import numpy as np
from mathutils import Vector

SRC, REPO = sys.argv[-2], sys.argv[-1]
bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.ops.import_scene.gltf(filepath=SRC + "/fir.gltf")
trees = [o for o in bpy.context.scene.objects if o.type == "MESH"]
info = []
for o in trees:
    c = [o.matrix_world @ Vector(k) for k in o.bound_box]
    lo, hi = Vector(map(min, zip(*c))), Vector(map(max, zip(*c)))
    info.append((o, lo, hi))
    print(o.name, len(o.data.polygons), [round(v, 1) for v in lo], [round(v, 1) for v in hi], [m.name for m in o.data.materials])
if "--list" in sys.argv:
    sys.exit()

for m in bpy.data.materials:
    if not m.use_nodes:
        continue
    t = m.node_tree
    b = next((n for n in t.nodes if n.type == "BSDF_PRINCIPLED"), None)
    if not b:
        continue
    # Snow by how much a surface faces the sky, broken up with noise.
    geo = t.nodes.new("ShaderNodeNewGeometry")
    sep = t.nodes.new("ShaderNodeSeparateXYZ")
    t.links.new(geo.outputs["True Normal"], sep.inputs[0])
    flat = t.nodes.new("ShaderNodeMath"); flat.operation = "ABSOLUTE"
    t.links.new(sep.outputs["Z"], flat.inputs[0])
    n = t.nodes.new("ShaderNodeTexNoise"); n.inputs["Scale"].default_value = 2.6
    t.links.new(geo.outputs["Position"], n.inputs["Vector"])
    add = t.nodes.new("ShaderNodeMath"); add.operation = "MULTIPLY_ADD"
    t.links.new(flat.outputs[0], add.inputs[0]); add.inputs[1].default_value = 0.55
    t.links.new(n.outputs[0], add.inputs[2])
    ramp = t.nodes.new("ShaderNodeMapRange")
    t.links.new(add.outputs[0], ramp.inputs[0]); ramp.inputs[1].default_value = 0.80; ramp.inputs[2].default_value = 0.98
    mix = t.nodes.new("ShaderNodeMix"); mix.data_type = "RGBA"
    old = b.inputs["Base Color"].links[0].from_socket if b.inputs["Base Color"].links else None
    dark = t.nodes.new("ShaderNodeMix"); dark.data_type = "RGBA"; dark.blend_type = "MULTIPLY"; dark.inputs[0].default_value = 1.0
    if old:
        t.links.new(old, dark.inputs[6])
    dark.inputs[7].default_value = (0.42, 0.50, 0.50, 1)
    t.links.new(ramp.outputs[0], mix.inputs[0]); t.links.new(dark.outputs[2], mix.inputs[6]); mix.inputs[7].default_value = (0.86, 0.90, 0.97, 1)
    t.links.new(mix.outputs[2], b.inputs["Base Color"])
    b.inputs["Roughness"].default_value = 0.9
    if "Specular IOR Level" in b.inputs:
        for l in list(b.inputs["Specular IOR Level"].links): t.links.remove(l)
        b.inputs["Specular IOR Level"].default_value = 0.1

sc = bpy.context.scene
sc.render.engine = "CYCLES"
sc.cycles.samples = 24
sc.cycles.use_denoising = False
sc.render.film_transparent = True
sc.render.resolution_x, sc.render.resolution_y = 512, 1024
sc.view_settings.view_transform = "Standard"
w = bpy.data.worlds.new("w"); sc.world = w; w.use_nodes = True
w.node_tree.nodes["Background"].inputs[0].default_value = (0.80, 0.88, 1.0, 1); w.node_tree.nodes["Background"].inputs[1].default_value = 1.0
cam = bpy.data.cameras.new("c"); cam.type = "ORTHO"; co = bpy.data.objects.new("c", cam); sc.collection.objects.link(co); sc.camera = co
info.sort(key=lambda i: -(i[2].z - i[1].z))
count = 0
for k, (o, turn) in enumerate([(0, 0.0), (1, 0.6), (2, 1.2), (0, 2.1)]):
    ob, lo, hi = info[min(o, len(info) - 1)]
    for other, *_ in info:
        other.hide_render = other is not ob
    mid = (lo + hi) / 2
    tall = hi.z - lo.z
    cam.ortho_scale = tall * 1.02
    d = Vector((math.sin(turn), -math.cos(turn), 0)) * 60
    co.location = Vector((mid.x, mid.y, mid.z)) + d
    co.rotation_euler = (math.pi / 2, 0, turn)
    cam.clip_end = 200
    sc.render.filepath = f"{SRC}/card_{k}.png"
    bpy.ops.render.render(write_still=True)
from PIL import Image
sheet = Image.new("RGBA", (2048, 1024))
for k in range(4):
    sheet.paste(Image.open(f"{SRC}/card_{k}.png"), (k * 512, 0))
a = np.asarray(sheet).astype(np.float32)
# Bleed colour outward so distant mips do not pick up black.
from scipy.ndimage import gaussian_filter
rgb, al = a[..., :3], a[..., 3:] / 255
spread = np.stack([gaussian_filter(rgb[..., c] * al[..., 0], 12) for c in range(3)], -1) / (gaussian_filter(al[..., 0], 12)[..., None] + 1e-3)
rgb = rgb * (al > 0.35) + np.clip(spread, 0, 255) * (al <= 0.35)
Image.fromarray(np.concatenate([rgb, al * 255], -1).clip(0, 255).astype(np.uint8)).save(REPO + "/art/textures/fir_cards.png")
