# Packs a monster's Mixamo downloads into one light .glb for the game (Blender as a Python module):
#   pip install bpy
#   python tools/build_monster_model.py banbo        ->  models/banbo.glb
#   python tools/build_monster_model.py jumbo 12000  ->  models/jumbo.glb (12k triangles)
# Reads models/<name>/<name>.fbx or <name>-tpose.fbx (Mixamo download WITH skin) and the moves next to it
# (<name>-idle, -walk/-walking, -run/-running, -attack, -scream, -bite .fbx, WITHOUT skin).
# Or, for a monster rigged and animated in Meshy itself (like Howler, on Meshy's dog skeleton): one
# models/<name>/*.glb downloaded as "Rigged Character, All Added, Single file" - its moves are
# renamed by what they're called (Walking -> walk, Pounce -> attack, Howl -> scream...).
# Cuts the mesh down to N triangles (default 15000), shrinks the texture to 2048, uses a loose
# .png/.jpg in the folder as the colours if the FBX has none, takes the travel out of walk/run
# (the game moves the monster), and packs every move as a named animation.
import bpy, glob, os, sys

args = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else sys.argv[1:]
NAME = args[0]
TARGET = int(args[1]) if len(args) > 1 else 15000
ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "models")
SRC = os.path.join(ROOT, NAME)
OUT = os.path.join(ROOT, NAME + ".glb")
CLIPS = {"idle": ["idle"], "walk": ["walk", "walking"], "run": ["run", "running"],
         "attack": ["attack"], "scream": ["scream"], "bite": ["bite"]}

# Meshy's move names -> the game's
MESHY_CLIPS = [("idle", ["idle", "stand", "breath", "sniff", "look"]), ("walk", ["walk"]), ("run", ["run", "gallop", "sprint"]),
               ("bite", ["bite", "chomp", "snap"]), ("scream", ["howl", "scream", "roar", "bark", "growl"]),
               ("attack", ["attack", "pounce", "jump", "leap", "swipe", "lunge", "strike"])]

# the body: <name>.fbx or <name>-tpose.fbx, whichever was downloaded WITH skin
meshes = []
GLBS = sorted(glob.glob(os.path.join(SRC, "*.glb")), key=os.path.getmtime, reverse=True)   # the newest download
for body in [NAME + "-tpose.fbx", NAME + ".fbx"]:
    if not os.path.exists(os.path.join(SRC, body)):
        continue
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.import_scene.fbx(filepath=os.path.join(SRC, body))
    meshes = [o for o in bpy.context.scene.objects if o.type == 'MESH']
    if meshes:
        print("body from", body)
        break
if not meshes and GLBS:
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.import_scene.gltf(filepath=GLBS[0])
    meshes = [o for o in bpy.context.scene.objects if o.type == 'MESH']
    print("body and moves from", os.path.basename(GLBS[0]))
if not meshes:
    sys.exit("no body found: download %s from Mixamo again WITH skin" % NAME)
FROM_GLB = not any(os.path.exists(os.path.join(SRC, b)) for b in [NAME + "-tpose.fbx", NAME + ".fbx"])
meshy_actions = list(bpy.data.actions) if FROM_GLB else []
arm = next(o for o in bpy.context.scene.objects if o.type == 'ARMATURE')
if arm.animation_data and arm.animation_data.action and not FROM_GLB:
    bpy.data.actions.remove(arm.animation_data.action)

# decimate (keeps the skin weights)
total = sum(sum(len(p.vertices) - 2 for p in m.data.polygons) for m in meshes)
for mesh in meshes:
    if total > TARGET:
        dec = mesh.modifiers.new("Dec", 'DECIMATE')
        dec.ratio = TARGET / total
        dec.use_collapse_triangulate = True
        bpy.context.view_layer.objects.active = mesh
        bpy.ops.object.modifier_move_to_index(modifier="Dec", index=0)
        bpy.ops.object.modifier_apply(modifier="Dec")
print("tris", total, "->", sum(sum(len(p.vertices) - 2 for p in m.data.polygons) for m in meshes))

# colours: the FBX's own texture, or a loose picture from the Meshy zip
if not bpy.data.images:
    pics = sorted(glob.glob(os.path.join(SRC, "*.png")) + glob.glob(os.path.join(SRC, "*.jpg")) + glob.glob(os.path.join(SRC, "*.jpeg")))
    if pics:
        img = bpy.data.images.load(pics[0])
        for mesh in meshes:
            for slot in mesh.material_slots:
                mat = slot.material
                if mat is None:
                    mat = bpy.data.materials.new(NAME)
                    slot.material = mat
                mat.use_nodes = True
                bsdf = next(n for n in mat.node_tree.nodes if n.type == 'BSDF_PRINCIPLED')
                tex = mat.node_tree.nodes.new('ShaderNodeTexImage')
                tex.image = img
                mat.node_tree.links.new(tex.outputs['Color'], bsdf.inputs['Base Color'])
            if not mesh.material_slots:
                mat = bpy.data.materials.new(NAME)
                mat.use_nodes = True
                bsdf = next(n for n in mat.node_tree.nodes if n.type == 'BSDF_PRINCIPLED')
                tex = mat.node_tree.nodes.new('ShaderNodeTexImage')
                tex.image = img
                mat.node_tree.links.new(tex.outputs['Color'], bsdf.inputs['Base Color'])
                mesh.data.materials.append(mat)
        print("texture from", pics[0])
for img in bpy.data.images:
    if img.size[0] > 2048:
        img.scale(2048, 2048)

def all_fcurves(act):
    try:
        return list(act.fcurves)
    except Exception:
        out = []
        for layer in act.layers:
            for strip in layer.strips:
                for cb in strip.channelbags:
                    out += list(cb.fcurves)
        return out

if not arm.animation_data:
    arm.animation_data_create()
if FROM_GLB:
    for t in list(arm.animation_data.nla_tracks):
        arm.animation_data.nla_tracks.remove(t)
    taken = set()
    for act in meshy_actions:
        low = act.name.lower()
        clip = next((c for c, words in MESHY_CLIPS if c not in taken and any(w in low for w in words)), None)
        if clip is None:
            print("skipped move", act.name, "(no game use for it)")
            continue
        taken.add(clip)
        print(clip, "from", act.name)
        act.name = clip
        act.use_fake_user = True
        track = arm.animation_data.nla_tracks.new()
        track.name = clip
        track.strips.new(clip, int(act.frame_range[0]), act)
for clip, names in ([] if FROM_GLB else CLIPS.items()):
    path = next((os.path.join(SRC, "%s-%s.fbx" % (NAME, n)) for n in names
                 if os.path.exists(os.path.join(SRC, "%s-%s.fbx" % (NAME, n)))), None)
    if not path:
        print("no", clip, "move")
        continue
    before = set(bpy.data.objects)
    bpy.ops.import_scene.fbx(filepath=path)
    new = [o for o in bpy.data.objects if o not in before]
    a2 = next(o for o in new if o.type == 'ARMATURE')
    act = a2.animation_data.action
    act.name = clip
    act.use_fake_user = True
    if clip in ("walk", "run"):
        for fc in all_fcurves(act):
            if 'Hips' in fc.data_path and fc.data_path.endswith('location'):
                k = fc.keyframe_points
                a, b = k[0].co, k[-1].co
                drift = b[1] - a[1]
                if abs(drift) > 0.05:   # any axis that doesn't come back round = travel (bobbing does)
                    for p in k:
                        t = (p.co[0] - a[0]) / (b[0] - a[0])
                        p.co[1] -= drift * t
                        p.handle_left[1] -= drift * t
                        p.handle_right[1] -= drift * t
    for o in new:
        bpy.data.objects.remove(o, do_unlink=True)
    track = arm.animation_data.nla_tracks.new()
    track.name = clip
    track.strips.new(clip, int(act.frame_range[0]), act)
    print(clip, "from", os.path.basename(path))
arm.animation_data.action = None

bpy.ops.export_scene.gltf(filepath=OUT, export_format='GLB', export_animation_mode='NLA_TRACKS',
    export_image_format='JPEG', export_jpeg_quality=85, export_cameras=False, export_lights=False)
print("wrote", OUT)
