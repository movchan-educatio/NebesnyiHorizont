"""Clean the user-supplied premium payload GLBs into Godot pod weapons.

Sources (Downloads, authored steampunk drone payloads, each with its own
mount frame, Muzzle_Socket and a Fire animation on group empties):
  blunderbuss_lod0.glb    -> weapon_shotgun.glb  (forward -X)
  rotary_mg_lod0.glb      -> weapon_mg.glb       (forward -X)
  grenade_launcher_lod0.glb -> weapon_launcher.glb (heavy mortar gimbal, forward -X)
  rocket_rail_lod0.glb    -> weapon_rocket.glb   (rocket nose -X; authored
                             Muzzle_Socket sits at the exhaust end, so the
                             muzzle is taken from the nose tip instead)

Run (Blender 5.x, background):
  blender --background --python tools/build_premium_pod_weapons.py -- <src_dir> <out_dir>

Per model: bake mesh world transforms, join meshes by material under
the payload root (the authored Fire subgroup animation is dropped --
carrying it through rotate/scale double-transformed the groups, and
70-116 separate meshes are too many draw calls for iOS; the controller's
whole-pod recoil + muzzle FX remain), rotate/scale vertices so the
barrel points along Blender +Y (glTF export -> Godot -Z), normalize the
length to a pod size, place the origin at the authored mount point with
the mount top at +0.005, and bake a MuzzlePoint empty at the authored
Muzzle_Socket (rocket: nose tip). Prints the Godot-space muzzle offset
for combat/drone_weapons.gd specs.
"""

import bpy
import math
import os
import sys
from mathutils import Matrix, Vector

# (source file, output file, target length m, mount empty name)
JOBS = [
    ("blunderbuss_lod0.glb", "weapon_shotgun.glb", 0.56, "Root_DroneMount"),
    ("rotary_mg_lod0.glb", "weapon_mg.glb", 0.64, "Root_SuspensionCage"),
    ("grenade_launcher_lod0.glb", "weapon_launcher.glb", 0.44, "Root_GimbalMount"),
    ("rocket_rail_lod0.glb", "weapon_rocket.glb", 0.50, "Root_LaunchRail"),
]


def animated_empties():
    result = set()
    for ob in bpy.context.scene.objects:
        ad = ob.animation_data
        if ad is not None and ad.action is not None:
            result.add(ob.name)
    return result


def nearest_animated_ancestor(ob, animated):
    cur = ob.parent
    while cur is not None:
        if cur.name in animated:
            return cur
        cur = cur.parent
    return None


def process(src_path, out_path, target_len, mount_name):
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.import_scene.gltf(filepath=src_path)

    scene = bpy.context.scene
    # Payload root: the top-level empty that contains everything.
    payload = None
    for ob in scene.objects:
        if ob.type == "EMPTY" and ob.parent is None:
            payload = ob
            break
    if payload is None:
        raise RuntimeError("no payload root empty in " + src_path)
    mount = bpy.data.objects.get(mount_name) or payload
    socket = bpy.data.objects.get("Muzzle_Socket")
    mount_world = mount.matrix_world.translation.copy()

    meshes = [o for o in scene.objects if o.type == "MESH"]
    pts = []
    for ob in meshes:
        for v in ob.data.vertices:
            pts.append(ob.matrix_world @ v.co)
    mn = Vector((min(p.x for p in pts), min(p.y for p in pts), min(p.z for p in pts)))
    mx = Vector((max(p.x for p in pts), max(p.y for p in pts), max(p.z for p in pts)))
    authored_len = mx.x - mn.x
    top_z = mx.z

    # Muzzle in authored world coords: authored socket, except the rocket
    # whose socket sits at the exhaust; use the nose-tip centroid there.
    if socket is not None and not os.path.basename(src_path).startswith("rocket"):
        muzzle_world = socket.matrix_world.translation.copy()
    else:
        tip = [p for p in pts if p.x < mn.x + 0.02]
        muzzle_world = Vector((sum(p.x for p in tip) / len(tip),
                               sum(p.y for p in tip) / len(tip),
                               sum(p.z for p in tip) / len(tip)))

    animated = animated_empties()
    print("ANIMATED", sorted(animated))

    # Flatten (v2): join by material FIRST (Blender's join honours each
    # object's matrix and shared mesh datablocks -- repeated parts in
    # these GLBs share datablocks, so per-object world-baking corrupted
    # them), then bake each joined mesh once, then apply the pod
    # transform directly to its (now unique) vertices. The authored
    # Fire animation lives on subgroup empties; carrying it through
    # rotate/scale broke world placement (double transforms via
    # matrix_parent_inverse), and the controller's whole-pod recoil +
    # muzzle FX already sell the shot, so the pod ships static-joined
    # at ~10 draw calls instead of 70-116 separate meshes.
    groups = {}
    for ob in meshes:
        mat_name = ob.data.materials[0].name if ob.data.materials else "None"
        groups.setdefault(mat_name, []).append(ob.name)
    for mat_name, names in groups.items():
        live = [bpy.data.objects[n] for n in names if n in bpy.data.objects]
        if not live:
            continue
        for ob in live:
            ob.select_set(True)
        bpy.context.view_layer.objects.active = live[0]
        if len(live) > 1:
            bpy.ops.object.join()
        joined = bpy.context.active_object
        joined.name = "Detail_" + mat_name.replace(" ", "_")
        joined.select_set(False)
        print("JOINED", joined.name, "from", len(live))

    for ob in list(scene.objects):
        if ob.type == "MESH":
            ob.data.transform(ob.matrix_world.copy())
            ob.parent = payload
            ob.matrix_parent_inverse = Matrix.Identity(4)
            ob.matrix_world = Matrix.Identity(4)
    for ob in list(scene.objects):
        if ob.type == "EMPTY" and ob is not payload:
            bpy.data.objects.remove(ob, do_unlink=True)
    for ob in scene.objects:
        if ob.animation_data is not None:
            ob.animation_data_clear()
    for act in list(bpy.data.actions):
        bpy.data.actions.remove(act)

    # Rotate/scale/translate directly on vertices: authored forward -X ->
    # Blender +Y, length -> target_len, mount point -> origin, top -> +0.005.
    factor = target_len / authored_len
    rot = Matrix.Rotation(math.radians(-90), 4, "Z")
    sel = Matrix.Diagonal((factor, factor, factor, 1.0))
    m = rot @ sel
    mount_final = m @ mount_world
    tz = 0.005 - top_z * factor
    trans = Vector((-mount_final.x, -mount_final.y, tz))
    full = Matrix.Translation(trans) @ m
    muzzle_final = full @ muzzle_world
    for ob in scene.objects:
        if ob.type == "MESH":
            ob.data.transform(full)

    # MuzzlePoint at the authored socket / nose tip, in final coords.
    bpy.ops.object.empty_add(type="PLAIN_AXES", location=muzzle_final)
    muzzle_node = bpy.context.active_object
    muzzle_node.name = "MuzzlePoint"
    muzzle_node.empty_display_size = 0.02
    muzzle_node.select_set(False)

    os.makedirs(os.path.dirname(out_path), exist_ok=True)
    bpy.ops.export_scene.gltf(filepath=out_path, export_format="GLB",
                              export_apply=True, export_yup=True,
                              export_cameras=False, export_lights=False)
    muzzle_godot = (muzzle_final.x, muzzle_final.z, -muzzle_final.y)
    print("CLEAN %s len=%.3f factor=%.5f muzzle_godot=%s" % (
        os.path.basename(out_path), target_len, factor,
        tuple(round(v, 4) for v in muzzle_godot)))


def main():
    argv = sys.argv[sys.argv.index("--") + 1:]
    src_dir, out_dir = argv[0], argv[1]
    for src_file, out_file, length, mount in JOBS:
        process(os.path.join(src_dir, src_file),
                os.path.join(out_dir, out_file), length, mount)
    print("PREMIUM_CLEAN_DONE")


main()
