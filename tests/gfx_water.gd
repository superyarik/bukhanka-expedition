extends SceneTree
## The two fords: the drawn water and the height a wheel finds lie where they are written down here, and their
## edges in the ground; the new look (ford_visuals.gd) flows one way without a jump, and its baked maps fit the ground.
## Run plain, with -- --mobile-quality and with -- --gfx-disable=water.
const Terrain = preload("res://expedition_terrain.gd")
const Fords = preload("res://ford_visuals.gd")
const WetSpray = preload("res://wheel_wet_spray.gd")
const GraphicsProfile = preload("res://graphics_profile.gd")
const MobileQuality = preload("res://mobile_quality.gd")
const SINK := 0.022 # a contact is wet when it lies more than this under the water
# What is drawn and what a wheel is told differ at the pond by half of its disc.
const MILL_Y := -0.305
const STONE_Y := 2.844
const STONE_LEVEL := 2.85
const POND_Y := -0.735
var failures := 0
var course: Node3D

## Counts the flat glints of the old mill ford.
class Course extends Terrain:
    var glints := 0
    func _put(kind: String,p: Vector3,s: Vector3,c: Color,yaw: float=0.0,roll: float=0.0) -> void:
        glints += int(is_equal_approx(s.y,0.009))
        super(kind,p,s,c,yaw,roll)

class Errors extends Logger:
    var seen := PackedStringArray()
    func _log_error(_function: String,_file: String,_line: int,code: String,rationale: String,_notify: bool,_type: int,_traces: Array[ScriptBacktrace]) -> void:
        seen.append(rationale if rationale else code)

func _initialize() -> void:
    call_deferred("_run")

func check(ok: bool, label: String) -> void:
    print(("PASS " if ok else "FAIL ") + label)
    failures += int(not ok)

func _run() -> void:
    course = Course.new()
    root.add_child(course)
    await physics_frame
    surface_and_contact_unchanged()
    the_pond_has_a_shore()
    the_fords_have_shores()
    uv_runs_downstream()
    if GraphicsProfile.disabled("water"):
        the_old_look_is_back()
    else:
        masks_fit_the_ground()
        profiles_give_their_material()
        waves_know_the_river()
        for wheels: PackedVector2Array in [FOUR,EIGHT]:
            contact_once(wheels)
            pool_bounded(wheels)
            teleport_resets(wheels)
        an_entry_waits_for_a_ring()
    course.free()
    flow_does_not_jump()
    shaders_are_cheap()
    await in_the_game()
    print("FAILURES ",failures)
    quit(mini(failures,1))

# Where the wheels of both vans stand, x to the side, y ahead (axle_art.gd, EIGHT_AXLE_Z of vehicle.gd).
const FOUR: PackedVector2Array = [Vector2(-0.72,1.15),Vector2(0.72,1.15),Vector2(-0.72,-1.15),Vector2(0.72,-1.15)]
const EIGHT: PackedVector2Array = [Vector2(-0.95,1.69),Vector2(0.95,1.69),Vector2(-0.95,0.64),Vector2(0.95,0.64),
    Vector2(-0.95,-0.64),Vector2(0.95,-0.64),Vector2(-0.95,-1.69),Vector2(0.95,-1.69)]
const FRAME := 1.0/60.0

func mill() -> MeshInstance3D:
    return course.get_node("ShallowFord")

func stone() -> MeshInstance3D:
    return course.get_node("Destinations/StoneFord")

## The cross sections in the numbers of 0.46.0, [x, z of one bank, z of the other]: written out here,
## so that the test does not follow a change of the layout. The axes and the heights are those of 0.42.0.
func mill_sections() -> Array:
    return range(54).map(func(i: int) -> Array:
        var x := -34.0+i*2.0
        var axis := 239.0+1.65*sin((x+5.0)*0.073)+0.027*(x+5.0)
        return [x,axis-5.5,axis+5.5])

func stone_sections() -> Array:
    return range(29).map(func(i: int) -> Array:
        var x := 412.0+i*4.0
        var axis := 65.0+2.1*sin((x-468.0)*0.041)
        var half := 10.6*lerpf(1.0,0.8,smoothstep(15.0,25.0,absf(x-468.0)))*lerpf(0.42,1.0,smoothstep(0.0,18.0,56.0-absf(x-468.0)))
        return [x,axis-half,axis+half])

func surface_and_contact_unchanged() -> void:
    # The water, its sections, where it is drawn, and under which height a contact is wet.
    for ford: Array in [["mill",mill(),mill_sections(),MILL_Y,MILL_Y],["stone",stone(),stone_sections(),STONE_Y,STONE_LEVEL]]:
        var label: String = "surface_and_contact_unchanged: the %s ford" % ford[0]
        var node: MeshInstance3D = ford[1]
        var sections: Array = ford[2]
        var faces := node.mesh.get_faces()
        check(node.global_transform==Transform3D.IDENTITY and faces.size()==(sections.size()-1)*6,"%s has %d triangles in place" % [label,faces.size()/3])
        var banks := PackedVector3Array()
        for section: Array in sections:
            banks.append_array([Vector3(section[0],ford[3],section[1]),Vector3(section[0],ford[3],section[2])])
        var used := {}
        var stray := 0
        for p in faces:
            var near := -1
            for i in banks.size():
                if banks[i].distance_to(p)<0.001: near = i
            stray += int(near<0)
            used[near] = true
        check(stray==0 and used.size()==banks.size(),"%s: its vertices are the %d points of the banks (%d stray)" % [label,banks.size(),stray])
        var wrong := PackedStringArray()
        var points := 0
        # On the joints, beside them and between them, from bank to bank.
        for i in sections.size()-1:
            for share: float in [0.0,0.01,0.5,0.99]:
                var x := lerpf(sections[i][0],sections[i+1][0],share)
                var lo := lerpf(sections[i][1],sections[i+1][1],share)
                var hi := lerpf(sections[i][2],sections[i+1][2],share)
                for place: Array in [[lo-0.03,false],[lo+0.03,true],[lerpf(lo,hi,0.25),true],[(lo+hi)*0.5,true],[lerpf(lo,hi,0.75),true],[hi-0.03,true],[hi+0.03,false]]:
                    points += 1
                    var z: float = place[0]
                    var at := "(%.2f, %.2f)" % [x,z]
                    var drawn := drawn_y(faces,i*6,x,z)
                    if is_finite(drawn)!=place[1] or (place[1] and absf(drawn-ford[3])>0.001): wrong.append("drawn "+at)
                    # A wheel deep under water, just wet, just dry and lifted over it.
                    for wheel: Array in [[-0.6,true],[-SINK-0.002,true],[-SINK+0.002,false],[0.0,false],[0.4,false]]:
                        var found: float = course.water_y_at_contact(Vector3(x,ford[4]+wheel[0],z))
                        var want: bool = place[1] and wheel[1]
                        if is_finite(found)!=want or (want and absf(found-ford[3])>0.001): wrong.append("contact %+.3f at %s" % [wheel[0],at])
        check(points>700 and wrong.is_empty(),"%s: the drawn height and the contacts at %d points %s" % [label,points,", ".join(wrong.slice(0,4))])
        check(not is_finite(course.water_y_at_contact(Vector3(sections[0][0]-0.05,ford[4]-0.5,(sections[0][1]+sections[0][2])*0.5)))
            and not is_finite(course.water_y_at_contact(Vector3(sections[-1][0]+0.05,ford[4]-0.5,(sections[-1][1]+sections[-1][2])*0.5))),label+" ends where it ended")
    var pond: Array[Node] = course.find_children("*","MeshInstance3D",false,false).filter(func(part: MeshInstance3D) -> bool: return part.mesh is CylinderMesh)
    check(pond.size()==1 and pond[0].position==Vector3(-125,-0.75,-341) and pond[0].scale==Vector3(52,1,28)
        and pond[0].material_override is StandardMaterial3D and pond[0].material_override.albedo_color==Color("#668d8e"),"the pond lies in its basin, in its own material")
    for wheel: Array in [[-0.6,true],[-SINK-0.002,true],[-SINK+0.002,false],[0.4,false]]:
        check(is_finite(course.water_y_at_contact(Vector3(-125.0+51.0,POND_Y+wheel[0],-341)))==wheel[1],"the pond: a contact at %+.3f is %s" % [wheel[0],"wet" if wheel[1] else "dry"])
    check(not is_finite(course.water_y_at_contact(Vector3(-125.0+51.8,POND_Y-0.5,-341))),"the pond ends at its edge")

## The water of the pond is a flat disc: all of its edge lies inside the drawn ground, which the wheels feel too,
## or the water hangs in the air beside a slope.
func the_pond_has_a_shore() -> void:
    var pond: MeshInstance3D = course.find_children("*","MeshInstance3D",false,false).filter(func(part: MeshInstance3D) -> bool: return part.mesh is CylinderMesh)[0]
    var hanging := PackedStringArray()
    var lowest := INF
    var leaks := PackedStringArray()
    for i in 144:
        var way := Vector3(cos(TAU*i/144.0),0,sin(TAU*i/144.0))
        # The disc has 40 straight sides: the edge lies between these two rings.
        for ring: float in [0.995,1.0]:
            var at := pond.global_transform*(way*ring)
            var over := ground_y(at.x,at.z)-POND_Y
            lowest = minf(lowest,over)
            if over<0.0: hanging.append("%.2f m at %d deg" % [over,i*360/144])
        # From the middle outwards there is one shore, and no water again behind it.
        var shore := false
        for step in range(4,40):
            var at := pond.global_transform*(way*step/40.0)
            var dry := ground_y(at.x,at.z)>POND_Y
            if shore and not dry:
                leaks.append("%d deg" % (i*360/144))
                break
            shore = shore or dry
    check(hanging.is_empty(),"the edge of the pond lies inside the ground, %.2f m under it at least; over the air: %d of 288 points %s" % [lowest,hanging.size(),", ".join(hanging.slice(0,4))])
    check(leaks.is_empty(),"the pond has one shore all round %s" % ", ".join(leaks.slice(0,4)))

## The strips of both fords are flat too: their two long edges and both ends lie inside the drawn ground.
func the_fords_have_shores() -> void:
    for ford: Array in [["mill",mill()],["stone",stone()]]:
        var banks := [{},{}] # of both sides: x -> z
        var arrays: Array = ford[1].mesh.surface_get_arrays(0)
        for i in arrays[Mesh.ARRAY_VERTEX].size():
            var p: Vector3 = arrays[Mesh.ARRAY_VERTEX][i]
            banks[int(arrays[Mesh.ARRAY_TEX_UV][i].y>0.5)][p.x] = p.z
        var level: float = arrays[Mesh.ARRAY_VERTEX][0].y
        var xs: Array = banks[0].keys()
        xs.sort()
        var edge: Array[Vector2] = []
        for side: Dictionary in banks:
            for i in xs.size()-1:
                for step in 8:
                    edge.append(Vector2(xs[i],side[xs[i]]).lerp(Vector2(xs[i+1],side[xs[i+1]]),step/8.0))
        for x: float in [xs[0],xs[-1]]:
            for step in 33:
                edge.append(Vector2(x,lerpf(banks[0][x],banks[1][x],step/32.0)))
        var hanging := PackedStringArray()
        var lowest := INF
        for p in edge:
            var over := ground_y(p.x,p.y)-level
            lowest = minf(lowest,over)
            if over<0.0: hanging.append("%.2f m at (%.1f, %.1f)" % [over,p.x,p.y])
        check(hanging.is_empty(),"the edges and the ends of the %s ford lie inside the ground, %.2f m under it at least; over the air: %d of %d points %s" % [ford[0],lowest,hanging.size(),edge.size(),", ".join(hanging.slice(0,4))])

## The ground as it is drawn: its collider has the same triangles.
func ground_y(x: float,z: float) -> float:
    var skip: Array[RID] = []
    while true:
        var ray := PhysicsRayQueryParameters3D.create(Vector3(x,40,z),Vector3(x,-40,z),1,skip)
        var hit := course.get_world_3d().direct_space_state.intersect_ray(ray)
        if hit.is_empty(): return -INF
        if not hit.collider.is_in_group("SceneryCollision"): return hit.position.y
        skip.append(hit.rid)
    return -INF

## The height of the triangles over (x, z), looked for from the vertex `first` on through one segment.
func drawn_y(faces: PackedVector3Array,first: int,x: float,z: float) -> float:
    for t in range(first,first+6,3):
        var a := faces[t]
        var ab := faces[t+1]-a
        var ac := faces[t+2]-a
        var area := ab.x*ac.z-ab.z*ac.x
        var u := ((x-a.x)*ac.z-(z-a.z)*ac.x)/area
        var v := (ab.x*(z-a.z)-ab.z*(x-a.x))/area
        if u>=-0.0001 and v>=-0.0001 and u+v<=1.0001:
            return a.y+ab.y*u+ac.y*v
    return -INF

func uv_runs_downstream() -> void:
    for ford: Array in [["mill",mill(),mill_sections()],["stone",stone(),stone_sections()]]:
        var arrays: Array = ford[1].mesh.surface_get_arrays(0)
        var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
        var uvs: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV]
        var way := [0.0]
        for i in range(1,ford[2].size()):
            var from: Array = ford[2][i-1]
            var to: Array = ford[2][i]
            way.append(way[-1]+Vector2(to[0]-from[0],(to[1]+to[2]-from[1]-from[2])*0.5).length())
        var wrong := 0
        for i in vertices.size():
            var at := 0
            while absf(ford[2][at][0]-vertices[i].x)>0.001: at += 1
            var bank := 0.0 if absf(vertices[i].z-ford[2][at][1])<0.001 else 1.0
            # The old shader of the stone ford counts its ripples in sections.
            var share: float = at/36.0 if GraphicsProfile.disabled("water") and ford[0]=="stone" else way[at]/way[-1]
            wrong += int(uvs[i].distance_to(Vector2(share,bank))>0.00001)
        check(wrong==0 and way[-1]>ford[2][-1][0]-ford[2][0][0],
            "uv_runs_downstream: the %s ford, U the share of %.1f m towards +X, V from bank to bank (%d of %d vertices differ)" % [ford[0],way[-1],wrong,vertices.size()])

func the_old_look_is_back() -> void:
    check(course.fords==null and course.get_node_or_null("Fords")==null,"--gfx-disable=water: no node of the new look")
    check(course.glints==72,"--gfx-disable=water: the %d flat glints of the mill ford" % course.glints)
    check(mill().material_override==course.ground_material(),"--gfx-disable=water: the mill ford wears the material of the ground")
    var old: Material = stone().material_override
    check(old is ShaderMaterial and old.shader.resource_path.is_empty() and "TIME*2.9" in old.shader.code,"--gfx-disable=water: the stone ford has its old shader")

## The maps are baked by tools/bake_fords.gd: after a change of the ground they have to be baked again.
func masks_fit_the_ground() -> void:
    check(course.glints==0,"the new look builds no flat glints")
    for ford: Array in [[&"mill",mill(),mill_sections()],[&"stone",stone(),stone_sections()]]:
        var deep: float = Fords.FORDS[ford[0]].deep
        var bed := picture(Fords.ART+"%s.png" % ford[0])
        var flow := picture(Fords.ART+"%s_flow.png" % ford[0])
        check(bed.get_size()==Fords.MAP_SIZE and flow.get_size()==Fords.MAP_SIZE,"masks_fit_the_ground: the maps of the %s ford are %s" % [ford[0],bed.get_size()])
        var lines: Array = ford[2]
        var way := [0.0]
        for i in range(1,lines.size()):
            way.append(way[-1]+Vector2(lines[i][0]-lines[i-1][0],(lines[i][1]+lines[i][2]-lines[i-1][1]-lines[i-1][2])*0.5).length())
        var samples := 0
        var apart := 0.0
        var backwards := 0
        var rims := [0.0,0.0]
        var wet := 0
        for x in range(1,Fords.MAP_SIZE.x,3):
            var at: float = (x+0.5)/Fords.MAP_SIZE.x*way[-1]
            var i := 0
            while way[i+1]<at: i += 1
            var t := inverse_lerp(way[i],way[i+1],at)
            for y in range(0,Fords.MAP_SIZE.y,3):
                var v := (y+0.5)/Fords.MAP_SIZE.y
                var z := lerpf(lerpf(lines[i][1],lines[i+1][1],t),lerpf(lines[i][2],lines[i+1][2],t),v)
                var real := clampf(ford[1].mesh.get_aabb().position.y-ground(lerpf(lines[i][0],lines[i+1][0],t),z),-Fords.DRY,deep)
                var held := bed.get_pixel(x,y)
                apart = maxf(apart,absf(held.r*(deep+Fords.DRY)-Fords.DRY-real))
                samples += 1
                if real>0.02:
                    wet += 1
                    backwards += int(flow.get_pixel(x,y).r<0.5)
        check(samples>900 and wet>200 and apart<0.02,"masks_fit_the_ground: the %s ford, %d samples of the depth, at most %.3f m from the ground" % [ford[0],samples,apart])
        check(backwards==0,"masks_fit_the_ground: the %s ford runs downstream everywhere (%d of %d against it)" % [ford[0],backwards,wet])
        for x in Fords.MAP_SIZE.x:
            for bank in 2:
                rims[bank] = maxf(rims[bank],bed.get_pixel(x,bank*(Fords.MAP_SIZE.y-1)).b)
        check(rims.max()<0.25,"masks_fit_the_ground: the %s ford ends at both banks (%.2f and %.2f)" % [ford[0],rims[0],rims[1]])

func picture(path: String) -> Image:
    return (load(path) as Texture2D).get_image()

func ground(x: float,z: float) -> float:
    var query := PhysicsRayQueryParameters3D.create(Vector3(x,60,z),Vector3(x,-20,z))
    while true:
        var hit := course.get_world_3d().direct_space_state.intersect_ray(query)
        if hit.is_empty(): return INF
        if hit.collider.has_meta("winter_ground"): return hit.position.y
        query.exclude += [hit.rid] # a building
    return INF

func profiles_give_their_material() -> void:
    var phone := GraphicsProfile.resolve(&"mobile",true,false)
    var pc := GraphicsProfile.resolve(&"balanced",false,false)
    check(phone.water_detail==false and pc.water_detail==true and GraphicsProfile.resolve(&"ultra",false,false).water_detail==true
        and GraphicsProfile.resolve(&"ultra",false,true).water_detail==false and GraphicsProfile.resolve(&"",true,true).water_detail==false,
        "water_detail: the full water on a PC, the simple one on phones and in every browser")
    check(shader_of(mill())==Fords.SIMPLE and shader_of(stone())==Fords.SIMPLE,"without a profile the water is the simple one")
    var fords: Node3D = course.fords
    fords.set_light({&"daylight":Vector3(1.1,1.2,1.3)})
    var nodes := Performance.get_monitor(Performance.OBJECT_NODE_COUNT)
    var gone: Array[WeakRef] = []
    for profile: Dictionary in [phone,pc,phone]:
        for id: StringName in Fords.FORDS:
            gone.append(weakref(fords.mesh_of(id).material_override))
            fords.bind_ford(id,fords.mesh_of(id),fords.length_of(id),profile)
            var material: ShaderMaterial = fords.mesh_of(id).material_override
            check(shader_of(fords.mesh_of(id))==(Fords.FULL if profile.water_detail else Fords.SIMPLE) and material.get_shader_parameter("daylight")==Vector3(1.1,1.2,1.3),
                "the %s profile: the %s ford has its shader and the light that shines" % [profile.id,id])
            check(fords.is_processing()!=profile.water_detail,"the %s profile %s the lamps of the van" % [profile.id,"leaves the engine" if profile.water_detail else "follows"])
            check((material.get_shader_parameter("current")!=null)==profile.water_detail,"the %s profile %s the map of the stream" % [profile.id,"loads" if profile.water_detail else "does not load"])
    check(gone.all(func(old: WeakRef) -> bool: return old.get_ref()==null) and Performance.get_monitor(Performance.OBJECT_NODE_COUNT)==nodes,
        "phone, PC, phone: nothing of the former looks stays")
    check(fords.mesh_of(&"mill")==mill() and fords.mesh_of(&"stone")==stone() and mill().material_override!=stone().material_override
        and mill().material_override.shader==stone().material_override.shader,"both fords: one shader, a material each")
    check(mill().material_override.get_shader_parameter("phase")!=stone().material_override.get_shader_parameter("phase"),"the fords do not move in step")

## The rings that live: [place, age].
func rings(fords: Node3D) -> Array:
    var found := []
    for i in fords._waves.multimesh.visible_instance_count:
        if fords._clock-fords._births[i]<Fords.WAVE_LIFE: found.append([fords._places[i],fords._clock-fords._births[i]])
    return found

## Wheels that the waves still follow.
func in_water(fords: Node3D) -> int:
    return fords._tracks.filter(func(track: RefCounted) -> bool: return fords._time-track.seen<=Fords.WAVE_GAP).size()

## One frame of a van at `place` that goes towards +Z: what wheel_wet_spray.gd tells of each wheel. The water begins at `bank`.
func roll(fords: Node3D,wheels: PackedVector2Array,place: Vector3,speed: float,bank: float=-INF) -> void:
    for i in wheels.size():
        var p := place+Vector3(wheels[i].x,0,wheels[i].y)
        if p.z>=bank: fords.push_contact(i,p,Vector3(0,0,speed),FRAME)
    fords.advance(FRAME)

## Another number of rings for the phone and the PC: the same checks with both.
func each_pool(fords: Node3D) -> Array:
    return [[false,16],[true,32]].map(func(pool: Array) -> Array: return [pool[1],func() -> void:
        fords.bind_ford(&"stone",stone(),fords.length_of(&"stone"),{"water_detail":pool[0]})])

func contact_once(wheels: PackedVector2Array) -> void:
    var fords: Node3D = course.fords
    var place := Vector3(468,STONE_Y+0.02,65)
    for pool: Array in each_pool(fords):
        pool[1].call()
        var label := "contact_once: %d wheels, %d rings at most" % [wheels.size(),pool[0]]
        check(not fords.get_node("WheelWaves").visible and rings(fords).is_empty(),label+": still water shows none")
        roll(fords,wheels,place,3.0)
        check(rings(fords).size()==wheels.size() and fords.get_node("WheelWaves").visible,"%s: a wheel that touches the water leaves one (%d)" % [label,rings(fords).size()])
        for i in 20: roll(fords,wheels,place,3.0)
        check(rings(fords).size()==wheels.size(),"%s: and no more on the spot (%d)" % [label,rings(fords).size()])
        # Alone, so that no other wheel has left a ring there: after 0.45 m, and not within 0.08 s.
        fords.clear_waves()
        var left := PackedFloat32Array()
        for i in 60:
            fords.push_contact(0,place+Vector3(0,0,i*0.02),Vector3(0,0,1.2),FRAME)
            if rings(fords).size()>left.size(): left.append(i*0.02)
            fords.advance(FRAME)
        check(left.size()==3 and absf(left[1]-0.45)<0.021 and absf(left[2]-left[1]-0.45)<0.021,"%s: the next ones follow after 0.45 m: %s" % [label,left])
        fords.clear_waves()
        for i in 4: fords.push_contact(0,place+Vector3(0,0,i*2.0),Vector3.ZERO,0.02); fords.advance(0.02)
        check(rings(fords).size()==1,"%s: not within 0.08 s (%d)" % [label,rings(fords).size()])
        # Two that enter in one frame, one in the track of the other, at many times of the clock.
        var pairs := 0
        for i in 60:
            fords.clear_waves()
            fords.push_contact(5,place+Vector3(6,0,0),Vector3.ZERO,FRAME)
            for k in i+1: fords.advance(FRAME)
            for wheel in 2: fords.push_contact(wheel,place-Vector3(0,0,wheel*0.3),Vector3(0,0,3),FRAME)
            pairs += int(rings(fords).size()==3)
        check(pairs==60,"%s: what comes in the same frame is no wake yet (%d of 60)" % [label,pairs])

## The pool is enough at every speed: no ring gives way while it can be seen, and the wake has no hole.
func pool_bounded(wheels: PackedVector2Array) -> void:
    var fords: Node3D = course.fords
    var nodes := Performance.get_monitor(Performance.OBJECT_NODE_COUNT)
    for pool: Array in each_pool(fords):
        pool[1].call()
        # Here the drives are longer than the ford is wide, and there are waves only in its box.
        var ford: RefCounted = fords._bound[&"stone"]
        var box: AABB = ford.box
        ford.box = box.expand(Vector3(468,STONE_Y,140))
        for kmh: float in [3.0,5.0,8.0,12.0,18.0,25.0,40.0]:
            var speed := kmh/3.6
            # An axle that comes later than WAVE_FRESH after the one that led has waves of its own.
            var leaders := 2
            var lead := wheels[0].y
            for i in range(2,wheels.size(),2):
                if lead-wheels[i].y>speed*Fords.WAVE_FRESH:
                    lead = wheels[i].y
                    leaders += 2
            var step := maxf(Fords.WAVE_STEP,speed*maxf(Fords.WAVE_PAUSE,Fords.WAVE_LIFE*leaders/pool[0]))
            var behind := speed*(Fords.WAVE_LIFE-Fords.WAVE_FRESH)
            fords.clear_waves()
            var most := 0
            var cut := 0.0  # seconds of life that a ring has lost to a new one
            var hole := 0.0 # metres without a ring behind the last wheel
            for i in int((5.0+12.0/speed)/FRAME):
                var before := rings(fords)
                var z := 60.0+i*FRAME*speed
                roll(fords,wheels,Vector3(468,STONE_Y+0.02,z),speed,62.0)
                var now := rings(fords)
                most = maxi(most,now.size())
                for ring: Array in before:
                    if not now.any(func(other: Array) -> bool: return other[0]==ring[0]): cut = maxf(cut,Fords.WAVE_LIFE-FRAME-ring[1])
                if z+wheels[-1].y-behind<62.0: continue # still driving in
                for side: float in [-1.0,1.0]:
                    var from: float = z+wheels[-1].y
                    var row := now.filter(func(ring: Array) -> bool: return signf(ring[0].x-468.0)==side and ring[0].z<from).map(func(ring: Array) -> float: return ring[0].z)
                    row.append_array([from,from-behind])
                    row.sort()
                    for k in range(1,row.size()):
                        if row[k]>from-behind: hole = maxf(hole,row[k]-row[k-1])
            check(most<=pool[0] and fords._waves.multimesh.visible_instance_count<=pool[0] and cut<0.25 and hole<step*1.25+2.0*speed*FRAME,
                "pool_bounded: %d wheels at %d km/h: %d of %d rings, %d wheels leave them, one dies %.2f s early, %.2f m from ring to ring (%.2f)" % [wheels.size(),kmh,most,pool[0],leaders,cut,hole,step])
        ford.box = box
    check(Performance.get_monitor(Performance.OBJECT_NODE_COUNT)==nodes,"pool_bounded: no node for a ring")

func teleport_resets(wheels: PackedVector2Array) -> void:
    var fords: Node3D = course.fords
    var here := Vector3(468,STONE_Y+0.02,62)
    var there := Vector3(-5,MILL_Y+0.02,239)
    var at_wheels := func(place: Vector3) -> bool:
        return rings(fords).size()==wheels.size() and rings(fords).all(func(ring: Array) -> bool:
            return Array(wheels).any(func(wheel: Vector2) -> bool: return ring[0].distance_to(place+Vector3(wheel.x,0,wheel.y))<0.001))
    roll(fords,wheels,here,3.0)
    fords.clear_waves()
    check(rings(fords).is_empty() and not fords.get_node("WheelWaves").visible,"teleport_resets: %d wheels: a new place of the van clears the water" % wheels.size())
    roll(fords,wheels,there,3.0)
    check(at_wheels.call(there),"teleport_resets: rings only under the wheels at the new place")
    # A flight: no contact is told for a while, and nobody resets the wheels.
    for i in 100: fords.advance(FRAME)
    roll(fords,wheels,there+Vector3(0.1,0,0.1),3.0)
    check(at_wheels.call(there+Vector3(0.1,0,0.1)),"teleport_resets: after a flight the wheels enter anew, also close by (%d)" % rings(fords).size())
    # A bounce: back within WAVE_GAP the wheels go on, and come to their next ring by way and pause.
    for i in 10: fords.advance(FRAME)
    roll(fords,wheels,there+Vector3(0.1,0,0.3),3.0)
    check(at_wheels.call(there+Vector3(0.1,0,0.1)),"teleport_resets: a wheel that bounces does not enter anew (%d)" % rings(fords).size())
    fords.clear_waves()

## A wheel that comes back slowly while every ring still shows: it waits for one, and then enters with a whole circle.
func an_entry_waits_for_a_ring() -> void:
    var place := Vector3(468,STONE_Y+0.02,65)
    var water := MeshInstance3D.new()
    water.mesh = stone().mesh
    var waves := Watched.new()
    waves.car = RigidBody3D.new()
    waves.bind_ford(&"stone",water,course.fords.length_of(&"stone"),{})
    waves.push_contact(5,place,Vector3(0,0,1),FRAME)
    for i in 30: waves.advance(FRAME)
    for i in 4:
        for wheel in 4: waves.push_contact(wheel,place+Vector3(3+wheel*3,0,i*2),Vector3.ZERO,0.1)
        for k in 4: waves.advance(FRAME)
    waves.left = 0
    waves.circles = 0
    var waited := -1
    for i in 24:
        waves.push_contact(5,place+Vector3(0,0,0.05+i*FRAME),Vector3(0,0,1),FRAME)
        if waves.left>0 and waited<0: waited = i
        waves.advance(FRAME)
    check(waited>0 and waves.left==1 and waves.circles==1,"an_entry_waits_for_a_ring: served after %d frames, %d ring, %d whole circle" % [waited,waves.left,waves.circles])
    waves.car.free()
    waves.free()
    water.free()

## The number of a ring that the shader needs: where the banks are and how the stream runs.
func waves_know_the_river() -> void:
    var fords: Node3D = course.fords
    for ford: Array in [[&"mill",mill_sections(),MILL_Y],[&"stone",stone_sections(),STONE_Y]]:
        var lines: Array = ford[1]
        var wrong := PackedStringArray()
        for i in lines.size()-1:
            for share: Vector2 in [Vector2(0.02,0.1),Vector2(0.5,0.5),Vector2(0.97,0.8)]:
                var lo := lerpf(lines[i][1],lines[i+1][1],share.x)
                var hi := lerpf(lines[i][2],lines[i+1][2],share.x)
                var way := Vector2(lines[i+1][0]-lines[i][0],(lines[i+1][1]+lines[i+1][2]-lines[i][1]-lines[i][2])*0.5).normalized()
                var p := Vector3(lerpf(lines[i][0],lines[i+1][0],share.x),ford[2]+0.026,lerpf(lo,hi,share.y))
                var river: Basis = fords._river_at(p)
                if river.z.distance_to(Vector3(way.x,way.y,Fords.FORDS[ford[0]].speed))>0.001 or river.x.distance_to(Vector3(0,(p.z-lo)*way.x,(hi-p.z)*way.x))>0.001:
                    wrong.append("%s: %s" % [p,river])
        check(wrong.is_empty(),"waves_know_the_river: %s, its banks and its stream at %d places %s" % [ford[0],(lines.size()-1)*3,", ".join(wrong.slice(0,2))])
    for pool: Array in each_pool(fords):
        pool[1].call()
        fords.push_contact(0,Vector3(-126,POND_Y+0.026,-339),Vector3(0,0,3),FRAME)
        check(rings(fords).is_empty() and in_water(fords)==0,"waves_know_the_river: the pond gets none, %d rings at most" % pool[0])
    var box: AABB = fords.get_node("WheelWaves").multimesh.custom_aabb
    check([mill().get_aabb(),stone().get_aabb()].all(func(water: AABB) -> bool: return box.grow(-2.0).encloses(water)),
        "waves_know_the_river: they are drawn at both fords")

func shader_of(water: MeshInstance3D) -> String:
    return water.material_override.shader.resource_path

## The code of a shader with its includes, without the comments.
func code_of(path: String) -> String:
    var code := FileAccess.get_file_as_string(path)
    for found in RegEx.create_from_string("#include \"(.+)\"").search_all(code):
        code = code.replace(found.get_string(),FileAccess.get_file_as_string(found.get_string(1)))
    return RegEx.create_from_string("//[^\n]*").sub(code,"",true)

func number(code: String,name: String) -> float:
    return RegEx.create_from_string("const float %s = ([0-9.]+);" % name).search(code).get_string(1).to_float()

func formula(code: String,name: String) -> String:
    var found := RegEx.create_from_string("float %s = ([^;]+);" % name).search(code)
    return found.get_string(1) if found!=null else ""

func whole(x: float) -> bool:
    return absf(x-roundf(x))<0.0001

func flow_does_not_jump() -> void:
    var hour: float = ProjectSettings.get_setting("rendering/limits/time/time_rollover_secs")
    var simple := code_of(Fords.SIMPLE)
    # Only whole tiles are taken off the way: fract() in front of every place where the time comes in.
    check(simple.count("TIME")==1 and formula(simple,"way")=="(TIME + phase) * speed" and simple.count("fract(way * ")==2
        and RegEx.create_from_string("\\bway\\b").search_all(simple).size()==3,"flow_does_not_jump: the simple water slides by parts of a tile")
    var full := code_of(Fords.FULL)
    for id: StringName in Fords.FORDS:
        var speed: float = Fords.FORDS[id].speed
        for rate: String in ["SMALL_RATE","LARGE_RATE"]:
            var tiles := hour*speed*number(simple,rate)
            check(tiles>0.0 and whole(tiles),"flow_does_not_jump: %s, TIME starts anew after %.3f tiles of %s" % [id,tiles,rate])
    check(whole(hour/number(full,"CYCLE")),"flow_does_not_jump: TIME starts anew after %.2f cycles of the full water" % (hour/number(full,"CYCLE")))
    # The two copies start anew half a cycle apart, each where its share is 0.
    check(formula(full,"first")=="fract(turn)" and formula(full,"second")=="fract(turn + 0.5)" and "mix(two, one, seen)" in full,"flow_does_not_jump: two copies, half a cycle apart")
    var seen := Expression.new()
    seen.parse(formula(full,"seen"),["first"])
    var share := func(first: float) -> float: return seen.execute([first])
    check(is_zero_approx(share.call(0.0)) and is_zero_approx(share.call(1.0)) and is_equal_approx(share.call(0.5),1.0) and is_equal_approx(share.call(0.25),0.5),
        "flow_does_not_jump: a copy is unseen where it starts anew (%.2f and %.2f), and only the other one is seen" % [share.call(0.0),share.call(1.0)])
    var tile := picture(Fords.ART+"ripples.png")
    var size := tile.get_width()
    var steps := steps_of(tile)
    check(steps[0]<=steps[1],"flow_does_not_jump: the tile has no seam (%.3f from edge to edge, at most %.3f between lines inside)" % steps)
    steps = steps_of(tile.get_region(Rect2i(0,0,size-3,size-3)))
    check(steps[0]>steps[1]*1.5,"flow_does_not_jump: with three lines less it would have one (%.3f, %.3f)" % steps)

## How much two neighbouring lines of a tile differ on average: over its edge (the larger of both directions)
## and, the largest, inside.
func steps_of(tile: Image) -> Array:
    var size := tile.get_width()
    var inside := 0.0
    var seam := 0.0
    for k in size:
        var across := 0.0
        var down := 0.0
        for i in size:
            across += far(tile.get_pixel(k,i),tile.get_pixel((k+1)%size,i))/size
            down += far(tile.get_pixel(i,k),tile.get_pixel(i,(k+1)%size))/size
        if k==size-1: seam = maxf(across,down)
        else: inside = maxf(inside,maxf(across,down))
    return [seam,inside]

func far(a: Color,b: Color) -> float:
    return maxf(absf(a.r-b.r),maxf(absf(a.g-b.g),absf(a.b-b.b)))

func shaders_are_cheap() -> void:
    for path: String in [Fords.SIMPLE,Fords.FULL,Fords.WAVE]:
        var code := code_of(path)
        check(not code.contains("SCREEN_TEXTURE") and not code.contains("DEPTH_TEXTURE") and not code.contains("hint_screen") and not code.contains("hint_depth") and not code.contains("hint_normal_roughness"),
            "%s reads neither the screen nor its depth" % path.get_file())
    var simple := code_of(Fords.SIMPLE)
    var fragment := simple.substr(simple.find("void fragment()"))
    check("unshaded" in simple and "shadows_disabled" in simple and not "ALPHA" in simple and not "void light()" in simple,"the simple water is opaque and asks for no light")
    check(fragment.count("texture(")==3 and simple.count("texture(")==3,"the simple water: three samples a pixel (%d)" % fragment.count("texture("))
    var wave := code_of(Fords.WAVE)
    check("unshaded" in wave and "shadows_disabled" in wave and "depth_draw_never" in wave and not "texture(" in wave and not "void light()" in wave
        and is_equal_approx(number(wave,"LIFE"),Fords.WAVE_LIFE),"a wave asks for no light and no picture, and lives as long in the shader as in the pool")
    var bytes := 0
    for file in DirAccess.get_files_at(Fords.ART):
        if file.ends_with(".import"):
            var config := ConfigFile.new()
            config.load(Fords.ART+file)
            bytes += FileAccess.get_file_as_bytes(config.get_value("remap","path")).size()
            check(config.get_value("params","compress/mode")==0 and config.get_value("params","detect_3d/compress_to")==0
                and config.get_value("params","mipmaps/generate")==(file=="ripples.png.import"),"%s: lossless; mipmaps only for the tile" % file)
    check(bytes>10000 and bytes<=60000,"the maps take %d bytes in a package" % bytes)

func in_the_game() -> void:
    var game: Node3D = load("res://lab.tscn").instantiate()
    root.add_child(game)
    current_scene = game
    for i in 20:
        await physics_frame
    course = game.course
    the_foam_follows_the_day(game)
    if GraphicsProfile.disabled("water"):
        await the_old_look_is_back_in(game)
        return
    var simple := MobileQuality.wanted()
    var waters: Array[MeshInstance3D] = [mill(),stone()]
    for water in waters:
        check(shader_of(water)==(Fords.SIMPLE if simple else Fords.FULL),"the game dresses %s in %s" % [water.name,shader_of(water).get_file()])
        check(game.warmup.has(water.material_override),"the water of %s is warmed up" % water.name)
    var of := func(name: StringName) -> Variant: return waters[0].material_override.get_shader_parameter(name)
    var day: Vector3 = of.call(&"daylight")
    var sky: Color = of.call(&"sky_low")
    check(day.y>0.5 and waters[1].material_override.get_shader_parameter(&"daylight")==day,"by day the light falls on both waters: %s" % day)
    var painted := [0]
    game.day_night.repainted.connect(func() -> void: painted[0] += 1)
    for i in 10:
        await physics_frame
    check(painted[0]==0,"a day that does not change hands over no light (%d)" % painted[0])
    game.day_night.toggle()
    game.day_night.advance(2.0,0.0)
    var night: Vector3 = of.call(&"daylight")
    # In sRGB, as the shader needs it: in linear values the water under the eye was black.
    check(painted[0]>0 and night.y<day.y*0.4 and night.y>day.y*0.2 and night.z>night.x and of.call(&"sky_low").v<sky.v*0.6,"at night the water is dark and blue, not black: %s" % night)
    # The engine refuses a second connection of the same kind with an error.
    var errors := Errors.new()
    OS.add_logger(errors)
    for id: StringName in [&"ultra" if simple else &"mobile",&"auto"]:
        game.apply_graphics(id)
        if game.graphics.busy: await game.graphics.settled
    OS.remove_logger(errors)
    check(errors.seen.is_empty(),"another profile in the running game connects nothing twice %s" % ", ".join(errors.seen))
    await the_headlights_reach_the_water(game,of,simple)
    game.day_night.toggle()
    game.day_night.advance(2.0,1.0)
    check(of.call(&"sky_low")!=sky and of.call(&"daylight").y>night.y*2.0,"the light of the winter reaches the water")
    await no_ruts_under_water(game)
    if not simple:
        check(of.call(&"snow")==1.0,"the water hides the snow of the bed")
    game.winter.toggle()
    game.winter.advance(25.0,false)
    await the_waves_sleep_by_night(game,simple)
    await the_wake_holds_over_stones(game)
    await the_wheels_make_waves(game,simple)

## The foam rings of the spray take no light, so the day is handed to them, with --gfx-disable=water too.
func the_foam_follows_the_day(game: Node3D) -> void:
    var foam: ShaderMaterial = game.wet_fx.get_node("FoamRipples").multimesh.mesh.material
    for night: bool in [false,true,false]:
        if night!=game.day_night.enabled: game.day_night.toggle()
        game.day_night.advance(2.0,0.0)
        var day: Variant = foam.get_shader_parameter(&"day")
        if night: check(day is Vector3 and day.y<0.3 and day.y>0.1 and day.z>day.x,"at night the foam of the spray is a dim grey: %s" % day)
        else: check(day==Vector3.ONE,"by day the foam of the spray is as it is painted: %s" % day)

## The van itself, with four and with eight wheels.
func the_wheels_make_waves(game: Node3D,simple: bool) -> void:
    var fords: Node3D = course.fords
    var waves: MultiMeshInstance3D = fords.get_node("WheelWaves")
    check(waves.multimesh.instance_count==(16 if simple else 32) and game.warmup.has(waves.multimesh.mesh.surface_get_material(0)),"the game has %d waves, warmed up" % waves.multimesh.instance_count)
    check(MobileQuality.kept_nodes(game).any(func(node: Node) -> bool: return node.is_ancestor_of(waves)) and waves.visibility_range_end==0.0,"kept_on_mobile: a phone draws the waves at any distance")
    for variant: int in [-1,0]:
        game._set_eight_variant(variant)
        var wheels: int = game.car.wheel_array.size()
        var coast := func(speed: float,frames: int) -> void:
            for i in frames:
                await physics_frame
                var ahead: Vector3 = -game.car.global_basis.z
                game.car.linear_velocity += ahead*(speed-game.car.linear_velocity.dot(ahead))
        # From the dry bank through the stone ford to the other one.
        game._teleport(Vector3(468,ground(468,52)+0.64,52),PI)
        for i in 60: await physics_frame
        check(rings(fords).is_empty() and not waves.visible,"dry_exit: %d wheels: none on the dry bank" % wheels)
        var most := 0
        var dry := 0
        var seen := {}
        for i in 1200:
            await coast.call(3.0,1)
            most = maxi(most,rings(fords).size())
            for ring: Array in rings(fords):
                if not seen.has(ring[0]):
                    seen[ring[0]] = true
                    dry += int(not is_finite(course.water_y_at_contact(ring[0]-Vector3.UP*0.06)))
            if game.car.position.z>77.0: break
        check(game.car.position.z>76.0 and seen.size()>wheels*6 and dry==0 and most<=waves.multimesh.instance_count,"dry_exit: %d wheels leave %d rings on the way, %d of them on dry ground, %d at once" % [wheels,seen.size(),dry,most])
        for i in 180: await physics_frame
        check(rings(fords).is_empty() and not waves.visible and waves.multimesh.visible_instance_count==0,"dry_exit: %d wheels: nothing stays behind" % wheels)
        # Stops in the water.
        game._teleport(Vector3(468,ground(468,62)+0.64,62),PI)
        for i in 60: await physics_frame
        check(rings(fords).is_empty(),"standing_dies_out: %d wheels: a van put into the water makes none" % wheels)
        await coast.call(2.0,120)
        var moving := rings(fords).size()
        game.car.linear_velocity = Vector3.ZERO
        game.set_physics_process(false)
        game.car.brake_input = 1.0
        for i in 30:
            await physics_frame
            game.car.linear_velocity = Vector3.ZERO
        var when: float = fords._last_birth
        for i in 160:
            await physics_frame
            game.car.linear_velocity = Vector3.ZERO
        game.set_physics_process(true)
        check(moving>=wheels and rings(fords).is_empty() and not waves.visible,"standing_dies_out: %d wheels: %d rings die when the van stands (%d, the last born at %.2f s)" % [wheels,moving,rings(fords).size(),when])
        # R, N and the change of the van.
        for way: Array in [["R",game._recover],["another van",game._set_eight_variant.bind(-1 if variant==0 else 0)],["N",game._new_run]]:
            game._set_eight_variant(variant)
            game._teleport(Vector3(468,ground(468,62)+0.64,62),PI)
            for i in 60: await physics_frame
            await coast.call(3.0,60)
            var before := rings(fords).size()
            way[1].call()
            await physics_frame
            await process_frame
            var car: Node3D = game.car
            var stray := rings(fords).filter(func(ring: Array) -> bool: return ring[1]<0.02 and ring[0].distance_to(car.global_position)>3.5)
            # Another van stands in the same water: its own wheels may have entered already.
            var own: int = car.wheel_array.size() if way[0]=="another van" else 0
            check(before>=wheels and stray.is_empty() and rings(fords).size()<=own and in_water(fords)<=own,"teleport_resets: %s with %d wheels: %d rings before, %d after, none on the way, %d wheels in the water" % [way[0],wheels,before,rings(fords).size(),in_water(fords)])
        game._open_world()
    game._set_eight_variant(-1)
    # Wet, but no water.
    for place: Array in [["wash pad",253.0,-196.0],["mud pit",228.0,-199.0]]:
        game._teleport(Vector3(place[1],ground(place[1],place[2])+0.64,place[2]),PI)
        for i in 75: await physics_frame
        game.car.linear_velocity = Vector3(0,0,3)
        for i in 30: game._update_mud(0.05); await physics_frame
        check(rings(fords).is_empty() and not waves.visible,"no_wave_on_the_wash_pad: nor on the %s" % place[0])
    # The pond kept its former water, and waves would not suit it.
    for variant: int in [-1,0]:
        game._set_eight_variant(variant)
        game._teleport(Vector3(-126,ground(-126,-345)+0.64,-345),PI)
        for i in 60: await physics_frame
        var wet := 0
        var found := 0
        for i in 240:
            await physics_frame
            var ahead: Vector3 = -game.car.global_basis.z
            game.car.linear_velocity += ahead*(3.0-game.car.linear_velocity.dot(ahead))
            wet = maxi(wet,game.wet_fx.water_sources)
            found = maxi(found,rings(fords).size()+in_water(fords)+int(waves.visible))
        var wheels: int = game.car.wheel_array.size()
        check(wet==wheels and game.car.position.z>-341.0 and found==0,"no_wave_on_the_pond: %d of %d wheels drive through it, %d rings" % [wet,wheels,found])
    game._set_eight_variant(-1)
    the_spray_is_the_old_one(fords)

## With the water of a phone no ring is born by night: it costs more than one sees of it. On a PC they go on.
func the_waves_sleep_by_night(game: Node3D,simple: bool) -> void:
    var fords: Node3D = course.fords
    var waves: Node3D = fords.get_node("WheelWaves")
    game._teleport(Vector3(468,ground(468,60)+0.64,60),PI)
    for i in 30: await physics_frame
    for night: bool in [false,true,false]:
        if night!=game.day_night.enabled: game.day_night.toggle()
        game.day_night.advance(2.0,0.0)
        var alive := 0
        for i in int(1.5*Engine.physics_ticks_per_second):
            await physics_frame
            var ahead: Vector3 = -game.car.global_basis.z
            game.car.linear_velocity += ahead*(2.0-game.car.linear_velocity.dot(ahead))
            if i==2: alive = rings(fords).size()
        var label := "the_waves_sleep_by_night: by %s, %d wheels in the water" % ["night" if night else "day",game.wet_fx.water_sources]
        if night and simple:
            check(game.wet_fx.water_sources==4 and alive>3 and rings(fords).is_empty() and not waves.visible,"%s: %d rings live out their time, %d are born, and the node is hidden" % [label,alive,rings(fords).size()])
        else: check(game.wet_fx.water_sources==4 and rings(fords).size()>3 and waves.visible,"%s: %d rings" % [label,rings(fords).size()])
    if simple:
        # Between day and night: about in the middle.
        game.day_night.toggle()
        while not fords._dark and game.day_night.blend<1.0: game.day_night.advance(0.01,0.0)
        check(absf(game.day_night.blend-0.5)<0.15,"the_waves_sleep_by_night: from a night that is %.2f in" % game.day_night.blend)
        game.day_night.toggle()
        game.day_night.advance(2.0,0.0)

## The waves of the game, but what they are told and what they leave is written down.
class Watched extends Fords:
    var left := 0     # rings
    var circles := 0  # of them whole circles, not arcs
    var cut := 0.0    # seconds of life that a ring has lost to a new one
    var told := 0.0   # m/s that a contact was told to be faster than the van
    var car: RigidBody3D
    func push_contact(wheel_id: int,p: Vector3,velocity: Vector3,dt: float) -> void:
        told = maxf(told,velocity.length()-car.linear_velocity.length())
        super(wheel_id,p,velocity,dt)
    func _leave_ring(p: Vector3,velocity: Vector3) -> void:
        if _next<_waves.multimesh.visible_instance_count: cut = maxf(cut,WAVE_LIFE-_clock+_births[_next])
        left += 1
        circles += int(velocity.length()<0.2)
        super(p,velocity)

## On the stones of the mill ford the wheels bounce: they lose the water for a moment many times.
func the_wake_holds_over_stones(game: Node3D) -> void:
    for ford: Array in [[&"mill",-5.0,239.0],[&"stone",468.0,65.0]]:
        for variant: int in [-1,0]:
            game._set_eight_variant(variant)
            for full: bool in [false,true]:
                for kmh: float in [25.0,0.0]: # 0: full throttle from standing in the water
                    var water := MeshInstance3D.new()
                    water.mesh = (mill() if ford[0]==&"mill" else stone()).mesh
                    var waves := Watched.new()
                    waves.bind_ford(ford[0],water,course.fords.length_of(ford[0]),{"water_detail":full})
                    waves.car = game.car
                    game.wet_fx.waves = waves
                    var start: float = ford[2]-(16.0 if kmh>0.0 else 3.0)
                    game._teleport(Vector3(ford[1],ground(ford[1],start)+0.64,start),PI)
                    for i in 90: await physics_frame
                    waves.left = 0
                    waves.circles = 0
                    if kmh==0.0: Input.action_press("Throttle")
                    for i in 1500:
                        await physics_frame
                        var ahead: Vector3 = -game.car.global_basis.z
                        if kmh>0.0: game.car.linear_velocity += ahead*clampf(kmh/3.6-game.car.linear_velocity.dot(ahead),-0.5,0.5)
                        if game.car.position.z>ford[2]+9.0: break
                    Input.action_release("Throttle")
                    var label := "%s, %d wheels, %d rings, %s" % [ford[0],game.car.wheel_array.size(),32 if full else 16,"%d km/h" % kmh if kmh>0.0 else "full throttle"]
                    check(waves.left>8 and waves.cut<0.25,"the_wake_holds_over_stones: %s: %d rings, one dies %.2f s early" % [label,waves.left,waves.cut])
                    if kmh>0.0: check(waves.circles==0,"the_wake_holds_over_stones: %s: %d of them whole circles" % [label,waves.circles])
                    else: check(waves.told<0.6,"the_wake_holds_over_stones: %s: a wheel that spins is told at most %.1f m/s too fast" % [label,waves.told])
                    game.wet_fx.waves = course.fords
                    water.free()
                    waves.free()
    game._set_eight_variant(-1)
    game._open_world()

## The waves take nothing from the drops, the clods and the foam, and --gfx-disable=water leaves only these.
func the_spray_is_the_old_one(fords: Node3D) -> void:
    var sprays: Array[Node3D] = []
    for waves: Node3D in [null,fords]:
        var spray := WetSpray.new()
        root.add_child(spray)
        spray._rng.seed = 7
        spray.waves = waves
        for i in 90:
            for wheel in 4: spray.water(wheel,Vector3(468+wheel,STONE_Y+0.026,60+i*0.05),Vector3(0,0,-1),Vector3.RIGHT,3.0,0.2,FRAME,Vector3(0,0,3))
            spray.advance(FRAME)
        sprays.append(spray)
    var same: bool = sprays[0].water_count==sprays[1].water_count and sprays[0].foam_count==sprays[1].foam_count
    for batch: String in ["_water","_foam"]:
        for i in sprays[0].get(batch).live: same = same and sprays[0].get(batch).pool[i].p==sprays[1].get(batch).pool[i].p
    check(same and sprays[0].foam_count>20 and not rings(fords).is_empty(),"disable_gives_back_the_old_spray: %d drops and %d foam rings with and without the waves" % [sprays[0].water_count,sprays[0].foam_count])
    for spray in sprays: spray.free()
    fords.clear_waves()

func the_headlights_reach_the_water(game: Node3D,of: Callable,simple: bool) -> void:
    var lit := func() -> Variant:
        await physics_frame
        await process_frame
        await process_frame
        return of.call(&"lamp_light")
    check(await lit.call()==null,"far from the fords the water gets no lamp")
    game._teleport(Vector3(-5,ground(-5,230)+0.64,230),PI)
    var head: Variant = await lit.call()
    if not simple:
        check(head==null,"the full water has real lamps, no copy of them")
        return
    var at: Vector4 = of.call(&"lamp_at")
    check(head is Vector3 and head.x>1.0 and Vector3(at.x,at.y,at.z).distance_to(game.car.global_position)<4.0,"the simple water sees the headlights: %s" % head)
    check(stone().material_override.get_shader_parameter(&"lamp_light")==null,"the other ford, far away, does not")
    game.lamps.set_headlights(false)
    game.lamps.set_fog(true)
    var fog: Variant = await lit.call()
    check(fog.x>1.0 and fog!=head and is_equal_approx(of.call(&"lamp_at").w,1.0/game.lamps.fog_beams[0].spot_range),"without them it sees the fog lamps: %s" % fog)
    game.lamps.set_headlights(true)
    check(await lit.call()==head,"with both it shows the headlights")
    game._teleport(Vector3(8,ground(8,-5)+0.64,-5),PI)
    check(await lit.call()==Vector3.ZERO,"the beam goes with the van")
    game.lamps.set_fog(false)

## The full water is clear and is drawn before the ruts in the snow: a rut on the bed would lie over it.
## No grass grows on the bed, so the summer leaves no ribbon there.
func no_ruts_under_water(game: Node3D) -> void:
    var x := -5.0
    var middle: float = course._stream_z(x)
    var tracks: Node3D = game.winter.tracks
    game.winter.toggle()
    game.winter.advance(1.0,false)
    if not MobileQuality.wanted():
        check(mill().material_override.get_shader_parameter(&"snow")==game.winter.cover and game.winter.haze>0.9,"the bed turns white with the ground (%.2f), not with the air (%.2f)" % [game.winter.cover,game.winter.haze])
    game.winter.advance(25.0,false)
    game._teleport(Vector3(x,ground(x,middle-9.0)+0.64,middle-9.0),PI)
    for i in 60:
        await physics_frame
    game.set_mode(2,false)
    Input.action_press("Throttle")
    for i in 1500:
        await physics_frame
        if game.car.position.z>middle+9.0: break
    Input.action_release("Throttle")
    var points: PackedVector3Array = tracks.vertices.duplicate()
    var tints: PackedColorArray = tracks.colors.duplicate()
    for part: MeshInstance3D in tracks.baked:
        points.append_array(part.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX])
        tints.append_array(part.mesh.surface_get_arrays(0)[Mesh.ARRAY_COLOR])
    var banks := [0,0]
    var wet := 0
    var deepest := 0.0
    for i in points.size():
        if absf(points[i].z-middle)>3.4: banks[int(points[i].z>middle)] += 1
        if tints[i].a>0.0 and is_finite(course.water_y_at_contact(points[i]-Vector3.UP*SINK)):
            wet += 1
            deepest = maxf(deepest,MILL_Y-points[i].y)
    check(banks.min()>40 and wet==0,"no_ruts_under_water: ruts in the snow of both banks (%s points), %d of them in the mill ford, down to %.2f m" % [banks,wet,deepest])

func the_old_look_is_back_in(game: Node3D) -> void:
    check(course.fords==null and mill().material_override==course.ground_material(),"--gfx-disable=water: the same in the game")
    game.day_night.toggle()
    game.day_night.advance(2.0,0.0)
    await process_frame
    check(not game.day_night.repainted.get_connections().any(func(link: Dictionary) -> bool: return link.callable.get_method()==&"light_fords"),"--gfx-disable=water: nobody asks for the light of the fords")
    check(game.wet_fx.waves==null and game.find_children("WheelWaves","",true,false).is_empty(),"disable_gives_back_the_old_spray: no node for waves")
    game._teleport(Vector3(468,ground(468,62)+0.64,62),PI)
    for i in 75: await physics_frame
    game.car.linear_velocity = Vector3(0,0,6)
    game._update_mud(0.1)
    check(game.wet_fx.water_count>=25 and game.wet_fx.foam_count>=4,"disable_gives_back_the_old_spray: %d drops, %d foam rings" % [game.wet_fx.water_count,game.wet_fx.foam_count])
