"""Clean Poly Pizza CC0 weapon GLBs into drone-pod GLBs for Godot.

Sources (downloaded from static.poly.pizza, see THIRD_PARTY_LICENSES.md):
  shotgun: Quaternius "Shotgun Short Stock"  https://poly.pizza/m/MHv3uOV6ja
           uuid 08f27141-8e64-425a-9161-1bbd6956dfca (no textures, 4 mats)
  mg:      Quaternius "Assault Rifle"        https://poly.pizza/m/Bgvuu4CUMV
           uuid 9a0e478c-de82-4773-9b70-a0219bb0057c (no textures, 3 mats)
  gl40:    CreativeTrio "Grenade Launcher"   https://poly.pizza/m/phmPZCnGOA
           uuid 503bb2c5-4a69-404b-9b82-13e85e8f8467 (1 palette JPG, 1 mat)

Run (Blender 5.x, background):
  blender --background --python tools/build_cc0_weapons.py -- <src_dir> <out_dir>

Each source is imported, its world transform baked, rotated so the barrel
points along Blender +Y (which the glTF exporter maps to Godot -Z, i.e.
strictly forward), scaled to the same authored length the legacy
procedural pods used in Assets/weapons/*_pod.glb, and re-centred so the
root sits at the top of the receiver, ~25-36% of the length behind the
gun's midpoint (legacy pod convention).  A MuzzlePoint empty is placed at
the centroid of the barrel-tip slice, which DroneWeaponController /
WeaponFxScript.build_muzzle_rig() then use as the flash anchor.

Authored lengths match the legacy pods (spec "scale" in
combat/drone_weapons.gd is unchanged):
  shotgun 0.56 m -> muzzle 0.42 m ahead of the root
  mg      0.64 m -> muzzle 0.48 m ahead of the root
  gl40    0.44 m -> muzzle 0.28 m ahead of the root
"""

import bpy
import os
import statistics
import sys
from math import radians
from mathutils import Matrix, Vector

# (source file, output file, target length m, origin fraction from rear,
#  rotation axis for +90 deg, tip-slice fraction)
JOBS = [
    ("shotgun_shortstock.glb", "weapon_shotgun.glb", 0.56, 0.25, "Z", 0.015),
    ("ar1.glb", "weapon_mg.glb", 0.64, 0.25, "Z", 0.02),
    ("gl40.glb", "weapon_gl40.glb", 0.44, 0.36, "Y", 0.02),
]


def bake_world(ob):
    ob.data.transform(ob.matrix_world)
    ob.matrix_world = Matrix.Identity(4)


def clean_one(src_path, out_path, target_len, origin_frac, axis, tip_frac):
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.import_scene.gltf(filepath=src_path)

    meshes = [o for o in bpy.context.scene.objects if o.type == "MESH"]
    for ob in meshes:
        ob.parent = None
        bake_world(ob)
    for ob in list(bpy.context.scene.objects):
        if ob.type != "MESH":
            bpy.data.objects.remove(ob, do_unlink=True)

    rot = Matrix.Rotation(radians(90.0), 4, axis)
    for ob in meshes:
        ob.data.transform(rot)

    def world_pts():
        pts = []
        for ob in meshes:
            pts.extend(v.co for v in ob.data.vertices)
        return pts

    pts = world_pts()
    mn = Vector((min(p.x for p in pts), min(p.y for p in pts), min(p.z for p in pts)))
    mx = Vector((max(p.x for p in pts), max(p.y for p in pts), max(p.z for p in pts)))
    fwd_len = mx.y - mn.y  # forward is Blender +Y after rotation
    factor = target_len / fwd_len

    # Barrel-tip slice centroid (side X, up Z / forward Y), pre-scale.
    tip_y = mx.y - tip_frac * fwd_len
    tip_pts = [p for p in pts if p.y >= tip_y]
    tip_x = statistics.median(p.x for p in tip_pts)
    tip_z = statistics.median(p.z for p in tip_pts)
    tip_y_mid = statistics.median(p.y for p in tip_pts)

    # Scale about origin, then translate: root at receiver top,
    # origin_frac of the length behind the muzzle end, width centred.
    scaled_mn = mn * factor
    scaled_mx = mx * factor
    origin_fwd = scaled_mn.y + origin_frac * target_len
    tx = -(scaled_mn.x + scaled_mx.x) * 0.5
    ty = -origin_fwd
    tz = 0.005 - scaled_mx.z
    xf = Matrix.Translation(Vector((tx, ty, tz))) @ Matrix.Diagonal((factor, factor, factor, 1.0))
    for ob in meshes:
        ob.data.transform(xf)

    # MuzzlePoint in final Blender coords, then mapped to Godot coords
    # (Godot X = Blender X, Godot Y = Blender Z, Godot Z = -Blender Y).
    mb = Vector((tip_x * factor + tx, tip_y_mid * factor + ty, tip_z * factor + tz))
    muzzle_godot = Vector((mb.x, mb.z, -mb.y))
    print("CLEAN %s len=%.3f factor=%.5f muzzle_blender=%s muzzle_godot=%s" % (
        os.path.basename(out_path), target_len, factor,
        tuple(round(v, 4) for v in mb), tuple(round(v, 4) for v in muzzle_godot)))

    bpy.ops.object.empty_add(type="PLAIN_AXES", location=mb)
    muzzle = bpy.context.active_object
    muzzle.name = "MuzzlePoint"
    muzzle.empty_display_size = 0.02

    os.makedirs(os.path.dirname(out_path), exist_ok=True)
    bpy.ops.export_scene.gltf(filepath=out_path, export_format="GLB")


def main():
    argv = sys.argv[sys.argv.index("--") + 1:]
    src_dir, out_dir = argv[0], argv[1]
    for src_file, out_file, length, frac, axis, tip in JOBS:
        clean_one(os.path.join(src_dir, src_file),
                  os.path.join(out_dir, out_file), length, frac, axis, tip)
    print("CLEAN_ALL_DONE")


main()
