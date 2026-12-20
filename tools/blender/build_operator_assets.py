"""Build high-quality low-poly first-person tactical operator arms and relay pack GLBs.

Run headless:
  blender.exe -b -P tools/blender/build_operator_assets.py

Conventions:
  Blender: forward = +Y, up = +Z, right = +X.
  glTF export (export_yup=True) maps to Godot: forward = -Z, up = +Y, right = +X.

Outputs:
  Assets/Models/Operator/fps_tactical_arms.glb
  Assets/Models/Operator/operator_relay_pack.glb
"""

import math
import os
import random
import sys
import bpy
import bmesh
from mathutils import Vector, Matrix, Euler

SCRIPT_DIR = os.path.dirname(os.path.abspath(__file__))
PROJ_ROOT = os.path.abspath(os.path.join(SCRIPT_DIR, "..", ".."))
OUT_DIR = os.path.join(PROJ_ROOT, "Assets", "Models", "Operator")
os.makedirs(OUT_DIR, exist_ok=True)

ARMS_GLB = os.path.join(OUT_DIR, "fps_tactical_arms.glb")
PACK_GLB = os.path.join(OUT_DIR, "operator_relay_pack.glb")


# ---------------------------------------------------------------------------
# Helpers: scene, textures, materials, geometry
# ---------------------------------------------------------------------------
def clear_scene():
    bpy.ops.object.select_all(action="SELECT")
    bpy.ops.object.delete(use_global=False)
    for collection in (
        bpy.data.meshes,
        bpy.data.materials,
        bpy.data.images,
        bpy.data.cameras,
        bpy.data.lights,
    ):
        for block in list(collection):
            if block.users == 0:
                collection.remove(block)


def make_empty(name, location=(0.0, 0.0, 0.0), parent=None):
    obj = bpy.data.objects.new(name, None)
    obj.empty_display_type = "PLAIN_AXES"
    obj.empty_display_size = 0.04
    obj.location = Vector(location)
    bpy.context.collection.objects.link(obj)
    if parent is not None:
        obj.parent = parent
    return obj


def _smoothstep(edge0, edge1, x):
    t = max(0.0, min(1.0, (x - edge0) / max(edge1 - edge0, 1e-6)))
    return t * t * (3.0 - 2.0 * t)


def _hash2(ix, iy, seed=0):
    n = (ix * 374761393 + iy * 668265263 + seed * 1442695041) & 0xFFFFFFFF
    n = ((n ^ (n >> 13)) * 1274126177) & 0xFFFFFFFF
    return ((n ^ (n >> 16)) & 0xFFFFFF) / float(0xFFFFFF)


def _value_noise(x, y, freq, seed=0):
    fx = x * freq
    fy = y * freq
    ix = int(math.floor(fx))
    iy = int(math.floor(fy))
    tx = fx - ix
    ty = fy - iy
    tx = tx * tx * (3.0 - 2.0 * tx)
    ty = ty * ty * (3.0 - 2.0 * ty)
    p = max(1, int(round(freq)))
    v00 = _hash2(ix % p, iy % p, seed)
    v10 = _hash2((ix + 1) % p, iy % p, seed)
    v01 = _hash2(ix % p, (iy + 1) % p, seed)
    v11 = _hash2((ix + 1) % p, (iy + 1) % p, seed)
    a = v00 + (v10 - v00) * tx
    b = v01 + (v11 - v01) * tx
    return a + (b - a) * ty


def _fbm_tile(u, v, base_freq=4, octaves=4, seed=11):
    val = 0.0
    amp = 0.5
    freq = base_freq
    norm = 0.0
    for i in range(octaves):
        val += amp * _value_noise(u, v, freq, seed + i * 31)
        norm += amp
        amp *= 0.5
        freq *= 2
    return val / max(norm, 1e-6)


def generate_multicam_texture(name="Tex_Multicam_512", size=512, seed=42):
    """Generate a crisp, tileable olive/multicam tactical ripstop fabric texture."""
    img = bpy.data.images.new(name, width=size, height=size, alpha=False)
    img.colorspace_settings.name = "sRGB"
    # Deeper muted Ukrainian/NATO tactical multicam olive palette (zero neon, rich contrast under ACES).
    c_base = (0.19, 0.21, 0.14)    # field drab olive
    c_olive = (0.11, 0.14, 0.08)   # dark moss olive
    c_sage = (0.24, 0.26, 0.18)    # dry sage green
    c_brown = (0.15, 0.11, 0.08)   # earth brown
    c_khaki = (0.29, 0.26, 0.18)   # subtle sand patch

    pixels = [0.0] * (size * size * 4)
    for y in range(size):
        v = y / float(size)
        for x in range(size):
            u = x / float(size)
            n1 = _fbm_tile(u, v, 4, 4, seed)
            n2 = _fbm_tile(u + 0.37, v + 0.61, 8, 3, seed + 101)
            n3 = _fbm_tile(u * 2.0 % 1.0, v * 2.0 % 1.0, 12, 2, seed + 211)

            r, g, b = c_base
            if n1 < 0.42:
                w = _smoothstep(0.42, 0.34, n1)
                r = r + (c_olive[0] - r) * w
                g = g + (c_olive[1] - g) * w
                b = b + (c_olive[2] - b) * w
            elif n1 > 0.60:
                w = _smoothstep(0.60, 0.68, n1)
                r = r + (c_sage[0] - r) * w
                g = g + (c_sage[1] - g) * w
                b = b + (c_sage[2] - b) * w

            if n2 > 0.63:
                w = _smoothstep(0.63, 0.69, n2)
                r = r + (c_brown[0] - r) * w
                g = g + (c_brown[1] - g) * w
                b = b + (c_brown[2] - b) * w
            elif n2 < 0.25 and n3 > 0.46:
                w = _smoothstep(0.25, 0.18, n2) * 0.72
                r = r + (c_khaki[0] - r) * w
                g = g + (c_khaki[1] - g) * w
                b = b + (c_khaki[2] - b) * w

            # Subtle ripstop grid weave micro-detail
            rip = 0.0
            if (x % 8 == 0) or (y % 8 == 0):
                rip = -0.025
            else:
                rip = 0.012 * (((x + y) & 1) * 2 - 1) * 0.5
            idx = (y * size + x) * 4
            pixels[idx + 0] = max(0.0, min(1.0, r + rip))
            pixels[idx + 1] = max(0.0, min(1.0, g + rip))
            pixels[idx + 2] = max(0.0, min(1.0, b + rip))
            pixels[idx + 3] = 1.0
    img.pixels.foreach_set(pixels)
    img.pack()
    return img


def generate_weave_texture(name="Tex_GloveWeave_256", size=256, base_col=(0.14, 0.15, 0.12), seed=7):
    """Subtle synthetic leather / tactical mesh weave texture."""
    img = bpy.data.images.new(name, width=size, height=size, alpha=False)
    img.colorspace_settings.name = "sRGB"
    pixels = [0.0] * (size * size * 4)
    for y in range(size):
        v = y / float(size)
        for x in range(size):
            u = x / float(size)
            n = (_fbm_tile(u, v, 8, 3, seed) - 0.5) * 0.055
            micro = 0.016 * math.sin(x * 1.57) * math.sin(y * 1.57)
            idx = (y * size + x) * 4
            pixels[idx + 0] = max(0.0, min(1.0, base_col[0] + n + micro))
            pixels[idx + 1] = max(0.0, min(1.0, base_col[1] + n + micro))
            pixels[idx + 2] = max(0.0, min(1.0, base_col[2] + n + micro))
            pixels[idx + 3] = 1.0
    img.pixels.foreach_set(pixels)
    img.pack()
    return img


def generate_fabric_normal(name="Tex_FabricNormal_256", size=256, strength=0.45):
    """Generate a subtle tileable ripstop weave normal map."""
    img = bpy.data.images.new(name, width=size, height=size, alpha=False)
    img.colorspace_settings.name = "Non-Color"
    heights = [0.0] * (size * size)
    for y in range(size):
        for x in range(size):
            warp = math.sin(x * math.pi * 0.5)
            weft = math.sin(y * math.pi * 0.5)
            rip = 0.6 if (x % 8 == 0 or y % 8 == 0) else 0.0
            heights[y * size + x] = 0.25 * (warp + weft) + rip
    pixels = [0.0] * (size * size * 4)
    for y in range(size):
        ym = (y - 1) % size
        yp = (y + 1) % size
        for x in range(size):
            xm = (x - 1) % size
            xp = (x + 1) % size
            dx = (heights[y * size + xp] - heights[y * size + xm]) * strength
            dy = (heights[yp * size + x] - heights[ym * size + x]) * strength
            nx, ny, nz = -dx, -dy, 1.0
            inv = 1.0 / math.sqrt(nx * nx + ny * ny + nz * nz)
            idx = (y * size + x) * 4
            pixels[idx + 0] = nx * inv * 0.5 + 0.5
            pixels[idx + 1] = ny * inv * 0.5 + 0.5
            pixels[idx + 2] = nz * inv * 0.5 + 0.5
            pixels[idx + 3] = 1.0
    img.pixels.foreach_set(pixels)
    img.pack()
    return img


def make_pbr_material(name, color, metallic=0.0, roughness=0.80, image=None, normal_image=None, emission=None, emission_strength=1.0):
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    m.diffuse_color = (*color, 1.0)
    nt = m.node_tree
    bsdf = nt.nodes.get("Principled BSDF")
    if bsdf is None:
        bsdf = next((n for n in nt.nodes if n.type == "BSDF_PRINCIPLED"), None)
    bsdf.inputs["Base Color"].default_value = (*color, 1.0)
    bsdf.inputs["Metallic"].default_value = metallic
    bsdf.inputs["Roughness"].default_value = roughness
    if image is not None:
        tex = nt.nodes.new("ShaderNodeTexImage")
        tex.image = image
        nt.links.new(tex.outputs["Color"], bsdf.inputs["Base Color"])
    if normal_image is not None:
        ntex = nt.nodes.new("ShaderNodeTexImage")
        ntex.image = normal_image
        nmap = nt.nodes.new("ShaderNodeNormalMap")
        nmap.inputs["Strength"].default_value = 0.55
        nt.links.new(ntex.outputs["Color"], nmap.inputs["Color"])
        nt.links.new(nmap.outputs["Normal"], bsdf.inputs["Normal"])
    if emission is not None:
        bsdf.inputs["Emission Color"].default_value = (*emission, 1.0)
        bsdf.inputs["Emission Strength"].default_value = emission_strength
    return m


def _create_mesh_object(name, bm, mat, parent=None, smooth=True):
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    mesh = bpy.data.meshes.new(name + "_Mesh")
    bm.to_mesh(mesh)
    bm.free()
    if smooth:
        for p in mesh.polygons:
            p.use_smooth = True
    obj = bpy.data.objects.new(name, mesh)
    bpy.context.collection.objects.link(obj)
    if mat is not None:
        obj.data.materials.append(mat)
    if parent is not None:
        obj.parent = parent
    return obj


def _make_loft_bm(rings, segs, cap_start=True, cap_end=True, uv_scale=(1.0, 1.0)):
    """Build a lofted organic tube from rings: list of (center Vector, right Vector, up Vector, rx, ry, fold_amp, fold_freq).

    Also assigns clean cylindrical UVs.
    """
    bm = bmesh.new()
    uv_layer = bm.loops.layers.uv.new("UVMap")
    ring_verts = []
    n_rings = len(rings)
    arc_lengths = [0.0]
    for i in range(1, n_rings):
        arc_lengths.append(arc_lengths[-1] + (rings[i][0] - rings[i - 1][0]).length)
    total_len = max(arc_lengths[-1], 1e-4)

    for r_idx, spec in enumerate(rings):
        center, right, up, rx, ry = spec[0], spec[1], spec[2], spec[3], spec[4]
        fold_amp = spec[5] if len(spec) > 5 else 0.0
        fold_phase = spec[6] if len(spec) > 6 else 0.0
        row = []
        for s in range(segs):
            ang = 2.0 * math.pi * s / float(segs)
            # Subtle organic cloth/muscle modulation
            mod = 1.0 + fold_amp * (
                0.65 * math.sin(ang * 3.0 + fold_phase)
                + 0.35 * math.cos(ang * 5.0 - fold_phase * 1.7)
            )
            pt = center + right * (math.cos(ang) * rx * mod) + up * (math.sin(ang) * ry * mod)
            row.append(bm.verts.new(pt))
        ring_verts.append(row)

    bm.verts.ensure_lookup_table()

    for r_idx in range(n_rings - 1):
        v0 = (arc_lengths[r_idx] / total_len) * uv_scale[1]
        v1 = (arc_lengths[r_idx + 1] / total_len) * uv_scale[1]
        for s in range(segs):
            sn = (s + 1) % segs
            u0 = (s / float(segs)) * uv_scale[0]
            u1 = ((s + 1) / float(segs)) * uv_scale[0]
            f = bm.faces.new((
                ring_verts[r_idx][s],
                ring_verts[r_idx][sn],
                ring_verts[r_idx + 1][sn],
                ring_verts[r_idx + 1][s],
            ))
            uvs = ((u0, v0), (u1, v0), (u1, v1), (u0, v1))
            for loop, uv in zip(f.loops, uvs):
                loop[uv_layer].uv = uv

    if cap_start:
        c0 = bm.verts.new(rings[0][0])
        for s in range(segs):
            sn = (s + 1) % segs
            f = bm.faces.new((c0, ring_verts[0][sn], ring_verts[0][s]))
            for loop in f.loops:
                loop[uv_layer].uv = (0.5, 0.0)
    if cap_end:
        c1 = bm.verts.new(rings[-1][0])
        for s in range(segs):
            sn = (s + 1) % segs
            f = bm.faces.new((c1, ring_verts[-1][s], ring_verts[-1][sn]))
            for loop in f.loops:
                loop[uv_layer].uv = (0.5, uv_scale[1])
    return bm


def _frame_from_tangent(tangent, hint_up=Vector((0.0, 0.0, 1.0))):
    t = tangent.normalized()
    if abs(t.dot(hint_up)) > 0.94:
        hint_up = Vector((1.0, 0.0, 0.0))
    right = t.cross(hint_up).normalized()
    up = right.cross(t).normalized()
    return right, up


def _loft_along_points(points, radii_xy, segs=12, fold_amps=None, hint_up=Vector((0.0, 0.0, 1.0)), uv_scale=(1.5, 2.0)):
    rings = []
    n = len(points)
    for i in range(n):
        if i == 0:
            tan = points[1] - points[0]
        elif i == n - 1:
            tan = points[-1] - points[-2]
        else:
            tan = (points[i + 1] - points[i - 1])
        r_vec, u_vec = _frame_from_tangent(tan, hint_up)
        rx, ry = radii_xy[i]
        fa = fold_amps[i] if fold_amps is not None else 0.0
        rings.append((points[i], r_vec, u_vec, rx, ry, fa, i * 1.15))
    return _make_loft_bm(rings, segs, True, True, uv_scale)


def _mirror_points_x(pts, mirror):
    if not mirror:
        return [Vector(p) for p in pts]
    return [Vector((-p[0], p[1], p[2])) for p in pts]


def _make_box_bm(center, size, rot_euler=(0.0, 0.0, 0.0), bevel=0.0):
    bm = bmesh.new()
    bmesh.ops.create_cube(bm, size=1.0)
    bmesh.ops.scale(bm, vec=Vector(size), verts=bm.verts)
    if bevel > 0.0:
        bmesh.ops.bevel(
            bm,
            geom=list(bm.edges),
            offset=bevel,
            segments=2,
            affect="EDGES",
            clamp_overlap=True,
        )
    rot_m = Euler(rot_euler, "XYZ").to_matrix().to_4x4()
    trans_m = Matrix.Translation(Vector(center))
    bmesh.ops.transform(bm, matrix=trans_m @ rot_m, verts=bm.verts)
    uv_layer = bm.loops.layers.uv.new("UVMap")
    for f in bm.faces:
        for loop in f.loops:
            co = loop.vert.co
            loop[uv_layer].uv = (co.x * 4.0 + co.y * 4.0, co.z * 4.0 + co.y * 2.0)
    return bm


def _make_cylinder_bm(center, radius, height, segs=16, rot_euler=(0.0, 0.0, 0.0), top_radius=None):
    bm = bmesh.new()
    r2 = radius if top_radius is None else top_radius
    bmesh.ops.create_cone(
        bm,
        cap_ends=True,
        cap_tris=False,
        segments=segs,
        radius1=radius,
        radius2=r2,
        depth=height,
    )
    rot_m = Euler(rot_euler, "XYZ").to_matrix().to_4x4()
    trans_m = Matrix.Translation(Vector(center))
    bmesh.ops.transform(bm, matrix=trans_m @ rot_m, verts=bm.verts)
    uv_layer = bm.loops.layers.uv.new("UVMap")
    for f in bm.faces:
        for loop in f.loops:
            co = loop.vert.co
            loop[uv_layer].uv = (math.atan2(co.y, co.x) / math.pi, co.z * 3.0)
    return bm


# ---------------------------------------------------------------------------
# Part 1: Anatomical Tactical First-Person Arms
# ---------------------------------------------------------------------------
def build_single_arm(root, side_name, mirror, mats):
    """Build one sculpted anatomical tactical arm in Blender space (+Y forward, +Z up).

    Local origin (0, 0, 0) is the exact INNER PALM CRADLE CONTACT POINT.
    In Blender space for the LEFT arm (mirror=False):
      - All hand/palm/finger geometry lies at x <= -0.005 or z <= -0.005,
        so a drone centered at x >= 0, z >= 0 rests cleanly in the cupped hand.
      - Forearm extends backward/left/downward along -Y, -X, -Z.
    In Godot space (after export_yup=True):
      - Blender (x, y, z) -> Godot (x, z, -y).
      - So forearm extends toward +Z (rear), -X (left), -Y (down).
    """
    arm_root = make_empty(side_name, (0.0, 0.0, 0.0), root)
    sx = -1.0 if mirror else 1.0  # flips X coordinates for right arm
    prefix = "R" if mirror else "L"

    # Anchor empties used for verification/rig inspection
    make_empty("PalmAnchor", (0.0, 0.0, 0.0), arm_root)

    # ---- 1. Anatomical Forearm in Multicam Combat Shirt -------------------
    # Extended rearward to -0.68 so sleeves never detach from bottom screen edge when reaching.
    forearm_pts = _mirror_points_x([
        (-0.018, -0.072, -0.018),  # wrist joint inside cuff
        (-0.026, -0.105, -0.024),  # cuff lip edge
        (-0.044, -0.180, -0.046),  # lower forearm
        (-0.068, -0.270, -0.076),  # mid forearm (flexor muscle belly)
        (-0.094, -0.370, -0.112),  # upper forearm widest
        (-0.124, -0.490, -0.156),  # elbow bend
        (-0.156, -0.600, -0.204),  # upper sleeve
        (-0.182, -0.685, -0.242),  # sleeve tail safely behind near-clip edge
    ], mirror)
    forearm_radii = [
        (0.031, 0.024),
        (0.036, 0.028),
        (0.044, 0.037),
        (0.052, 0.044),
        (0.058, 0.050),
        (0.063, 0.056),
        (0.068, 0.060),
        (0.072, 0.064),
    ]
    forearm_folds = [0.02, 0.05, 0.08, 0.06, 0.09, 0.07, 0.05, 0.04]
    bm_sleeve = _loft_along_points(
        forearm_pts, forearm_radii, segs=16, fold_amps=forearm_folds,
        hint_up=Vector((0.0, 0.0, 1.0)), uv_scale=(2.2, 2.6)
    )
    _create_mesh_object(f"{prefix}_ForearmSleeve", bm_sleeve, mats["multicam"], arm_root, smooth=True)
    make_empty("ForearmRear", forearm_pts[-1], arm_root)

    # Rolled fabric elbow fold & cuff collar for crisp silhouette
    cuff_pts = _mirror_points_x([
        (-0.022, -0.086, -0.021),
        (-0.029, -0.116, -0.028),
        (-0.034, -0.132, -0.032),
    ], mirror)
    cuff_radii = [(0.035, 0.028), (0.041, 0.033), (0.039, 0.032)]
    bm_cuff = _loft_along_points(
        cuff_pts, cuff_radii, segs=16, fold_amps=[0.04, 0.06, 0.03],
        uv_scale=(2.0, 0.6)
    )
    _create_mesh_object(f"{prefix}_WristCuff", bm_cuff, mats["cuff_olive"], arm_root, smooth=True)

    # Wrist Velcro Strap Tab
    strap_center = Vector((-0.025 * sx, -0.104, -0.001))
    bm_strap = _make_box_bm(
        strap_center, (0.044, 0.024, 0.011),
        rot_euler=(0.22, -0.18 * sx, 0.25 * sx), bevel=0.0025
    )
    _create_mesh_object(f"{prefix}_VelcroTab", bm_strap, mats["strap_dark"], arm_root, smooth=True)

    # Wrist Detail: Tactical Matte-Black Watch (Left) / Paracord Bracelet (Right)
    if not mirror:
        watch_c = Vector((-0.026, -0.112, -0.021))
        bm_band = _make_cylinder_bm(watch_c, 0.035, 0.016, segs=18, rot_euler=(math.pi * 0.5 - 0.22, 0.0, 0.24))
        _create_mesh_object("L_WatchBand", bm_band, mats["strap_dark"], arm_root, smooth=True)
        bezel_c = Vector((-0.025, -0.110, 0.008))
        bm_bezel = _make_cylinder_bm(bezel_c, 0.016, 0.008, segs=16, rot_euler=(0.18, 0.14, 0.0))
        _create_mesh_object("L_WatchBezel", bm_bezel, mats["polymer_dark"], arm_root, smooth=True)
        face_c = Vector((-0.024, -0.110, 0.012))
        bm_face = _make_cylinder_bm(face_c, 0.0125, 0.002, segs=16, rot_euler=(0.18, 0.14, 0.0))
        _create_mesh_object("L_WatchGlass", bm_face, mats["watch_screen"], arm_root, smooth=False)
    else:
        para_c = Vector((0.026, -0.110, -0.024))
        bm_para = _make_cylinder_bm(para_c, 0.037, 0.016, segs=16, rot_euler=(math.pi * 0.5 - 0.16, 0.0, -0.24))
        _create_mesh_object("R_ParacordStrap", bm_para, mats["coyote_suede"], arm_root, smooth=True)

    # ---- 2. Tactical Glove Wrist Collar & Sculpted Metacarpal Palm --------
    # Notice: palm sits cupped under/outside (0, 0, 0) so the inner-top cradle plane is clean.
    # For left arm (mirror=False): palm outer back is at negative X (-0.012..-0.044)
    # and heel sits slightly below Z=0 (-0.006..-0.048).
    wrist_g_pts = _mirror_points_x([
        (-0.016, -0.088, -0.020),
        (-0.015, -0.062, -0.019),
        (-0.018, -0.034, -0.019),
    ], mirror)
    wrist_g_rad = [(0.028, 0.022), (0.030, 0.023), (0.034, 0.024)]
    bm_gwrist = _loft_along_points(wrist_g_pts, wrist_g_rad, segs=14, fold_amps=[0.03, 0.02, 0.02])
    _create_mesh_object(f"{prefix}_GloveWrist", bm_gwrist, mats["glove_fabric"], arm_root, smooth=True)

    # Main cupped palm body (sculpted cross-section with thenar thumb pad & dorsal ridge)
    palm_pts = _mirror_points_x([
        (-0.022, -0.046, -0.022),  # heel of hand
        (-0.024, -0.020, -0.024),  # mid palm (cupped under drone)
        (-0.020, +0.008, -0.025),  # distal palm widening toward fingers
        (-0.014, +0.032, -0.024),  # metacarpal knuckle bar
        (-0.008, +0.046, -0.022),  # finger web ridge
    ], mirror)
    # rx is thickness left-right/tilted, ry is vertical thickness (flatter anatomical palm)
    palm_rad = [
        (0.024, 0.021),
        (0.033, 0.020),
        (0.039, 0.019),
        (0.038, 0.017),
        (0.031, 0.013),
    ]
    bm_palm = _loft_along_points(
        palm_pts, palm_rad, segs=16,
        fold_amps=[0.03, 0.04, 0.03, 0.02, 0.02],
        hint_up=Vector((0.0, 0.0, 1.0)), uv_scale=(1.5, 1.5)
    )
    # Cup inner-top vertices gently so cradle surface at z >= -0.003 stays clear
    for v in bm_palm.verts:
        if v.co.z > -0.006:
            v.co.z = -0.006 + (v.co.z + 0.006) * 0.25
    _create_mesh_object(f"{prefix}_GlovePalm", bm_palm, mats["glove_fabric"], arm_root, smooth=True)

    # Reinforced synthetic suede palm grip pad (facing UP into drone bottom edge)
    pad_pts = _mirror_points_x([
        (-0.014, -0.026, -0.009),
        (-0.012, +0.002, -0.009),
        (-0.008, +0.028, -0.009),
    ], mirror)
    pad_rad = [(0.021, 0.0055), (0.028, 0.0055), (0.025, 0.0050)]
    bm_pad = _loft_along_points(pad_pts, pad_rad, segs=10, fold_amps=[0.02, 0.02, 0.02])
    _create_mesh_object(f"{prefix}_PalmGripPad", bm_pad, mats["coyote_suede"], arm_root, smooth=True)

    # Molded tactical polymer knuckle guard across outer-back MCP ridge
    knuckle_c = Vector((-0.032 * sx, 0.020, -0.028))
    bm_kguard = _make_box_bm(
        knuckle_c, (0.016, 0.048, 0.036),
        rot_euler=(0.14, 0.42 * sx, -0.18 * sx), bevel=0.0055
    )
    _create_mesh_object(f"{prefix}_KnuckleGuard", bm_kguard, mats["knuckle_polymer"], arm_root, smooth=True)

    # Outer dorsal backplate ribs (adds realism when visible from slight angles)
    for idx_r, dy in enumerate((-0.006, 0.010, 0.026)):
        rib_c = Vector((-0.040 * sx, dy, -0.027))
        bm_rib = _make_box_bm(
            rib_c, (0.009, 0.009, 0.024 - idx_r * 0.002),
            rot_euler=(0.12, 0.45 * sx, -0.15 * sx), bevel=0.0022
        )
        _create_mesh_object(f"{prefix}_DorsalRib_{idx_r}", bm_rib, mats["strap_dark"], arm_root, smooth=True)

    # ---- 3. Five Distinct Articulated Fingers (3 Phalanges each) ----------
    # Thumb stays compact along the outer side rail steadying the chassis without entering rotor planes.
    thumb_pts = _mirror_points_x([
        (-0.028, -0.015, -0.016),  # CMC base / thenar
        (-0.023, +0.008, -0.005),  # MCP knuckle
        (-0.019, +0.028, +0.004),  # IP joint
        (-0.016, +0.044, +0.010),  # rounded thumb tip steadying frame side
    ], mirror)
    thumb_rad = [(0.0130, 0.0112), (0.0114, 0.0100), (0.0098, 0.0088), (0.0078, 0.0068)]
    bm_thumb = _loft_along_points(thumb_pts, thumb_rad, segs=10, fold_amps=[0.04, 0.07, 0.06, 0.02])
    _create_mesh_object(f"{prefix}_Thumb", bm_thumb, mats["glove_fabric"], arm_root, smooth=True)

    # Thumb suede pad
    tpad_pts = _mirror_points_x([
        (-0.017, +0.012, -0.004),
        (-0.013, +0.030, +0.004),
        (-0.011, +0.042, +0.009),
    ], mirror)
    bm_tpad = _loft_along_points(
        tpad_pts, [(0.0062, 0.0040), (0.0058, 0.0038), (0.0046, 0.0032)], segs=8
    )
    _create_mesh_object(f"{prefix}_ThumbPad", bm_tpad, mats["coyote_suede"], arm_root, smooth=True)

    # Four fingers curled compactly & medially UNDER the drone belly (z <= -0.011, y <= +0.056).
    finger_specs = [
        ("Index", [
            (-0.010, +0.028, -0.020),
            (+0.014, +0.042, -0.017),
            (+0.036, +0.050, -0.013),
            (+0.052, +0.054, -0.011),
        ], [(0.0098, 0.0090), (0.0088, 0.0082), (0.0076, 0.0070), (0.0062, 0.0058)]),
        ("Middle", [
            (-0.012, +0.022, -0.024),
            (+0.016, +0.038, -0.021),
            (+0.042, +0.048, -0.016),
            (+0.060, +0.056, -0.012),
        ], [(0.0102, 0.0094), (0.0092, 0.0085), (0.0080, 0.0074), (0.0065, 0.0060)]),
        ("Ring", [
            (-0.014, +0.016, -0.026),
            (+0.012, +0.030, -0.023),
            (+0.036, +0.038, -0.018),
            (+0.052, +0.043, -0.014),
        ], [(0.0095, 0.0088), (0.0085, 0.0079), (0.0074, 0.0069), (0.0060, 0.0056)]),
        ("Pinky", [
            (-0.016, +0.009, -0.026),
            (+0.006, +0.020, -0.024),
            (+0.025, +0.025, -0.020),
            (+0.038, +0.028, -0.017),
        ], [(0.0084, 0.0078), (0.0075, 0.0069), (0.0066, 0.0060), (0.0053, 0.0048)]),
    ]
    for fname, raw_pts, rads in finger_specs:
        pts = _mirror_points_x(raw_pts, mirror)
        bm_f = _loft_along_points(pts, rads, segs=10, fold_amps=[0.04, 0.08, 0.07, 0.02])
        _create_mesh_object(f"{prefix}_{fname}", bm_f, mats["glove_fabric"], arm_root, smooth=True)
        # Polymer knuckle bumper on proximal joint
        bm_kn = _make_box_bm(
            pts[1] + Vector((-0.002 * sx, -0.003, -0.007)),
            (0.011, 0.011, 0.006),
            rot_euler=(0.15, 0.0, 0.35 * sx), bevel=0.0018
        )
        _create_mesh_object(f"{prefix}_{fname}_Knuckle", bm_kn, mats["knuckle_polymer"], arm_root, smooth=True)
        # Fingertip suede tactile pad
        bm_tip = _make_box_bm(
            pts[3] + Vector((0.0, 0.0, 0.0025)),
            (0.009, 0.011, 0.0045),
            rot_euler=(0.22, 0.0, 0.32 * sx), bevel=0.0015
        )
        _create_mesh_object(f"{prefix}_{fname}_Pad", bm_tip, mats["coyote_suede"], arm_root, smooth=True)

    return arm_root


def build_arms_glb():
    clear_scene()
    tex_multicam = generate_multicam_texture("Tex_Multicam_512", 512, seed=42)
    tex_glove = generate_weave_texture("Tex_GloveWeave_256", 256, base_col=(0.13, 0.14, 0.115), seed=9)
    tex_suede = generate_weave_texture("Tex_CoyoteSuede_256", 256, base_col=(0.31, 0.25, 0.17), seed=19)
    tex_norm = generate_fabric_normal("Tex_FabricNormal_256", 256, strength=0.45)

    mats = {
        "multicam": make_pbr_material("Mat_TacticalMulticam", (0.20, 0.21, 0.14), roughness=0.84, image=tex_multicam, normal_image=tex_norm),
        "cuff_olive": make_pbr_material("Mat_CuffOlive", (0.14, 0.16, 0.11), roughness=0.84, normal_image=tex_norm),
        "glove_fabric": make_pbr_material("Mat_GloveOlive", (0.13, 0.14, 0.11), roughness=0.80, image=tex_glove, normal_image=tex_norm),
        "coyote_suede": make_pbr_material("Mat_GloveSuede", (0.26, 0.21, 0.14), roughness=0.83, image=tex_suede, normal_image=tex_norm),
        "strap_dark": make_pbr_material("Mat_StrapDark", (0.08, 0.085, 0.075), roughness=0.80),
        "knuckle_polymer": make_pbr_material("Mat_KnucklePolymer", (0.065, 0.07, 0.065), metallic=0.14, roughness=0.76),
        "polymer_dark": make_pbr_material("Mat_WatchPolymer", (0.05, 0.055, 0.055), metallic=0.20, roughness=0.75),
        "watch_screen": make_pbr_material("Mat_WatchGlass", (0.025, 0.035, 0.03), metallic=0.15, roughness=0.45, emission=(0.06, 0.18, 0.10), emission_strength=0.12),
    }

    root = make_empty("OperatorArmsRoot", (0.0, 0.0, 0.0))
    build_single_arm(root, "LeftArm", False, mats)
    build_single_arm(root, "RightArm", True, mats)

    bpy.ops.object.select_all(action="DESELECT")
    bpy.ops.export_scene.gltf(
        filepath=ARMS_GLB,
        export_format="GLB",
        use_selection=False,
        export_apply=True,
        export_yup=True,
        export_cameras=False,
        export_lights=False,
        export_materials="EXPORT",
    )
    print(f"[build_operator_assets] Exported {ARMS_GLB}")


# ---------------------------------------------------------------------------
# Part 2: Operator Ground Station Relay Pack (left at spawn after takeoff)
# ---------------------------------------------------------------------------
def build_relay_pack_glb():
    clear_scene()
    tex_cordura = generate_multicam_texture("Tex_PackCordura_512", 512, seed=99)
    tex_norm = generate_fabric_normal("Tex_PackNormal_256", 256, strength=0.50)

    mats = {
        "cordura": make_pbr_material("Mat_PackCordura", (0.28, 0.27, 0.19), roughness=0.84, image=tex_cordura, normal_image=tex_norm),
        "olive": make_pbr_material("Mat_PackOlive", (0.19, 0.22, 0.15), roughness=0.82, normal_image=tex_norm),
        "coyote": make_pbr_material("Mat_PackCoyote", (0.34, 0.28, 0.19), roughness=0.83, normal_image=tex_norm),
        "case": make_pbr_material("Mat_PelicanCase", (0.10, 0.105, 0.10), metallic=0.10, roughness=0.72),
        "metal": make_pbr_material("Mat_TripodMetal", (0.16, 0.17, 0.16), metallic=0.75, roughness=0.45),
        "patch": make_pbr_material("Mat_PatchAntenna", (0.18, 0.20, 0.17), metallic=0.15, roughness=0.68),
        "led": make_pbr_material("Mat_StatusLED", (0.22, 0.90, 0.42), roughness=0.35, emission=(0.18, 0.95, 0.40), emission_strength=2.2),
    }

    root = make_empty("OperatorRelayPackRoot", (0.0, 0.0, 0.0))

    # Main assault backpack resting flush at Z=0 (Godot Y=0)
    bm_body = _make_box_bm((0.0, 0.0, 0.255), (0.34, 0.21, 0.51), rot_euler=(-0.10, 0.0, 0.0), bevel=0.032)
    _create_mesh_object("PackMainBody", bm_body, mats["cordura"], root, smooth=True)

    # Front MOLLE admin pouch
    bm_pouch = _make_box_bm((0.0, 0.125, 0.195), (0.25, 0.085, 0.25), rot_euler=(-0.10, 0.0, 0.0), bevel=0.018)
    _create_mesh_object("PackFrontPouch", bm_pouch, mats["olive"], root, smooth=True)

    # Upper utility pouch
    bm_upouch = _make_box_bm((0.0, 0.108, 0.39), (0.21, 0.065, 0.12), rot_euler=(-0.10, 0.0, 0.0), bevel=0.014)
    _create_mesh_object("PackTopPouch", bm_upouch, mats["coyote"], root, smooth=True)

    # MOLLE webbing straps
    for z_pos in (0.14, 0.20, 0.26):
        bm_web = _make_box_bm((0.0, 0.168, z_pos), (0.22, 0.012, 0.022), rot_euler=(-0.10, 0.0, 0.0), bevel=0.002)
        _create_mesh_object(f"PackMolle_{int(z_pos * 100)}", bm_web, mats["coyote"], root, smooth=False)

    # Side radio pouch (left side)
    bm_radio = _make_box_bm((-0.205, 0.02, 0.22), (0.085, 0.11, 0.21), bevel=0.012)
    _create_mesh_object("PackSideRadio", bm_radio, mats["olive"], root, smooth=True)

    # Top grab handle
    bm_handle = _make_box_bm((0.0, -0.02, 0.525), (0.14, 0.026, 0.028), bevel=0.006)
    _create_mesh_object("PackHandle", bm_handle, mats["coyote"], root, smooth=True)

    # Ground control rugged case lying beside the backpack (flush at Z=0)
    bm_case = _make_box_bm((0.36, 0.06, 0.055), (0.34, 0.24, 0.11), rot_euler=(0.0, 0.0, -0.26), bevel=0.012)
    _create_mesh_object("GroundCase", bm_case, mats["case"], root, smooth=True)
    bm_clatch = _make_box_bm((0.32, 0.18, 0.06), (0.06, 0.018, 0.03), rot_euler=(0.0, 0.0, -0.26), bevel=0.003)
    _create_mesh_object("GroundCaseLatch", bm_clatch, mats["metal"], root, smooth=False)

    # Foldable relay tripod mast (slightly behind/right of pack, feet flush at Z=0)
    tx, ty = -0.34, -0.10
    hub_z = 0.28
    for i in range(3):
        ang = i * (2.0 * math.pi / 3.0) + 0.4
        foot = Vector((tx + math.cos(ang) * 0.26, ty + math.sin(ang) * 0.26, 0.0))
        hub = Vector((tx, ty, hub_z))
        bm_leg = _loft_along_points([foot, hub], [(0.013, 0.013), (0.012, 0.012)], segs=8)
        _create_mesh_object(f"TripodLeg_{i}", bm_leg, mats["metal"], root, smooth=True)

    # Vertical telescoping mast up to 1.08 m
    bm_mast = _make_cylinder_bm((tx, ty, 0.66), 0.012, 0.84, segs=12, top_radius=0.009)
    _create_mesh_object("RelayMast", bm_mast, mats["metal"], root, smooth=True)

    # Crossbar & transceiver box
    bm_cross = _make_box_bm((tx, ty, 0.99), (0.28, 0.024, 0.024), bevel=0.003)
    _create_mesh_object("RelayCrossbar", bm_cross, mats["metal"], root, smooth=False)
    bm_tx = _make_box_bm((tx, ty, 0.95), (0.11, 0.07, 0.09), bevel=0.007)
    _create_mesh_object("RelayTransceiver", bm_tx, mats["case"], root, smooth=True)

    # Directional patch antenna facing +Y (Godot -Z toward mission area)
    bm_patch = _make_box_bm((tx - 0.11, ty + 0.03, 1.05), (0.13, 0.022, 0.13), rot_euler=(-0.10, 0.0, 0.0), bevel=0.006)
    _create_mesh_object("PatchAntenna", bm_patch, mats["patch"], root, smooth=True)

    # Omnidirectional VTX whip antenna
    bm_whip = _make_cylinder_bm((tx + 0.12, ty, 1.12), 0.005, 0.28, segs=10, top_radius=0.0035)
    _create_mesh_object("WhipAntenna", bm_whip, mats["metal"], root, smooth=True)
    bm_loli = _make_cylinder_bm((tx + 0.12, ty, 1.26), 0.018, 0.024, segs=12)
    _create_mesh_object("VtxCloverleaf", bm_loli, mats["coyote"], root, smooth=True)

    # Small green status LED on transceiver
    bm_led = _make_cylinder_bm((tx + 0.025, ty + 0.036, 0.96), 0.006, 0.005, segs=8, rot_euler=(math.pi * 0.5, 0.0, 0.0))
    _create_mesh_object("RelayStatusLED", bm_led, mats["led"], root, smooth=False)

    bpy.ops.object.select_all(action="DESELECT")
    bpy.ops.export_scene.gltf(
        filepath=PACK_GLB,
        export_format="GLB",
        use_selection=False,
        export_apply=True,
        export_yup=True,
        export_cameras=False,
        export_lights=False,
        export_materials="EXPORT",
    )
    print(f"[build_operator_assets] Exported {PACK_GLB}")


def main():
    build_arms_glb()
    build_relay_pack_glb()


if __name__ == "__main__":
    main()
