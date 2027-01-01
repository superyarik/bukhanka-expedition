"""Generate 8×8 game artwork from the former body of the ordinary van (art/tools/old_van). Run with:
blender -b --python art/tools/build_eight_by_eight_game.py
The supplied CAD archive was used as a visual reference only.
"""
import math
from pathlib import Path
import bpy
import bmesh
from mathutils import Vector

ART = Path(__file__).resolve().parents[1]
FORMER = Path(__file__).resolve().parent/"old_van"
AXLES = [-1.69, -.64, .64, 1.69]

def xyz(p):
    return p[0], -p[2], p[1]

def clear():
    bpy.ops.object.select_all(action="SELECT")
    bpy.ops.object.delete()
    for m in list(bpy.data.materials):
        if not m.users:
            bpy.data.materials.remove(m)

def color(name, hexstr, metal=0, rough=.62):
    def linear(c):
        return c/12.92 if c<=.04045 else ((c+.055)/1.055)**2.4
    rgba = tuple(linear(int(hexstr[i:i+2],16)/255) for i in [0,2,4])+(1,)
    m = bpy.data.materials.new(name)
    m.diffuse_color = rgba
    m.use_nodes = True
    b = m.node_tree.nodes.get("Principled BSDF")
    b.inputs["Base Color"].default_value = rgba
    b.inputs["Metallic"].default_value = metal
    b.inputs["Roughness"].default_value = rough
    return m

def mesh_from(name, verts, faces, mat):
    m = bpy.data.meshes.new(name)
    m.from_pydata([xyz(v) for v in verts], [], faces)
    m.update()
    o = bpy.data.objects.new(name, m)
    bpy.context.collection.objects.link(o)
    o.data.materials.append(mat)
    return o

def box(pos, size, mat, bevel=0, oy=0):
    bpy.ops.mesh.primitive_cube_add(size=1, location=xyz(pos))
    o = bpy.context.object
    o.dimensions = size[0], size[2], size[1]
    bpy.ops.object.transform_apply(location=False, rotation=False, scale=True)
    o.rotation_euler.z = oy
    o.data.materials.append(mat)
    if bevel:
        mod = o.modifiers.new("Edge radius", "BEVEL")
        mod.width = bevel
        mod.segments = 2
        bpy.ops.object.modifier_apply(modifier=mod.name)
    return o

def pipe(a,b,r, m, n=10):
    pa,pb = Vector(xyz(a)),Vector(xyz(b))
    bpy.ops.mesh.primitive_cylinder_add(vertices=n, radius=r, depth=(pb-pa).length, location=(pa+pb)*.5)
    o = bpy.context.object
    o.rotation_euler = (pb-pa).to_track_quat("Z", "Y").to_euler()
    o.data.materials.append(m)
    for f in o.data.polygons:
        f.use_smooth = len(f.vertices)==4
    return o

def bundle(name, objs):
    bpy.ops.object.select_all(action='DESELECT')
    for o in objs:
        o.select_set(True)
    bpy.context.view_layer.objects.active = objs[0]
    bpy.ops.object.join()
    o = bpy.context.object
    o.name = name
    # Consolidate duplicate slots from primitive joins.
    unique = []
    remap = []
    for m in o.data.materials:
        if m not in unique:
            unique.append(m)
        remap.append(unique.index(m))
    indices = [remap[p.material_index] for p in o.data.polygons]
    o.data.materials.clear()
    for m in unique:
        o.data.materials.append(m)
    for p,i in zip(o.data.polygons,indices):
        p.material_index = i
    return o

def imported(name):
    bpy.ops.import_scene.gltf(filepath=str(FORMER/(name+".glb")))
    return list(bpy.context.selected_objects)

def trim(o, min_height, rear_cut=None):
    data = o.data
    bm = bmesh.new()
    bm.from_mesh(data)
    gone = [f for f in bm.faces if data.materials[f.material_index].name.split(".")[0] in
            {"bumper","underside","mud flap"}]
    if gone:
        bmesh.ops.delete(bm,geom=gone,context="FACES")
    def clip(co,no, inner, outer):
        bmesh.ops.bisect_plane(bm,geom=list(bm.verts)+list(bm.edges)+list(bm.faces),
                              plane_co=co,plane_no=no,dist=.0001,clear_inner=inner,clear_outer=outer)
    clip((0,0,min_height),(0,0,1),True,False)
    if rear_cut is not None:
        clip((0,-rear_cut,0),(0,1,0),True,False)
    bm.to_mesh(data)
    bm.free()

def export(name):
    bpy.ops.export_scene.gltf(filepath=str(ART/(name+".glb")), export_format="GLB",
                              export_extras=False, export_yup=True)

def build_body(cab):
    clear()
    frame = color("Tracked chassis charcoal","263239",.36)
    guard = color("Armor satin black","1b2227",.42)
    edge = color("Wear edges","50575a",.51)
    bolts = color("Zinc","a7a9a0",.72)
    tow = color("Ochre tow hardware","ab7545",.65)
    safety = color("Tail lamp","9f241c",.13)
    plank = color("Honey stained timber","996338",.0,.73)
    light_plank = color("Sunlit grain","ac7646",.0,.69)
    painted = color("Bukhanka cab sage" if cab else "Bukhanka van slate",
                    "64877d" if cab else "8295a1",.18,.40)
    paint_edge = color("Enamel shadow", "527269" if cab else "718591",.18,.48)
    seal = color("Window rubber","20282b")
    rear_glass = color("Dark reflective glass","4d6a75",.43,.22)
    # The front of the former van (the end of the cab is shortened).
    shell = next(o for o in imported("bukhanka_body") if o.type=="MESH")
    shell.name = "CabShell" if cab else "VanShell"
    for name in [a.name for a in shell.data.color_attributes]:   # the van's baked shade stays with the van
        shell.data.color_attributes.remove(shell.data.color_attributes[name])
    trim(shell, .31, -.52 if cab else None)
    if not cab:
        door = next(o for o in imported("bukhanka_taxi_door") if o.type=="MESH")
        trim(door, .31)
        door.name = "StockSideDoor"
        door.location.z += .30
    wipers = imported("bukhanka_stock_wipers")
    for o in wipers:
        if o.parent is None:
            o.location.z += .30
    # Imported scene selection may include meshes but not their parent pivots.
    all_pivots = [o for o in bpy.context.scene.objects if o.name in {"StockWiperLeft","StockWiperRight"}]
    for o in all_pivots:
        if o not in wipers:
            o.location.z += .30
    shell.location.z += .30
    for o in [shell] if cab else [shell,door]:
        for slot in o.material_slots:
            if slot.material and slot.material.name.split(".")[0] in {"olive","olive trim","roof olive"}:
                slot.material = painted if slot.material.name.split(".")[0]!="olive trim" else paint_edge
    bits = []
    for sx in [-1,1]:
        bits.append(box((sx*.55,.27,0),(.14,.28,4.30),frame,.032))
        bits.append(box((sx*.61,.405,0),(.083,.030,4.2),edge,.008))
        for z in [-1.40,-.95,-.5,-.05,.40,.85,1.30,1.75]:
            bits.append(pipe((sx*.635,.40,z-.22),(sx*.635,.17,z+.06),.027,edge,6))
    for z in AXLES:
        bits.append(pipe((-.97,0,z),(.97,0,z),.07,guard,10))
        bits.append(box((0,.10,z),(.64,.29,.26),frame,.029))
    bits.append(box((0,.28,0),(.78,.28,3.8),frame,.064))
    for z in [-1.98,-.28,1.98]:
        bits.append(box((0,.26,z),(1.3,.14,.15),guard,.018))
    bundle("Chassis8x8", bits)
    front = [box((0,.56,-2.14),(1.96,.16,.28),guard,.045)]
    front.append(box((0,.62,-2.29),(1.93,.035,.038),edge,.012))
    for x in [-.89,-.77,-.65,-.53,.53,.65,.77,.89]:
        front.append(box((x,.544,-2.295),(.019,.083,.012),edge,.004))
    # Central bridge follows the grille opening; low side loops protect indicators.
    for a,b in [
        ((-.47,.63,-2.22),(-.39,.87,-2.20)),((-.39,.87,-2.20),(.39,.87,-2.20)),
        ((.39,.87,-2.20),(.47,.63,-2.22)),((-.41,.74,-2.22),(.41,.74,-2.22))]:
        front.append(pipe(a,b,.029,edge))
    for sx in [-1,1]:
        seg = [(sx*.65,.62,-2.23),(sx*.85,.72,-2.21),(sx*.91,.72,-2.15)]
        for p,q in zip(seg,seg[1:]):
            front.append(pipe(p,q,.025,guard))
        front.append(pipe((sx*.70,.56,-2.31),(sx*.70,.56,-2.26),.026,bolts))
    bundle("FrontArmor",front)
    aft=[]
    for sx in [-1,1]:
        aft.append(box((sx*.58,.56,2.185),(.65,.16,.18),guard,.027))
        aft.append(box((sx*.58,.604,2.288),(.58,.030,.021),edge,.006))
        aft.append(box((sx*.75,.55,2.286),(.115,.055,.022),safety,.008))
    bundle("SplitRearBumper",aft)
    hitch=[box((0,.28,2.14),(.31,.18,.23),guard,.019)]
    pts=[(-.11,.295,2.23),(-.11,.25,2.38),(0,.22,2.42),(.11,.25,2.38),(.11,.295,2.23)]
    hitch += [pipe(a,b,.028,tow) for a,b in zip(pts,pts[1:])]
    hitch.append(pipe((-.129,.294,2.30),(.129,.294,2.30),.022,bolts))
    bundle("RearTowHook",hitch)
    if cab:
        # Follow the cut's rounded stock roof edges. Quads around the rim
        # close the slice without boxy corners that protrude above the roof.
        right=[(.954,.61),(.955,1.34),(.922,1.70),(.897,1.83),
               (.847,1.879),(.786,1.929),(.650,1.972),(.43,1.990),(.19,2.003)]
        section=right+[(-x,y) for x,y in reversed(right)]
        n=len(section)
        v=[(x,y,z) for z in [-.559,-.502] for x,y in section]
        f=[tuple(reversed(range(n))),tuple(range(n,2*n))]
        f += [(i,(i+1)%n,(i+1)%n+n,i+n) for i in range(n)]
        back=mesh_from("CabBack",v,f,painted)
        bm=bmesh.new(); bm.from_mesh(back.data); bmesh.ops.recalc_face_normals(bm,faces=list(bm.faces)); bm.to_mesh(back.data); bm.free()
        windows=[]
        for sx in [-1,1]:
            windows.append(box((sx*.43,1.55,-.493),(.68,.35,.020),seal,.010))
            windows.append(box((sx*.43,1.55,-.480),(.615,.291,.013),rear_glass,.006))
        bundle("RearCabWindows",windows)
        boards = [box((0,.695,.86),(2.01,.12,2.62),frame,.022)]
        for i in range(10):
            boards.append(box((-.895+i*.197,.775,.87),(.182,.072,2.47),plank if i%2 else light_plank,.012))
        for z in [-.35,2.10]:
            boards.append(box((0,.954,z),(1.99,.29,.087),plank,.018))
            boards.append(box((0,1.102,z),(2.0,.034,.105),edge,.009))
        for sx in [-1,1]:
            for y in [.884,1.023]:
                boards.append(box((sx*.973,y,.875),(.083,.128,2.52),plank if y<1 else light_plank,.013))
            boards.append(box((sx*.973,1.105,.875),(.103,.024,2.53),edge,.008))
            for z in [-.33,.49,1.3,2.07]:
                boards.append(box((sx*1.022,.941,z),(.039,.31,.052),frame,.009))
                for y in [.863,1.023]:
                    boards.append(pipe((sx*1.04,y,z),(sx*1.052,y,z),.015,bolts,8))
        for sx in [-1,1]:
            for z in [.07,1.70]:
                boards.append(box((sx*.58,.54,z),(.17,.24,.14),frame,.020))
        bundle("FlatbedDeck",boards)
    else:
        bits=[]
        for s in [-1,1]:
            bits.append(box((s*.906,.572,.085),(.11,.13,3.66),paint_edge,.018))
            bits.append(box((s*.961,.645,.085),(.021,.028,3.65),edge,.006))
        bundle("StraightSills",bits)
    export("bukhanka_8x8_cab" if cab else "bukhanka_8x8_van")

def build_wheel():
    clear()
    rubber = color("Low pressure tyre","23282b",0,.89)
    tread = color("Rubber lugs","2a3033",0,.93)
    side_ring = color("Raised sidewall ring","303739",0,.86)
    disc = color("Pressed wheel steel","50595a",.54,.59)
    edge = color("Hub flange","848d89",.69,.55)
    dark = color("Hub recess","1f2527",.26,.68)
    sides = 48
    profile=[(-.310,.24),(-.315,.338),(-.294,.405),(-.243,.456),(-.178,.474),
             (.178,.474),(.243,.456),(.294,.405),(.315,.338),(.310,.24)]
    verts=[(x,math.cos(2*math.pi*j/sides)*r,math.sin(2*math.pi*j/sides)*r) for x,r in profile for j in range(sides)]
    faces=[]
    for i in range(len(profile)):
        for j in range(sides):
            nxt = (j+1)%sides
            k=(i+1)%len(profile)
            faces.append((i*sides+j,k*sides+j,k*sides+nxt,i*sides+nxt))
    carcass=mesh_from("Carcass",verts,faces,rubber)
    bm=bmesh.new(); bm.from_mesh(carcass.data); bmesh.ops.recalc_face_normals(bm,faces=list(bm.faces)); bm.to_mesh(carcass.data); bm.free()
    for p in carcass.data.polygons:
        p.use_smooth=True
    v=[]
    f=[]
    for j in range(32):
        a=j*math.tau/32
        for sign in [-1,1]:
            off=len(v)
            for x,r,t in [(0.01,.464,-.046),(.252,.448,-.029),(.252,.448,.025),(.01,.464,.050),
                          (.016,.493,-.038),(.245,.466,-.021),(.245,.466,.021),(.016,.493,.043)]:
                q=a+t+sign*(x*.185 + .016)
                v.append((sign*x,math.cos(q)*r,math.sin(q)*r))
            fs=[(0,1,2,3),(7,6,5,4),(0,4,5,1),(1,5,6,2),(2,6,7,3),(3,7,4,0)]
            f.extend(tuple(off+k for k in (rev[::-1] if sign>0 else rev)) for rev in fs)
    grips=mesh_from("Chevrons", v, f, tread)
    bm=bmesh.new(); bm.from_mesh(grips.data); bmesh.ops.recalc_face_normals(bm,faces=list(bm.faces)); bm.to_mesh(grips.data); bm.free()
    allparts=[carcass,grips]
    for s in [-1,1]:
        allparts.extend([pipe((s*.257,0,0),(s*.302,0,0),.243,side_ring,40),
                         pipe((s*.302,0,0),(s*.309,0,0),.215,disc,40),
                         pipe((s*.309,0,0),(s*.312,0,0),.157,dark,32),
                         pipe((s*.312,0,0),(s*.314,0,0),.115,disc,20),
                         pipe((s*.314,0,0),(s*.315,0,0),.053,edge,16)])
        for k in range(6):
            a=math.tau*k/6
            yy,zz=.089*math.cos(a),.089*math.sin(a)
            allparts.append(pipe((s*.314,yy,zz),(s*.320,yy,zz),.014,edge,6))
    bundle("LowPressureWheel",allparts)
    export("bukhanka_8x8_wheel")

build_body(False)
build_body(True)
build_wheel()
