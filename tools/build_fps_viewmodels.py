"""Build high-detail first-person weapon viewmodels with anatomical 2-handed grips (Blender 5.2).

Run inside Blender:
    "C:/Program Files/Blender Foundation/Blender 5.2/blender.exe" --background --python tools/build_fps_viewmodels.py

Coordinates (Blender Z-up, export_yup=True):
    +X right, +Y forward (-Z in Godot camera space), +Z up.
Camera sits at (0, 0, 0) looking toward +Y.
"""
import math
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import build_drone_weapons as bw  # noqa: E402
import bmesh  # noqa: E402
import bpy  # noqa: E402
from mathutils import Euler, Matrix, Vector  # noqa: E402


def _rx(rad):
    return Euler((rad, 0.0, 0.0)).to_matrix().to_4x4()


def _ry(rad):
    return Euler((0.0, rad, 0.0)).to_matrix().to_4x4()


def _rz(rad):
    return Euler((0.0, 0.0, rad)).to_matrix().to_4x4()


ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
bw.OUT_DIR = os.path.join(ROOT, "Assets", "weapons", "fps")
os.makedirs(bw.OUT_DIR, exist_ok=True)
bw.UV_TILE_M = 0.14


def _spec(base, wear, metal, rough, pattern="mottle", wear_amt=0.16, wear_metal=0.0, nstr=1.0, seed=101):
    return {
        "base": base, "wear": wear, "wear_amt": wear_amt, "wear_metal": wear_metal,
        "metal": metal, "rough": rough, "rough_var": 0.05, "pattern": pattern,
        "nstr": nstr, "seed": seed,
    }


bw.PBR_SPECS.update({
    "gunmetal": _spec((0.11, 0.12, 0.135), (0.40, 0.42, 0.45), 0.86, 0.34, pattern="brushed", wear_amt=0.26, nstr=1.4, seed=411),
    "steel_bolt": _spec((0.46, 0.48, 0.50), (0.72, 0.74, 0.76), 0.94, 0.24, pattern="brushed", wear_amt=0.20, nstr=1.0, seed=419),
    "polymer": _spec((0.075, 0.08, 0.085), (0.14, 0.145, 0.15), 0.04, 0.70, pattern="knurl", wear_amt=0.10, nstr=1.8, seed=423),
    "grip_rubber": _spec((0.055, 0.058, 0.06), (0.11, 0.11, 0.11), 0.02, 0.86, pattern="knurl", wear_amt=0.08, nstr=2.2, seed=431),
    "olive_metal": _spec((0.23, 0.27, 0.17), (0.19, 0.21, 0.16), 0.34, 0.52, pattern="mottle", wear_amt=0.22, wear_metal=0.45, nstr=1.1, seed=437),
    "tan_polymer": _spec((0.40, 0.35, 0.26), (0.28, 0.25, 0.19), 0.04, 0.68, pattern="mottle", wear_amt=0.14, nstr=1.4, seed=439),
    # Matte Ranger-Green BDU sleeve cloth (no stripes!)
    "sleeve_olive": _spec((0.21, 0.24, 0.16), (0.27, 0.29, 0.20), 0.0, 0.93, pattern="mottle", wear_amt=0.14, nstr=0.8, seed=443),
    "glove_dark": _spec((0.12, 0.125, 0.12), (0.20, 0.19, 0.17), 0.02, 0.76, pattern="knurl", wear_amt=0.16, nstr=1.5, seed=453),
    "glove_armor": _spec((0.06, 0.062, 0.068), (0.14, 0.14, 0.15), 0.08, 0.44, pattern="mottle", wear_amt=0.14, nstr=1.0, seed=467),
    "brass": _spec((0.78, 0.58, 0.24), (0.90, 0.74, 0.40), 0.92, 0.26, pattern="brushed", wear_amt=0.18, nstr=0.9, seed=479),
    "shell_red": _spec((0.58, 0.07, 0.06), (0.38, 0.06, 0.05), 0.04, 0.46, pattern="mottle", wear_amt=0.10, nstr=1.0, seed=483),
    "optic_glass": _spec((0.04, 0.28, 0.24), (0.12, 0.52, 0.42), 0.12, 0.05, pattern="lens", wear_amt=0.10, nstr=0.2, seed=493),
    "reticle_dot": _spec((0.15, 0.95, 0.35), (0.30, 1.00, 0.45), 0.0, 0.20, pattern="lens", wear_amt=0.0, nstr=0.1, seed=499),
})


def _v(a, b, k=1.0):
    return tuple(x + y * k for x, y in zip(a, b))


def _lerp3(a, b, t):
    return tuple(x * (1.0 - t) + y * t for x, y in zip(a, b))


def _unit(d):
    n = sum(c * c for c in d) ** 0.5 or 1.0
    return tuple(c / n for c in d)


def _loft_limb(mat, spine_pts_radii, segs=12):
    """Build one continuous smooth lofted arm/sleeve cylinder along a curved spline."""
    bm = bw._bm(mat)
    rings = []
    for idx, (pt, rx_r, rz_r) in enumerate(spine_pts_radii):
        p = Vector(pt)
        if idx == 0:
            tan = (Vector(spine_pts_radii[1][0]) - p).normalized()
        elif idx == len(spine_pts_radii) - 1:
            tan = (p - Vector(spine_pts_radii[-2][0])).normalized()
        else:
            tan = (Vector(spine_pts_radii[idx + 1][0]) - Vector(spine_pts_radii[idx - 1][0])).normalized()
        up = Vector((0.0, 0.0, 1.0)) if abs(tan.z) < 0.92 else Vector((1.0, 0.0, 0.0))
        side = tan.cross(up).normalized()
        up_n = side.cross(tan).normalized()
        ring = []
        for k in range(segs):
            ang = 2.0 * math.pi * k / segs
            v_pos = p + side * (rx_r * math.cos(ang)) + up_n * (rz_r * math.sin(ang))
            ring.append(bm.verts.new(v_pos))
        rings.append(ring)
    for r_i in range(len(rings) - 1):
        r0, r1 = rings[r_i], rings[r_i + 1]
        for k in range(segs):
            nk = (k + 1) % segs
            f = bm.faces.new((r0[k], r0[nk], r1[nk], r1[k]))
            f.smooth = True
    for end_ring, flip in ((rings[0], True), (rings[-1], False)):
        c = sum((v.co for v in end_ring), Vector()) / segs
        vc = bm.verts.new(c)
        for k in range(segs):
            nk = (k + 1) % segs
            pts = (end_ring[nk], end_ring[k], vc) if flip else (end_ring[k], end_ring[nk], vc)
            f = bm.faces.new(pts)
            f.smooth = True


def add_ergonomic_hand(arm_spline, palm_center, hand_rot, grip_kind="pistol", wrist_watch=False):
    """Build a continuous curved BDU forearm -> cuffed glove -> anatomically curled fingers."""
    # Continuous forearm spline in Ranger Green matte fabric (never intersects weapon!)
    _loft_limb("sleeve_olive", arm_spline, segs=12)
    wrist_pt = arm_spline[-1][0]
    wrist_r = arm_spline[-1][1]
    # Rolled sleeve Velcro cuff + glove wrist collar
    bw.seg("glove_armor", wrist_r * 1.04, _lerp3(arm_spline[-2][0], wrist_pt, 0.65), wrist_pt, segs=12, r2=wrist_r * 0.96)
    if wrist_watch:
        bw.box("gunmetal", (0.032, 0.036, 0.012), _v(wrist_pt, (0.0, 0.0, 0.028)), rot=hand_rot, bevel=0.002)

    # Tactile glove bridge from wrist to palm metacarpals
    _loft_limb("glove_dark", [
        (wrist_pt, wrist_r * 0.94, wrist_r * 0.80),
        (_lerp3(wrist_pt, palm_center, 0.50), 0.034, 0.025),
        (palm_center, 0.032, 0.023),
    ], segs=12)

    def _pt(lx, ly, lz):
        return tuple(Vector(palm_center) + (hand_rot @ Vector((lx, ly, lz))).xyz)

    # Molded carbon knuckle guard plate on dorsal palm
    bw.box("glove_armor", (0.024, 0.056, 0.044), _pt(0.014, 0.006, 0.004), rot=hand_rot, bevel=0.004)

    if grip_kind == "pistol":
        # Right hand gripping vertical/raked pistol grip from the RIGHT (+X local side):
        # Fingers start on the back-right (+X) edge, wrap around front (-X, +Y), tip back inside grip.
        for i in range(4):
            fz = 0.020 - i * 0.0155
            if i == 0:
                # Index finger extended forward gently along receiver toward trigger guard!
                p0 = _pt(0.006, 0.022, fz + 0.003)
                p1 = _pt(-0.006, 0.056, fz + 0.006)
                p2 = _pt(-0.022, 0.068, fz + 0.002)
            else:
                p0 = _pt(0.008, 0.022, fz)
                p1 = _pt(-0.020, 0.032, fz - 0.002)
                p2 = _pt(-0.042, 0.010, fz - 0.003)
                p3 = _pt(-0.026, -0.008, fz - 0.002)
                bw.seg("glove_dark", 0.0082, p0, p1, segs=8, r2=0.0074)
                bw.seg("glove_dark", 0.0074, p1, p2, segs=8, r2=0.0066)
                bw.seg("glove_armor", 0.0065, p2, p3, segs=6, r2=0.0056)
                continue
            bw.seg("glove_dark", 0.0078, p0, p1, segs=8, r2=0.0070)
            bw.seg("glove_dark", 0.0068, p1, p2, segs=6, r2=0.0058)
        # Thumb on top-back of grip web
        t0 = _pt(0.002, 0.004, 0.022)
        t1 = _pt(-0.022, 0.022, 0.030)
        t2 = _pt(-0.036, 0.036, 0.024)
        bw.seg("glove_dark", 0.010, t0, t1, segs=8, r2=0.0085)
        bw.seg("glove_dark", 0.0082, t1, t2, segs=6, r2=0.0068)

    elif grip_kind == "forend_under":
        # Left support hand cupping UNDERNEATH forend/handguard from below-left (-X, -Z):
        # Palm faces UP (+Z) & slightly right (+X); thumb rides LEFT side up toward top rail;
        # 4 fingers wrap around UNDER the forend and curve UP the RIGHT side!
        for i in range(4):
            fy = -0.022 + i * 0.016
            p0 = _pt(-0.004, fy, -0.002)
            p1 = _pt(0.024, fy + 0.003, 0.002)
            p2 = _pt(0.034, fy + 0.005, 0.026)
            p3 = _pt(0.024, fy + 0.004, 0.044)
            bw.seg("glove_dark", 0.0084, p0, p1, segs=8, r2=0.0074)
            bw.seg("glove_dark", 0.0074, p1, p2, segs=8, r2=0.0066)
            bw.seg("glove_armor", 0.0065, p2, p3, segs=6, r2=0.0055)
        t0 = _pt(-0.016, 0.014, 0.012)
        t1 = _pt(-0.024, 0.042, 0.034)
        t2 = _pt(-0.014, 0.064, 0.040)
        bw.seg("glove_dark", 0.0105, t0, t1, segs=8, r2=0.0088)
        bw.seg("glove_dark", 0.0085, t1, t2, segs=6, r2=0.0070)

    elif grip_kind == "spade_left":
        # Left hand holding vertical ZU-23-2 left spade grip cleanly from the outside (-X)
        for i in range(4):
            fz = 0.022 - i * 0.0155
            p0 = _pt(-0.008, 0.018, fz)
            p1 = _pt(0.020, 0.026, fz)
            p2 = _pt(0.038, 0.004, fz)
            p3 = _pt(0.020, -0.010, fz)
            bw.seg("glove_dark", 0.0082, p0, p1, segs=8, r2=0.0072)
            bw.seg("glove_dark", 0.0072, p1, p2, segs=8, r2=0.0064)
            bw.seg("glove_armor", 0.0064, p2, p3, segs=6, r2=0.0055)
        t0 = _pt(0.000, 0.002, 0.024)
        t1 = _pt(0.022, 0.014, 0.036)
        bw.seg("glove_dark", 0.010, t0, t1, segs=8, r2=0.0082)

    elif grip_kind == "spade_right":
        # Right hand holding vertical ZU-23-2 right spade grip cleanly from the outside (+X)
        for i in range(4):
            fz = 0.022 - i * 0.0155
            p0 = _pt(0.008, 0.018, fz)
            p1 = _pt(-0.020, 0.026, fz)
            p2 = _pt(-0.038, 0.004, fz)
            p3 = _pt(-0.020, -0.010, fz)
            bw.seg("glove_dark", 0.0082, p0, p1, segs=8, r2=0.0072)
            bw.seg("glove_dark", 0.0072, p1, p2, segs=8, r2=0.0064)
            bw.seg("glove_armor", 0.0064, p2, p3, segs=6, r2=0.0055)
        t0 = _pt(0.000, 0.002, 0.024)
        t1 = _pt(-0.022, 0.014, 0.036)
        bw.seg("glove_dark", 0.010, t0, t1, segs=8, r2=0.0082)


def add_picatinny_rail(x, y0, y1, z, width=0.022, step=0.012):
    bw.box("gunmetal", (width, y1 - y0, 0.006), (x, 0.5 * (y0 + y1), z), bevel=0.001)
    n = max(1, int((y1 - y0) / step))
    for i in range(n):
        bw.box("gunmetal", (width + 0.002, step * 0.52, 0.005), (x, y0 + (i + 0.5) * step, z + 0.005), bevel=0.0008)


def add_open_holo_sight(x, y, z):
    """Hollow U-arch EOTech holographic optic — clear glass + glowing green center dot."""
    bw.box("gunmetal", (0.034, 0.072, 0.011), (x, y, z), bevel=0.002)                  # rail clamp base
    bw.box("polymer", (0.006, 0.056, 0.036), (x - 0.017, y + 0.002, z + 0.022), bevel=0.0015)  # left wall
    bw.box("polymer", (0.006, 0.056, 0.036), (x + 0.017, y + 0.002, z + 0.022), bevel=0.0015)  # right wall
    bw.box("polymer", (0.042, 0.058, 0.006), (x, y + 0.002, z + 0.041), bevel=0.002)           # top armored hood
    # Thin glass window inside U-arch + crisp aiming reticle dot
    bw.box("optic_glass", (0.026, 0.002, 0.028), (x, y + 0.014, z + 0.022), bevel=0.0)
    bw.box("reticle_dot", (0.0025, 0.0025, 0.0025), (x, y + 0.015, z + 0.022), bevel=0.0)


def export_fps_glb(filename, muzzle_loc):
    path = os.path.join(bw.OUT_DIR, filename)
    try:
        bw.finalize_objects()
        empty = bpy.data.objects.new("MuzzlePoint", None)
        empty.location = muzzle_loc
        bpy.context.scene.collection.objects.link(empty)
        bpy.ops.object.select_all(action="SELECT")
        bpy.ops.export_scene.gltf(filepath=path, export_format="GLB", export_yup=True,
                                  use_selection=True, export_apply=True)
    finally:
        bw.cleanup_temp_pngs()
    return path


def verify_glb(path):
    j = bw._read_glb_json(path)
    assert len(j.get("images", [])) >= 6, "too few textures"
    for m in j.get("materials", []):
        pbr = m.get("pbrMetallicRoughness", {})
        assert pbr.get("baseColorFactor") != [0.8, 0.8, 0.8, 1.0] or "baseColorTexture" in pbr, \
            "untextured material " + m.get("name", "?")
    tris, min_z = 0, 0.0
    for mesh in j["meshes"]:
        for p in mesh["primitives"]:
            tris += j["accessors"][p["indices"]]["count"] // 3
            min_z = min(min_z, j["accessors"][p["attributes"]["POSITION"]]["min"][2])
    assert 900 <= tris <= 18000, "tri count %d" % tris
    assert any(n.get("name") == "MuzzlePoint" for n in j["nodes"]), "no MuzzlePoint"
    assert min_z <= -0.35, "min_z %.3f" % min_z
    print("OK", os.path.basename(path), "tris", tris, "min_z", round(min_z, 3))


# ---------------------------------------------------------------------------
# 1. Tactical Shotgun (Benelli M4 / M590A1)
# ---------------------------------------------------------------------------
def build_shotgun():
    bw.begin_weapon()
    X = 0.145
    # Stock & textured cheek riser
    bw.box("polymer", (0.044, 0.25, 0.056), (X, 0.08, -0.148), bevel=0.005)
    bw.box("grip_rubber", (0.046, 0.036, 0.105), (X, -0.05, -0.168), bevel=0.004)
    # Contoured aluminum receiver + ejection port + silver bolt + charging handle
    bw.box("gunmetal", (0.054, 0.24, 0.068), (X, 0.35, -0.132), bevel=0.006)
    bw.box("steel_bolt", (0.012, 0.072, 0.022), (X + 0.025, 0.37, -0.120), bevel=0.002)
    bw.cyl("gunmetal", 0.006, 0.028, (X + 0.040, 0.36, -0.120), axis="X", segs=8)
    add_picatinny_rail(X, 0.25, 0.45, -0.096, width=0.022)
    add_open_holo_sight(X, 0.34, -0.086)
    # Pistol grip + trigger guard + trigger
    bw.box("grip_rubber", (0.036, 0.046, 0.098), (X, 0.23, -0.195), rot=_rx(0.32), bevel=0.005)
    bw.ring("gunmetal", 0.024, 0.019, 0.255, 0.265, X, -0.180, segs=12)
    # Heavy 12G barrel + perforated heat shield + mag tube + barrel clamp + breached choke
    bw.cyl("gunmetal", 0.014, 0.56, (X, 0.72, -0.108), segs=16)
    bw.cyl("gunmetal", 0.018, 0.045, (X, 1.00, -0.108), segs=14, r2=0.017)
    for i in range(6):
        bw.ring("polymer", 0.020, 0.015, 0.48 + i * 0.048, 0.51 + i * 0.048, X, -0.108, segs=12)
    bw.cyl("olive_metal", 0.012, 0.50, (X, 0.69, -0.142), segs=14)
    bw.box("gunmetal", (0.030, 0.024, 0.056), (X, 0.82, -0.125), bevel=0.002)
    # Ribbed pump forend gripped cleanly from below
    bw.box("polymer", (0.048, 0.21, 0.040), (X, 0.55, -0.155), bevel=0.006)
    for i in range(7):
        bw.box("grip_rubber", (0.052, 0.012, 0.036), (X, 0.47 + i * 0.025, -0.158), bevel=0.002)
    # Left-side shell carrier + 4 red/brass 12G shells
    bw.box("polymer", (0.012, 0.145, 0.044), (X - 0.032, 0.34, -0.132), bevel=0.002)
    for i in range(4):
        sy = 0.285 + i * 0.035
        bw.cyl("brass", 0.008, 0.014, (X - 0.044, sy, -0.124), axis="X", segs=10)
        bw.cyl("shell_red", 0.008, 0.028, (X - 0.062, sy, -0.124), axis="X", segs=10)

    # Proper 2-handed ergonomic grip (NO chest/arm clipping!)
    add_ergonomic_hand(
        [
            ((0.36, -0.02, -0.34), 0.050, 0.046),
            ((0.28, 0.10, -0.26), 0.042, 0.038),
            ((0.21, 0.18, -0.215), 0.034, 0.031),
        ],
        palm_center=(X + 0.026, 0.232, -0.195),
        hand_rot=_rx(0.18) @ _rz(0.12),
        grip_kind="pistol",
    )
    add_ergonomic_hand(
        [
            ((-0.26, -0.02, -0.39), 0.064, 0.058),
            ((-0.17, 0.14, -0.34), 0.056, 0.050),
            ((-0.07, 0.29, -0.285), 0.049, 0.044),
            ((0.025, 0.41, -0.245), 0.043, 0.039),
            ((0.098, 0.50, -0.214), 0.038, 0.034),
        ],
        palm_center=(X - 0.006, 0.555, -0.184),
        hand_rot=_ry(-0.35) @ _rz(-0.08),
        grip_kind="forend_under",
        wrist_watch=True,
    )
    return export_fps_glb("fps_shotgun.glb", (X, 1.03, -0.108))


# ---------------------------------------------------------------------------
# 2. Tactical Rifle (M4A1 / AK-Alpha Carbine with Open EOTech & M-LOK)
# ---------------------------------------------------------------------------
def build_rifle():
    bw.begin_weapon()
    X = 0.145
    # Crane tactical buttstock + buffer tube
    bw.cyl("gunmetal", 0.017, 0.20, (X, 0.12, -0.130), segs=12)
    bw.box("polymer", (0.044, 0.18, 0.072), (X, 0.04, -0.146), bevel=0.006)
    bw.box("grip_rubber", (0.048, 0.026, 0.112), (X, -0.05, -0.162), bevel=0.004)
    # Billet upper + lower receiver with stepped magwell, bolt carrier & charging handle
    bw.box("gunmetal", (0.050, 0.26, 0.056), (X, 0.36, -0.126), bevel=0.005)
    bw.box("olive_metal", (0.046, 0.21, 0.036), (X, 0.36, -0.162), bevel=0.004)
    bw.box("gunmetal", (0.046, 0.078, 0.052), (X, 0.42, -0.185), bevel=0.004)  # flared magwell
    bw.box("steel_bolt", (0.010, 0.068, 0.018), (X + 0.024, 0.37, -0.120), bevel=0.002)
    bw.box("tan_polymer", (0.038, 0.022, 0.012), (X, 0.22, -0.102), bevel=0.002)  # T-handle
    # Full continuous notched Picatinny top rail
    add_picatinny_rail(X, 0.24, 0.72, -0.095, width=0.022)
    # True hollow U-frame EOTech holographic sight (open sky view + green reticle dot!)
    add_open_holo_sight(X, 0.37, -0.085)
    # Folding iron front & rear BUIS
    bw.box("gunmetal", (0.024, 0.026, 0.016), (X, 0.26, -0.084), bevel=0.002)
    bw.box("gunmetal", (0.018, 0.020, 0.024), (X, 0.70, -0.080), bevel=0.002)
    # Slim octagonal M-LOK free-float handguard + tactical PEQ laser + angled foregrip
    bw.cyl("olive_metal", 0.029, 0.32, (X, 0.62, -0.126), segs=8)
    for i in range(6):
        bw.box("gunmetal", (0.056, 0.024, 0.010), (X, 0.49 + i * 0.044, -0.126), bevel=0.001)
    bw.box("tan_polymer", (0.036, 0.075, 0.022), (X - 0.036, 0.65, -0.118), bevel=0.003)  # PEQ laser module
    bw.cyl("optic_glass", 0.006, 0.008, (X - 0.044, 0.69, -0.118), segs=8)
    bw.box("tan_polymer", (0.030, 0.086, 0.024), (X, 0.57, -0.162), rot=_rx(0.16), bevel=0.004)  # AFG angled foregrip
    # Gas block, tube, fluted barrel & 3-prong compensator
    bw.cyl("gunmetal", 0.011, 0.22, (X, 0.85, -0.126), segs=14)
    bw.box("gunmetal", (0.020, 0.028, 0.030), (X, 0.76, -0.118), bevel=0.002)
    bw.cyl("gunmetal", 0.015, 0.062, (X, 0.96, -0.126), segs=12, r2=0.013)
    # Ergonomic textured pistol grip + trigger guard
    bw.box("tan_polymer", (0.034, 0.044, 0.096), (X, 0.28, -0.205), rot=_rx(0.32), bevel=0.005)
    bw.ring("gunmetal", 0.022, 0.017, 0.325, 0.335, X, -0.192, segs=12)
    # Curved ribbed 30-round PMAG
    for i in range(5):
        a = 0.06 + i * 0.11
        bw.box("tan_polymer", (0.028, 0.056, 0.044), (X, 0.422 + i * 0.009, -0.212 - i * 0.038), rot=_rx(-a), bevel=0.003)
    bw.box("polymer", (0.032, 0.062, 0.012), (X, 0.462, -0.382), rot=_rx(-0.50), bevel=0.002)

    # Proper 2-handed ergonomic grip: right hand on pistol grip, left hand cradling AFG from BELOW!
    add_ergonomic_hand(
        [
            ((0.36, -0.02, -0.35), 0.050, 0.046),
            ((0.28, 0.12, -0.27), 0.042, 0.038),
            ((0.21, 0.22, -0.225), 0.034, 0.031),
        ],
        palm_center=(X + 0.025, 0.282, -0.205),
        hand_rot=_rx(0.18) @ _rz(0.12),
        grip_kind="pistol",
    )
    add_ergonomic_hand(
        [
            ((-0.26, 0.00, -0.39), 0.064, 0.058),
            ((-0.17, 0.16, -0.34), 0.056, 0.050),
            ((-0.07, 0.32, -0.29), 0.049, 0.044),
            ((0.025, 0.44, -0.25), 0.043, 0.039),
            ((0.098, 0.52, -0.218), 0.038, 0.034),
        ],
        palm_center=(X - 0.006, 0.575, -0.186),
        hand_rot=_ry(-0.35) @ _rz(-0.08),
        grip_kind="forend_under",
        wrist_watch=True,
    )
    return export_fps_glb("fps_rifle.glb", (X, 0.99, -0.126))


# ---------------------------------------------------------------------------
# 3. MANPADS Shoulder-Fired Surface-to-Air Launcher (Igla-S / Stinger)
# ---------------------------------------------------------------------------
def build_manpads():
    bw.begin_weapon()
    X, Z = 0.21, -0.125
    # Fiberglass launch tube + flared muzzle cap + rear venturi + clamp rings
    bw.cyl("olive_metal", 0.044, 0.88, (X, 0.47, Z), segs=18)
    bw.cyl("polymer", 0.060, 0.05, (X, 0.040, Z), segs=18, r2=0.045)
    bw.cyl("polymer", 0.047, 0.055, (X, 0.920, Z), segs=18, r2=0.068)
    bw.ring("polymer", 0.068, 0.048, 0.895, 0.948, X, Z, segs=18)
    bw.cyl("optic_glass", 0.026, 0.010, (X, 0.922, Z), segs=14)
    for y in (0.18, 0.46, 0.80):
        bw.ring("gunmetal", 0.050, 0.043, y, y + 0.022, X, Z, segs=18)
    # Forward BCU sphere + bracket
    bw.box("polymer", (0.068, 0.14, 0.026), (X, 0.62, -0.175), bevel=0.003)
    bw.seg("gunmetal", 0.012, (X, 0.72, -0.16), (X, 0.72, -0.25), segs=8)
    for dy in (-0.048, -0.024, 0.0, 0.024, 0.048):
        r_s = math.sqrt(max(0.0001, 0.062 ** 2 - dy ** 2))
        bw.cyl("olive_metal", r_s, 0.026, (X, 0.72 + dy, -0.285), segs=14)
    bw.cyl("gunmetal", 0.014, 0.024, (X, 0.72, -0.348), axis="Z", segs=10)
    # Gripstock & trigger group
    bw.box("gunmetal", (0.048, 0.11, 0.046), (X, 0.41, -0.168), bevel=0.003)
    bw.box("grip_rubber", (0.036, 0.044, 0.105), (X - 0.006, 0.41, -0.222), rot=_rx(0.18), bevel=0.005)
    bw.ring("gunmetal", 0.024, 0.019, 0.435, 0.445, X - 0.006, -0.205, segs=12)
    # Side-mounted open optical reticle sight
    bw.box("gunmetal", (0.042, 0.056, 0.018), (X - 0.062, 0.66, -0.100), bevel=0.002)
    bw.box("polymer", (0.006, 0.014, 0.056), (X - 0.088, 0.68, -0.068), bevel=0.001)
    bw.box("polymer", (0.006, 0.014, 0.056), (X - 0.044, 0.68, -0.068), bevel=0.001)
    bw.box("polymer", (0.050, 0.014, 0.006), (X - 0.066, 0.68, -0.038), bevel=0.001)
    bw.box("optic_glass", (0.038, 0.002, 0.042), (X - 0.066, 0.68, -0.068), bevel=0.0)

    add_ergonomic_hand(
        [
            ((0.39, 0.06, -0.36), 0.050, 0.046),
            ((0.31, 0.22, -0.29), 0.042, 0.038),
            ((0.25, 0.34, -0.245), 0.034, 0.031),
        ],
        palm_center=(X + 0.018, 0.412, -0.222),
        hand_rot=_rx(0.14) @ _rz(0.10),
        grip_kind="pistol",
    )
    add_ergonomic_hand(
        [
            ((-0.22, 0.03, -0.39), 0.064, 0.058),
            ((-0.13, 0.21, -0.34), 0.056, 0.050),
            ((-0.02, 0.37, -0.29), 0.049, 0.044),
            ((0.070, 0.49, -0.248), 0.043, 0.039),
            ((0.140, 0.57, -0.218), 0.038, 0.034),
        ],
        palm_center=(X - 0.008, 0.625, -0.190),
        hand_rot=_ry(-0.32) @ _rz(-0.08),
        grip_kind="forend_under",
        wrist_watch=True,
    )
    return export_fps_glb("fps_manpads.glb", (X, 0.96, Z))


# ---------------------------------------------------------------------------
# 4. ZU-23-2 Twin 23mm Anti-Aircraft Station
# ---------------------------------------------------------------------------
def build_aa_turret():
    bw.begin_weapon()
    # Armored cradle & elevation yoke
    bw.box("gunmetal", (0.46, 0.26, 0.11), (0.0, 0.35, -0.195), bevel=0.006)
    bw.box("olive_metal", (0.48, 0.11, 0.030), (0.0, 0.34, -0.126), bevel=0.004)
    bw.box("olive_metal", (0.20, 0.10, 0.065), (0.0, 0.26, -0.230), bevel=0.004)
    bw.seg("gunmetal", 0.036, (0.0, 0.34, -0.24), (0.0, 0.30, -0.44), segs=12, r2=0.046)
    for s in (-1, 1):
        bx = 0.155 * s
        # Fluted/tapered 2A14 23mm barrels + cooling sleeves + conical flash suppressors
        bw.cyl("gunmetal", 0.024, 0.80, (bx, 0.76, -0.145), segs=14, r2=0.019)
        for i in range(6):
            y0 = 0.44 + i * 0.078
            bw.ring("gunmetal", 0.034, 0.025, y0, y0 + 0.052, bx, -0.145, segs=14)
        bw.cyl("gunmetal", 0.020, 0.075, (bx, 1.135, -0.145), segs=12, r2=0.036)
        bw.box("gunmetal", (0.068, 0.14, 0.072), (bx, 0.39, -0.145), bevel=0.004)
        # Side steel ammo panniers + curved linked 23mm brass belts
        bw.box("olive_metal", (0.062, 0.20, 0.105), (0.265 * s, 0.34, -0.175), bevel=0.004)
        for i in range(8):
            bw.cyl("brass", 0.009, 0.034, (0.265 * s, 0.26 + i * 0.020, -0.235 - i * 0.018), axis="X", segs=8)
        # Contoured spade grips at rear
        bw.cyl("grip_rubber", 0.013, 0.105, (0.165 * s, 0.24, -0.180), axis="Z", segs=12)
        bw.box("gunmetal", (0.056, 0.022, 0.020), (0.165 * s, 0.24, -0.234), bevel=0.002)
        bw.box("gunmetal", (0.056, 0.022, 0.020), (0.165 * s, 0.24, -0.126), bevel=0.002)
        bw.box("gunmetal", (0.028, 0.036, 0.026), (0.165 * s, 0.27, -0.162), bevel=0.002)

    # ZAP-23 double-ring spiderweb AA sight aligned cleanly with reticle
    bw.seg("gunmetal", 0.010, (0.0, 0.40, -0.110), (0.0, 0.445, -0.055), segs=8)
    bw.ring("gunmetal", 0.068, 0.062, 0.440, 0.450, 0.0, -0.020, segs=22)
    bw.ring("gunmetal", 0.030, 0.026, 0.440, 0.450, 0.0, -0.020, segs=16)
    bw.box("gunmetal", (0.132, 0.006, 0.004), (0.0, 0.445, -0.020), bevel=0.0)
    bw.box("gunmetal", (0.004, 0.006, 0.132), (0.0, 0.445, -0.020), bevel=0.0)
    for a in (45, 135):
        r = math.radians(a)
        bw.seg("gunmetal", 0.0025, (0.048 * math.cos(r), 0.445, -0.020 + 0.048 * math.sin(r)),
               (-0.048 * math.cos(r), 0.445, -0.020 - 0.048 * math.sin(r)), segs=4)

    add_ergonomic_hand(
        [
            ((-0.34, 0.00, -0.34), 0.050, 0.046),
            ((-0.26, 0.12, -0.26), 0.042, 0.038),
            ((-0.22, 0.18, -0.21), 0.034, 0.031),
        ],
        palm_center=(-0.188, 0.238, -0.180),
        hand_rot=_rx(0.10),
        grip_kind="spade_left",
        wrist_watch=True,
    )
    add_ergonomic_hand(
        [
            ((0.34, 0.00, -0.34), 0.050, 0.046),
            ((0.26, 0.12, -0.26), 0.042, 0.038),
            ((0.22, 0.18, -0.21), 0.034, 0.031),
        ],
        palm_center=(0.188, 0.238, -0.180),
        hand_rot=_rx(0.10),
        grip_kind="spade_right",
    )
    return export_fps_glb("fps_aa_turret.glb", (0.0, 1.18, -0.145))


if __name__ == "__main__":
    for fn in (build_shotgun, build_rifle, build_manpads, build_aa_turret):
        verify_glb(fn())
