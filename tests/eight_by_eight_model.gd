extends "res://tests/van_model.gd"
## The bodies that art/tools/build_eight_by_eight_game.py lays out of the ordinary van: what they cost, that nothing of
## the former ones is left, that they are closed and that lamps, wipers and wheels fit them.
## The shells are looked at in the frame of the ordinary van: LIFTED lower, their paint is called `olive`.
const EightArt = preload("res://eight_by_eight_art.gd")
const NAMES := ["van","cab"]
const FILES := ["res://art/bukhanka_8x8_van.glb","res://art/bukhanka_8x8_cab.glb"]
const EIGHT_WHEEL := "res://art/bukhanka_8x8_wheel.glb"
const SHELLS := ["VanShell","CabShell"]
const PAINTS := ["Bukhanka van slate","Bukhanka cab sage"]
const LIFTED := Vector3(0,0.30,0)
## Triangles, surfaces and bytes of the models before they wore the body of the ordinary van. The most of today.
const FORMER := [[42532,56,2056172],[34764,49,1754948]]
const MOST := [[18900,28,1000000],[18100,30,1050000]]
const GONE_NODES := ["StockSideDoor","CabBack","RearCabWindows"]
const GONE_LOOKS := ["olive","dashboard","seat vinyl","steel dark","mirror","seam","grille mesh","front lamp reflector","black cavity","Ivory gauge ink","Interior warm gray","Dark reflective glass","Window rubber"]
const AXLES := [-1.69,-0.64,0.64,1.69]
const WHEEL_X := Vector2(0.668,1.292) # the tyre, from its inner to its outer side
const LUGS := 0.493 # m: how far its tread reaches
const TRAVEL := [0.0,-0.10,-0.20,-0.30] # of the hub: pushed up, it stays at the height of the rest (Vehicle.set_eight_by_eight)
const BACK := -0.545 # z of the back wall of the cab behind its windows, in the frame of the van
const CAB_DOOR := -0.821 # z where the front doors end

func _run() -> void:
    for variant in 2:
        var shell := shell_of(variant)
        var all := drawn_by(variant)
        budget(variant)
        looks(variant)
        stands(variant,shell,all)
        lamps_free(variant,all)
        wipers_sweep(variant,shell)
        wheels_free(variant,all)
        driver_sees(shell,{})
        sides_closed(variant,shell,all)
        belly_closed(variant,shell)
    var van := shell_of(0)
    lamps_by_side(van)
    mirror_symmetry(van,{})
    seams_closed(van,{})
    seams_hold(van,{})
    even_shading(van,van)
    cab_back()
    no_brand(FILES+[EIGHT_WHEEL])
    print("EIGHT_BY_EIGHT_MODEL failures=",failures)
    quit(int(failures != 0))

func label(variant: int, name: String) -> String:
    return "%s: the %s" % [name,NAMES[variant]]

func add_surface(found: Dictionary, name: String, part: MeshInstance3D, i: int, place: Transform3D) -> void:
    var arrays := part.mesh.surface_get_arrays(i)
    var coat: StandardMaterial3D = part.mesh.surface_get_material(i)
    var corners := PackedVector3Array()
    var normals := PackedVector3Array()
    for k: int in arrays[Mesh.ARRAY_INDEX]:
        corners.append(place*arrays[Mesh.ARRAY_VERTEX][k])
        normals.append(place.basis*arrays[Mesh.ARRAY_NORMAL][k])
    var rays := TriangleMesh.new()
    rays.create_from_faces(corners)
    found[name] = {"corners":corners,"normals":normals,"rays":rays,"one_sided":coat.cull_mode == BaseMaterial3D.CULL_BACK}
    if found[name].one_sided:
        found[name].twins = twins(corners)

## The shell alone, in the frame of the ordinary van.
func shell_of(variant: int) -> Dictionary:
    var scene: Node3D = load(FILES[variant]).instantiate()
    root.add_child(scene)
    var part := scene.find_child(SHELLS[variant],true,false) as MeshInstance3D
    var found := {}
    for i in part.mesh.get_surface_count():
        var name: String = part.mesh.surface_get_material(i).resource_name
        add_surface(found,"olive" if name == PAINTS[variant] else name,part,i,Transform3D(Basis.IDENTITY,-LIFTED)*part.global_transform)
    scene.free()
    return found

## All that the model draws, by "node:material", in the frame of the car.
func drawn_by(variant: int) -> Dictionary:
    var scene: Node3D = load(FILES[variant]).instantiate()
    root.add_child(scene)
    var found := {}
    for part: MeshInstance3D in scene.find_children("*","MeshInstance3D",true,false):
        for i in part.mesh.get_surface_count():
            add_surface(found,"%s:%s" % [part.name,part.mesh.surface_get_material(i).resource_name],part,i,part.global_transform)
    scene.free()
    return found

func budget(variant: int) -> void:
    var all := meshes(FILES[variant])
    var size := FileAccess.get_file_as_bytes(FILES[variant]).size()
    var triangles: int = all.reduce(func(sum: int, mesh: Mesh) -> int: return sum+mesh.get_faces().size()/3,0)
    var now := [triangles,surface_count(FILES[variant]),size]
    for i in 3:
        check(now[i] <= MOST[variant][i] and now[i] < FORMER[variant][i],"%s has %d %s, at most %d; the former one had %d" % [label(variant,"budget"),now[i],["triangles","surfaces","bytes"][i],MOST[variant][i],FORMER[variant][i]])

## No part, no material and no kind of shader that the ordinary van does not know; what is its own, looks like it.
func looks(variant: int) -> void:
    var scene: Node3D = load(FILES[variant]).instantiate()
    var nodes: Array = scene.find_children("*","Node3D",true,false).map(func(node: Node) -> String: return String(node.name))
    scene.free()
    check(not GONE_NODES.any(func(name: String) -> bool: return name in nodes),"%s has no part of the former body: %s" % [label(variant,"looks"),nodes])
    var stock := {}
    for path: String in [BODY,DOOR,WIPERS]:
        for mesh in meshes(path):
            for i in mesh.get_surface_count():
                stock[mesh.surface_get_material(i).resource_name] = mesh.surface_get_material(i)
    var known := {}
    for name: String in stock:
        known[ShaderWarmup._shader_of(stock[name])] = name
        var worn := stock[name].duplicate() as StandardMaterial3D # the shade of a PC, or none on a phone
        worn.vertex_color_use_as_albedo = not worn.vertex_color_use_as_albedo
        known[ShaderWarmup._shader_of(worn)] = name
    var odd := []
    var own := []
    for mesh in meshes(FILES[variant]):
        for i in mesh.get_surface_count():
            var coat := mesh.surface_get_material(i) as StandardMaterial3D
            var name := coat.resource_name
            if name in GONE_LOOKS or name.contains(".") or coat.albedo_texture != null or not FORMER_FORMATS.has(mesh.surface_get_format(i)) or not known.has(ShaderWarmup._shader_of(coat)):
                odd.append(name)
            if stock.has(name) and not (coat.albedo_color.is_equal_approx(stock[name].albedo_color) and is_equal_approx(coat.metallic,stock[name].metallic) and is_equal_approx(coat.roughness,stock[name].roughness)):
                own.append(name)
    check(odd.is_empty(),"%s asks for no look and no shader that the ordinary van has not: %s" % [label(variant,"looks"),odd])
    check(own.is_empty(),"%s has glass, lamps and cabin of the ordinary van: %s" % [label(variant,"looks"),own])

## On its chassis: the body of the van at its height, nothing lower than the sill, in front of the deck.
func stands(variant: int, shell: Dictionary, all: Dictionary) -> void:
    var box := box_of(shell["olive"].corners)
    var rear: float = [2.12,BACK+0.10][variant]
    check(absf(box.position.x+0.97) < 0.05 and box.position.y > 0.30 and absf(box.end.y-1.70) < 0.01 and absf(box.position.z+2.08) < 0.05 and absf(box.end.z-rear) < 0.05,"%s: the shell reaches from %.3v to %.3v" % [label(variant,"stands"),box.position,box.end])
    var sill := INF
    for name: String in all:
        if name.begins_with("StraightSills:"):
            sill = minf(sill,box_of(all[name].corners).position.y)
    for name: String in shell:
        check(box_of(shell[name].corners).position.y+LIFTED.y > sill,"%s: %s ends behind the sill" % [label(variant,"stands"),name])
    if variant == 1:
        # At every height: the head board of the deck stands further back than its frame.
        var least := INF
        for step in 16:
            var band := func(model: Dictionary, prefix: String, by: float) -> Array:
                var zs := []
                for name: String in model:
                    if name.begins_with(prefix):
                        for p: Vector3 in model[name].corners:
                            if absf(p.y+by-0.65-step*0.03) < 0.03:
                                zs.append(p.z)
                return zs
            var ahead: Array = band.call(all,"FlatbedDeck:",0.0)
            var behind: Array = band.call(shell,"",LIFTED.y)
            if not ahead.is_empty() and not behind.is_empty():
                least = minf(least,ahead.min()-behind.max())
        check(least > 0.002 and least < 0.03,"%s: the cab ends %.0f mm before the deck" % [label(variant,"stands"),least*1000.0])

## Every lamp that the game knows lies on a glass of the model, looks out freely and has its light there.
func lamps_free(variant: int, all: Dictionary) -> void:
    var m := EightArt.lamp_mounts(variant)
    var shell: String = SHELLS[variant]+":"
    var panes := [["head",m.head[0],[shell+"vanlamp_head"],Vector3.FORWARD],["head",m.head[1],[shell+"vanlamp_head"],Vector3.FORWARD]]
    var rear := [shell+"vanlamp_tail"] if variant == 0 else ["SplitRearBumper:Tail lamp"]
    panes += [["tail",m.tail[0],rear,Vector3.BACK],["tail",m.tail[1],rear,Vector3.BACK]]
    if variant == 0: # the white lamp of the flatbed is hung on by add_lenses()
        panes.append(["reverse",m.reverse,[shell+"vanlamp_reverse"],Vector3.BACK])
    for pane: Array in panes:
        var glass: Dictionary = all.get(pane[2][0],{})
        if glass.is_empty():
            check(false,"%s: no glass %s" % [label(variant,"lamps_free"),pane[2]])
            continue
        # From outside one meets the glass first, where the point says it is.
        var hit := meets([all],pane[1]+pane[3]*0.6,-pane[3])
        check(hit.get("name","") == pane[2][0] and hit.at.distance_to(pane[1]) < 0.02 and (pane[1]-hit.at).dot(pane[3]) > -0.01,"%s: the %s lamp of %.3v is on its glass: %s, %.0f mm away" % [label(variant,"lamps_free"),pane[0],pane[1],hit.get("name","nothing"),hit.at.distance_to(pane[1])*1000.0 if not hit.is_empty() else -1.0])
    check(signf(m.head[0].x) < 0.0 and is_equal_approx(m.head[0].x,-m.head[1].x) and is_equal_approx(m.tail[0].x,-m.tail[1].x) and m.reverse.x < 0.0 and m.tail_z >= m.tail[0].z,"%s: left, right and the red pool behind the lamps" % label(variant,"lamps_free"))
    # The bumper and its guard leave the headlamps and the corner lamps free. One looks at them from ahead and a little above.
    for name: String in [shell+"vanlamp_head",shell+"vanlamp_corner_l",shell+"vanlamp_corner_r"]:
        var looks_at := 0
        var hidden := {}
        for i in range(0,all[name].corners.size(),3):
            var at: Vector3 = (all[name].corners[i]+all[name].corners[i+1]+all[name].corners[i+2])/3.0
            for from: Vector3 in [Vector3(at.x,at.y+0.15,-5.0),Vector3(at.x*3.0,at.y+0.3,-5.0)]:
                var hit := meets([all],from,at-from)
                looks_at += 1
                if not hit.is_empty() and not hit.name.contains("vanlamp") and hit.at.distance_to(at) > 0.02:
                    hidden[hit.name] = hidden.get(hit.name,0)+1
        var share: int = hidden.values().reduce(func(sum: int, v: int) -> int: return sum+v,0)*100/looks_at
        check(share <= (35 if name.contains("corner") else 3),"%s: %s is free: %d %% of it lie behind %s" % [label(variant,"lamps_free"),name.get_slice(":",1),share,hidden])

## Each blade lies on the glass when it rests and when it has swept up; its pivot is where wiper_mount() says.
func wipers_sweep(variant: int, shell: Dictionary) -> void:
    var scene: Node3D = load(FILES[variant]).instantiate()
    var stock: Node3D = load(WIPERS).instantiate()
    root.add_child(scene)
    root.add_child(stock)
    for side: String in ["Left","Right"]:
        var pivot := scene.find_child("StockWiper"+side,true,false) as Node3D
        var part := scene.find_child("StockWiper%sGeometry" % side,true,false) as MeshInstance3D
        var same := stock.find_child("StockWiper"+side,true,false) as Node3D
        check((EightArt.wiper_mount(variant)*same.transform).is_equal_approx(pivot.transform),"%s: the %s pivot stands at the mount" % [label(variant,"wipers_sweep"),side.to_lower()])
        var rest := pivot.basis
        var way := 1.0 if side == "Left" else -1.0
        var near := INF
        var far := 0.0
        var off := 0
        for step in 5:
            pivot.basis = rest*Basis(Vector3.BACK,way*SWEEP*step/4.0)
            for p: Vector3 in part.mesh.get_faces():
                var at := part.global_transform*p-LIFTED
                if at.distance_to(pivot.global_position-LIFTED) < 0.12:
                    continue
                var hit := meets([{"glass":shell["Clear glazing"]}],at+Vector3(0,0,-0.3),Vector3.BACK)
                if hit.is_empty() or hit.at.z > -1.0:
                    off += 1
                    continue
                near = minf(near,hit.at.z-at.z)
                far = maxf(far,hit.at.z-at.z)
        check(off == 0 and near > 0.0 and far < 0.075,"%s: the %s blade moves %.0f to %.0f mm before the glass, %d points beside it" % [label(variant,"wipers_sweep"),side.to_lower(),near*1000.0,far*1000.0,off])
    scene.free()
    stock.free()

## How near a triangle comes to the axle of a wheel within its width; INF beside it.
func axle_distance(a: Vector3, b: Vector3, c: Vector3, hub: Vector2, side: float) -> float:
    var inner := Plane(Vector3.LEFT*side,-WHEEL_X.x)
    var outer := Plane(Vector3.RIGHT*side,WHEEL_X.y)
    var rest := Geometry3D.clip_polygon(Geometry3D.clip_polygon(PackedVector3Array([a,b,c]),inner),outer)
    if rest.size() < 3:
        return INF
    var flat := PackedVector2Array(Array(rest).map(func(p: Vector3) -> Vector2: return Vector2(p.y,p.z)))
    if Geometry2D.is_point_in_polygon(hub,flat):
        return 0.0
    var near := INF
    for i in flat.size():
        near = minf(near,hub.distance_to(Geometry2D.get_closest_point_to_segment(hub,flat[i],flat[(i+1)%flat.size()])))
    return near

## Nothing of the model but the axles themselves is where a wheel goes, from hanging down to pushed up.
func wheels_free(variant: int, all: Dictionary) -> void:
    var least := INF
    var where := ""
    for name: String in all:
        var corners: PackedVector3Array = all[name].corners
        for i in range(0,corners.size(),3):
            var xs := [corners[i].x,corners[i+1].x,corners[i+2].x]
            if maxf(absf(xs.min()),absf(xs.max())) <= WHEEL_X.x or [corners[i].y,corners[i+1].y,corners[i+2].y].min() > 1.0:
                continue
            for z: float in AXLES:
                # The beam of the axle ends in the wheel.
                if name.begins_with("Chassis8x8") and [corners[i],corners[i+1],corners[i+2]].all(func(p: Vector3) -> bool: return Vector2(p.y,p.z-z).length() < 0.08):
                    continue
                for side: float in [-1.0,1.0]:
                    for y: float in TRAVEL:
                        var near := axle_distance(corners[i],corners[i+1],corners[i+2],Vector2(y,z),side)
                        if near < least:
                            least = near
                            where = "%s beside the axle %.2f" % [name,z]
    check(least > LUGS+0.008,"%s: the wheels at full travel stay %.0f mm away from the body, the nearest is %s" % [label(variant,"wheels_free"),(least-LUGS)*1000.0,where])

## The arches of the ordinary van are walls now, and no look from the side passes between body, sill and frame.
func sides_closed(variant: int, shell: Dictionary, all: Dictionary) -> void:
    var ends: Array = [[-1.78,1.78],[-1.78,-0.62]][variant]
    for side: float in [-1.0,1.0]:
        var deep := 0
        var through := 0
        var last := Vector3.ZERO
        for i in int((ends[1]-ends[0])/0.02)+1:
            var z: float = ends[0]+i*0.02+0.0007
            for j in 14: # the wall down to the sill
                var y := 0.3303+j*0.02
                var hit := meets([shell],Vector3(side*1.5,y,z),Vector3(-side,0,0))
                if hit.is_empty() or absf(hit.at.x) < 0.83: # no deeper than the filler pockets
                    deep += 1
                    last = Vector3(side,y,z)
            for j in 17: # from the axles up to the doors, level and a little aslant
                for rise: float in [-0.12,0.0,0.12]:
                    if meets([all],Vector3(side*1.5,0.3003+j*0.025-rise*0.5,z),Vector3(-side,rise,0)).is_empty():
                        through += 1
                        last = Vector3(side,0.3003+j*0.025,z)
        check(deep == 0 and through == 0,"%s: %s: %d looks go past the wall and %d through the whole car, the last at %.2v" % [label(variant,"sides_closed"),"left" if side < 0.0 else "right",deep,through,last])

## From below one sees a floor and nothing of the cabin.
func belly_closed(variant: int, shell: Dictionary) -> void:
    var through := 0
    var last := Vector3.ZERO
    var looked := 0
    for i in 34:
        for j in [78,27][variant]:
            var to := Vector3(-0.8253+i*0.05,0.31,-1.9007+j*0.05)
            for way: Vector3 in [Vector3(0,1,0),Vector3(0.6,1,0),Vector3(-0.6,1,0),Vector3(0,1,0.8),Vector3(0,1,-0.8)]:
                looked += 1
                var hit := meets([shell],to-way,way)
                if hit.is_empty() or hit.at.y > 0.33:
                    through += 1
                    last = to
    check(through == 0,"%s: %d of %d looks from below go into the body, the last at %.2v" % [label(variant,"belly_closed"),through,looked,last])

## The cab ends behind its front doors in one wall with two windows, outside and inside, and round corners like the van's.
func cab_back() -> void:
    var shell := shell_of(1)
    var window := func(p: Vector3) -> bool: return absf(p.x) > 0.045 and absf(p.x) < 0.635 and p.y > 1.085 and p.y < 1.465
    # From behind: the wall everywhere, without a seam; only the handle of a door or a seal may stand before it.
    var deep := 0
    var seams := 0
    var last := Vector3.ZERO
    for line: Array in [[Vector3(-0.90,0.3303,2.0),Vector3(0.004,0,0),451,Vector3(0,0.03,0),40],[Vector3(-0.8903,0.335,2.0),Vector3(0,0.004,0),295,Vector3(0.03,0,0),60]]:
        for j: int in line[4]:
            var far := PackedFloat32Array()
            for i: int in line[2]:
                var from: Vector3 = line[0]+line[1]*i+line[3]*j
                var hit := meets([shell],from,Vector3.FORWARD)
                var skip: bool = window.call(from) or absf(from.x) > 0.78 # there the corner goes round
                far.append(-1.0 if skip else hit.get("far",9.0))
                if not skip and (hit.is_empty() or hit.at.z < BACK-0.08):
                    deep += 1
                    last = from
            for i in range(4,far.size()-4):
                if minf(minf(far[i-4],far[i+4]),far[i]) > 0.0 and absf(far[i-4]-far[i+4]) < 0.002 and far[i] > maxf(far[i-4],far[i+4])+0.0025:
                    seams += 1
                    last = line[0]+line[1]*i+line[3]*j
    check(deep == 0,"cab_back: %d looks from behind go past the back wall, the last from %.2v" % [deep,last])
    check(seams == 0,"cab_back: no seam in the back wall: %d, the last at %.2v" % [seams,last])
    for side: float in [-1.0,1.0]:
        # Through the window out of the windscreen, and back: nothing but glass on the way.
        var seen := 0
        for i in 9:
            for j in 5:
                var at := Vector3(side*(0.14+i*0.05),1.19+j*0.045,BACK)
                var blocked := false
                for way: Vector3 in [Vector3.BACK,Vector3.FORWARD]:
                    var hit := meets([shell],at-way*0.25,way)
                    blocked = blocked or hit.get("name","") != "Clear glazing" or not meets([shell],hit.at+way*0.05,way).is_empty() and way == Vector3.BACK
                seen += int(not blocked)
        check(seen == 45,"cab_back: one looks through the %s window from outside and inside: %d of 45" % ["left" if side < 0.0 else "right",seen])
    # From the front, aslant as through the windscreen: between the windows the wall is one sheet. The edge of a rear door
    # of the van, standing in from it, would take the light from the side and show as a line.
    var edges := 0
    var looks_in := 0
    for from: Vector3 in [Vector3(0.48,1.35,-1.235),Vector3(-0.48,1.35,-1.235),Vector3(0.25,1.37,-1.75),Vector3(-0.25,1.37,-1.75)]:
        for i in 90:
            for j in 17:
                var at := Vector3(-0.0445+i*0.001,1.0+j*0.03,2.0)
                var sheet := meets([{"olive":shell.olive}],at,Vector3.FORWARD)
                var hit := meets([{"olive":shell.olive}],from,sheet.at-from)
                looks_in += 1
                if hit.is_empty() or hit.at.distance_to(sheet.at) > 0.003:
                    edges += 1
                    last = at
    check(edges == 0,"cab_back: %d of %d looks from the front meet an edge before the wall between the windows, the last at %.3v" % [edges,looks_in,last])
    # From the seats: a wall all over, no sky but in the windows, and no end of the former van's panels.
    var holes := 0
    for from: Vector3 in [Vector3(0.013,1.15,-1.2),Vector3(-0.48,1.35,-1.235),Vector3(0.48,1.35,-1.235)]:
        for i in 61:
            for j in 33:
                var to := Vector3(-0.90+i*0.03,0.42+j*0.035,-0.56)
                var hit := meets([shell],from,to-from)
                if hit.is_empty() or hit.name == "Clear glazing" and absf(hit.at.x) < 0.80 and not window.call(hit.at):
                    holes += 1
                    last = to
    check(holes == 0,"cab_back: %d looks from the seats leave the cab beside its windows, the last to %.2v" % [holes,last])
    # The corners and the roof are round like those of the van: the rear end is the van's own, moved up.
    var van := shell_of(0)
    var wall := [meets([van],Vector3(0.66,0.7,5),Vector3.FORWARD).at.z,meets([shell],Vector3(0.66,0.7,5),Vector3.FORWARD).at.z]
    var worst := 0.0
    for y: float in [0.85,1.10,1.25,1.40,1.50]: # beside the rear lamps, which the cab has not
        for i in 30:
            var x := 0.72+i*0.0075
            var far := []
            for k in 2:
                var hit := meets([{"olive":[van,shell][k].olive}],Vector3(x,y,wall[k]+1.0),Vector3.FORWARD)
                far.append(hit.get("far",9.0))
            if far.max() < 1.6:
                worst = maxf(worst,absf(far[0]-far[1]))
    check(worst < 0.004,"cab_back: its corners are round like those of the van, off by %.0f mm at most" % (worst*1000.0))
