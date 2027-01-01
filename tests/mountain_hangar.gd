extends SceneTree
const L = preload("res://mountain_hangar_layout.gd")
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

# Closest triangle a player could see along the segment: Godot front faces are clockwise,
# so a triangle whose front normal faces away from the viewer is culled and does not count.
func first_visible_hit(from: Vector3,to: Vector3,meshes: Array[MeshInstance3D]) -> float:
    var best:=INF
    var dir:=to-from
    for mesh_node: MeshInstance3D in meshes:
        var faces:=mesh_node.mesh.get_faces()
        var tr:=mesh_node.global_transform
        for t: int in range(0,faces.size(),3):
            var a:=tr*faces[t]
            var b:=tr*faces[t+1]
            var c:=tr*faces[t+2]
            if (c-a).cross(b-a).dot(dir)>=0.0: continue
            var hit: Variant=Geometry3D.segment_intersects_triangle(from,to,a,b,c)
            if hit!=null: best=minf(best,from.distance_to(hit))
    return best

func probe_shell_and_walls() -> void:
    var hangar: Node3D=lab.course.get_node("MountainHangar")
    var tr:=hangar.global_transform
    var shell:=hangar_meshes(["RockOverburden","ClosedBack","Mouth"])
    var holes: Array[String]=[]
    var rays:=0
    for k: int in range(16):
        var a:=TAU*float(k)/16.0
        if absf(wrapf(a,-PI,PI))<deg_to_rad(25.0): continue
        for h: float in [2.0,5.0,8.0]:
            var local:=Vector3(sin(a)*30.0,h,-13.0+cos(a)*30.0)
            var target:=Vector3(0.0,2.0,clampf(local.z,-25.0,-5.0))
            rays+=1
            if first_visible_hit(tr*local,tr*target,shell)==INF: holes.append("a=%d h=%.0f" % [roundi(rad_to_deg(a)),h])
    check(holes.is_empty(),"shell_closes_tunnel: %d outside rays all meet a visible shell face; open: %s" % [rays,holes])
    var gaps: Array[String]=[]
    var all:=hangar_meshes()
    var z:=0.0
    while z>=TUNNEL_BACK_LOCAL:
        for side: float in [-1.0,1.0]:
            var from:=tr*Vector3(0,2.0,z)
            var to:=tr*Vector3(side*(L.CLEAR_HALF_WIDTH+1.5),2.0,z)
            if first_visible_hit(from,to,all)==INF: gaps.append("z=%.0f side=%d" % [z,int(side)])
        z-=3.0
    check(gaps.is_empty(),"tunnel_walls_closed: side wall is a visible face from the axis; gaps: %s" % [gaps])
    var floating: Array[String]=[]
    var meshes:=hangar_meshes(["RockOverburden"])
    for mesh_node: MeshInstance3D in meshes:
        # Per connected piece: split the mesh into triangle islands that share vertices.
        var faces:=mesh_node.mesh.get_faces()
        var tris:=faces.size()/3
        var owner_of: Dictionary={}
        var parent: Array[int]=[]
        for t: int in tris: parent.append(t)
        for t: int in tris:
            for v: int in range(3):
                var key:=Vector3i((faces[t*3+v]*100.0).round())
                if owner_of.has(key):
                    var r1:=t
                    while parent[r1]!=r1: r1=parent[r1]
                    var r2: int=owner_of[key]
                    while parent[r2]!=r2: r2=parent[r2]
                    parent[r1]=r2
                else:
                    owner_of[key]=t
        var lowest: Dictionary={}
        for t: int in tris:
            var r:=t
            while parent[r]!=r: r=parent[r]
            for v: int in range(3):
                var w:=mesh_node.global_transform*faces[t*3+v]
                lowest[r]=minf(float(lowest.get(r,INF)),w.y)
        for r: int in lowest:
            var wanted:=INF
            for t: int in tris:
                var rr:=t
                while parent[rr]!=rr: rr=parent[rr]
                if rr!=r: continue
                var w:=mesh_node.global_transform*faces[t*3]
                wanted=minf(wanted,lab.course.sample(w.x,w.z))
            if float(lowest[r])>wanted+3.0: floating.append("island %d low=%.1f ground=%.1f" % [r,lowest[r],wanted])
    # An inside-out rock quad is culled from outside: it opens a breach and shows the tube and the
    # far slabs through it. Every shell face must look away from the tunnel axis.
    var inverted: Array[String]=[]
    for mesh_node: MeshInstance3D in meshes:
        var faces:=mesh_node.mesh.get_faces()
        for t: int in range(0,faces.size(),3):
            var a:=faces[t]
            var b:=faces[t+1]
            var c:=faces[t+2]
            var cen:=(a+b+c)/3.0
            if cen.z>-0.5: continue
            var world:=mesh_node.global_transform*cen
            var axis:=Vector3(0.0,lab.course.sample(world.x,world.z)-mesh_node.global_position.y,cen.z)
            if cen.y<axis.y-.3: continue # buried under the terrain, nobody sees it
            if cen.z<-34.0: continue # the low tail is covered by the ray check above
            if (c-a).cross(b-a).dot(cen-axis)<0.0: inverted.append("x=%.1f y=%.1f z=%.1f" % [cen.x,cen.y,cen.z])
    check(inverted.is_empty(),"no_floating_slabs: no rock face is inside out; %d inverted, first: %s" % [inverted.size(),inverted.slice(0,3)])
    check(floating.is_empty(),"no_floating_slabs: every rock piece reaches the ground; %s" % [floating])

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
    return out

func meets(from: Vector3,to: Vector3,faces: PackedVector3Array) -> bool:
    for t: int in range(0,faces.size(),3):
        if Geometry3D.segment_intersects_triangle(from,to,faces[t],faces[t+1],faces[t+2])!=null: return true
    return false

# From the road nobody looks past the portal into the hollow behind the rock: the whole face of the hill round
# the opening is stone or concrete, for the eye and for a body, and only the opening leads in, to the vault.
func probe_front() -> void:
    const FACE:=-0.36 # where the rock begins
    const STEP:=0.15
    var tr: Transform3D=lab.course.get_node("MountainHangar").global_transform
    var space:=lab.get_world_3d().direct_space_state
    var outline: Array[Vector2]=[] # the front edge of the rock
    for v: Vector3 in hangar_meshes(["RockOverburden"])[0].mesh.get_faces():
        if absf(v.z-FACE)<.003: outline.append(Vector2(v.x,v.y))
    outline.sort_custom(func(a: Vector2,b: Vector2) -> bool: return a.x<b.x)
    var targets: Array[Vector2]=[]
    var inside: Array[Vector2]=[]
    var k:=0
    var x:=outline[0].x+.05
    while x<outline[-1].x-.05:
        while outline[k+1].x<x: k+=1
        var top:=lerpf(outline[k].y,outline[k+1].y,inverse_lerp(outline[k].x,outline[k+1].x,x))-.05
        var at:=tr*Vector3(x,0,FACE)
        var y: float=lab.course.sample(at.x,at.z)-tr.origin.y+.05
        while y<top:
            var clear:=Vector2(x/(L.CLEAR_HALF_WIDTH-.04),maxf(y-1.54,0.0)/5.34).length()<1.0
            (inside if clear else targets).append(Vector2(x,y))
            y+=STEP
        x+=STEP
    var eyes: Array[Vector3]=[Vector3(0,2.2,15),Vector3(0,.35,9),Vector3(-4,1.7,4.5),Vector3(4,1.7,4.5),Vector3(-13,2.5,8),Vector3(13,2.5,8)]
    var open: Array[Vector2]=[]
    var soft: Array[Vector2]=[]
    var lost: Array[Vector2]=[]
    for eye: Vector3 in eyes:
        var front:=faces_seen(eye,["RockOverburden","Mouth","GatePlinth"],FACE-.1)
        for p: Vector2 in targets:
            var to:=Vector3(p.x,p.y,FACE)
            to+=(to-eye).normalized()*.25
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

# From behind and from above the rock is a closed hill that goes down into the ground: no look meets the inner side
# of a face, which is not drawn, before it meets an outer side or the land.
func probe_back() -> void:
    var tr: Transform3D=lab.course.get_node("MountainHangar").global_transform
    var faces:=hangar_meshes(["RockOverburden"])[0].mesh.get_faces()
    var skip: Array[RID]=[]
    for body: CollisionObject3D in get_nodes_in_group("SceneryCollision"): skip.append(body.get_rid())
    var space:=lab.get_world_3d().direct_space_state
    var open: Array[String]=[]
    var rays:=0
    for eye: Vector3 in [Vector3(0,4,-75),Vector3(-22,1,-62),Vector3(22,1,-62),Vector3(-26,2,-36),Vector3(26,2,-36),Vector3(0,35,-62)]:
        for z: float in range(-50,-30,2):
            for x: float in range(-15,16,3):
                var at:=tr*Vector3(x,0,z)
                var to:=Vector3(x,lab.course.sample(at.x,at.z)-tr.origin.y-.5,z)
                var land:=space.intersect_ray(PhysicsRayQueryParameters3D.create(tr*eye,tr*to,1,skip))
                var best:=eye.distance_to(tr.affine_inverse()*land.position) if land else INF
                var inner:=false
                rays+=1
                for t: int in range(0,faces.size(),3):
                    var hit: Variant=Geometry3D.segment_intersects_triangle(eye,to,faces[t],faces[t+1],faces[t+2])
                    if hit==null or eye.distance_to(hit)>=best: continue
                    best=eye.distance_to(hit)
                    inner=(faces[t+2]-faces[t]).cross(faces[t+1]-faces[t]).dot(to-eye)>=0.0
                if inner: open.append("%.0v to x=%.0f z=%.0f" % [eye,x,z])
    check(open.is_empty(),"the rock has no hole behind: %d looks from behind and above, %d into it, first: %s" % [rays,open.size(),open.slice(0,4)])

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
    probe_back()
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
