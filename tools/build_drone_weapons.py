"""Build 3 compact low-poly PBR drone weapon pods (Blender 5.2 safe).

Run inside Blender:  blender -b -P tools/build_drone_weapons.py

Coordinates (Blender Z-up, export_yup=True): +X right, +Y forward (-Z Godot),
+Z up. Top Picatinny rail is flush at Z = 0, pod hangs down to about Z = -0.070.
"""
import bpy
import bmesh
import json
import math
import os
import shutil
import struct
import tempfile
import zlib

import numpy as np
from mathutils import Matrix, Vector

OUT_DIR = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", "Assets", "weapons"))
os.makedirs(OUT_DIR, exist_ok=True)

TEX_SIZE = 512
UV_TILE_M = 0.08
SMOOTH_ANGLE = math.radians(36.0)

_TMP_DIR = None
_TMP_PNGS = []


# ---------------------------------------------------------------------------
# Pure-Python PNG encoder & Blender 5.2 safe pack
# ---------------------------------------------------------------------------
def _png_chunk(tag: bytes, payload: bytes) -> bytes:
    return (
        struct.pack(">I", len(payload))
        + tag
        + payload
        + struct.pack(">I", zlib.crc32(tag + payload) & 0xFFFFFFFF)
    )


def _write_png_rgba(path: str, rgba: np.ndarray) -> None:
    h, w, c = rgba.shape
    assert c == 4
    arr = np.ascontiguousarray(rgba, dtype=np.uint8)
    raw = b"".join(b"\x00" + arr[y].tobytes() for y in range(h))
    ihdr = struct.pack(">IIBBBBB", w, h, 8, 6, 0, 0, 0)
    png = (
        b"\x89PNG\r\n\x1a\n"
        + _png_chunk(b"IHDR", ihdr)
        + _png_chunk(b"IDAT", zlib.compress(raw, 6))
        + _png_chunk(b"IEND", b"")
    )
    with open(path, "wb") as f:
        f.write(png)


def make_packed_image(name: str, rgba: np.ndarray, colorspace: str = "sRGB"):
    global _TMP_DIR
    if _TMP_DIR is None:
        _TMP_DIR = tempfile.mkdtemp(prefix="blender_weapons_")
    tmp_path = os.path.join(_TMP_DIR, f"{name}.png")
    _write_png_rgba(tmp_path, rgba)
    _TMP_PNGS.append(tmp_path)
    img = bpy.data.images.load(tmp_path, check_existing=False)
    img.name = name
    img.colorspace_settings.name = colorspace
    img.pack()
    return img


def cleanup_temp_pngs():
    global _TMP_DIR
    while _TMP_PNGS:
        p = _TMP_PNGS.pop()
        try:
            if os.path.exists(p):
                os.remove(p)
        except OSError:
            pass
    if _TMP_DIR is not None:
        shutil.rmtree(_TMP_DIR, ignore_errors=True)
        _TMP_DIR = None


# ---------------------------------------------------------------------------
# Procedural PBR texture sets
# ---------------------------------------------------------------------------
def _noise(size, rng, beta=2.0, aniso=1.0):
    """Tileable 1/f^beta noise in 0..1; aniso > 1 stretches features along X."""
    white = rng.standard_normal((size, size))
    fx = np.fft.fftfreq(size)[None, :]
    fy = np.fft.fftfreq(size)[:, None]
    f = np.sqrt((fx / aniso) ** 2 + fy ** 2)
    f[0, 0] = 1.0
    spec = np.fft.fft2(white) / (f ** (beta * 0.5))
    spec[0, 0] = 0.0
    n = np.real(np.fft.ifft2(spec))
    n -= n.min()
    n /= max(float(n.max()), 1e-8)
    return n


def height_to_normal(height: np.ndarray, strength: float = 2.0) -> np.ndarray:
    gx = np.roll(height, -1, axis=1) - np.roll(height, 1, axis=1)
    gy = np.roll(height, -1, axis=0) - np.roll(height, 1, axis=0)
    nx = -gx * strength
    ny = -gy * strength
    nz = np.ones_like(height)
    inv = 1.0 / np.sqrt(nx * nx + ny * ny + nz * nz + 1e-8)
    out = np.empty((height.shape[0], height.shape[1], 4), dtype=np.uint8)
    out[:, :, 0] = np.clip((nx * inv * 0.5 + 0.5) * 255.0, 0, 255).astype(np.uint8)
    out[:, :, 1] = np.clip((ny * inv * 0.5 + 0.5) * 255.0, 0, 255).astype(np.uint8)
    out[:, :, 2] = np.clip((nz * inv * 0.5 + 0.5) * 255.0, 0, 255).astype(np.uint8)
    out[:, :, 3] = 255
    return out


def pack_orm(ao, rgh, met) -> np.ndarray:
    """R=AO, G=Roughness, B=Metallic."""
    out = np.empty((rgh.shape[0], rgh.shape[1], 4), dtype=np.uint8)
    out[:, :, 0] = np.clip(ao * 255.0, 0, 255).astype(np.uint8)
    out[:, :, 1] = np.clip(rgh * 255.0, 0, 255).astype(np.uint8)
    out[:, :, 2] = np.clip(met * 255.0, 0, 255).astype(np.uint8)
    out[:, :, 3] = 255
    return out


# base: albedo; wear: edge-wear / chipped colour; wear_metal: metallic boost where worn
PBR_SPECS = {
    "steel": dict(base=(0.15, 0.16, 0.18), wear=(0.46, 0.47, 0.50), wear_amt=0.30, wear_metal=0.05,
                  metal=0.85, rough=0.39, rough_var=0.05, pattern="brushed", nstr=1.6, seed=11),
    "polymer": dict(base=(0.085, 0.09, 0.095), wear=(0.17, 0.17, 0.18), wear_amt=0.12, wear_metal=0.0,
                    metal=0.04, rough=0.73, rough_var=0.05, pattern="knurl", nstr=2.4, seed=23),
    "olive": dict(base=(0.30, 0.33, 0.20), wear=(0.20, 0.21, 0.22), wear_amt=0.22, wear_metal=0.60,
                  metal=0.12, rough=0.60, rough_var=0.05, pattern="mottle", nstr=1.2, seed=37),
    "brass": dict(base=(0.80, 0.60, 0.26), wear=(0.90, 0.74, 0.40), wear_amt=0.20, wear_metal=0.0,
                  metal=0.92, rough=0.30, rough_var=0.04, pattern="brushed", nstr=1.0, seed=41),
    "tan": dict(base=(0.63, 0.53, 0.38), wear=(0.70, 0.70, 0.68), wear_amt=0.18, wear_metal=0.30,
                metal=0.55, rough=0.42, rough_var=0.04, pattern="mottle", nstr=0.9, seed=53),
    "red_shell": dict(base=(0.60, 0.07, 0.06), wear=(0.40, 0.06, 0.05), wear_amt=0.10, wear_metal=0.0,
                      metal=0.04, rough=0.48, rough_var=0.03, pattern="ribs", nstr=1.4, seed=67),
    "glass": dict(base=(0.015, 0.11, 0.15), wear=(0.04, 0.20, 0.26), wear_amt=0.10, wear_metal=0.0,
                  metal=0.15, rough=0.08, rough_var=0.01, pattern="lens", nstr=0.3, seed=79),
}

_PBR_CACHE = {}


def gen_pbr(kind: str, size: int = TEX_SIZE):
    if kind in _PBR_CACHE:
        return _PBR_CACHE[kind]
    s = PBR_SPECS[kind]
    rng = np.random.default_rng(s["seed"])
    n_big = _noise(size, rng, beta=2.0)
    n_fine = _noise(size, rng, beta=0.5)
    n_wear = _noise(size, rng, beta=1.2)
    yy, xx = np.mgrid[0:size, 0:size].astype(np.float32)
    two_pi = 2.0 * math.pi

    pattern = s["pattern"]
    if pattern == "brushed":
        streak = _noise(size, rng, beta=1.0, aniso=24.0)
        height = streak * 0.6 + n_fine * 0.12
        grain = streak
    elif pattern == "knurl":
        dots = np.sin(xx * two_pi * 48.0 / size) * np.sin(yy * two_pi * 48.0 / size)
        height = np.clip(dots, 0.0, 1.0) * 0.7 + n_fine * 0.25
        grain = n_fine
    elif pattern == "ribs":
        height = 0.5 + 0.5 * np.sin(xx * two_pi * 24.0 / size) + n_fine * 0.05
        grain = n_fine
    elif pattern == "lens":
        height = n_fine * 0.03
        grain = n_big
    else:
        height = n_big * 0.5 + n_fine * 0.25
        grain = n_big

    base = np.array(s["base"], dtype=np.float32)
    wear_c = np.array(s["wear"], dtype=np.float32)
    wear = np.clip((n_wear - (1.0 - s["wear_amt"])) * 8.0, 0.0, 1.0)

    shade = 0.82 + 0.36 * grain
    alb = base[None, None, :] * shade[:, :, None]
    if pattern == "lens":
        alb = alb * (0.6 + 0.8 * (yy / size))[:, :, None]
    alb = alb * (1.0 - wear[:, :, None]) + wear_c[None, None, :] * wear[:, :, None]
    albedo = np.empty((size, size, 4), dtype=np.uint8)
    albedo[:, :, :3] = np.clip(alb * 255.0, 0, 255).astype(np.uint8)
    albedo[:, :, 3] = 255

    rgh = s["rough"] + (n_fine - 0.5) * 2.0 * s["rough_var"] - wear * 0.06
    met = s["metal"] + wear * s["wear_metal"] + (n_fine - 0.5) * 0.04
    ao = 0.82 + 0.18 * n_big
    orm = pack_orm(ao, np.clip(rgh, 0.04, 1.0), np.clip(met, 0.0, 1.0))
    nrm = height_to_normal(height.astype(np.float32), s["nstr"])
    _PBR_CACHE[kind] = (albedo, orm, nrm)
    return _PBR_CACHE[kind]


def make_pbr_material(kind: str):
    s = PBR_SPECS[kind]
    alb, orm, nrm = gen_pbr(kind)
    alb_img = make_packed_image(f"{kind}_albedo", alb, "sRGB")
    orm_img = make_packed_image(f"{kind}_orm", orm, "Non-Color")
    nrm_img = make_packed_image(f"{kind}_normal", nrm, "Non-Color")

    mat = bpy.data.materials.new(name=f"wp_{kind}")
    mat.use_nodes = True
    nt = mat.node_tree
    nt.nodes.clear()
    out = nt.nodes.new("ShaderNodeOutputMaterial")
    bsdf = nt.nodes.new("ShaderNodeBsdfPrincipled")
    nt.links.new(bsdf.outputs["BSDF"], out.inputs["Surface"])
    bsdf.inputs["Base Color"].default_value = (s["base"][0], s["base"][1], s["base"][2], 1.0)
    bsdf.inputs["Metallic"].default_value = float(s["metal"])
    bsdf.inputs["Roughness"].default_value = float(s["rough"])

    tex = nt.nodes.new("ShaderNodeTexImage")
    tex.image = alb_img
    nt.links.new(tex.outputs["Color"], bsdf.inputs["Base Color"])

    otex = nt.nodes.new("ShaderNodeTexImage")
    otex.image = orm_img
    sep = nt.nodes.new("ShaderNodeSeparateColor")
    sep.mode = "RGB"
    nt.links.new(otex.outputs["Color"], sep.inputs["Color"])
    nt.links.new(sep.outputs["Green"], bsdf.inputs["Roughness"])
    nt.links.new(sep.outputs["Blue"], bsdf.inputs["Metallic"])

    ntex = nt.nodes.new("ShaderNodeTexImage")
    ntex.image = nrm_img
    nmap = nt.nodes.new("ShaderNodeNormalMap")
    nmap.inputs["Strength"].default_value = 0.9
    nt.links.new(ntex.outputs["Color"], nmap.inputs["Color"])
    nt.links.new(nmap.outputs["Normal"], bsdf.inputs["Normal"])
    return mat


# ---------------------------------------------------------------------------
# Geometry helpers (one bmesh per material; UV box-projected + smooth at finalize)
# ---------------------------------------------------------------------------
_BMS = {}


def begin_weapon():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    for bm in _BMS.values():
        bm.free()
    _BMS.clear()


def _bm(mat):
    if mat not in _BMS:
        _BMS[mat] = bmesh.new()
    return _BMS[mat]


def _bevel(bm, verts, width, caps_only=False):
    if width <= 0.0:
        return
    edges = set()
    for v in verts:
        edges.update(v.link_edges)
    if caps_only:
        edges = {e for e in edges if any(len(f.verts) > 4 for f in e.link_faces)}
    if not edges:
        return
    bmesh.ops.bevel(
        bm, geom=list(edges), offset=width, offset_type="OFFSET",
        segments=1, profile=0.5, affect="EDGES", clamp_overlap=True,
    )


def box(mat, size, loc, rot=None, bevel=0.002):
    bm = _bm(mat)
    verts = bmesh.ops.create_cube(bm, size=1.0)["verts"]
    m = Matrix.Translation(loc) @ (rot if rot is not None else Matrix.Identity(4)) @ Matrix.Diagonal((size[0], size[1], size[2], 1.0))
    bmesh.ops.transform(bm, matrix=m, verts=verts)
    _bevel(bm, verts, min(bevel, 0.4 * min(size)))


def _cone(bm, r1, r2, length, matrix, segs):
    try:
        return bmesh.ops.create_cone(
            bm, cap_ends=True, cap_tris=False, segments=segs,
            radius1=r1, radius2=r2, depth=length, matrix=matrix, calc_uvs=False,
        )["verts"]
    except TypeError:
        return bmesh.ops.create_cone(
            bm, cap_ends=True, cap_tris=False, segments=segs,
            diameter1=2.0 * r1, diameter2=2.0 * r2, depth=length, matrix=matrix, calc_uvs=False,
        )["verts"]


def cyl(mat, radius, length, loc, axis="Y", segs=12, r2=None, bevel=0.0008):
    """Cylinder/cone centred at loc; radius at the -axis end, r2 at the +axis end."""
    bm = _bm(mat)
    if axis == "Y":
        rot = Matrix.Rotation(-math.pi * 0.5, 4, "X")
    elif axis == "X":
        rot = Matrix.Rotation(math.pi * 0.5, 4, "Y")
    else:
        rot = Matrix.Identity(4)
    verts = _cone(bm, radius, radius if r2 is None else r2, length, Matrix.Translation(loc) @ rot, segs)
    _bevel(bm, verts, min(bevel, 0.3 * radius), caps_only=True)


def seg(mat, radius, p0, p1, segs=8, r2=None, bevel=0.0005):
    """Cylinder/cone between two points (radius at p0, r2 at p1)."""
    p0, p1 = Vector(p0), Vector(p1)
    d = p1 - p0
    rot = Vector((0.0, 0.0, 1.0)).rotation_difference(d.normalized()).to_matrix().to_4x4()
    bm = _bm(mat)
    verts = _cone(bm, radius, radius if r2 is None else r2, d.length, Matrix.Translation((p0 + p1) * 0.5) @ rot, segs)
    _bevel(bm, verts, min(bevel, 0.3 * radius), caps_only=True)


def ring(mat, r_out, r_in, y0, y1, cx, cz, segs=12):
    """Open annulus tube around the Y axis (hollow muzzle ring)."""
    bm = _bm(mat)

    def circle(r, y):
        return [
            bm.verts.new((cx + r * math.cos(2 * math.pi * i / segs), y, cz + r * math.sin(2 * math.pi * i / segs)))
            for i in range(segs)
        ]

    o0, o1, i1, i0 = circle(r_out, y0), circle(r_out, y1), circle(r_in, y1), circle(r_in, y0)
    faces = []
    for i in range(segs):
        j = (i + 1) % segs
        faces.append(bm.faces.new((o0[i], o0[j], o1[j], o1[i])))
        faces.append(bm.faces.new((o1[i], o1[j], i1[j], i1[i])))
        faces.append(bm.faces.new((i1[i], i1[j], i0[j], i0[i])))
        faces.append(bm.faces.new((i0[i], i0[j], o0[j], o0[i])))
    bmesh.ops.recalc_face_normals(bm, faces=faces)


def _finalize_bm(bm):
    bm.normal_update()
    uv = bm.loops.layers.uv.verify()
    for f in bm.faces:
        n = f.normal
        ax, ay, az = abs(n.x), abs(n.y), abs(n.z)
        for loop in f.loops:
            co = loop.vert.co
            if ax >= ay and ax >= az:
                u, v = co.y, co.z
            elif ay >= az:
                u, v = co.x, co.z
            else:
                u, v = co.x, co.y
            loop[uv].uv = (u / UV_TILE_M, v / UV_TILE_M)
    for e in bm.edges:
        if len(e.link_faces) == 2:
            e.smooth = e.calc_face_angle(0.0) <= SMOOTH_ANGLE
        else:
            e.smooth = True
    for f in bm.faces:
        f.smooth = True


def finalize_objects():
    for kind, bm in _BMS.items():
        _finalize_bm(bm)
        mesh = bpy.data.meshes.new(f"wp_{kind}_mesh")
        bm.to_mesh(mesh)
        bm.free()
        mesh.materials.append(make_pbr_material(kind))
        obj = bpy.data.objects.new(f"wp_{kind}", mesh)
        bpy.context.scene.collection.objects.link(obj)
    _BMS.clear()


def export_glb(filename, muzzle_loc):
    finalize_objects()
    empty = bpy.data.objects.new("MuzzlePoint", None)
    empty.location = Vector(muzzle_loc)
    bpy.context.scene.collection.objects.link(empty)

    path = os.path.join(OUT_DIR, filename)
    bpy.ops.export_scene.gltf(
        filepath=path,
        export_format="GLB",
        use_selection=False,
        export_apply=True,
        export_materials="EXPORT",
        export_normals=True,
        export_yup=True,
    )
    print(f"[BLENDER] Exported {path}")
    return path


# ---------------------------------------------------------------------------
# Shared mount: Picatinny-style top rail (top at z = 0) + dual clamps
# ---------------------------------------------------------------------------
def rail(y0, y1, n, clamps):
    step = (y1 - y0) / n
    for i in range(n):
        box("steel", (0.034, step * 0.70, 0.012), (0.0, y0 + step * (i + 0.5), -0.006), bevel=0.0015)
    box("steel", (0.024, y1 - y0, 0.008), (0.0, (y0 + y1) * 0.5, -0.008), bevel=0.001)
    for cy in clamps:
        box("tan", (0.048, 0.014, 0.020), (0.0, cy, -0.022), bevel=0.0025)
        cyl("steel", 0.0035, 0.054, (0.0, cy, -0.022), axis="X", segs=8)


# ---------------------------------------------------------------------------
# Weapons
# ---------------------------------------------------------------------------
def build_shotgun():
    begin_weapon()
    bore_z = -0.028
    rail(-0.085, 0.10, 10, clamps=(-0.060, 0.020))

    # Receiver, ejection port, bolt carrier, charging handle
    box("steel", (0.040, 0.135, 0.046), (0.0, -0.0375, -0.035), bevel=0.004)
    box("polymer", (0.003, 0.050, 0.014), (0.0195, -0.035, -0.034), bevel=0.0005)
    box("tan", (0.003, 0.026, 0.008), (0.0202, -0.040, -0.034), bevel=0.0008)
    cyl("steel", 0.0035, 0.010, (0.0255, -0.028, -0.034), axis="X", segs=8)
    cyl("tan", 0.0055, 0.004, (0.0325, -0.028, -0.034), axis="X", segs=10)

    # Barrel, perforated shroud, choke
    cyl("steel", 0.0095, 0.18, (0.0, 0.12, bore_z), segs=14)
    cyl("polymer", 0.0135, 0.13, (0.0, 0.095, bore_z), segs=14)
    for i in range(5):
        box("steel", (0.007, 0.008, 0.0025), (0.0, 0.045 + i * 0.025, bore_z + 0.0135), bevel=0.0006)
    for i in range(4):
        for sx in (-1, 1):
            box("steel", (0.0025, 0.008, 0.007), (sx * 0.0135, 0.050 + i * 0.03, bore_z), bevel=0.0006)
    cyl("steel", 0.0115, 0.027, (0.0, 0.2085, bore_z), segs=14)

    # Tubular magazine + ribbed pump forend
    cyl("steel", 0.0075, 0.17, (0.0, 0.115, -0.0475), segs=12)
    cyl("tan", 0.009, 0.008, (0.0, 0.20, -0.0475), segs=12)
    box("olive", (0.030, 0.080, 0.020), (0.0, 0.110, -0.0515), bevel=0.003)
    for i in range(5):
        box("polymer", (0.033, 0.004, 0.016), (0.0, 0.082 + i * 0.015, -0.0515), bevel=0.0008)

    # Trigger solenoid + armoured cable
    cyl("tan", 0.008, 0.016, (0.0, -0.080, -0.060), axis="Z", segs=12)
    seg("brass", 0.0035, (0.008, -0.080, -0.060), (0.010, -0.086, -0.060))
    seg("polymer", 0.0028, (0.010, -0.086, -0.060), (0.012, -0.113, -0.060))
    seg("polymer", 0.0028, (0.012, -0.113, -0.060), (0.012, -0.113, -0.016))

    # Left-side saddle with 4 red hulls + brass heads
    box("olive", (0.004, 0.082, 0.040), (-0.022, -0.060, -0.040), bevel=0.001)
    for i in range(4):
        y = -0.092 + i * 0.0195
        cyl("red_shell", 0.0085, 0.026, (-0.0325, y, -0.043), axis="Z", segs=12)
        cyl("brass", 0.009, 0.008, (-0.0325, y, -0.0265), axis="Z", segs=12)
    box("polymer", (0.022, 0.082, 0.004), (-0.0335, -0.060, -0.049), bevel=0.001)

    return export_glb("drone_shotgun.glb", (0.0, 0.215, -0.028))


def build_mg():
    begin_weapon()
    bore_z = -0.030
    rail(-0.095, 0.0, 7, clamps=(-0.075, -0.025))

    # Receiver, ribbed feed cover, recoil buffer
    box("steel", (0.038, 0.140, 0.040), (0.0, -0.025, -0.032), bevel=0.006)
    box("polymer", (0.034, 0.050, 0.016), (0.0, 0.030, -0.008), bevel=0.002)
    for i in range(4):
        box("steel", (0.036, 0.004, 0.016), (0.0, 0.012 + i * 0.014, -0.008), bevel=0.0008)
    cyl("steel", 0.012, 0.020, (0.0, -0.105, -0.032), segs=12)

    # Vented shroud + fluted barrel + gas system + 3-prong flash hider
    cyl("steel", 0.017, 0.105, (0.0, 0.0975, bore_z), segs=16)
    for i in range(4):
        y = 0.065 + i * 0.025
        for sx in (-1, 1):
            box("polymer", (0.0025, 0.012, 0.008), (sx * 0.0168, y, bore_z), bevel=0.0006)
        box("polymer", (0.008, 0.012, 0.0025), (0.0, y, bore_z + 0.0165), bevel=0.0006)
    cyl("steel", 0.0085, 0.170, (0.0, 0.125, bore_z), segs=12)
    for y in (0.170, 0.183, 0.196):
        cyl("steel", 0.0105, 0.004, (0.0, y, bore_z), segs=12)
    box("steel", (0.018, 0.018, 0.040), (0.0, 0.159, -0.037), bevel=0.003)
    cyl("steel", 0.0045, 0.110, (0.0, 0.105, -0.0525), segs=8)
    cyl("steel", 0.0115, 0.010, (0.0, 0.205, bore_z), segs=12)
    for k in range(3):
        a = k * 2.0 * math.pi / 3.0
        box(
            "steel", (0.006, 0.017, 0.004),
            (0.0095 * math.sin(a), 0.2165, bore_z + 0.0095 * math.cos(a)),
            rot=Matrix.Rotation(a, 4, "Y"), bevel=0.0006,
        )

    # Right-side olive ammo box, latch, feed tray + 5 curved cartridges
    box("olive", (0.032, 0.060, 0.048), (0.052, -0.045, -0.044), bevel=0.004)
    box("steel", (0.004, 0.012, 0.012), (0.070, -0.045, -0.034), bevel=0.001)
    for y in (-0.065, -0.025):
        box("olive", (0.004, 0.0035, 0.036), (0.0695, y, -0.044), bevel=0.0006)
    box("tan", (0.017, 0.052, 0.006), (0.0275, -0.040, -0.052), bevel=0.001)
    for i in range(5):
        y = -0.062 + i * 0.011
        seg("brass", 0.0045, (0.036, y, -0.046), (0.027, y, -0.042))
        seg("tan", 0.0045, (0.027, y, -0.042), (0.0195, y, -0.0375), r2=0.0025)

    return export_glb("drone_mg.glb", (0.0, 0.225, bore_z))


def build_launcher():
    begin_weapon()
    rail(-0.070, 0.070, 8, clamps=(-0.045, 0.045))

    # 2x2 olive tubes, muzzle rings, recessed nosecones, rear caps
    for x in (-0.0145, 0.0145):
        for z in (-0.026, -0.0545):
            cyl("olive", 0.014, 0.245, (x, 0.0275, z), segs=14)
            ring("steel", 0.0155, 0.0118, 0.148, 0.165, x, z, segs=12)
            seg("tan", 0.0105, (x, 0.150, z), (x, 0.160, z), segs=10, r2=0.002)
            cyl("steel", 0.0145, 0.008, (x, -0.091, z), segs=14)

    # Front/rear retaining yokes with weight-reduction slots
    for y0, y1 in ((-0.090, -0.078), (0.085, 0.097)):
        box("steel", (0.066, y1 - y0, 0.0575), (0.0, (y0 + y1) * 0.5, -0.04075), bevel=0.0035)
        box("polymer", (0.010, 0.0016, 0.010), (0.0, y1 - 0.0003, -0.0405), rot=Matrix.Rotation(math.pi / 4, 4, "Y"), bevel=0.0004)
        box("polymer", (0.008, 0.0016, 0.004), (0.0, y1 - 0.0003, -0.0165), bevel=0.0004)
        box("polymer", (0.008, 0.0016, 0.004), (0.0, y1 - 0.0003, -0.0645), bevel=0.0004)

    # Left laser designator pod with dark glass lens
    box("tan", (0.016, 0.040, 0.020), (-0.0365, 0.060, -0.040), bevel=0.0025)
    cyl("glass", 0.0065, 0.003, (-0.0365, 0.0815, -0.040), segs=12)
    box("polymer", (0.008, 0.016, 0.003), (-0.0365, 0.055, -0.0295), bevel=0.0006)

    return export_glb("drone_launcher.glb", (0.0, 0.172, -0.036))


# ---------------------------------------------------------------------------
# Post-export GLB verification
# ---------------------------------------------------------------------------
def _read_glb_json(path):
    with open(path, "rb") as f:
        data = f.read()
    magic, _version, _total = struct.unpack_from("<4sII", data, 0)
    if magic != b"glTF":
        raise RuntimeError(f"{path}: not a GLB file")
    chunk_len, chunk_type = struct.unpack_from("<II", data, 12)
    if chunk_type != 0x4E4F534A:
        raise RuntimeError(f"{path}: first GLB chunk is not JSON")
    return json.loads(data[20:20 + chunk_len].decode("utf-8"))


def verify_glb(path):
    name = os.path.basename(path)
    gltf = _read_glb_json(path)

    n_images = len(gltf.get("images", []))
    if n_images < 6:
        raise RuntimeError(f"{name}: expected >= 6 packed images, found {n_images}")

    materials = gltf.get("materials", [])
    if not materials:
        raise RuntimeError(f"{name}: no materials exported")
    for m in materials:
        pbr = m.get("pbrMetallicRoughness", {})
        factor = pbr.get("baseColorFactor", [1.0, 1.0, 1.0, 1.0])
        if "baseColorTexture" not in pbr and [round(c, 3) for c in factor] == [0.8, 0.8, 0.8, 1.0]:
            raise RuntimeError(f"{name}: material '{m.get('name')}' is an untextured default")

    accessors = gltf.get("accessors", [])
    tris = 0
    lo = [float("inf")] * 3
    hi = [float("-inf")] * 3
    for node in gltf.get("nodes", []):
        if "mesh" not in node:
            continue
        tr = node.get("translation", [0.0, 0.0, 0.0])
        sc = node.get("scale", [1.0, 1.0, 1.0])
        for prim in gltf["meshes"][node["mesh"]].get("primitives", []):
            if prim.get("mode", 4) != 4:
                continue
            pos = accessors[prim["attributes"]["POSITION"]]
            count = accessors[prim["indices"]]["count"] if "indices" in prim else pos["count"]
            tris += count // 3
            for a in range(3):
                lo[a] = min(lo[a], pos["min"][a] * sc[a] + tr[a])
                hi[a] = max(hi[a], pos["max"][a] * sc[a] + tr[a])
    if not 300 <= tris <= 5000:
        raise RuntimeError(f"{name}: triangle count {tris} outside [300, 5000]")

    # glTF Y-up: X = width, Y = height, Z = length
    width, height, length = (hi[0] - lo[0]), (hi[1] - lo[1]), (hi[2] - lo[2])
    if not 0.20 <= length <= 0.40:
        raise RuntimeError(f"{name}: length {length:.3f} m outside [0.20, 0.40]")
    if height > 0.10:
        raise RuntimeError(f"{name}: height {height:.3f} m exceeds 0.10")
    if width > 0.11:
        raise RuntimeError(f"{name}: width {width:.3f} m exceeds 0.11")
    print(f"[VERIFY] {name}: OK images={n_images} mats={len(materials)} tris={tris} "
          f"L={length:.3f} H={height:.3f} W={width:.3f}")


def main():
    paths = []
    try:
        for builder in (build_shotgun, build_mg, build_launcher):
            try:
                paths.append(builder())
            finally:
                cleanup_temp_pngs()
    finally:
        cleanup_temp_pngs()
    for p in paths:
        verify_glb(p)


if __name__ == "__main__":
    main()
