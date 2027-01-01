extends SceneTree
## Bakes the maps of the two fords (ford_visuals.gd) from the ground and the things that stand in the water.
## Run it after a change of the ground or of the props at a ford, then import the project:
## HOME=$(mktemp -d) godot --headless --path . --script res://tools/bake_fords.gd [-- --out=<dir>]
## Twice the same bytes. The pictures lie in the UV of the water: across the picture downstream, down from
## bank to bank. They are data, not colours.
##   <ford>.png       R the depth of the water, 0 at DRY metres of dry ground, 1 at the `deep` of the ford;
##                    G white water: round stones and posts, behind them, and where the stream is fast;
##                    B the way to the nearest edge of the water, 1 at EDGE metres.
##   <ford>_flow.png  RG the speed down the stream and across it, 0.5 + 0.25 * v, 1 the usual speed (PC only).
##   ripples.png      a tile: RG the slope of small waves, B streaks for the white water.
const Fords = preload("res://ford_visuals.gd")
const FINE := Vector2i(4,2)     # samples of the ground in a texel
const ROUNDS := 900             # of the relaxation of the stream
const TILE := 128
const SEED := 452281

## The course, which notes what stands in the water.
class Course extends "res://expedition_terrain.gd":
    var things: Array = [] # [kind, place, size]
    func _put(kind: String,p: Vector3,s: Vector3,c: Color,yaw: float=0.0,roll: float=0.0) -> void:
        things.append([kind,Transform3D(Basis(Vector3.UP,yaw)*Basis(Vector3.RIGHT,roll),p),s*0.5])
        super(kind,p,s,c,yaw,roll)

var course: Course
var out := "res://art/water"

func _initialize() -> void:
    for arg in OS.get_cmdline_user_args():
        if arg.begins_with("--out="):
            out = arg.trim_prefix("--out=")
    _run.call_deferred()

func _run() -> void:
    DirAccess.make_dir_recursive_absolute(out)
    course = Course.new()
    root.add_child(course)
    await physics_frame
    for id: StringName in Fords.FORDS:
        _bake(id,course.fords.mesh_of(id),course.fords.length_of(id))
    _ripples()
    quit()

## The cross sections of the water, downstream: [share of the length, one bank, the other bank].
func _banks(mesh: Mesh) -> Array:
    var arrays := mesh.surface_get_arrays(0)
    var found := {}
    for i in arrays[Mesh.ARRAY_VERTEX].size():
        var uv: Vector2 = arrays[Mesh.ARRAY_TEX_UV][i]
        if not found.has(uv.x):
            found[uv.x] = [uv.x,Vector3.ZERO,Vector3.ZERO]
        found[uv.x][1 if uv.y<0.5 else 2] = arrays[Mesh.ARRAY_VERTEX][i]
    var shares := found.keys()
    shares.sort()
    return shares.map(func(share: float) -> Array: return found[share])

## Where the water of a mesh lies at (u, v).
func _place(banks: Array,u: float,v: float) -> Vector3:
    var i := 0
    while i<banks.size()-2 and banks[i+1][0]<u:
        i += 1
    var t: float = inverse_lerp(banks[i][0],banks[i+1][0],u)
    return banks[i][1].lerp(banks[i+1][1],t).lerp(banks[i][2].lerp(banks[i+1][2],t),v)

func _bake(id: StringName,water: MeshInstance3D,length_m: float) -> void:
    var banks := _banks(water.mesh)
    var size: Vector2i = Fords.MAP_SIZE
    var deep: float = Fords.FORDS[id].deep
    var things := _standing_in(water.mesh.get_aabb().grow(0.5))
    # The ground first: depth, and under which fine samples there is none.
    var fine := size*FINE
    var depth := PackedFloat32Array()
    var at := PackedVector3Array()
    depth.resize(fine.x*fine.y)
    at.resize(fine.x*fine.y)
    for y in fine.y:
        for x in fine.x:
            var p := _place(banks,(x+0.5)/fine.x,(y+0.5)/fine.y)
            at[y*fine.x+x] = p
            depth[y*fine.x+x] = p.y-_ground(p)
    var mean := PackedFloat32Array()
    var edge := PackedFloat32Array()
    var body := PackedFloat32Array() # the way to the nearest thing that turns the stream: not a thin post
    var white := PackedFloat32Array()
    for y in size.y:
        for x in size.x:
            var p := _place(banks,(x+0.5)/size.x,(y+0.5)/size.y)
            mean.append(p.y-_ground(p))
            var v := (y+0.5)/size.y
            var width: float = _place(banks,(x+0.5)/size.x,0.0).distance_to(_place(banks,(x+0.5)/size.x,1.0))
            edge.append(minf(minf(v,1.0-v)*width,_to_dry(p,Vector2i(x,y)*FINE,fine,depth,at)) if mean[-1]>0.0 else 0.0)
            var near := INF
            var block := INF
            var wake := 0.0
            for thing: Array in things:
                var gap := _outside(thing,p)
                near = minf(near,gap)
                if maxf(thing[2].x,thing[2].z)>0.2:
                    block = minf(block,gap)
                wake = maxf(wake,_wake(thing,p))
            body.append(block)
            white.append(clampf(maxf(1.0-smoothstep(0.05,0.45,near),wake),0.0,1.0))
    var flow := _stream(banks,length_m,size,mean,edge,body)
    var map := Image.create_empty(size.x,size.y,false,Image.FORMAT_RGB8)
    var current := Image.create_empty(size.x,size.y,false,Image.FORMAT_RGB8)
    for y in size.y:
        for x in size.x:
            var i := y*size.x+x
            if not _shown(mean,size,x,y): # under the bank: nothing to see, and nothing to pack
                map.set_pixel(x,y,Color((mean[i]+Fords.DRY)/(deep+Fords.DRY),0.0,0.0))
                current.set_pixel(x,y,Color(0.5,0.5,0.0))
                continue
            var fast := smoothstep(1.15,1.9,flow[i].length())*(1.0-smoothstep(0.5,0.9,mean[i]))
            map.set_pixel(x,y,Color((mean[i]+Fords.DRY)/(deep+Fords.DRY),maxf(white[i],0.35*fast),edge[i]/Fords.EDGE))
            current.set_pixel(x,y,Color(0.5+0.25*flow[i].x,0.5+0.25*flow[i].y,0.0))
    map.save_png(out.path_join("%s.png" % id))
    current.save_png(out.path_join("%s_flow.png" % id))
    print("BAKED %s: depth %.2f..%.2f m, %d things in the water" % [id,Array(mean).min(),Array(mean).max(),things.size()])

## Whether a texel can be seen: there is water on it or beside it, where the filter still takes some of it.
func _shown(mean: PackedFloat32Array,size: Vector2i,x: int,y: int) -> bool:
    for v in range(maxi(0,y-1),mini(size.y,y+2)):
        for u in range(maxi(0,x-1),mini(size.x,x+2)):
            if mean[v*size.x+u]>0.0:
                return true
    return false

## The height of the drawn ground: its collision has the same triangles. Buildings are looked through.
func _ground(p: Vector3) -> float:
    var query := PhysicsRayQueryParameters3D.create(Vector3(p.x,60,p.z),Vector3(p.x,-20,p.z))
    while true:
        var hit := root.world_3d.direct_space_state.intersect_ray(query)
        if hit.is_empty():
            return INF
        if hit.collider.has_meta("winter_ground"):
            return hit.position.y
        query.exclude += [hit.rid]
    return INF

## The way from a wet texel to the nearest dry sample.
func _to_dry(p: Vector3,from: Vector2i,fine: Vector2i,depth: PackedFloat32Array,at: PackedVector3Array) -> float:
    var best := Fords.EDGE
    for y in range(maxi(0,from.y-20),mini(fine.y,from.y+21)):
        for x in range(maxi(0,from.x-14),mini(fine.x,from.x+15)):
            if depth[y*fine.x+x]<=0.0:
                best = minf(best,p.distance_to(at[y*fine.x+x]))
    return best

## What is cut by the surface inside `box`.
func _standing_in(box: AABB) -> Array:
    return course.things.filter(func(thing: Array) -> bool:
        var reach: Vector3 = thing[1].basis.x.abs()*thing[2].x+thing[1].basis.y.abs()*thing[2].y+thing[1].basis.z.abs()*thing[2].z
        var p: Vector3 = thing[1].origin
        return box.has_point(Vector3(p.x,box.get_center().y,p.z)) and absf(p.y-box.get_center().y)<reach.y)

## Metres from the surface of a thing, negative inside: stones are round, the rest are boxes.
func _outside(thing: Array,p: Vector3) -> float:
    var q: Vector3 = (thing[1] as Transform3D).inverse()*p
    var half: Vector3 = thing[2]
    if thing[0]=="stone":
        return ((q/half).length()-1.0)*minf(half.x,half.z)
    var over := q.abs()-half
    return over.max(Vector3.ZERO).length()+minf(0.0,maxf(over.x,maxf(over.y,over.z)))

## The white water that a thing leaves behind: two lines that part and fade.
func _wake(thing: Array,p: Vector3) -> float:
    var wide := minf(maxf(thing[2].x,thing[2].z),0.8)
    var d: Vector3 = p-thing[1].origin
    var long := 1.2+5.0*wide
    if d.x<0.0 or d.x>long:
        return 0.0
    var side := absf(absf(d.z)-(wide*0.8+d.x*0.16))
    return (1.0-d.x/long)*(1.0-smoothstep(0.08,0.30,side))*0.8

## A stream of even discharge, slower where it is deep, round what stands in it: its stream function psi
## solves div(grad psi / depth) = 0, 0 on one bank and 1 on the other. In units of the median speed.
func _stream(banks: Array,length_m: float,size: Vector2i,mean: PackedFloat32Array,edge: PackedFloat32Array,body: PackedFloat32Array) -> PackedVector2Array:
    var hold := PackedFloat32Array() # 1 / depth
    for i in mean.size():
        hold.append(1.0/maxf(0.004,minf(maxf(mean[i],0.03),maxf(body[i],0.0)*2.0)))
    var step_x: float = length_m/size.x
    var psi := PackedFloat32Array()
    var step_y := PackedFloat32Array()
    for x in size.x:
        step_y.append(_place(banks,(x+0.5)/size.x,0.0).distance_to(_place(banks,(x+0.5)/size.x,1.0))/size.y)
    # The weights of the four neighbours of every texel. The ends are open, a bank lies half a texel away.
    var left := PackedFloat32Array()
    var right := PackedFloat32Array()
    var up_ := PackedFloat32Array()
    var down_ := PackedFloat32Array()
    for y in size.y:
        for x in size.x:
            psi.append((y+0.5)/size.y)
            var i := y*size.x+x
            var across := step_y[x]*step_y[x]
            left.append(0.5*(hold[i]+hold[i-1])/(step_x*step_x) if x>0 else 0.0)
            right.append(0.5*(hold[i]+hold[i+1])/(step_x*step_x) if x<size.x-1 else 0.0)
            up_.append(0.5*(hold[i]+hold[i-size.x])/across if y>0 else 2.0*hold[i]/across)
            down_.append(0.5*(hold[i]+hold[i+size.x])/across if y<size.y-1 else 2.0*hold[i]/across)
    for turn in ROUNDS:
        for y in size.y:
            for x in size.x:
                var i := y*size.x+x
                var sum := 0.0
                if x>0: sum += left[i]*psi[i-1]
                if x<size.x-1: sum += right[i]*psi[i+1]
                if y>0: sum += up_[i]*psi[i-size.x]
                sum += down_[i]*(psi[i+size.x] if y<size.y-1 else 1.0)
                psi[i] = lerpf(psi[i],sum/(left[i]+right[i]+up_[i]+down_[i]),1.7)
    var flow := PackedVector2Array()
    var speeds := PackedFloat32Array()
    for y in size.y:
        for x in size.x:
            var i := y*size.x+x
            var up := psi[i-size.x] if y>0 else -psi[i]
            var down := psi[i+size.x] if y<size.y-1 else 2.0-psi[i]
            var back := psi[maxi(x-1,0)+y*size.x]
            var ahead := psi[mini(x+1,size.x-1)+y*size.x]
            var v := Vector2((down-up)/(2.0*step_y[x]),-(ahead-back)/(2.0*step_x))*hold[i]
            v *= lerpf(0.35,1.0,smoothstep(0.0,0.9,edge[i])) # the bank holds it back
            flow.append(v)
            if edge[i]>0.5:
                speeds.append(v.length())
    speeds.sort()
    var usual := speeds[speeds.size()/2]
    for i in flow.size():
        flow[i] = (flow[i]/usual).limit_length(1.9)
    return flow

## Small waves with sharp crests from a few whole waves per tile, so that it repeats without a seam.
func _ripples() -> void:
    var rng := RandomNumberGenerator.new()
    rng.seed = SEED
    var low := _waves(rng,1,4,14)
    var high := _waves(rng,6,20,40)
    var streaks := _waves(rng,4,13,40,1.7)
    var height := PackedFloat32Array()
    for i in low.size():
        height.append(-absf(low[i])*0.9+high[i]*0.10)
    var tile := Image.create_empty(TILE,TILE,false,Image.FORMAT_RGB8)
    var tilt := PackedVector2Array()
    var spread := 0.0
    for y in TILE:
        for x in TILE:
            var dx := height[y*TILE+(x+1)%TILE]-height[y*TILE+posmod(x-1,TILE)]
            var dy := height[((y+1)%TILE)*TILE+x]-height[posmod(y-1,TILE)*TILE+x]
            tilt.append(Vector2(dx,dy))
            spread += dx*dx+dy*dy
    spread = sqrt(spread/(2.0*tilt.size()))
    for i in tilt.size():
        var t := tilt[i]/spread*0.17
        tile.set_pixel(i%TILE,i/TILE,Color(0.5+t.x,0.5+t.y,clampf(0.5+streaks[i]*0.22,0.0,1.0)))
    tile.save_png(out.path_join("ripples.png"))

## The sum of `count` waves with low..high crests per tile, mean 0 and spread 1, so many times longer
## downstream than across.
func _waves(rng: RandomNumberGenerator,low: int,high: int,count: int,stretched := 1.0) -> PackedFloat32Array:
    var waves: Array[Vector4] = []
    while waves.size()<count:
        var k := Vector2i(rng.randi_range(-high,high),rng.randi_range(-high,high))
        var phase := rng.randf()*TAU
        var crests := Vector2(k.x*stretched,k.y).length()
        if crests>=low and crests<=high:
            waves.append(Vector4(k.x,k.y,phase,1.0/pow(crests,0.8)))
    var field := PackedFloat32Array()
    var spread := 0.0
    for y in TILE:
        for x in TILE:
            var h := 0.0
            for w in waves:
                h += w.w*sin(TAU*(w.x*x+w.y*y)/TILE+w.z)
            field.append(h)
            spread += h*h
    spread = sqrt(spread/field.size())
    for i in field.size():
        field[i] /= spread
    return field
