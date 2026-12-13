"""Optimize downloaded Poly Haven CC0 glTF models into compact single-mesh GLBs for iOS Metal."""

import math
import os
import re
import sys
from pathlib import Path
import bpy
from mathutils import Vector

REPO_ROOT = Path(__file__).resolve().parent.parent
RAW_MODELS_DIR = Path(
    "C:/Users/USER_UA/.gemini/antigravity/brain/4c945817-e564-49be-b300-b3a3f10a7d78/scratch/polyhaven_raw/models"
)
PROPS_OUT_DIR = REPO_ROOT / "Assets" / "cc0_props"
TEX_DIR = REPO_ROOT / "Assets" / "cc0_textures"

SMALL_PROPS = {
    "barrel_01",
    "barrel_02",
    "barrel_03",
    "ammo_box",
    "old_tyre",
    "boulder_01",
    "rock_07",
    "propane_tank",
    "lifebuoy",
    "metal_jerrycan_green",
    "plastic_crate_03",
    "metal_trash_can",
}


def clear_scene():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    for data_coll in (
        bpy.data.meshes,
        bpy.data.materials,
        bpy.data.images,
        bpy.data.textures,
        bpy.data.cameras,
        bpy.data.lights,
    ):
        for item in list(data_coll):
            if item.users == 0:
                data_coll.remove(item)


def tri_count(obj) -> int:
    if obj.type != "MESH" or obj.data is None:
        return 0
    me = obj.data
    me.calc_loop_triangles()
    return len(me.loop_triangles)


def world_bbox(obj) -> tuple[Vector, Vector]:
    depsgraph = bpy.context.evaluated_depsgraph_get()
    eval_obj = obj.evaluated_get(depsgraph)
    pts = [eval_obj.matrix_world @ Vector(c) for c in eval_obj.bound_box]
    mn = Vector((min(p.x for p in pts), min(p.y for p in pts), min(p.z for p in pts)))
    mx = Vector((max(p.x for p in pts), max(p.y for p in pts), max(p.z for p in pts)))
    return mn, mx


def _filter_objects_for_slug(slug: str) -> None:
    """Remove stray untextured Cubes and pick one clean hero variant from multi-variant kits."""
    for obj in list(bpy.data.objects):
        if obj.type != "MESH":
            continue
        # Remove Blender default leftover Cube exported by some Poly Haven glTFs
        if obj.name.startswith("Cube") and len(obj.data.materials) == 0 and len(obj.data.polygons) <= 12:
            bpy.data.objects.remove(obj, do_unlink=True)
            continue

    if slug == "modular_chainlink_fence":
        keep = {"modular_chainlink_fence_double", "modular_chainlink_fence_post", "modular_chainlink_fence_end_01"}
        for obj in list(bpy.data.objects):
            if obj.type == "MESH":
                if obj.name not in keep:
                    bpy.data.objects.remove(obj, do_unlink=True)
                elif obj.name == "modular_chainlink_fence_double":
                    obj.location = (0.0, 0.0, 0.0)
                elif obj.name == "modular_chainlink_fence_post":
                    obj.location = (-0.98, 0.0, 0.0)
                elif obj.name == "modular_chainlink_fence_end_01":
                    obj.location = (0.98, 0.0, 0.0)
    elif slug == "exterior_aircon_unit":
        for obj in list(bpy.data.objects):
            if obj.type == "MESH" and "rusted" in obj.name.lower():
                bpy.data.objects.remove(obj, do_unlink=True)
    elif slug == "metal_trash_can":
        for obj in list(bpy.data.objects):
            if obj.type == "MESH" and "_rust" in obj.name.lower():
                bpy.data.objects.remove(obj, do_unlink=True)
    elif slug == "old_military_crate":
        for obj in list(bpy.data.objects):
            if obj.type == "MESH" and obj.name.endswith("_b"):
                bpy.data.objects.remove(obj, do_unlink=True)
    elif slug == "wooden_barrels_01":
        for obj in list(bpy.data.objects):
            if obj.type == "MESH" and obj.name != "wooden_barrels_01_barrel01":
                bpy.data.objects.remove(obj, do_unlink=True)
    elif slug == "compost_bags":
        for obj in list(bpy.data.objects):
            if obj.type == "MESH" and obj.name not in ("compost_bags_floor", "compost_bags_floorstacked"):
                bpy.data.objects.remove(obj, do_unlink=True)
            elif obj.type == "MESH":
                obj.location = (0.0, 0.0, 0.18 if "stacked" in obj.name else 0.0)


def prepare_and_join_meshes(slug: str):
    # Clear parents first while preserving transforms
    for obj in list(bpy.data.objects):
        if obj.parent is not None:
            mw = obj.matrix_world.copy()
            obj.parent = None
            obj.matrix_world = mw

    _filter_objects_for_slug(slug)

    # Remove cameras, lights, and LOD1+ duplicates if base/LOD0 meshes exist
    all_objs = list(bpy.data.objects)
    mesh_objs = [o for o in all_objs if o.type == "MESH"]
    has_non_lod_or_lod0 = any(
        not re.search(r"_lod[1-9]\d*$", o.name, re.IGNORECASE) for o in mesh_objs
    )

    for obj in list(bpy.data.objects):
        if obj.type in ("CAMERA", "LIGHT"):
            bpy.data.objects.remove(obj, do_unlink=True)
        elif obj.type == "MESH" and has_non_lod_or_lod0:
            if re.search(r"_lod[1-9]\d*$", obj.name, re.IGNORECASE):
                bpy.data.objects.remove(obj, do_unlink=True)

    # Remove leftover empties
    for obj in list(bpy.data.objects):
        if obj.type != "MESH":
            bpy.data.objects.remove(obj, do_unlink=True)

    meshes = [o for o in bpy.data.objects if o.type == "MESH" and len(o.data.vertices) > 0]
    if not meshes:
        raise RuntimeError(f"No mesh objects in {slug}")

    bpy.ops.object.select_all(action="DESELECT")
    for m in meshes:
        m.select_set(True)
    bpy.context.view_layer.objects.active = meshes[0]
    if len(meshes) > 1:
        bpy.ops.object.join()

    active = bpy.context.view_layer.objects.active
    active.name = slug
    bpy.ops.object.transform_apply(location=False, rotation=True, scale=True)

    # Fix cm/mm exported assets
    mn, mx = world_bbox(active)
    dims = mx - mn
    max_dim = max(dims.x, dims.y, dims.z)
    if slug == "steel_frame_shelves_01":
        # Raw glTF is ~10.97 x 5.02 x 21.40 (decimeters -> meters)
        s = 2.10 / max(max_dim, 0.01)
        active.scale = (s, s, s)
        bpy.ops.object.transform_apply(location=False, rotation=False, scale=True)
    elif max_dim > 200.0:
        active.scale = (0.001, 0.001, 0.001)
        bpy.ops.object.transform_apply(location=False, rotation=False, scale=True)
    elif max_dim > 20.0:
        active.scale = (0.01, 0.01, 0.01)
        bpy.ops.object.transform_apply(location=False, rotation=False, scale=True)

    # Center XY at 0 and place bottom at Z = 0
    mn, mx = world_bbox(active)
    cx = (mn.x + mx.x) * 0.5
    cy = (mn.y + mx.y) * 0.5
    active.location = (-cx, -cy, -mn.z)
    bpy.ops.object.transform_apply(location=True, rotation=False, scale=False)
    return active


def decimate_object(obj, target_tris: int):
    cur = tri_count(obj)
    if cur <= target_tris or cur == 0:
        return
    if cur > target_tris * 10:
        import bmesh
        bm = bmesh.new()
        bm.from_mesh(obj.data)
        bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=0.002)
        bm.to_mesh(obj.data)
        bm.free()
        cur = tri_count(obj)
    ratio = max(0.001, min(0.98, float(target_tris) / float(cur)))
    mod = obj.modifiers.new(name="MobileDecimate", type="DECIMATE")
    mod.decimate_type = "COLLAPSE"
    mod.ratio = ratio
    mod.use_collapse_triangulate = True
    bpy.context.view_layer.objects.active = obj
    bpy.ops.object.modifier_apply(modifier=mod.name)


def tune_textures_and_materials(slug: str):
    for img in bpy.data.images:
        if img.source not in ("FILE", "GENERATED") or img.size[0] == 0:
            continue
        w, h = img.size[0], img.size[1]
        if w > 512 or h > 512:
            scale = min(512.0 / float(w), 512.0 / float(h))
            nw = max(64, int(round(w * scale)))
            nh = max(64, int(round(h * scale)))
            img.scale(nw, nh)

    is_fence = slug == "modular_chainlink_fence"
    for mat in bpy.data.materials:
        if not mat.use_nodes or mat.node_tree is None:
            continue
        if is_fence:
            mat.blend_method = "CLIP"
            if hasattr(mat, "alpha_threshold"):
                mat.alpha_threshold = 0.45
        for node in mat.node_tree.nodes:
            if node.type == "BSDF_PRINCIPLED":
                metal_inp = node.inputs.get("Metallic")
                is_metal = False
                if metal_inp is not None and not metal_inp.is_linked:
                    is_metal = metal_inp.default_value >= 0.25
                spec_inp = node.inputs.get("Specular IOR Level") or node.inputs.get("Specular")
                if spec_inp is not None and not is_metal:
                    spec_inp.default_value = min(spec_inp.default_value, 0.30)
                rough_inp = node.inputs.get("Roughness")
                if rough_inp is not None and not rough_inp.is_linked and not is_metal:
                    rough_inp.default_value = max(rough_inp.default_value, 0.80)


def process_model(model_dir: Path) -> tuple[str, int, int, tuple[float, float, float], float]:
    slug = model_dir.name
    gltf_files = list(model_dir.glob("*.gltf")) + list(model_dir.glob("*.glb"))
    if not gltf_files:
        raise RuntimeError(f"No glTF found in {model_dir}")
    gltf_path = gltf_files[0]

    clear_scene()
    bpy.ops.import_scene.gltf(filepath=str(gltf_path))
    obj = prepare_and_join_meshes(slug)
    budget = 850 if slug in SMALL_PROPS else 1600
    decimate_object(obj, budget)
    tune_textures_and_materials(slug)

    mn, mx = world_bbox(obj)
    dims = (round(mx.x - mn.x, 3), round(mx.y - mn.y, 3), round(mx.z - mn.z, 3))
    tris = tri_count(obj)
    surfs = max(1, len(obj.data.materials))

    out_path = PROPS_OUT_DIR / f"{slug}.glb"
    bpy.ops.object.select_all(action="DESELECT")
    obj.select_set(True)
    bpy.context.view_layer.objects.active = obj
    bpy.ops.export_scene.gltf(
        filepath=str(out_path),
        export_format="GLB",
        use_selection=True,
        export_materials="EXPORT",
        export_image_format="AUTO",
        export_jpeg_quality=85,
        export_apply=True,
    )
    kb = out_path.stat().st_size / 1024.0
    return slug, tris, surfs, dims, kb


def build_shipping_container() -> tuple[str, int, int, tuple[float, float, float], float]:
    clear_scene()
    L, W, H = 6.06, 2.44, 2.59

    # Create base box + corrugated side/roof ribs + corner posts + rear doors
    parts = []

    def add_box(name: str, sx: float, sy: float, sz: float, lx: float, ly: float, lz: float):
        bpy.ops.mesh.primitive_cube_add(size=1.0, location=(lx, ly, lz))
        ob = bpy.context.object
        ob.name = name
        ob.scale = (sx, sy, sz)
        bpy.ops.object.transform_apply(location=False, rotation=False, scale=True)
        parts.append(ob)

    # Core box slightly recessed so ribs stand proud
    add_box("core", L - 0.12, W - 0.08, H - 0.10, 0.0, 0.0, H * 0.5)

    # 4 corner posts + top/bottom perimeter rails
    post_w = 0.14
    for sx in (-1.0, 1.0):
        for sy in (-1.0, 1.0):
            add_box("post", post_w, post_w, H, sx * (L * 0.5 - post_w * 0.5), sy * (W * 0.5 - post_w * 0.5), H * 0.5)
    for sz in (0.06, H - 0.06):
        for sy in (-1.0, 1.0):
            add_box("rail_x", L, 0.12, 0.12, 0.0, sy * (W * 0.5 - 0.06), sz)
        for sx in (-1.0, 1.0):
            add_box("rail_y", 0.12, W, 0.12, sx * (L * 0.5 - 0.06), 0.0, sz)

    # Corrugated side ribs along X (14 ribs per side) & roof ribs (12 ribs)
    n_ribs = 14
    for i in range(n_ribs):
        rx = -L * 0.42 + (L * 0.84) * (float(i) / float(n_ribs - 1))
        for sy in (-1.0, 1.0):
            add_box(f"srib_{i}", 0.16, 0.05, H - 0.24, rx, sy * (W * 0.5 - 0.025), H * 0.5)
    for i in range(12):
        rx = -L * 0.40 + (L * 0.80) * (float(i) / 11.0)
        add_box(f"rrib_{i}", 0.16, W - 0.24, 0.04, rx, 0.0, H - 0.02)

    # Rear double door panels + 4 vertical locking bars
    add_box("door_seam", 0.04, 0.05, H - 0.22, L * 0.5 - 0.02, 0.0, H * 0.5)
    for dy in (-0.75, -0.30, 0.30, 0.75):
        add_box("lock_bar", 0.05, 0.04, H - 0.30, L * 0.5 - 0.01, dy, H * 0.5)

    bpy.ops.object.select_all(action="DESELECT")
    for p in parts:
        p.select_set(True)
    bpy.context.view_layer.objects.active = parts[0]
    bpy.ops.object.join()
    obj = bpy.context.view_layer.objects.active
    obj.name = "shipping_container_cc0"

    # Cubic UV projection in world meters (3m tile)
    bpy.ops.object.mode_set(mode="EDIT")
    bpy.ops.mesh.select_all(action="SELECT")
    bpy.ops.uv.cube_project(cube_size=2.6)
    bpy.ops.object.mode_set(mode="OBJECT")

    # Material with Poly Haven container_side PBR
    mat = bpy.data.materials.new("MAT_ContainerSide")
    mat.use_nodes = True
    nt = mat.node_tree
    nt.nodes.clear()
    out_n = nt.nodes.new("ShaderNodeOutputMaterial")
    bsdf = nt.nodes.new("ShaderNodeBsdfPrincipled")
    nt.links.new(bsdf.outputs["BSDF"], out_n.inputs["Surface"])

    tex_c = TEX_DIR / "container_side"
    diff_img = bpy.data.images.load(str(tex_c / "container_side_diff.jpg"))
    nor_img = bpy.data.images.load(str(tex_c / "container_side_nor_gl.jpg"))
    arm_img = bpy.data.images.load(str(tex_c / "container_side_arm.jpg"))
    nor_img.colorspace_settings.name = "Non-Color"
    arm_img.colorspace_settings.name = "Non-Color"
    for im in (diff_img, nor_img, arm_img):
        im.scale(512, 512)

    n_diff = nt.nodes.new("ShaderNodeTexImage")
    n_diff.image = diff_img
    nt.links.new(n_diff.outputs["Color"], bsdf.inputs["Base Color"])

    n_arm = nt.nodes.new("ShaderNodeTexImage")
    n_arm.image = arm_img
    sep = nt.nodes.new("ShaderNodeSeparateColor")
    nt.links.new(n_arm.outputs["Color"], sep.inputs["Color"])
    nt.links.new(sep.outputs["Green"], bsdf.inputs["Roughness"])
    nt.links.new(sep.outputs["Blue"], bsdf.inputs["Metallic"])

    n_nor = nt.nodes.new("ShaderNodeTexImage")
    n_nor.image = nor_img
    nmap = nt.nodes.new("ShaderNodeNormalMap")
    nmap.inputs["Strength"].default_value = 0.85
    nt.links.new(n_nor.outputs["Color"], nmap.inputs["Color"])
    nt.links.new(nmap.outputs["Normal"], bsdf.inputs["Normal"])

    spec_inp = bsdf.inputs.get("Specular IOR Level") or bsdf.inputs.get("Specular")
    if spec_inp is not None:
        spec_inp.default_value = 0.35

    obj.data.materials.append(mat)
    mn, mx = world_bbox(obj)
    dims = (round(mx.x - mn.x, 3), round(mx.y - mn.y, 3), round(mx.z - mn.z, 3))
    tris = tri_count(obj)

    out_path = PROPS_OUT_DIR / "shipping_container_cc0.glb"
    bpy.ops.export_scene.gltf(
        filepath=str(out_path),
        export_format="GLB",
        use_selection=True,
        export_materials="EXPORT",
        export_image_format="AUTO",
        export_jpeg_quality=85,
        export_apply=True,
    )
    kb = out_path.stat().st_size / 1024.0
    return "shipping_container_cc0", tris, 1, dims, kb


def main():
    PROPS_OUT_DIR.mkdir(parents=True, exist_ok=True)
    only = set()
    if "--" in sys.argv:
        idx = sys.argv.index("--")
        only = {a.strip() for a in sys.argv[idx + 1:] if a.strip()}
    rows = []
    for mdir in sorted(RAW_MODELS_DIR.iterdir()):
        if mdir.is_dir():
            if only and mdir.name not in only:
                continue
            rows.append(process_model(mdir))
    if not only or "shipping_container_cc0" in only:
        rows.append(build_shipping_container())

    print("\n=== CC0 PROPS BLENDER OPTIMIZATION SUMMARY ===")
    print(f"{'SLUG':<32} | {'TRIS':>6} | {'SURF':>4} | {'SIZE (X, Y, Z) m':<24} | {'KB':>7}")
    print("-" * 86)
    for slug, tris, surfs, dims, kb in rows:
        print(f"{slug:<32} | {tris:>6} | {surfs:>4} | {str(dims):<24} | {kb:>7.1f}")
    print(f"Total GLBs exported: {len(rows)}")


if __name__ == "__main__":
    main()
