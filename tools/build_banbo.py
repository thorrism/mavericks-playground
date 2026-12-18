# Rebuilds models/banbo.glb from the Mixamo downloads in models/banbo/ (Blender as a Python module:
#   pip install bpy;  python tools/build_banbo.py 15000 models/banbo.glb)
# Cuts the Meshy mesh down to N triangles, shrinks the texture to 2048, takes the forward drift out
# of walk/run (the game moves him), and packs every move as a named animation.
import bpy, sys
import os
SRC = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "models", "banbo") + "/"
OUT = sys.argv[-1]
bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.ops.import_scene.fbx(filepath=SRC + "banbo.fbx")
arm = next(o for o in bpy.context.scene.objects if o.type == 'ARMATURE')
mesh = next(o for o in bpy.context.scene.objects if o.type == 'MESH')
print("arm", arm.name, arm.scale, "mesh", mesh.name, len(mesh.data.polygons))
# forget the T-pose action
if arm.animation_data and arm.animation_data.action:
    bpy.data.actions.remove(arm.animation_data.action)

# decimate the mesh (keeps the skin weights)
target = int(sys.argv[-2])
tris = sum(len(p.vertices) - 2 for p in mesh.data.polygons)
dec = mesh.modifiers.new("Dec", 'DECIMATE')
dec.ratio = target / tris
dec.use_collapse_triangulate = True
bpy.context.view_layer.objects.active = mesh
bpy.ops.object.modifier_move_to_index(modifier="Dec", index=0)
bpy.ops.object.modifier_apply(modifier="Dec")
print("tris", tris, "->", sum(len(p.vertices) - 2 for p in mesh.data.polygons))

# texture down to 2048
for img in bpy.data.images:
    if img.size[0] > 2048:
        img.scale(2048, 2048)
        print("scaled", img.name)

anims = {"idle": "banbo-idle.fbx", "walk": "banbo-walk.fbx", "run": "banbo-run.fbx",
         "attack": "banbo-attack.fbx", "scream": "banbo-scream.fbx", "bite": "banbo-bite.fbx"}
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
for name, f in anims.items():
    before = set(bpy.data.objects)
    bpy.ops.import_scene.fbx(filepath=SRC + f)
    new = [o for o in bpy.data.objects if o not in before]
    a2 = next(o for o in new if o.type == 'ARMATURE')
    act = a2.animation_data.action
    act.name = name
    act.use_fake_user = True
    if name in ("walk", "run"):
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
                    print(name, "removed drift", fc.array_index, drift)
    for o in new:
        bpy.data.objects.remove(o, do_unlink=True)
    track = arm.animation_data.nla_tracks.new()
    track.name = name
    strip = track.strips.new(name, int(act.frame_range[0]), act)
    print(name, act.frame_range[:], "slot", getattr(strip, "action_slot", None))
arm.animation_data.action = None

bpy.ops.export_scene.gltf(filepath=OUT, export_format='GLB', export_animation_mode='NLA_TRACKS',
    export_image_format='JPEG', export_jpeg_quality=85, export_cameras=False, export_lights=False)
print("wrote", OUT)
