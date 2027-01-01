extends RefCounted
## The megalodon of the dig. A shark has no bone: the skeleton is cartilage, and it is laid out after
## museum reconstructions — a skull with a three-rod snout and round eye sockets, jaws with rows of dark
## fossil teeth, a basket of gill arches, a column of disc vertebrae with short ribs, fins made of rays
## and a tail whose upper lobe carries the end of the column. It stands on timber trestles; the lane
## runs through the jaws, through the gill arches and under the column.
## Positions are local to the dig: x east, z north, y above the ground. The jaws look south.
const L = preload("res://lost_temple_layout.gd")
const Batch = preload("res://prop_batch.gd")
const SHARK = preload("res://art/plush_shark_light.glb")
const BONE := Color("#d6c8a2")
const BONE_DARK := Color("#a3956e")
const SOCKET := Color("#463f30")
const TOOTH := Color("#474c53")
const TOOTH_ROOT := Color("#9a907a")
const WOOD := Color("#806447")
const PLANK := Color("#8a6d4a")
const SOIL := Color("#7a6248")
const CLOTH := Color("#c9bd96")
const ROPE := Color("#d8d2b8")
const STEEL := Color("#4a4d4c")
const GAPE := Vector2(5.2,3.75)        # half-width of the jaw line and the height of the upper arch
const LOWER := 5.2                     # depth of the lower jaw below the joint; the chin is buried
const GAPE_Y := 3.7                    # the jaw joint above the ground
const NECK := 4.2                      # the column starts this far behind the mouth
const TAIL := 17.0                     # length of the swept tail
const COLUMN_Y := 6.55                 # the middle of the column over the lane
const HEAP := Vector2(0.6,0.85)        # the least and the greatest height of a spoil heap
const SUNK := 0.15                     # a heap goes this deep, so its rim meets the ground at an angle and does not flicker

var b: Batch
var rng: RandomNumberGenerator
var south := L.SKELETON_SOUTH
var north := L.SKELETON_NORTH
var trunk := 0.0                       # length of the straight part of the column
var spoil: StaticBody3D                # soft heaps a van may drive over

func _shade(base: Color, spread := 0.05) -> Color:
    return base.lightened(rng.randf_range(0.0,spread)) if rng.randf() > 0.5 else base.darkened(rng.randf_range(0.0,spread))

## The middle of the column `d` metres behind its first vertebra.
func column(d: float) -> Vector3:
    if d <= trunk:
        # A slow bend, as of a swimming fish.
        return Vector3(-1.1*sin(PI*smoothstep(7.0,trunk,d)),COLUMN_Y+1.9*(1.0-smoothstep(0.0,7.0,d)),south+NECK+d)
    var s := clampf((d-trunk)/TAIL,0.0,1.0)
    return Vector3(11.0*pow(s,1.5),COLUMN_Y+9.5*pow(maxf(0.0,(s-0.5)/0.5),1.25),north+14.5*s)

func heading(d: float) -> Vector3:
    return (column(d+0.2)-column(d-0.2)).normalized()

## The side of the column that looks at the sky.
func back(d: float) -> Vector3:
    var along := heading(d)
    return (Vector3.UP-along*Vector3.UP.dot(along)).normalized()

func girth(d: float) -> float:
    if d <= trunk:
        return lerpf(0.9,0.62,d/trunk)
    return lerpf(0.62,0.15,(d-trunk)/TAIL)

func build(host: Node3D, batch: Batch, random: RandomNumberGenerator) -> void:
    b = batch
    rng = random
    trunk = north-(south+NECK)
    spoil = StaticBody3D.new()
    spoil.name = "Spoil"
    spoil.add_to_group("Dirt")
    host.add_child(spoil)
    b.group = "Bones"
    _jaws()
    _skull()
    _gills()
    _column()
    _pectoral()
    _dorsal()
    _small_fins()
    _caudal()
    b.group = "Timber"
    _trestles()
    _scaffold(host)
    b.group = "Camp"
    _ground()
    _camp(host)

# ---------------------------------------------------------------------------- head

## A point of the jaw line. The upper jaw is a broad flat arch, the lower one a deep bow.
func _jaw_point(angle: float, inset := 0.0) -> Vector3:
    var tall := GAPE.y if sin(angle) >= 0.0 else LOWER
    return Vector3((GAPE.x-inset)*cos(angle),GAPE_Y+(tall-inset)*sin(angle),0.0)

func _jaws() -> void:
    var mouth := Vector3(0,0,south)
    var upper := _shade(BONE,0.02)
    var lower := _shade(BONE,0.02).darkened(0.04)
    # Upper jaw: thickest beside the notch in the middle.
    var angle := deg_to_rad(8.0)
    while angle <= deg_to_rad(172.1):
        var deep := 1.65-0.45*absf(cos(angle))
        if absf(angle-PI*0.5) < deg_to_rad(3.0):
            deep *= 0.84
        var out := Vector3(cos(angle)/GAPE.x,sin(angle)/GAPE.y,0).normalized()
        b.put("ball",mouth+_jaw_point(angle),Vector3(2.1,deep,1.8),upper,Batch.aim(out))
        angle += deg_to_rad(4.0)
    # Lower jaw: deeper towards the joint, set a little back; the chin stays in the soil.
    for side: float in [-1.0,1.0]:
        for n in 15:
            angle = PI*1.5+side*deg_to_rad(84.0-n*4.0)
            var at := _jaw_point(angle)
            if at.y < -0.8:
                continue
            var out := Vector3(cos(angle)/GAPE.x,sin(angle)/LOWER,0).normalized()
            b.put("ball",mouth+at+Vector3(0,0,0.45),Vector3(2.1,1.25+0.55*absf(cos(angle)),1.65),lower,Batch.aim(out))
        # The joint, and the bar that hangs the jaws from the skull.
        b.put("ball",mouth+Vector3(side*(GAPE.x+0.05),GAPE_Y,0.25),Vector3(1.9,2.3,2.0),upper)
        b.bar(mouth+Vector3(side*(GAPE.x-0.2),GAPE_Y+0.5,0.9),mouth+Vector3(side*2.6,GAPE_Y+GAPE.y+0.9,4.3),Vector2(0.66,0.66),_shade(BONE_DARK,0.05),"rod")
        b.collider(mouth+Vector3(side*(GAPE.x+0.1),2.6,0.3),Vector3(1.8,5.2,1.9))
        # Soil heaped round the foot of the jaw.
        b.group = "Camp"
        for n in 3:
            b.mound(mouth+Vector3(side*(GAPE.x-0.2+n*0.7),-SUNK,-1.0+n*1.1),Vector3(3.2-n*0.3,0.62-n*0.13+SUNK,2.8),_shade(SOIL,0.1),Basis.IDENTITY,spoil)
        b.group = "Bones"
    b.collider(mouth+Vector3(0,GAPE_Y+GAPE.y+0.2,0.2),Vector3(9.6,1.7,1.9))
    # Teeth: two rows above and two below, broad dark blades on a grey root.
    for row in 2:
        var teeth := 15-row
        for n in teeth:
            angle = deg_to_rad(20.0+(n+0.5*row)*140.0/14.0)
            var inward := -Vector3(cos(angle)/GAPE.x,sin(angle)/GAPE.y,0).normalized()
            var tall := (1.3-0.5*pow(absf(cos(angle)),1.2))*(1.0-0.3*row)
            var way := inward.lerp(Vector3.DOWN,0.5-0.2*row)+Vector3(0,0,0.5*row)
            _tooth(mouth+_jaw_point(angle,0.66)+Vector3(0,0,-0.35+0.62*row),way,tall,tall*0.84)
    for side: float in [-1.0,1.0]:
        for row in 2:
            for n in 7:
                angle = PI*1.5+side*deg_to_rad(80.0-(n+0.5*row)*6.2)
                var base := _jaw_point(angle,0.6)
                if base.y < 0.3:
                    continue
                var inward := -Vector3(cos(angle)/GAPE.x,sin(angle)/LOWER,0).normalized()
                var tall := (1.1-0.06*n)*(1.0-0.28*row)
                var way := inward.lerp(Vector3.UP,0.5-0.15*row)+Vector3(0,0,0.5*row)
                _tooth(mouth+base+Vector3(0,0,0.15+0.6*row),way,tall,tall*0.62)

func _tooth(base: Vector3, way: Vector3, tall: float, wide: float) -> void:
    var dir := way.normalized()
    var turn := Batch.aim(dir,Vector3.BACK)
    var root := tall*0.3
    b.put("box",base+dir*root*0.45,Vector3(wide*1.04,root,wide*0.34),_shade(TOOTH_ROOT,0.06),turn)
    b.put("spike",base+dir*(root*0.8+tall*0.5),Vector3(wide,tall,wide*0.3),_shade(TOOTH.lerp(Color("#5b4e42"),rng.randf()*0.5),0.06),turn)

## The skull after the museum mounts: a broad low box of cartilage on top of the jaws, two great
## round eye sockets that look forward and sideways, nose capsules under them and a snout of three rods.
func _skull() -> void:
    var k := Vector3(0,GAPE_Y+GAPE.y+1.5,south+2.4)
    var tint := _shade(BONE,0.02)
    b.put("ball",k,Vector3(5.5,2.7,5.8),tint)
    b.put("ball",k+Vector3(0,0.5,0.3),Vector3(4.3,2.0,4.8),tint)
    b.put("ball",k+Vector3(0,-0.5,2.9),Vector3(2.9,2.1,2.8),tint)
    for side: float in [-1.0,1.0]:
        # The socket with its rim.
        var look := Vector3(side*0.94,0.08,-0.33).normalized()
        var eye := k+Vector3(side*2.36,-0.35,-1.2)
        var turn := Batch.aim(look)
        b.put("drum",eye+look*0.3,Vector3(1.7,0.3,1.7),SOCKET,turn)
        b.put("ring",eye+look*0.36,Vector3(2.1,2.1,2.1),tint.lightened(0.04),turn)
        # Nose capsule with a nostril.
        b.put("ball",k+Vector3(side*1.5,-0.75,-2.75),Vector3(2.1,1.6,2.1),tint)
        b.put("drum",k+Vector3(side*1.6,-1.42,-3.1),Vector3(0.8,0.2,0.8),SOCKET,Basis(Vector3.RIGHT,0.5))
        # Snout: three rods that meet in front, as in the great white.
        b.bar(k+Vector3(side*1.9,-0.7,-3.3),k+Vector3(0,-0.9,-6.6),Vector2(0.44,0.44),tint,"rod")
    b.bar(k+Vector3(0,0.85,-2.3),k+Vector3(0,-0.9,-6.6),Vector2(0.44,0.44),tint,"rod")
    b.put("ball",k+Vector3(0,-0.92,-6.65),Vector3(0.62,0.56,0.8),tint)
    b.collider(k,Vector3(5.2,2.8,5.6))

## Five gill arches on each side. Each is bent like a bow and carries a comb of gill rays.
func _gills() -> void:
    for k in 5:
        var z := south+3.5+k*1.5
        var top := column(z-south-NECK).y-girth(0.0)-0.15
        var wide := 4.6-0.16*k
        var tint := _shade(BONE_DARK.lerp(BONE,0.35),0.04)
        var prior := Vector3(-wide,-0.2,z)
        for n in range(1,21):
            var a := PI-n*PI/20.0
            var next := Vector3(wide*cos(a),top*sin(a)-0.2*(1.0-sin(a)),z+0.9*pow(sin(2.0*a),2.0))
            b.bar(prior,next,Vector2(0.34,0.34),tint,"drum")
            # Rays stand out and back from the sides of the arch.
            if n >= 2 and n <= 18 and absf(cos(a)) > 0.42:
                var out := Vector3(cos(a),sin(a)*0.55,0.9).normalized()
                b.bar(next,next+out*(1.7-0.12*k),Vector2(0.15,0.15),tint.lightened(0.06),"rod")
            prior = next
    for side: float in [-1.0,1.0]:
        b.collider(Vector3(side*4.35,1.6,south+6.6),Vector3(0.7,3.2,7.6))

# ---------------------------------------------------------------------------- body

func _column() -> void:
    var d := 0.0
    var n := 0
    while d < trunk+TAIL-0.3:
        var r := girth(d)
        var thick := 0.5*r+0.12
        var step := thick+0.07+0.12*r
        var at := column(d)
        var along := heading(d)
        var turn := Batch.aim(along)
        b.put("drum",at,Vector3(r*2.0,thick,r*2.0),_shade(BONE,0.05),turn)
        b.put("drum",at+along*step*0.5,Vector3(r*1.3,step,r*1.3),BONE_DARK.darkened(0.12),turn)
        # The arch over the spinal cord.
        var up := back(d)
        b.put("box",at+up*(r+0.16*r),Vector3(0.24+0.3*r,0.5*r+0.08,thick*0.85),_shade(BONE_DARK,0.05),Batch.aim(up,along))
        # Short ribs on the trunk.
        if d > 8.0 and d < trunk-4.0 and n%2 == 0:
            var length := lerpf(2.7,1.3,(d-8.0)/(trunk-12.0))
            for side: float in [-1.0,1.0]:
                var from := at+Vector3(side*r*0.85,-0.1,0)
                var mid := from+Vector3(side*0.62,-0.3,0.08).normalized()*length*0.55
                b.bar(from,mid,Vector2(0.2,0.2),_shade(BONE,0.05),"drum")
                b.bar(mid,mid+Vector3(side*0.45,-0.62,0.14).normalized()*length*0.45,Vector2(0.2,0.2),_shade(BONE,0.05),"rod")
        d += step
        n += 1
    b.collider(Vector3(-0.4,COLUMN_Y+0.3,south+NECK+trunk*0.5),Vector3(3.0,2.3,trunk))
    for s: float in [0.12,0.36,0.6,0.84]:
        var at := column(trunk+TAIL*s)
        b.collider(at,Vector3(1.6,1.8,4.6),Basis(Vector3.UP,atan2(heading(trunk+TAIL*s).x,heading(trunk+TAIL*s).z)))

## A ray of a fin: a thick first joint, a knot, then a thin tapering rod.
func _ray(from: Vector3, to: Vector3, thick: float) -> void:
    var knee := from.lerp(to,0.3)
    var tint := _shade(BONE,0.05)
    b.bar(from,knee,Vector2(thick,thick),tint,"drum")
    b.put("ball",knee,Vector3.ONE*thick*1.35,tint.darkened(0.08))
    b.bar(knee,to,Vector2(thick*0.72,thick*0.72),tint,"rod")

## The shoulder girdle and the two great pectoral fins that rest on the ground.
func _pectoral() -> void:
    var z := south+NECK+7.4
    for side: float in [-1.0,1.0]:
        var girdle: Array[Vector3] = [Vector3(side*4.9,-0.2,z+0.7),Vector3(side*5.15,2.3,z+0.3),Vector3(side*4.3,4.7,z-0.4),Vector3(side*2.7,6.5,z-1.1)]
        for n in 3:
            b.bar(girdle[n],girdle[n+1],Vector2(0.85-0.18*n,0.7-0.12*n),_shade(BONE,0.04),"rod")
            b.put("ball",girdle[n+1],Vector3.ONE*(0.85-0.15*n),_shade(BONE,0.04))
        var root := Vector3(side*5.5,2.1,z+0.9)
        # Three plates at the root of the fin.
        b.put("ball",root+Vector3(0,0.05,-0.7),Vector3(1.4,0.8,1.5),_shade(BONE,0.04))
        b.put("ball",root+Vector3(side*0.35,0,0.7),Vector3(1.5,0.8,1.6),_shade(BONE,0.04))
        b.put("ball",root+Vector3(side*0.2,-0.1,2.1),Vector3(1.2,0.7,1.8),_shade(BONE,0.04))
        for n in 18:
            var t := n/17.0
            var from := root+Vector3(side*0.75,-0.05,-1.1+3.7*t)
            var a := lerpf(0.4,1.25,t)
            var length := lerpf(6.4,2.3,pow(t,0.8))
            var to := from+Vector3(side*cos(a),0,sin(a))*length
            to.y = maxf(0.28,from.y-length*0.27)
            _ray(from,to,0.3)
        # A low trestle holds the fin, and a rope fence keeps the camp off it.
        b.group = "Timber"
        for at: Vector3 in [Vector3(side*8.3,0,z+2.4),Vector3(side*6.4,0,z+4.2)]:
            b.box(at+Vector3(0,0.55,0),Vector3(0.22,1.1,0.22),WOOD)
            b.box(at+Vector3(0,1.08,0),Vector3(1.6,0.12,0.3),WOOD,Basis(Vector3.UP,side*0.6))
        b.group = "Bones"
        b.collider(Vector3(side*8.0,0.7,z+2.0),Vector3(5.6,1.4,5.6))
        b.collider(Vector3(side*4.9,2.2,z+0.4),Vector3(1.0,4.4,1.2))

## The first dorsal fin: plates along the back and a fan of rays.
func _dorsal() -> void:
    for n in 15:
        var t := n/14.0
        var d := 11.5+6.5*t
        var up := back(d)
        var along := heading(d)
        var base := column(d)+up*(girth(d)*1.3+0.3)
        var lean := lerpf(0.62,0.3,t)
        var dir := (up*cos(lean)+along*sin(lean)).normalized()
        var length := lerpf(8.0,2.6,pow(t,0.85))
        b.put("box",base+dir*0.25,Vector3(0.36,1.0,0.42),_shade(BONE,0.04),Batch.aim(dir,Vector3.RIGHT))
        _ray(base+dir*0.7,base+dir*length,0.26)

## Pelvic fins, the second dorsal and the anal fin.
func _small_fins() -> void:
    var d := trunk-5.6
    var at := column(d)
    for side: float in [-1.0,1.0]:
        var hub := at+Vector3(side*1.5,-1.35,0.3)
        b.bar(at+Vector3(side*0.45,-0.5,0),hub,Vector2(0.34,0.34),_shade(BONE,0.04),"drum")
        b.put("ball",hub,Vector3(0.9,0.6,1.2),_shade(BONE,0.04))
        for n in 8:
            var t := n/7.0
            var a := lerpf(0.45,1.4,t)
            _ray(hub,hub+Vector3(side*cos(a)*0.85,-0.3,sin(a)).normalized()*lerpf(2.5,1.2,t),0.17)
    for n in 6:
        var t := n/5.0
        var e := trunk-3.0+1.6*t
        var up := back(e)
        var from := column(e)+up*girth(e)*1.3
        _ray(from,from+(up*0.8+heading(e)*0.6).normalized()*lerpf(1.9,0.8,t),0.15)
        e = trunk-1.6+1.4*t
        from = column(e)-back(e)*girth(e)
        _ray(from,from+(-back(e)*0.62+heading(e)*0.78).normalized()*lerpf(1.6,0.7,t),0.15)

## The tail fin, a crescent. The column bends up into the long upper lobe; rays run from it to the
## rear edge. The lower lobe is made of long rays alone.
func _caudal() -> void:
    var root := trunk+TAIL*0.5
    var flat := heading(root+2.0)
    flat.y = 0.0
    flat = flat.normalized()
    var tip := column(trunk+TAIL*0.995)+flat*0.5
    var notch := column(root)+flat*5.2+Vector3.UP*1.5
    var low := column(root)+flat*2.6
    low.y = 0.45
    for n in 30:
        var t := n/29.0
        var d := lerpf(root+0.4,trunk+TAIL*0.99,t)
        var from := column(d)-back(d)*girth(d)
        _ray(from,notch.lerp(tip,pow(t,0.85)),0.2)
        if n%2 == 0:
            from = column(d)+back(d)*girth(d)
            b.bar(from,from+(back(d)*0.6+heading(d)*0.8).normalized()*lerpf(1.2,0.4,t),Vector2(0.14,0.14),_shade(BONE,0.05),"rod")
    for n in 16:
        var t := n/15.0
        var d := lerpf(root-3.4,root+0.5,t)
        var from := column(d)-Vector3.UP*girth(d)
        _ray(from,low.lerp(notch,pow(t,1.3)),0.22)

# ---------------------------------------------------------------------------- timber

## A frame under the column: two posts clear of the lane and a beam.
func _trestle(d: float) -> void:
    var at := column(d)
    var top := at.y-girth(d)-0.2
    var west := at.x-3.6
    if west < 3.5:
        west = -4.6 if at.x < 2.4 else 3.5
    var east := maxf(4.6,at.x+3.6)
    b.box(Vector3((west+east)*0.5,top,at.z),Vector3(east-west+1.0,0.34,0.4),WOOD)
    b.box(Vector3(at.x,top+0.26,at.z),Vector3(1.5,0.18,0.9),PLANK)
    for x: float in [west,east]:
        var lean := signf(at.x-x) if absf(at.x-x) > 1.0 else 0.0
        b.bar(Vector3(x-lean*0.5,0,at.z),Vector3(x,top,at.z),Vector2(0.34,0.34),_shade(WOOD,0.06))
        b.bar(Vector3(x-lean*0.5,0,at.z-1.5),Vector3(x,top-0.8,at.z),Vector2(0.18,0.18),WOOD)
        b.bar(Vector3(x-lean*0.5,0,at.z+1.5),Vector3(x,top-0.8,at.z),Vector2(0.18,0.18),WOOD)
        b.bar(Vector3(x,top-1.5,at.z),Vector3(x+lean*1.5,top,at.z),Vector2(0.18,0.18),WOOD)
        b.box(Vector3(x-lean*0.5,0.06,at.z),Vector3(0.9,0.12,3.8),PLANK.darkened(0.2))
        b.collider(Vector3(x-lean*0.25,top*0.5,at.z),Vector3(0.9,top,0.9))

func _trestles() -> void:
    for d: float in [9.4,16.0,22.6,trunk+0.4,trunk+TAIL*0.34]:
        _trestle(d)
    # A tall frame carries the upper lobe of the tail; ropes steady it.
    var high := trunk+TAIL*0.74
    var at := column(high)
    var top := at.y-girth(high)-0.2
    for x: float in [at.x-1.7,at.x+1.7]:
        b.bar(Vector3(x,0,at.z),Vector3(x,top+0.6,at.z),Vector2(0.3,0.3),_shade(WOOD,0.06))
        b.bar(Vector3(x,0,at.z-3.0),Vector3(x,top*0.72,at.z),Vector2(0.2,0.2),WOOD.darkened(0.12))
        b.bar(Vector3(x,0,at.z+3.0),Vector3(x,top*0.72,at.z),Vector2(0.2,0.2),WOOD.darkened(0.12))
        b.collider(Vector3(x,top*0.5,at.z),Vector3(0.7,top,0.7))
    for y: float in [top,top*0.66,top*0.33]:
        b.box(Vector3(at.x,y,at.z),Vector3(4.0,0.26,0.3),WOOD)
    b.bar(Vector3(at.x-1.7,top*0.33,at.z),Vector3(at.x+1.7,top*0.66,at.z),Vector2(0.16,0.16),WOOD.darkened(0.12))
    b.bar(Vector3(at.x+1.7,top*0.66,at.z),Vector3(at.x-1.7,top,at.z),Vector2(0.16,0.16),WOOD.darkened(0.12))
    var tip := column(trunk+TAIL*0.97)
    for peg: Vector3 in [Vector3(tip.x+5.5,0,tip.z+4.0),Vector3(tip.x-3.0,0,tip.z+6.0)]:
        b.bar(tip,peg,Vector2(0.05,0.05),ROPE)
        b.box(peg+Vector3(0,0.25,0),Vector3(0.12,0.5,0.12),WOOD)

## A two-storey scaffold beside the skull, with a ladder. A shark with a brush cleans the eye socket.
func _scaffold(host: Node3D) -> void:
    var x0 := 5.5
    var x1 := 8.0
    var z0 := south+1.7
    var z1 := south+5.2
    var top := GAPE_Y+GAPE.y+0.45
    for x: float in [x0,x1]:
        for z: float in [z0,z1]:
            b.box(Vector3(x,(top+1.1)*0.5,z),Vector3(0.2,top+1.1,0.2),_shade(WOOD,0.06))
    for y: float in [top*0.5,top]:
        b.box(Vector3((x0+x1)*0.5,y,(z0+z1)*0.5),Vector3(x1-x0+0.5,0.1,z1-z0+0.3),PLANK)
        b.group = "Fine"
        for n in 5:
            b.box(Vector3(x0-0.1+n*(x1-x0+0.2)/4.0,y+0.06,(z0+z1)*0.5),Vector3(0.03,0.03,z1-z0+0.3),PLANK.darkened(0.3))
        b.group = "Timber"
        for z: float in [z0,z1]:
            b.box(Vector3((x0+x1)*0.5,y-0.15,z),Vector3(x1-x0,0.16,0.14),WOOD)
        # A rail on the outer side.
        b.box(Vector3(x1,y+1.0,(z0+z1)*0.5),Vector3(0.1,0.1,z1-z0),WOOD)
    for z: float in [z0,z1]:
        b.bar(Vector3(x0,0.2,z),Vector3(x1,top*0.5-0.2,z),Vector2(0.1,0.1),WOOD.darkened(0.15))
        b.bar(Vector3(x1,top*0.5+0.2,z),Vector3(x0,top-0.2,z),Vector2(0.1,0.1),WOOD.darkened(0.15))
    # Ladder on the north side.
    var foot := Vector3(x1-0.5,0,z1+2.2)
    var head := Vector3(x1-0.5,top+0.6,z1+0.15)
    for side: float in [-0.28,0.28]:
        b.bar(foot+Vector3(side,0,0),head+Vector3(side,0,0),Vector2(0.08,0.08),PLANK)
    for n in 19:
        b.box(foot.lerp(head,(n+0.5)/19.0),Vector3(0.56,0.05,0.06),PLANK)
    b.collider(Vector3((x0+x1)*0.5,top*0.5,(z0+z1)*0.5),Vector3(x1-x0+0.4,top,z1-z0+0.3))
    # A gangway of two planks reaches the skull.
    b.box(Vector3(x0-1.2,top+0.02,z0+0.9),Vector3(2.9,0.08,1.0),PLANK.lightened(0.05))
    b.bar(Vector3(x0-2.5,top-0.05,z0+0.9),Vector3(x0,top*0.5,z0+0.9),Vector2(0.1,0.1),WOOD.darkened(0.15))
    var cleaner := _shark(host,"Cleaner",Vector3(x0-1.3,top+0.5,z0+0.9),PI*0.5,2.0,Color("#f08a2e"))
    # It holds a brush before its nose, against the skull; the brush turns with it.
    for part: Array in [[Vector3(0,0.19,-0.44),Vector3(0.03,0.03,0.4),WOOD,0.32],[Vector3(0,0.262,-0.665),Vector3(0.15,0.05,0.11),Color("#e4d9b5"),0.32]]:
        var piece := MeshInstance3D.new()
        var block := BoxMesh.new()
        block.size = part[1]
        piece.mesh = block
        var paint := StandardMaterial3D.new()
        paint.albedo_color = part[2]
        paint.roughness = 0.9
        piece.material_override = paint
        piece.position = part[0]
        piece.rotation.x = part[3]
        piece.name = "Brush"
        cleaner.add_child(piece,true)
    b.put("drum",Vector3(x1-0.7,top+0.25,z1-0.6),Vector3(0.42,0.4,0.42),Color("#7b8a8c"))

## A plush shark in a hard hat. Returns its place in the dig frame.
func _shark(host: Node3D, title: String, at: Vector3, yaw: float, size: float, hat: Color) -> Node3D:
    var shark := SHARK.instantiate() as Node3D
    shark.name = title
    shark.scale = Vector3.ONE*size
    shark.position = b.origin+at
    shark.rotation.y = yaw
    host.add_child(shark)
    for part: MeshInstance3D in shark.find_children("*","MeshInstance3D",true,false):
        for i in part.mesh.get_surface_count():
            (part.mesh.surface_get_material(i) as BaseMaterial3D).cull_mode = BaseMaterial3D.CULL_BACK # closed all round
    var helmet := MeshInstance3D.new()
    helmet.name = "Helmet"
    var dome := SphereMesh.new()
    dome.radius = 0.2
    dome.height = 0.2
    dome.is_hemisphere = true
    dome.radial_segments = 12
    dome.rings = 4
    helmet.mesh = dome
    var paint := StandardMaterial3D.new()
    paint.albedo_color = hat
    paint.roughness = 0.5
    helmet.material_override = paint
    helmet.position = Vector3(0,0.2,0.1)
    shark.add_child(helmet)
    return shark

# ---------------------------------------------------------------------------- camp

## Spoil heaps, the rope fence and the survey grid.
func _ground() -> void:
    var half := L.DIG_HALF
    var heaps: Array[Vector3] = [Vector3(-10.8,0,-24.0),Vector3(-11.2,0,-17.5),Vector3(-10.6,0,-8.5),Vector3(-11.3,0,9.8),Vector3(-10.4,0,15.0),Vector3(-11.0,0,22.0),
        Vector3(10.9,0,-24.5),Vector3(11.3,0,-17.0),Vector3(10.6,0,2.5),Vector3(11.4,0,9.5),Vector3(-6.4,0,24.5)]
    for heap: Vector3 in heaps:
        # Low and broad: a van climbs over a heap without catching its belly.
        var size := Vector3(rng.randf_range(5.0,6.2),rng.randf_range(HEAP.x,HEAP.y)+SUNK,rng.randf_range(6.2,8.2))
        var tint := _shade(SOIL,0.1)
        b.mound(heap+Vector3(0,-SUNK,0),size,tint,Basis.IDENTITY,spoil)
        # A second, lower tip beside the first.
        var beside := Vector3(rng.randf_range(1.0,1.7)*(1.0 if rng.randf() > 0.5 else -1.0),0.0,rng.randf_range(-1.8,1.8))
        b.mound(heap+beside+Vector3(0,-SUNK,0),size*Vector3(0.6,0.66,0.6),tint,Basis(Vector3.UP,rng.randf()*TAU),spoil)
        for n in 4:
            var off := Vector3(rng.randf_range(-1.8,1.8),0,rng.randf_range(-2.2,2.2))
            var rise := size.y*pow(maxf(1.0-pow(off.x/(size.x*0.5),2.0)-pow(off.z/(size.z*0.5),2.0),0.0),1.4)
            b.put("blob",heap+off+Vector3(0,rise-SUNK+0.04,0),Vector3(0.5,0.34,0.44)*rng.randf_range(0.6,1.3),_shade(Color("#8d8674"),0.1),Basis(Vector3.UP,rng.randf()*TAU))
    # A spade in one heap and a pick in another.
    _spade(heaps[2]+Vector3(0.9,0.55,0.4),0.3)
    _spade(heaps[7]+Vector3(-0.8,0.55,-0.6),-0.25)
    # Pegs and a rope round the dig; the lane and the tail stay open.
    var x := -half.x
    while x <= half.x+0.01:
        for end: float in [-1.0,1.0]:
            if absf(x) > L.LANE_HALF+2.0 and not (end > 0.0 and x > 3.0):
                _peg(Vector3(x,0,end*half.y))
        x += 3.25
    # The stairway of the pyramid comes down opposite this gate in the west fence.
    var gate := Vector2(-3.8,5.8)
    var z := -half.y
    while z <= half.y+0.01:
        if z < gate.x or z > gate.y:
            _peg(Vector3(-half.x,0,z))
        if z < 12.0:
            _peg(Vector3(half.x,0,z))
        z += 3.375
    for end: float in [-1.0,1.0]:
        for side: float in [-1.0,1.0]:
            if end > 0.0 and side > 0.0:
                continue
            b.box(Vector3(side*(half.x+L.LANE_HALF+2.0)*0.5,0.8,end*half.y),Vector3(half.x-L.LANE_HALF-2.0,0.03,0.03),ROPE)
    for post: float in [gate.x,gate.y]:
        _peg(Vector3(-half.x,0,post))
    b.box(Vector3(-half.x,0.8,(gate.x-half.y)*0.5),Vector3(0.03,0.03,gate.x+half.y),ROPE)
    b.box(Vector3(-half.x,0.8,(gate.y+half.y)*0.5),Vector3(0.03,0.03,half.y-gate.y),ROPE)
    b.box(Vector3(half.x,0.8,(-half.y+12.0)*0.5),Vector3(0.03,0.03,half.y+12.0),ROPE)
    # The survey grid: strings a hand above the soil, with a numbered tag at every crossing.
    for side: float in [-1.0,1.0]:
        for n in 4:
            var along := -23.0+n*6.5
            if n == 2:
                continue        # the fin lies here
            b.box(Vector3(side*8.4,0.22,along),Vector3(7.6,0.02,0.02),ROPE)
            for across: float in [5.2,8.4,11.6]:
                b.box(Vector3(side*across,0.14,along),Vector3(0.05,0.28,0.05),WOOD)
                b.box(Vector3(side*across,0.34,along),Vector3(0.16,0.12,0.02),Color("#f1ead2"))
    # Ranging rods, red and white, at the corners of the trench.
    for at: Vector3 in [Vector3(-5.6,0,-25.5),Vector3(5.6,0,-25.5),Vector3(-5.6,0,14.0),Vector3(-12.2,0,-11.0)]:
        for n in 5:
            b.box(at+Vector3(0,0.2+n*0.4,0),Vector3(0.06,0.4,0.06),Color("#c8402f") if n%2 == 0 else Color("#f1ead2"))

func _peg(at: Vector3) -> void:
    b.box(at+Vector3(0,0.45,0),Vector3(0.09,0.9,0.09),WOOD)

func _spade(at: Vector3, lean: float) -> void:
    var turn := Basis(Vector3.BACK,lean)
    b.box(at+turn*Vector3(0,0.5,0),Vector3(0.05,1.2,0.05),PLANK,turn)
    b.box(at+turn*Vector3(0,1.12,0),Vector3(0.22,0.05,0.05),PLANK,turn)
    b.box(at+turn*Vector3(0,-0.2,0),Vector3(0.24,0.36,0.03),STEEL,turn)

func _barrow(at: Vector3, yaw: float) -> void:
    var turn := Basis(Vector3.UP,yaw)
    b.box(at+turn*Vector3(0,0.62,0),Vector3(0.75,0.34,1.0),Color("#4f6b57"),turn*Basis(Vector3.RIGHT,0.12))
    b.put("blob",at+turn*Vector3(0,0.8,0.05),Vector3(0.66,0.36,0.86),_shade(SOIL,0.08),turn)
    b.put("drum",at+turn*Vector3(0,0.24,-0.68),Vector3(0.48,0.12,0.48),Color("#2c2b29"),turn*Basis(Vector3.BACK,PI*0.5))
    for side: float in [-0.3,0.3]:
        b.bar(at+turn*Vector3(side,0.5,-0.5),at+turn*Vector3(side*1.15,0.62,1.2),Vector2(0.05,0.05),PLANK)
        b.box(at+turn*Vector3(side,0.22,0.42),Vector3(0.05,0.44,0.05),STEEL,turn)

func _tent(at: Vector3, yaw: float) -> void:
    var turn := Basis(Vector3.UP,yaw)
    b.put("wedge",at+turn*Vector3(0,1.1,0),Vector3(3.3,2.2,4.4),_shade(CLOTH,0.04),turn)
    # A darker door flap and the ridge pole.
    b.put("wedge",at+turn*Vector3(0,0.85,2.24),Vector3(1.3,1.7,0.14),CLOTH.darkened(0.35),turn)
    b.box(at+turn*Vector3(0,2.2,0),Vector3(0.08,0.08,4.9),WOOD,turn)
    for end: float in [-1.0,1.0]:
        b.box(at+turn*Vector3(0,1.15,end*2.4),Vector3(0.08,2.3,0.08),WOOD,turn)
        for side: float in [-1.0,1.0]:
            var peg := at+turn*Vector3(side*2.7,0,end*2.9)
            b.bar(at+turn*Vector3(side*1.2,0.9,end*2.2),peg,Vector2(0.03,0.03),ROPE)
            b.box(peg+Vector3(0,0.12,0),Vector3(0.07,0.24,0.07),WOOD)
    b.collider(at+Vector3(0,1.0,0),Vector3(3.2,2.0,4.3),turn)

func _lamp_post(at: Vector3) -> void:
    b.box(at+Vector3(0,1.7,0),Vector3(0.1,3.4,0.1),STEEL)
    b.box(at+Vector3(0.35,3.36,0),Vector3(0.7,0.07,0.07),STEEL)
    b.put("drum",at+Vector3(0.62,3.12,0),Vector3(0.3,0.36,0.3),Color("#ffe6a8"),Basis.IDENTITY,true)
    b.put("cone",at+Vector3(0.62,3.36,0),Vector3(0.44,0.2,0.44),STEEL)

func _camp(host: Node3D) -> void:
    # Tents between the temple and the dig.
    # The stairway of the pyramid comes down between the temple and the dig: the camp keeps south of it.
    _tent(Vector3(-21.5,0,-9.5),0.0)
    _tent(Vector3(-22.5,0,-16.5),0.12)
    _tent(Vector3(-21.0,0,-23.0),PI*0.5)
    # An awning over the table of finds: teeth laid out on a cloth, a map, a lamp.
    var shed := Vector3(-19.2,0,10.0)
    for x: float in [-2.2,2.2]:
        for z: float in [-1.6,1.6]:
            b.box(shed+Vector3(x,1.25+(0.25 if z < 0.0 else 0.0),z),Vector3(0.1,2.5+(0.5 if z < 0.0 else 0.0),0.1),WOOD)
    b.box(shed+Vector3(0,2.66,0),Vector3(5.0,0.05,3.9),CLOTH.darkened(0.08),Basis(Vector3.RIGHT,0.155))
    b.solid(shed+Vector3(0,0.78,0),Vector3(3.2,0.1,1.3),PLANK)
    for x: float in [-1.4,1.4]:
        for z: float in [-0.5,0.5]:
            b.box(shed+Vector3(x,0.37,z),Vector3(0.1,0.74,0.1),WOOD)
    b.box(shed+Vector3(-0.5,0.84,0),Vector3(1.9,0.02,1.0),Color("#e8dfc2"))
    for n in 5:
        var tall := 0.5-0.05*absf(n-2.0)
        b.put("spike",shed+Vector3(-1.25+n*0.38,0.87,0.05),Vector3(tall*0.8,tall,0.1),_shade(TOOTH,0.08),Basis(Vector3.RIGHT,-PI*0.5)*Basis(Vector3.UP,rng.randf_range(-0.3,0.3)))
        b.box(shed+Vector3(-1.25+n*0.38,0.86,0.42),Vector3(0.12,0.01,0.08),Color("#f6f1df"))
    b.box(shed+Vector3(1.05,0.84,-0.1),Vector3(0.8,0.02,0.6),Color("#b9c7b0"),Basis(Vector3.UP,0.3))
    b.put("drum",shed+Vector3(1.4,0.95,0.42),Vector3(0.16,0.24,0.16),Color("#ffe6a8"),Basis.IDENTITY,true)
    b.put("drum",shed+Vector3(0.6,0.9,0.4),Vector3(0.12,0.14,0.12),Color("#f1ead2"))
    for stool: Vector3 in [Vector3(-0.8,0,1.1),Vector3(0.7,0,1.15)]:
        b.put("drum",shed+stool+Vector3(0,0.24,0),Vector3(0.44,0.48,0.44),_shade(WOOD,0.08))
    # A rack with the biggest teeth, each as tall as a man's arm.
    var rack := Vector3(-14.6,0,10.2)
    for x: float in [-1.5,1.5]:
        b.bar(rack+Vector3(x,0,0.5),rack+Vector3(x,1.9,-0.2),Vector2(0.1,0.1),WOOD)
        b.bar(rack+Vector3(x,0,-0.7),rack+Vector3(x,1.2,-0.05),Vector2(0.08,0.08),WOOD)
    for y: float in [0.5,1.75]:
        b.box(rack+Vector3(0,y,0.32-y*0.27),Vector3(3.3,0.08,0.1),PLANK)
    for n in 4:
        _tooth(rack+Vector3(-1.1+n*0.73,0.55,0.2),Vector3(0,1.0,-0.37),0.95-0.1*absf(n-1.5),0.7)
    b.collider(rack+Vector3(0,0.9,0),Vector3(3.4,1.8,1.3))
    # Crates, some open with straw; barrels and cans.
    for crate: Vector3 in [Vector3(-16.6,0.45,-11.0),Vector3(-17.7,0.45,-11.3),Vector3(-17.1,1.35,-11.1),Vector3(-15.4,0.45,-11.6),Vector3(6.6,0.45,-23.6),Vector3(-24.5,0.45,9.2)]:
        var tint := _shade(PLANK,0.1)
        var turn := Basis(Vector3.UP,rng.randf_range(-0.2,0.2))
        b.box(crate,Vector3(0.9,0.9,0.9),tint,turn)
        for y: float in [-0.3,0.3]:
            b.box(crate+Vector3(0,y,0),Vector3(0.94,0.08,0.94),tint.darkened(0.25),turn)
        b.collider(crate,Vector3(0.9,0.9,0.9))
    b.put("blob",Vector3(-15.4,0.92,-11.6),Vector3(0.8,0.3,0.8),Color("#cdbb74"))
    for at: Vector3 in [Vector3(-23.4,0,8.6),Vector3(-23.1,0,9.6),Vector3(9.4,0,-22.6)]:
        b.put("drum",at+Vector3(0,0.55,0),Vector3(0.7,1.1,0.7),_shade(Color("#3f6672"),0.08))
        for y: float in [0.2,0.9]:
            b.put("drum",at+Vector3(0,y,0),Vector3(0.74,0.05,0.74),STEEL)
        b.collider(at+Vector3(0,0.55,0),Vector3(0.7,1.1,0.7))
    # Wheelbarrows, buckets, a sieve on a tripod.
    _barrow(Vector3(-8.6,0,7.2),0.5)
    _barrow(Vector3(8.2,0,-20.4),-2.2)
    for at: Vector3 in [Vector3(-7.6,0,6.6),Vector3(-5.6,0,-23.2),Vector3(7.3,0,12.8),Vector3(-17.4,0,9.4)]:
        b.put("drum",at+Vector3(0,0.18,0),Vector3(0.36,0.36,0.36),_shade(Color("#7b8a8c"),0.08))
    var sieve := Vector3(-9.2,0,11.6)
    for n in 3:
        var a := n*TAU/3.0
        b.bar(sieve+Vector3(cos(a)*1.1,0,sin(a)*1.1),sieve+Vector3(0,2.4,0),Vector2(0.07,0.07),WOOD)
    b.box(sieve+Vector3(0,1.1,0),Vector3(0.9,0.1,0.9),PLANK)
    b.box(sieve+Vector3(0,1.75,0),Vector3(0.02,1.2,0.02),ROPE)
    b.put("blob",sieve+Vector3(0,0.1,0),Vector3(1.3,0.4,1.3),_shade(SOIL.lightened(0.15),0.05))
    # Plank walk from the camp to the lane.
    for n in 6:
        b.box(Vector3(-13.6+n*1.9,0.04,-13.6+0.12*sin(n*2.1)),Vector3(1.8,0.06,0.5),_shade(PLANK,0.1),Basis(Vector3.UP,0.06*sin(n*1.7)))
    # A level on a tripod looks along the column.
    var level := Vector3(-6.6,0,-26.2)
    for n in 3:
        var a := n*TAU/3.0+0.4
        b.bar(level+Vector3(cos(a)*0.6,0,sin(a)*0.6),level+Vector3(0,1.4,0),Vector2(0.05,0.05),Color("#d0a13c"))
    b.box(level+Vector3(0,1.5,0),Vector3(0.2,0.18,0.34),Color("#d0a13c"))
    b.put("drum",level+Vector3(0,1.5,0.24),Vector3(0.1,0.16,0.1),STEEL,Basis(Vector3.RIGHT,PI*0.5))
    # A fire with log seats and a kettle.
    var fire := Vector3(-17.2,0,-18.0)
    for n in 8:
        var a := n*TAU/8.0
        b.put("blob",fire+Vector3(cos(a)*0.62,0.1,sin(a)*0.62),Vector3(0.36,0.26,0.32),_shade(Color("#8d8674"),0.1))
    for n in 3:
        b.bar(fire+Vector3(cos(n*2.1)*0.4,0.05,sin(n*2.1)*0.4),fire+Vector3(-cos(n*2.1)*0.2,0.34,-sin(n*2.1)*0.2),Vector2(0.12,0.12),Color("#2e2620"),"drum")
    b.put("cone",fire+Vector3(0,0.42,0),Vector3(0.34,0.6,0.34),Color("#ffb347"),Basis.IDENTITY,true)
    b.put("cone",fire+Vector3(0.05,0.36,0.04),Vector3(0.2,0.42,0.2),Color("#fff1a8"),Basis.IDENTITY,true)
    for n in 2:
        var a := 0.7+n*2.2
        b.bar(fire+Vector3(cos(a)*1.9-sin(a)*0.8,0.22,sin(a)*1.9+cos(a)*0.8),fire+Vector3(cos(a)*1.9+sin(a)*0.8,0.22,sin(a)*1.9-cos(a)*0.8),Vector2(0.44,0.44),_shade(WOOD,0.08),"drum")
    # Lamp posts, a pennant, the board.
    for post: Vector3 in [Vector3(-15.0,0,-13.0),Vector3(-15.0,0,13.0),Vector3(8.0,0,-24.5),Vector3(-18.5,0,-6.0),Vector3(10.6,0,16.5)]:
        _lamp_post(post)
    var mast := Vector3(-19.0,0,-12.6)
    b.box(mast+Vector3(0,3.0,0),Vector3(0.09,6.0,0.09),WOOD)
    b.put("ramp",mast+Vector3(0.75,5.5,0),Vector3(1.4,0.8,0.03),Color("#e0722c"),Basis(Vector3.BACK,-PI*0.5))
    _shark(host,"Archaeologist",Vector3(6.6,0.92,-23.6),-0.6,2.2,Color("#f0b530"))
    var board := Vector3(8.4,2.0,-26.0)
    b.box(board,Vector3(4.4,1.0,0.1),Color("#514035"))
    b.box(board+Vector3(0,0.56,0),Vector3(4.6,0.12,0.16),WOOD)
    for side: float in [-1.0,1.0]:
        b.box(Vector3(board.x+side*1.8,0.75,board.z),Vector3(0.14,1.5,0.14),WOOD)
    var words := Label3D.new()
    words.text = "РАСКОП · МЕГАЛОДОН"
    words.font_size = 56
    words.pixel_size = 0.0058
    words.outline_size = 4
    words.modulate = Color("#fff6d2")
    words.position = b.origin+board+Vector3(0,0,-0.06)
    words.rotation.y = PI
    host.add_child(words)
