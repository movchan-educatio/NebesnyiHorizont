"""Optimize the six newly authored GLBs for Godot 4 (Blender 5.2 headless).

Usage (run this file WITH Blender; the script never launches Blender/Godot):
    blender --background --factory-startup --python tools/optimize_new_assets.py

Infantry: collapse every rigid part into the single skinned mesh, attach the
parts to their nearest bone, and expose a bone-parented ``MuzzlePoint``.
Weapons: merge static meshes that share an animated/root ancestor while
keeping animated objects separate, and expose both muzzle empty names.
"""
import os
import sys
import traceback

import bpy
from mathutils import Matrix, Vector

# Cyrillic paths in log lines must not kill a headless Blender on cp1252.
if hasattr(sys.stdout, "reconfigure"):
    sys.stdout.reconfigure(encoding="utf-8", errors="replace")
if hasattr(sys.stderr, "reconfigure"):
    sys.stderr.reconfigure(encoding="utf-8", errors="replace")

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), ".."))
INPUT_DIR = r"C:\Users\USER_UA\Desktop\Нові 3Д моделі"

# (input file, output path relative to ROOT, weapon empty name hint)
INFANTRY_JOBS = (
    ("assault_infantry_godot4.glb",
     os.path.join("Assets", "combat", "infantry_assault.glb"), "Weapon_assault"),
    ("heavy_gunner_godot4.glb",
     os.path.join("Assets", "combat", "infantry_heavy.glb"), "Weapon_heavy"),
    ("sniper_recon_godot4.glb",
     os.path.join("Assets", "combat", "infantry_sniper.glb"), "Weapon_sniper"),
)

WEAPON_JOBS = (
    ("fpv_payload_gl_40mm_gunmetal.glb",
     os.path.join("Assets", "weapons", "drone_launcher.glb")),
    ("fpv_payload_lmg_762_gunmetal.glb",
     os.path.join("Assets", "weapons", "drone_mg.glb")),
    ("fpv_payload_shotgun_12g_gunmetal.glb",
     os.path.join("Assets", "weapons", "drone_shotgun.glb")),
)

# In Blender after glTF import (+Z forward, +Y up), forward is -Y and up is +Z.
# The barrel tip is the minimum-Y vertex cluster in WORLD space (measured in REST pose).
MUZZLE_TIP_Y_TOLERANCE = 0.02  # metres


# --------------------------------------------------------------------------- #
# Small helpers
# --------------------------------------------------------------------------- #
def log(tag, *parts):
    print("[%s]" % tag, " ".join(str(p) for p in parts), flush=True)


def xyz(v):
    return tuple(round(float(x), 4) for x in v)


def has_animation(ob):
    ad = ob.animation_data
    return ad is not None and (ad.action is not None or len(ad.nla_tracks) > 0)


def animation_counts():
    actions = len(bpy.data.actions)
    tracks = sum(len(o.animation_data.nla_tracks)
                 for o in bpy.data.objects if o.animation_data is not None)
    return actions, tracks


def ensure_object_mode():
    active = bpy.context.object
    if active is not None and active.mode != 'OBJECT':
        bpy.ops.object.mode_set(mode='OBJECT')


def single_user_mesh(ob):
    """Never bake a transform into a mesh datablock shared with another object."""
    if ob.data is not None and ob.data.users > 1:
        ob.data = ob.data.copy()


def join_objects(objects, active=None):
    ensure_object_mode()
    objs = [o for o in objects if o is not None
            and bpy.context.view_layer.objects.get(o.name) is not None]
    if not objs:
        return None
    bpy.ops.object.select_all(action='DESELECT')
    for ob in objs:
        ob.hide_set(False)
        ob.select_set(True)
    target = active if active in objs else objs[0]
    bpy.context.view_layer.objects.active = target
    bpy.ops.object.join()
    return bpy.context.view_layer.objects.active


def export_glb(out_path, extra):
    """Export GLB, silently dropping parameters this Blender build lacks."""
    kwargs = dict(export_format='GLB', use_selection=False, export_yup=True,
                  export_cameras=False, export_lights=False, export_apply=False)
    kwargs.update(extra)
    supported = {p.identifier for p in bpy.ops.export_scene.gltf.get_rna_type().properties}
    dropped = sorted(k for k in kwargs if k not in supported)
    if dropped:
        log("EXPORT", "unsupported params skipped:", dropped)
    bpy.ops.export_scene.gltf(filepath=out_path,
                              **{k: v for k, v in kwargs.items() if k in supported})


def scene_stats():
    meshes = [o for o in bpy.context.scene.objects if o.type == 'MESH']
    slots = sum(len(o.data.materials) for o in meshes if o.data is not None)
    verts = sum(len(o.data.vertices) for o in meshes if o.data is not None)
    return len(meshes), slots, verts


def all_descendants(ob):
    result = []

    def walk(cur):
        for child in cur.children:
            result.append(child)
            walk(child)

    walk(ob)
    return result


def find_weapon_empty(hint):
    exact = bpy.data.objects.get(hint)
    if exact is not None:
        return exact
    for ob in bpy.data.objects:
        if "weapon_" in ob.name.lower():
            return ob
    return None


def bone_name_for(ob, arm):
    """Nearest ancestor attached directly to the armature by a bone."""
    cur = ob
    while cur is not None:
        if (cur.parent == arm and cur.parent_type == 'BONE' and cur.parent_bone):
            return cur.parent_bone
        cur = cur.parent
    if "Hips" in arm.data.bones:
        return "Hips"
    return next(iter(arm.data.bones.keys()), None)


def weapon_mount_bone(arm, weapon_empty, rigid_meshes):
    if "WeaponMount" in arm.data.bones:
        return "WeaponMount"
    # Older exports sometimes name the mount differently; reuse the bone that
    # actually drives the weapon subtree before falling back to the body root.
    for ob in ([weapon_empty] if weapon_empty else []) + list(rigid_meshes):
        cur = ob
        while cur is not None:
            if (cur.parent == arm and cur.parent_type == 'BONE' and cur.parent_bone):
                return cur.parent_bone
            cur = cur.parent
    for fallback in ("Hips", "Pelvis", "Root"):
        if fallback in arm.data.bones:
            return fallback
    return next(iter(arm.data.bones.keys()), None)


def barrel_tip_world(weapon_empty):
    """Mean of the minimum-Y vertices (world space, -Y forward in Blender) of the weapon."""
    if weapon_empty is None:
        return None, None
    inv = weapon_empty.matrix_world.inverted()
    best = []
    min_y = 1.0e30
    for mesh in all_descendants(weapon_empty):
        if mesh.type != 'MESH' or mesh.data is None:
            continue
        to_local = inv @ mesh.matrix_world
        for vert in mesh.data.vertices:
            world = weapon_empty.matrix_world @ (to_local @ vert.co)
            y = world.y
            if y < min_y - 1.0e-9:
                min_y = y
                best = [world]
            elif y <= min_y + MUZZLE_TIP_Y_TOLERANCE:
                best.append(world)
    if not best:
        return None, None
    tip = sum(best, Vector((0.0, 0.0, 0.0))) / float(len(best))
    return tip, min_y


# --------------------------------------------------------------------------- #
# Material compaction (textures are never discarded)
# --------------------------------------------------------------------------- #
def principled_node(mat):
    if mat is None or not mat.use_nodes or mat.node_tree is None:
        return None
    for node in mat.node_tree.nodes:
        if node.type == 'BSDF_PRINCIPLED':
            return node
    return None


def linked_image(bsdf, socket_name):
    socket = bsdf.inputs.get(socket_name) if bsdf is not None else None
    if socket is None or not socket.is_linked:
        return None
    for link in socket.links:
        node = link.from_node
        if node.type == 'TEX_IMAGE' and node.image is not None:
            return node.image
    return None


def material_signature(mat):
    """Two materials are interchangeable only if ALL their images and their
    base colour / roughness / metallic inputs are identical."""
    bsdf = principled_node(mat)
    if bsdf is None:
        # Unknown shader graph: keep it, never risk losing a texture.
        return ("__unique__", mat.name if mat else "__none__")

    base = linked_image(bsdf, "Base Color")

    def scalar(name):
        sock = bsdf.inputs.get(name)
        if sock is None or sock.is_linked:
            return ("linked", name)
        return round(float(sock.default_value), 6)

    base_sock = bsdf.inputs.get("Base Color")
    base_col = None
    if base is None and base_sock is not None and not base_sock.is_linked:
        base_col = tuple(round(float(c), 4) for c in base_sock.default_value)

    images = tuple(sorted(
        (node.image.name, node.image.filepath)
        for node in mat.node_tree.nodes
        if node.type == 'TEX_IMAGE' and node.image is not None
    ))
    return (
        ("image", base.name, base.filepath) if base is not None else ("color", base_col),
        scalar("Roughness"),
        scalar("Metallic"),
        images,
    )


def dedupe_materials(ob):
    if ob is None or ob.data is None or not ob.data.materials:
        return 0
    for slot in ob.material_slots:
        if slot.link == 'OBJECT':
            slot.link = 'DATA'
    mats = list(ob.data.materials)
    seen = {}
    keepers = []
    old_to_new = {}
    for index, mat in enumerate(mats):
        sig = material_signature(mat)
        if sig in seen:
            old_to_new[index] = seen[sig]
        else:
            new_index = len(keepers)
            keepers.append(mat)
            seen[sig] = new_index
            old_to_new[index] = new_index
    removed = len(mats) - len(keepers)
    if removed <= 0:
        return 0
    ob.data.materials.clear()
    for mat in keepers:
        ob.data.materials.append(mat)
    for poly in ob.data.polygons:
        poly.material_index = old_to_new.get(poly.material_index, 0)
    log("MAT", "merged", removed, "duplicate material(s);", len(keepers), "left")
    return removed


# --------------------------------------------------------------------------- #
# Infantry
# --------------------------------------------------------------------------- #
def cleanup_empties(keep_names):
    for ob in list(bpy.data.objects):
        if ob.type != 'EMPTY':
            continue
        if ob.name in keep_names or ob.name.lower().startswith("infantry_"):
            continue
        if has_animation(ob) or ob.children:
            continue  # still a live pivot / parent of something
        log("CLEAN", "removed empty", ob.name)
        bpy.data.objects.remove(ob, do_unlink=True)


def optimize_infantry(src_path, out_path, weapon_empty_name):
    log("INF", "input", src_path)
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.import_scene.gltf(filepath=src_path)
    ensure_object_mode()

    # Helper icospheres ship with some exports; they are not part of the rig.
    for ob in list(bpy.data.objects):
        if (ob.type == 'MESH' and ob.name.lower().startswith("icosphere")
                and ob.parent is None):
            log("INF", "removed helper", ob.name)
            bpy.data.objects.remove(ob, do_unlink=True)

    arms = [o for o in bpy.context.scene.objects if o.type == 'ARMATURE']
    if not arms:
        raise RuntimeError("no ARMATURE in " + src_path)
    arm = max(arms, key=lambda a: len(a.data.bones))
    skinned = [o for o in bpy.context.scene.objects
               if o.type == 'MESH' and any(m.type == 'ARMATURE' for m in o.modifiers)]
    if not skinned:
        raise RuntimeError("no skinned MESH in " + src_path)
    skinned_ob = max(skinned, key=lambda o: len(o.data.vertices))
    log("INF", "armature", arm.name, "bones", len(arm.data.bones),
        "skinned mesh", skinned_ob.name)

    # TRUE rest pose: every bone-parented world matrix is now the bind matrix.
    arm.data.pose_position = 'REST'
    bpy.context.view_layer.update()

    weapon_empty = find_weapon_empty(weapon_empty_name)
    log("INF", "weapon empty", weapon_empty.name if weapon_empty else "MISSING")
    tip_world, min_y = barrel_tip_world(weapon_empty)
    muzzle_local = None
    if tip_world is not None:
        muzzle_local = weapon_empty.matrix_world.inverted() @ tip_world
        log("INF", "barrel tip world", xyz(tip_world),
            "weapon-local", xyz(muzzle_local), "min world Y", round(min_y, 4))

    mount_bone = weapon_mount_bone(arm, weapon_empty, [])
    mp = bpy.data.objects.get("MuzzlePoint")
    if mp is None or mp.type != 'EMPTY':
        mp = bpy.data.objects.new("MuzzlePoint", None)
        bpy.context.scene.collection.objects.link(mp)
    mp.empty_display_type = 'SPHERE'
    mp.empty_display_size = 0.05
    mp.parent = arm
    mp.parent_type = 'BONE' if mount_bone else 'OBJECT'
    mp.parent_bone = mount_bone if mount_bone else ""
    mp.matrix_parent_inverse = Matrix.Identity(4)
    if tip_world is not None:
        mp.matrix_world = Matrix.Translation(tip_world)
    elif weapon_empty is not None:
        mp.matrix_world = weapon_empty.matrix_world.copy()
    bpy.context.view_layer.update()
    log("INF", "MuzzlePoint bone", mount_bone,
        "bone-local", xyz(mp.matrix_basis.translation),
        "world", xyz(mp.matrix_world.translation))

    # Bake every rigid part into the skinned mesh's local space and bind it
    # rigidly (weight 1.0) to the bone it was originally attached to.
    rigid = [o for o in bpy.context.scene.objects
             if o.type == 'MESH' and o != skinned_ob]
    for ob in rigid:
        bone_name = bone_name_for(ob, arm)
        single_user_mesh(ob)
        rel_mat = skinned_ob.matrix_world.inverted() @ ob.matrix_world
        ob.data.transform(rel_mat)
        ob.parent = None
        ob.matrix_parent_inverse = Matrix.Identity(4)
        ob.matrix_world = skinned_ob.matrix_world.copy()
        ob.vertex_groups.clear()
        vg = ob.vertex_groups.new(name=bone_name)
        count = len(ob.data.vertices)
        if count:
            vg.add(list(range(count)), 1.0, 'REPLACE')
        if not any(m.type == 'ARMATURE' and m.object == arm for m in ob.modifiers):
            mod = ob.modifiers.new(name="Armature", type='ARMATURE')
            mod.object = arm
    log("INF", "converted rigid meshes", len(rigid))

    joined = join_objects([skinned_ob] + rigid, active=skinned_ob)
    if joined is None:
        raise RuntimeError("object.join() produced no mesh for " + src_path)
    for mod in joined.modifiers:
        if mod.type == 'ARMATURE':
            mod.use_vertex_groups = True
            mod.use_bone_envelopes = False
    dedupe_materials(joined)

    cleanup_empties({"MuzzlePoint"})

    # Back to POSE before export so animations and NLA strips survive.
    arm.data.pose_position = 'POSE'
    bpy.context.view_layer.update()

    os.makedirs(os.path.dirname(out_path), exist_ok=True)
    export_glb(out_path, dict(
        export_animations=True,
        export_skins=True,
        export_nla_strips=True,
        export_optimize_animation_size=False,
        export_draco_mesh_compression_enable=False,
    ))
    meshes, slots, verts = scene_stats()
    actions, tracks = animation_counts()
    log("INF", "SUMMARY", os.path.basename(out_path),
        "bones", len(arm.data.bones), "meshes", meshes, "vertices", verts,
        "material_slots", slots, "distinct_materials", len(bpy.data.materials),
        "actions", actions, "nla_tracks", tracks,
        "MuzzlePoint bone-local", xyz(mp.matrix_basis.translation),
        "muzzle weapon-local", xyz(muzzle_local) if muzzle_local else None)


# --------------------------------------------------------------------------- #
# Weapons
# --------------------------------------------------------------------------- #
def find_root_object():
    roots = [o for o in bpy.context.scene.objects if o.parent is None]

    def mesh_descendants(ob):
        return sum(1 for d in all_descendants(ob) if d.type == 'MESH')

    preferred = [r for r in roots
                 if r.name.lower().startswith(("fpv", "mount_cradle"))]
    candidates = preferred or roots
    if not candidates:
        return None
    return max(candidates, key=lambda r: (mesh_descendants(r), r.type == 'EMPTY'))


def optimize_weapon(src_path, out_path):
    log("WPN", "input", src_path)
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.import_scene.gltf(filepath=src_path)
    ensure_object_mode()

    muzzle_src = bpy.data.objects.get("Muzzle_Point")
    if muzzle_src is None:
        muzzle_src = next((o for o in bpy.data.objects
                           if o.type == 'EMPTY' and "muzzle" in o.name.lower()), None)
    if muzzle_src is None:
        log("WPN", "WARNING: no muzzle empty found in", src_path)
    else:
        # Object.copy() keeps the exact parent + matrix_basis/parent_inverse.
        for name in ("Muzzle_Point", "MuzzlePoint"):
            if bpy.data.objects.get(name) is not None:
                continue
            dup = muzzle_src.copy()
            dup.name = name
            bpy.context.scene.collection.objects.link(dup)
            log("WPN", "muzzle alias", name, "parent",
                dup.parent.name if dup.parent else None,
                "local", xyz(dup.matrix_basis.translation))

    animated = [o for o in bpy.context.scene.objects if has_animation(o)]
    animated_set = set(animated)
    meshes = [o for o in bpy.context.scene.objects if o.type == 'MESH']
    root = find_root_object()
    log("WPN", "root", root.name if root else "MISSING",
        "meshes", len(meshes), "animated objects", len(animated))

    # Static meshes belong to the nearest animated object (or to the root).
    groups = {}
    for mesh in meshes:
        if mesh in animated_set:
            continue  # animated meshes stay as their own object
        anc = None
        cur = mesh
        while cur is not None:
            if cur in animated_set or (root is not None and cur is root):
                anc = cur
                break
            cur = cur.parent
        if anc is None:
            anc = root
        if anc is None or anc is mesh:
            continue
        groups.setdefault(anc, []).append(mesh)

    for anc, members in groups.items():
        if len(members) < 2:
            continue
        for mesh in members:
            single_user_mesh(mesh)
            rel = anc.matrix_world.inverted() @ mesh.matrix_world
            mesh.data.transform(rel)
            mesh.parent = anc
            mesh.matrix_parent_inverse = Matrix.Identity(4)
            mesh.matrix_basis = Matrix.Identity(4)
        joined = join_objects(members, active=members[0])
        if joined is not None:
            joined.name = anc.name + "_Mesh"
            joined.data.name = joined.name + "Data"
            log("WPN", "merged", len(members), "meshes ->", joined.name)

    cleanup_empties({"Muzzle_Point", "MuzzlePoint"})

    os.makedirs(os.path.dirname(out_path), exist_ok=True)
    export_glb(out_path, dict(
        export_animations=True,
        export_nla_strips=True,
        export_optimize_animation_size=False,
        export_draco_mesh_compression_enable=False,
    ))
    mesh_count, slots, verts = scene_stats()
    actions, tracks = animation_counts()
    muzzle = bpy.data.objects.get("Muzzle_Point") or bpy.data.objects.get("MuzzlePoint")
    log("WPN", "SUMMARY", os.path.basename(out_path),
        "meshes", mesh_count, "vertices", verts, "material_slots", slots,
        "animated objects", len(animated), "actions", actions,
        "nla_tracks", tracks,
        "Muzzle_Point world", xyz(muzzle.matrix_world.translation) if muzzle else None,
        "local", xyz(muzzle.matrix_basis.translation) if muzzle else None)


# --------------------------------------------------------------------------- #
# Entry point
# --------------------------------------------------------------------------- #
def main():
    failures = []
    total = len(INFANTRY_JOBS) + len(WEAPON_JOBS)

    for filename, rel_out, hint in INFANTRY_JOBS:
        src = os.path.join(INPUT_DIR, filename)
        out = os.path.join(ROOT, rel_out)
        try:
            if not os.path.isfile(src):
                raise FileNotFoundError(src)
            optimize_infantry(src, out, hint)
        except Exception:
            failures.append(filename)
            log("ERROR", "infantry", filename)
            traceback.print_exc()

    for filename, rel_out in WEAPON_JOBS:
        src = os.path.join(INPUT_DIR, filename)
        out = os.path.join(ROOT, rel_out)
        try:
            if not os.path.isfile(src):
                raise FileNotFoundError(src)
            optimize_weapon(src, out)
        except Exception:
            failures.append(filename)
            log("ERROR", "weapon", filename)
            traceback.print_exc()

    log("DONE", "jobs", total, "ok", total - len(failures),
        "failed", len(failures), failures)
    if failures:
        raise SystemExit(1)


if __name__ == "__main__":
    main()
