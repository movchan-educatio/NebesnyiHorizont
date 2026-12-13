"""Premium detail pass for the cleaned CC0 weapon pods.

Run (Blender 5.x, background) on the fresh outputs of
build_cc0_weapons.py (running it twice would double the detail parts):
  blender --background --python tools/build_cc0_weapons_detail.py -- <weapons_dir>

Design notes (v3, after the v2 cradle-plate experiment read as a glued-on
black box): keep the clean CC0 silhouettes, spend the budget on surface
richness instead of chunky add-on geometry.
  * Textured PBR materials from tools/generate_weapon_textures.py
    (worn gunmetal / polymer sets, 512px, shared by all three pods).
    Shotgun ships without UVs, so it gets a Smart UV projection here.
  * Smooth-by-angle shading on the original meshes.
  * Only small, silhouette-safe detail: low-profile reflex optic with
    emissive lens, muzzle brake sleeve ending exactly at MuzzlePoint,
    shotgun heat shield + left-side shell saddle + pump ribs, MG
    handguard ribs / foregrip / folded bipod / ejector plate, GL40
    drum rim rings / leaf sight / stock pad. Detail meshes use plain
    factor materials matched to the textured averages.

Coordinates are the cleaned-pod Blender frame: forward +Y, up +Z,
right +X, origin at the receiver top. MuzzlePoint positions preserved.
"""

import bpy
import math
import os
import sys


# ---------------------------------------------------------------- materials
def principled(mat):
    if mat.node_tree is None:
        mat.use_nodes = True
    if mat.node_tree is None:
        mat.node_tree = bpy.data.node_groups.new(mat.name + "_nodes", "ShaderNodeTree")
    for node in mat.node_tree.nodes:
        if node.type == "BSDF_PRINCIPLED":
            return node
    bsdf = mat.node_tree.nodes.new("ShaderNodeBsdfPrincipled")
    out = mat.node_tree.nodes.new("ShaderNodeOutputMaterial")
    mat.node_tree.links.new(bsdf.outputs["BSDF"], out.inputs["Surface"])
    return bsdf


def plain_mat(name, rgb, metallic, roughness, emission=None, strength=1.0):
    m = bpy.data.materials.new(name)
    bsdf = principled(m)
    bsdf.inputs["Base Color"].default_value = (*rgb, 1.0)
    bsdf.inputs["Metallic"].default_value = metallic
    bsdf.inputs["Roughness"].default_value = roughness
    if emission is not None:
        for key in ("Emission Color", "Emission"):
            if key in bsdf.inputs:
                bsdf.inputs[key].default_value = (*emission, 1.0)
                break
        if "Emission Strength" in bsdf.inputs:
            bsdf.inputs["Emission Strength"].default_value = strength
    return m


def textured_mat(name, weapons_dir, prefix, metallic, roughness_factor):
    m = bpy.data.materials.new(name)
    bsdf = principled(m)
    bsdf.inputs["Metallic"].default_value = metallic
    bsdf.inputs["Roughness"].default_value = roughness_factor
    tree = m.node_tree
    coord = tree.nodes.new("ShaderNodeTexCoord")
    mapping = tree.nodes.new("ShaderNodeMapping")
    rep = 3.0 if prefix == "gunmetal" else 2.0
    mapping.inputs["Scale"].default_value = (rep, rep, rep)
    tree.links.new(coord.outputs["UV"], mapping.inputs["Vector"])

    def add_image(suffix, non_color=False):
        path = os.path.join(weapons_dir, f"tex_{prefix}_{suffix}.png")
        if not os.path.exists(path):
            return None
        tex = tree.nodes.new("ShaderNodeTexImage")
        tex.image = bpy.data.images.load(path)
        if non_color:
            tex.image.colorspace_settings.name = "Non-Color"
        tree.links.new(mapping.outputs["Vector"], tex.inputs["Vector"])
        return tex

    albedo = add_image("albedo")
    if albedo is not None:
        tree.links.new(albedo.outputs["Color"], bsdf.inputs["Base Color"])
    rough = add_image("rough", non_color=True)
    if rough is not None:
        tree.links.new(rough.outputs["Color"], bsdf.inputs["Roughness"])
    normal_tex = add_image("normal", non_color=True)
    if normal_tex is not None:
        normal_node = tree.nodes.new("ShaderNodeNormalMap")
        normal_node.inputs["Strength"].default_value = 0.55
        tree.links.new(normal_tex.outputs["Color"], normal_node.inputs["Color"])
        tree.links.new(normal_node.outputs["Normal"], bsdf.inputs["Normal"])
    return m


MATS = {}


def build_materials(weapons_dir):
    # Textured sets for the original meshes (shared across all pods).
    MATS["GunmetalTex"] = textured_mat("GunmetalTex", weapons_dir, "gunmetal", 0.88, 1.0)
    MATS["BarrelSteelTex"] = textured_mat("BarrelSteelTex", weapons_dir, "gunmetal", 0.95, 0.62)
    MATS["PolymerTex"] = textured_mat("PolymerTex", weapons_dir, "polymer", 0.0, 1.0)
    # Plain factors for the small modeled detail parts.
    MATS["Gunmetal"] = plain_mat("Gunmetal", (0.035, 0.038, 0.042), 0.88, 0.42)
    MATS["BarrelSteel"] = plain_mat("BarrelSteel", (0.060, 0.065, 0.072), 0.95, 0.34)
    MATS["Polymer"] = plain_mat("Polymer", (0.016, 0.017, 0.018), 0.0, 0.72)
    MATS["Olive"] = plain_mat("Olive", (0.030, 0.042, 0.020), 0.3, 0.6)
    MATS["Brass"] = plain_mat("Brass", (0.42, 0.27, 0.07), 1.0, 0.3)
    MATS["ShellRed"] = plain_mat("ShellRed", (0.07, 0.008, 0.006), 0.1, 0.5)
    MATS["Lens"] = plain_mat("LensTeal", (0.004, 0.05, 0.055), 0.2, 0.12,
                             emission=(0.0, 0.35, 0.38), strength=0.7)


def remap_materials(mesh_obj, mapping):
    me = mesh_obj.data
    for i, slot_mat in enumerate(list(me.materials)):
        if slot_mat is None:
            continue
        new = mapping.get(slot_mat.name)
        if new is not None:
            me.materials[i] = new


def gl40_textured_gunmetal(mesh_obj):
    """Keep the CreativeTrio palette texture, add metallic/roughness."""
    me = mesh_obj.data
    for i, slot_mat in enumerate(list(me.materials)):
        if slot_mat is None or slot_mat.node_tree is None:
            continue
        image = None
        for node in slot_mat.node_tree.nodes:
            if node.type == "TEX_IMAGE" and node.image is not None:
                image = node.image
                break
        if image is None:
            continue
        new = bpy.data.materials.new("GL40_GunmetalTex")
        bsdf = principled(new)
        tex = new.node_tree.nodes.new("ShaderNodeTexImage")
        tex.image = image
        new.node_tree.links.new(tex.outputs["Color"], bsdf.inputs["Base Color"])
        bsdf.inputs["Metallic"].default_value = 0.5
        bsdf.inputs["Roughness"].default_value = 0.46
        me.materials[i] = new


# ---------------------------------------------------------------- primitives
def _finish(obj, mat, bevel=0.0012):
    if mat is not None:
        obj.data.materials.append(mat)
    if bevel > 0 and obj.type == "MESH":
        bpy.context.view_layer.objects.active = obj
        obj.select_set(True)
        mod = obj.modifiers.new("bev", "BEVEL")
        mod.width = bevel
        mod.segments = 2
        mod.limit_method = "ANGLE"
        try:
            bpy.ops.object.modifier_apply(modifier=mod.name)
        except Exception:
            pass
        obj.select_set(False)
    return obj


def box(name, loc, dims, mat, rot=(0.0, 0.0, 0.0), bevel=0.0012):
    bpy.ops.mesh.primitive_cube_add(location=loc, rotation=rot)
    obj = bpy.context.active_object
    obj.name = name
    obj.dimensions = dims
    bpy.context.view_layer.objects.active = obj
    obj.select_set(True)
    bpy.ops.object.transform_apply(location=False, rotation=False, scale=True)
    obj.select_set(False)
    return _finish(obj, mat, bevel)


def cyl(name, loc, radius, depth, mat, rot=(0.0, 0.0, 0.0), verts=24, bevel=0.0008):
    bpy.ops.mesh.primitive_cylinder_add(vertices=verts, radius=radius, depth=depth,
                                        location=loc, rotation=rot)
    obj = bpy.context.active_object
    obj.name = name
    return _finish(obj, mat, bevel)


def torus(name, loc, major, minor, mat, rot=(0.0, 0.0, 0.0)):
    bpy.ops.mesh.primitive_torus_add(major_radius=major, minor_radius=minor,
                                     major_segments=28, minor_segments=10,
                                     location=loc, rotation=rot)
    obj = bpy.context.active_object
    obj.name = name
    return _finish(obj, mat, bevel=0.0)


def join_by_material(objects):
    groups = {}
    for obj in objects:
        groups.setdefault(obj.data.materials[0].name, []).append(obj.name)
    for mat_name, names in groups.items():
        live = [bpy.data.objects[n] for n in names if n in bpy.data.objects]
        if not live:
            print("JOIN SKIP missing", mat_name, names)
            continue
        for obj in live:
            obj.select_set(True)
        bpy.context.view_layer.objects.active = live[0]
        if len(live) > 1:
            bpy.ops.object.join()
        joined = bpy.context.active_object
        joined.name = "Detail_" + mat_name.replace(" ", "_")
        joined.select_set(False)
        print("JOINED", joined.name, "from", len(live))


# ------------------------------------------------------------------- detail
def add_optic(detail, optic_y, rail_z):
    gm, bs, po = MATS["Gunmetal"], MATS["BarrelSteel"], MATS["Polymer"]
    detail.append(box("OpticBase", (0, optic_y, rail_z + 0.004), (0.022, 0.052, 0.007), gm))
    detail.append(box("OpticHousing", (0, optic_y, rail_z + 0.019), (0.026, 0.044, 0.024), po))
    detail.append(cyl("OpticTube", (0, optic_y + 0.016, rail_z + 0.021), 0.0115, 0.018, gm,
                      rot=(math.pi / 2, 0, 0)))
    detail.append(cyl("OpticLens", (0, optic_y + 0.026, rail_z + 0.021), 0.009, 0.003,
                      MATS["Lens"], rot=(math.pi / 2, 0, 0), bevel=0.0))


def add_muzzle_brake(detail, muzzle_y, axis_z, radius, length):
    gm, bs = MATS["Gunmetal"], MATS["BarrelSteel"]
    detail.append(cyl("MuzzleBrake", (0, muzzle_y - length / 2, axis_z), radius, length, gm,
                      rot=(math.pi / 2, 0, 0), verts=20))
    for f in (0.25, 0.55, 0.82):
        detail.append(torus("BrakeRing", (0, muzzle_y - length * f, axis_z),
                            radius + 0.0008, 0.002, bs, rot=(math.pi / 2, 0, 0)))


def detail_shotgun(detail):
    gm, bs, po, br, red = (MATS["Gunmetal"], MATS["BarrelSteel"], MATS["Polymer"],
                           MATS["Brass"], MATS["ShellRed"])
    add_optic(detail, optic_y=0.115, rail_z=-0.014)
    add_muzzle_brake(detail, 0.42, -0.0177, 0.0105, 0.052)
    # Thin heat shield over the barrel.
    detail.append(box("HeatShield", (0, 0.235, -0.0095), (0.023, 0.24, 0.0035), gm, bevel=0.0008))
    # Shell saddle on the LEFT of the receiver (visible in profile/FPV).
    detail.append(box("ShellPlate", (-0.0175, -0.005, -0.052), (0.005, 0.115, 0.027), gm))
    for yy in (-0.042, -0.005, 0.032):
        detail.append(cyl("ShellHull", (-0.0215, yy, -0.052), 0.0062, 0.038, red,
                          rot=(math.pi / 2, 0, 0), verts=16, bevel=0.0))
        detail.append(cyl("ShellBase", (-0.0215, yy - 0.021, -0.052), 0.0066, 0.006, br,
                          rot=(math.pi / 2, 0, 0), verts=16, bevel=0.0))


def detail_mg(detail):
    gm, bs, po = MATS["Gunmetal"], MATS["BarrelSteel"], MATS["Polymer"]
    add_optic(detail, optic_y=0.105, rail_z=-0.022)
    add_muzzle_brake(detail, 0.48, -0.0487, 0.0085, 0.048)
    for yy in (0.245, 0.285, 0.325, 0.365):
        rib = torus("HandguardRib", (0, yy, -0.048), 0.0235, 0.0026, gm,
                    rot=(math.pi / 2, 0, 0))
        rib.scale = (1.0, 1.0, 1.12)
        detail.append(rib)
    detail.append(cyl("Foregrip", (0, 0.312, -0.096), 0.0115, 0.058, po,
                      rot=(math.radians(14), 0, 0)))
    detail.append(box("ForegripBase", (0, 0.318, -0.068), (0.020, 0.030, 0.010), gm))
    for sx in (-1, 1):
        detail.append(cyl("BipodLeg", (sx * 0.017, 0.335, -0.060), 0.0032, 0.13, bs,
                          rot=(math.pi / 2, 0, 0), verts=12, bevel=0.0))
        detail.append(box("BipodFoot", (sx * 0.017, 0.278, -0.060), (0.010, 0.016, 0.007), po))
    detail.append(box("BipodPivot", (0, 0.272, -0.058), (0.040, 0.014, 0.010), gm))
    detail.append(box("MagPlate", (0, 0.188, -0.194), (0.027, 0.046, 0.008), po))
    detail.append(box("EjectPlate", (0.0155, 0.055, -0.036), (0.004, 0.052, 0.019), bs))
    detail.append(cyl("ChargingHandle", (0.020, 0.085, -0.030), 0.0035, 0.016, gm,
                      rot=(0, math.pi / 2, 0), verts=12, bevel=0.0))


def detail_gl40(detail):
    gm, bs, po = MATS["Gunmetal"], MATS["BarrelSteel"], MATS["Polymer"]
    add_optic(detail, optic_y=0.125, rail_z=-0.006)
    add_muzzle_brake(detail, 0.2775, -0.0443, 0.024, 0.055)
    for yy in (-0.028, 0.052):
        detail.append(torus("DrumRim", (0, yy, -0.063), 0.058, 0.006, gm,
                            rot=(math.pi / 2, 0, 0)))
    detail.append(box("LeafSight", (0, 0.175, 0.004), (0.006, 0.010, 0.030), bs))
    detail.append(box("StockPad", (0, -0.128, -0.086), (0.034, 0.014, 0.072), po,
                      rot=(math.radians(24), 0, 0)))


JOBS = [
    ("weapon_shotgun.glb", detail_shotgun,
     {"Metal": "BarrelSteelTex", "DarkMetal": "GunmetalTex",
      "Black": "PolymerTex", "Wood": "PolymerTex"}),
    ("weapon_mg.glb", detail_mg,
     {"Main": "GunmetalTex", "MainDark": "PolymerTex", "MainLight": "BarrelSteelTex"}),
    ("weapon_gl40.glb", detail_gl40, None),
]


def smooth_mesh(obj):
    bpy.context.view_layer.objects.active = obj
    obj.select_set(True)
    try:
        bpy.ops.object.shade_smooth_by_angle(angle=math.radians(35))
    except Exception:
        try:
            bpy.ops.object.shade_smooth()
            mod = obj.modifiers.new("EdgeSplit", "EDGE_SPLIT")
            mod.split_angle = math.radians(35)
            bpy.ops.object.modifier_apply(modifier=mod.name)
        except Exception as exc:
            print("SMOOTH FAIL", obj.name, exc)
    obj.select_set(False)


def ensure_uv(obj):
    if obj.data.uv_layers:
        return
    bpy.context.view_layer.objects.active = obj
    obj.select_set(True)
    bpy.ops.object.mode_set(mode="EDIT")
    bpy.ops.mesh.select_all(action="SELECT")
    bpy.ops.uv.smart_project(angle_limit=math.radians(66), island_margin=0.02)
    bpy.ops.object.mode_set(mode="OBJECT")
    obj.select_set(False)
    print("UV_GENERATED", obj.name)


def process(path, weapons_dir):
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.import_scene.gltf(filepath=path)
    build_materials(weapons_dir)
    mesh_objs = [o for o in bpy.context.scene.objects if o.type == "MESH"]
    detail = []
    fname = os.path.basename(path)
    fn = next(j[1] for j in JOBS if j[0] == fname)
    fn(detail)
    join_by_material(detail)
    for obj in mesh_objs:
        ensure_uv(obj)
        smooth_mesh(obj)
    remap = next(j[2] for j in JOBS if j[0] == fname)
    if remap:
        mapping = {k: MATS[v] for k, v in remap.items()}
        for obj in mesh_objs:
            remap_materials(obj, mapping)
    else:
        for obj in mesh_objs:
            gl40_textured_gunmetal(obj)
    bpy.ops.export_scene.gltf(filepath=path, export_format="GLB",
                              export_apply=True, export_yup=True,
                              export_cameras=False, export_lights=False)
    print("DETAIL_DONE", fname)


def main():
    argv = sys.argv[sys.argv.index("--") + 1:]
    weapons_dir = os.path.abspath(argv[0])
    for fname, _, _ in JOBS:
        process(os.path.join(weapons_dir, fname), weapons_dir)
    print("DETAIL_ALL_DONE")


main()
