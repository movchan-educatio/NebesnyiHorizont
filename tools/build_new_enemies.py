"""Blender 5.2 headless: build high-detail mobile-optimized GLBs for 3 new enemy classes:
1. enemy_mlrs.glb       - BM-21 Grad 40-tube 122mm MLRS on detailed Ural-4320 6x6 chassis
2. enemy_spaag.glb      - ZSU-23-4 Shilka quad-23mm radar SPAAG on detailed BMP tracked chassis (with `RadarDish`)
3. enemy_recon_uav.glb  - Smooth lofted tactical composite Recon UAV with optical EO/IR gimbal

Convention: Blender +Y forward (-> Godot -Z with yaw = 0.0), +Z up (-> Godot +Y).
Run:
    "C:/Program Files/Blender Foundation/Blender 5.2/blender.exe" --background --python tools/build_new_enemies.py
"""
import math
import os
import sys

import bmesh
import bpy
from mathutils import Matrix, Vector

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import build_drone_weapons as bw  # noqa: E402

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), ".."))
VEH_DIR = os.path.join(ROOT, "Assets", "vehicles")
bw.OUT_DIR = VEH_DIR
os.makedirs(VEH_DIR, exist_ok=True)

bw.PBR_SPECS.update({
    "armor_olive": dict(base=(0.17, 0.21, 0.12), wear=(0.30, 0.30, 0.22), wear_amt=0.22, wear_metal=0.40,
                        metal=0.22, rough=0.64, rough_var=0.06, pattern="mottle", nstr=1.2, seed=301),
    "camo_dark": dict(base=(0.08, 0.095, 0.065), wear=(0.17, 0.18, 0.14), wear_amt=0.18, wear_metal=0.30,
                      metal=0.18, rough=0.70, rough_var=0.05, pattern="mottle", nstr=1.1, seed=313),
    "gunmetal": dict(base=(0.10, 0.105, 0.115), wear=(0.35, 0.36, 0.38), wear_amt=0.22, wear_metal=0.10,
                     metal=0.84, rough=0.38, rough_var=0.05, pattern="brushed", nstr=1.3, seed=327),
    "steel_dark": dict(base=(0.14, 0.15, 0.16), wear=(0.40, 0.42, 0.44), wear_amt=0.20, wear_metal=0.15,
                       metal=0.78, rough=0.44, rough_var=0.05, pattern="brushed", nstr=1.2, seed=331),
    "optic_glass": dict(base=(0.02, 0.07, 0.09), wear=(0.06, 0.14, 0.18), wear_amt=0.08, wear_metal=0.0,
                        metal=0.25, rough=0.06, rough_var=0.01, pattern="lens", nstr=0.2, seed=347),
    "uav_grey": dict(base=(0.50, 0.54, 0.58), wear=(0.36, 0.40, 0.44), wear_amt=0.14, wear_metal=0.0,
                     metal=0.14, rough=0.40, rough_var=0.04, pattern="mottle", nstr=0.6, seed=359),
    "uav_accent": dict(base=(0.16, 0.18, 0.20), wear=(0.28, 0.30, 0.32), wear_amt=0.12, wear_metal=0.0,
                       metal=0.28, rough=0.48, rough_var=0.04, pattern="brushed", nstr=0.7, seed=367),
    "radar_dish": dict(base=(0.38, 0.41, 0.34), wear=(0.56, 0.58, 0.52), wear_amt=0.18, wear_metal=0.1,
                       metal=0.42, rough=0.46, rough_var=0.04, pattern="brushed", nstr=0.9, seed=373),
    "brass_ammo": dict(base=(0.68, 0.52, 0.22), wear=(0.82, 0.68, 0.36), wear_amt=0.15, wear_metal=0.1,
                       metal=0.90, rough=0.30, rough_var=0.03, pattern="brushed", nstr=0.8, seed=389),
})


def rx(deg):
    return Matrix.Rotation(math.radians(deg), 4, "X")


def ry(deg):
    return Matrix.Rotation(math.radians(deg), 4, "Y")


def rz(deg):
    return Matrix.Rotation(math.radians(deg), 4, "Z")


def B(mat, size, loc, rot=None, bev=0.0):
    bw.box(mat, size, loc, rot, bevel=bev)


def _clear_bw():
    for bm in bw._BMS.values():
        bm.free()
    bw._BMS.clear()


def _clean_scene():
    bw.begin_weapon()
    bw._PBR_CACHE.clear()


def _flush_bw_to_objects(prefix, parent_empty=None):
    """Turn accumulated bw._BMS into named mesh objects without disturbing other scene objects."""
    created = []
    for kind, bm in bw._BMS.items():
        bw._finalize_bm(bm)
        mesh = bpy.data.meshes.new(f"{prefix}_{kind}_mesh")
        bm.to_mesh(mesh)
        bm.free()
        mesh.materials.append(bw.make_pbr_material(kind))
        obj = bpy.data.objects.new(f"{prefix}_{kind}", mesh)
        bpy.context.scene.collection.objects.link(obj)
        if parent_empty is not None:
            obj.parent = parent_empty
        created.append(obj)
    bw._BMS.clear()
    return created


def _add_lofted_rings(bm, m_idx, rings, close_start=True, close_end=True):
    n_pts = len(rings[0])
    v_rings = []
    for ring in rings:
        v_rings.append([bm.verts.new(p) for p in ring])
    for r_idx in range(len(v_rings) - 1):
        r0 = v_rings[r_idx]
        r1 = v_rings[r_idx + 1]
        for i in range(n_pts):
            ni = (i + 1) % n_pts
            try:
                f = bm.faces.new((r0[i], r0[ni], r1[ni], r1[i]))
                f.material_index = m_idx
                f.smooth = True
            except ValueError:
                pass
    if close_start:
        c0 = sum((Vector(p) for p in rings[0]), Vector()) / n_pts
        vc0 = bm.verts.new(c0)
        for i in range(n_pts):
            ni = (i + 1) % n_pts
            try:
                f = bm.faces.new((v_rings[0][ni], v_rings[0][i], vc0))
                f.material_index = m_idx
                f.smooth = True
            except ValueError:
                pass
    if close_end:
        c1 = sum((Vector(p) for p in rings[-1]), Vector()) / n_pts
        vc1 = bm.verts.new(c1)
        rl = v_rings[-1]
        for i in range(n_pts):
            ni = (i + 1) % n_pts
            try:
                f = bm.faces.new((rl[i], rl[ni], vc1))
                f.material_index = m_idx
                f.smooth = True
            except ValueError:
                pass


def _normalize_imported_to_ground(objs):
    min_z = 1e9
    for o in objs:
        for v in o.bound_box:
            w = o.matrix_world @ Vector(v)
            min_z = min(min_z, w.z)
    if min_z < 1e8 and abs(min_z) > 1e-4:
        for o in objs:
            o.location.z -= min_z
        bpy.context.view_layer.update()


def _detach_and_bake_imports(objs):
    """Make meshes single-user, clear parent hierarchies keeping world transform, and purge imported empties/cameras."""
    bpy.ops.object.select_all(action="DESELECT")
    for o in objs:
        o.select_set(True)
    if objs:
        bpy.context.view_layer.objects.active = objs[0]
        bpy.ops.object.make_single_user(object=True, obdata=True)
        bpy.ops.object.parent_clear(type="CLEAR_KEEP_TRANSFORM")
        bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
    for o in list(bpy.context.scene.objects):
        if o not in objs:
            bpy.data.objects.remove(o, do_unlink=True)


# ---------------------------------------------------------------------------
# 1. BM-21 Grad 6x6 MLRS on REAL Ural-4320 Chassis
# ---------------------------------------------------------------------------
def build_mlrs():
    _clean_scene()
    bw.UV_TILE_M = 1.1
    ural_path = os.path.join(VEH_DIR, "ural_4320.glb")
    bpy.ops.import_scene.gltf(filepath=ural_path)
    chassis_objs = [o for o in bpy.context.scene.objects if o.type == "MESH"]
    _detach_and_bake_imports(chassis_objs)

    # Rotate 180 around Z so Ural cab faces +Y (original Ural cab is at -Y).
    rot_m = rz(180)
    for obj in chassis_objs:
        me = obj.data
        me.transform(rot_m)

        mats = [m.name if m else "" for m in me.materials]
        strip_slots = {
            i for i, mn in enumerate(mats)
            if any(k in mn for k in ("Cargo_tent", "Cargo", "Number"))
        }
        bm = bmesh.new()
        bm.from_mesh(me)
        bm.verts.ensure_lookup_table()
        bm.faces.ensure_lookup_table()

        del_faces = []
        for f in bm.faces:
            c = f.calc_center_median()
            if f.material_index in strip_slots:
                if c.y < 0.85:
                    del_faces.append(f)
            elif c.y < 0.78 and c.z > 1.22:
                del_faces.append(f)
        if del_faces:
            bmesh.ops.delete(bm, geom=del_faces, context="FACES")

        bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=0.002)
        bm.to_mesh(me)
        bm.free()
        me.update()

    _normalize_imported_to_ground(chassis_objs)

    # BM-21 Grad 40-tube 122mm launcher sub-assembly on rear chassis
    _clear_bw()
    B("camo_dark", (1.28, 3.85, 0.14), (0.0, -1.65, 1.20), bev=0.015)
    for sx in (-1, 1):
        B("armor_olive", (0.28, 0.92, 0.36), (sx * 1.02, 0.25, 1.32), bev=0.02)
        bw.cyl("gunmetal", 0.08, 0.62, (sx * 0.88, -3.58, 0.86), axis="Z", segs=10)
        B("steel_dark", (0.34, 0.34, 0.08), (sx * 0.88, -3.58, 0.56), bev=0.01)

    bw.cyl("camo_dark", 0.72, 0.18, (0.0, -2.05, 1.34), axis="Z", segs=24, bevel=0.015)
    bw.cyl("gunmetal", 0.56, 0.16, (0.0, -2.05, 1.48), axis="Z", segs=20, bevel=0.01)

    for sx in (-1, 1):
        B("armor_olive", (0.14, 0.95, 0.56), (sx * 0.56, -2.05, 1.82), bev=0.02)
        bw.cyl("gunmetal", 0.11, 0.20, (sx * 0.66, -2.05, 2.02), axis="X", segs=12)
        # Hydraulic elevation cylinders angled up cleanly
        p0 = (sx * 0.36, -1.78, 1.44)
        p1 = (sx * 0.36, -1.32, 2.04)
        p_mid = (sx * 0.36, -1.52, 1.78)
        bw.seg("steel_dark", 0.055, p0, p_mid, segs=10)
        bw.seg("brass_ammo", 0.036, p_mid, p1, segs=10)

    # Gunner laying station + spoked elevation wheel
    B("gunmetal", (0.22, 0.30, 0.28), (-0.82, -1.90, 1.90), bev=0.015)
    bw.cyl("steel_dark", 0.18, 0.035, (-0.98, -1.90, 1.88), axis="X", segs=14)
    bw.cyl("gunmetal", 0.055, 0.24, (-0.84, -1.78, 2.14), axis="Y", segs=10)

    # 40-tube 122mm rocket pod angled 19 deg upward toward +Y
    pack_pivot = Vector((0.0, -2.05, 2.18))
    tilt = rx(19.0)

    def pack_loc(local_pos):
        return pack_pivot + (tilt @ Vector(local_pos)).xyz

    cols, rows = 10, 4
    tube_r = 0.072
    pitch_x = 0.158
    pitch_z = 0.158
    yoke_w = cols * pitch_x + 0.10
    yoke_h = rows * pitch_z + 0.10
    for yy in (-1.28, -0.35, 0.58, 1.32):
        B("camo_dark", (yoke_w, 0.11, yoke_h), tuple(pack_loc((0.0, yy, 0.34))), rot=tilt, bev=0.015)
    for sx in (-1, 1):
        B("armor_olive", (0.06, 2.75, 0.14), tuple(pack_loc((sx * (yoke_w * 0.5 + 0.02), 0.02, 0.34))), rot=tilt, bev=0.01)
    B("armor_olive", (yoke_w + 0.04, 2.72, 0.05), tuple(pack_loc((0.0, 0.02, 0.34 + yoke_h * 0.5 + 0.02))), rot=tilt, bev=0.01)
    B("steel_dark", (yoke_w * 0.92, 0.12, 0.52), tuple(pack_loc((0.0, -1.56, 0.34))), rot=tilt, bev=0.01)

    for r in range(rows):
        lz = (r - (rows - 1) * 0.5) * pitch_z + 0.34
        for c in range(cols):
            lx = (c - (cols - 1) * 0.5) * pitch_x
            p_back = pack_loc((lx, -1.50, lz))
            p_front = pack_loc((lx, 1.54, lz))
            p_tip = pack_loc((lx, 1.58, lz))
            bw.seg("armor_olive", tube_r, p_back, p_front, segs=10)
            bw.seg("gunmetal", tube_r * 0.72, p_front, p_tip, segs=8)

    _flush_bw_to_objects("GradPack")

    muzzle = bpy.data.objects.new("MuzzlePoint", None)
    muzzle.location = pack_loc((0.0, 1.65, 0.42))
    bpy.context.scene.collection.objects.link(muzzle)

    out_path = os.path.join(VEH_DIR, "enemy_mlrs.glb")
    bpy.ops.object.select_all(action="SELECT")
    bpy.ops.export_scene.gltf(
        filepath=out_path, export_format="GLB", use_selection=True,
        export_apply=True, export_materials="EXPORT", export_normals=True, export_yup=True,
    )
    bw.cleanup_temp_pngs()
    _print_stats(out_path)


# ---------------------------------------------------------------------------
# 2. ZSU-23-4 Shilka SPAAG on REAL BMP Tracked Hull + Spinning `RadarDish`
# ---------------------------------------------------------------------------
def build_spaag():
    _clean_scene()
    bw.UV_TILE_M = 1.0
    bmp_path = os.path.join(VEH_DIR, "low-poly_bmp-2m.glb")
    bpy.ops.import_scene.gltf(filepath=bmp_path)
    all_objs = [o for o in bpy.context.scene.objects if o.type == "MESH"]

    keep_names = {
        "Cube_Material_0",
        "Cylinder.003_Material.002_0", "Cylinder.003_Material_0",
        "Cylinder.004_Material.002_0", "Cylinder.004_Material_0",
        "Cylinder.005_Material.001_0",
        "Cylinder.011_Material.002_0", "Cylinder.011_Material_0",
        "Cylinder.022_Material.009_0",
        "Plane_Material_0",
    }
    for o in list(all_objs):
        if o.name not in keep_names:
            bpy.data.objects.remove(o, do_unlink=True)

    hull_objs = [o for o in bpy.context.scene.objects if o.type == "MESH"]
    _detach_and_bake_imports(hull_objs)
    xs = []
    for o in hull_objs:
        for v in o.bound_box:
            xs.append((o.matrix_world @ Vector(v)).x)
    x_mid = 0.5 * (min(xs) + max(xs))
    fix_m = rz(180) @ Matrix.Translation(Vector((-x_mid, 0.0, 0.0)))
    for o in hull_objs:
        me = o.data
        me.transform(fix_m)
        me.update()

    _normalize_imported_to_ground(hull_objs)

    deck_z = 1.72
    ty = -0.15
    _clear_bw()

    # Low-profile wide faceted ZSU-23-4 Shilka turret
    bw.cyl("camo_dark", 1.18, 0.16, (0.0, ty, deck_z + 0.06), axis="Z", segs=24, bevel=0.015)
    B("armor_olive", (2.28, 1.95, 0.56), (0.0, ty + 0.05, deck_z + 0.40), bev=0.06)
    B("armor_olive", (2.10, 1.25, 0.44), (0.0, ty - 0.85, deck_z + 0.36), bev=0.04)
    B("armor_olive", (1.92, 1.50, 0.12), (0.0, ty + 0.02, deck_z + 0.70), bev=0.03)
    for sx in (-0.56, 0.56):
        bw.cyl("armor_olive", 0.32, 0.12, (sx, ty + 0.12, deck_z + 0.78), axis="Z", segs=16, bevel=0.015)
        B("gunmetal", (0.14, 0.09, 0.07), (sx, ty + 0.38, deck_z + 0.84), bev=0.01)
    for sx in (-1, 1):
        B("camo_dark", (0.28, 1.38, 0.42), (sx * 1.24, ty - 0.12, deck_z + 0.38), bev=0.025)
        for v_i in range(4):
            B("gunmetal", (0.04, 0.18, 0.18), (sx * 1.16, ty - 0.55 - v_i * 0.24, deck_z + 0.42))
        B("gunmetal", (0.16, 0.24, 0.14), (sx * 0.34, ty + 0.88, deck_z + 0.72), bev=0.015)
        bw.cyl("optic_glass", 0.055, 0.04, (sx * 0.34, ty + 1.00, deck_z + 0.72), axis="Y", segs=12)

    # Quad 23mm barrels (elevated +14 deg)
    gun_tilt = rx(14.0)
    mantlet_p = Vector((0.0, ty + 1.02, deck_z + 0.44))
    B("camo_dark", (1.36, 0.48, 0.40), tuple(mantlet_p), rot=gun_tilt, bev=0.03)
    for pair_x in (-0.42, 0.42):
        B("gunmetal", (0.36, 0.46, 0.30), tuple(mantlet_p + (gun_tilt @ Vector((pair_x, 0.14, 0.0))).xyz), rot=gun_tilt, bev=0.02)
        for bx_off, bz_off in ((-0.09, 0.06), (0.09, -0.05)):
            gx, gz = pair_x + bx_off, bz_off
            p_s0 = mantlet_p + (gun_tilt @ Vector((gx, 0.20, gz))).xyz
            p_s1 = mantlet_p + (gun_tilt @ Vector((gx, 1.10, gz))).xyz
            p_b1 = mantlet_p + (gun_tilt @ Vector((gx, 2.22, gz))).xyz
            p_f1 = mantlet_p + (gun_tilt @ Vector((gx, 2.40, gz))).xyz
            bw.seg("armor_olive", 0.056, p_s0, p_s1, segs=12)
            bw.seg("gunmetal", 0.035, p_s1, p_b1, segs=12, r2=0.025)
            bw.seg("steel_dark", 0.026, p_b1, p_f1, segs=12, r2=0.044)

    _flush_bw_to_objects("SpaagTurret")

    # Separate named `RadarDish` node pivoted at rear roof
    _clear_bw()
    radar_root = bpy.data.objects.new("RadarDish", None)
    radar_root.location = Vector((0.0, ty - 0.85, deck_z + 0.62))
    bpy.context.scene.collection.objects.link(radar_root)

    bw.cyl("camo_dark", 0.22, 0.26, (0.0, 0.0, 0.10), axis="Z", segs=16, bevel=0.01)
    B("camo_dark", (0.58, 0.20, 0.28), (0.0, -0.02, 0.34), bev=0.02)
    dish_tilt = rx(-16.0)
    dish_c = Vector((0.0, 0.0, 0.78))
    # Smooth parabolic radar bowl built directly via lofted rings (no sawtooth rim!)
    bm_dish = bw._bm("radar_dish")
    dish_rings = []
    segs_d = 28
    for rr, yy_loc in ((0.06, -0.15), (0.24, -0.13), (0.42, -0.09), (0.56, -0.03), (0.58, -0.05), (0.38, -0.14), (0.14, -0.18)):
        ring = []
        for k in range(segs_d):
            a = 2.0 * math.pi * k / segs_d
            pt_loc = Vector((rr * math.cos(a), yy_loc, rr * math.sin(a)))
            ring.append(tuple(dish_c + (dish_tilt @ pt_loc).xyz))
        dish_rings.append(ring)
    _add_lofted_rings(bm_dish, 0, dish_rings, close_start=True, close_end=True)

    p_back = dish_c + (dish_tilt @ Vector((0.0, -0.18, 0.0))).xyz
    p_pod0 = dish_c + (dish_tilt @ Vector((0.0, -0.34, 0.0))).xyz
    p_horn0 = dish_c + (dish_tilt @ Vector((0.0, -0.10, 0.0))).xyz
    p_horn1 = dish_c + (dish_tilt @ Vector((0.0, 0.36, 0.0))).xyz
    p_lens1 = dish_c + (dish_tilt @ Vector((0.0, 0.41, 0.0))).xyz
    bw.seg("armor_olive", 0.20, p_pod0, p_back, segs=14)
    bw.seg("gunmetal", 0.065, p_horn0, p_horn1, segs=12, r2=0.035)
    bw.seg("optic_glass", 0.075, p_horn1, p_lens1, segs=12)
    for k in range(3):
        a = 2.0 * math.pi * k / 3.0 + 0.52
        sx, sz = 0.44 * math.cos(a), 0.44 * math.sin(a)
        p0 = dish_c + (dish_tilt @ Vector((sx, -0.06, sz))).xyz
        bw.seg("gunmetal", 0.016, p0, p_horn1, segs=6)

    _flush_bw_to_objects("DishPart", parent_empty=radar_root)

    muzzle = bpy.data.objects.new("MuzzlePoint", None)
    muzzle.location = mantlet_p + (gun_tilt @ Vector((0.0, 2.45, 0.0))).xyz
    bpy.context.scene.collection.objects.link(muzzle)

    out_path = os.path.join(VEH_DIR, "enemy_spaag.glb")
    bpy.ops.object.select_all(action="SELECT")
    bpy.ops.export_scene.gltf(
        filepath=out_path, export_format="GLB", use_selection=True,
        export_apply=False, export_materials="EXPORT", export_normals=True, export_yup=True,
    )
    bw.cleanup_temp_pngs()
    _print_stats(out_path)


# ---------------------------------------------------------------------------
# 3. Smooth Composite Tactical Recon UAV (Orlan / PD-2 class)
# ---------------------------------------------------------------------------
def _airfoil_ring(x_pos, y_lead, z_mid, chord, thick, twist_deg=0.0):
    pts = []
    n = 14
    t_r = math.radians(twist_deg)
    ct, st = math.cos(t_r), math.sin(t_r)
    for i in range(n):
        ang = 2.0 * math.pi * i / n
        u = 0.5 * (1.0 - math.cos(ang))
        sign = 1.0 if i < n // 2 else -1.0
        yt = 5.0 * thick * chord * (
            0.2969 * math.sqrt(max(u, 0.0))
            - 0.1260 * u
            - 0.3516 * u * u
            + 0.2843 * u * u * u
            - 0.1015 * u * u * u * u
        )
        camber = 0.032 * chord * 4.0 * u * (1.0 - u)
        ly = 0.25 * chord - u * chord
        lz = camber + sign * yt
        ry_p = ly * ct - lz * st
        rz_p = ly * st + lz * ct
        pts.append((x_pos, y_lead + ry_p, z_mid + rz_p))
    return pts


def build_recon_uav():
    _clean_scene()
    bw.UV_TILE_M = 0.55

    bm = bmesh.new()
    mats = ["uav_grey", "uav_accent", "gunmetal", "optic_glass"]

    fuse_stations = [
        (1.16, 0.015, 0.015, 0.03),
        (1.06, 0.068, 0.064, 0.03),
        (0.86, 0.118, 0.108, 0.02),
        (0.55, 0.148, 0.132, 0.01),
        (0.20, 0.155, 0.140, 0.01),
        (-0.15, 0.142, 0.128, 0.015),
        (-0.55, 0.105, 0.095, 0.025),
        (-0.92, 0.064, 0.060, 0.04),
        (-1.14, 0.034, 0.034, 0.05),
    ]
    n_seg = 20
    fuse_rings = []
    for y_s, rrx, rrz, zc in fuse_stations:
        ring = []
        for k in range(n_seg):
            a = 2.0 * math.pi * k / n_seg
            ring.append((rrx * math.cos(a), y_s, zc + rrz * math.sin(a)))
        fuse_rings.append(ring)
    _add_lofted_rings(bm, 0, fuse_rings, close_start=True, close_end=True)

    wing_stations = [
        (0.0, 0.24, 0.125, 0.44, 0.12, 1.5),
        (0.55, 0.20, 0.140, 0.39, 0.11, 1.0),
        (1.30, 0.12, 0.175, 0.29, 0.10, 0.0),
        (1.92, 0.04, 0.215, 0.19, 0.09, -1.0),
        (2.08, -0.02, 0.295, 0.13, 0.08, -2.0),
        (2.14, -0.06, 0.415, 0.08, 0.07, -3.0),
    ]
    for sx in (-1, 1):
        rings_w = [
            _airfoil_ring(sx * x, y, z, ch, th, tw)
            for (x, y, z, ch, th, tw) in wing_stations
        ]
        if sx < 0:
            rings_w = [list(reversed(r)) for r in rings_w]
        _add_lofted_rings(bm, 0, rings_w, close_start=True, close_end=True)

    tail_h = [
        (0.0, -0.94, 0.055, 0.21, 0.09, 0.0),
        (0.32, -0.99, 0.060, 0.16, 0.08, 0.0),
        (0.62, -1.04, 0.065, 0.10, 0.07, 0.0),
    ]
    for sx in (-1, 1):
        rt = [_airfoil_ring(sx * x, y, z, ch, th, tw) for (x, y, z, ch, th, tw) in tail_h]
        if sx < 0:
            rt = [list(reversed(r)) for r in rt]
        _add_lofted_rings(bm, 0, rt, close_start=True, close_end=True)

    vfin_rings = []
    for zf, yf, ch in ((0.05, -0.92, 0.26), (0.22, -0.99, 0.20), (0.39, -1.07, 0.12)):
        base = _airfoil_ring(0.0, yf, 0.0, ch, 0.09, 0.0)
        vfin_rings.append([(pt[2], pt[1], zf) for pt in base])
    _add_lofted_rings(bm, 0, vfin_rings, close_start=True, close_end=True)

    gimbal_c = Vector((0.0, 0.56, -0.145))
    bmesh.ops.create_uvsphere(bm, u_segments=16, v_segments=10, radius=0.092,
                              matrix=Matrix.Translation(gimbal_c))
    for f in bm.faces:
        if (f.calc_center_median() - gimbal_c).length < 0.105:
            f.material_index = 2
            f.smooth = True

    bw._finalize_bm(bm)
    mesh = bpy.data.meshes.new("ReconUAV")
    bm.to_mesh(mesh)
    bm.free()
    for mn in mats:
        mesh.materials.append(bw.make_pbr_material(mn))
    uav_obj = bpy.data.objects.new("ReconUAV", mesh)
    bpy.context.scene.collection.objects.link(uav_obj)

    _clear_bw()
    bw.cyl("uav_accent", 0.062, 0.14, (0.0, 1.22, 0.03), axis="Y", segs=16, r2=0.008)
    for sx in (-1, 1):
        B("uav_accent", (0.24, 0.015, 0.042), (sx * 0.14, 1.19, 0.03), rot=ry(sx * 24), bev=0.004)
    bw.cyl("gunmetal", 0.008, 0.18, (0.48, 0.34, 0.13), axis="Y", segs=8)
    bw.cyl("optic_glass", 0.056, 0.04, (0.0, 0.64, -0.155), axis="Y", segs=14)
    bw.seg("uav_accent", 0.014, (0.0, 0.36, -0.18), (0.0, -0.52, -0.16), segs=8)
    bw.seg("uav_accent", 0.012, (0.0, 0.25, -0.11), (0.0, 0.32, -0.18), segs=6)
    bw.seg("uav_accent", 0.012, (0.0, -0.40, -0.10), (0.0, -0.48, -0.16), segs=6)
    _flush_bw_to_objects("UavDetails")

    out_path = os.path.join(VEH_DIR, "enemy_recon_uav.glb")
    bpy.ops.object.select_all(action="SELECT")
    bpy.ops.export_scene.gltf(
        filepath=out_path, export_format="GLB", use_selection=True,
        export_apply=True, export_materials="EXPORT", export_normals=True, export_yup=True,
    )
    bw.cleanup_temp_pngs()
    _print_stats(out_path)


def _print_stats(path):
    j = bw._read_glb_json(path)
    tris = 0
    for mesh in j.get("meshes", []):
        for p in mesh["primitives"]:
            tris += j["accessors"][p["indices"]]["count"] // 3
    nodes = [n.get("name", "") for n in j.get("nodes", [])]
    print(f"[OK] {os.path.basename(path)} tris={tris} mats={len(j.get('materials', []))} size={os.path.getsize(path)//1024}KB radar={'RadarDish' in nodes}")


if __name__ == "__main__":
    build_mlrs()
    build_spaag()
    build_recon_uav()
