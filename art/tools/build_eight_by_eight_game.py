"""Generate the 8×8 vans of the mountain hangar: the body of the ordinary van (art/van_body.glb, art/van_door.glb,
art/van_wipers.glb, all three from build_van.py) on a chassis with eight wheels. Nothing else is read. Run with:
blender --background --factory-startup --python art/tools/build_eight_by_eight_game.py            both bodies
blender --background --factory-startup --python art/tools/build_eight_by_eight_game.py -- wheel   the wheel
After the bodies, bake_van_shade.py lays the shade of a PC into them (see there).

The body of the van stands LIFT higher than on its own axles and ends at CUT: bumpers, steps, tanks and all else
below go, the arches of the former axles are closed, a pan closes it from below. In the frame of the body the points
of build_van.py stay true, so the lamps of the game are where the ordinary van has them, LIFT higher.

The cab is the front of the van up to behind the front doors, and the rear end of the van moved up to it by SHORT:
round corners, gutter and end of the roof are those of the van. Its two rear doors become one wall without
seams; their windows stay, with glass and seals. Nothing behind the seats is taken but what this wall needs.
"""
import math
import sys
from pathlib import Path
import bpy
import bmesh
import numpy as np
from mathutils import Vector

ART = Path(__file__).resolve().parents[1]
sys.dont_write_bytecode = True
sys.path.insert(0, str(Path(__file__).resolve().parent))
import build_van as van

AXLES = [-1.69, -.64, .64, 1.69]
LIFT = .30          # the body of the van over its place on its own axles
CUT = .31           # in the frame of the body: nothing of it reaches lower, the chassis needs the room
SHORT = 2.577       # the rear end of the cab stands this much further ahead: its back wall 1 cm before the deck
DOOR_SEAM = -.821   # the wall behind the front doors begins here; on the cab it is the last one
CAB_ROOF = (-1.22, -.98)  # the ribs of its roof

def xyz(p):
    return p[0], -p[2], p[1]

def clear():
    bpy.ops.object.select_all(action="SELECT")
    bpy.ops.object.delete()
    for m in list(bpy.data.materials):
        if not m.users:
            bpy.data.materials.remove(m)

def linear(c):
    return np.where(c<=.04045, c/12.92, ((c+.055)/1.055)**2.4)

def color(name, hexstr, metal=0, rough=.62):
    rgba = tuple(float(linear(int(hexstr[i:i+2],16)/255)) for i in [0,2,4])+(1,)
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

# ---------------------------------------------------------------- the body of the van

class Faces:
    """Triangles of one material in the frame of the body: places, normals and, for `cabin`, colours of the corners."""
    def __init__(self, points, normals, tints=None):
        self.points, self.normals, self.tints = points, normals, tints

    def some(self, kept):
        return Faces(self.points[kept], self.normals[kept], None if self.tints is None else self.tints[kept])

    def moved(self, way):
        return Faces(self.points+np.array(way), self.normals, self.tints)

    def parts(self):
        """Every connected part: which triangles are its own, its lowest and its highest corner."""
        label = van.labels(self.points)
        for one in np.unique(label):
            own = label==one
            yield own, self.points[own].min((0,1)), self.points[own].max((0,1))

    def pick(self, wanted):
        """The parts for which wanted(low, high) is true."""
        kept = np.zeros(len(self.points), bool)
        for own, low, high in self.parts():
            kept |= own & bool(wanted(low, high))
        return self.some(kept)

    def clipped(self, axis, at, above):
        """What lies on one side of a plane; a triangle across it is divided there."""
        over = (self.points[...,axis]-at)*(1 if above else -1)
        over[np.abs(over)<1e-6] = 0
        whole, across = (over>=0).all(1), (over.min(1)<0) & (over.max(1)>0)
        rows = [np.concatenate([v, n] if self.tints is None else [v, n, t], 1)
                for v, n, t in zip(self.points[across], self.normals[across], self.points[across] if self.tints is None else self.tints[across])]
        found = []
        for row, side in zip(rows, over[across]):
            ring = []
            for i in range(3):
                k = (i+1)%3
                if side[i]>=0:
                    ring.append(row[i])
                if side[i]*side[k]<0:
                    a, b = (i, k) if side[i]<side[k] else (k, i)   # the same point from both triangles at an edge
                    ring.append(row[a]+(row[b]-row[a])*(-side[a]/(side[b]-side[a])))
            found += [[ring[0], ring[i], ring[i+1]] for i in range(1, len(ring)-1)]
        rest = self.some(whole)
        if not found:
            return rest
        found = np.array(found)
        found[...,3:6] /= np.linalg.norm(found[...,3:6], axis=2, keepdims=True)
        return joined([rest, Faces(found[...,:3], found[...,3:6], None if self.tints is None else found[...,6:])])

def joined(skins):
    tints = None if skins[0].tints is None else np.concatenate([s.tints for s in skins])
    return Faces(np.concatenate([s.points for s in skins]), np.concatenate([s.normals for s in skins]), tints)

def read(name):
    """The surfaces of a model of the ordinary van, all its nodes together."""
    source = van.Source(ART/(name+".glb"))
    found = {}
    for node in source.head["nodes"]:
        for part in source.head["meshes"][node["mesh"]]["primitives"] if "mesh" in node else []:
            index = source.array(part["indices"]).ravel()
            held = part["attributes"]
            material = source.head["materials"][part["material"]]["name"]
            corners = [source.array(held[kind])[index].reshape(-1,3,3).astype(float) for kind in ("POSITION","NORMAL")]
            # Only the colours of `cabin` are paint; on other surfaces they are the baked shade of the van, which stays with it.
            tints = linear(source.array(held["COLOR_0"])[index][:,:3].reshape(-1,3,3)/255) if material in van.ONE_SIDED else None
            found[material] = Faces(*corners, tints)
    return found

def read_wipers():
    """Both wipers, each on its pivot, as glb() of build_van.py takes them."""
    source = van.Source(ART/"van_wipers.glb")
    nodes = source.head["nodes"]
    found = {}
    for pivot in (n for n in nodes if "children" in n):
        child = nodes[pivot["children"][0]]
        part, = source.head["meshes"][child["mesh"]]["primitives"]
        index = source.array(part["indices"]).ravel()
        skin = Faces(*[source.array(part["attributes"][kind])[index].reshape(-1,3,3).astype(float) for kind in ("POSITION","NORMAL")])
        at = np.array(pivot["translation"])+[0,LIFT,0]
        found[child["name"]] = {"rubber": laid(skin)}, pivot["name"], at, pivot["rotation"]
    return found

def laid(skin):
    """A mesh of build_van.py with these triangles."""
    mesh = van.Mesh(None if skin.tints is None else [0,0,0])
    mesh.points, mesh.normals = list(skin.points.reshape(-1,3)), list(skin.normals.reshape(-1,3))
    mesh.tints = [None]*len(mesh.points) if skin.tints is None else list(skin.tints.reshape(-1,3))
    mesh.index = list(range(len(mesh.points)))
    return mesh

def within(low, high, box):
    return all(a>=c-.003 and b<=d+.003 for a,b,c,d in zip(low, high, *box))

def shorten(skin, first, last):
    """What is before `first` stays, what is behind `last` comes up by SHORT, and what is between is drawn together."""
    z = skin.points[...,2]
    points = skin.points.copy()
    points[...,2] = np.interp(z, [-9, first, last, 9], [-9, first, last-SHORT, 9-SHORT])
    return Faces(points, skin.normals, skin.tints)

def cab_roof(paint, skin):
    """The roof of the van is a grid of rows across it: the front end, three rows to each rib, the rear end."""
    spots = {}
    for p, n in zip(skin.points.reshape(-1,3).round(5), skin.normals.reshape(-1,3)):
        spots.setdefault(tuple(p), n)
    columns = {}
    for p in spots:
        columns.setdefault(round(p[0],3), []).append(p)
    lines = [sorted(columns[x], key=lambda p: p[2]) for x in sorted(columns)]
    rows = len(lines[0])
    assert all(len(line)==rows for line in lines) and (rows-10)%3==0, "the grid of the roof has changed"
    def row(k, to=None, by=0):
        return [[(x, y, z-by if to is None else to) for x,y,z in (line[k] for line in lines)], [spots[line[k]] for line in lines]]
    grid = [row(k) for k in range(5)]
    for rib in CAB_ROOF:
        grid += [row(5+k, rib+(k-1)*van.RIB) for k in range(3)]
    grid += [row(k, by=SHORT) for k in range(rows-5, rows)]
    van.sheet(paint, [spots for spots, _ in grid], [0,1,0], [normals for _, normals in grid])

def cab_surfaces(body):
    """The surfaces of the cab out of those of the van."""
    def front(skin):
        """The parts that end behind the front doors; those that go on, like the floor, are cut there."""
        long = skin.pick(lambda low, high: low[2]<DOOR_SEAM-.02 and high[2]>-.70).clipped(2, DOOR_SEAM, False)
        return joined([skin.pick(lambda low, high: high[2]<=-.70), long])

    def rear(skin, *boxes):
        return skin.pick(lambda low, high: any(within(low, high, box) for box in boxes)).clipped(2, DOOR_SEAM+SHORT, True).moved([0,0,-SHORT])

    found = {name: front(body[name]) for name in ("steel","Clear glazing","vanlamp_head","vanlamp_corner_l","vanlamp_corner_r")}
    for side in "lr":
        found["vanlamp_blinker_"+side] = front(body["vanlamp_blinker_"+side])
    panes = [((-.62,1.09,1.96),(-.05,1.46,2.06)), ((.05,1.09,1.96),(.62,1.46,2.06))]   # the windows of the rear doors
    found["Clear glazing"] = joined([found["Clear glazing"], rear(body["Clear glazing"], *panes)])

    roof, gutter = ((-.824,1.542,-1.713),(.824,1.696,1.989)), ((-.839,1.531,-1.728),(.839,1.553,2.004))
    paint = body["olive"]
    top = paint.pick(lambda low, high: within(low, high, roof) and high[2]>1.9)
    rim = paint.pick(lambda low, high: within(low, high, gutter) and low[1]<1.54 and high[2]>1.9)
    assert len(top.points) and len(rim.points), "no roof or no gutter"
    paint = paint.pick(lambda low, high: not ((within(low, high, roof) or within(low, high, gutter)) and high[2]>1.9))
    walls = [((side*.865-.085,.13,1.61),(side*.865+.085,1.55,1.97)) for side in (-1,1)] + [((-.945,.19,1.87),(.945,1.55,2.13))]
    leaves = [((-.71,.34,1.94),(-.005,1.505,2.13)), ((.005,.34,1.94),(.71,1.505,2.13))]   # the rear doors
    def no_leaf(low, high):
        return not any(within(low, high, leaf) for leaf in leaves) and high[1]-low[1]>.3   # nor what is small: hinges, catches
    wall = rear(paint.pick(no_leaf), *walls)
    doors = []
    for box in leaves:
        leaf = paint.pick(lambda low, high: within(low, high, box) and high[1]-low[1]>1)
        assert len(leaf.points)>100, "no rear door"
        # Its rim goes out to the edge of the opening, a hair under it, and to the middle: one wall without seams.
        x, y = np.abs(leaf.points[...,0]), leaf.points[...,1]
        side = np.sign(box[0][0]+box[1][0])
        heights = np.unique(y[x>.663].round(3))
        widths = [x[abs(y-h)<.001].max() for h in heights]   # the door is narrower over its belt line
        points = leaf.points.copy()
        out = np.clip((x-.62)/(np.interp(y, heights, widths)-.62), 0, 1)
        points[...,0] = side*(np.interp(x, [x.min(), .05, 1], [-.0045, .05, 1])+out*.0168)
        points[...,1] = np.interp(y, [y.min(), y.min()+.1, y.max()-.03, y.max()], [.3305, y.min()+.1, y.max()-.03, 1.5125])
        # Its edge in the middle goes: it would stand in from the wall and take the light from the side.
        across = np.cross(points[:,1]-points[:,0], points[:,2]-points[:,0])
        edge = (np.abs(points[...,0])<.006).all(1) & (np.abs(across[:,2])<.5*np.linalg.norm(across, axis=1))
        assert edge.any(), "no edge in the middle of the rear door"
        doors.append(Faces(points, leaf.normals).some(~edge).moved([0,0,-SHORT]))
    found["olive"] = joined([front(paint), shorten(rim, van.ROOF_CAPS[0], van.ROOF_CAPS[1]), wall]+doors)

    dull = body["cabin"]
    ceiling = dull.pick(lambda low, high: low[1]>1.5 and high[2]>1.9 and high[0]-low[0]>1)   # not the case of the third brake lamp
    lamp = dull.pick(lambda low, high: low[1]>1.6 and high[2]<-.4 and low[2]>-.6)
    panels = [((side*.91-.02,.54,1.62),(side*.91+.02,.96,1.93)) for side in (-1,1)]
    dull = dull.pick(lambda low, high: low[1]<1.5)
    floor = dull.pick(lambda low, high: low[2]<0<high[2] and high[0]-low[0]>1.5)
    found["cabin"] = joined([front(dull), shorten(ceiling, -1.2, 1.7), lamp.moved([0,0,-.60]), rear(dull, *panels, *[
        ((a[0]-.02,a[1]-.02,a[2]-.02),(b[0]+.02,b[1]+.02,b[2]+.02)) for a,b in panes]),
        floor.clipped(2, DOOR_SEAM+SHORT, True).moved([0,0,-SHORT])])
    return found, top

def closed(paint, dull, whole, cab):
    """What closes the body where the van has the arches of its own wheels: a wall with the bend and the shading of the
    one over it, a hair before it, so that no edge of the arch shows. It goes down behind the sill of the chassis."""
    spans = [(-1.62, -.8305, .47)] if cab else [(-1.62, -.8305, .47), (DOOR_SEAM, -.70, .44), (.70, 1.60, .44)]
    heights, leans = np.array(van.LEAN).T
    def out(y):
        """How far out the wall stands: the same all along the van but for a millimetre."""
        return max(-whole.reach([-1.5, y, z], [1,0,0])[0] for z in (-1.70, .30, 1.70))
    for side in (-1,1):
        for near, far, top in spans:
            rows, normals = [], []
            for y in (CUT, .36, .42, top):
                lean = math.radians(np.interp(y, heights, leans))
                rows.append([(side*(out(y)+.0006), y, z) for z in np.linspace(near, far, 2+int((far-near)/.25))])
                normals.append([(side*math.cos(lean), math.sin(lean), 0)]*len(rows[0]))
            van.sheet(paint, rows, [side,0,0], normals)
        dull.tint = van.TINTS["seam"]   # the seam behind the front door, down to the sill
        van.strip(dull, [(side*(out(y)-.0015), y, -.8245) for y in (CUT, .36, .44)], np.array([0,0,.011]), [side,0,0])

def pan(dull, skin, rear):
    """The floor of the body from below; its outline is measured on the shell. `rear` is the middle of the rear corners."""
    half = []
    for x in (.02, .26):   # the nose is a little round
        half.append([x, CUT, skin.reach([x, CUT+.012, -3], [0,0,1])[2]+.002])
    for middle, turns in ((-1.72, (0,12,25,38,50,62,75,90)), (rear, (90,105,118,130,142,155,168,180))):
        for turn in turns:
            way = np.array([math.sin(math.radians(turn)), 0, -math.cos(math.radians(turn))])
            at = skin.reach(np.array([.50, CUT+.012, middle])+way*2, -way)-way*.002
            half.append([max(at[0], .5), CUT, at[2]])
    dull.tint = van.MATERIALS["underside"][0][:3]
    van.sheet(dull, [[[-x,y,z],[x,y,z]] for x,y,z in half], [0,-1,0])

def body_surfaces(cab, painted):
    """Surfaces of the body, in its own frame."""
    body, door = read("van_body"), read("van_door")
    for name, skin in door.items():   # it never opens on these vans
        body[name] = joined([body[name], skin])
    for name in ("bumper","underside"):
        del body[name]
    body["cabin"] = body["cabin"].pick(lambda low, high: not (high[1]<.36 and low[1]<CUT))   # the front plate and all that hangs lower
    whole, top = van.Skin([body["olive"]]), None
    if cab:
        body, top = cab_surfaces(body)
    body = {name: skin.clipped(1, CUT, True) for name, skin in body.items()}
    body = {name: skin for name, skin in body.items() if len(skin.points)}
    shell = van.Skin([body["olive"], body["cabin"]])
    found = {painted if name=="olive" else name: laid(skin) for name, skin in body.items()}
    paint, dull = found[painted], found["cabin"]
    if cab:
        cab_roof(paint, top)
        dull.tint = van.TINTS["panel"]   # the wall behind the seats, under the windows
        back = 2.056-SHORT
        van.sheet(dull, [[(-.69,van.FLOOR,back+.010),(.69,van.FLOOR,back+.010)],[(-.69,.95,back),(.69,.95,back)]], [0,0,-1])
        dull.tint = van.TINTS["seal"]
        van.sheet(dull, [[(-.69,.95,back),(.69,.95,back)],[(-.69,.956,back+.026),(.69,.956,back+.026)]], [0,1,0])
    else:
        x, near, far = van.WELL
        dull.tint = van.TINTS["floor"]   # the step well of the side door is not as deep here
        dull.flat([(x,CUT+.003,near),(.905,CUT+.003,near),(.905,CUT+.003,far),(x,CUT+.003,far)], [0,1,0])
    closed(paint, dull, whole, cab)
    pan(dull, shell, 1.80-SHORT if cab else 1.80)
    for (x, y), radius in ((van.HEAD, .095), (van.CORNER, .110)):   # as headlamp() and corner_lamp() lay the picture of the flutes
        found["vanlamp_head"].discs += [(np.array([side*x, y]), radius) for side in (-1,1)]
    return found

def look(m):
    b = m.node_tree.nodes.get("Principled BSDF").inputs
    return list(b["Base Color"].default_value), b["Metallic"].default_value, b["Roughness"].default_value

def surfaces(o, looks):
    """A joined Blender object as {material: Mesh} in the frame of the car; `looks` learns its materials."""
    data, place, turn = o.data, o.matrix_world, o.matrix_world.to_3x3()
    data.calc_loop_triangles()
    normals = [turn@Vector(n.vector) for n in data.corner_normals]
    points = [place@v.co for v in data.vertices]
    found = {}
    for triangle in data.loop_triangles:
        m = data.materials[triangle.material_index]
        name = m.name.split(".")[0]
        looks[name] = look(m)
        mesh = found.setdefault(name, van.Mesh())
        for loop, vertex in zip(triangle.loops, triangle.vertices):
            p, n = points[vertex], normals[loop]
            mesh.index.append(len(mesh.points))
            mesh.points.append(np.array([p.x, p.z, -p.y]))
            mesh.normals.append(np.array([n.x, n.z, -n.y]))
            mesh.tints.append(None)
    return found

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
    paint = painted.name.split(".")[0]
    nodes, looks = {}, {**van.MATERIALS, paint: look(painted)}
    nodes["CabShell" if cab else "VanShell"] = body_surfaces(cab, paint), [0,LIFT,0]
    nodes.update(read_wipers())

    def finish(name, objs):
        nodes[name] = surfaces(bundle(name, objs), looks)

    bits = []
    for sx in [-1,1]:
        bits.append(box((sx*.55,.27,0),(.14,.28,4.30),frame,.032))
        bits.append(box((sx*.61,.405,0),(.083,.030,4.2),edge,.008))
        for z in [-1.40,-.95,-.5,-.05,.40,.85,1.30,1.75]:
            bits.append(pipe((sx*.635,.40,z-.22),(sx*.635,.17,z+.06),.027,edge,6))
    for z in AXLES:
        bits.append(pipe((-.97,0,z),(.97,0,z),.07,guard,10))
        bits.append(box((0,.10,z),(.64,.29,.26),frame,.029))
    bits.append(box((0,.3725,0),(.78,.465,3.8),frame,.064))   # up to the floor: no look passes between body and frame
    for z in [-1.98,-.28,1.98]:
        bits.append(box((0,.26,z),(1.3,.14,.15),guard,.018))
    for z in [-1.50,-.95] if cab else [-1.50,-.30,.90,1.70]:   # what the body stands on
        bits += [box((sx*.55,.515,z),(.13,.20,.17),frame) for sx in [-1,1]]
    finish("Chassis8x8", bits)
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
    finish("FrontArmor",front)
    aft=[]
    for sx in [-1,1]:
        aft.append(box((sx*.58,.56,2.185),(.65,.16,.18),guard,.027))
        aft.append(box((sx*.58,.604,2.288),(.58,.030,.021),edge,.006))
        aft.append(box((sx*.75,.55,2.286),(.115,.055,.022),safety,.008))
    finish("SplitRearBumper",aft)
    hitch=[box((0,.28,2.14),(.31,.18,.23),guard,.019)]
    pts=[(-.11,.295,2.23),(-.11,.25,2.38),(0,.22,2.42),(.11,.25,2.38),(.11,.295,2.23)]
    hitch += [pipe(a,b,.028,tow) for a,b in zip(pts,pts[1:])]
    hitch.append(pipe((-.129,.294,2.30),(.129,.294,2.30),.022,bolts))
    finish("RearTowHook",hitch)
    if cab:
        boards = [box((0,.695,.86),(2.01,.12,2.62),frame,.022)]
        boards.append(box((0,.62,.86),(.78,.05,2.5),frame))   # no light between deck and frame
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
        finish("FlatbedDeck",boards)
    bits = []
    near, far = (-1.745,-.66) if cab else (-1.745,1.915)
    for s in [-1,1]:
        bits.append(box((s*.906,.572,(near+far)/2),(.11,.13,far-near),paint_edge,.018))
        bits.append(box((s*.961,.645,(near+far)/2),(.021,.028,far-near-.01),edge,.006))
    finish("StraightSills",bits)
    van.glb(ART/("bukhanka_8x8_cab.glb" if cab else "bukhanka_8x8_van.glb"), nodes, looks)

def export(name):
    bpy.ops.export_scene.gltf(filepath=str(ART/(name+".glb")), export_format="GLB",
                              export_extras=False, export_yup=True)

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

if "wheel" in sys.argv[sys.argv.index("--")+1:] if "--" in sys.argv else False:
    build_wheel()
else:
    build_body(False)
    build_body(True)
