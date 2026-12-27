"""Build a lightweight, high-craft tactical UAV launch catapult GLB matching the
reference tripod/rail launcher for fixed-wing drones and gliders.

Output: Assets/Models/Operator/fixed_wing_catapult.glb

Coordinate convention:
  Blender: +Y = launch forward, +Z = up, +X = right, origin at ground (0, 0, 0).
  Godot (glTF Y-up): -Z = launch forward, +Y = up, +X = right.

Animated/runtime node contract under CatapultRoot:
  - RailTrackOrigin: positioned at rail start (Blender (0, -1.65, 0.82)),
    pitched +20 deg upward along launch direction. In Godot, local -Z runs up
    the rail from s=0.0 to s=3.80 m.
  - RailTrackOrigin/LaunchCarriage: sliding cradle sled. Move local Z from
    -0.72 m (start) to -3.48 m (release bumper) during catapult launch.
  - RailTrackOrigin/LaunchCarriage/AircraftMount: top surface of rubber saddle
    (local +Y = 0.082 m in Godot) where the fixed-wing fuselage belly rests.
  - RailTrackOrigin/BungeeAnchorFront: positioned at front pulley (s=3.68 m).
  - RailTrackOrigin/BungeeAnchorFront/BungeeCords: unit-length (1.0 m) twin
    bungee cords extending backward (+Z in Godot / -Y in Blender); scale along
    local Z by `(3.68 - carriage_s)` to animate elastic contraction cleanly.
"""

import math
import os
import bmesh
import bpy
import mathutils

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), ".."))
OUT_GLB = os.path.join(ROOT, "Assets", "Models", "Operator", "fixed_wing_catapult.glb")

RAIL_PITCH_DEG = 20.0
RAIL_PITCH_RAD = math.radians(RAIL_PITCH_DEG)
RAIL_START_Y = -1.65
RAIL_START_Z = 0.82
RAIL_LENGTH = 3.80
RAIL_HALF_W = 0.145
CARRIAGE_START_S = 0.72
BUNGEE_FRONT_S = 3.68


def make_mat(name, color, metallic=0.0, roughness=0.5, emission=None, emission_strength=0.0):
    mat = bpy.data.materials.new(name=name)
    mat.use_nodes = True
    bsdf = mat.node_tree.nodes.get("Principled BSDF")
    bsdf.inputs["Base Color"].default_value = (*color, 1.0)
    bsdf.inputs["Metallic"].default_value = metallic
    bsdf.inputs["Roughness"].default_value = roughness
    if emission is not None and emission_strength > 0.0:
        bsdf.inputs["Emission Color"].default_value = (*emission, 1.0)
        bsdf.inputs["Emission Strength"].default_value = emission_strength
    return mat


def add_box_bm(bm, center, size, rot_euler=(0.0, 0.0, 0.0), bevel_w=0.0):
    sx, sy, sz = size
    ret = bmesh.ops.create_cube(bm, size=1.0)
    verts = ret["verts"]
    mat_scale = mathutils.Matrix.Diagonal((sx, sy, sz, 1.0))
    mat_rot = mathutils.Euler(rot_euler, "XYZ").to_matrix().to_4x4()
    mat_tr = mathutils.Matrix.Translation(center)
    bmesh.ops.transform(bm, matrix=mat_tr @ mat_rot @ mat_scale, verts=verts)
    if bevel_w > 0.0:
        edges = list({e for v in verts for e in v.link_edges})
        bmesh.ops.bevel(bm, geom=edges, offset=bevel_w, segments=1, affect="EDGES", clamp_overlap=True)


def add_strut_bm(bm, p0, p1, radius, segs=10, cap_ends=True):
    v0 = mathutils.Vector(p0)
    v1 = mathutils.Vector(p1)
    diff = v1 - v0
    length = diff.length
    if length < 1e-5:
        return
    ret = bmesh.ops.create_cone(
        bm,
        cap_ends=cap_ends,
        cap_tris=False,
        segments=segs,
        radius1=radius,
        radius2=radius,
        depth=length,
    )
    z_axis = mathutils.Vector((0.0, 0.0, 1.0))
    quat = z_axis.rotation_difference(diff.normalized())
    mid = (v0 + v1) * 0.5
    xf = mathutils.Matrix.Translation(mid) @ quat.to_matrix().to_4x4()
    bmesh.ops.transform(bm, matrix=xf, verts=ret["verts"])


def finalize_mesh(name, bm, mat, parent, loc=(0.0, 0.0, 0.0), rot=(0.0, 0.0, 0.0), smooth=False):
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    mesh = bpy.data.meshes.new(name + "_Mesh")
    bm.to_mesh(mesh)
    bm.free()
    if smooth:
        for p in mesh.polygons:
            p.use_smooth = True
    obj = bpy.data.objects.new(name, mesh)
    bpy.context.collection.objects.link(obj)
    obj.parent = parent
    obj.location = loc
    obj.rotation_euler = rot
    if mat is not None:
        obj.data.materials.append(mat)
    return obj


def rail_world_pt(s, x=0.0, local_z=0.0):
    """Map rail-local (x, s, local_z) to world (Blender) coordinates."""
    cp = math.cos(RAIL_PITCH_RAD)
    sp = math.sin(RAIL_PITCH_RAD)
    wy = RAIL_START_Y + s * cp - local_z * sp
    wz = RAIL_START_Z + s * sp + local_z * cp
    return mathutils.Vector((x, wy, wz))


def main():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    os.makedirs(os.path.dirname(OUT_GLB), exist_ok=True)

    mat_black = make_mat("Catapult_FrameBlack", (0.045, 0.052, 0.062), metallic=0.68, roughness=0.42)
    mat_alloy = make_mat("Catapult_RailAlloy", (0.42, 0.46, 0.50), metallic=0.86, roughness=0.28)
    mat_yellow = make_mat("Catapult_AccentYellow", (0.88, 0.62, 0.05), metallic=0.14, roughness=0.35)
    mat_rubber = make_mat("Catapult_RubberPad", (0.025, 0.028, 0.032), metallic=0.0, roughness=0.88)
    mat_bungee = make_mat("Catapult_BungeeCord", (0.08, 0.095, 0.075), metallic=0.04, roughness=0.76)
    mat_box = make_mat("Catapult_ReleaseBox", (0.055, 0.068, 0.058), metallic=0.22, roughness=0.52)
    mat_led = make_mat("Catapult_StatusLED", (0.95, 0.72, 0.08), metallic=0.0, roughness=0.25,
                       emission=(1.0, 0.74, 0.12), emission_strength=2.2)

    root = bpy.data.objects.new("CatapultRoot", None)
    bpy.context.collection.objects.link(root)

    # Empty tilted along rail axis so local +Y (Godot -Z) runs straight up the rails
    rail_origin = bpy.data.objects.new("RailTrackOrigin", None)
    bpy.context.collection.objects.link(rail_origin)
    rail_origin.parent = root
    rail_origin.location = (0.0, RAIL_START_Y, RAIL_START_Z)
    rail_origin.rotation_euler = (RAIL_PITCH_RAD, 0.0, 0.0)

    # --- 1. Twin Rail Frame (Black Structural Box Beams + Rungs + Pulley Head) ---
    bm_frame = bmesh.new()
    bm_alloy = bmesh.new()
    bm_yellow = bmesh.new()
    bm_rubber = bmesh.new()

    # Main black side rails + brushed alloy top sliding guide tracks
    for side in (-1.0, 1.0):
        rx = side * RAIL_HALF_W
        add_box_bm(bm_frame, (rx, RAIL_LENGTH * 0.5, -0.008), (0.038, RAIL_LENGTH, 0.046), bevel_w=0.004)
        # Outer C-channel stiffener flange
        add_box_bm(bm_frame, (rx + side * 0.018, RAIL_LENGTH * 0.5, -0.024), (0.012, RAIL_LENGTH - 0.06, 0.018), bevel_w=0.002)
        # Brushed aluminum top sliding rail strip
        add_box_bm(bm_alloy, (rx, RAIL_LENGTH * 0.5, 0.019), (0.028, RAIL_LENGTH - 0.04, 0.010), bevel_w=0.002)
        # Yellow safety/alignment end caps
        add_box_bm(bm_yellow, (rx, 0.018, 0.0), (0.044, 0.036, 0.054), bevel_w=0.004)
        add_box_bm(bm_yellow, (rx, RAIL_LENGTH - 0.018, 0.0), (0.044, 0.036, 0.054), bevel_w=0.004)

    # Ladder cross-rungs along the entire rail (like the reference image!)
    n_rungs = 11
    for i in range(n_rungs):
        s = 0.14 + (RAIL_LENGTH - 0.28) * (i / (n_rungs - 1))
        add_box_bm(bm_frame, (0.0, s, -0.018), (RAIL_HALF_W * 2.0 - 0.02, 0.026, 0.024), bevel_w=0.003)

    # Center low guide trough / bungee channel bar
    add_box_bm(bm_frame, (0.0, RAIL_LENGTH * 0.5, -0.026), (0.062, RAIL_LENGTH - 0.14, 0.014), bevel_w=0.002)

    # Rear winch/tension anchor block + yellow tension crank
    add_box_bm(bm_frame, (0.0, 0.09, -0.004), (RAIL_HALF_W * 2.0 + 0.02, 0.10, 0.056), bevel_w=0.005)
    add_strut_bm(bm_alloy, (-0.11, 0.09, -0.004), (0.11, 0.09, -0.004), 0.014, segs=12)
    add_box_bm(bm_yellow, (RAIL_HALF_W + 0.035, 0.09, -0.004), (0.024, 0.045, 0.045), bevel_w=0.004)

    # Front pulley block & twin machined steel rollers + heavy rubber bumper stops
    add_box_bm(bm_frame, (0.0, BUNGEE_FRONT_S + 0.04, 0.0), (RAIL_HALF_W * 2.0 + 0.04, 0.14, 0.062), bevel_w=0.005)
    add_strut_bm(bm_alloy, (-RAIL_HALF_W, BUNGEE_FRONT_S, 0.005), (RAIL_HALF_W, BUNGEE_FRONT_S, 0.005), 0.013, segs=14)
    for bx in (-0.048, 0.048):
        add_strut_bm(bm_alloy, (bx - 0.014, BUNGEE_FRONT_S, 0.005), (bx + 0.014, BUNGEE_FRONT_S, 0.005), 0.028, segs=16)
    # Rubber end-stop bumpers catching the carriage at s=3.56
    for side in (-1.0, 1.0):
        add_box_bm(bm_rubber, (side * RAIL_HALF_W, 3.57, 0.036), (0.042, 0.058, 0.048), bevel_w=0.006)

    finalize_mesh("Catapult_RailFrame", bm_frame, mat_black, rail_origin)
    finalize_mesh("Catapult_RailTracks", bm_alloy, mat_alloy, rail_origin, smooth=True)
    finalize_mesh("Catapult_RailAccents", bm_yellow, mat_yellow, rail_origin)
    finalize_mesh("Catapult_Bumpers", bm_rubber, mat_rubber, rail_origin)

    # --- 2. Ground Tripod / Twin A-Frame Folding Legs (World Space under CatapultRoot) ---
    bm_legs = bmesh.new()
    bm_leg_yellow = bmesh.new()
    bm_feet = bmesh.new()

    # Rear A-frame legs (s=0.45) splayed wide to ground z=0.0
    rear_s = 0.48
    rear_y_foot = rail_world_pt(rear_s, 0.0, 0.0).y - 0.34
    rear_x_foot = 0.72
    # Front A-frame legs (s=2.35) splayed wide to ground z=0.0
    front_s = 2.38
    front_y_foot = rail_world_pt(front_s, 0.0, 0.0).y + 0.24
    front_x_foot = 0.84

    for side in (-1.0, 1.0):
        # Rear leg tube + mounting gusset + foot pad
        p_top_r = rail_world_pt(rear_s, side * (RAIL_HALF_W + 0.015), -0.028)
        p_bot_r = mathutils.Vector((side * rear_x_foot, rear_y_foot, 0.022))
        add_strut_bm(bm_legs, p_top_r, p_bot_r, 0.021, segs=12)
        # Yellow locking collar near top joint and lower telescoping clamp
        p_col_r1 = p_top_r.lerp(p_bot_r, 0.14)
        p_col_r2 = p_top_r.lerp(p_bot_r, 0.78)
        add_strut_bm(bm_leg_yellow, p_top_r.lerp(p_bot_r, 0.09), p_col_r1, 0.027, segs=12)
        add_strut_bm(bm_leg_yellow, p_top_r.lerp(p_bot_r, 0.72), p_col_r2, 0.026, segs=12)
        # Articulated rubber foot plate seated flush at z=0.0
        add_box_bm(bm_feet, (p_bot_r.x, p_bot_r.y, 0.014), (0.11, 0.13, 0.028), bevel_w=0.005)
        add_box_bm(bm_leg_yellow, (p_bot_r.x, p_bot_r.y, 0.032), (0.056, 0.062, 0.018), bevel_w=0.003)

        # Front leg tube + mounting gusset + foot pad
        p_top_f = rail_world_pt(front_s, side * (RAIL_HALF_W + 0.015), -0.028)
        p_bot_f = mathutils.Vector((side * front_x_foot, front_y_foot, 0.022))
        add_strut_bm(bm_legs, p_top_f, p_bot_f, 0.022, segs=12)
        add_strut_bm(bm_leg_yellow, p_top_f.lerp(p_bot_f, 0.08), p_top_f.lerp(p_bot_f, 0.13), 0.028, segs=12)
        add_strut_bm(bm_leg_yellow, p_top_f.lerp(p_bot_f, 0.74), p_top_f.lerp(p_bot_f, 0.79), 0.027, segs=12)
        add_box_bm(bm_feet, (p_bot_f.x, p_bot_f.y, 0.014), (0.12, 0.14, 0.028), bevel_w=0.005)
        add_box_bm(bm_leg_yellow, (p_bot_f.x, p_bot_f.y, 0.032), (0.060, 0.066, 0.018), bevel_w=0.003)

        # Diagonal longitudinal tension brace from rear leg mid -> rail mid, and front leg mid -> rail forward
        p_rmid = p_top_r.lerp(p_bot_r, 0.48)
        p_rbrace = rail_world_pt(1.22, side * RAIL_HALF_W, -0.028)
        add_strut_bm(bm_legs, p_rmid, p_rbrace, 0.013, segs=10)

        p_fmid = p_top_f.lerp(p_bot_f, 0.44)
        p_fbrace = rail_world_pt(1.62, side * RAIL_HALF_W, -0.028)
        add_strut_bm(bm_legs, p_fmid, p_fbrace, 0.013, segs=10)
        p_fbrace2 = rail_world_pt(3.15, side * RAIL_HALF_W, -0.028)
        add_strut_bm(bm_legs, p_top_f.lerp(p_bot_f, 0.36), p_fbrace2, 0.013, segs=10)

    # Horizontal spreader bars between left & right legs (matching reference photo!)
    p_rl = rail_world_pt(rear_s, -(RAIL_HALF_W + 0.015), -0.028).lerp(
        mathutils.Vector((-rear_x_foot, rear_y_foot, 0.022)), 0.72)
    p_rr = rail_world_pt(rear_s, +(RAIL_HALF_W + 0.015), -0.028).lerp(
        mathutils.Vector((+rear_x_foot, rear_y_foot, 0.022)), 0.72)
    add_strut_bm(bm_legs, p_rl, p_rr, 0.014, segs=10)
    # Yellow side brace accents on lower rear triangle (visible right in the reference!)
    add_strut_bm(bm_leg_yellow, p_rl, p_rl.lerp(p_rr, 0.16), 0.018, segs=10)
    add_strut_bm(bm_leg_yellow, p_rr, p_rr.lerp(p_rl, 0.16), 0.018, segs=10)

    p_fl = rail_world_pt(front_s, -(RAIL_HALF_W + 0.015), -0.028).lerp(
        mathutils.Vector((-front_x_foot, front_y_foot, 0.022)), 0.62)
    p_fr = rail_world_pt(front_s, +(RAIL_HALF_W + 0.015), -0.028).lerp(
        mathutils.Vector((+front_x_foot, front_y_foot, 0.022)), 0.62)
    add_strut_bm(bm_legs, p_fl, p_fr, 0.015, segs=10)

    # Center rear stabilizer strut to ground anchor plate
    p_tail_top = rail_world_pt(0.18, 0.0, -0.032)
    p_tail_mid = (p_rl + p_rr) * 0.5
    add_strut_bm(bm_legs, p_tail_top, p_tail_mid, 0.013, segs=10)

    finalize_mesh("Catapult_Legs", bm_legs, mat_black, root, smooth=True)
    finalize_mesh("Catapult_LegAccents", bm_leg_yellow, mat_yellow, root, smooth=True)
    finalize_mesh("Catapult_GroundFeet", bm_feet, mat_rubber, root)

    # --- 3. Side Pneumatic / Trigger Release Control Box (Left Rail Side, as in Reference) ---
    bm_box = bmesh.new()
    bm_led = bmesh.new()
    box_x = -(RAIL_HALF_W + 0.068)
    box_s = 1.12
    add_box_bm(bm_box, (box_x, box_s, -0.008), (0.092, 0.24, 0.125), bevel_w=0.008)
    # Mounting bracket clamping box onto left rail
    add_box_bm(bm_box, (-(RAIL_HALF_W + 0.020), box_s - 0.07, -0.008), (0.036, 0.032, 0.068), bevel_w=0.003)
    add_box_bm(bm_box, (-(RAIL_HALF_W + 0.020), box_s + 0.07, -0.008), (0.036, 0.032, 0.068), bevel_w=0.003)
    # Armed status indicator lamp on back face of release box
    add_box_bm(bm_led, (box_x, box_s - 0.122, 0.022), (0.032, 0.010, 0.016), bevel_w=0.002)

    finalize_mesh("Catapult_ReleaseBox", bm_box, mat_box, rail_origin)
    finalize_mesh("Catapult_StatusLED", bm_led, mat_led, rail_origin)

    # --- 4. Animated Sliding Launch Carriage (Parented to RailTrackOrigin) ---
    carriage = bpy.data.objects.new("LaunchCarriage", None)
    bpy.context.collection.objects.link(carriage)
    carriage.parent = rail_origin
    carriage.location = (0.0, CARRIAGE_START_S, 0.0)

    bm_car = bmesh.new()
    bm_car_pad = bmesh.new()
    bm_car_yel = bmesh.new()

    # Main sled plate spanning across twin rails
    add_box_bm(bm_car, (0.0, 0.0, 0.032), (RAIL_HALF_W * 2.0 + 0.076, 0.34, 0.022), bevel_w=0.004)
    # Side roller guides hugging the rails
    for side in (-1.0, 1.0):
        gx = side * (RAIL_HALF_W + 0.026)
        add_box_bm(bm_car, (gx, 0.0, 0.004), (0.022, 0.32, 0.052), bevel_w=0.003)
        # Yellow guide roller bushings (front & rear)
        for dy in (-0.115, 0.115):
            add_strut_bm(bm_car_yel, (gx - 0.016, dy, 0.006), (gx + 0.016, dy, 0.006), 0.014, segs=12)
        # Angled cradle support towers holding fuselage belly cleanly
        add_box_bm(bm_car, (side * 0.088, 0.015, 0.058), (0.028, 0.22, 0.044),
                   rot_euler=(0.0, side * math.radians(-16.0), 0.0), bevel_w=0.004)
        # Rubber cushioned saddle pads on top of cradle
        add_box_bm(bm_car_pad, (side * 0.082, 0.015, 0.079), (0.036, 0.23, 0.016),
                   rot_euler=(0.0, side * math.radians(-16.0), 0.0), bevel_w=0.004)

    # Rear launch push-lug (engages belly hook/fuselage aft, keeps rear prop totally clear)
    add_box_bm(bm_car_yel, (0.0, -0.145, 0.068), (0.048, 0.026, 0.068), bevel_w=0.004)
    # Center bungee hook shackle on front of carriage
    add_box_bm(bm_car_yel, (0.0, 0.175, 0.020), (0.112, 0.036, 0.028), bevel_w=0.004)

    finalize_mesh("Carriage_Chassis", bm_car, mat_black, carriage)
    finalize_mesh("Carriage_Pads", bm_car_pad, mat_rubber, carriage)
    finalize_mesh("Carriage_Accents", bm_car_yel, mat_yellow, carriage, smooth=True)

    # AircraftMount marker right on top of the rubber saddles
    mount = bpy.data.objects.new("AircraftMount", None)
    bpy.context.collection.objects.link(mount)
    mount.parent = carriage
    mount.location = (0.0, 0.02, 0.082)

    # --- 5. Dynamic Elastic Bungee Cords (Anchored at Front Pulley, Unit-Length 1.0 m Aft) ---
    bungee_anchor = bpy.data.objects.new("BungeeAnchorFront", None)
    bpy.context.collection.objects.link(bungee_anchor)
    bungee_anchor.parent = rail_origin
    bungee_anchor.location = (0.0, BUNGEE_FRONT_S, 0.015)

    bm_bun = bmesh.new()
    # Two parallel braided bungee cords from y=0.0 (pulley) to y=-1.0 (1.0 m toward carriage)
    for bx in (-0.048, 0.048):
        add_strut_bm(bm_bun, (bx, 0.0, 0.0), (bx, -1.0, 0.0), 0.0095, segs=10, cap_ends=True)
    finalize_mesh("BungeeCords", bm_bun, mat_bungee, bungee_anchor, smooth=True)

    bpy.context.view_layer.update()

    # Export clean, compact GLB
    bpy.ops.object.select_all(action="DESELECT")
    for obj in bpy.context.scene.objects:
        if obj.type in {"MESH", "EMPTY"}:
            obj.select_set(True)
    bpy.context.view_layer.objects.active = root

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
    print(f"[CATAPULT_GLB] Exported {OUT_GLB} ({os.path.getsize(OUT_GLB)} bytes)")


if __name__ == "__main__":
    main()
