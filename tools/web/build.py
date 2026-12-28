"""Builds the browser version: a slimmer copy of the game that never touches this one.

python tools/web/build.py <repo> <godot> <empty work folder>

Needs the Python environment the model scripts use, and Godot's web export
templates. The page and everything it loads end up in <repo>/export/web.
"""
import glob, gzip, json, os, re, shutil, subprocess, sys
import numpy as np
from PIL import Image

REPO, GODOT, WORK = [os.path.abspath(a) for a in sys.argv[-3:]]
HERE = os.path.dirname(os.path.abspath(__file__))
OUT = REPO + "/export/web"
PART = 24 << 20             # the biggest file the page asks for
SKY_TOP = 6.0               # the brightest the packed sky can hold
LETTERING = ("signs_", "finish", "tag", "wall_name", "fir_cards")      # kept sharp


def copy_project():
    os.makedirs(WORK, exist_ok=True)
    listed = subprocess.run(["git", "ls-files", "-co", "--exclude-standard", "-z"], cwd=REPO, capture_output=True, check=True).stdout
    for name in listed.decode().split("\0"):
        if not name or name.startswith(("tests/", "tools/", "art/blender/", "export/")) or not os.path.isfile(f"{REPO}/{name}"):
            continue
        os.makedirs(os.path.dirname(f"{WORK}/{name}"), exist_ok=True)
        shutil.copyfile(f"{REPO}/{name}", f"{WORK}/{name}")


def change(path, pairs):
    text = open(path).read()
    for old, new in pairs:
        text, n = re.subn(old, new, text, flags=re.M)
        assert n, f"{old} is not in {path}"
    open(path, "w").write(text)


def slim_pictures():
    for path in glob.glob(WORK + "/art/**/*.import", recursive=True):
        text = open(path).read()
        if 'importer="texture"' not in text:
            continue
        name = os.path.basename(path)
        limit = 2048 if name.startswith(LETTERING) else 1024
        if "/menu/" in path:
            limit = 0
        # Lossy pictures unpack on any graphics card, and are a tenth of the download.
        change(path, [(r"^compress/mode=.*", "compress/mode=1"),
                      (r"^compress/lossy_quality=.*", "compress/lossy_quality=" + ("0.9" if "normal" in name else "0.82")),
                      (r"^process/size_limit=.*", f"process/size_limit={limit}")])


def pack_sky():
    """The sky photo as an ordinary picture: the square root of its light."""
    raw = open(WORK + "/art/sky/dusk.hdr", "rb").read()
    head = raw.index(b"\n\n") + 2
    end = raw.index(b"\n", head)
    _, h, _, w = raw[head:end].split()
    h, w = int(h), int(w)
    data = np.frombuffer(raw, np.uint8, offset=end + 1)
    out = np.empty((h, 4, w), np.uint8)
    at = 0
    for y in range(h):
        assert data[at] == 2 and data[at + 1] == 2
        at += 4
        for c in range(4):
            x = 0
            while x < w:
                n = int(data[at])
                if n > 128:
                    out[y, c, x:x + n - 128] = data[at + 1]
                    x += n - 128
                    at += 2
                else:
                    out[y, c, x:x + n] = data[at + 1:at + 1 + n]
                    x += n
                    at += 1 + n
    light = out[:, :3].astype(np.float32) * np.ldexp(1.0, out[:, 3:4].astype(int) - 136)
    light = light.transpose(0, 2, 1)
    noise = np.random.default_rng(3).random(light.shape) - 0.5          # hides the steps
    flat = np.clip(np.sqrt(np.clip(light, 0, SKY_TOP) / SKY_TOP) * 255.0 + noise, 0, 255).round().astype(np.uint8)
    Image.fromarray(flat).save(WORK + "/art/sky/dusk_flat.png")
    print("sky: brightest", light.max(), " held", SKY_TOP)
    note = open(glob.glob(WORK + "/art/menu/*.import")[0]).read()
    note = "[remap]\n\nimporter=\"texture\"\ntype=\"CompressedTexture2D\"\n\n" + note[note.index("[params]"):]
    note = re.sub(r"(?m)^compress/lossy_quality=.*", "compress/lossy_quality=0.93", re.sub(r"(?m)^compress/mode=.*", "compress/mode=1", note))
    open(WORK + "/art/sky/dusk_flat.png.import", "w").write(note)
    os.remove(WORK + "/art/sky/dusk.hdr")
    os.remove(WORK + "/art/sky/dusk.hdr.import")
    change(WORK + "/art/look/dusk.tres", [(r"dusk\.hdr", "dusk_flat.png"),
           (r"^(shader_parameter/photo = .*)$", rf"\1\nshader_parameter/packed = {SKY_TOP}")])


def slim_models():
    import bpy
    for name, shares in [("terrain/mountains", {"": 0.16}), ("models/stairs", {"snow_snow_ground_soft": 0.22, "snow_snow_soft": 0.5}),
                         ("models/village", {"crowd_coat": 0.4, "crowd_trousers": 0.4, "village_snow": 0.5})]:
        path = f"{WORK}/art/{name}.glb"
        bpy.ops.wm.read_factory_settings(use_empty=True)
        bpy.ops.import_scene.gltf(filepath=path)
        for thing in [o for o in bpy.data.objects if o.type == "MESH"]:
            for start, share in shares.items():
                if thing.name.startswith(start):
                    bpy.context.view_layer.objects.active = thing
                    less = thing.modifiers.new("less", "DECIMATE")
                    less.ratio = share
                    bpy.ops.object.modifier_apply(modifier="less")
                    break
        bpy.ops.export_scene.gltf(filepath=path, export_format="GLB", export_yup=True, export_vertex_color="ACTIVE",
                                  export_all_vertex_colors=False, export_animations=False)
        print(name, os.path.getsize(path) >> 10, "KB")
    for path in glob.glob(WORK + "/art/**/*.glb.import", recursive=True):
        change(path, [(r"^meshes/create_shadow_meshes=.*", "meshes/create_shadow_meshes=false")])
        if "mountains" in path:
            change(path, [(r"^meshes/generate_lods=.*", "meshes/generate_lods=false")])
    trees = np.fromfile(WORK + "/art/terrain/forest.f32", np.float32).reshape(-1, 6)
    keep = np.random.default_rng(8).random(len(trees)) < 0.4
    trees[keep].tofile(WORK + "/art/terrain/forest.f32")


def settings():
    change(WORK + "/project.godot", [
        (r'"Forward Plus"', '"GL Compatibility"'),
        (r'^renderer/rendering_method=.*', 'renderer/rendering_method="gl_compatibility"'),
        (r"^anti_aliasing/quality/msaa_3d=.*", "anti_aliasing/quality/msaa_3d=1"),
        (r"^lights_and_shadows/directional_shadow/size=.*", "lights_and_shadows/directional_shadow/size=2048"),
        (r"^lights_and_shadows/directional_shadow/soft_shadow_filter_quality=.*", "lights_and_shadows/directional_shadow/soft_shadow_filter_quality=2")])
    shutil.copyfile(HERE + "/export_presets.cfg", WORK + "/export_presets.cfg")


def godot(*args):
    done = subprocess.run([GODOT, "--headless", "--path", WORK, *args], capture_output=True, text=True)
    said = done.stdout + done.stderr
    bad = [l for l in said.splitlines() if "ERROR" in l]
    if done.returncode or bad:
        sys.exit("Godot: " + ("\n".join(bad[:20]) or said[-2000:]))


def pack():
    """Squeezes the big files and cuts them up, for hosts that cap the size of one."""
    shutil.rmtree(OUT, ignore_errors=True)
    os.makedirs(OUT)
    made = WORK + "/export"
    sizes = {}
    for name in ["index.wasm", "index.pck"]:
        raw = open(f"{made}/{name}", "rb").read()
        small = gzip.compress(raw, 9, mtime=0)
        parts = []
        for i in range(0, len(small), PART):
            part = f"{name.split('.')[1]}-{len(parts)}.bin"
            open(f"{OUT}/{part}", "wb").write(small[i:i + PART])
            parts.append(part)
        sizes[name] = {"parts": parts, "size": len(raw), "download": len(small)}
        print(name, len(raw) >> 20, "MB, to download", len(small) >> 20, "MB")
    for name in ["index.js", "index.audio.worklet.js", "index.audio.position.worklet.js"]:
        shutil.copyfile(f"{made}/{name}", f"{OUT}/{name}")
    page = open(HERE + "/page.html").read().replace("__FILES__", json.dumps(sizes))
    open(OUT + "/index.html", "w").write(page)
    shutil.copyfile(REPO + "/art/menu/city.jpg", OUT + "/city.jpg")
    shutil.copyfile(REPO + "/fonts/BarlowCondensed-BoldItalic.woff2", OUT + "/title.woff2")


copy_project()
settings()
slim_pictures()
pack_sky()
slim_models()
godot("--import")
os.makedirs(WORK + "/export", exist_ok=True)
godot("--export-release", "Web", WORK + "/export/index.html")
pack()
