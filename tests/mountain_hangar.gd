extends SceneTree
const L = preload("res://mountain_hangar_layout.gd")
const Summit = preload("res://summit_layout.gd")
const TUNNEL_BACK_LOCAL := -26.0

# The same hangar once more, out of the world, with its small boxes still at hand: no window, no MultiMesh data.
class Plan extends "res://mountain_hangar.gd":
    var boxes:={} # colour -> [middle, size]
    func _flush_parts() -> void:
        for k: String in _parts:
            boxes[k]=_parts[k].map(func(at: Transform3D) -> Array: return [at.origin,at.basis.get_scale()])

var lab: Node3D
var errors := 0

func _initialize() -> void:
    call_deferred("_probe")

func check(yes: bool,label: String) -> void:
    print("PASS " if yes else "FAIL ",label)
    errors+=int(not yes)

func ticks(count: int) -> void:
    for i: int in count: await physics_frame

func floor_at(p: Vector3) -> float:
    var ray:=PhysicsRayQueryParameters3D.create(Vector3(p.x,p.y+0.38,p.z),Vector3(p.x,p.y-4.9,p.z),1)
    var hit := lab.get_world_3d().direct_space_state.intersect_ray(ray)
    return hit.position.y if hit.has("position") else NAN

func clearance(p: Vector3,heading: Basis,w : float=2.45,len : float=7.6) -> bool:
    var volume:=BoxShape3D.new()
    volume.size=Vector3(w,3.10,len)
    var test:=PhysicsShapeQueryParameters3D.new()
    test.shape=volume
    test.transform=Transform3D(heading,p+Vector3.UP*1.77)
    test.collision_mask=1
    var excluded: Array[RID]=[lab.car.get_rid()]
    for node: Node in lab.find_children("ParkedEightByEight*","StaticBody3D",true,false):
        excluded.append(node.get_rid())
    test.exclude=excluded
    return lab.get_world_3d().direct_space_state.intersect_shape(test,1).is_empty()


func hangar_meshes(names: Array=[]) -> Array[MeshInstance3D]:
    var out: Array[MeshInstance3D]=[]
    for node: Node in lab.course.get_node("MountainHangar").find_children("*","MeshInstance3D",true,false):
        var mesh_node:=node as MeshInstance3D
        if names.is_empty() or names.has(String(mesh_node.get_parent().name).rstrip("0123456789")):
            out.append(mesh_node)
    return out

# The rock as it is drawn, in world coordinates.
func rock() -> PackedVector3Array:
    var out:=PackedVector3Array()
    for part: Node in lab.course.get_node("SummitRoad").find_children("*","MeshInstance3D",false,false):
        out.append_array((part as MeshInstance3D).mesh.get_faces())
    return out

func world_faces(names: Array=[]) -> PackedVector3Array:
    var out:=PackedVector3Array()
    for mesh_node: MeshInstance3D in hangar_meshes(names):
        out.append_array(mesh_node.global_transform*mesh_node.mesh.get_faces())
    return out

# Closest triangle a player could see along the segment: Godot front faces are clockwise,
# so a triangle whose front normal faces away from the viewer is culled and does not count.
func first_visible_hit(from: Vector3,to: Vector3,faces: PackedVector3Array) -> float:
    var best:=INF
    var dir:=to-from
    for t: int in range(0,faces.size(),3):
        var a:=faces[t]
        var b:=faces[t+1]
        var c:=faces[t+2]
        if (c-a).cross(b-a).dot(dir)>=0.0: continue
        var hit: Variant=Geometry3D.segment_intersects_triangle(from,to,a,b,c)
        if hit!=null: best=minf(best,from.distance_to(hit))
    return best

func probe_shell_and_walls() -> void:
    var hangar: Node3D=lab.course.get_node("MountainHangar")
    var tr:=hangar.global_transform
    var stone:=rock()
    var shell:=stone+world_faces(["ClosedBack","Mouth"])
    var holes: Array[String]=[]
    var rays:=0
    for k: int in range(16):
        var a:=TAU*float(k)/16.0
        if absf(wrapf(a,-PI,PI))<deg_to_rad(25.0): continue
        for h: float in [14.0,40.0,75.0]:
            var local:=Vector3(sin(a)*200.0,h,-13.0+cos(a)*200.0) # outside of the whole rock
            if h<20.0: local=Vector3(sin(a)*30.0,3.0,-13.0+cos(a)*30.0) # and close to the gate
            if h<20.0 and local.z<2.0: continue
            var target:=Vector3(0.0,2.0,clampf(local.z,-25.0,-5.0))
            var gate:=local.lerp(target,local.z/(local.z-target.z)) # where it crosses the plane of the gate
            if local.z>0.0 and absf(gate.x)<L.CLEAR_HALF_WIDTH and gate.y<7.0: continue
            rays+=1
            if first_visible_hit(tr*local,tr*target,shell)==INF: holes.append("a=%d h=%.0f" % [roundi(rad_to_deg(a)),h])
    check(rays>20 and holes.is_empty(),"shell_closes_tunnel: %d outside rays all meet a visible face of the rock; open: %s" % [rays,holes])
    var gaps: Array[String]=[]
    var all:=world_faces()
    var z:=0.0
    while z>=TUNNEL_BACK_LOCAL:
        for side: float in [-1.0,1.0]:
            var from:=tr*Vector3(0,2.0,z)
            var to:=tr*Vector3(side*(L.CLEAR_HALF_WIDTH+1.5),2.0,z)
            if first_visible_hit(from,to,all)==INF: gaps.append("z=%.0f side=%d" % [z,int(side)])
        z-=3.0
    check(gaps.is_empty(),"tunnel_walls_closed: side wall is a visible face from the axis; gaps: %s" % [gaps])
    # Per connected piece: split the rock into triangle islands that share vertices. None hangs in the air.
    var tris:=stone.size()/3
    var owner_of: Dictionary={}
    var parent:=PackedInt32Array(range(tris))
    for t: int in tris:
        for v: int in range(3):
            var key:=Vector3i((stone[t*3+v]*100.0).round())
            if not owner_of.has(key):
                owner_of[key]=t
                continue
            var r1:=t
            while parent[r1]!=r1: r1=parent[r1]
            var r2: int=owner_of[key]
            while parent[r2]!=r2: r2=parent[r2]
            parent[maxi(r1,r2)]=mini(r1,r2)
    var over: Dictionary={}
    for t: int in tris:
        var r:=t
        while parent[r]!=r: r=parent[r]
        for v: int in range(3):
            var w:=stone[t*3+v]
            if over.get(r,INF)>0.0: over[r]=minf(float(over.get(r,INF)),w.y-lab.course.sample(w.x,w.z))
    var floating:=over.keys().filter(func(r: int) -> bool: return over[r]>.6) # the upper stone of the cairn lies on the others
    check(over.size()>100 and floating.is_empty(),"no_floating_slabs: every one of %d pieces of rock reaches the ground; %s" % [over.size(),floating.map(func(r: int) -> String: return "%s %.2f m over it" % [stone[r*3],over[r]]).slice(0,3)])
    # An inside-out face is culled from outside: it opens a breach. The faces of the ground look up, the wall over the gate out of the hill.
    var inverted: Array[String]=[]
    var faces: PackedVector3Array=Summit.ROCK.faces
    for t: int in range(0,faces.size(),3):
        var n:=(faces[t+2]-faces[t]).cross(faces[t+1]-faces[t]).normalized()
        # Only the broken wall over the gate hangs over here and there, and there every face looks out of it.
        var wall:=faces[t].x<488.0 and absf(faces[t].z-341.0)<26.0
        if n.y<0.0 and (not wall or n.x>-.05): inverted.append(str(faces[t]))
    check(inverted.is_empty(),"no_floating_slabs: no rock face is inside out; %d inverted, first: %s" % [inverted.size(),inverted.slice(0,3)])
    # Nothing of it hangs into the vault.
    var inside: Array[String]=[]
    for v: Vector3 in faces:
        var q:=tr.affine_inverse()*v
        if q.z>-27.0 and q.z<-.5 and Vector2(q.x/8.05,maxf(q.y-1.54,0.0)/6.43).length()<1.0 and q.y>-.3: inside.append(str(q))
    check(inside.is_empty(),"the rock stays outside of the lining of the vault: %s" % [inside.slice(0,3)])

# Triangles in the hangar's own axes that a viewer at `eye` may see: front faces are clockwise.
func faces_seen(eye: Vector3,names: Array,ahead_of: float) -> PackedVector3Array:
    var out:=PackedVector3Array()
    var hangar: Node3D=lab.course.get_node("MountainHangar")
    for mesh_node: MeshInstance3D in hangar_meshes(names):
        var tr:=hangar.global_transform.affine_inverse()*mesh_node.global_transform
        var faces:=mesh_node.mesh.get_faces()
        for t: int in range(0,faces.size(),3):
            var a:=tr*faces[t]
            var b:=tr*faces[t+1]
            var c:=tr*faces[t+2]
            if maxf(a.z,maxf(b.z,c.z))>ahead_of and (c-a).cross(b-a).dot(a-eye)<0.0: out.append_array([a,b,c])
    if not "rock" in names: return out
    var near:=AABB(Vector3(-75,-15,-60),Vector3(150,70,80))
    var stone: PackedVector3Array=hangar.global_transform.affine_inverse()*rock()
    for t: int in range(0,stone.size(),3):
        if (stone[t+2]-stone[t]).cross(stone[t+1]-stone[t]).dot(stone[t]-eye)<0.0 and near.has_point(stone[t]) and near.has_point(stone[t+1]) and near.has_point(stone[t+2]): out.append_array([stone[t],stone[t+1],stone[t+2]])
    return out

func meets(from: Vector3,to: Vector3,faces: PackedVector3Array) -> bool:
    for t: int in range(0,faces.size(),3):
        if Geometry3D.segment_intersects_triangle(from,to,faces[t],faces[t+1],faces[t+2])!=null: return true
    return false

# From the road nobody looks past the portal into the hollow behind the rock: the whole wall round the opening
# is stone or concrete, for the eye and for a body, and only the opening leads in, to the vault.
func probe_front() -> void:
    const FACE:=-0.36 # where the rock begins
    const DEEP:=9.0   # the wall leans back: so far behind the eye has met it
    const TOP:=13.0   # the wall goes on higher, but from below one looks over its edge there
    var tr: Transform3D=lab.course.get_node("MountainHangar").global_transform
    var space:=lab.get_world_3d().direct_space_state
    var targets: Array[Vector2]=[]
    var inside: Array[Vector2]=[]
    var x:=-18.0
    while x<18.0:
        var at:=tr*Vector3(x,0,FACE)
        var y: float=lab.course.land(at.x,at.z)-tr.origin.y+.05
        var near:=absf(x)<11.0
        while y<TOP:
            var clear:=Vector2(x/(L.CLEAR_HALF_WIDTH-.04),maxf(y-1.54,0.0)/5.34).length()<1.0
            (inside if clear else targets).append(Vector2(x,y))
            y+=.15 if near and y<9.5 else .5
        x+=.15 if near else .5
    var eyes: Array[Vector3]=[Vector3(0,2.2,15),Vector3(0,.35,9),Vector3(-4,1.7,4.5),Vector3(4,1.7,4.5),Vector3(-13,2.5,8),Vector3(13,2.5,8)]
    var open: Array[Vector2]=[]
    var soft: Array[Vector2]=[]
    var lost: Array[Vector2]=[]
    for eye: Vector3 in eyes:
        var front:=faces_seen(eye,["rock","Mouth","GatePlinth"],FACE-.1)
        for p: Vector2 in targets:
            var to:=Vector3(p.x,p.y,FACE)
            to+=(to-eye)*DEEP/(eye.z-FACE)
            var behind:=tr*to
            if behind.y>lab.course.sample(behind.x,behind.z): continue # past the end of the wall, over the flank
            if not meets(eye,to,front): open.append(p)
            elif space.intersect_ray(PhysicsRayQueryParameters3D.create(tr*eye,tr*to,1)).is_empty(): soft.append(p)
        if absf(eye.x)>5.0: continue
        var vault:=faces_seen(eye,["VaultInside","Mouth","ClosedBack","Slab","SlabThreshold","Sills"],-INF)
        for i: int in range(0,inside.size(),7):
            var to:=Vector3(inside[i].x,inside[i].y,FACE)
            if not meets(eye,eye+(to-eye).normalized()*60.0,vault): lost.append(inside[i])
    var size:=func(holes: Array[Vector2]) -> String:
        if holes.is_empty(): return "none"
        var left:=holes.filter(func(p: Vector2) -> bool: return p.x<0.0)
        var out:=""
        for half: Array in [left,holes.filter(func(p: Vector2) -> bool: return p.x>=0.0)]:
            if half.is_empty(): continue
            var box:=Rect2(half[0],Vector2.ZERO)
            for p: Vector2 in half: box=box.expand(p)
            out+="%d at x %.1f..%.1f y %.1f..%.1f; " % [half.size(),box.position.x,box.end.x,box.position.y,box.end.y]
        return out
    check(targets.size()>1000 and open.is_empty(),"no holes beside the gate: %d points of the face from %d eyes, open: %s" % [targets.size(),eyes.size(),size.call(open)])
    check(soft.is_empty(),"the face stops a body where it stops the eye; not at: %s" % size.call(soft))
    check(inside.size()>2000 and lost.is_empty(),"through the opening one sees only the vault; past it: %s" % size.call(lost))

func on_plate(text: AABB,plate: Array) -> bool:
    var middle: Vector3=text.get_center()-plate[0]
    for axis: int in [0 if plate[1].x>plate[1].z else 2,1]:
        if absf(middle[axis])+text.size[axis]*.5>plate[1][axis]*.5: return false
    return middle.length()<.3

func probe_signs() -> void:
    var plan:=Plan.new()
    plan.build(lab.course)
    var boxes:=plan.boxes
    plan.free()
    var plates: Array=boxes["blue"]
    var loose: Array[String]=[]
    var read:=0
    for label: Node in lab.course.get_node("MountainHangar").get_children():
        if not label is Label3D or label.text.length()<3: continue # the numbers of the bays are painted on the wall
        read+=1
        var text: AABB=label.get_aabb()
        var em: float=label.font_size*label.pixel_size
        text.position.y+=.29*em # the line is higher than its capitals with the breve of an «Й»
        text.size.y-=.45*em
        text=label.transform*text
        if not plates.any(func(plate: Array) -> bool: return on_plate(text,plate)):
            loose.append("%s %s" % [label.text.replace("\n"," "),text])
    check(read==3 and loose.is_empty(),"every text of the hangar lies on its plate (%d): %s" % [read,loose])
    var plaque: Array=plates.filter(func(plate: Array) -> bool: return plate[0].x==0.0)[0]
    var end: Vector3=plaque[0]+plaque[1]*.5
    var low: float=plaque[0].y-plaque[1].y*.5
    var portal:=1.54+6.86*sqrt(1.0-pow(end.x/8.48,2.0))
    check(low>6.88 and end.y<portal and plaque[0].z-plaque[1].z*.5<.69,"the name is on the portal, over the opening: %.2f..%.2f m, the portal there from 6.88 to %.2f" % [low,end.y,portal])
    var bars: Array=boxes["yellow"].filter(func(bar: Array) -> bool: return is_equal_approx(bar[1].x,.54))
    var plinth:=AABB(Vector3(6.97,0,1.09),Vector3(.88,.49,.03)) # the face of the one on the right
    var adrift:=bars.filter(func(bar: Array) -> bool:
        var at:=Vector3(absf(bar[0].x),bar[0].y,bar[0].z)
        return not plinth.encloses(AABB(at-bar[1]*Vector3(.5,.5,0),bar[1]*Vector3(1,1,0))))
    check(bars.size()==6 and adrift.is_empty(),"the yellow bars are on the plinths of the gate: %d of %d are not" % [adrift.size(),bars.size()])

func _probe() -> void:
    lab=load("res://lab.tscn").instantiate()
    root.add_child(lab);current_scene=lab
    await ticks(35)
    check(lab.course.get_node_or_null("MountainHangar")!=null,"expedition instantiates the mountain hangar")
    var points: Array=[L.return_transform(),L.visitor_transform(),L.slot_transform(0),L.slot_transform(1)]
    for i: int in points.size():
        var pose: Transform3D=points[i]
        var floor:=floor_at(pose.origin)
        check(is_finite(floor) and absf(floor-pose.origin.y)<.085, "floor agrees with transform %d: %.3f" % [i,floor])
        check(clearance(pose.origin,pose.basis),"7.6 m van has clearance at transform %d" % i)
    probe_shell_and_walls()
    probe_front()
    probe_signs()
    var previous := NAN
    var grade := 0.0
    var support_found := true
    var through := true
    var heading:=L.root_transform().basis
    for x: int in range(430,502):
        var approx := Vector3(x,lab.course.sample(x,L.MOUTH.y),L.MOUTH.y)
        var support := floor_at(approx)
        support_found=support_found and is_finite(support)
        if is_finite(previous) and is_finite(support): grade=maxf(grade,absf(support-previous))
        previous=support
        if x>=460 and x<=499: through=clearance(Vector3(x,support,L.MOUTH.y),heading,2.4,6.2) and through
    check(support_found and grade<.215,"continuous real support along graded branch/vault; max step/grade %.3f" % grade)
    check(through,"unaltered clear driving aisle from the branch through the ramp and vault")
    var arch_q:=PhysicsRayQueryParameters3D.create(L.world_at(Vector3(0,20,-7.2)),L.world_at(Vector3(0,3,-7.2)),1)
    var arch_hit:=lab.get_world_3d().direct_space_state.intersect_ray(arch_q)
    check(arch_hit.has("position") and float(arch_hit["position"].y)>L.FLOOR_TOP+6.6,"real overhead collider above vehicle, not on the portal threshold")
    var near:=Vector3(434.5,lab.course.sample(434.5,L.MOUTH.y),L.MOUTH.y)
    lab._teleport(Vector3(near.x,floor_at(near)+.68,near.z),L.YAW)
    lab.set_mode(2,false)
    await ticks(85)
    var car: Vehicle=lab.car
    for t: int in 6300:
        await physics_frame
        var here := car.global_position
        if t%600==0: print("DRIVE ET ",t," ",here," v=",car.linear_velocity.length()," gear=",car.current_gear)
        if here.x>=485.0: break
        Input.action_release("Steer Left")
        Input.action_release("Steer Right")
        var desire:=Vector3(1,0,(L.MOUTH.y-here.z)*.18)
        var actual:=-car.global_basis.z
        var yawdiff:=wrapf(atan2(desire.x,desire.z)-atan2(actual.x,actual.z),-PI,PI)
        if absf(yawdiff)>.042:
            Input.action_press("Steer Left" if yawdiff>0 else "Steer Right",clampf(absf(yawdiff)*1.24,0,.60))
        Input.action_press("Throttle",clampf(.62+(4.5-car.linear_velocity.length())*.33,.18,1.0))
    Input.action_release("Throttle")
    Input.action_release("Steer Left")
    Input.action_release("Steer Right")
    Input.action_press("Handbrake")
    await ticks(95)
    print("DRIVE final=",car.global_position," contacts=",car.get_wheel_contact_count())
    check(car.global_position.x>=484.7 and absf(car.global_position.z-L.MOUTH.y)<2.4 and car.get_wheel_contact_count()==4,
          "actual stock car drives from branch through the portal and stops on all four wheels")
    quit(int(errors>0))
