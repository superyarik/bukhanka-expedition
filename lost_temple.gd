extends Node3D
## «Затерянный храм»: a stepped pyramid with a drive-through passage, a stone door that opens from
## pressure plates, a tomb, and the megalodon dig beside it. The node sits in the middle of the pyramid
## on the stone floor; the dig is built in the same frame.
const L = preload("res://lost_temple_layout.gd")
const Batch = preload("res://prop_batch.gd")
const Dig = preload("res://megalodon_dig.gd")
const Shark = preload("res://stone_shark.gd")
const GRIND = preload("res://audio/stone_door.wav")
const STONE := Color("#877c5c")
const STONE_DARK := Color("#6c6247")
const INSIDE := Color("#4f4a3d")
const INSIDE_DARK := Color("#3b372e")
const MOSS := Color("#5d7440")
const GOLD := Color("#d9a93a")
const GOLD_DIM := Color("#4d3f1c")
const GOLD_LIT := Color("#ffd75e")
const BONE := Color("#e7dcc0")
const BONE_DARK := Color("#c9bb98")
const WOOD := Color("#6b5239")
const SOIL := Color("#7a6248")
const CLOTH := Color("#c9bd96")
const DOOR_LIFT := 5.8             # the slab leaves a lip under the lintel
const WATCH_REACH := 30.0          # the sharks of the dig turn to a van that is this near
const WEIGHT_HIGH := 4.9            # the counterweights hang here while the door is shut
const WEIGHT_LOW := 1.1
const LINGER := 1.2                # seconds the door waits after the van has left
const GLYPH_WAVE := 0.6            # seconds the light runs along the wall
const GLYPH_Z: Array[float] = [19.4,17.8,16.2,14.6,13.0,11.4]
## 5×5 signs: wave, fin, sun, teeth, eye, spiral.
const SIGNS: Array = [
    ["#...#","##.##","#.#.#","....."," ###."],
    ["..#..",".##..","###..","####.","#####"],
    ["#.#.#",".###.","##.##",".###.","#.#.#"],
    ["#####","#.#.#",".....","#.#.#","#####"],
    [".###.","#...#","#.#.#","#...#",".###."],
    ["####.","...#.",".#.#.",".###.","....."]
]
## A shark from the side, nose to the left.
const RELIEF: Array[String] = [
    "..............##............",
    ".............###............",
    "............####..........#.",
    "....################.....##.",
    "..#####################.###.",
    "#.######################### ",
    ".########################## ",
    "..#####################.###.",
    "....######..#######......##.",
    ".......##.....##..........#.",
]

var car: Node3D
var door: AnimatableBody3D
var door_open := 0.0               # 0 shut, 1 raised
var door_target := 0.0
var plate_down: Array[bool] = [false,false]
var openings := 0                  # how many times the door has started to rise
var lights: Array[OmniLight3D] = []
var _plates: Array[MeshInstance3D] = []
var _weights: Array[MeshInstance3D] = []
var _chains: Array[MeshInstance3D] = []
var _linger := 0.0
var _wave := 0.0                   # 0 dark, 1 all signs lit
var _wave_from_tomb := false
var _glyphs: MultiMesh
var _glyph_rank := PackedFloat32Array()   # 0 at the north plate, 1 at the door
var _sound: AudioStreamPlayer3D
var _dust: CPUParticles3D
var _flame: StandardMaterial3D
var _clock := 0.0
var _b: Batch
var _stone: StaticBody3D
var _rng := RandomNumberGenerator.new()
var _diggers: Array[Node3D] = []
var _digger_rest: Array[float] = []

## The game tells which vehicle presses the plates.
func watch(vehicle: Node3D) -> void:
    car = vehicle

func build(course: Node3D) -> void:
    position = L.origin()
    _rng.seed = 9051
    _flame = StandardMaterial3D.new()
    _flame.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
    _flame.vertex_color_use_as_albedo = true # it has none: one shader with the bright pieces of prop_batch.gd
    _flame.albedo_color = Color("#ffb347")
    _stone = StaticBody3D.new()
    _stone.name = "Stone"
    _stone.add_to_group("SceneryCollision")
    add_child(_stone)
    _b = Batch.new()
    _b.body = _stone
    _b.group = "Temple"
    _b.shapes = {"shark":Shark.statue(),"bust":Shark.bust()}
    _pyramid()
    _floor()
    _passage()
    _tomb()
    _door()
    _glyph_band()
    _top()
    _way_sign(course)
    _b.origin = L.dig_origin()-position
    Dig.new().build(self,_b,_rng)
    _b.origin = Vector3.ZERO
    for title: String in ["Archaeologist","Cleaner"]:
        var digger := get_node(title) as Node3D
        _diggers.append(digger)
        _digger_rest.append(digger.rotation.y)
    # Thin parts that lie close to a surface are drawn only from near by: far away the depth buffer
    # cannot tell them from the surface and they would flicker.
    _b.flush(self,{"Carving":260.0,"Inside":150.0,"Camp":240.0,"Timber":320.0,"Trim":130.0,"Paving":110.0,"Fine":70.0},["Carving","Inside","Trim","Paving","Fine","Steps"])
    set_physics_process(true)

# ---------------------------------------------------------------------------- pieces

func _add(shape: String, bright: bool, at: Transform3D, tint: Color) -> void:
    _b.add(shape,at,tint,bright)

func _box(p: Vector3, size: Vector3, tint: Color, turn := Basis.IDENTITY, bright := false) -> void:
    _b.box(p,size,tint,turn,bright)

func _solid(p: Vector3, size: Vector3, tint: Color, body: StaticBody3D = null) -> void:
    _b.solid(p,size,tint,body)

func _collider(p: Vector3, size: Vector3) -> void:
    _b.collider(p,size)

func _shade(base: Color, spread := 0.06) -> Color:
    return base.lightened(_rng.randf_range(-spread,spread)) if _rng.randf() > 0.5 else base.darkened(_rng.randf_range(0.0,spread))

# ---------------------------------------------------------------------------- pyramid

## A face of the pyramid: 0 north, 1 east, 2 south, 3 west. Local x runs along the face, z looks out.
func _face(n: int) -> Basis:
    return Basis(Vector3.UP,n*PI*0.5)

## Half of the stretch in the middle of a face that the gatehouse or a stairway takes; 0 when the wall runs through.
func _gap(tier: int, face: int) -> float:
    if face%2 == 1:
        return L.STAIR_HALF+0.95
    return L.TUNNEL_HALF+3.45 if tier <= 3 else 0.0

func _taken(tier: int, face: int, along: float, wide: float) -> bool:
    var gap := _gap(tier,face)
    return gap > 0.0 and absf(along) < gap+wide*0.5

func _pyramid() -> void:
    var t := L.TUNNEL_HALF
    var c := L.CHAMBER_HALF
    for i in L.TIERS:
        var h := L.tier_half(i)
        var y := (i+0.5)*L.TIER_HEIGHT
        var tall := L.TIER_HEIGHT
        var tint := STONE.lerp(STONE_DARK,0.5+0.5*sin(i*1.9))
        if i == L.TIERS-1:
            # The paving of the top is a mesh of its own, see `_paving`: the block ends below it.
            _box(Vector3(0,y-0.25,0),Vector3(h*2.0,tall-0.5,h*2.0),tint)
            _collider(Vector3(0,y,0),Vector3(h*2.0,tall,h*2.0))
        elif i*L.TIER_HEIGHT >= L.CHAMBER_HEIGHT-0.01:
            _solid(Vector3(0,y,0),Vector3(h*2.0,tall,h*2.0),tint)
        else:
            # The passage and the tomb are left hollow.
            var deep := (h-c)
            for side: float in [-1.0,1.0]:
                _solid(Vector3(side*(h+c)*0.5,y,0),Vector3(h-c,tall,h*2.0),tint)
                if i*L.TIER_HEIGHT >= L.TUNNEL_HEIGHT-0.01:
                    _solid(Vector3(0,y,side*(h+c)*0.5),Vector3(c*2.0,tall,deep),tint)
                else:
                    for end: float in [-1.0,1.0]:
                        _solid(Vector3(side*(c+t)*0.5,y,end*(h+c)*0.5),Vector3(c-t,tall,deep),tint)
        _masonry(i,tint)
        _ledge(i)
    for face: int in [1,3]:
        _stairway(face)
    for face: float in [-1.0,1.0]:
        _portal(face)
    _court()
    _b.group = "Temple"

## The skin of one step: two courses of blocks, a cornice, and on some steps a frieze of teeth.
func _masonry(i: int, tint: Color) -> void:
    var h := L.tier_half(i)
    var base := i*L.TIER_HEIGHT
    _b.group = "Carving"
    for face in 4:
        var turn := _face(face)
        # The lower course stands out further than the upper one, so the wall leans back.
        for course in 2:
            var low: float = [0.0,0.9][course]
            var tall: float = [0.9,0.74][course]
            var x := -h-(0.0 if course == 0 else 1.1)
            while x < h:
                var wide := _rng.randf_range(1.7,3.2)
                var from := maxf(x,-h)
                var to := minf(x+wide,h)
                x += wide
                var mid := (from+to)*0.5
                var out := _rng.randf_range(0.2,0.3) if course == 0 else _rng.randf_range(0.07,0.15)
                var lost := _rng.randf() < 0.045
                if to-from < 0.3 or lost or _taken(i,face,mid,to-from):
                    continue
                _b.box(turn*Vector3(mid,base+low+tall*0.5,h+out*0.5-0.03),Vector3(to-from-0.06,tall-0.05,out+0.06),_shade(tint,0.09),turn)
        var inner := _gap(i,face)
        var run := h+0.3-inner
        for half: float in [-1.0,1.0]:
            var mid := half*(inner+run*0.5)
            # The cornice stands against the step and does not lie on it: two faces in one plane flicker.
            _b.box(turn*Vector3(mid,base+1.83,h+0.16),Vector3(run,0.34,0.32),STONE.lightened(0.1),turn)
            _b.box(turn*Vector3(mid,base+1.64,h+0.06),Vector3(run-0.2,0.06,0.18),STONE_DARK.darkened(0.35),turn)
            if i%3 == 1:
                for k in int((run-0.6)/0.8):
                    _b.put("spike",turn*Vector3(half*(inner+0.6+k*0.8),base+1.4,h+0.1),Vector3(0.56,0.44,0.12),STONE.lightened(0.16),turn*Basis(Vector3.RIGHT,PI))
            # Carved sharks look out of the wall, their heads a little down.
            if i == 1 or i == 4:
                var along := maxf(inner,2.0)+(3.4 if i == 1 else 4.0)
                _b.group = "Temple"
                while along < h-2.0:
                    _bust(turn*Vector3(half*along,base+1.05,h+0.24),turn,4.4 if i == 1 else 3.7,STONE.lightened(0.08))
                    along += 7.0
                _b.group = "Carving"
    _b.group = "Temple"

## Moss, bushes and vines on the ledge of a step.
func _ledge(i: int) -> void:
    var h := L.tier_half(i)
    var top := (i+1)*L.TIER_HEIGHT
    _b.group = "Carving"
    for n in 10:
        var face := _rng.randi()%4
        var turn := _face(face)
        var along := _rng.randf_range(-h+1.5,h-1.5)
        var patch := Vector3(_rng.randf_range(1.2,3.4),0.05,_rng.randf_range(0.6,1.5))
        var drop := _rng.randf_range(0.6,1.7)
        var bush := _rng.randf_range(0.8,1.5)
        var kind := _rng.randi()%3
        if _taken(i+1,face,along,patch.x+1.4) or _taken(i,face,along,patch.x+1.4):
            continue
        # A cushion of moss, thick enough to stand clear of the stone from far away. The top is kept for landing.
        var moss := _shade(MOSS,0.12)
        if i < L.TIERS-1:
            # Patches that overlap differ in height, so their tops never share a plane.
            var thick := 0.1+0.02*n
            _b.box(turn*Vector3(along,top+thick*0.5-0.01,h-1.0),Vector3(patch.x,thick,patch.z),moss,turn)
        # A vine hangs over the cornice, with a few leaves.
        var green := _shade(MOSS.darkened(0.1),0.14)
        _b.group = "Trim"
        _b.box(turn*Vector3(along,top-drop*0.5+0.05,h+0.39),Vector3(0.12,drop,0.08),green,turn)
        _b.box(turn*Vector3(along+0.22,top-drop*0.32,h+0.39),Vector3(0.09,drop*0.64,0.08),green.lightened(0.08),turn)
        for k in 3:
            _b.put("blob",turn*Vector3(along+0.1*sin(k*2.3),top-drop*(0.25+0.3*k),h+0.42),Vector3(0.34,0.26,0.16),green.lightened(0.12),turn)
        _b.group = "Carving"
        if kind == 0 and i < L.TIERS-1:
            _b.put("blob",turn*Vector3(along+0.6,top+bush*0.3,h-1.3),Vector3(bush,bush*0.75,bush*0.9),_shade(MOSS.darkened(0.18),0.1))
            _b.put("blob",turn*Vector3(along+0.6+bush*0.45,top+bush*0.22,h-1.0),Vector3(bush*0.7,bush*0.55,bush*0.7),_shade(MOSS,0.1))
    _b.group = "Temple"

## A carved shark, `long` metres from the snout to the root of the tail. `p` is the middle of the top of what
## it stands on; the snout looks along the z of `turn`. A saddle stone carries it, the fins hang free.
func _statue(p: Vector3, turn: Basis, long: float, tint: Color, saddle := true, eyes := GOLD) -> void:
    var rise := 0.075*long if saddle else 0.0
    if saddle:
        _b.box(p+turn*Vector3(0,rise*0.5,0.02*long),Vector3(0.15*long,rise,0.36*long),tint.darkened(0.14),turn)
    var at := p+Vector3(0,rise+0.07*long,0)
    _b.add("shark",Transform3D(turn.scaled_local(Vector3.ONE*long),at),tint)
    for side: float in [-1.0,1.0]:
        _b.put("ball",at+turn*(Shark.eye(side)*long),Vector3.ONE*0.026*long,eyes,turn)

## The head and shoulders of a shark that looks out of a wall along the z of `turn`; `p` lies on the wall.
func _bust(p: Vector3, turn: Basis, long: float, tint: Color) -> void:
    _b.put("drum",p+turn*Vector3(0,0,0.035*long),Vector3(0.27*long,0.07*long,0.27*long),tint.darkened(0.12),turn*Basis(Vector3.RIGHT,PI*0.5))
    var down := turn*Basis(Vector3.RIGHT,0.14)
    _b.add("bust",Transform3D(down.scaled_local(Vector3.ONE*long),p),tint)
    for side: float in [-1.0,1.0]:
        _b.put("ball",p+down*(Shark.eye(side,true)*long),Vector3.ONE*0.026*long,GOLD,turn)

## A broad stairway on the east or the west face, gentler than the pyramid, so it stands out of the steps
## between two cheek walls. Wheels roll on a smooth ramp that touches the noses of the treads.
func _stairway(face: int) -> void:
    var turn := _face(face)
    var line := L.stair_line()
    var wide := L.STAIR_HALF
    var foot := line[-1].x
    var tint := STONE.lightened(0.07)
    var cheek := STONE_DARK.lightened(0.06)
    var road := StaticBody3D.new()
    road.name = "Stairs%d" % face
    road.add_to_group("Road")
    add_child(road)
    # The treads cast no shadow: a thin stripe of shade on every tread would shimmer from the air.
    _b.group = "Steps"
    var s := line[0].x
    while s < foot-0.01:
        var run := minf(0.4,foot-s)
        _b.box(turn*Vector3(0,L.stair_height(s+run)-0.4,s+run*0.5),Vector3(wide*2.0,0.8,run),tint,turn)
        s += run
    _b.group = "Temple"
    for i in line.size()-1:
        var a := Vector3(0,line[i].y,line[i].x)
        var b := Vector3(0,line[i+1].y,line[i+1].x)
        var along := (b-a).normalized()
        var deep := Vector3(0,along.z,-along.y)*0.5
        _b.bar_collider(turn*(a-deep),turn*(b-deep),Vector2(1.0,wide*2.0+1.4),turn*Vector3.RIGHT,road)
    # The block under the ramp, step by step, so that nothing drives into it from the side.
    for band in L.TIERS-1:
        var top := (band+1)*L.TIER_HEIGHT
        var inner := L.tier_half(band)
        var outer := inner
        while L.stair_height(outer+0.1) > top:
            outer += 0.1
        if outer > inner+0.3:
            _b.collider(turn*Vector3(0,top-L.TIER_HEIGHT*0.5,(inner+outer)*0.5),Vector3(wide*2.0+1.4,L.TIER_HEIGHT,outer-inner),turn)
    for side: float in [-1.0,1.0]:
        var x := side*(wide+0.35)
        # The cheek wall rises from the ground in short pieces; a sloping kerb covers their steps.
        s = line[0].x
        while s < foot-0.01:
            var run := minf(0.6,foot-s)
            var top := L.stair_height(s)+0.1
            _b.box(turn*Vector3(x,(top-0.2)*0.5,s+run*0.5),Vector3(0.7,top+0.2,run),cheek,turn)
            s += run
        for i in line.size()-1:
            var a := Vector3(x,line[i].y+0.35,line[i].x)
            var b := Vector3(x,line[i+1].y+0.35,line[i+1].x)
            var grow := (b-a).normalized()*0.06
            _b.bar(turn*(a-grow),turn*(b+grow),Vector2(0.9,0.8),cheek.lightened(0.05),"box",turn*Vector3.RIGHT)
            _b.bar_collider(turn*(a-grow),turn*(b+grow),Vector2(0.9,0.8),turn*Vector3.RIGHT)
        # A block ends the kerb on the top.
        var head := Vector3(x,L.top_y(),line[0].x-0.45)
        _b.box(turn*(head+Vector3(0,0.5,0)),Vector3(0.9,1.0,0.9),STONE_DARK,turn)
        _b.collider(turn*(head+Vector3(0,0.5,0)),Vector3(0.9,1.0,0.9),turn)
        _b.box(turn*(head+Vector3(0,1.07,0)),Vector3(1.1,0.14,1.1),STONE.lightened(0.1),turn)
        # A shark on a plinth guards the foot.
        var plinth := Vector3(side*(wide+0.6),0,foot+1.25)
        _b.box(turn*(plinth+Vector3(0,0.4,0)),Vector3(1.3,1.0,2.8),STONE_DARK,turn)
        _b.collider(turn*(plinth+Vector3(0,0.4,0)),Vector3(1.3,1.0,2.8),turn)
        _b.box(turn*(plinth+Vector3(0,0.98,0)),Vector3(1.5,0.16,3.0),STONE.lightened(0.08),turn)
        _statue(turn*(plinth+Vector3(0,1.06,0)),turn,4.4,STONE.lightened(0.1))

## A gatehouse closes the passage where the lower steps would leave it open to the sky.
func _portal(face: float) -> void:
    var front := L.HALF+1.3
    var back := L.tier_half(3)
    var mid := face*(front+back)*0.5
    var deep := front-back
    var t := L.TUNNEL_HALF
    var turn := Basis.IDENTITY if face > 0.0 else Basis(Vector3.UP,PI)
    for side: float in [-1.0,1.0]:
        _solid(Vector3(side*(t+1.7),3.9,mid),Vector3(3.4,7.8,deep),STONE)
        _b.group = "Carving"
        _box(Vector3(side*(t+1.0),3.3,face*(front+0.12)),Vector3(1.1,6.6,0.24),STONE_DARK)
        _box(Vector3(side*(t+1.0),0.35,face*(front+0.2)),Vector3(1.4,0.7,0.4),STONE_DARK.lightened(0.05))
        _box(Vector3(side*(t+1.0),6.75,face*(front+0.2)),Vector3(1.4,0.3,0.4),STONE.lightened(0.08))
        # Joints of the big blocks on the front and on the outer side.
        _b.group = "Trim"
        for n in 5:
            _box(Vector3(side*(t+2.45),1.3+n*1.3,face*(front+0.01)),Vector3(1.9,0.06,0.04),STONE_DARK.darkened(0.3))
            _box(Vector3(side*(t+3.41),1.3+n*1.3,mid),Vector3(0.04,0.06,deep-0.1),STONE_DARK.darkened(0.3))
            _box(Vector3(side*(t+2.45+0.5*sin(n*2.4)),0.65+n*1.3,face*(front+0.01)),Vector3(0.06,1.3,0.04),STONE_DARK.darkened(0.3))
        _sign_tiles(Vector3(side*(t+2.5),4.6,face*(front+0.03)),turn,SIGNS[int(side+2.0)],0.2,GOLD.darkened(0.25),false)
        _b.group = "Carving"
        # A stone shark on a plinth guards each side.
        var guard := Vector3(side*(t+5.6),0,face*(front+1.3))
        _b.group = "Temple"
        _solid(guard+Vector3(0,1.0,0),Vector3(1.9,2.0,2.4),STONE_DARK)
        _b.group = "Carving"
        _box(guard+Vector3(0,2.08,0),Vector3(2.2,0.18,2.7),STONE.lightened(0.08))
        _box(guard+Vector3(0,0.12,0),Vector3(2.2,0.24,2.7),STONE.lightened(0.04))
        _b.group = "Trim"
        _sign_tiles(guard+Vector3(0,1.05,face*1.22),turn,SIGNS[1],0.16,GOLD.darkened(0.2),false)
        _b.group = "Temple"
        _statue(guard+Vector3(0,2.17,0),turn,5.2,STONE.lightened(0.09))
        # Standing braziers before the portal.
        _b.group = "Carving"
        _torch(Vector3(side*(t+2.6),0.0,face*(front+2.6)),true)
        _b.group = "Temple"
    _solid(Vector3(0,6.9,mid),Vector3(t*2.0,1.8,deep),STONE)
    _box(Vector3(0,8.05,face*(front-0.6)),Vector3(t*2.0+7.4,0.5,1.6),STONE.lightened(0.08))
    # The great shark lies over the gate.
    var great := Vector3(0,7.8,face*(front-4.3))
    _solid(great+Vector3(0,0.4,0),Vector3(2.0,0.8,3.6),STONE_DARK)
    _box(great+Vector3(0,0.86,0),Vector3(2.3,0.14,3.9),STONE.lightened(0.08))
    _statue(great+Vector3(0,0.93,0),turn,6.4,STONE.lightened(0.1))
    _b.group = "Carving"
    # Battlements along the front of the roof.
    for n in 9:
        var x := (n-4)*1.6
        _box(Vector3(x,8.62,face*(front-0.25)),Vector3(1.0,0.64,0.5),STONE)
        _box(Vector3(x,9.11,face*(front-0.25)),Vector3(0.5,0.34,0.5),STONE.lightened(0.06))
    # Stone teeth under the lintel: the portal is a shark's mouth.
    for n in 9:
        var x := (n-4)*0.8
        _add("spike",false,Transform3D(Basis(Vector3.RIGHT,PI).scaled_local(Vector3(0.6,1.1+0.2*(n%2),0.4)),Vector3(x,5.48-0.1*(n%2),face*(front-0.3))),BONE_DARK)
    for side: float in [-1.0,1.0]:
        for n in 4:
            _add("spike",false,Transform3D(Basis(Vector3.BACK,side*PI*0.5).scaled_local(Vector3(0.5,0.7,0.34)),Vector3(side*(t-0.33),4.6-n*0.95,face*(front-0.3))),BONE_DARK)
    # A band of gold signs over the mouth.
    _b.group = "Trim"
    for n in 5:
        _sign_tiles(Vector3((n-2)*1.5,6.95,face*(front+0.02)),turn,SIGNS[(n+int(face+1.0))%SIGNS.size()],0.13,GOLD,false)
    _b.group = "Carving"
    _box(Vector3(0,6.1,face*(front+0.06)),Vector3(t*2.0+0.6,0.16,0.14),GOLD.darkened(0.3))
    _box(Vector3(0,7.72,face*(front+0.06)),Vector3(t*2.0+0.6,0.12,0.14),GOLD.darkened(0.3))
    _b.group = "Temple"

## A standing stone with a sign, a gold disc and moss at its foot.
func _stela(p: Vector3, turn: Basis, mark: int) -> void:
    var lean := Basis(Vector3.RIGHT,_rng.randf_range(-0.05,0.05))*Basis(Vector3.BACK,_rng.randf_range(-0.04,0.04))
    _b.group = "Temple"
    _b.box(p+Vector3(0,0.22,0),Vector3(1.7,0.44,1.2),STONE_DARK,turn)
    _b.box(p+turn*lean*Vector3(0,1.95,0),Vector3(1.15,3.1,0.55),_shade(STONE,0.06),turn*lean)
    _b.group = "Carving"
    _b.box(p+turn*lean*Vector3(0,3.6,0),Vector3(1.35,0.3,0.7),STONE.lightened(0.1),turn*lean)
    _b.put("drum",p+turn*lean*Vector3(0,2.75,0.29),Vector3(0.6,0.06,0.6),GOLD.darkened(0.15),turn*lean*Basis(Vector3.RIGHT,PI*0.5))
    _b.group = "Trim"
    _sign_tiles(p+turn*lean*Vector3(0,1.6,0.29),turn*lean,SIGNS[mark%SIGNS.size()],0.15,STONE_DARK.darkened(0.25),false)
    _b.group = "Carving"
    _b.box(p+turn*Vector3(0.2,0.5,0.3),Vector3(0.9,0.14,0.5),_shade(MOSS,0.12),turn)
    _b.collider(p+Vector3(0,1.8,0),Vector3(1.5,3.6,1.1),turn)
    _b.group = "Temple"

## The court: kerbs along the paved way, stelae on the approach, fallen stones round the base.
func _court() -> void:
    var reach := L.HALF+7.0
    _b.group = "Carving"
    for end: float in [-1.0,1.0]:
        for side: float in [-1.0,1.0]:
            var z := L.HALF+4.2
            while z < reach:
                _b.box(Vector3(side*(L.TUNNEL_HALF+2.2),0.1,end*(z+0.65)),Vector3(0.5,0.34,1.2),_shade(STONE,0.08))
                z += 1.4
    # The old paved way to the north portal: worn slabs, some lost, grass between them.
    var way := reach+0.4
    var row := 0
    _b.group = "Paving"
    while way < L.HALF+24.0:
        for col in 3:
            var slab := Vector3(_rng.randf_range(2.0,2.5),0.1,_rng.randf_range(1.7,2.3))
            var lost := _rng.randf() < 0.14
            if not lost:
                # Neighbours lie at different heights: where their edges overlap they do not share a plane.
                _b.box(Vector3((col-1)*2.55+_rng.randf_range(-0.1,0.1),-0.06+0.02*((col+row*2)%3),way+slab.z*0.5),slab,_shade(INSIDE.lightened(0.16),0.08),Basis(Vector3.UP,_rng.randf_range(-0.04,0.04)))
            elif col != 1:
                _b.group = "Carving"
                _b.put("blob",Vector3((col-1)*2.55,-0.04,way+1.0),Vector3(1.2,0.4,1.0),_shade(MOSS,0.12))
                _b.group = "Paving"
        way += 2.45
        row += 1
    _b.group = "Carving"
    for n in 3:
        for side: float in [-1.0,1.0]:
            _stela(Vector3(side*7.6,-0.06,L.HALF+10.0+n*8.5),Basis(Vector3.UP,-side*PI*0.5),n*2+int(side+1.0))
    # Stones that have slid off the steps, and two drums of a fallen column.
    for n in 22:
        var face := _rng.randi()%4
        var turn := _face(face)
        var along := _rng.randf_range(-L.HALF,L.HALF)
        var away := L.HALF+_rng.randf_range(0.7,4.2)
        var size := Vector3(_rng.randf_range(0.7,1.9),_rng.randf_range(0.5,0.9),_rng.randf_range(0.6,1.3))
        var roll := Basis(Vector3.UP,_rng.randf()*TAU)*Basis(Vector3.RIGHT,_rng.randf_range(-0.3,0.3))
        var tint := _shade(STONE,0.1)
        if absf(along) < 9.5:
            continue
        var at := turn*Vector3(along,size.y*0.42-0.06,away)
        _b.group = "Temple"
        _b.box(at,size,tint,roll)
        _b.collider(at,size,roll)
        _b.group = "Carving"
        _b.box(at+Vector3(0,size.y*0.5,0),Vector3(size.x*0.6,0.14,size.z*0.6),_shade(MOSS,0.12),roll)
    for drum: Vector3 in [Vector3(-L.HALF-5.5,0.5,L.HALF+3.0),Vector3(-L.HALF-7.6,0.5,L.HALF+2.2)]:
        _b.group = "Temple"
        _b.put("drum",drum,Vector3(1.1,2.0,1.1),_shade(STONE,0.06),Basis(Vector3.BACK,PI*0.5)*Basis(Vector3.RIGHT,0.3))
        _b.collider(drum,Vector3(2.0,1.1,1.2))
    _b.group = "Temple"

func _floor() -> void:
    var road := StaticBody3D.new()
    road.name = "Floor"
    road.add_to_group("Road")
    add_child(road)
    var reach := L.HALF+7.0
    var wide := L.TUNNEL_HALF*2.0+4.0
    _solid(Vector3(0,-0.25,0),Vector3(wide,0.5,reach*2.0),INSIDE.lightened(0.12),road)
    # The tomb floor continues the passage floor to both sides, without lying over it.
    for side: float in [-1.0,1.0]:
        _solid(Vector3(side*(L.CHAMBER_HALF+wide*0.5)*0.5,-0.25,0),Vector3(L.CHAMBER_HALF-wide*0.5,0.5,L.CHAMBER_HALF*2.0),INSIDE.lightened(0.12),road)
    # Paving: four strips of slabs, the joints of neighbours do not meet; some slabs are darker.
    _b.group = "Fine"
    for strip in 4:
        var x := (strip-1.5)*wide*0.25
        if strip > 0:
            _box(Vector3(x-wide*0.125,0.01,0),Vector3(0.06,0.024,reach*2.0),INSIDE_DARK)
        var z := -reach+(0.0 if strip%2 == 0 else 1.6)
        while z < reach:
            _box(Vector3(x,0.01,z),Vector3(wide*0.25,0.024,0.07),INSIDE_DARK)
            if _rng.randf() < 0.3:
                _box(Vector3(x,0.004,z+1.6),Vector3(wide*0.25-0.1,0.016,3.1),INSIDE.lightened(0.04))
            z += 3.2
    _b.group = "Temple"
    for i in 2:
        var plate := MeshInstance3D.new()
        var slab := BoxMesh.new()
        slab.size = Vector3(L.PLATE_SIZE.x,0.12,L.PLATE_SIZE.y)
        plate.mesh = slab
        var skin := StandardMaterial3D.new()
        skin.albedo_color = Color("#8d7a4e")
        skin.roughness = 0.9
        plate.material_override = skin
        plate.name = "Plate%d" % i
        plate.position = Vector3(0,0.0,[L.PLATE_NORTH_Z,L.PLATE_TOMB_Z][i])
        add_child(plate)
        _plates.append(plate)
        # A dark gap round the plate shows that it moves.
        var at: float = plate.position.z
        _b.group = "Fine"
        for side: float in [-1.0,1.0]:
            _box(Vector3(0,0.012,at+side*(L.PLATE_SIZE.y*0.5+0.06)),Vector3(L.PLATE_SIZE.x+0.24,0.028,0.12),Color("#211f1a"))
            _box(Vector3(side*(L.PLATE_SIZE.x*0.5+0.06),0.012,at),Vector3(0.12,0.028,L.PLATE_SIZE.y),Color("#211f1a"))
        _b.group = "Temple"
        _sign_tiles(Vector3(0,0.065,at),Basis(Vector3.RIGHT,-PI*0.5),SIGNS[2],0.34,GOLD,false)

# ---------------------------------------------------------------------------- inside

## A shallow niche in the wall with a small gold shark.
func _niche(p: Vector3, side: float) -> void:
    _box(p+Vector3(-side*0.02,0,0),Vector3(0.06,1.5,1.15),Color("#211f1a"))
    _box(p+Vector3(-side*0.1,0.84,0),Vector3(0.24,0.2,1.5),INSIDE.lightened(0.1))
    _box(p+Vector3(-side*0.16,-0.8,0),Vector3(0.36,0.12,1.5),INSIDE.lightened(0.1))
    for end: float in [-1.0,1.0]:
        _box(p+Vector3(-side*0.08,0,end*0.66),Vector3(0.2,1.5,0.16),INSIDE.lightened(0.05))
    var idol := p+Vector3(-side*0.2,-0.5,0)
    _add("shark",false,Transform3D(Basis.IDENTITY.scaled(Vector3.ONE*0.85),idol+Vector3(0,-0.075,0.08)),GOLD.darkened(0.05))
    _box(idol+Vector3(0,-0.2,0),Vector3(0.22,0.1,0.5),INSIDE_DARK)

func _passage() -> void:
    var t := L.TUNNEL_HALF
    var c := L.CHAMBER_HALF
    var mouth := L.HALF+1.3
    var long := mouth-c
    _b.group = "Inside"
    for end: float in [-1.0,1.0]:
        var mid := end*(mouth+c)*0.5
        # The door runs in a plain frame: the vault starts behind it.
        var near := c if end < 0.0 else L.DOOR_Z+2.2
        for side: float in [-1.0,1.0]:
            _box(Vector3(side*(t-0.03),L.TUNNEL_HEIGHT*0.5,mid),Vector3(0.06,L.TUNNEL_HEIGHT,long),INSIDE.darkened(0.15))
            # The skirting and its rail end short of the wall skin: three ends in one plane would flicker.
            _box(Vector3(side*(t-0.11),0.45,mid),Vector3(0.22,0.9,long-0.04),INSIDE_DARK)
            _box(Vector3(side*(t-0.14),0.94,mid),Vector3(0.28,0.1,long-0.08),INSIDE.lightened(0.08))
            # Courses of wall stones.
            for course in 4:
                var z := c-(0.9 if course%2 == 0 else 0.0)
                while z < mouth:
                    var wide := _rng.randf_range(1.5,2.6)
                    var from := maxf(z,c)
                    var to := minf(z+wide,mouth)
                    var out := _rng.randf_range(0.03,0.09)
                    z += wide
                    if to-from > 0.3:
                        _box(Vector3(side*(t-0.06-out*0.5),1.4+course*0.8,end*(from+to)*0.5),Vector3(out+0.04,0.75,to-from-0.05),_shade(INSIDE,0.1))
            # The vault: three courses, each reaching further in.
            for step in 3:
                var z := near
                while z < mouth-0.01:
                    var wide := minf(2.9,mouth-z)
                    _box(Vector3(side*(t-(step+1)*0.275),4.5+step*0.6,end*(z+wide*0.5)),Vector3((step+1)*0.55,0.58,wide-0.05),_shade(INSIDE.lightened(0.05),0.07))
                    z += wide
            for n in 3:
                _torch(Vector3(side*(t-0.16),3.3,end*(c+2.6+n*5.0)),false,-side)
            if end < 0.0:
                for n in 2:
                    _niche(Vector3(side*(t-0.12),2.1,end*(c+5.1+n*5.0)),side)
            # Sand and chips of stone along the walls.
            for n in 7:
                var size := _rng.randf_range(0.2,0.5)
                _add("blob",false,Transform3D(Basis.IDENTITY.scaled(Vector3(size,size*0.5,size*1.3)),Vector3(side*(t-0.3),0.02,end*_rng.randf_range(c+0.5,mouth-0.5))),_shade(Color("#8f8468"),0.08))
        # Capstones close the vault.
        _box(Vector3(0,L.TUNNEL_HEIGHT-0.03,mid),Vector3(t*2.0,0.06,long-0.1),INSIDE_DARK)
        var cap_z := near
        var caps := 0
        while cap_z < mouth-0.01:
            var cap := minf(1.45,mouth-cap_z)
            _box(Vector3(0,L.TUNNEL_HEIGHT-0.1,end*(cap_z+cap*0.5)),Vector3(t*2.0-3.2,0.16,cap-0.04),INSIDE.lightened(0.02+0.05*(caps%2)))
            cap_z += cap
            caps += 1
        # Roots hang in the mouth of the passage.
        for k in 7:
            var drop := _rng.randf_range(0.5,1.6)
            _box(Vector3(_rng.randf_range(-1.8,1.8),L.TUNNEL_HEIGHT-0.2-drop*0.5,end*(mouth-_rng.randf_range(0.2,2.4))),Vector3(0.06,drop,0.06),_shade(Color("#4b4a2c"),0.15))
        _lamp(Vector3(0,3.9,end*(c+7.5)),13.0,1.5)

## One tall jar.
func _jar(p: Vector3, size: float, tint: Color) -> void:
    _add("ball",false,Transform3D(Basis.IDENTITY.scaled(Vector3(0.7,0.95,0.7)*size),p+Vector3(0,0.46*size,0)),tint)
    _add("drum",false,Transform3D(Basis.IDENTITY.scaled(Vector3(0.36,0.3,0.36)*size),p+Vector3(0,1.0*size,0)),tint.darkened(0.08))
    _add("drum",false,Transform3D(Basis.IDENTITY.scaled(Vector3(0.48,0.07,0.48)*size),p+Vector3(0,1.15*size,0)),tint.lightened(0.1))
    _add("drum",false,Transform3D(Basis.IDENTITY.scaled(Vector3(0.72,0.06,0.72)*size),p+Vector3(0,0.56*size,0)),GOLD.darkened(0.25))

## An open chest full of gold.
func _chest(p: Vector3, yaw: float) -> void:
    var turn := Basis(Vector3.UP,yaw)
    var wood := Color("#4c3626")
    _box(p+Vector3(0,0.28,0),Vector3(1.15,0.56,0.75),wood,turn)
    _box(p+turn*Vector3(0,0.72,-0.5),Vector3(1.15,0.1,0.72),wood.lightened(0.06),turn*Basis(Vector3.RIGHT,-1.15))
    for x: float in [-0.4,0.4]:
        _box(p+turn*Vector3(x,0.28,0),Vector3(0.09,0.6,0.79),GOLD.darkened(0.2),turn)
    _add("blob",false,Transform3D(turn.scaled_local(Vector3(1.0,0.4,0.62)),p+Vector3(0,0.56,0)),GOLD)
    for n in 6:
        _box(p+turn*Vector3(_rng.randf_range(-0.4,0.4),0.74+_rng.randf_range(0.0,0.05),_rng.randf_range(-0.22,0.22)),Vector3(0.13,0.04,0.13),GOLD_LIT,Basis(Vector3.UP,_rng.randf()*TAU),true)

func _tomb() -> void:
    var c := L.CHAMBER_HALF
    var tall := L.CHAMBER_HEIGHT
    var t := L.TUNNEL_HALF
    _b.group = "Inside"
    # Skins of the walls; the north and south ones leave the passage open.
    for side: float in [-1.0,1.0]:
        _box(Vector3(side*(c-0.03),tall*0.5,0),Vector3(0.06,tall,c*2.0),INSIDE)
        for end: float in [-1.0,1.0]:
            _box(Vector3(side*(c+t)*0.5,tall*0.5,end*(c-0.03)),Vector3(c-t,tall,0.06),INSIDE.darkened(0.1))
            # Wall stones beside the passage.
            for course in 7:
                var x := t-(0.8 if course%2 == 0 else 0.0)
                while x < c:
                    var wide := _rng.randf_range(1.3,2.2)
                    var from := maxf(x,t)
                    var to := minf(x+wide,c)
                    var out := _rng.randf_range(0.03,0.09)
                    x += wide
                    if to-from > 0.3:
                        _box(Vector3(side*(from+to)*0.5,0.5+course*0.95,end*(c-0.06-out*0.5)),Vector3(to-from-0.05,0.9,out+0.04),_shade(INSIDE,0.1))
        # The skin over the passage starts inside the lintel, not on its underside.
        _box(Vector3(0,(tall+L.TUNNEL_HEIGHT)*0.5+0.03,side*(c-0.03)),Vector3(t*2.0,tall-L.TUNNEL_HEIGHT-0.06,0.06),INSIDE)
        # The lintel over the passage, with a row of signs.
        _box(Vector3(0,L.TUNNEL_HEIGHT+0.45,side*(c-0.14)),Vector3(t*2.0+1.6,0.9,0.28),INSIDE.lightened(0.1))
        for n in 5:
            _sign_tiles(Vector3((n-2)*1.5,L.TUNNEL_HEIGHT+0.45,side*(c-0.29)),Basis(Vector3.UP,PI if side > 0.0 else 0.0),SIGNS[(n*2+int(side+1.0))%SIGNS.size()],0.12,GOLD.darkened(0.15),false)
    # Above the relief the walls step in to carry the roof; beams cross the room.
    for step in 2:
        var reach := (step+1)*0.5
        for side: float in [-1.0,1.0]:
            _box(Vector3(side*(c-reach*0.5),7.4+step*0.4,0),Vector3(reach,0.4,c*2.0),INSIDE.lightened(0.05-0.04*step))
            _box(Vector3(0,7.4+step*0.4,side*(c-reach*0.5)),Vector3(c*2.0,0.4,reach),INSIDE.lightened(0.05-0.04*step))
    _box(Vector3(0,tall-0.03,0),Vector3(c*2.0,0.06,c*2.0),INSIDE_DARK)
    for z: float in [-4.6,0.0,4.6]:
        _box(Vector3(0,tall-0.33,z),Vector3(c*2.0-1.0,0.6,0.75),INSIDE_DARK.lightened(0.08))
        for side: float in [-1.0,1.0]:
            _box(Vector3(side*(c-1.3),tall-0.75,z),Vector3(0.9,0.3,0.95),INSIDE.lightened(0.06))
    for x: float in [-1.0,1.0]:
        for z: float in [-1.0,1.0]:
            var foot := Vector3(x*(c-0.75),0,z*(c-0.75))
            _add("drum",false,Transform3D(Basis.IDENTITY.scaled(Vector3(1.1,tall,1.1)),foot+Vector3(0,tall*0.5,0)),INSIDE.lightened(0.08))
            _box(foot+Vector3(0,0.3,0),Vector3(1.5,0.6,1.5),INSIDE_DARK)
            _box(foot+Vector3(0,0.68,0),Vector3(1.3,0.16,1.3),INSIDE.lightened(0.1))
            _box(foot+Vector3(0,tall-1.0,0),Vector3(1.5,0.6,1.5),INSIDE_DARK)
            for y: float in [1.3,tall-1.6]:
                _add("drum",false,Transform3D(Basis.IDENTITY.scaled(Vector3(1.18,0.14,1.18)),foot+Vector3(0,y,0)),GOLD.darkened(0.3))
    for side: float in [-1.0,1.0]:
        # A raised bank along the wall: two sarcophagi, a chest, jars, and the great shark above them.
        _solid(Vector3(side*(c-1.6),0.2,0),Vector3(3.2,0.4,11.0),INSIDE.lightened(0.05))
        _box(Vector3(side*(c-3.24),0.36,0),Vector3(0.1,0.1,11.0),GOLD.darkened(0.35))
        for z: float in [-2.9,2.9]:
            var at := Vector3(side*(c-1.6),0.4,z)
            _solid(at+Vector3(0,0.55,0),Vector3(1.5,1.1,3.3),Color("#8a8168"))
            _box(at+Vector3(0,0.08,0),Vector3(1.8,0.16,3.6),Color("#7a7260"))
            _box(at+Vector3(0,1.2,0),Vector3(1.7,0.22,3.5),Color("#a0977b"))
            _box(at+Vector3(0,1.36,0),Vector3(1.3,0.12,3.0),Color("#b3a988"))
            _box(at+Vector3(0,0.75,0),Vector3(1.54,0.16,3.34),GOLD)
            _sign_tiles(at+Vector3(-side*0.76,0.4,-0.8),Basis(Vector3.UP,-side*PI*0.5),SIGNS[4],0.1,GOLD,false)
            _sign_tiles(at+Vector3(-side*0.76,0.4,0.8),Basis(Vector3.UP,-side*PI*0.5),SIGNS[1],0.1,GOLD,false)
            # A stone shark sleeps on the lid.
            _statue(at+Vector3(0,1.41,0.25),Basis.IDENTITY,2.6,Color("#bdb391"),false)
            for corner: Vector2 in [Vector2(-0.74,-1.64),Vector2(0.74,-1.64),Vector2(-0.74,1.64),Vector2(0.74,1.64)]:
                _box(at+Vector3(corner.x,1.38,corner.y),Vector3(0.2,0.3,0.2),GOLD.darkened(0.1))
        _chest(Vector3(side*(c-1.1),0.4,0.0),-side*PI*0.5)
        for n in 9:
            var heap := Vector3(side*(c-_rng.randf_range(0.7,2.6)),0.4,_rng.randf_range(-0.6,0.6)+[-5.0,0.0,5.0][n%3])
            var size := _rng.randf_range(0.35,0.8)
            if n%3 == 1:
                heap.x = side*(c-_rng.randf_range(1.9,2.8))
            _add("blob",false,Transform3D(Basis.IDENTITY.scaled(Vector3(size,size*0.55,size)),heap+Vector3(0,size*0.2,0)),_shade(GOLD,0.12))
            _box(heap+Vector3(_rng.randf_range(-0.3,0.3),size*0.5,_rng.randf_range(-0.3,0.3)),Vector3(0.16,0.05,0.16),GOLD_LIT,Basis(Vector3.UP,_rng.randf()*TAU),true)
            # A stack of coins beside it.
            _add("drum",false,Transform3D(Basis.IDENTITY.scaled(Vector3(0.18,0.22,0.18)),heap+Vector3(0.5,0.11,0.3)),GOLD.lightened(0.1))
        for z: float in [-5.2,5.2]:
            _jar(Vector3(side*(c-0.8),0.4,z*0.86),1.15,_shade(Color("#8c5a3c"),0.08))
            _jar(Vector3(side*(c-1.9),0.4,z*0.98),0.8,_shade(Color("#70573f"),0.08))
            _torch(Vector3(side*(c-0.16),3.9,z),false,-side)
        _relief(side)
        for end: float in [-1.0,1.0]:
            _torch(Vector3(side*(t+0.95),0.0,end*(c-1.5)),true)
            # A guardian pillar with a shark's head by the passage.
            var post := Vector3(side*5.75,0,end*(c-0.62))
            _solid(post+Vector3(0,1.3,0),Vector3(1.05,2.6,1.0),INSIDE.lightened(0.06))
            _box(post+Vector3(0,0.2,0),Vector3(1.3,0.4,1.2),INSIDE_DARK)
            _box(post+Vector3(0,2.66,0),Vector3(1.3,0.14,1.2),GOLD.darkened(0.3))
            _bust(post+Vector3(0,2.0,-end*0.5),Basis(Vector3.UP,PI if end > 0.0 else 0.0),2.7,INSIDE.lightened(0.24))
    _lamp(Vector3(0,5.6,0),19.0,2.3)
    _b.group = "Temple"

## The megalodon on the tomb wall: the same animal that lies in the dig.
func _relief(side: float) -> void:
    var cell := 0.36
    var wall := side*(L.CHAMBER_HALF-0.1)
    for row in RELIEF.size():
        var line := RELIEF[row]
        for col in line.length():
            if line[col] != "#":
                continue
            var z := (col-line.length()*0.5+0.5)*cell*side
            var y := 6.6-row*cell
            _box(Vector3(wall,y,z),Vector3(0.14,cell*0.94,cell*0.94),BONE_DARK.lerp(GOLD,0.35))
    _box(Vector3(side*(L.CHAMBER_HALF-0.06),4.95,0),Vector3(0.06,4.5,10.9),INSIDE_DARK)
    # The eye and a row of teeth.
    _box(Vector3(side*(L.CHAMBER_HALF-0.2),6.6-4.6*cell,-side*10.3*cell),Vector3(0.08,0.2,0.2),GOLD_LIT,Basis.IDENTITY,true)

func _sign_tiles(at: Vector3, face: Basis, rows: Array, cell: float, tint: Color, bright: bool) -> void:
    for row in rows.size():
        var line: String = rows[row]
        for col in line.length():
            if line[col] != "#":
                continue
            var local := Vector3((col-2)*cell,(2-row)*cell,0.0)
            _add("box",bright,Transform3D(face.scaled_local(Vector3(cell*0.9,cell*0.9,0.05)),at+face*local),tint)

## Two rows of signs between the north plate and the door. They light up one after another.
func _glyph_band() -> void:
    var tiles: Array = []
    for i in GLYPH_Z.size():
        for side: float in [-1.0,1.0]:
            var face := Basis(Vector3.UP,-side*PI*0.5)
            var at := Vector3(side*(L.TUNNEL_HALF-0.19),2.2,GLYPH_Z[i])
            var rows: Array = SIGNS[(i+int(side+1.0))%SIGNS.size()]
            for row in rows.size():
                var line: String = rows[row]
                for col in line.length():
                    if line[col] != "#":
                        continue
                    var local := Vector3((col-2)*0.17,(2-row)*0.17,0.0)
                    tiles.append([Transform3D(face.scaled_local(Vector3(0.15,0.15,0.04)),at+face*local),float(i)/(GLYPH_Z.size()-1)])
    # The frame of the door joins the last sign.
    for side: float in [-1.0,1.0]:
        for n in 8:
            tiles.append([Transform3D(Basis.IDENTITY.scaled(Vector3(0.05,0.3,0.3)),Vector3(side*(L.TUNNEL_HALF-0.19),0.7+n*0.62,L.DOOR_Z+0.95)),1.0])
    _glyphs = MultiMesh.new()
    _glyphs.transform_format = MultiMesh.TRANSFORM_3D
    _glyphs.use_colors = true
    _glyphs.mesh = BoxMesh.new()
    _glyphs.instance_count = tiles.size()
    _glyph_rank.resize(tiles.size())
    for i in tiles.size():
        _glyphs.set_instance_transform(i,tiles[i][0])
        _glyphs.set_instance_color(i,GOLD_DIM)
        _glyph_rank[i] = tiles[i][1]
    var node := MultiMeshInstance3D.new()
    node.name = "Glyphs"
    node.multimesh = _glyphs
    node.material_override = _b.bright_skin
    add_child(node)

func _torch(p: Vector3, standing: bool, out := 0.0) -> void:
    var bowl := p
    if standing:
        _add("drum",false,Transform3D(Basis.IDENTITY.scaled(Vector3(0.2,1.4,0.2)),p+Vector3(0,0.7,0)),INSIDE_DARK)
        _box(p+Vector3(0,0.1,0),Vector3(0.6,0.2,0.6),INSIDE_DARK)
        _box(p+Vector3(0,0.26,0),Vector3(0.4,0.12,0.4),INSIDE_DARK.lightened(0.1))
        _add("cone",false,Transform3D(Basis(Vector3.RIGHT,PI).scaled_local(Vector3(0.62,0.34,0.62)),p+Vector3(0,1.42,0)),Color("#2a2620"))
        bowl = p+Vector3(0,1.6,0)
    else:
        bowl = p+Vector3(out*0.32,0,0)
        _box(p+Vector3(out*0.16,-0.12,0),Vector3(0.36,0.08,0.1),Color("#2a2620"))
    _add("drum",false,Transform3D(Basis.IDENTITY.scaled(Vector3(0.42,0.3,0.42)),bowl),Color("#2a2620"))
    var fire := MeshInstance3D.new()
    var cone := CylinderMesh.new()
    cone.top_radius = 0.0
    cone.bottom_radius = 0.17
    cone.height = 0.62
    cone.radial_segments = 6
    cone.rings = 1
    fire.mesh = cone
    fire.material_override = _flame
    fire.position = bowl+Vector3(0,0.38,0)
    fire.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
    fire.name = "Flame"
    add_child(fire,true)
    _add("spike",true,Transform3D(Basis.IDENTITY.scaled(Vector3(0.2,0.6,0.2)),bowl+Vector3(0,0.3,0)),Color("#fff1a8"))

func _lamp(p: Vector3, reach: float, energy: float) -> void:
    var light := OmniLight3D.new()
    light.position = p
    light.light_color = Color("#ffb060")
    light.light_energy = energy
    light.omni_range = reach
    light.omni_attenuation = 1.1
    light.shadow_enabled = false
    light.set_meta("energy",energy)
    add_child(light)
    lights.append(light)

func _door() -> void:
    door = AnimatableBody3D.new()
    door.name = "StoneDoor"
    door.sync_to_physics = false
    door.position = Vector3(0,L.TUNNEL_HEIGHT*0.5,L.DOOR_Z)
    var shape := CollisionShape3D.new()
    var volume := BoxShape3D.new()
    volume.size = Vector3(L.TUNNEL_HALF*2.0,L.TUNNEL_HEIGHT,L.DOOR_THICK)
    shape.shape = volume
    door.add_child(shape)
    add_child(door)
    var slab := MeshInstance3D.new()
    var block := BoxMesh.new()
    block.size = volume.size
    slab.mesh = block
    var skin := StandardMaterial3D.new()
    skin.albedo_color = Color("#7d7660")
    skin.roughness = 0.96
    slab.material_override = skin
    door.add_child(slab)
    # Both faces carry a ring of teeth: the mouth of the great shark.
    var gold := StandardMaterial3D.new()
    gold.albedo_color = GOLD
    gold.roughness = 0.55
    gold.metallic = 0.6
    for face: float in [-1.0,1.0]:
        for n in 16:
            var a := n*TAU/16.0
            var tooth := MeshInstance3D.new()
            var cone := CylinderMesh.new()
            cone.top_radius = 0.0
            cone.bottom_radius = 0.2
            cone.height = 0.62
            cone.radial_segments = 4
            cone.rings = 1
            tooth.mesh = cone
            tooth.material_override = gold
            tooth.position = Vector3(cos(a)*1.75,sin(a)*1.75+0.1,face*(L.DOOR_THICK*0.5+0.03))
            tooth.basis = Basis(Vector3.BACK,a+PI*0.5).scaled_local(Vector3(1.0,1.0,0.25))
            door.add_child(tooth)
        for band: float in [-2.55,2.75]:
            var bar := MeshInstance3D.new()
            var strip := BoxMesh.new()
            strip.size = Vector3(L.TUNNEL_HALF*2.0-0.5,0.22,0.06)
            bar.mesh = strip
            bar.material_override = gold
            bar.position = Vector3(0,band,face*(L.DOOR_THICK*0.5+0.02))
            door.add_child(bar)
    # The frame the slab runs in.
    # The tomb-side jamb stands proud of the tomb wall: the wall skin and the skirting of the passage
    # end inside it, so no two faces share the plane of the wall.
    var jamb := L.CHAMBER_HALF-0.14
    for side: float in [-1.0,1.0]:
        _box(Vector3(side*(L.TUNNEL_HALF-0.2),L.TUNNEL_HEIGHT*0.5,(jamb+L.DOOR_Z-0.5)*0.5),Vector3(0.4,L.TUNNEL_HEIGHT,L.DOOR_Z-0.5-jamb),INSIDE.lightened(0.1))
        _box(Vector3(side*(L.TUNNEL_HALF-0.2),L.TUNNEL_HEIGHT*0.5,L.DOOR_Z+0.75),Vector3(0.4,L.TUNNEL_HEIGHT,0.5),INSIDE.lightened(0.1))
    # Two counterweights on chains: they sink while the slab rises.
    var rock := StandardMaterial3D.new()
    rock.albedo_color = Color("#6f6855")
    rock.roughness = 0.96
    var iron := StandardMaterial3D.new()
    iron.albedo_color = Color("#2a2824")
    iron.roughness = 0.7
    for side: float in [-1.0,1.0]:
        var weight := MeshInstance3D.new()
        var lump := BoxMesh.new()
        lump.size = Vector3(0.62,1.0,0.62)
        weight.mesh = lump
        weight.material_override = rock
        weight.name = "Weight"
        weight.position = Vector3(side*(L.TUNNEL_HALF-0.42),WEIGHT_HIGH,L.DOOR_Z+1.45)
        add_child(weight,true)
        var band := MeshInstance3D.new()
        var hoop := BoxMesh.new()
        hoop.size = Vector3(0.68,0.14,0.68)
        band.mesh = hoop
        band.material_override = gold
        weight.add_child(band)
        _weights.append(weight)
        var chain := MeshInstance3D.new()
        var link := BoxMesh.new()
        link.size = Vector3(0.07,1.0,0.07)
        chain.mesh = link
        chain.material_override = iron
        chain.name = "Chain"
        add_child(chain,true)
        _chains.append(chain)
        _add("drum",false,Transform3D(Basis(Vector3.BACK,PI*0.5).scaled_local(Vector3(0.5,0.3,0.5)),Vector3(side*(L.TUNNEL_HALF-0.42),L.TUNNEL_HEIGHT-0.35,L.DOOR_Z+1.45)),Color("#2a2824"))
    _hang_weights()
    _sound = AudioStreamPlayer3D.new()
    _sound.name = "StoneGrind"
    _sound.stream = GRIND
    _sound.unit_size = 14.0
    _sound.max_distance = 70.0
    _sound.volume_db = 3.0
    _sound.position = Vector3(0,2.5,L.DOOR_Z)
    add_child(_sound)
    _dust = CPUParticles3D.new()
    _dust.name = "DoorDust"
    _dust.position = Vector3(0,0.15,L.DOOR_Z)
    _dust.emitting = false
    _dust.one_shot = true
    _dust.amount = 26
    _dust.lifetime = 1.5
    _dust.explosiveness = 0.9
    _dust.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
    _dust.emission_box_extents = Vector3(L.TUNNEL_HALF-0.3,0.1,0.5)
    _dust.direction = Vector3.UP
    _dust.spread = 70.0
    _dust.initial_velocity_min = 0.4
    _dust.initial_velocity_max = 1.5
    _dust.gravity = Vector3(0,-0.5,0)
    _dust.scale_amount_min = 0.7
    _dust.scale_amount_max = 1.5
    var puff := QuadMesh.new()
    puff.size = Vector2(0.9,0.9)
    var haze := StandardMaterial3D.new()
    haze.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
    haze.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
    haze.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES # these puffs do not turn: one shader with the smoke of the train
    # Without this the sprite loses the particle scale and unborn particles show at full size.
    haze.billboard_keep_scale = true
    haze.vertex_color_use_as_albedo = true
    var soft := GradientTexture2D.new()
    soft.fill = GradientTexture2D.FILL_RADIAL
    soft.fill_from = Vector2(0.5,0.5)
    soft.fill_to = Vector2(0.5,0.0)
    soft.width = 32
    soft.height = 32
    var fade := Gradient.new()
    fade.colors = PackedColorArray([Color(1,1,1,0.6),Color(1,1,1,0.0)])
    soft.gradient = fade
    haze.albedo_texture = soft
    puff.material = haze
    _dust.mesh = puff
    var life := Gradient.new()
    life.colors = PackedColorArray([Color(0.72,0.66,0.52,0.0),Color(0.72,0.66,0.52,0.75),Color(0.72,0.66,0.52,0.0)])
    life.offsets = PackedFloat32Array([0.0,0.15,1.0])
    _dust.color_ramp = life
    add_child(_dust)

## A flat place to land on, 15.8 m across: fires on corner piers, low walls round it, the stairways on
## the east and the west. At the south edge an altar carries a gold shark under a sun of teeth.
func _top() -> void:
    var h := L.tier_half(L.TIERS-1)
    var y := L.top_y()
    var wide := L.STAIR_HALF
    var pad := StaticBody3D.new()
    pad.name = "TopPad"
    pad.add_to_group("Road")
    add_child(pad)
    _b.collider(Vector3(0,y-0.23,0),Vector3(h*2.0,0.5,h*2.0),Basis.IDENTITY,pad)
    _paving(h,y)
    # Joints of the slabs: pale, and drawn only from near by.
    _b.group = "Fine"
    var joint := STONE.lightened(0.14).darkened(0.2)
    for n in 3:
        var at := (n-1)*h*0.5
        for part: float in ([-1.0,1.0] if n == 1 else [0.0]):
            var long := h*2.0 if n != 1 else h-2.9
            var mid := part*(2.9+long*0.5) if n == 1 else 0.0
            _box(Vector3(at,y+0.01,mid),Vector3(0.08,0.024,long),joint)
            _box(Vector3(mid,y+0.01,at),Vector3(long,0.024,0.08),joint)
    for x: float in [-1.0,1.0]:
        for z: float in [-1.0,1.0]:
            var pier := Vector3(x*(h-0.6),y,z*(h-0.6))
            _b.group = "Temple"
            _solid(pier+Vector3(0,0.5,0),Vector3(1.1,1.0,1.1),STONE_DARK)
            _b.group = "Carving"
            _box(pier+Vector3(0,1.07,0),Vector3(1.3,0.14,1.3),STONE.lightened(0.1))
            _torch(pier+Vector3(0,1.14,0),true)
        # Low walls: the whole north and south edges, and the east and west ones beside the stairways.
        _b.group = "Temple"
        _solid(Vector3(0,y+0.35,x*(h-0.25)),Vector3((h-1.15)*2.0,0.7,0.5),STONE)
        for half: float in [-1.0,1.0]:
            var from := wide+0.8
            var to := h-1.15
            _solid(Vector3(x*(h-0.25),y+0.35,half*(from+to)*0.5),Vector3(0.5,0.7,to-from),STONE)
        _b.group = "Carving"
        for n in 9:
            _box(Vector3((n-4)*1.45,y+0.85,x*(h-0.25)),Vector3(0.75,0.3,0.5),STONE.lightened(0.05))
    _b.group = "Temple"
    var altar := Vector3(0,y,-(h-2.1))
    _solid(altar+Vector3(0,0.475,0),Vector3(3.0,0.95,1.3),STONE_DARK)
    _box(altar+Vector3(0,0.1,0),Vector3(3.4,0.2,1.7),STONE)
    _box(altar+Vector3(0,0.99,0),Vector3(3.3,0.12,1.5),GOLD.darkened(0.15))
    _box(altar+Vector3(0.25,1.15,0),Vector3(1.0,0.2,0.42),GOLD.darkened(0.25))
    _b.group = "Trim"
    for n in 3:
        _sign_tiles(altar+Vector3((n-1)*0.95,0.56,0.67),Basis.IDENTITY,SIGNS[[1,2,3][n]],0.11,GOLD,false)
    # The carved stone: a sun of teeth round a gold ring.
    _b.group = "Temple"
    var back := altar+Vector3(0,0,-0.95)
    _solid(back+Vector3(0,1.6,0),Vector3(3.8,3.2,0.45),STONE)
    _box(back+Vector3(0,3.45,0),Vector3(2.6,0.5,0.45),STONE.lightened(0.06))
    _box(back+Vector3(0,3.95,0),Vector3(1.3,0.5,0.45),STONE.lightened(0.1))
    _b.put("ring",back+Vector3(0,2.6,0.24),Vector3(2.3,0.5,2.3),GOLD,Basis(Vector3.RIGHT,PI*0.5))
    for n in 12:
        var a := n*TAU/12.0
        _b.put("spike",back+Vector3(cos(a)*1.38,2.6+sin(a)*1.38,0.25),Vector3(0.3,0.5,0.12),GOLD,Basis(Vector3.BACK,a-PI*0.5))
    # The gold shark shows its side to the one who lands.
    var idol := MeshInstance3D.new()
    idol.name = "GoldShark"
    idol.mesh = Shark.statue()
    var gold := StandardMaterial3D.new()
    gold.albedo_color = GOLD.lightened(0.1)
    gold.vertex_color_use_as_albedo = true
    gold.metallic = 0.85
    gold.roughness = 0.32
    idol.material_override = gold
    idol.scale = Vector3.ONE*2.8
    idol.rotation.y = PI*0.5
    idol.position = altar+Vector3(0.25,1.25+0.07*2.8,0)
    add_child(idol)
    for side: float in [-1.0,1.0]:
        _b.put("ball",idol.position+idol.basis*Shark.eye(side),Vector3.ONE*0.07,Color("#16241d"))

## The paving of the top is one flat mesh with the gold rings painted into it. Nothing lies on it,
## so nothing can flicker from the air, however far the van flies.
func _paving(h: float, y: float) -> void:
    var st := SurfaceTool.new()
    st.begin(Mesh.PRIMITIVE_TRIANGLES)
    var stone := STONE.lightened(0.14)
    var rings: Array = [[0.5,GOLD.darkened(0.08)],[2.1,stone.darkened(0.06)],[2.65,GOLD.darkened(0.08)]]
    var steps := 48
    var edge := func(k: int) -> Vector3:
        var a := TAU*k/steps
        return Vector3(cos(a),0,sin(a))/maxf(absf(cos(a)),absf(sin(a)))*h
    for k in steps:
        var a := Vector3(cos(TAU*k/steps),0,sin(TAU*k/steps))
        var b := Vector3(cos(TAU*(k+1)/steps),0,sin(TAU*(k+1)/steps))
        var from := 0.0
        for n in rings.size()+1:
            var last := n == rings.size()
            var tint: Color = stone if last else rings[n][1]
            var qa: Vector3 = edge.call(k) if last else a*float(rings[n][0])
            var qb: Vector3 = edge.call(k+1) if last else b*float(rings[n][0])
            for point: Vector3 in [a*from,qa,qb,a*from,qb,b*from]:
                st.set_color(tint)
                st.set_normal(Vector3.UP)
                st.add_vertex(point)
            if not last:
                from = rings[n][0]
    # A skirt joins the paving to the block below; it is seen where a wall stone is lost.
    for n in 4:
        var turn := _face(n)
        var out := turn*Vector3.BACK
        var a := turn*Vector3(-h,0,h)
        var b := turn*Vector3(h,0,h)
        var low := Vector3(0,-0.5,0)
        for point: Vector3 in [a,b,b+low,a,b+low,a+low,a,b+low,b,a,a+low,b+low]:
            st.set_color(stone.darkened(0.1))
            st.set_normal(out)
            st.add_vertex(point)
    var top := MeshInstance3D.new()
    top.name = "TopPaving"
    top.mesh = st.commit()
    top.material_override = _b.matte_skin
    top.position = Vector3(0,y,0)
    add_child(top)

## A board at the fork on the ring road, read from the road.
func _way_sign(course: Node3D) -> void:
    var at := Vector2(102.0,-292.5)
    var ground: float = course.sample(at.x,at.y)
    var base := Vector3(at.x,ground,at.y)-position
    for side: float in [-1.0,1.0]:
        _box(base+Vector3(side*1.7,1.0,0),Vector3(0.16,2.0,0.16),WOOD)
    _box(base+Vector3(0,1.75,0),Vector3(4.2,0.9,0.12),Color("#514035"))
    var words := Label3D.new()
    words.text = "ЗАТЕРЯННЫЙ ХРАМ"
    words.font_size = 56
    words.pixel_size = 0.0058
    words.outline_size = 4
    words.modulate = Color("#fff6d2")
    words.position = base+Vector3(0,1.75,0.07)
    add_child(words)

# ---------------------------------------------------------------------------- life

func _hang_weights() -> void:
    var y := lerpf(WEIGHT_HIGH,WEIGHT_LOW,door_open)
    var top := L.TUNNEL_HEIGHT-0.35
    for i in _weights.size():
        _weights[i].position.y = y
        _chains[i].position = Vector3(_weights[i].position.x,(y+0.5+top)*0.5,_weights[i].position.z)
        _chains[i].scale.y = top-y-0.5

func _wheel_on(plate_z: float) -> bool:
    if not is_instance_valid(car):
        return false
    var wheels: Array = car.get("wheel_array") if car.get("wheel_array") != null else []
    for wheel: Node3D in wheels:
        var p := wheel.global_position-global_position
        if absf(p.x) < L.PLATE_SIZE.x*0.5 and absf(p.z-plate_z) < L.PLATE_SIZE.y*0.5 and p.y > -0.5 and p.y < 1.4:
            return true
    return false

## Something stands in the doorway: a van or a trailer.
func _doorway_taken() -> bool:
    var query := PhysicsShapeQueryParameters3D.new()
    var box := BoxShape3D.new()
    box.size = Vector3(L.TUNNEL_HALF*2.0-0.2,L.TUNNEL_HEIGHT-0.6,L.DOOR_THICK+1.6)
    query.shape = box
    query.transform = Transform3D(Basis.IDENTITY,global_position+Vector3(0,L.TUNNEL_HEIGHT*0.5,L.DOOR_Z))
    query.collision_mask = 2|4
    return not get_world_3d().direct_space_state.intersect_shape(query,1).is_empty()

## The sharks of the dig turn their heads to a van that comes near, and go back to work when it has gone.
func _process(dt: float) -> void:
    var ease := 1.0-exp(-dt*3.5)
    for i in _diggers.size():
        var digger := _diggers[i]
        var yaw := _digger_rest[i]
        # The one on the scaffold brushes the skull.
        var pitch := 0.07*sin(_clock*5.0) if i == 1 else 0.0
        if is_instance_valid(car):
            var to := car.global_position+Vector3(0,0.4,0)-digger.global_position
            if to.length() < WATCH_REACH:
                yaw = atan2(-to.x,-to.z)
                pitch = clampf(atan2(to.y,Vector2(to.x,to.z).length()),-0.6,0.5)
        digger.rotation.y = lerp_angle(digger.rotation.y,yaw,ease)
        digger.rotation.x = lerp_angle(digger.rotation.x,pitch,ease)

func _physics_process(dt: float) -> void:
    _clock += dt
    var was := door_target
    plate_down[0] = _wheel_on(L.PLATE_NORTH_Z)
    plate_down[1] = _wheel_on(L.PLATE_TOMB_Z)
    var here := false
    if is_instance_valid(car):
        var p := car.global_position-global_position
        here = L.HOLD.has_point(Vector2(p.x,p.z)) and p.y < L.CHAMBER_HEIGHT
    if plate_down[0] or plate_down[1]:
        if door_target < 1.0:
            _wave_from_tomb = plate_down[1] and not plate_down[0]
        door_target = 1.0
        _linger = LINGER
    elif door_target > 0.0 and not here:
        _linger -= dt
        if _linger <= 0.0 and not _doorway_taken():
            door_target = 0.0
    if door_target < 1.0 and door_open > 0.02 and door_open < 0.98 and _doorway_taken():
        door_target = 1.0       # never come down on a vehicle
    if door_target != was:
        if door_target > was:
            openings += 1
        _sound.play(L.DOOR_TIME*(1.0-absf(door_target-door_open)))
    var before := door_open
    door_open = move_toward(door_open,door_target,dt/L.DOOR_TIME)
    if before != door_open:
        door.position.y = L.TUNNEL_HEIGHT*0.5+DOOR_LIFT*door_open
        _hang_weights()
        if door_open == 0.0:
            _dust.restart()
    for i in _plates.size():
        _plates[i].position.y = move_toward(_plates[i].position.y,-0.045 if plate_down[i] else 0.0,dt*0.5)
    # Signs: a wave of light runs from the pressed plate to the door, and fades when the door shuts.
    var lit := 1.0 if door_target > 0.0 else 0.0
    if _wave != lit:
        _wave = move_toward(_wave,lit,dt/(GLYPH_WAVE if lit > 0.0 else 1.4))
        for i in _glyph_rank.size():
            var rank := 1.0-_glyph_rank[i] if _wave_from_tomb else _glyph_rank[i]
            var glow := smoothstep(rank*0.8,rank*0.8+0.2,_wave)
            _glyphs.set_instance_color(i,GOLD_DIM.lerp(GOLD_LIT,glow))
    var flicker := 0.86+0.09*sin(_clock*11.0)+0.05*sin(_clock*23.7+1.3)
    _flame.albedo_color = Color("#ff9a3c").lerp(Color("#ffc65a"),0.5+0.5*sin(_clock*17.0))
    for light in lights:
        light.light_energy = float(light.get_meta("energy"))*flicker
