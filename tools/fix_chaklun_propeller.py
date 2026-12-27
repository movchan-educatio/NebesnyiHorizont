"""Replace the stub rear turbine/glow cap on chaklun_jet.glb with a proper
animated 4-blade scimitar pusher propeller under `propeller_rear` Empty pivot.

Coordinate convention in chaklun_jet.glb (Blender):
  +Y = nose, -Y = tail, +Z = up, +X = right.
After glTF Y-up export to Godot:
  -Z = nose, +Z = tail, +Y = up, +X = right.
Spinning `propeller_rear` around Godot local +Z rotates the blades in XY plane.
"""

import math
import os
import bmesh
import bpy
import mathutils

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), ".."))
SRC_GLB = os.path.join(ROOT, "Assets", "Drones", "ua_norm", "chaklun_jet.glb")
OUT_GLB = SRC_GLB


def set_smooth(mesh):
    for poly in mesh.polygons:
        poly.use_smooth = True


def add_lathe_mesh(name, profile_ry, segs, mat, parent, loc=(0.0, 0.0, 0.0)):
    """Create a Y-axis lathe mesh from list of (radius, y) pairs with clean UVs."""
    bm = bmesh.new()
    uv_layer = bm.loops.layers.uv.new("UVMap")
    rings = []
    for r, y in profile_ry:
        if r <= 1e-5:
            v = bm.verts.new((0.0, y, 0.0))
            rings.append([v])
        else:
            ring = []
            for s in range(segs):
                a = 2.0 * math.pi * s / segs
                ring.append(bm.verts.new((r * math.cos(a), y, r * math.sin(a))))
            rings.append(ring)

    for i in range(len(rings) - 1):
        r0 = rings[i]
        r1 = rings[i + 1]
        v0_t = i / max(1, len(rings) - 1)
        v1_t = (i + 1) / max(1, len(rings) - 1)
        if len(r0) == 1 and len(r1) > 1:
            c = r0[0]
            for s in range(segs):
                sn = (s + 1) % segs
                try:
                    f = bm.faces.new((c, r1[sn], r1[s]))
                    for loop in f.loops:
                        loop[uv_layer].uv = (s / segs, v1_t)
                except ValueError:
                    pass
        elif len(r1) == 1 and len(r0) > 1:
            c = r1[0]
            for s in range(segs):
                sn = (s + 1) % segs
                try:
                    f = bm.faces.new((r0[s], r0[sn], c))
                    for loop in f.loops:
                        loop[uv_layer].uv = (s / segs, v0_t)
                except ValueError:
                    pass
        elif len(r0) > 1 and len(r1) > 1:
            for s in range(segs):
                sn = (s + 1) % segs
                try:
                    f = bm.faces.new((r0[s], r0[sn], r1[sn], r1[s]))
                    u0 = s / segs
                    u1 = (s + 1) / segs
                    f.loops[0][uv_layer].uv = (u0, v0_t)
                    f.loops[1][uv_layer].uv = (u1, v0_t)
                    f.loops[2][uv_layer].uv = (u1, v1_t)
                    f.loops[3][uv_layer].uv = (u0, v1_t)
                except ValueError:
                    pass

    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    mesh = bpy.data.meshes.new(name + "_Mesh")
    bm.to_mesh(mesh)
    bm.free()
    set_smooth(mesh)
    obj = bpy.data.objects.new(name, mesh)
    bpy.context.collection.objects.link(obj)
    obj.parent = parent
    obj.location = loc
    if mat is not None:
        obj.data.materials.append(mat)
    return obj


def _airfoil_section(chord, thickness, n_side=6):
    """Closed cambered NACA-4412-like section centered near 35% chord.
    Returns list of (u_chord, v_thick) around the perimeter.
    """
    pts = []
    # Upper surface: leading edge (x=0) -> trailing edge (x=1)
    for i in range(n_side + 1):
        beta = math.pi * i / n_side
        x = 0.5 * (1.0 - math.cos(beta))
        yt = 5.0 * thickness * (
            0.2969 * math.sqrt(max(x, 0.0))
            - 0.1260 * x
            - 0.3516 * x * x
            + 0.2843 * x * x * x
            - 0.1015 * x * x * x * x
        )
        # Gentle camber
        yc = 0.045 * chord * 4.0 * x * (1.0 - x)
        u = (x - 0.35) * chord
        pts.append((u, yc + yt))
    # Lower surface: trailing edge -> leading edge (skip duplicated endpoints)
    for i in range(n_side - 1, 0, -1):
        beta = math.pi * i / n_side
        x = 0.5 * (1.0 - math.cos(beta))
        yt = 5.0 * thickness * (
            0.2969 * math.sqrt(max(x, 0.0))
            - 0.1260 * x
            - 0.3516 * x * x
            + 0.2843 * x * x * x
            - 0.1015 * x * x * x * x
        )
        yc = 0.045 * chord * 4.0 * x * (1.0 - x)
        u = (x - 0.35) * chord
        pts.append((u, yc - yt * 0.78))
    return pts


def _blade_station_params(t):
    """Return (r, chord, thickness, pitch_rad, sweep_tan, axial_y) for t in [0, 1]."""
    r_root = 0.026
    r_tip = 0.168
    r = r_root + (r_tip - r_root) * t

    # Realistic scimitar pusher blade chord distribution
    if t < 0.12:
        # Cylindrical root cuff smoothly flaring into airfoil
        u = t / 0.12
        chord = 0.016 + 0.017 * (3.0 * u * u - 2.0 * u * u * u)
    elif t < 0.52:
        u = (t - 0.12) / 0.40
        chord = 0.033 + 0.011 * math.sin(u * math.pi * 0.5)
    else:
        u = (t - 0.52) / 0.48
        chord = 0.044 * (1.0 - 0.58 * (u ** 1.45))
        if t > 0.94:
            ut = (t - 0.94) / 0.06
            chord *= max(0.28, math.cos(ut * math.pi * 0.44))

    thickness = 0.0082 * (1.0 - 0.68 * (t ** 0.72)) + 0.0014
    # Helical twist: high pitch at root, flatter pitch at tip
    pitch_deg = 36.0 * (1.0 - t) + 16.0 * t
    pitch_rad = math.radians(pitch_deg)
    # Subtle scimitar sweep (gentle forward belly, swept-back tip)
    sweep_tan = 0.005 * math.sin(t * math.pi) - 0.015 * (t ** 2.2)
    # Slight aft rake so blades clear the exhaust petals cleanly
    axial_y = -0.006 * t
    return r, chord, thickness, pitch_rad, sweep_tan, axial_y


def build_blade_segment(name, angle_rad, t_values, cap_start, cap_end, mat, parent):
    """Build one sculpted propeller blade segment (body or safety tip) in local XZ plane."""
    bm = bmesh.new()
    uv_layer = bm.loops.layers.uv.new("UVMap")
    dir_r = mathutils.Vector((math.cos(angle_rad), 0.0, math.sin(angle_rad)))
    # Tangential vector in XZ plane (direction of blade rotation)
    dir_tan = mathutils.Vector((-math.sin(angle_rad), 0.0, math.cos(angle_rad)))
    dir_ax = mathutils.Vector((0.0, 1.0, 0.0))  # +Y forward, -Y aft

    rings = []
    for t in t_values:
        r, chord, thickness, pitch_rad, sweep_tan, axial_y = _blade_station_params(t)
        sec = _airfoil_section(chord, thickness, n_side=6)
        cp = math.cos(pitch_rad)
        sp = math.sin(pitch_rad)
        center = dir_r * r + dir_tan * sweep_tan + dir_ax * axial_y
        ring = []
        for u_c, v_t in sec:
            # Twist section in the (tangential, axial) plane
            tan_off = u_c * cp - v_t * sp
            ax_off = u_c * sp + v_t * cp
            pos = center + dir_tan * tan_off + dir_ax * ax_off
            ring.append(bm.verts.new(pos))
        rings.append((t, ring))

    n_pts = len(rings[0][1])
    for i in range(len(rings) - 1):
        t0, r0 = rings[i]
        t1, r1 = rings[i + 1]
        for j in range(n_pts):
            jn = (j + 1) % n_pts
            f = bm.faces.new((r0[j], r0[jn], r1[jn], r1[j]))
            u0 = j / n_pts
            u1 = (j + 1) / n_pts
            f.loops[0][uv_layer].uv = (u0 * 2.0, t0 * 2.5)
            f.loops[1][uv_layer].uv = (u1 * 2.0, t0 * 2.5)
            f.loops[2][uv_layer].uv = (u1 * 2.0, t1 * 2.5)
            f.loops[3][uv_layer].uv = (u0 * 2.0, t1 * 2.5)

    if cap_start:
        f_start = bm.faces.new(list(reversed(rings[0][1])))
        for loop in f_start.loops:
            loop[uv_layer].uv = (0.5, 0.0)
    if cap_end:
        # Rounded tip cap with center vertex nudged slightly outward along dir_r
        last_t, last_ring = rings[-1]
        center_pos = sum((v.co for v in last_ring), mathutils.Vector()) / len(last_ring)
        tip_v = bm.verts.new(center_pos + dir_r * 0.004)
        for j in range(n_pts):
            jn = (j + 1) % n_pts
            f = bm.faces.new((last_ring[j], last_ring[jn], tip_v))
            for loop in f.loops:
                loop[uv_layer].uv = (0.5, 1.0)

    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    mesh = bpy.data.meshes.new(name + "_Mesh")
    bm.to_mesh(mesh)
    bm.free()
    set_smooth(mesh)
    obj = bpy.data.objects.new(name, mesh)
    bpy.context.collection.objects.link(obj)
    obj.parent = parent
    if mat is not None:
        obj.data.materials.append(mat)
    return obj


def add_hub_bolts(parent, mat):
    """Add 4 machined hex/socket clamping bolts around the prop hub aft shoulder."""
    bm = bmesh.new()
    uv_layer = bm.loops.layers.uv.new("UVMap")
    for k in range(4):
        a = math.radians(45.0 + 90.0 * k)
        bx = 0.025 * math.cos(a)
        bz = 0.025 * math.sin(a)
        res = bmesh.ops.create_cone(
            bm,
            cap_ends=True,
            cap_tris=False,
            segments=8,
            radius1=0.0042,
            radius2=0.0038,
            depth=0.010,
        )
        rot = mathutils.Matrix.Rotation(math.radians(90.0), 4, "X")
        trans = mathutils.Matrix.Translation((bx, -0.012, bz))
        bmesh.ops.transform(bm, matrix=trans @ rot, verts=res["verts"])
    for f in bm.faces:
        for loop in f.loops:
            loop[uv_layer].uv = (0.5, 0.5)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    mesh = bpy.data.meshes.new("Chaklun_Prop_HubBolts_Mesh")
    bm.to_mesh(mesh)
    bm.free()
    set_smooth(mesh)
    obj = bpy.data.objects.new("Chaklun_Prop_HubBolts", mesh)
    bpy.context.collection.objects.link(obj)
    obj.parent = parent
    if mat is not None:
        obj.data.materials.append(mat)
    return obj


def main():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.import_scene.gltf(filepath=SRC_GLB)

    parent = bpy.data.objects.get("DroneRoot")
    if parent is None:
        parent = next((o for o in bpy.data.objects if o.type == "EMPTY"), None)

    carb_mat = bpy.data.materials.get("Carbon_Weave")
    alloy_mat = bpy.data.materials.get("Machined_Alloy")
    orange_mat = bpy.data.materials.get("Safety_Orange")
    dark_mat = bpy.data.materials.get("Composite_Dark")

    # Remove old flat turbine cylinder & bright orange glow pancake (plus any previous propeller_rear)
    to_remove = []
    for o in list(bpy.data.objects):
        low = o.name.lower()
        if low in ("chaklun_turbine", "chaklun_glow", "chaklun_motorshaft", "propeller_rear") \
                or low.startswith("chaklun_prop_"):
            to_remove.append(o)
    for o in to_remove:
        bpy.data.objects.remove(o, do_unlink=True)

    # Add machined rear motor shaft / collar bridging the nozzle to the propeller hub
    shaft_profile = [
        (0.000, -0.855),
        (0.044, -0.855),
        (0.044, -0.885),
        (0.035, -0.896),
        (0.024, -0.902),
        (0.024, -0.922),
        (0.000, -0.922),
    ]
    add_lathe_mesh("Chaklun_MotorShaft", shaft_profile, 24, alloy_mat, parent)

    # Create animated `propeller_rear` empty pivot aft of exhaust petals (petals end at y=-0.905)
    pivot = bpy.data.objects.new("propeller_rear", None)
    pivot.empty_display_type = "PLAIN_AXES"
    pivot.empty_display_size = 0.08
    bpy.context.collection.objects.link(pivot)
    pivot.parent = parent
    pivot.location = (0.0, -0.926, 0.0)
    pivot.rotation_euler = (0.0, 0.0, 0.0)

    # CNC machined aluminum prop hub
    hub_profile = [
        (0.000, 0.020),
        (0.032, 0.020),
        (0.038, 0.014),
        (0.038, -0.010),
        (0.036, -0.015),
        (0.000, -0.015),
    ]
    add_lathe_mesh("Chaklun_Prop_Hub", hub_profile, 28, alloy_mat, pivot)
    add_hub_bolts(pivot, alloy_mat)

    # Aerodynamic carbon ogive tailcone spinner
    spinner_profile = []
    n_spin = 10
    for i in range(n_spin + 1):
        u = i / n_spin
        y = -0.013 - 0.059 * u
        # Smooth tangent ogive curve
        r = 0.0365 * math.pow(max(1.0 - 0.72 * (u ** 1.65), 0.05), 0.85)
        spinner_profile.append((r, y))
    add_lathe_mesh("Chaklun_Prop_Spinner", spinner_profile, 28, carb_mat or dark_mat, pivot)

    # Machined alloy spinner tip cap
    r_join = spinner_profile[-1][0]
    y_join = spinner_profile[-1][1]
    tip_profile = [
        (r_join * 1.02, y_join + 0.002),
        (r_join * 0.82, y_join - 0.006),
        (r_join * 0.42, y_join - 0.012),
        (0.000, y_join - 0.015),
    ]
    add_lathe_mesh("Chaklun_Prop_SpinnerTip", tip_profile, 20, alloy_mat, pivot)

    # 4 sculpted scimitar carbon pusher blades + safety-orange high-vis tips
    # Resting at 45/135/225/315 deg for clean symmetric framing & ground clearance
    body_ts = [0.0, 0.06, 0.12, 0.22, 0.34, 0.48, 0.62, 0.74, 0.84]
    tip_ts = [0.84, 0.89, 0.94, 0.98, 1.0]
    for k in range(4):
        ang = math.radians(45.0 + 90.0 * k)
        build_blade_segment(
            f"Chaklun_Prop_Blade_{k}",
            ang,
            body_ts,
            cap_start=True,
            cap_end=False,
            mat=carb_mat or dark_mat,
            parent=pivot,
        )
        build_blade_segment(
            f"Chaklun_Prop_Tip_{k}",
            ang,
            tip_ts,
            cap_start=False,
            cap_end=True,
            mat=orange_mat,
            parent=pivot,
        )

    bpy.context.view_layer.update()

    # Export updated GLB
    bpy.ops.object.select_all(action="DESELECT")
    for obj in bpy.context.scene.objects:
        if obj.type in {"MESH", "EMPTY", "ARMATURE"}:
            obj.select_set(True)
    if parent is not None:
        bpy.context.view_layer.objects.active = parent

    bpy.ops.export_scene.gltf(
        filepath=OUT_GLB,
        export_format="GLB",
        use_selection=True,
        export_apply=False,
        export_yup=True,
        export_cameras=False,
        export_lights=False,
        export_animations=False,
    )
    print(f"[CHAKLUN_PROP] Exported {OUT_GLB} ({os.path.getsize(OUT_GLB)} bytes)")


if __name__ == "__main__":
    main()
