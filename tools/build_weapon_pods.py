"""Build high-detail low-poly PBR weapon pods (shotgun_pod.glb & mg_pod.glb) for Blender 5.2+.

Run inside Blender:
    blender -b -P tools/build_weapon_pods.py

Coordinates (Blender Z-up, export_yup=True):
    +X right, +Y forward (-Z in Godot), +Z up (+Y in Godot).
Preserves all existing Godot controller/VFX node names under root:
    shotgun_pod: MuzzlePoint, Muzzle_Point, Mount_Cradle, Receiver_Body,
                 Barrel_Assembly, Barrel_Shroud, Mag_Tube_Assembly,
                 Shell_Saddle, Shell_Red_0..3, Actuator_Servo
    mg_pod:      MuzzlePoint, Muzzle_Point, Mount_Cradle, Receiver_Body,
                 Barrel_Assembly, Barrel_Shroud, Ammo_Box, Ammo_Belt,
                 Actuator_Servo
"""
import json
import math
import os
import shutil
import struct
import tempfile
import zlib

import bpy
import bmesh
import numpy as np
from mathutils import Matrix, Vector

OUT_DIR = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", "Assets", "weapons"))
os.makedirs(OUT_DIR, exist_ok=True)

TEX_SIZE = 512
UV_TILE_M = 0.08
SMOOTH_ANGLE = math.radians(36.0)

_TMP_DIR = None
_TMP_PNGS = []
_MAT_CACHE = {}
_PBR_CACHE = {}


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
        _TMP_DIR = tempfile.mkdtemp(prefix="blender_weapon_pods_")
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


def _noise(size, rng, beta=2.0, aniso=1.0):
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
    out = np.empty((rgh.shape[0], rgh.shape[1], 4), dtype=np.uint8)
    out[:, :, 0] = np.clip(ao * 255.0, 0, 255).astype(np.uint8)
    out[:, :, 1] = np.clip(rgh * 255.0, 0, 255).astype(np.uint8)
    out[:, :, 2] = np.clip(met * 255.0, 0, 255).astype(np.uint8)
    out[:, :, 3] = 255
    return out


PBR_SPECS = {
    "Mat_Receiver_Coat": dict(
        base=(0.14, 0.15, 0.17), wear=(0.46, 0.48, 0.52), wear_amt=0.26, wear_metal=0.06,
        metal=0.82, rough=0.34, rough_var=0.04, pattern="brushed", nstr=1.5, seed=101,
    ),
    "Mat_Barrel_Steel": dict(
        base=(0.12, 0.13, 0.15), wear=(0.42, 0.44, 0.48), wear_amt=0.22, wear_metal=0.06,
        metal=0.84, rough=0.32, rough_var=0.04, pattern="brushed", nstr=1.6, seed=102,
    ),
    "Mat_Shroud_Perf": dict(
        base=(0.11, 0.12, 0.135), wear=(0.36, 0.38, 0.40), wear_amt=0.22, wear_metal=0.08,
        metal=0.78, rough=0.40, rough_var=0.05, pattern="mottle", nstr=1.4, seed=103,
    ),
    "Mat_Hydraulic_Chrome": dict(
        base=(0.72, 0.74, 0.78), wear=(0.88, 0.90, 0.94), wear_amt=0.14, wear_metal=0.03,
        metal=0.95, rough=0.18, rough_var=0.02, pattern="brushed", nstr=0.8, seed=104,
    ),
    "Mat_FPV_CarbonFiber": dict(
        base=(0.065, 0.07, 0.08), wear=(0.22, 0.23, 0.26), wear_amt=0.18, wear_metal=0.05,
        metal=0.18, rough=0.34, rough_var=0.05, pattern="carbon", nstr=2.2, seed=105,
    ),
    "Mat_Damper_Rubber": dict(
        base=(0.055, 0.058, 0.064), wear=(0.11, 0.11, 0.12), wear_amt=0.08, wear_metal=0.0,
        metal=0.02, rough=0.82, rough_var=0.04, pattern="knurl", nstr=1.8, seed=106,
    ),
    "Mat_Actuator_Cable": dict(
        base=(0.06, 0.062, 0.068), wear=(0.14, 0.145, 0.155), wear_amt=0.10, wear_metal=0.0,
        metal=0.04, rough=0.74, rough_var=0.05, pattern="braid", nstr=2.1, seed=107,
    ),
    "Mat_Tactical_Polymer": dict(
        base=(0.078, 0.082, 0.090), wear=(0.16, 0.165, 0.175), wear_amt=0.12, wear_metal=0.0,
        metal=0.05, rough=0.66, rough_var=0.05, pattern="knurl", nstr=2.2, seed=108,
    ),
    "Mat_Olive_Metal": dict(
        base=(0.24, 0.30, 0.16), wear=(0.42, 0.44, 0.46), wear_amt=0.22, wear_metal=0.55,
        metal=0.28, rough=0.50, rough_var=0.05, pattern="mottle", nstr=1.3, seed=109,
    ),
    "Mat_Shell_12G_Hull": dict(
        base=(0.78, 0.07, 0.06), wear=(0.54, 0.06, 0.05), wear_amt=0.10, wear_metal=0.0,
        metal=0.04, rough=0.36, rough_var=0.03, pattern="ribs", nstr=1.6, seed=110,
    ),
    "Mat_Cartridge_Brass": dict(
        base=(0.88, 0.67, 0.24), wear=(0.95, 0.80, 0.42), wear_amt=0.18, wear_metal=0.02,
        metal=0.94, rough=0.22, rough_var=0.03, pattern="brushed", nstr=0.9, seed=111,
    ),
    "Mat_Bullet_Copper": dict(
        base=(0.80, 0.42, 0.22), wear=(0.90, 0.56, 0.34), wear_amt=0.16, wear_metal=0.02,
        metal=0.92, rough=0.25, rough_var=0.03, pattern="brushed", nstr=0.9, seed=112,
    ),
    "Mat_Bore_Interior": dict(
        base=(0.012, 0.012, 0.015), wear=(0.02, 0.02, 0.025), wear_amt=0.05, wear_metal=0.0,
        metal=0.0, rough=0.96, rough_var=0.02, pattern="mottle", nstr=0.4, seed=113,
    ),
}


def gen_pbr(kind: str, size: int = TEX_SIZE):
    if kind in _PBR_CACHE:
        return _PBR_CACHE[kind]
    s = PBR_SPECS[kind]
    rng = np.random.default_rng(s["seed"])
    n_big = _noise(size, rng, beta=2.0)
    n_fine = _noise(size, rng, beta=0.6)
    n_wear = _noise(size, rng, beta=1.2)
    yy, xx = np.mgrid[0:size, 0:size].astype(np.float32)
    two_pi = 2.0 * math.pi

    pattern = s["pattern"]
    if pattern == "brushed":
        streak = _noise(size, rng, beta=1.0, aniso=22.0)
        height = streak * 0.60 + n_fine * 0.14
        grain = 0.45 + 0.55 * streak
    elif pattern == "carbon":
        # 2x2 diagonal twill carbon weave
        tx = np.floor(xx * 24.0 / size)
        ty = np.floor(yy * 24.0 / size)
        twill = (((tx + ty).astype(np.int32) % 4) < 2).astype(np.float32)
        sub_x = 0.5 + 0.5 * np.sin(xx * two_pi * 24.0 / size)
        sub_y = 0.5 + 0.5 * np.sin(yy * two_pi * 24.0 / size)
        weave = twill * sub_x + (1.0 - twill) * sub_y
        height = weave * 0.72 + n_fine * 0.10
        grain = 0.35 + 0.65 * weave
    elif pattern == "braid":
        b1 = 0.5 + 0.5 * np.sin((xx + yy) * two_pi * 20.0 / size)
        b2 = 0.5 + 0.5 * np.sin((xx - yy) * two_pi * 20.0 / size)
        weave = np.maximum(b1, b2)
        height = weave * 0.65 + n_fine * 0.15
        grain = 0.40 + 0.60 * weave
    elif pattern == "knurl":
        dots = np.sin(xx * two_pi * 44.0 / size) * np.sin(yy * two_pi * 44.0 / size)
        height = np.clip(dots, 0.0, 1.0) * 0.70 + n_fine * 0.22
        grain = 0.55 + 0.45 * height
    elif pattern == "ribs":
        rib = 0.5 + 0.5 * np.sin(xx * two_pi * 28.0 / size)
        height = rib * 0.75 + n_fine * 0.08
        grain = 0.70 + 0.30 * rib
    else:
        height = n_big * 0.50 + n_fine * 0.25
        grain = 0.50 + 0.50 * n_big

    base = np.array(s["base"], dtype=np.float32)
    wear_c = np.array(s["wear"], dtype=np.float32)
    wear = np.clip((n_wear - (1.0 - s["wear_amt"])) * 7.5, 0.0, 1.0)

    shade = 0.80 + 0.40 * grain
    alb = base[None, None, :] * shade[:, :, None]
    alb = alb * (1.0 - wear[:, :, None]) + wear_c[None, None, :] * wear[:, :, None]
    albedo = np.empty((size, size, 4), dtype=np.uint8)
    albedo[:, :, :3] = np.clip(alb * 255.0, 0, 255).astype(np.uint8)
    albedo[:, :, 3] = 255

    rgh = s["rough"] + (n_fine - 0.5) * 2.0 * s["rough_var"] - wear * 0.06
    if pattern == "carbon":
        rgh = rgh - (grain - 0.5) * 0.14
    met = s["metal"] + wear * s["wear_metal"] + (n_fine - 0.5) * 0.03
    ao = 0.82 + 0.18 * n_big
    orm = pack_orm(ao, np.clip(rgh, 0.04, 1.0), np.clip(met, 0.0, 1.0))
    nrm = height_to_normal(height.astype(np.float32), s["nstr"])
    _PBR_CACHE[kind] = (albedo, orm, nrm)
    return _PBR_CACHE[kind]


def get_material(kind: str):
    if kind in _MAT_CACHE:
        return _MAT_CACHE[kind]
    s = PBR_SPECS[kind]
    alb, orm, nrm = gen_pbr(kind)
    alb_img = make_packed_image(f"{kind}_albedo", alb, "sRGB")
    orm_img = make_packed_image(f"{kind}_orm", orm, "Non-Color")
    nrm_img = make_packed_image(f"{kind}_normal", nrm, "Non-Color")

    mat = bpy.data.materials.new(name=kind)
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
    nmap.inputs["Strength"].default_value = 0.85
    nt.links.new(ntex.outputs["Color"], nmap.inputs["Color"])
    nt.links.new(nmap.outputs["Normal"], bsdf.inputs["Normal"])

    _MAT_CACHE[kind] = mat
    return mat


# ---------------------------------------------------------------------------
# Multi-node bmesh builder (preserves exact Godot node hierarchy)
# ---------------------------------------------------------------------------
class PartBuilder:
    def __init__(self, name: str):
        self.name = name
        self.bm = bmesh.new()
        self.mat_slots = []
        self.mat_map = {}

    def _mat_idx(self, mat_name: str) -> int:
        if mat_name not in self.mat_map:
            self.mat_map[mat_name] = len(self.mat_slots)
            self.mat_slots.append(mat_name)
        return self.mat_map[mat_name]

    def _assign_mat(self, faces, mat_name: str):
        idx = self._mat_idx(mat_name)
        for f in faces:
            f.material_index = idx

    def _bevel(self, verts, width: float, caps_only: bool = False):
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
            self.bm, geom=list(edges), offset=width, offset_type="OFFSET",
            segments=1, profile=0.5, affect="EDGES", clamp_overlap=True,
        )

    def box(self, mat_name: str, size, loc, rot=None, bevel: float = 0.0014):
        res = bmesh.ops.create_cube(self.bm, size=1.0)
        verts = res["verts"]
        faces = list({f for v in verts for f in v.link_faces})
        self._assign_mat(faces, mat_name)
        m = (
            Matrix.Translation(loc)
            @ (rot if rot is not None else Matrix.Identity(4))
            @ Matrix.Diagonal((size[0], size[1], size[2], 1.0))
        )
        bmesh.ops.transform(self.bm, matrix=m, verts=verts)
        if bevel > 0.0:
            self._bevel(verts, min(bevel, 0.35 * min(size)))

    def _cone(self, r1, r2, length, matrix, segs):
        try:
            return bmesh.ops.create_cone(
                self.bm, cap_ends=True, cap_tris=False, segments=segs,
                radius1=r1, radius2=r2, depth=length, matrix=matrix, calc_uvs=False,
            )["verts"]
        except TypeError:
            return bmesh.ops.create_cone(
                self.bm, cap_ends=True, cap_tris=False, segments=segs,
                diameter1=2.0 * r1, diameter2=2.0 * r2, depth=length, matrix=matrix, calc_uvs=False,
            )["verts"]

    def cyl(self, mat_name: str, radius, length, loc, axis="Y", segs=12, r2=None, bevel=0.0006, rot_extra=None):
        if axis == "Y":
            rot = Matrix.Rotation(-math.pi * 0.5, 4, "X")
        elif axis == "X":
            rot = Matrix.Rotation(math.pi * 0.5, 4, "Y")
        else:
            rot = Matrix.Identity(4)
        if rot_extra is not None:
            rot = rot_extra @ rot
        verts = self._cone(radius, radius if r2 is None else r2, length, Matrix.Translation(loc) @ rot, segs)
        faces = list({f for v in verts for f in v.link_faces})
        self._assign_mat(faces, mat_name)
        if bevel > 0.0:
            self._bevel(verts, min(bevel, 0.25 * min(radius, radius if r2 is None else r2)), caps_only=True)

    def seg(self, mat_name: str, radius, p0, p1, segs=8, r2=None, bevel=0.0004):
        p0, p1 = Vector(p0), Vector(p1)
        d = p1 - p0
        if d.length < 1e-6:
            return
        rot = Vector((0.0, 0.0, 1.0)).rotation_difference(d.normalized()).to_matrix().to_4x4()
        verts = self._cone(radius, radius if r2 is None else r2, d.length, Matrix.Translation((p0 + p1) * 0.5) @ rot, segs)
        faces = list({f for v in verts for f in v.link_faces})
        self._assign_mat(faces, mat_name)
        if bevel > 0.0:
            self._bevel(verts, min(bevel, 0.25 * radius), caps_only=True)

    def ring(self, mat_name: str, r_out, r_in, y0, y1, cx, cz, segs=14):
        def circle(r, y):
            return [
                self.bm.verts.new((cx + r * math.cos(2 * math.pi * i / segs), y, cz + r * math.sin(2 * math.pi * i / segs)))
                for i in range(segs)
            ]

        o0, o1, i1, i0 = circle(r_out, y0), circle(r_out, y1), circle(r_in, y1), circle(r_in, y0)
        faces = []
        for i in range(segs):
            j = (i + 1) % segs
            faces.append(self.bm.faces.new((o0[i], o0[j], o1[j], o1[i])))
            faces.append(self.bm.faces.new((o1[i], o1[j], i1[j], i1[i])))
            faces.append(self.bm.faces.new((i1[i], i1[j], i0[j], i0[i])))
            faces.append(self.bm.faces.new((i0[i], i0[j], o0[j], o0[i])))
        bmesh.ops.recalc_face_normals(self.bm, faces=faces)
        self._assign_mat(faces, mat_name)

    def perforated_shroud(self, mat_name: str, hole_mat: str, r_out, r_in, y0, y1, cx, cz,
                          rings=6, segs=14, hole_every=2):
        # Solid ribbed shroud shell + chamfered collars + dark perforated vent holes around barrel
        self.ring(mat_name, r_out, r_in, y0, y1, cx, cz, segs=segs)
        self.cyl(mat_name, r_out + 0.0014, 0.007, (cx, y0 + 0.004, cz), segs=segs, bevel=0.0005)
        self.cyl(mat_name, r_out + 0.0014, 0.007, (cx, y1 - 0.004, cz), segs=segs, bevel=0.0005)
        step_y = (y1 - y0 - 0.022) / max(rings - 1, 1)
        for ri in range(rings):
            hy = y0 + 0.011 + ri * step_y
            # Staggered cooling vents along top & both sides (exclude bottom facing mag tube)
            angles = (-72.0, -36.0, 0.0, 36.0, 72.0) if (ri % 2 == 0) else (-54.0, -18.0, 18.0, 54.0)
            for deg in angles:
                rad = math.radians(deg)
                hx = cx + math.sin(rad) * (r_out - 0.0004)
                hz = cz + math.cos(rad) * (r_out - 0.0004)
                rot = Matrix.Rotation(-rad, 4, "Y")
                self.box(hole_mat, (0.0048, 0.0095, 0.0022), (hx, hy, hz), rot=rot, bevel=0.0)

    def build_object(self, parent_obj):
        self.bm.normal_update()
        uv = self.bm.loops.layers.uv.verify()
        for f in self.bm.faces:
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
        for e in self.bm.edges:
            if len(e.link_faces) == 2:
                e.smooth = e.calc_face_angle(0.0) <= SMOOTH_ANGLE
            else:
                e.smooth = True
        for f in self.bm.faces:
            f.smooth = True
        mesh = bpy.data.meshes.new(f"{self.name}_mesh")
        self.bm.to_mesh(mesh)
        self.bm.free()
        for mat_name in self.mat_slots:
            mesh.materials.append(get_material(mat_name))
        obj = bpy.data.objects.new(self.name, mesh)
        bpy.context.scene.collection.objects.link(obj)
        obj.parent = parent_obj
        return obj


def begin_pod(root_name: str):
    bpy.ops.wm.read_factory_settings(use_empty=True)
    _MAT_CACHE.clear()
    root = bpy.data.objects.new(root_name, None)
    bpy.context.scene.collection.objects.link(root)
    return root


def add_muzzle_empties(root, muzzle_loc):
    for mname in ("MuzzlePoint", "Muzzle_Point"):
        emp = bpy.data.objects.new(mname, None)
        emp.location = Vector(muzzle_loc)
        bpy.context.scene.collection.objects.link(emp)
        emp.parent = root


def export_pod_glb(filename: str):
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
# 1. Tactical 12G Drone Shotgun Pod (shotgun_pod.glb)
# ---------------------------------------------------------------------------
def build_shotgun_pod():
    root = begin_pod("shotgun_pod")
    bore_z = -0.055

    # Carbon drone damper frame + 4 rubber vibration bobbins
    mount = PartBuilder("Mount_Cradle")
    # Upper drone plate + cutouts + lower rail interface plate
    mount.box("Mat_FPV_CarbonFiber", (0.058, 0.165, 0.004), (0.0, 0.010, 0.022), bevel=0.001)
    mount.box("Mat_FPV_CarbonFiber", (0.048, 0.145, 0.004), (0.0, 0.010, -0.004), bevel=0.001)
    mount.box("Mat_FPV_CarbonFiber", (0.022, 0.030, 0.005), (0.0, 0.010, 0.0245), bevel=0.0008)
    for sx in (-0.020, 0.020):
        for sy in (-0.052, 0.072):
            mount.cyl("Mat_Damper_Rubber", 0.0065, 0.022, (sx, sy, 0.009), axis="Z", segs=10, bevel=0.0006)
            mount.cyl("Mat_Hydraulic_Chrome", 0.0032, 0.028, (sx, sy, 0.009), axis="Z", segs=8, bevel=0.0004)
    # Picatinny clamping yokes grabbing receiver rail
    for cy in (-0.045, 0.065):
        mount.box("Mat_Tactical_Polymer", (0.044, 0.018, 0.020), (0.0, cy, -0.014), bevel=0.0018)
        mount.cyl("Mat_Hydraulic_Chrome", 0.0028, 0.048, (0.0, cy, -0.014), axis="X", segs=8)
    mount.build_object(root)

    # Compact stockless tactical 12G receiver + Picatinny rail + ejection port
    rec = PartBuilder("Receiver_Body")
    rec.box("Mat_Receiver_Coat", (0.040, 0.210, 0.050), (0.0, -0.015, -0.052), bevel=0.004)
    rec.box("Mat_Receiver_Coat", (0.032, 0.190, 0.014), (0.0, -0.010, -0.025), bevel=0.002)
    # Top Picatinny rail teeth
    for i in range(11):
        ry = -0.105 + i * 0.018
        rec.box("Mat_Barrel_Steel", (0.026, 0.010, 0.007), (0.0, ry, -0.017), bevel=0.0)
    # Right ejection port + chrome bolt carrier + knurled charging handle
    rec.box("Mat_Bore_Interior", (0.004, 0.062, 0.018), (0.0195, 0.012, -0.046), bevel=0.0005)
    rec.box("Mat_Hydraulic_Chrome", (0.003, 0.038, 0.012), (0.0202, 0.008, -0.046), bevel=0.0006)
    rec.cyl("Mat_Barrel_Steel", 0.0038, 0.014, (0.026, -0.005, -0.046), axis="X", segs=10)
    rec.cyl("Mat_Tactical_Polymer", 0.0055, 0.008, (0.032, -0.005, -0.046), axis="X", segs=10)
    # Stockless rear endplate + QD sling loop + trigger guard
    rec.box("Mat_Tactical_Polymer", (0.036, 0.018, 0.046), (0.0, -0.122, -0.054), bevel=0.003)
    rec.box("Mat_Tactical_Polymer", (0.014, 0.046, 0.020), (0.0, -0.088, -0.085), bevel=0.0015)
    rec.box("Mat_Bore_Interior", (0.016, 0.028, 0.012), (0.0, -0.088, -0.083), bevel=0.0005)
    rec.build_object(root)

    # 12G Barrel + Serrated/Toothed Breacher Choke Muzzle Brake
    bar = PartBuilder("Barrel_Assembly")
    bar.cyl("Mat_Barrel_Steel", 0.0112, 0.305, (0.0, 0.235, bore_z), segs=16)
    # Heavy breacher brake collar + recessed bore
    bar.cyl("Mat_Receiver_Coat", 0.0142, 0.036, (0.0, 0.395, bore_z), segs=16, bevel=0.001)
    bar.ring("Mat_Barrel_Steel", 0.0142, 0.0095, 0.378, 0.415, 0.0, bore_z, segs=16)
    bar.cyl("Mat_Bore_Interior", 0.0092, 0.035, (0.0, 0.394, bore_z), segs=12, bevel=0.0)
    # 6 sharp serrated breacher crown teeth around muzzle rim + 4 gas ports
    for k in range(6):
        ang = k * math.pi / 3.0
        tx = math.sin(ang) * 0.0122
        tz = bore_z + math.cos(ang) * 0.0122
        bar.box("Mat_Hydraulic_Chrome", (0.0042, 0.010, 0.0035), (tx, 0.418, tz),
                rot=Matrix.Rotation(-ang, 4, "Y"), bevel=0.0)
    for k in range(4):
        ang = math.radians(45.0 + k * 90.0)
        bar.box("Mat_Bore_Interior", (0.0045, 0.010, 0.0022),
                (math.sin(ang) * 0.014, 0.393, bore_z + math.cos(ang) * 0.014),
                rot=Matrix.Rotation(-ang, 4, "Y"), bevel=0.0)
    bar.build_object(root)

    # Perforated thermal barrel shroud with cooling holes
    shroud = PartBuilder("Barrel_Shroud")
    shroud.perforated_shroud("Mat_Shroud_Perf", "Mat_Bore_Interior",
                             0.0156, 0.0124, 0.088, 0.345, 0.0, bore_z,
                             rings=8, segs=16)
    shroud.build_object(root)

    # Underbarrel tubular magazine + ribbed knurled end cap + forend + clamp
    mag = PartBuilder("Mag_Tube_Assembly")
    mag_z = -0.084
    mag.cyl("Mat_Barrel_Steel", 0.0096, 0.270, (0.0, 0.215, mag_z), segs=14)
    # Figure-8 barrel/mag clamp collar
    mag.box("Mat_Receiver_Coat", (0.028, 0.016, 0.052), (0.0, 0.335, (bore_z + mag_z) * 0.5), bevel=0.002)
    mag.cyl("Mat_Hydraulic_Chrome", 0.0024, 0.032, (0.0, 0.335, (bore_z + mag_z) * 0.5), axis="X", segs=8)
    # Protruding ribbed knurled tube end cap
    mag.cyl("Mat_Receiver_Coat", 0.0114, 0.022, (0.0, 0.358, mag_z), segs=12, bevel=0.0008)
    for k in range(10):
        ang = k * (2.0 * math.pi / 10.0)
        mag.box("Mat_Tactical_Polymer", (0.0025, 0.016, 0.0025),
                (math.sin(ang) * 0.0112, 0.358, mag_z + math.cos(ang) * 0.0112),
                rot=Matrix.Rotation(-ang, 4, "Y"), bevel=0.0)
    # Ribbed polymer forend grip
    mag.box("Mat_Tactical_Polymer", (0.032, 0.115, 0.025), (0.0, 0.175, mag_z - 0.003), bevel=0.002)
    for i in range(6):
        mag.box("Mat_Damper_Rubber", (0.0345, 0.006, 0.020), (0.0, 0.130 + i * 0.017, mag_z - 0.003), bevel=0.0)
    mag.build_object(root)

    # Left-side black polymer 4-shell saddle holder
    saddle = PartBuilder("Shell_Saddle")
    saddle.box("Mat_Tactical_Polymer", (0.005, 0.096, 0.044), (-0.0225, -0.018, -0.052), bevel=0.0012)
    saddle.box("Mat_Tactical_Polymer", (0.020, 0.096, 0.005), (-0.0325, -0.018, -0.064), bevel=0.001)
    for i in range(4):
        sy = -0.050 + i * 0.0215
        saddle.cyl("Mat_Tactical_Polymer", 0.0098, 0.014, (-0.0325, sy, -0.052), axis="Z", segs=12, bevel=0.0006)
    saddle.build_object(root)

    # 4 vivid crimson 12G shells with gleaming brass bases
    for i in range(4):
        sh = PartBuilder(f"Shell_Red_{i}")
        sy = -0.050 + i * 0.0215
        sh.cyl("Mat_Shell_12G_Hull", 0.0086, 0.036, (-0.0325, sy, -0.054), axis="Z", segs=12, bevel=0.0)
        sh.cyl("Mat_Cartridge_Brass", 0.0092, 0.011, (-0.0325, sy, -0.033), axis="Z", segs=12, bevel=0.0)
        sh.cyl("Mat_Hydraulic_Chrome", 0.0026, 0.002, (-0.0325, sy, -0.0272), axis="Z", segs=8, bevel=0.0)
        sh.build_object(root)

    # Mini trigger actuator servo + linkage rod + braided cable up to damper mount
    servo = PartBuilder("Actuator_Servo")
    servo.box("Mat_Tactical_Polymer", (0.024, 0.034, 0.024), (0.0, -0.105, -0.096), bevel=0.002)
    servo.box("Mat_Receiver_Coat", (0.027, 0.010, 0.006), (0.0, -0.105, -0.086), bevel=0.0008)
    servo.cyl("Mat_Hydraulic_Chrome", 0.004, 0.008, (0.013, -0.098, -0.096), axis="X", segs=10)
    servo.seg("Mat_Hydraulic_Chrome", 0.0018, (0.014, -0.098, -0.094), (0.004, -0.088, -0.080), segs=6)
    # Braided cable routed cleanly around rear to top carbon frame
    pts = [
        (0.011, -0.118, -0.092),
        (0.022, -0.132, -0.068),
        (0.022, -0.128, -0.030),
        (0.016, -0.082, 0.012),
    ]
    for a, b in zip(pts[:-1], pts[1:]):
        servo.seg("Mat_Actuator_Cable", 0.0032, a, b, segs=8)
    servo.cyl("Mat_Cartridge_Brass", 0.0042, 0.008, pts[0], axis="Y", segs=8)
    servo.cyl("Mat_Cartridge_Brass", 0.0042, 0.008, pts[-1], axis="Y", segs=8)
    servo.build_object(root)

    add_muzzle_empties(root, (0.0, 0.420, bore_z))
    return export_pod_glb("shotgun_pod.glb")


# ---------------------------------------------------------------------------
# 2. Belt-Fed 7.62 Machine Gun Pod (mg_pod.glb)
# ---------------------------------------------------------------------------
def build_mg_pod():
    root = begin_pod("mg_pod")
    bore_z = -0.055

    # Upper carbon mount + dual chrome shafts + coiled spring recoil absorbers
    mount = PartBuilder("Mount_Cradle")
    mount.box("Mat_FPV_CarbonFiber", (0.062, 0.175, 0.0045), (0.0, -0.005, 0.028), bevel=0.001)
    mount.box("Mat_FPV_CarbonFiber", (0.050, 0.150, 0.0040), (0.0, -0.005, 0.004), bevel=0.001)
    for cy in (-0.072, 0.058):
        mount.box("Mat_FPV_CarbonFiber", (0.054, 0.014, 0.028), (0.0, cy, 0.006), bevel=0.0015)
        mount.box("Mat_Tactical_Polymer", (0.044, 0.018, 0.014), (0.0, cy, -0.012), bevel=0.0015)
    # Dual horizontal recoil guide rods + coiled spring rings
    for sx in (-0.018, 0.018):
        mount.cyl("Mat_Hydraulic_Chrome", 0.0032, 0.145, (sx, -0.007, 0.016), axis="Y", segs=10)
        mount.cyl("Mat_Receiver_Coat", 0.0056, 0.014, (sx, -0.058, 0.016), axis="Y", segs=10)
        mount.cyl("Mat_Receiver_Coat", 0.0056, 0.014, (sx, 0.044, 0.016), axis="Y", segs=10)
        for ci in range(8):
            cy = -0.042 + ci * 0.010
            mount.ring("Mat_Hydraulic_Chrome", 0.0068, 0.0042, cy - 0.0022, cy + 0.0022, sx, 0.016, segs=8)
    mount.build_object(root)

    # Dark gunmetal receiver (metallic=0.82, roughness=0.34), feed tray cover, buffer
    rec = PartBuilder("Receiver_Body")
    rec.box("Mat_Receiver_Coat", (0.044, 0.215, 0.052), (0.0, -0.015, -0.054), bevel=0.004)
    # Hinged ribbed top feed cover
    rec.box("Mat_Receiver_Coat", (0.038, 0.125, 0.014), (0.0, -0.002, -0.023), bevel=0.002)
    for i in range(6):
        rec.box("Mat_Barrel_Steel", (0.040, 0.006, 0.005), (0.0, -0.048 + i * 0.018, -0.015), bevel=0.0)
    # Rear hydraulic recoil buffer + mounting lug
    rec.cyl("Mat_Barrel_Steel", 0.013, 0.030, (0.0, -0.135, -0.054), axis="Y", segs=14, bevel=0.001)
    rec.cyl("Mat_Hydraulic_Chrome", 0.008, 0.014, (0.0, -0.152, -0.054), axis="Y", segs=12)
    # Right side charging handle + feed slot
    rec.box("Mat_Bore_Interior", (0.004, 0.044, 0.016), (0.0215, -0.012, -0.052), bevel=0.0005)
    rec.cyl("Mat_Hydraulic_Chrome", 0.0036, 0.014, (0.027, 0.018, -0.050), axis="X", segs=10)
    rec.cyl("Mat_Tactical_Polymer", 0.0052, 0.007, (0.034, 0.018, -0.050), axis="X", segs=10)
    # Left side brass ejection port
    rec.box("Mat_Bore_Interior", (0.004, 0.042, 0.016), (-0.0215, -0.020, -0.056), bevel=0.0005)
    rec.build_object(root)

    # Fluted heavy barrel + gas system + 3-chamber slotted muzzle brake
    bar = PartBuilder("Barrel_Assembly")
    bar.cyl("Mat_Barrel_Steel", 0.0098, 0.345, (0.0, 0.255, bore_z), segs=16)
    # 6 longitudinal barrel flutes/ribs along exposed forward barrel
    for k in range(6):
        ang = k * math.pi / 3.0
        bar.box("Mat_Receiver_Coat", (0.0024, 0.110, 0.0024),
                (math.sin(ang) * 0.0095, 0.365, bore_z + math.cos(ang) * 0.0095),
                rot=Matrix.Rotation(-ang, 4, "Y"), bevel=0.0)
    # Underbarrel gas block + gas piston tube
    bar.box("Mat_Receiver_Coat", (0.018, 0.024, 0.036), (0.0, 0.325, -0.068), bevel=0.002)
    bar.cyl("Mat_Hydraulic_Chrome", 0.0046, 0.230, (0.0, 0.210, -0.078), axis="Y", segs=10)
    # 3-Chamber boxy slotted muzzle brake
    bar.box("Mat_Receiver_Coat", (0.026, 0.056, 0.024), (0.0, 0.452, bore_z), bevel=0.002)
    bar.ring("Mat_Barrel_Steel", 0.0115, 0.0068, 0.424, 0.480, 0.0, bore_z, segs=14)
    bar.cyl("Mat_Bore_Interior", 0.0066, 0.052, (0.0, 0.452, bore_z), axis="Y", segs=12, bevel=0.0)
    for bi in range(3):
        cy = 0.433 + bi * 0.0155
        for sx in (-0.0112, 0.0112):
            bar.box("Mat_Bore_Interior", (0.005, 0.010, 0.014), (sx, cy, bore_z), bevel=0.0)
    bar.build_object(root)

    # Perforated barrel shroud jacket
    shroud = PartBuilder("Barrel_Shroud")
    shroud.perforated_shroud("Mat_Shroud_Perf", "Mat_Bore_Interior",
                             0.0178, 0.0142, 0.095, 0.308, 0.0, bore_z,
                             rings=8, segs=16)
    shroud.build_object(root)

    # Underbarrel olive-drab stamped steel ammo box with ribs & steel latches
    abox = PartBuilder("Ammo_Box")
    abox.box("Mat_Olive_Metal", (0.052, 0.115, 0.074), (0.0, -0.020, -0.132), bevel=0.004)
    abox.box("Mat_Olive_Metal", (0.055, 0.119, 0.010), (0.0, -0.020, -0.096), bevel=0.002)
    # Stiffening ribs + steel hanger bracket + snap latches
    for ry in (-0.056, -0.020, 0.016):
        abox.box("Mat_Olive_Metal", (0.056, 0.006, 0.044), (0.0, ry, -0.134), bevel=0.001)
    for sx in (-0.028, 0.028):
        abox.box("Mat_Receiver_Coat", (0.004, 0.016, 0.018), (sx, -0.020, -0.104), bevel=0.0008)
    abox.box("Mat_Receiver_Coat", (0.022, 0.070, 0.022), (-0.014, -0.020, -0.086), bevel=0.0015)
    abox.build_object(root)

    # Curved brass + copper cartridge belt feeding from olive box up into right receiver
    belt = PartBuilder("Ammo_Belt")
    belt.box("Mat_Receiver_Coat", (0.014, 0.068, 0.012), (0.028, -0.020, -0.092), bevel=0.001)
    for i in range(9):
        t = float(i) / 8.0
        # Smooth arc from box top-right (x=0.024, z=-0.098) curving out & up into receiver feed (x=0.022, z=-0.050)
        ang = t * math.pi
        cx = 0.026 + math.sin(ang) * 0.016
        cz = -0.098 + t * 0.048
        cy = -0.046 + i * 0.0072
        # Brass cartridge body + copper bullet nose + dark disintegrating link
        p0 = (cx, cy - 0.010, cz)
        p1 = (cx, cy + 0.004, cz)
        p2 = (cx, cy + 0.016, cz)
        belt.seg("Mat_Cartridge_Brass", 0.0038, p0, p1, segs=8, bevel=0.0)
        belt.seg("Mat_Bullet_Copper", 0.0036, p1, p2, segs=8, r2=0.0012, bevel=0.0)
        belt.box("Mat_Tactical_Polymer", (0.0065, 0.005, 0.0085), (cx + 0.001, cy - 0.002, cz), bevel=0.0)
    belt.build_object(root)

    # Rear fire solenoid + braided cable harness to top carbon frame
    servo = PartBuilder("Actuator_Servo")
    servo.box("Mat_Tactical_Polymer", (0.024, 0.032, 0.022), (0.0, -0.105, -0.088), bevel=0.002)
    servo.cyl("Mat_Hydraulic_Chrome", 0.0038, 0.010, (-0.014, -0.105, -0.088), axis="X", segs=8)
    pts = [
        (-0.012, -0.118, -0.084),
        (-0.024, -0.128, -0.056),
        (-0.024, -0.112, -0.018),
        (-0.016, -0.072, 0.022),
    ]
    for a, b in zip(pts[:-1], pts[1:]):
        servo.seg("Mat_Actuator_Cable", 0.0032, a, b, segs=8)
    servo.cyl("Mat_Cartridge_Brass", 0.0042, 0.008, pts[0], axis="Y", segs=8)
    servo.cyl("Mat_Cartridge_Brass", 0.0042, 0.008, pts[-1], axis="Y", segs=8)
    servo.build_object(root)

    add_muzzle_empties(root, (0.0, 0.480, bore_z))
    return export_pod_glb("mg_pod.glb")


# ---------------------------------------------------------------------------
# Verification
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


def verify_pod(path: str, required_nodes: list[str]):
    name = os.path.basename(path)
    gltf = _read_glb_json(path)
    n_images = len(gltf.get("images", []))
    if n_images < 6:
        raise RuntimeError(f"{name}: expected >= 6 packed images, got {n_images}")
    materials = gltf.get("materials", [])
    if not materials:
        raise RuntimeError(f"{name}: no materials exported")
    for m in materials:
        pbr = m.get("pbrMetallicRoughness", {})
        if "baseColorTexture" not in pbr:
            raise RuntimeError(f"{name}: material '{m.get('name')}' lacks baseColorTexture")

    node_names = {n.get("name", "") for n in gltf.get("nodes", [])}
    missing = [req for req in required_nodes if req not in node_names]
    if missing:
        raise RuntimeError(f"{name}: missing required nodes: {missing}")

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
    if not 1200 <= tris <= 6500:
        raise RuntimeError(f"{name}: triangle count {tris} outside [1200, 6500]")
    print(f"[VERIFY] {name}: OK images={n_images} mats={len(materials)} tris={tris} "
          f"bounds={[round(x, 3) for x in lo]}..{[round(x, 3) for x in hi]}")


def main():
    try:
        p_sg = build_shotgun_pod()
        cleanup_temp_pngs()
        p_mg = build_mg_pod()
        cleanup_temp_pngs()
    finally:
        cleanup_temp_pngs()

    verify_pod(p_sg, [
        "shotgun_pod", "MuzzlePoint", "Muzzle_Point", "Mount_Cradle",
        "Receiver_Body", "Barrel_Assembly", "Barrel_Shroud",
        "Mag_Tube_Assembly", "Shell_Saddle",
        "Shell_Red_0", "Shell_Red_1", "Shell_Red_2", "Shell_Red_3",
        "Actuator_Servo",
    ])
    verify_pod(p_mg, [
        "mg_pod", "MuzzlePoint", "Muzzle_Point", "Mount_Cradle",
        "Receiver_Body", "Barrel_Assembly", "Barrel_Shroud",
        "Ammo_Box", "Ammo_Belt", "Actuator_Servo",
    ])


if __name__ == "__main__":
    main()
