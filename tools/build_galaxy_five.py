"""Rebuild only the Galaxy showroom asset with Blender in background mode.
blender -b --factory-startup --python tools/build_galaxy_five.py
Dimensions in millimetres, +Y aft. Geometry is authored independently of the flight model.
"""
from collections import defaultdict
from math import pi, sin, cos, radians, atan2, sqrt, tau
from pathlib import Path
import bpy
import bmesh
from mathutils import Vector as V, Matrix, Quaternion
from mathutils.geometry import tessellate_polygon

root = Path(__file__).resolve().parents[1] / "Assets/UmanFPV"
bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.context.preferences.filepaths.save_version = 0
I = Matrix.Identity(3)
X, Y, Z = (V(v) for v in [(1,0,0),(0,1,0),(0,0,1)])
def rz(a):
    return Matrix.Rotation(a,3,'Z')

def rx(a):
    return Matrix.Rotation(a,3,'X')

def aim(axis):
    return Z.rotation_difference(V(axis).normalized()).to_matrix()

# One draw surface for each physical finish.
palette = {
    "Carbon": ("222833", .35, .32), "Edge": ("454f5c", .67, .31),
    "Alloy": ("454454", .83, .27), "Black": ("1c1e27", .63, .31),
    "Rubber": ("11131b", .08, .56), "Inlay": ("090b13", .15, .49),
    "Steel": ("adb3bb", .9, .23), "Nickel": ("777c8a", .86, .32),
    "Copper": ("ca7642", .79, .29), "Brass": ("c5a165", .84, .24),
    "Solder": ("8e9292", .67, .28), "Board": ("292439", .45, .35),
    "Cord": ("191926", .19, .38), "Clamp": ("484452", .71, .36),
    "Teal": ("287386", .71, .26), "Iris": ("060c15", .18, .08),
    "Galaxy": ("232650", .31, .19), "Blade": ("252a47", .34, .16),
    "Cap": ("292d65", .27, .17), "Panel": ("282855", .36, .21)
}
parts = defaultdict(list)
cache = {}
def emit(mat, verts, faces, pos=(0,0,0), rot=I, bevel=0., smooth=False):
    verts = [V(v) for v in verts]
    faces = list(faces)
    key = None
    if bevel:
        key = (tuple(tuple(v) for v in verts),tuple(tuple(f) for f in faces),bevel)
    if key is not None and key in cache:
        verts, faces, smooth = cache[key]
    elif bevel:
        bm = bmesh.new()
        pts = [bm.verts.new(p) for p in verts]
        for f in faces:
            bm.faces.new([pts[k] for k in f])
        bmesh.ops.recalc_face_normals(bm,faces=list(bm.faces))
        bm.normal_update()
        edges = [e for e in bm.edges if e.is_manifold and e.calc_face_angle() > .44]
        bmesh.ops.bevel(bm,geom=edges,offset=bevel,segments=3,profile=.5,
                        affect='EDGES',clamp_overlap=True)
        bm.normal_update()
        bm.verts.index_update()
        verts = [v.co.copy() for v in bm.verts]
        faces = [[v.index for v in f.verts] for f in bm.faces]
        smooth = True
        bm.free()
        cache[key] = verts, faces, smooth
    parts[mat].append(([V(pos)+rot@p for p in verts],faces,smooth))

def plate(mat, pos, outline, h, bevel=.15, rot=I, holes=()):
    # Triangulate the cap with real through cuts, then soften the machined edges.
    loops = []
    for j, loop in enumerate([outline,*holes]):
        pts = [V((x,y,0)) for x,y in loop]
        area = sum(a.cross(b).z for a,b in zip(pts,pts[1:]+pts[:1]))
        if (area<0) != (j>0):
            pts.reverse()
        loops.append(pts)
    coords = sum(loops,[])
    n = len(coords)
    tris = tessellate_polygon(loops)
    if tris and not isinstance(tris[0][0],int):
        lookup = {tuple(p):i for i,p in enumerate(coords)}
        tris = [[lookup[tuple(p)] for p in t] for t in tris]
    faces = [tuple(reversed(t)) for t in tris]+[tuple(k+n for k in t) for t in tris]
    i = 0
    for loop in loops:
        for a in range(len(loop)):
            b,c = i+a,i+(a+1)%len(loop)
            faces.append((b,c,c+n,b+n))
        i += len(loop)
    emit(mat,[p+Z*z for z in [-h/2,h/2] for p in coords],faces,pos,rot,bevel)

def box(mat, pos, size, bevel=.12, rot=I):
    a,b,h = size
    verts = [(i*a/2,j*b/2,k*h/2) for k in [-1,1] for i,j in [(-1,-1),(1,-1),(1,1),(-1,1)]]
    emit(mat,verts,[(3,2,1,0),(4,5,6,7),(0,1,5,4),(1,2,6,5),(2,3,7,6),(3,0,4,7)],
         pos,rot,min(bevel,min(size)*.48))

def circle(x,y,r,n=16):
    return [(x+r*cos(i*tau/n),y+r*sin(i*tau/n)) for i in range(n)]

def lathe(mat,pos,profile,rot=I,n=48,closed=True,smooth=True):
    vs = [(r*cos(i*tau/n),r*sin(i*tau/n),z) for r,z in profile for i in range(n)]
    faces = []
    for j in range(len(profile) if closed else len(profile)-1):
        a,b = j*n,((j+1)%len(profile))*n
        faces.extend((a+i,a+(i+1)%n,b+(i+1)%n,b+i) for i in range(n))
    if not closed:
        faces.extend([tuple(reversed(range(n))),tuple(range(len(vs)-n,len(vs)))])
    emit(mat,vs,faces,pos,rot,smooth=smooth)

def cyl(mat,p,r,h,rot=I,n=32,b=.05):
    b = min(r*.25,h*.33,b)
    k = h/2
    profile = [(r-b,-k),(r,-k+b),(r,k-b),(r-b,k)] if b else [(r,-k),(r,k)]
    lathe(mat,p,profile,rot,n,False,n>10)

def ring(mat,p,r,w,h,rot=I,n=48):
    b = min(w*.24,h*.24,.12)
    k = h/2
    lathe(mat,p,[(r-b,-k),(r,-k+b),(r,k-b),(r-b,k),(r-w,k),(r-w,-k)],rot,n)

def bolt(p,scale=1,rot=I):
    p = V(p)
    cyl("Black",p,.99*scale,.23*scale,rot,16)
    cyl("Steel",p+rot@Z*.19*scale,.86*scale,.34*scale,rot,16,.11*scale)
    cyl("Inlay",p+rot@Z*.37*scale,.442*scale,.036*scale,rot,6,0)

def rod(mat,a,b,r,n=16):
    a,b = V(a),V(b)
    cyl(mat,(a+b)/2,r,(b-a).length,aim(b-a),n)

def wire(mat,points,r,steps=5,sides=8):
    pts = [V(p) for p in points]
    path = []
    for i in range(len(pts)-1):
        a,b,c,d = pts[max(0,i-1)],pts[i],pts[i+1],pts[min(i+2,len(pts)-1)]
        for j in range(steps):
            t = j/steps
            path.append((2*b+(c-a)*t+(2*a-5*b+4*c-d)*t*t+(-a+3*b-3*c+d)*t**3)*.5)
    path.append(pts[-1])
    vs,fs = [],[]
    u = (path[1]-path[0]).orthogonal().normalized()
    for i,p in enumerate(path):
        tangent = (path[min(i+1,len(path)-1)]-path[max(0,i-1)]).normalized()
        v = tangent.cross(u).normalized()
        u = v.cross(tangent)
        for j in range(sides):
            t = j*tau/sides
            vs.append(p+r*(u*cos(t)+v*sin(t)))
            if i:
                a,b = i*sides+j,i*sides+(j+1)%sides
                fs.append((a-sides,b-sides,b,a))
    emit(mat,vs,fs,smooth=True)

# Main deck with scalloped screw bosses, slotted spine and twin camera rails.
outline = [(0,-50),(4,-50),(5,-51),(6,-56),(7,-57.4),(11,-57.4),(12.8,-56),
           (12.8,-53),(11.4,-50),(11.4,-33),(13.6,-30),(13.6,-26),(11.8,-24),
           (11.8,21),(13.5,24),(13.5,28),(11.6,32),(11.6,50),(13.8,54),
           (13.8,57),(12,59),(8,59),(6,56),(0,56)]
def mirror(poly):
    return poly+[(-x,y) for x,y in poly[-2:0:-1]]

slots = [[(-6,-17),(-6,15),(-4,17),(4,17),(6,15),(6,-17)],
         [(-5,25),(-6,29),(6,29),(5,25)]]
for side in [-1,1]:
    slots += [circle(side*9.6,y,1,12) for y in [-54,-28,26,55]]
plate("Carbon",(0,0,-9.8),mirror(outline),1.65,.19,holes=slots)
for s in [-1,1]:
    for y in [-54,-28,26,55]:
        bolt((s*9.6,y,-8.95),1.72)
        if y!=-54:
            rod("Black",(s*9.6,y,-28),(s*9.6,y,-10.3),1.55)
            for z in [-26.1,-11.4]:
                cyl("Nickel",(s*9.6,y,z),1.7,.64)
    for y1,y2,x in [(-50,-33,11.42),(-24,21,11.82),(32,50,11.62)]:
        box("Teal",(x*s,(y1+y2)*.5,-10.22),(.11,y2-y1,.19),.035)
for y,dy in [(-39.8,14.),(40.3,15.)]:
    box("Black",(0,y,-8.72),(16.,dy,.95),.42)
    box("Panel",(0,y,-8.19),(15.4,dy-.5,.58),.26)
    for x in [-6.6,6.6]:
        bolt((x,y-dy*.5+1.4,-7.88),.64)

bottom = [(0,-62),(9,-62),(12,-60),(12,-36),(13,-32),(17,-30),(18.5,-26),
          (18,-21),(12,-14),(12,11),(19,20),(19,28),(13,31),(12,54),(9,57),(0,57)]
plate("Carbon",(0,0,-28),mirror(bottom),1.85,.22,holes=[
    [(-7,-29),(7,-29),(7,24),(-7,24)], [(-6,35),(6,35),(6,48),(-6,48)]])
for s in [-1,1]:
    # Real curved side plates with an arced cam adjustment slot.
    cheek = [(-61,-28),(-64,-26),(-65.3,-22),(-65,-18),(-63.5,-14.4),
             (-60,-11.6),(-56,-10),(-29,-10),(-27,-12),(-28,-14),(-35,-20),
             (-27,-25),(-27,-28)]
    holes = [[(-48,-12),(-33,-12),(-39,-17),(-46,-16)],
             [(-47,-24),(-39,-21),(-33,-25),(-47,-26)],
             [(-62,-23),(-63,-19),(-61,-15),(-59.4,-15),(-61,-19),(-60,-23)]]
    side_rot = Matrix(((0,0,1),(1,0,0),(0,1,0)))
    plate("Carbon",(s*10.3,0,0),cheek,1.95,.20,side_rot,holes)
    for y,z,r in [(-55,-19,2.9),(-49,-13.4,1.4),(-49,-24.,1.25),(-42,-18.6,.9)]:
        rot = aim(X*s)
        cyl("Alloy",(s*11.6,y,z),r,.84,rot,24,.15)
        bolt((s*12.05,y,z),r*.68,rot)

# Recessed optical stack, tilted up on the pivot.
cam = V((0,-55,-19.5))
optic = rx(radians(80))
box("Black",cam,(18.4,14.6,16.9),2.8,rx(radians(-10)))
for mat,r,z,h in [("Alloy",8.4,6,4.6),("Nickel",7.9,8.2,.46),("Black",7.56,9.2,2.1),
                  ("Teal",7.4,10.3,.42),("Rubber",7.1,10.66,.49),("Inlay",6.65,11,.42)]:
    cyl(mat,cam+optic@Z*z,r,h,optic,64,.18)
for i in range(52):
    R = optic@rz(i*tau/52)
    box("Black",cam+R@V((7.54,0,9.29)),(.21,.34,1.44),.06,R)
for r,z,m in [(6.58,11.22,"Nickel"),(5.87,11.3,"Black"),(4.75,11.38,"Alloy"),(3.94,11.46,"Teal")]:
    ring(m,cam+optic@Z*z,r,.37,.28,optic)
lathe("Iris",cam,[(3.91,11.28),(3.71,11.56),(3.22,11.85),(2.6,12.11),(1.6,12.28),(.46,12.38)],optic,56,False)

# Three exposed board layers, chip packages and cable looms.
for k,z in enumerate([-25.7,-19.8,-13.5]):
    box("Board",(0,0,z),(30.5,34,1.22),.49)
    for s in [-1,1]:
        for end in [-1,1]:
            x,y = s*13.6,end*15.1
            cyl("Black",(x,y,z+1.85),1.39,3.6)
            cyl("Nickel",(x,y,z+2.3),1.45,.51)
            if k==2:
                bolt((x,y,z+3.52),1.16)
        for j in range(6):
            y = j*4.2-10.
            box("Inlay",(s*11.9,y,z+1.46),(4.7,3.62,1.62),.22)
            for pin in range(3):
                box("Solder",(s*14.42,y+pin-1,z+.97),(.79,.48,.66),.09)
            box("Brass",(s*15.25,y,z),(.13,1.44,.36),.035)
box("Alloy",(0,40,-18.7),(18,22,10.9),1.75)
for i in range(8):
    box("Black",(0,32+i*2.1,-13),(16.8,1.04,.81),.21)
for s in [-1,1]:
    for i in range(3):
        z = -19-i*1.53
        wire("Cord",[(s*12,-31,z),(s*16,-25,z-1),(s*(17.4+i*.9),-19,z),
                     (s*(17+i*.85),-6,z+1),(s*16,8,z),(s*13,15,z+2)],.71)
        wire("Cord",[(s*10,4,z+6),(s*14,13,z+4),(s*13,21,z+7),
                     (s*14,32,z+5),(s*9,40,z+1)],.65)
    box("Black",(s*9.4,40,-18.8),(1.3,15,6.6),.4)
    for j in range(6):
        box("Nickel",(s*10.1,35+1.9*j,-18),(.16,.86,.28),.04)

# Rounded sealed pack. The straps follow a closed profile instead of intersecting the wrap.
box("Rubber",(0,-2,-8.04),(22.4,48,1.85),.82)
box("Galaxy",(0,-2,7.45),(21.7,46.6,29.5),2.35)
for y in (-25.28,21.28):
    box("Panel",(0,y,7.4),(18.3,.47,25.5),.22)
def band(y,width,extra,mat):
    vs,fs = [],[]
    for pad,dy in [(0,-1),(0,1),(.46,1),(.46,-1)]:
        for k in range(4):
            for j in range(9):
                t = k*pi/2+j*pi/16
                r = 2.45+pad+extra
                vs.append(((8.5 if k in [0,3] else -8.5)+r*cos(t),
                           y+dy*width/2,7.45+(12.4 if k<2 else -12.4)+r*sin(t)))
    for k in range(4):
        a,b = k*36,(k+1)%4*36
        for i in range(36):
            j = (i+1)%36
            fs.append((a+i,b+i,b+j,a+j))
    emit(mat,vs,fs,smooth=True)
for y in [-15.9,10.5]:
    band(y,5.9,.0,"Rubber")
    band(y,5.35,.39,"Clamp")
    for off in [-2.52,2.52]:
        band(y+off,.19,.51,"Nickel")
    for s in [-1,1]:
        box("Black",(s*11.49,y,-7.4),(2.6,8.1,1.5),.47)
        box("Alloy",(s*11.77,y,4.2),(.43,5.47,8.5),.18)
        box("Nickel",(s*12.01,y,8.32),(.16,5.24,.22),.05)

# Twin mast sockets with compression fittings, heat shrink and domed radomes.
for s in [-1,1]:
    a = V((s*8.6,55,-8.86))
    p = V((1,62,46) if s<0 else (47.5,62,45))
    axis = (p-a).normalized()
    rot = aim(axis)
    rod("Black",a,p,1.13,24)
    for m,d,h,r,n in [("Brass",1.7,4.2,2.22,6),("Nickel",4.,1.,1.91,24),
                      ("Rubber",8.2,7.6,1.7,24),("Alloy",12.1,.57,1.65,24),
                      ("Black",(p-a).length-7,4.4,2.,32),("Teal",(p-a).length-7.9,.45,2.12,32)]:
        cyl(m,a+axis*d,r,h,rot,n,.12)
    lathe("Cap",p,[(6.88*cos(t*pi/40),6.88*sin(t*pi/40)) for t in range(-19,20)],rot,52,False)
    ring("Alloy",p-axis*6.37,2.9,.52,.61,rot,32)

def rotor(p,angle,hand):
    # Bell with open spokes and recessed windings.
    for mat,r,z,h in [("Rubber",8.8,-21.9,1.4),("Alloy",9.25,-16.5,2.6),
                       ("Black",7.69,-14.52,2.95),("Inlay",10.64,-12.57,1.64),
                       ("Black",4.12,-7.31,9.85),("Alloy",4.27,-3.3,1.65),
                       ("Blade",5.04,-.96,3.36),("Black",4.37,.86,.59),
                       ("Nickel",4.34,1.3,.47),("Alloy",3.54,1.91,1.13)]:
        cyl(mat,p+Z*z,r,h,I,56,.24)
    ring("Alloy",p-Z*9.12,11.04,1.02,6.74,I,64)
    for mat,z,r,h in [("Nickel",-12.25,11.09,.31),("Black",-11.7,11.13,.43),
                       ("Teal",-6.1,11.12,.64),("Steel",-5.58,10.85,.21)]:
        ring(mat,p+Z*z,r,1.4,h,I,64)
    for j in range(12):
        R = rz(tau*j/12)
        for turn in [-1,0,1]:
            box("Copper",p+R@V((7,turn*1.,-8.92)),(4.84,.91,3.47),.43,R)
        if j%2==0:
            box("Alloy",p+R@V((7.08,0,-5.81)),(6.68,1.61,.83),.28,R@rz(.12))
            box("Nickel",p+R@V((7.08,0,-5.36)),(6.22,.44,.12),.055,R@rz(.12))
    cyl("Nickel",p+Z*2.98,3.24,2.27,I,6,.25)
    cyl("Steel",p+Z*4.22,2.41,.34,I,32)
    cyl("Black",p+Z*4.45,1.91,.21,I,24)
    cyl("Nickel",p+Z*4.61,1.26,.21,I,16)
    cyl("Inlay",p+Z*4.73,.84,.12,I,6)
    for k in range(3):
        R = rz(radians(angle+120*k))
        vs,fs = [],[]
        # Swept, twisted airfoils. Dense sampling at the elliptical tip.
        for i in range(43):
            u = max(i-30,0)*pi/24
            t = min(i/30,1)*.924+.076*sin(u)
            scale = max(.001,cos(u))
            chord = (1.95+4.27*sin(pi*t**.93*.88))*scale
            pitch = hand*radians(18.5-14*t)
            for j in range(20):
                a = tau*j/20
                q = cos(a)
                dy = chord*q
                dz = (.21+.37*(1-t))*scale*sin(a)+chord*.111*(1-q*q)
                vs.append((3.4+48.4*t, hand*(4.2*t*t-2.9*t)+dy*cos(pitch)-dz*sin(pitch),
                           -.82+1.13*sin(t*pi)+dy*sin(pitch)+dz*cos(pitch)))
                if i:
                    a,b = i*20+j,i*20+(j+1)%20
                    fs.append((a-20,b-20,b,a))
        fs += [tuple(reversed(range(20))),tuple(range(840,860))]
        emit("Blade",vs,fs,p,R,smooth=True)

for sx,sy,angle in [(-1,-1,53),(-1,1,92),(1,-1,103),(1,1,114)]:
    p = V((78*sx,67*sy,0))
    d = p.normalized()
    R = rz(atan2(d.y,d.x))
    L = p.length
    # Flared carbon spars and scalloped motor pads.
    half = [(16,0),(16,-7),(22,-8),(35,-5.4),(L-18,-5.4),(L-12,-7.4),
            (L-8,-11.8),(L-5,-12.6),(L,-11.5),(L+6,-12.7),(L+10,-11),(L+11,-7),
            (L+10,-3),(L+13,-1),(L+13,0)]
    shape = half+[(x,-y) for x,y in half[-2:0:-1]]
    plate("Carbon",(0,0,-19.73),shape,3.95,.44,R)
    plate("Edge",(0,0,-21.67),shape,.27,.075,R)
    # Sandwich the spar roots between keyed shoes. The standoffs span the
    # space to the lower plate without cutting into the controller stack.
    shoe = [(10,-5),(13,-8),(29,-8),(34,-5),(36,0),(34,5),(29,8),(13,8),(10,5)]
    for z in [-26.44,-17.18]:
        plate("Carbon",(0,0,z),shoe,1.24,.18,R)
    for x,y in [(21,-4),(21,4),(31,0)]:
        cyl("Alloy",R@V((x,y,-23.82)),2.08,4.15)
        bolt(R@V((x,y,-16.54)),1.33)
    for a in range(4):
        bolt(p+rz(pi*.25+a*pi*.5)@V((9.05,0,-17.7)),.95)
    for offset in [-1.5,0,1.5]:
        wire("Cord",[R@V((17,2*offset,-17)),R@V((24,offset,-14.7)),R@V((36,offset,-17.04)),
                     R@V((74,offset,-17.04)),R@V((92,offset,-16.8)),R@V((97,offset,-14.6))],.69)
    for dist in [51.5,73.3]:
        def pad(mat,z,sz,r):
            box(mat,R@V((dist,0,z)),sz,r,R)
        pad("Black",-19.81,(15.1,12.1,5.6),.64)
        pad("Carbon",-16.76,(16.1,13.7,2.02),.46)
        pad("Nickel",-15.55,(18.1,14.4,.52),.22)
        pad("Panel",-15.02,(17.84,14.11,.85),.37)
        for end in [-1,1]:
            box("Alloy",R@V((dist+end*6.8,0,-19.5)),(1.06,12.51,6.7),.32,R)
    rotor(p,angle,sx*sy)

# Preserve the editable polygons in the source. Export indexed, split normals.
triangles = 0
for name, batches in parts.items():
    vs, fs, smooth = [], [], []
    for positions, faces, rounded in batches:
        start = len(vs)
        vs.extend([tuple(v*.001) for v in positions])
        fs.extend([tuple(i+start for i in f) for f in faces])
        smooth.extend([rounded]*len(faces))
    mesh = bpy.data.meshes.new(name)
    mesh.from_pydata(vs,[],fs)
    mesh.update()
    if mesh.validate(verbose=False):
        raise ValueError("Invalid geometry in "+name)
    bm = bmesh.new()
    bm.from_mesh(mesh)
    bmesh.ops.recalc_face_normals(bm,faces=list(bm.faces))
    bm.normal_update()
    for f,soft in zip(bm.faces,smooth):
        f.smooth = soft
    for edge in bm.edges:
        if edge.is_manifold and edge.calc_face_angle()>.88:
            edge.smooth = False
    bm.to_mesh(mesh)
    bm.free()
    obj = bpy.data.objects.new(name,mesh)
    bpy.context.collection.objects.link(obj)
    color,metal,rough = palette[name]
    m = bpy.data.materials.new(name)
    if not m.use_nodes:
        m.use_nodes = True
    shader = m.node_tree.nodes.get("Principled BSDF")
    rgba = tuple((int(color[i:i+2],16)/255)**2.2 for i in (0,2,4))+(1.,)
    m.diffuse_color = rgba
    shader.inputs["Base Color"].default_value = rgba
    shader.inputs["Metallic"].default_value = metal
    shader.inputs["Roughness"].default_value = rough
    mesh.materials.append(m)
    if name not in ("Blade","Cord","Cap","Iris"):
        normals = obj.modifiers.new("Machined highlights",'WEIGHTED_NORMAL')
        normals.keep_sharp = True
        normals.weight = 58
    triangles += sum(len(f.vertices)-2 for f in mesh.polygons)
bpy.context.view_layer.update()
bpy.context.scene.unit_settings.length_unit = 'MILLIMETERS'
print("Galaxy marks:",len(parts),"surfaces",triangles,"triangles")
assert len(parts)==len(palette) and 50000 < triangles < 650000
bpy.ops.wm.save_as_mainfile(filepath=str(root/"source/Freestyle5Galaxy.blend"),compress=True)
bpy.ops.export_scene.gltf(filepath=str(root/"drones/Freestyle5Galaxy.glb"),export_format='GLB',
                          export_apply=True,export_animations=False,export_yup=True,
                          export_texcoords=False,export_tangents=False,export_cameras=False,
                          export_lights=False)
