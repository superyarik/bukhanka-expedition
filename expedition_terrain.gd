extends Node3D
const TowYardLayout = preload("res://trailer_layout.gd")
const TowYard = preload("res://trailer_yard.gd")
const DriftLayout = preload("res://drift_layout.gd")
const HangarLayout = preload("res://mountain_hangar_layout.gd")
const HangarSite = preload("res://mountain_hangar.gd")
const TempleLayout = preload("res://lost_temple_layout.gd")
const LostTemple = preload("res://lost_temple.gd")
const SummitLayout = preload("res://summit_layout.gd")
const Summit = preload("res://summit.gd")
const DriftPad = preload("res://drift_pad.gd")
const Layout = preload("res://exploration_layout.gd")
const Destinations = preload("res://exploration_destinations.gd")
const MudWash = preload("res://mud_wash.gd")
const WashLayout = preload("res://mud_wash_layout.gd")
const ClayClimb = preload("res://clay_climb.gd")
const CardboardTown = preload("res://cardboard_town.gd")
const StartRampLayout = preload("res://start_ramp_layout.gd")
const StartRamp = preload("res://start_ramp.gd")
const Forest = preload("res://forest_visuals.gd")
const OldTrees = preload("res://forest_old.gd")
const Undergrowth = preload("res://undergrowth.gd")
const Fords = preload("res://ford_visuals.gd")
## Continuous driving course. Coordinates are local to an origin-aligned course.
## Ground includes matching visual and wheel-ray geometry; water is a visual ford.
const STAGES := [
    {"name":"Лесной кордон","short":"Кордон","x":0.0,"z":0.0,"check_z":65.0},
    {"name":"Глинистая колея","short":"Колея","x":-4.0,"z":72.0,"check_z":137.0},
    {"name":"Диагональные бугры","short":"Бугры","x":9.0,"z":145.0,"check_z":203.0},
    {"name":"Брод у мельницы","short":"Брод","x":-4.0,"z":211.0,"check_z":266.0},
    {"name":"Подъём к вышке","short":"Подъём","x":4.0,"z":274.0,"check_z":380.0},
]
const FINISH_Z: float = 380.0
const WORLD_BOUNDS := Rect2(-720.0,-550.0,1440.0,1400.0)
const POIS := [
    {"name":"Лесной кордон","x":0.0,"z":0.0},
    {"name":"Мельница","x":7.0,"z":235.0},
    {"name":"Смотровая вышка","x":12.6,"z":378.0},
    {"name":"Западный хутор","x":-350.0,"z":72.0},
    {"name":"Лесной склад","x":136.0,"z":565.0},
    {"name":"Каменистый холм","x":425.0,"z":302.0},
    {"name":"Южный пруд","x":-92.0,"z":-308.0},
]
const LOOP_CENTER := Vector2(0.0,143.0)
const LOOP_RADII := Vector2(360.0,445.0)
const POND := Vector2(-125.0,-341.0) # the water of the southern pond: its middle, its half axes, its top
const POND_HALF := Vector2(52.0,28.0) # all of its edge lies in the ground, the shore is at about 0.8 of this
const POND_LEVEL := -0.735
const STREAM := Vector2i(-34,72) # the mill stream has water between these x, beyond them its bed lies higher
const STREAM_HALF := 5.5 # half the width of its strip: both edges lie in the banks, the shore is at 3 to 5 m
const SPURS := [
    [Vector2(-355,71),Vector2(-235,48),Vector2(-143,17),Vector2(-75,5),Vector2(0,0)],
    [Vector2(15,376),Vector2(95,421),Vector2(169,497),Vector2(148,536),Vector2(136,565)],
    [Vector2(441,303),Vector2(401,301),Vector2(339,291),Vector2(235,286),Vector2(156,270),Vector2(90,263),Vector2(1,269)],
    [Vector2(-92,-308),Vector2(-49,-247),Vector2(-23,-159),Vector2(0,-29),Vector2(0,0)],
]
const OUTSIDE_COLS: int=56
const CORE_LAST: int=54
const ALL_COLS: int=166
const HANGAR_PARTS: int=8
const UNDER_ROCK := Color("#5f6f4b")

const HALF_WIDTH: float = 2.85
const Z_KEYS := [-28.0,0.0,26.0,48.0,72.0,100.0,122.0,145.0,166.0,188.0,211.0,234.0,252.0,274.0,292.0,318.0,342.0,362.0,380.0,417.0]
const X_KEYS := [0.0,0.0,1.0,3.8,-4.0,-9.0,-2.0,9.0,13.2,6.8,-4.0,-6.8,-5.0,4.0,12.0,18.0,13.0,4.5,2.4,2.4]
const SHOULDER := [3.1,3.65,4.4,5.5,7.0,8.8,11.0,14.0,18.0,23.0,29.0,36.0,44.0,54.0,67.0,87.0]
const CHUNKS := [-28,24,72,114,145,176,211,247,274,310,350,380,417]

var _prop: Dictionary = {}
var _entries: Dictionary = {}
## Where every tree trunk and stone stands; headless runs cannot read it back from the MultiMeshes.
var scatter_spots := PackedVector2Array()
## Of graphics_profile.gd; lab.gd sets it before the course enters the tree. Empty: the trees of a phone.
var profile: Dictionary = {}
var _forest: Forest
var _undergrowth: Undergrowth # none with --gfx-disable=forest
var fords: Fords # the look of the water; none with --gfx-disable=water
var summit: Summit
var _ground_mat: StandardMaterial3D
var _rng := RandomNumberGenerator.new()

static func center_x(z: float) -> float:
    if z <= Z_KEYS[0]: return X_KEYS[0]
    for i: int in range(Z_KEYS.size()-1):
        if z <= Z_KEYS[i+1]:
            var j: int = i+1
            var p: int = maxi(0,i-1)
            var k: int = mini(j+1,Z_KEYS.size()-1)
            var step: float = Z_KEYS[j]-Z_KEYS[i]
            var t: float = (z-Z_KEYS[i])/step
            var m0: float = (X_KEYS[j]-X_KEYS[p])/(Z_KEYS[j]-Z_KEYS[p])
            var m1: float = (X_KEYS[k]-X_KEYS[i])/(Z_KEYS[k]-Z_KEYS[i])
            var h0: float = t*t*(3.0-2.0*t)
            return lerpf(X_KEYS[i], X_KEYS[j], h0) + step*(m0*t*(t-1.0)*(t-1.0) + m1*t*t*(t-1.0))
    return X_KEYS[-1]

static func point_at(z: float) -> Vector3:
    var x: float = center_x(z)
    return Vector3(x,sample(x,z),z)

## Vehicle forward is -Z in the body frame.
static func yaw_at(z: float) -> float:
    return atan2(center_x(z-0.15)-center_x(z+0.15),-0.3)

static func _band(z: float, start: float, full: float, end_full: float, end: float) -> float:
    return smoothstep(start,full,z)*(1.0-smoothstep(end_full,end,z))

static func _hill(z: float) -> float:
    # Rounded approach and crest; peak grade <= 22.5%.
    var a: float = clampf((z-290.0)/63.0,0.0,1.0)
    return 9.0 * a*a*(3.0-2.0*a)

static func _stream_z(x: float) -> float:
    return 239.0 + 1.65*sin((x+5.0)*0.073)+0.027*(x+5.0)

static func map_paths() -> Array[PackedVector2Array]:
    var out: Array[PackedVector2Array]=[]
    var loop := PackedVector2Array()
    for i: int in range(129):
        var a: float=TAU*float(i)/128.0
        loop.append(LOOP_CENTER+LOOP_RADII*Vector2(cos(a),sin(a)))
    out.append(loop)
    for spur: Array in SPURS:
        out.append(PackedVector2Array(spur))
    var route := PackedVector2Array()
    for i: int in range(96):
        var z: float=i*4.0
        route.append(Vector2(center_x(z),z))
    out.append(route)
    out.append_array(Layout.paths())
    return out

static func _outer_distance(x: float,z: float) -> float:
    return maxf(absf(x-center_x(z))-87.0,maxf(-28.0-z,z-417.0))

static func _road_distance(p: Vector2) -> float:
    var ratio: Vector2=(p-LOOP_CENTER)/LOOP_RADII
    var best: float=absf(ratio.length()-1.0)*392.0
    for spur: Array in SPURS:
        for i: int in range(spur.size()-1):
            var a: Vector2=spur[i]
            var b: Vector2=spur[i+1]
            var v: Vector2=b-a
            var t: float=clampf((p-a).dot(v)/v.length_squared(),0.0,1.0)
            best=minf(best,p.distance_to(a+v*t))
    return best

## The one height of the world: the land, and on it the big rock over the mountain hangar.
static func sample(x: float,z: float) -> float:
    if x<SummitLayout.BOUNDS.position.x: return land(x,z) # so are nearly all of the 260,000 calls at the start
    return SummitLayout.height(x,z,land(x,z))

## The same under something at `p`, which may fly over the hall of the hangar.
static func sample_under(p: Vector3) -> float:
    return SummitLayout.height(p.x,p.z,land(p.x,p.z),p.y>SummitLayout.FLOOR+SummitLayout.HALL_HEIGHT+3.0)

## The height without the rock: of the ground that is drawn under it too.
static func land(x: float,z: float) -> float:
    var d: float = _outer_distance(x,z)
    var inner: float = _sample_inner(x,z)
    if d<=0.005:
        return inner
    var p := Vector2(x,z)
    var base: float = 9.0*sin((x+180.0)*0.0045) - 6.0*cos((z+120.0)*0.007)
    base += 7.0*cos(z*0.0084+x*0.0052) + 10.0*sin(x*0.0055-z*0.0039)
    base += 22.0*exp(-pow((x-470.0)/161.0,2.0)-pow((z-325.0)/163.0,2.0))
    base += 12.0*exp(-pow((x+485.0)/244.0,2.0)-pow((z-490.0)/193.0,2.0))
    var road: float = smoothstep(2.5,9.5,_road_distance(p))
    base += road * (0.50*sin(x*0.129+z*0.108)+0.62*cos(x*0.048-z*0.103)+1.85*cos(z*0.031+x*0.043))
    # A shallow basin on the south spur; keep the approach dry.
    var pond: float = pow((x+126.0)/69.0,2.0)+pow((z+339.0)/43.0,2.0)
    base=lerpf(-1.32+0.075*cos(x*0.13+z*0.12),base,smoothstep(0.08,1.2,pond))
    base=_pond_bank(p,base,road)
    return DriftLayout.height(p,WashLayout.height(p,ClayClimb.height(p,Layout.shape_height(p,lerpf(inner,base,smoothstep(0.0,81.0,d))))))

## The land falls away on two sides of the southern pond: a low grass bank holds the water there. `base` is the
## land as it lies, `road` is 0 on a road and 1 beside it. Only what lies lower than the bank is raised.
## The ground has a column only every 11 m here: a gentle shore and a wide crest, or the shore line has teeth.
static func _pond_bank(p: Vector2,base: float,road: float) -> float:
    var from := p-POND
    var q := (from/POND_HALF).length() # 1 at the edge of the water
    if q<0.3 or q>2.6:
        return base
    var out := from.length()*(1.0-1.0/q) # metres outside that edge
    var bank := POND_LEVEL-1.15+1.7*smoothstep(-16.0,3.0,out)-0.36*maxf(out-9.0,0.0)-2.0*(1.0-road)
    var gap := 0.4-absf(base-bank)
    return maxf(base,bank)+(gap*gap*0.625 if gap>0.0 else 0.0)

static func _sample_inner(x: float,z: float) -> float:
    var off: float = x-center_x(z)
    var d: float = absf(off)
    var height: float = _hill(z)+0.22*sin(z*0.046)+0.09*sin(z*0.12)
    var tire: float = (d - (0.78+0.09*sin(z*0.42)))/0.38
    var clay: float = _band(z,78.0,85.0,126.0,133.0)
    height -= clay*exp(-tire*tire)*(0.145+0.043*sin(z*0.66))
    var bumps: float = _band(z,153.0,159.0,195.0,202.0)
    var diagonal: float = 0.145*sin((z-159.0)*1.22+off*1.35)+0.043*sin(z*1.84-off*1.8)
    height += bumps*diagonal*(1.0-smoothstep(1.05,2.80,d))
    var stream_d: float = absf(z-_stream_z(x))
    var bank: float = smoothstep(2.4,5.8,stream_d)
    height = lerpf(-0.49+0.036*sin(off*1.27+z*2.03)+0.025*cos(z*2.1-off),height,bank)
    var roadside: float = smoothstep(2.6,7.5,d)
    var land: float = 0.43 + 0.64*sin(x*0.138+z*0.118) + 0.45*cos(x*0.31-z*0.162)
    land += smoothstep(8.0,40.0,d) * (1.7 + 1.9*sin(z*0.036+x*0.047))
    land *= 0.21+0.79*bank
    height += roadside*land
    # Beside the road the south bank of the mill stream falls into a hollow below its water: a low swell shuts it.
    if off>1.8 and off<14.0 and z>_stream_z(x) and stream_d<12.0:
        var swell: float = -0.16-0.16*maxf(absf(stream_d-5.7)-0.5,0.0)
        height += smoothstep(1.8,4.0,off)*maxf(swell-height,0.0)
    return height

static func grass_coverage(x: float,z: float) -> float:
    # Same shoulder, water edge, road and seam blend as the rendered palette.
    var point := Vector2(x,z)
    if DriftLayout.PAD.has_point(point) or HangarLayout.footprint(point) or SummitLayout.footprint(point) or TowYardLayout.on_apron(point) or StartRampLayout.footprint(point) or TempleLayout.footprint(point): return 0.0
    if Layout.feature_mask(point)>0.0 and (point.distance_to(Layout.QUARRY)<95.0 or absf(z-Layout.FORD.y)<19.0 and absf(x-Layout.FORD.x)<80.0):
        return 0.0
    var path_mask := smoothstep(4.0,10.0,Layout.route_distance(point))
    var off := absf(x-center_x(z))
    var shoulder := smoothstep(2.3,3.55,off+0.20*sin(z*0.9))
    var stream_d := absf(z-_stream_z(x))
    var inner := shoulder*smoothstep(3.0,5.55,stream_d)
    var outer := _outer_distance(x,z)
    if outer<=0.005:
        return inner*path_mask
    var dist := _road_distance(Vector2(x,z))
    var wide := maxf(smoothstep(0.0,36.0,outer),1.0-smoothstep(4.0,9.0,dist))
    var pond := ((point-POND)/POND_HALF).length_squared()
    return lerpf(inner,smoothstep(4.0,12.0,dist)*smoothstep(0.75,1.35,pond),wide)*path_mask

static func _clay_band(z: float) -> float:
    return _band(z,76.0,87.0,125.0,135.0)

static func _wheel_mark(off: float,z: float) -> float:
    return exp(-pow((off-0.79-0.09*sin(z*0.42))/0.42,2.0))

static func track_tint(x: float,z: float) -> Color:
    return _ground_color(x,z).darkened(0.48).lerp(Color("#4b4130"),0.16)

## For the dust of the wheels (vehicle_fx.gd): the colour of the ground and, in a, how far it is from bare dry
## soil, which alone raises dust. From 1 on it is wet, overgrown or painted green: grass_coverage alone is not
## enough, it knows where plants may stand, and there are none at the pond, the fords and the hangars.
static func dust_ground(x: float,z: float) -> Color:
    var tint := _ground_color(x,z)
    return Color(tint,maxf(maxf(_ground_masks(x,z).x/0.25,grass_coverage(x,z)/0.5),1.0+(tint.g-tint.r)*20.0))

static func _ground_color(x: float,z: float) -> Color:
    var off: float = absf(x-center_x(z))
    var pat: float = 0.48+0.24*sin(z*1.91+x*2.26)+0.11*cos(z*3.13-x*0.87)+0.12*cos(x*0.31-z*0.21)
    var meadow: Color = Color("#405438").lerp(Color("#798346"),clampf(pat*0.95,0.0,1.0))
    var dirt: Color = Color("#635348").lerp(Color("#ad906a"),clampf(pat,0.0,1.0))
    var clay: float = _clay_band(z)
    var wheel: float = _wheel_mark(off,z)
    dirt=dirt.darkened(wheel*(0.16+clay*0.20))
    dirt=dirt.lightened(0.06*_band(z,23.0,31.0,60.0,68.0))
    var gravel: float = _band(z,151.0,161.0,192.0,201.0)
    dirt=dirt.lerp(Color("#887a69").darkened(wheel*0.18),gravel*0.7)
    var uphill: float = _band(z,286.0,292.0,358.0,372.0)
    dirt=dirt.lerp(Color("#987856").darkened(wheel*0.13),uphill*0.52)
    var stream_d: float = absf(z-_stream_z(x))
    var tint: Color = dirt.lerp(meadow,smoothstep(2.3,3.55,off+0.20*sin(z*0.9)))
    tint=tint.lerp(Color("#5a5348").lightened(0.11*pat),0.8*(1.0-smoothstep(2.45,5.4,stream_d)))
    if _outer_distance(x,z)<=0.005:
        return Layout.terrain_tint(Vector2(x,z),tint) if off>3.1 else tint
    var p := Vector2(x,z)
    var large: float = 0.52+0.21*sin(x*0.027+z*0.037)+0.18*cos(z*0.061-x*0.054)
    var grass: Color = Color("#405b43").lerp(Color("#838a55"),clampf(large+(pat-0.5)*0.20,0.0,1.0))
    var road: Color = Color("#82745a").lerp(Color("#b59a76"),clampf(large+(pat-0.5)*0.3,0.0,1.0))
    var dist: float = _road_distance(p)
    var edge: float = smoothstep(4.0,12.0,dist)
    var comp: Color = road.lerp(grass,edge)
    # Force seam color continuity at the original track limits, except near exits.
    var wide: float = maxf(smoothstep(0.0,36.0,_outer_distance(x,z)),1.0-smoothstep(4.0,9.0,dist))
    return SummitLayout.tint(p,DriftLayout.tint(p,WashLayout.tint(p,ClayClimb.tint(p,Layout.terrain_tint(p,tint.lerp(comp,wide))))))


## Masks for the ground material, stored in UV2 of the ground meshes: x wetness, y rock, both 0..1.
## They come from the same places as the colour and are smooth in the world. up is the y of the vertex
## normal: ground steeper than about 30 degrees turns to rock, fully at 44.
## Runs for every ground vertex: each source is skipped by one comparison where it is zero anyway.
static func _ground_masks(x: float,z: float,up := 1.0) -> Vector2:
    var wet := 0.0
    var rock := 1.0-smoothstep(76.0,103.0,Vector2(x,z).distance_to(Layout.QUARRY))
    var slope := 1.0-smoothstep(0.72,0.87,up)
    if slope>0.0:
        # None on the edge of the strips: the normals of the two sides differ there.
        rock=maxf(rock,slope*smoothstep(0.0,3.0,absf(_outer_distance(x,z))))
    if absf(x-WashLayout.MUD.x)<18.0:
        wet=WashLayout.wetness(Vector2(x,z))
    var u := x-ClayClimb.X
    if absf(u)<8.0:
        wet=maxf(wet,ClayClimb.ruts(Vector2(x,z)))
        # The stone shoulder of the climb.
        rock=maxf(rock,smoothstep(4.2,5.1,u)*(1.0-smoothstep(6.7,7.8,u))*_band(z,548.0,552.0,567.0,571.0))
    if z>76.0 and z<135.0:
        wet=maxf(wet,0.8*_clay_band(z)*_wheel_mark(absf(x-center_x(z)),z))
    # The mill stream, up to where the outer ground covers its colour.
    if z>220.0 and z<260.0 and absf(x)<96.0:
        wet=maxf(wet,(1.0-smoothstep(2.45,5.4,absf(z-_stream_z(x))))*(1.0-smoothstep(78.0,96.0,absf(x))))
    var ford := absf(x-Layout.FORD.x)
    if ford<64.0: # the banks of the stone ford
        wet=maxf(wet,(1.0-smoothstep(7.0,13.8,Layout.from_flood(x,z)))*(1.0-smoothstep(48.0,64.0,ford)))
    return Vector2(wet,rock)

## Shared by the flat props beside the ground, and by the ground itself until it is dressed;
## a phone takes its specular away.
func ground_material() -> StandardMaterial3D:
    return _ground_mat

## Puts `material` on the ground meshes only (ground_visuals.gd). On the mesh, not as an override:
## the winter puts its own override over it and takes it off again.
func dress_ground(material: Material) -> void:
    for body: Node in get_children():
        if body is StaticBody3D and body.has_meta("winter_ground"):
            for part: MeshInstance3D in body.find_children("*","MeshInstance3D",false,false):
                part.mesh.surface_set_material(0,material)

func _ready() -> void:
    _rng.seed=452281
    if not Forest.GraphicsProfile.disabled("forest"):
        _undergrowth = Undergrowth.new()
        _undergrowth.name = "Undergrowth"
        _undergrowth.apply_profile(profile)
    _ground_mat=StandardMaterial3D.new()
    _ground_mat.vertex_color_use_as_albedo=true
    _ground_mat.roughness=0.94
    var middle := PackedFloat32Array()
    for i: int in range(-12,13): middle.append(i*(3.1/12.0))
    var left := PackedFloat32Array()
    for i: int in range(SHOULDER.size()-1,-1,-1): left.append(-SHOULDER[i])
    var right := PackedFloat32Array(SHOULDER)
    for i: int in range(CHUNKS.size()-1):
        var lo: int=CHUNKS[i]
        var hi: int=CHUNKS[i+1]
        var ground_type: String = "Road" if hi<=24 else "Dirt"
        _ground_strip(lo,hi,middle,ground_type)
        _ground_strip(lo,hi,left,"Grass")
        _ground_strip(lo,hi,right,"Grass")
    if Fords.wanted():
        fords = Fords.new()
        fords.name = "Fords"
        add_child(fords)
    _water()
    _forest = Forest.new()
    _forest.name = "Forest"
    _forest.apply_profile(profile)
    add_child(_forest)
    _scenery()
    _outer_terrain()
    _open_scenery()
    var stops := Destinations.new()
    stops.name = "Destinations"
    add_child(stops)
    stops.build(self)
    var cardboard := CardboardTown.new()
    cardboard.name = "CardboardTown"
    add_child(cardboard)
    cardboard.build(self)
    var wash := MudWash.new()
    wash.name = "MudWash"
    add_child(wash)
    wash.build(self)
    var start_ramp := StartRamp.new()
    start_ramp.name = "StartRamp"
    add_child(start_ramp)
    start_ramp.build(self)
    var drift_pad := DriftPad.new()
    drift_pad.name = "DriftPad"
    add_child(drift_pad)
    drift_pad.build(self)
    summit = Summit.new()
    summit.name = "Summit"
    add_child(summit)
    summit.build(self)
    var hangar := HangarSite.new()
    hangar.name = "MountainHangar"
    add_child(hangar)
    hangar.build(self)
    var tow_yard := TowYard.new()
    add_child(tow_yard)
    tow_yard.build(self)
    var temple := LostTemple.new()
    temple.name = "LostTemple"
    add_child(temple)
    temple.build(self)
    _flush()
    _forest.commit_sectors()
    if _undergrowth != null:
        add_child(_undergrowth)
        _undergrowth.plant(self,_forest.trees)


func _ground_strip(lo: int,hi: int,offsets: PackedFloat32Array,group: String) -> void:
    var vertices := PackedVector3Array()
    var colors := PackedColorArray()
    var normals := PackedVector3Array()
    var masks := PackedVector2Array()
    var idx := PackedInt32Array()
    var cols: int = offsets.size()
    for row: int in range(2*(hi-lo)+1):
        var z: float = lo + row*0.5
        var center: float = center_x(z)
        for off: float in offsets:
            var x: float = center+off
            vertices.append(Vector3(x,sample(x,z),z))
            colors.append(_ground_color(x,z))
            var normal := Vector3(sample(x-0.2,z)-sample(x+0.2,z),0.4,sample(x,z-0.2)-sample(x,z+0.2)).normalized()
            normals.append(normal)
            masks.append(_ground_masks(x,z,normal.y))
        if row != 0:
            var a: int = (row-1)*cols
            for col: int in range(cols-1):
                var p: int = a+col
                var q: int = p+1
                idx.append_array(PackedInt32Array([p,q,p+cols,q,q+cols,p+cols]))
    var arrays := []
    arrays.resize(Mesh.ARRAY_MAX)
    arrays[Mesh.ARRAY_VERTEX] = vertices
    arrays[Mesh.ARRAY_NORMAL] = normals
    arrays[Mesh.ARRAY_COLOR] = colors
    arrays[Mesh.ARRAY_TEX_UV2] = masks
    arrays[Mesh.ARRAY_INDEX] = idx
    if group == "Grass" and _undergrowth != null:
        _undergrowth.add_ground(cols,vertices,colors)
    var mesh := ArrayMesh.new()
    mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
    mesh.surface_set_material(0,_ground_mat)
    var body := StaticBody3D.new()
    body.name = "%s_%d" % [group,lo+28]
    body.add_to_group(group)
    body.set_meta("winter_ground",true)
    add_child(body, true)
    var geometry := MeshInstance3D.new()
    geometry.mesh = mesh
    geometry.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
    body.add_child(geometry)
    var contact := CollisionShape3D.new()
    contact.shape=_ground_shape(vertices,idx)
    body.add_child(contact)

## What `create_trimesh_shape` of the mesh gives, to the last bit: it rounds to a tenth of a millimetre too. But that one
## asks the graphics card for the mesh, 292 times, and in a browser each answer waits for the shaders that are being built.
static func _ground_shape(vertices: PackedVector3Array,corners: PackedInt32Array) -> ConcavePolygonShape3D:
    var rounded := PackedVector3Array()
    rounded.resize(vertices.size())
    for i in vertices.size(): rounded[i] = vertices[i].snappedf(0.0001)
    var faces := PackedVector3Array()
    faces.resize(corners.size())
    for i in corners.size(): faces[i] = rounded[corners[i]]
    var shape := ConcavePolygonShape3D.new()
    shape.set_faces(faces)
    return shape

func _water() -> void:
    var axis := PackedVector2Array()
    for i: int in range(STREAM.x,STREAM.y+1,2):
        axis.append(Vector2(i,_stream_z(float(i))))
    var along := Fords.along(axis)
    var shore := PackedVector3Array()
    var tool := SurfaceTool.new()
    tool.begin(Mesh.PRIMITIVE_TRIANGLES)
    for i: int in range(STREAM.x,STREAM.y,2):
        var x: float = float(i)
        var a := Vector3(x,-0.305,_stream_z(x)-STREAM_HALF)
        var b := Vector3(x+2.0,-0.305,_stream_z(x+2.0)-STREAM_HALF)
        var c := Vector3(x+2.0,-0.305,_stream_z(x+2.0)+STREAM_HALF)
        var d := Vector3(x,-0.305,_stream_z(x)+STREAM_HALF)
        var section: int = (i-STREAM.x)>>1
        for v: Vector3 in [a,b,c,a,c,d]:
            tool.set_color(Color("#5f8888").lerp(Color("#91aaa0"),0.21+0.20*sin(v.x*0.58+v.z*1.72)))
            tool.set_uv(Vector2(along[section+int(v.x>x)]/along[-1],float(v==c or v==d)))
            tool.add_vertex(v)
            shore.append(v)
    tool.generate_normals()
    var water := MeshInstance3D.new()
    water.name="ShallowFord"
    water.mesh=tool.commit()
    water.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
    add_child(water)
    if fords == null:
        water.material_override=_ground_mat
    else:
        fords.bind_ford(&"mill",water,along[-1],profile,shore)
    for i: int in range(72):
        var x: float = _rng.randf_range(-67.0,67.0)
        var z: float = _stream_z(x)+_rng.randf_range(-2.35,2.35)
        var size := Vector3(_rng.randf_range(0.45,1.3),0.009,_rng.randf_range(0.024,0.064))
        if fords == null: # the new water has its own glints, the numbers are drawn for the scatter after this
            _put("box",Vector3(x,-0.295,z),size,Color("#b7c9b9"),0.16)

func _scenery() -> void:
    var trunk := CylinderMesh.new()
    trunk.height=1.0
    trunk.top_radius=0.38
    trunk.bottom_radius=0.5
    trunk.radial_segments=6
    _prop["trunk"]=trunk
    var round_prop := CylinderMesh.new()
    round_prop.height=1.0
    round_prop.top_radius=0.5
    round_prop.bottom_radius=0.5
    round_prop.radial_segments=18
    _prop["cylinder"]=round_prop
    var stone := SphereMesh.new()
    stone.radial_segments=6
    stone.rings=3
    _prop["stone"]=stone
    _prop["box"]=BoxMesh.new()
    _prop["roof"]=_gable_mesh()
    if _forest.old_look:
        _prop["pine"]=OldTrees.cone()
        _forest.old_meshes=_prop
        _forest.material=_ground_mat
    for i: int in range(462):
        var z: float = _rng.randf_range(-24.0,407.0)
        var sign_x: float = -1.0 if i%2==0 else 1.0
        var off: float = _rng.randf_range(6.7,82.0)
        var x: float = center_x(z) + sign_x*off
        if Layout.route_distance(Vector2(x,z))<8.5: continue
        if absf(z-_stream_z(x))<6.2: continue
        if z<19.0 and off<17.0: continue
        if z>207.0 and z<265.0 and x>center_x(z) and off<23.0: continue
        if z>358.0 and off<19.0: continue
        var pos := Vector3(x,sample(x,z),z)
        var h: float = _rng.randf_range(2.6,8.0)
        if i%5==0:
            _birch(pos,h)
        else:
            _fir(pos,h)
    for i: int in range(430):
        var z: float = _rng.randf_range(-26.0,412.0)
        var off: float = (_rng.randf_range(3.65,24.0))* (1.0 if i%2==0 else -1.0)
        var x: float = center_x(z)+off
        if Layout.route_distance(Vector2(x,z))<7.2: continue
        var p := Vector3(x,sample(x,z),z)
        var s: float = _rng.randf_range(0.30,1.16)
        var col: Color=Color("#87837a").lerp(Color("#514d47"),_rng.randf())
        var turn: float = _rng.randf()*TAU # drawn even for a skipped stone: the rest of the scatter stays where it was
        if StartRampLayout.keep_clear(Vector2(x,z)): continue
        if Vector2(x+13.9,z-6.6).length()<1.5: p=Vector3(x-2.3,sample(x-2.3,z),z) # it lay before the door of the cordon cabin
        _put("stone",p+Vector3.UP*s*0.12,Vector3(s,s*0.5,s*0.72),col,turn)
    for i: int in range(320):
        var z: float = _rng.randf_range(-26.0,412.0)
        var off: float = _rng.randf_range(3.4,17.0)* (1.0 if i%2==0 else -1.0)
        var x: float = center_x(z)+off
        if absf(z-_stream_z(x))<5.4: continue
        var p := Vector3(x,sample(x,z),z)
        var s: float = _rng.randf_range(0.3,0.76)
        var moss: Color = Color("#77794b").lerp(Color("#a5a263"),_rng.randf())
        var spin: float = _rng.randf()*TAU
        if StartRampLayout.keep_clear(Vector2(x,z)): continue
        _put("stone",p+Vector3.UP*s*0.24,Vector3(s,s*0.95,s),moss,spin)

    for i: int in range(13):
        var z: float = -4.0 + 2.0*i
        for sign_x: float in [-1.0,1.0]:
            _post(center_x(z)+sign_x*4.25,z,1.02,0.15)
    for side: float in [-1.0,1.0]:
        var x: float = center_x(8.0)+side*4.25
        for i: int in range(12):
            var z: float = -4.0 + i*2.0 + 1.0
            var y: float = sample(x,z)
            for h: float in [0.36,0.78]:
                _put("box",Vector3(x,y+h,z),Vector3(0.11,0.12,2.0),Color("#78604a"))
    _cabin(Vector3(-13.5,0.0,10.75),Vector3(6.0,3.0,5.6), 0.10, true) # looks over the western spur, between the stones of the scatter
    _woodpile(center_x(0.0)-8.0,6.0)
    # One corner of the mill stands over its stream: the plinth ends 3 mm above the water. A deeper one
    # would be a thing in the water for tools/bake_fords.gd.
    _cabin(Vector3(center_x(238.0)+13.0,0.0,235.0),Vector3(6.9,3.6,5.2),-0.22,false,0.225)
    _millwheel(center_x(238.0)+10.35,238.4)
    _cabin(Vector3(center_x(255.0)+12.0,0.0,256.0),Vector3(4.0,2.4,3.4),0.12,true)
    _woodpile(center_x(254.0)+8.0,254.0)
    _lookout(center_x(378.0)+9.4,378.0)
    for i: int in range(1,43):
        var z: float = 8.7*i
        if absf(z-239.0)<5.4: continue
        for side: float in [-1.0,1.0]:
            var x: float=center_x(z)+side*(3.53+_rng.randf()*0.32)
            _trail_stake(x,z,i%3==0)
    var zone_text := ["КОРДОН","КОЛЕЯ","БУГРЫ","БРОД","ПОДЪЁМ"]
    for i: int in range(STAGES.size()):
        var z: float=STAGES[i].z+11.0
        _sign(center_x(z)-3.58,z,"%02d  %s" % [i+1,zone_text[i]])
    _ford_posts()
    _sign(center_x(FINISH_Z)-3.8,FINISH_Z,"ФИНИШ")

func _fir(p: Vector3,h: float, skip_placement := false) -> void:
    var rot: float = _rng.randf()*TAU
    var tint: Color = Color("#2f4939").lerp(Color("#5e7347"),_rng.randf())
    if skip_placement:
        return
    _forest.add_tree(&"fir",p,h,rot,tint)
    scatter_spots.append(Vector2(p.x,p.z))

func _birch(p: Vector3,h: float, skip_placement := false) -> void:
    var rot: float = _rng.randf()*TAU
    var tints: Array[Color] = []
    for i: int in range(2):
        tints.append(Color("#a58439").lerp(Color("#cab555"),_rng.randf()))
    if skip_placement:
        return
    _forest.add_tree(&"birch",p,h,rot,tints[0],tints[1])
    # The scatter lists the trunk and then both crowns: lost_temple and bus_stops read it.
    scatter_spots.append(Vector2(p.x,p.z))
    for i: int in range(2):
        var crown: Vector3 = p+OldTrees.crown_offset(h,i)
        scatter_spots.append(Vector2(crown.x,crown.z))

## Its foot goes 0.6 m into the ground: far from the track the triangles of the ground are wide, they lie up to
## half a metre under sample().
func _post(x: float,z: float,h: float,w: float) -> void:
    var y: float = sample(x,z)
    _put("box",Vector3(x,y+(h-0.6)*0.5,z),Vector3(w,h+0.6,w),Color("#514236"))

func _trail_stake(x: float,z: float,tall: bool) -> void:
    var h: float=0.90 if tall else 0.54
    _post(x,z,h,0.12)
    _put("box",Vector3(x,sample(x,z)+h-0.11,z),Vector3(0.126,0.14,0.125),Color("#d79d49"))

func _ford_posts() -> void:
    for side: float in [-1.0,1.0]:
        for z: float in [234.4,236.4,239.0,241.7,244.0]:
            var x: float = center_x(z)+side*3.48
            var y: float = sample(x,z)
            _post(x,z,1.05,0.16)
            for h: float in [0.40,0.75]:
                _put("box",Vector3(x,y+h,z),Vector3(0.166,0.13,0.166),Color("#dec177"))

func _sign(x: float,z: float,caption: String) -> void:
    var y: float = sample(x,z)
    var p := Vector3(x,y+1.49,z)
    _post(x,z+0.07,1.7,0.16) # behind the board: in the middle it would cover the letters
    _put("box",p,Vector3(1.8,0.42,0.10),Color("#514035"))
    _put("box",p-Vector3(0,0,0.053),Vector3(1.71,0.34,0.010),Color("#9a7145"))
    var l := Label3D.new()
    l.text=caption
    l.font_size=42
    l.pixel_size=0.0037
    l.outline_size=3
    l.modulate=Color("#fff6d2")
    l.position=p-Vector3(0,0,0.062)
    l.rotation.y=PI
    l.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
    add_child(l)

func _building_part(origin: Vector3, yaw: float, label: String, p: Vector3, scale: Vector3, c: Color) -> void:
    _put(label,origin+p.rotated(Vector3.UP,yaw),scale,c,yaw)

## `foot`: how far the plinth and the step go on down; the ground falls away by a metre under some cabins.
func _cabin(p: Vector3, dims: Vector3, yaw: float, warm: bool, foot := 1.5) -> void:
    p.y=sample(p.x,p.z)-0.25
    var wood: Color = Color("#705448") if warm else Color("#675e50")
    var roof: Color = Color("#684a3d") if warm else Color("#4b5753")
    var lx: float=dims.x
    var ly: float=dims.y
    var lz: float=dims.z
    _building_part(p,yaw,"box",Vector3(0,0.27-foot*0.5,0),Vector3(lx+0.10,0.62+foot,lz+0.1),Color("#69706b"))
    _building_part(p,yaw,"box",Vector3(0,ly*0.52+0.28,0),dims,wood)
    _building_part(p,yaw,"roof",Vector3(0,ly+0.28,0),Vector3(lx+0.76,1.25,lz+0.7),roof)
    _building_part(p,yaw,"box",Vector3(lx*0.25,ly+0.91,lz*-0.21),Vector3(0.53,1.34,0.53),Color("#786659"))
    for j: int in range(1,7):
        var y: float = 0.44 + j*ly/7.0
        _building_part(p,yaw,"box",Vector3(0,y,-lz*0.5-0.007),Vector3(lx+0.10,0.056,0.102),wood.lightened(0.11))
        for side: float in [-1.0,1.0]:
            _building_part(p,yaw,"box",Vector3(side*lx*0.5,y,0),Vector3(0.08,0.060,lz+0.08),wood.lightened(0.10))
    var glaze := Color("#a7a48a")
    var trim := Color("#4a423b")
    var aside := maxf(lx*0.245,1.1) # the windows of the smallest cabin keep clear of its door
    for x: float in [-aside, aside]:
        var hy: float=ly*0.62
        _building_part(p,yaw,"box",Vector3(x,hy,-lz*0.5-0.075),Vector3(0.91,0.79,0.086),trim)
        _building_part(p,yaw,"box",Vector3(x,hy,-lz*0.5-0.124),Vector3(0.73,0.60,0.035),glaze)
        _building_part(p,yaw,"box",Vector3(x,hy,-lz*0.5-0.148),Vector3(0.07,0.60,0.025),trim)
        _building_part(p,yaw,"box",Vector3(x,hy,-lz*0.5-0.149),Vector3(0.73,0.065,0.025),trim)
    _building_part(p,yaw,"box",Vector3(0,1.21,-lz*0.5-0.090),Vector3(0.87,1.76,0.14),trim)
    var step := Vector3(0,0.32-foot*0.5,-lz*0.5-0.40)
    var step_size := Vector3(1.25,0.26+foot,0.81)
    _building_part(p,yaw,"box",step,step_size,Color("#8d826c"))
    _block(p+step.rotated(Vector3.UP,yaw),step_size,yaw) # on a slope it stands over a metre high
    _block(p+Vector3.UP*(ly*0.52),Vector3(lx,ly+0.44,lz),yaw)

func _millwheel(x: float,z: float) -> void:
    var p:=Vector3(x,1.10,z)
    var angle: float=PI*0.5
    var c:=Color("#513d32")
    for i: int in range(14):
        var t: float=TAU*float(i)/14.0
        var radial:=Vector3(0,cos(t),sin(t))
        _put("box",p+radial*1.42,Vector3(0.71,0.13,0.72),c,0.0,t)
        if i%2==0: _put("box",p+radial*0.77,Vector3(0.055,1.51,0.10),c.lightened(0.18),0.0,t)
    _put("trunk",p,Vector3(0.26,1.54,0.26),c,angle,angle)
    for side: float in [-1.0,1.0]: # two beams from the wall of the mill carry the axle
        _put("box",p+Vector3(side*0.68,0.0,-0.73),Vector3(0.15,0.17,1.76),c)
    _block(p,Vector3(0.82,2.69,2.69),0.0)

func _woodpile(x: float,z: float) -> void:
    var p:=Vector3(x,sample(x,z),z)
    var tint := Color("#766044")
    # It lies on the slope, and thick ends over thin ones: so the logs touch along their whole length.
    var along := atan((sample(x,z-0.63)-sample(x,z+0.63))/1.26)
    var across: float = (sample(x+0.45,z)-sample(x-0.45,z))/0.9
    for layer: int in range(3):
        for i: int in range(4-layer):
            var off: float = (i+0.5*layer-1.5)*0.30
            _put("trunk",p+Vector3(off,off*across+0.09+layer*0.20,0.0),Vector3(0.33,1.26,0.33),tint.lightened(i*0.055),0.0,PI*(0.5 if layer%2==0 else -0.5)+along)

func _lookout(x: float,z: float) -> void:
    var p:=Vector3(x,sample(x,z)-0.15,z)
    var tint:=Color("#675146")
    for ax: float in [-1.1,1.1]:
        for az: float in [-1.1,1.1]:
            _put("box",p+Vector3(ax,2.86,az),Vector3(0.17,6.52,0.17),tint) # 0.55 m into the ground: it slopes
            _block(p+Vector3(ax,2.8,az),Vector3(0.19,5.8,0.19),0.0)
        _put("box",p+Vector3(ax,2.7,0),Vector3(0.16,0.16,3.0),tint,0.0,0.64)
        _put("box",p+Vector3(ax,2.7,0),Vector3(0.16,0.16,3.0),tint,0.0,-0.64)
    _put("box",p+Vector3(0,4.64,0),Vector3(2.75,0.20,2.72),tint)
    _put("roof",p+Vector3(0,6.0,0),Vector3(3.2,0.85,3.1),Color("#57534a"))
    for i: int in range(11):
        _put("box", p+Vector3(0.0,0.3+i*0.38,-1.30),Vector3(0.62,0.10,0.12),tint)
    for side: float in [-1.0,1.0]:
        _put("box",p+Vector3(side*0.35,2.08,-1.32),Vector3(0.10,4.97,0.14),tint)

func _block(p: Vector3,s: Vector3,yaw: float) -> void:
    var body:=StaticBody3D.new()
    body.position=p
    body.rotation.y=yaw
    body.add_to_group("Grass")
    body.add_to_group("SceneryCollision")
    add_child(body)
    var box:=BoxShape3D.new()
    box.size=s
    var col:=CollisionShape3D.new()
    col.shape=box
    body.add_child(col)

const GABLE_POINTS := [
    Vector3(-.5,0,-.5), Vector3(.5,0,-.5), Vector3(0,1,-.5),
    Vector3(-.5,0,.5), Vector3(.5,0,.5), Vector3(0,1,.5),
]

func _gable_mesh() -> ArrayMesh:
    # Front faces are clockwise in Godot. Keep normal generation flat per plane.
    const FACES := [0,1,2, 3,5,4, 0,5,3, 0,2,5, 1,5,2, 1,4,5, 0,4,1, 0,3,4]
    var tool:=SurfaceTool.new()
    tool.begin(Mesh.PRIMITIVE_TRIANGLES)
    for i in range(0,FACES.size(),3):
        var a: Vector3 = GABLE_POINTS[FACES[i]]
        var b: Vector3 = GABLE_POINTS[FACES[i+1]]
        var c: Vector3 = GABLE_POINTS[FACES[i+2]]
        var normal := (c-a).cross(b-a).normalized()
        for v: Vector3 in [a,b,c]:
            tool.set_normal(normal)
            tool.add_vertex(v)
    return tool.commit()

func put_solid_gable(at: Vector3,dims: Vector3,tint: Color,yaw: float) -> void:
    _put("roof",at,dims,tint,yaw)
    var hull := ConvexPolygonShape3D.new()
    var points := PackedVector3Array()
    for v: Vector3 in GABLE_POINTS:
        points.append(v * dims)
    hull.points = points
    var body := StaticBody3D.new()
    body.name = "GabledRoof"
    body.transform = Transform3D(Basis(Vector3.UP,yaw),at)
    body.add_to_group("SceneryCollision")
    var shape := CollisionShape3D.new()
    shape.shape = hull
    body.add_child(shape)
    add_child(body)

func _put(kind: String,p: Vector3,s: Vector3,c: Color,yaw: float=0.0,roll: float=0.0) -> void:
    var sector: int = floori((p.z+28.0)/36.0)
    var key: String = "%s_%d" % [kind,sector]
    if kind=="trunk" or kind=="stone": scatter_spots.append(Vector2(p.x,p.z))
    if not _entries.has(key): _entries[key]=[kind,[]]
    var rot := Basis(Vector3.UP, yaw)*Basis(Vector3.RIGHT, roll)
    _entries[key][1].append([Transform3D(rot.scaled_local(s),p),c])

func _flush() -> void:
    for key: String in _entries:
        var batch: Array = _entries[key]
        var trans: Array=batch[1]
        var mm:=MultiMesh.new()
        mm.transform_format=MultiMesh.TRANSFORM_3D
        mm.use_colors=true
        mm.mesh=_prop[batch[0]]
        mm.instance_count=trans.size()
        for i: int in trans.size():
            mm.set_instance_transform(i,trans[i][0])
            mm.set_instance_color(i,trans[i][1])
        var n:=MultiMeshInstance3D.new()
        n.name=key
        n.multimesh=mm
        n.material_override=_ground_mat
        # Chunk culling still works; skip shadows on logs and stones.
        if batch[0]=="stone" or batch[0]=="trunk":
            n.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
        add_child(n)
    _entries.clear()

func _grid_x(col: int, z: float) -> float:
    var c: float = center_x(z)
    var inner: int = col-OUTSIDE_COLS
    if inner<0:
        return lerpf(WORLD_BOUNDS.position.x,c-87.0,float(col)/OUTSIDE_COLS)
    if inner>CORE_LAST:
        return lerpf(c+87.0,WORLD_BOUNDS.end.x,float(inner-CORE_LAST)/OUTSIDE_COLS)
    if inner<16: return c-SHOULDER[15-inner]
    if inner>38: return c+SHOULDER[inner-39]
    return c+(inner-27)*(3.1/12.0)

## The ground as it is drawn east of the course, z from -28 to 310: its rows lie 5 m apart, and between them it
## passes up to half a metre beside `sample`. For small things, which would hang over it or drown in it.
func drawn_east(x: float,z: float) -> float:
    var row := floorf((z+28.0)/5.0)*5.0-28.0
    var v := (z-row)/5.0
    var first := ALL_COLS-OUTSIDE_COLS+1
    var near := lerpf(_grid_x(first,row),_grid_x(first,row+5.0),v)
    var u := (x-near)/(WORLD_BOUNDS.end.x-near)*(ALL_COLS-first)
    var col := first+floori(u)
    var parts := HANGAR_PARTS if _hangar_col(col) else 1
    u = fposmod(u,1.0)*parts
    var corner := func(part: int,at: float) -> float:
        return sample(lerpf(_grid_x(col,at),_grid_x(col+1,at),float(part)/parts),at)
    var part := floori(u)
    u -= part
    if u+v<1.0:
        var a: float = corner.call(part,row)
        return a+(corner.call(part+1,row)-a)*u+(corner.call(part,row+5.0)-a)*v
    var d: float = corner.call(part+1,row+5.0)
    return d+(corner.call(part,row+5.0)-d)*(1.0-u)+(corner.call(part+1,row)-d)*(1.0-v)

## The columns of the eastern land that are divided for the yard of the mountain hangar, from -28 to 417.
func _hangar_col(col: int) -> bool:
    return _grid_x(col,341.0)<526.0 and _grid_x(col+1,341.0)>418.0

func _outer_terrain() -> void:
    var center_rows := PackedFloat32Array()
    for i: int in range(-28,418,5): center_rows.append(float(i))
    var south := PackedFloat32Array()
    for i: int in range(-550,-28,6): south.append(float(i))
    south.append(-28.0)
    var north := PackedFloat32Array([417.0])
    for i: int in range(423,850,6):
        north.append(float(i))
        if i>=513 and i<579:
            for j in range(1,6): north.append(float(i+j))
    north.append(850.0)
    # Broad bands use the exact column coordinates of the old edge rows.
    _grid_blocks(0,ALL_COLS,south)
    _grid_blocks(0,ALL_COLS,north,true)
    _grid_blocks(0,OUTSIDE_COLS-1,center_rows)
    var east_rows := center_rows.duplicate()
    # Put the apron and the gravel lane on the actual mesh/collider, not a visual-only decal.
    for z: int in range(310,375):
        if z%5!=2: east_rows.append(float(z))
    east_rows.sort()
    _grid_blocks(ALL_COLS-OUTSIDE_COLS+1,ALL_COLS,east_rows,false,true)
    # Stitch the decimetre-grade edges without duplicating the fine grid in the whole valley.
    _stitch(center_rows,-1)
    _stitch(center_rows,1)

func _grid_blocks(lo: int,hi: int,rows: PackedFloat32Array,north := false,east_hangar := false) -> void:
    var cols := PackedFloat32Array()
    for col in range(lo,hi):
        cols.append(float(col))
        if north and _grid_x(col,550.0)<-332.0 and _grid_x(col+1,550.0)>-356.0:
            for j in range(1,40):
                cols.append(float(col)+float(j)/40.0)
        elif east_hangar and _hangar_col(col):
            for j: int in range(1,HANGAR_PARTS): cols.append(float(col)+float(j)/HANGAR_PARTS)
    cols.append(float(hi))
    for row0: int in range(0,rows.size()-1,20):
        var row1: int = mini(rows.size()-1,row0+20)
        for col0: int in range(0,cols.size()-1,18):
            var col1: int = mini(cols.size()-1,col0+18)
            var grid := PackedVector3Array()
            var tri := PackedInt32Array()
            var count: int=col1-col0+1
            for row_i: int in range(row0,row1+1):
                var z: float=rows[row_i]
                for col_i: int in range(col0,col1+1):
                    var col: float=cols[col_i]
                    var left := floori(col)
                    var a := _grid_x(left,z)
                    var t := col-float(left)
                    var b: float = _grid_x(left+1,z) if t>0.0 else a
                    var x := lerpf(a,b,t)
                    var h := land(x,z)
                    if north and row_i==0 and t>0.0:
                        h=lerpf(land(a,z),land(b,z),t)
                    if east_hangar and col_i==0 and posmod(roundi(z)+28,5)!=0:
                        # Match the northwest edge row interpolation used by _stitch.
                        var z0 := floorf((z+28.0)/5.0)*5.0-28.0
                        var z1 := z0+5.0
                        var g0 := _grid_x(lo,z0)
                        var g1 := _grid_x(lo,z1)
                        x = lerpf(g0,g1,(z-z0)*0.2)
                        h = lerpf(land(g0,z0),land(g1,z1),(z-z0)*0.2)
                    grid.append(Vector3(x,h,z))
                if row_i>row0:
                    var a: int=(row_i-row0-1)*count
                    for col_i: int in range(count-1):
                        var j: int=a+col_i
                        tri.append_array(PackedInt32Array([j,j+1,j+count,j+1,j+count+1,j+count]))
            _outer_body(grid,tri,count)

func _stitch(rows: PackedFloat32Array,side: int) -> void:
    var c: int=OUTSIDE_COLS-1 if side<0 else ALL_COLS-OUTSIDE_COLS+1
    for row0: int in range(0,rows.size()-1,20):
        var row1: int=mini(rows.size()-1,row0+20)
        var grid := PackedVector3Array()
        var tri := PackedInt32Array()
        for row: int in range(row0,row1):
            var z0: float=rows[row]
            var z1: float=rows[row+1]
            var j: int = grid.size()
            for z: float in [z0,z1]:
                var x: float=_grid_x(c,z)
                grid.append(Vector3(x,land(x,z),z))
            for i: int in range(11):
                var z: float=z0+i*0.5
                var x: float=center_x(z)+side*87.0
                grid.append(Vector3(x,land(x,z),z))
            for i: int in range(10):
                if side<0: tri.append_array(PackedInt32Array([j,j+2+i,j+3+i]))
                else: tri.append_array(PackedInt32Array([j,j+3+i,j+2+i]))
            if side<0: tri.append_array(PackedInt32Array([j,j+12,j+1]))
            else: tri.append_array(PackedInt32Array([j,j+1,j+12]))
        _outer_body(grid,tri)

## `width`: vertices in a row, if they are a grid. The seams to the course are none, and no plants stand there.
func _outer_body(vertices: PackedVector3Array,tri: PackedInt32Array,width := 0) -> void:
    var normals := PackedVector3Array()
    var colors := PackedColorArray()
    var masks := PackedVector2Array()
    for p: Vector3 in vertices:
        if p.x>SummitLayout.BOUNDS.position.x and SummitLayout.buries(Vector2(p.x,p.z)):
            # Nobody sees it: the slope and the colour of thousands of corners took the start longer than the whole rock.
            normals.append(Vector3.UP)
            masks.append(_ground_masks(p.x,p.z))
            colors.append(UNDER_ROCK)
            continue
        var e: float=0.21 if ClayClimb.footprint(Vector2(p.x,p.z)) else 0.5
        var normal := Vector3(land(p.x-e,p.z)-land(p.x+e,p.z),2.0*e,land(p.x,p.z-e)-land(p.x,p.z+e)).normalized()
        normals.append(normal)
        masks.append(_ground_masks(p.x,p.z,normal.y))
        colors.append(_ground_color(p.x,p.z))
    if width>0 and _undergrowth != null:
        _undergrowth.add_ground(width,vertices,colors)
    var arrays: Array=[]
    arrays.resize(Mesh.ARRAY_MAX)
    arrays[Mesh.ARRAY_VERTEX]=vertices
    arrays[Mesh.ARRAY_NORMAL]=normals
    arrays[Mesh.ARRAY_COLOR]=colors
    arrays[Mesh.ARRAY_TEX_UV2]=masks
    arrays[Mesh.ARRAY_INDEX]=tri
    var m:=ArrayMesh.new()
    m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
    m.surface_set_material(0,_ground_mat)
    var body:=StaticBody3D.new()
    body.add_to_group("Dirt")
    body.set_meta("expedition_terrain_surface",true)
    body.set_meta("winter_ground",true)
    add_child(body)
    var mesh:=MeshInstance3D.new()
    mesh.mesh=m
    mesh.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
    body.add_child(mesh)
    var col:=CollisionShape3D.new()
    col.shape=_ground_shape(vertices,tri)
    body.add_child(col)

func _open_scenery() -> void:
    for i: int in range(960):
        var x: float=_rng.randf_range(-701.0,701.0)
        var z: float=_rng.randf_range(-531.0,831.0)
        if _outer_distance(x,z)<4.0 or _road_distance(Vector2(x,z))<10.5: continue
        if Vector2(x+126,z+339).length()<79.0: continue
        if WashLayout.footprint(Vector2(x,z)) or ClayClimb.footprint(Vector2(x,z)) or Layout.feature_mask(Vector2(x,z))>0.0 or Layout.route_distance(Vector2(x,z),false)<9.5: continue
        var near_poi: bool=false
        for poi: Dictionary in POIS:
            if Vector2(x-poi.x,z-poi.z).length()<19.0:
                near_poi=true
                break
        if near_poi: continue
        var p:=Vector3(x,sample(x,z),z)
        # Do not reroll trees/rocks elsewhere on the map when adding a site.
        # Suppress placement only, preserving the old random draw sequence.
        var park := TowYardLayout.footprint(Vector2(x,z)) or TempleLayout.keep_clear(Vector2(x,z)) or SummitLayout.keep_clear(Vector2(x,z))
        var clump: float=sin(x*0.019+z*0.017)+cos(x*0.035-z*0.018)
        if clump>0.14:
            var h: float=_rng.randf_range(3.2,8.6)
            if i%6==0:_birch(p,h,park)
            else:_fir(p,h,park)
        elif i%3==0:
            var w: float=_rng.randf_range(0.75,2.4)
            var tint := Color("#8e897a").lerp(Color("#555951"),_rng.randf())
            var yaw := _rng.randf()*TAU
            if not park:
                _put("stone",p,Vector3(w,w*0.69,w*0.83),tint,yaw)
    # Cluster close horizon silhouettes along the ring; leave arable/meadow gaps.
    for i: int in range(212):
        var a: float = i*TAU/212.0 + _rng.randf_range(-0.012,0.012)
        if sin(a*8.0)+cos(a*13.0) < -0.5: continue
        for side: float in [-1.0,1.0]:
            var off: float = side*_rng.randf_range(14.0,46.0)
            var p: Vector2 = LOOP_CENTER+(LOOP_RADII+Vector2(off,off))*Vector2(cos(a),sin(a))
            if _road_distance(p)<12.0 or _outer_distance(p.x,p.y)<4.0: continue
            if Vector2(p.x+126,p.y+339).length()<79.0: continue
            if WashLayout.footprint(p) or ClayClimb.footprint(p) or Layout.feature_mask(p)>0.0 or Layout.route_distance(p,false)<9.5: continue
            var open_area: bool=false
            for poi: Dictionary in POIS:
                if Vector2(p.x-poi.x,p.y-poi.z).length()<26.0:
                    open_area=true
                    break
            if open_area: continue
            var t := Vector3(p.x,sample(p.x,p.y),p.y)
            var h: float=_rng.randf_range(3.3,7.8)
            var park := TowYardLayout.footprint(p) or TempleLayout.keep_clear(p) or SummitLayout.keep_clear(p)
            if i%5==0: _birch(t,h,park)
            else: _fir(t,h,park)
    for i: int in range(44):
        var a: float=i*TAU/44.0
        var p: Vector2=LOOP_CENTER+(LOOP_RADII+Vector2(6.6,6.6))*Vector2(cos(a),sin(a))
        if _outer_distance(p.x,p.y)>1.0:_trail_stake(p.x,p.y,true)
    _cabin(Vector3(-365,0,80),Vector3(7.5,3.2,5.6),0.14,true)
    _cabin(Vector3(-337,0,86),Vector3(7.1,3.4,5.1),-0.10,true)
    _cabin(Vector3(-337,0,59),Vector3(5.4,2.7,5.1),0.08,false)
    _sign(-346,71,"ХУТОР")
    _cabin(Vector3(155,0,560),Vector3(7.5,3.2,5.7),1.45,false) # between the two roads at the store, looks at their junction
    _woodpile(125,572)
    _woodpile(127,576)
    _woodpile(130,575)
    _sign(135,564,"ЛЕСНОЙ СКЛАД")
    _lookout(428,307)
    _sign(419,301,"КАМЕННЫЙ ХОЛМ")
    for i: int in range(14):
        var x: float=437.0+_rng.randf()*24.0
        var z: float=304.0+_rng.randf()*22.0
        var h: float=_rng.randf_range(1.2,2.6)
        _put("stone",Vector3(x,sample(x,z)+0.17*h,z),Vector3(h,h,h),Color("#8d8980"),_rng.randf()*TAU)
    _sign(-84,-302,"ЮЖНЫЙ ПРУД")
    _put("box",Vector3(-103,POND_LEVEL+0.08,-321),Vector3(2.2,0.18,1.1),Color("#6e5f4e"),0.17)
    var pond:=MeshInstance3D.new()
    var disc:=CylinderMesh.new()
    disc.height=0.03
    disc.top_radius=1.0
    disc.bottom_radius=1.0
    disc.radial_segments=40
    pond.mesh=disc
    pond.position=Vector3(POND.x,-0.75,POND.y)
    pond.scale=Vector3(POND_HALF.x,1.0,POND_HALF.y)
    var mat:=StandardMaterial3D.new()
    mat.albedo_color=Color("#668d8e")
    mat.roughness=0.6
    pond.material_override=mat
    pond.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
    add_child(pond)

func exploration_places() -> Array:
    return Layout.PLACES

func all_places() -> Array:
    var places := POIS.duplicate()
    places.append_array(Layout.PLACES)
    return places

func water_y_at_contact(point: Vector3) -> float:
    var x := point.x
    var z := point.z
    if absf(x-Layout.FORD.x)<=Layout.FLOOD_REACH:
        # Match the actual triangulated strip between its cross sections.
        var left := Layout.FORD.x+Layout.FLOOD_STEP*floorf((x-Layout.FORD.x)/Layout.FLOOD_STEP)
        var right := left+Layout.FLOOD_STEP
        var frac := (x-left)/Layout.FLOOD_STEP
        if absf(z-lerpf(Layout.flood_axis(left),Layout.flood_axis(right),frac)) < lerpf(Layout.flood_width(left),Layout.flood_width(right),frac) and point.y+0.022 < Layout.WATER:
            return Layout.WATER-.006
    if x>=STREAM.x and x<=STREAM.y:
        var left := 2.0*floorf(x*0.5)
        if absf(z-lerpf(_stream_z(left),_stream_z(left+2.0),(x-left)*0.5))<STREAM_HALF and point.y+0.022<-.305:
            return -.305
    if ((Vector2(x,z)-POND)/POND_HALF).length_squared()<.984 and point.y+0.022<POND_LEVEL:
        return POND_LEVEL
    return -INF

func ford_water_y() -> float:
    return Layout.WATER

func town_asphalt(x: float,z: float) -> bool:
    return Layout.is_town_asphalt(Vector2(x,z))

func expedition_ford_at(x: float,z: float) -> bool:
    return absf(x-Layout.FORD.x)<Layout.FLOOD_REACH and absf(z-Layout.flood_axis(x))<minf(9.0,Layout.flood_width(x))

func tire_surface(contact: Vector3, collider: Object, fallback: String) -> String:
    if not collider.has_meta("expedition_terrain_surface"):
        return fallback
    var p := Vector2(contact.x,contact.z)
    if DriftLayout.PAD.has_point(p):
        return "DriftRoad"
    if TowYardLayout.on_apron(p):
        return "Road"
    if HangarLayout.has_gravel(p):
        return "Dirt"
    if WashLayout.PARK.grow(0.80).has_point(p):
        return "Road"
    if WashLayout.footprint(p) and WashLayout.wetness(p)>0.26:
        return "WetClay"
    return ClayClimb.classify(p,fallback)
