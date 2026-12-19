# Shrinks a Meshy (or any) model download into a light prop for the game (Blender as a Python module):
#   pip install bpy
#   python tools/build_prop.py table                 models/props/table.glb          ->  props/table.glb
#   python tools/build_prop.py library-shelf 6000    models/props/library-shelf.glb  ->  props/library/shelf.glb
#   python tools/build_prop.py tree --roots          (a tree: lays its roots flat along the ground)
# "<theme>-<name>" makes a prop just for one chapter theme (classroom, hallway, library, lunchroom, gym,
# art, playground, lab); a plain "<name>" is used in every chapter that hasn't got its own.
# The game's prop names (what each map letter becomes): table, chair, cupboard, shelf, crates,
# tree, swings, slide - see scripts/looks.gd.
# Takes models/props/<download>.glb (or Meshy's .zip, or .fbx / .obj with a loose .png/.jpg for colours),
# cuts it to N triangles (default 5000 - props are everywhere, so they must be light), shrinks the
# textures to 1024, stands it on the floor facing +Z, and writes a .glb the game picks up by itself.
import bpy, glob, os, sys

args = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else sys.argv[1:]
ROOTS = "--roots" in args   # trees: press the bottom of the model (the roots) flat onto the ground
args = [a for a in args if a != "--roots"]
NAME = args[0]
TARGET = int(args[1]) if len(args) > 1 else 5000
HERE = os.path.dirname(os.path.abspath(__file__))
SRC_DIR = os.path.join(HERE, "..", "models", "props")
THEMES = ["classroom", "hallway", "library", "lunchroom", "gym", "art", "playground", "lab"]
theme, _, prop = NAME.partition("-")
if theme not in THEMES:   # a plain name with a dash in it, like exit-door
    theme, prop = "", NAME
OUT_DIR = os.path.join(HERE, "..", "props", theme) if theme else os.path.join(HERE, "..", "props")
OUT = os.path.join(OUT_DIR, prop + ".glb")

# a Meshy zip (obj + mtl + png): unpack it next to itself first
for z in sorted(glob.glob(os.path.join(SRC_DIR, NAME + "*.zip")), key=os.path.getmtime, reverse=True)[:1]:
    import zipfile
    unpack = os.path.join(SRC_DIR, NAME + "-unzipped")
    with zipfile.ZipFile(z) as zf:
        for info in zf.infolist():
            leaf = os.path.basename(info.filename)
            if leaf and leaf.lower().endswith((".obj", ".mtl", ".png", ".jpg", ".jpeg", ".glb", ".fbx")):
                os.makedirs(unpack, exist_ok=True)
                with open(os.path.join(unpack, leaf), "wb") as f:
                    f.write(zf.read(info))
    print("unzipped", os.path.basename(z))

src = None
for ext in ["glb", "gltf", "fbx", "obj"]:
    found = sorted(glob.glob(os.path.join(SRC_DIR, NAME + "-unzipped", "*." + ext)))
    if found:
        src = found[0]
        break
    found = sorted(glob.glob(os.path.join(SRC_DIR, NAME + "*." + ext)), key=os.path.getmtime, reverse=True)
    if found:
        src = found[0]
        break
if src is None:
    sys.exit("put the download in models/props/ as %s.glb (or %s.zip) first" % (NAME, NAME))

bpy.ops.wm.read_factory_settings(use_empty=True)
if src.endswith((".glb", ".gltf")):
    bpy.ops.import_scene.gltf(filepath=src)
elif src.endswith(".fbx"):
    bpy.ops.import_scene.fbx(filepath=src)
else:
    bpy.ops.wm.obj_import(filepath=src)
meshes = [o for o in bpy.context.scene.objects if o.type == 'MESH']
if not meshes:
    sys.exit("no model in " + src)
print("model from", os.path.basename(src))

# one object, transforms baked in, no leftover empties or rigs
bpy.ops.object.select_all(action='DESELECT')
for m in meshes:
    m.select_set(True)
bpy.context.view_layer.objects.active = meshes[0]
if len(meshes) > 1:
    bpy.ops.object.join()
obj = bpy.context.view_layer.objects.active
obj.parent = None
for mod in list(obj.modifiers):
    obj.modifiers.remove(mod)
bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
for o in list(bpy.context.scene.objects):
    if o != obj:
        bpy.data.objects.remove(o, do_unlink=True)

total = sum(len(p.vertices) - 2 for p in obj.data.polygons)
if total > TARGET:
    dec = obj.modifiers.new("Dec", 'DECIMATE')
    dec.ratio = TARGET / total
    dec.use_collapse_triangulate = True
    bpy.ops.object.modifier_apply(modifier="Dec")
print("tris", total, "->", sum(len(p.vertices) - 2 for p in obj.data.polygons))

# a loose picture as the colours, if the model came without its own
if not bpy.data.images:
    pics = sorted(glob.glob(os.path.join(SRC_DIR, NAME + "*.png")) + glob.glob(os.path.join(SRC_DIR, NAME + "*.jpg")))
    if pics:
        img = bpy.data.images.load(pics[0])
        mat = bpy.data.materials.new(NAME)
        mat.use_nodes = True
        bsdf = next(n for n in mat.node_tree.nodes if n.type == 'BSDF_PRINCIPLED')
        tex = mat.node_tree.nodes.new('ShaderNodeTexImage')
        tex.image = img
        mat.node_tree.links.new(tex.outputs['Color'], bsdf.inputs['Base Color'])
        obj.data.materials.clear()
        obj.data.materials.append(mat)
        print("texture from", os.path.basename(pics[0]))
for img in bpy.data.images:
    if img.size[0] > 1024 or img.size[1] > 1024:
        img.scale(min(1024, img.size[0]), min(1024, img.size[1]))

# feet on the floor, centred (the game scales it to fit its tile)
xs = [v.co.x for v in obj.data.vertices]
ys = [v.co.y for v in obj.data.vertices]
zs = [v.co.z for v in obj.data.vertices]
shift = ((min(xs) + max(xs)) / 2, (min(ys) + max(ys)) / 2, min(zs))
for v in obj.data.vertices:
    v.co.x -= shift[0]
    v.co.y -= shift[1]
    v.co.z -= shift[2]
if ROOTS:
    # the roots are the bottom ~20% of a tree: squash them down so they lie across the floor
    # instead of arching up off it (the trunk above stays as it was)
    h = max(v.co.z for v in obj.data.vertices)
    base = h * 0.2
    for v in obj.data.vertices:
        if v.co.z < base:
            t = v.co.z / base
            v.co.z = base * t ** 3   # ground hugging at the tips, curving up into the trunk
    print("roots flattened")
obj.location = (0, 0, 0)
obj.name = prop

os.makedirs(OUT_DIR, exist_ok=True)
bpy.ops.export_scene.gltf(filepath=OUT, export_format='GLB', export_image_format='JPEG', export_jpeg_quality=85,
    export_cameras=False, export_lights=False, export_animations=False, export_skins=False)
print("wrote", os.path.normpath(OUT))
