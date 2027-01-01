extends Node3D
## Grass tufts and ferns beside the roads of the map and round the forest cordon. No colliders, no shadows, and
## nothing runs here per frame: a plant stands in a batch of its square, drawn near the camera only, and sinks into
## the ground over the last metres (foliage.gdshader, the way of a near tree to its outline).
## The places come in groups from a hash of the ground plan, never from the random numbers of the terrain, and are
## the same for every profile: a lower `grass_ratio` only leaves some of them out.
## The terrain hands over every grid of ground that it builds (`add_ground`) and calls `plant` when the sites stand.

const GraphicsProfile = preload("res://graphics_profile.gd")
const Forest = preload("res://forest_visuals.gd")
const Layout = preload("res://exploration_layout.gd")
const TowYardLayout = preload("res://trailer_layout.gd")
const TempleLayout = preload("res://lost_temple_layout.gd")
const WashLayout = preload("res://mud_wash_layout.gd")
const StartRampLayout = preload("res://start_ramp_layout.gd")
const ClayClimb = preload("res://clay_climb.gd")
const BusRoutes = preload("res://bus_routes.gd")
const Taxi = preload("res://shark_taxi.gd")
const HaulRoutes = preload("res://haul_routes.gd")
const MODELS := "res://art/forest/undergrowth.glb" # made by art/tools/build_undergrowth.py
const SHADER := "res://foliage.gdshader"
const KINDS: Array[StringName] = [&"tuft",&"fern"]
const STRIDE := 20       # floats of an instance, see forest_visuals.gd
const CELL := 24.0       # metres, side of the squares that the plants are batched in
const GROUND_TILE := 64.0
const SITE_TILE := 12.0
const TREE_TILE := 7.0

const CORDON := Vector2(0.0,2.0)
const CORDON_RADIUS := 36.0
const CORDON_STEP := 2.6
const STEP := 1.6        # metres between two tries along a road in the fine strips of the course, cordon included
const FAR_STEP := 6.5    # and outside of them
const VERGE := 5.9       # metres from the line of a road to the middle of the nearest group
const BAND := 11.0       # and how much further the last one stands
const PATTERNS := 24     # groups drawn once and planted many times
const TUFTS := 13
const FERNS := 7
const REACH := 1.2       # metres from the middle of a group to its last plant
const GREEN := Color("#5f7d3a") # the colour of the ground there goes over into it
const FERN_GREEN := Color("#426238")

const LANE := 4.0        # metres from the line of a road to a plant
# On top of it for the middle of a group: its reach, and 12 % because the distances measured
# across the ring road and across a bend of the course come out that much too long.
const ROAD_CLEAR := (LANE+REACH)*1.12
const STREAM_CLEAR := REACH+0.2 # metres from the strip of the mill stream
const STEEP := 0.33      # square of the steepest rise, 30 degrees
const PRESSED := 0.35    # metres from the middle of a wheel track

var ratio := 1.0
var to_m := 25.0
var detail := false      # the meshes of a PC
var material: ShaderMaterial
var _snow := 0.0
var _beds := {}          # [kind, square] -> [instance data, rank of each plant, box]: all plants of the map
var _batches := {}       # [kind, square] -> [MultiMesh, instance data]: those of the profile
var _fresh: Array[Node] = [] # batches that wait for the last of them
var _upright := {}       # [kind, square] -> instance data before the wheels came
var _patterns := {}      # kind -> [[instance data round the origin, ranks], ...]
# Only while planting:
var _course: Node3D
var _grounds := {}       # square -> [[width of a row, z of the rows, vertices, colours], ...]
var _sites := {}         # square -> [[middle, yaw, half size, clear metres, the same for ferns], ...]
var _trees := {}         # square -> tree of the forest
var _level := Vector3.ZERO # height and rise along x and z of the ground found last
var _tone := Color.WHITE   # and its colour

## A grid of ground as it is drawn: rows of equal z with `width` vertices from west to east, every square
## of it cut from its north-east corner to its south-west one, as the terrain does.
func add_ground(width: int, vertices: PackedVector3Array, colors: PackedColorArray) -> void:
    var rows := PackedFloat32Array()
    var west := INF
    var east := -INF
    for i in range(0,vertices.size(),width):
        rows.append(vertices[i].z)
        west = minf(west,vertices[i].x)
        east = maxf(east,vertices[i+width-1].x)
    var piece := [width,rows,vertices,colors]
    for x in range(floori(west/GROUND_TILE),floori(east/GROUND_TILE)+1):
        for z in range(floori(rows[0]/GROUND_TILE),floori(rows[-1]/GROUND_TILE)+1):
            _grounds.get_or_add(Vector2i(x,z),[]).append(piece)

func plant(course: Node3D, trees: Array) -> void:
    _course = course
    _read_sites()
    for tree: Array in trees:
        _trees[Vector2i(floori(tree[1].x/TREE_TILE),floori(tree[1].z/TREE_TILE))] = tree
    _make_patterns()
    for line: PackedVector2Array in course.map_paths():
        _walk(line)
    for x in range(-floori(CORDON_RADIUS/CORDON_STEP),ceili(CORDON_RADIUS/CORDON_STEP)):
        for z in range(-floori(CORDON_RADIUS/CORDON_STEP),ceili(CORDON_RADIUS/CORDON_STEP)):
            var p := CORDON+(Vector2(x,z)+Vector2(_chance(Vector2(x,z),1),_chance(Vector2(x,z),2)))*CORDON_STEP
            if p.distance_to(CORDON) < CORDON_RADIUS:
                _try(p)
    _course = null
    _grounds = {}
    _sites = {}
    _trees = {}
    _commit()

## With `pause` (see commit_sectors of forest_visuals.gd) it takes many frames and has to be awaited. What the
## wheels have pressed stands up again.
func apply_profile(profile: Dictionary, pause := Callable()) -> void:
    var was := [ratio,to_m,detail]
    ratio = profile.get("grass_ratio",GraphicsProfile.GRASS_RATIO)
    to_m = profile.get("grass_to_m",GraphicsProfile.GRASS_TO_M)
    detail = profile.get("forest_detail",false)
    if was != [ratio,to_m,detail] and not _beds.is_empty():
        await _commit(pause)

## How much snow lies, 0..1. It takes the plants from the far ones to the near ones; fully lying it hides all.
func set_snow(amount: float) -> void:
    _snow = amount
    visible = amount < 1.0
    if material != null:
        material.set_shader_parameter("snow_cover",amount)
        material.set_shader_parameter("level_to",to_m*(1.0-smoothstep(0.6,1.0,amount)))

## Presses the plants flat where a wheel has left its track.
func press(at: Vector3) -> void:
    for x in range(floori((at.x-PRESSED)/CELL),floori((at.x+PRESSED)/CELL)+1):
        for z in range(floori((at.z-PRESSED)/CELL),floori((at.z+PRESSED)/CELL)+1):
            for kind in KINDS:
                _press_in([kind,Vector2i(x,z)],at)

func _press_in(key: Array, at: Vector3) -> void:
    if not _batches.has(key):
        return
    var data: PackedFloat32Array = _batches[key][1]
    var upright: PackedFloat32Array = _upright.get(key,data)
    var hit := PackedInt32Array()
    for i in range(0,data.size(),STRIDE):
        if data[i+5] == upright[i+5] and Vector2(data[i+3]-at.x,data[i+11]-at.z).length_squared() < PRESSED*PRESSED:
            hit.append(i)
    if hit.is_empty():
        return
    if not _upright.has(key):
        _upright[key] = data.duplicate()
    for i in hit:
        data[i+5] *= 0.2 # straight down: leaning over they would turn their light side away
    _batches[key][0].buffer = data

func stand_up() -> void:
    for key: Array in _upright:
        _batches[key][1] = _upright[key]
        _batches[key][0].buffer = _upright[key]
    _upright = {}

## Every plant of the profile, for the tests.
func spots() -> Array:
    var found: Array = []
    for key: Array in _batches:
        var data: PackedFloat32Array = _batches[key][1]
        for i in range(0,data.size(),STRIDE):
            var up := Vector3(data[i+1],data[i+5],data[i+9])
            found.append({"kind":key[0],"foot":Vector3(data[i+3],data[i+7],data[i+11]),"height":up.length(),"up":up.normalized(),
                "yaw":atan2(-data[i+8],data[i]),"tint":Color(data[i+16],data[i+17],data[i+18])})
    return found

# ---------------------------------------------------------------------------- where

func _walk(line: PackedVector2Array) -> void:
    var next := 0.0 # metres from the start of the segment
    for i in line.size()-1:
        var way := line[i+1]-line[i]
        var length := way.length()
        way /= length
        while next < length:
            var p := line[i]+way*next
            for side: float in [-1.0,1.0]:
                var further := _chance(p,3 if side > 0.0 else 4)
                _try(p+way.orthogonal()*side*(VERGE+BAND*further*further))
            next += STEP if _course._outer_distance(p.x,p.y) < 0.0 else FAR_STEP
        next -= length

## A group at `p`, or at the foot of a tree close by, if the place allows it.
func _try(p: Vector2) -> void:
    var kind := &"tuft"
    var tile := Vector2i((p/TREE_TILE).floor())
    if _trees.has(tile):
        var tree: Array = _trees[tile]
        _trees.erase(tile)
        p = Vector2(tree[1].x,tree[1].z)
        kind = &"fern" if tree[0] == &"fir" else &"tuft"
    elif _chance(p,5) > 0.62+0.34*sin(p.x*0.21+p.y*0.13)+0.22*sin(p.x*0.07-p.y*0.17+2.0): # meadows and gaps
        return
    if _kept_out(p,kind) or not _find_ground(p):
        return
    _add_group(p,kind)

## True where one of the plants of a group in `p` would stand in the way of something.
func _kept_out(p: Vector2, kind: StringName) -> bool:
    for site: Array in _sites.get(Vector2i((p/SITE_TILE).floor()),[]):
        var beside: Vector2 = ((p-site[0]).rotated(site[1]).abs()-site[2]).max(Vector2.ZERO)
        if beside.length() < (site[4] if kind == &"fern" else site[3]):
            return true
    if p.y > -30.0 and p.y < 385.0 and absf(p.x-_course.center_x(p.y)) < ROAD_CLEAR:
        return true
    if absf(p.y-_course._stream_z(p.x)) < _course.STREAM_HALF+STREAM_CLEAR or _course._road_distance(p) < ROAD_CLEAR:
        return true
    # The links of the map count in it from 4 m on, so that this keeps ROAD_CLEAR from them too.
    if _course.grass_coverage(p.x,p.y) < 0.24+0.5*_chance(p,6):
        return true
    # The corners of the square round the group: no site is narrower than that.
    for corner: Vector2 in [Vector2(-REACH,-REACH),Vector2(REACH,-REACH),Vector2(-REACH,REACH),Vector2(REACH,REACH)]:
        var q := p+corner
        if Layout.feature_mask(q) > 0.0 or WashLayout.footprint(q) or ClayClimb.footprint(q) or TowYardLayout.footprint(q) \
            or TempleLayout.keep_clear(q) or StartRampLayout.keep_clear(q):
            return true
    return false

## Notes what stands beside the roads: signs, stops, unloading places and the buildings outside of the big sites.
func _read_sites() -> void:
    for board: Label3D in _course.find_children("*","Label3D",true,false):
        var face := board.global_basis.z
        # The widest board is 4.2 m.
        _close(Vector2(board.global_position.x,board.global_position.z),atan2(face.x,face.z),Vector2(2.1,0.1),2.0,4.0)
    for stop: Dictionary in BusRoutes.STOPS.values(): # from the end of the bench to the end of the queue
        _close(BusRoutes.queue_point(stop,0)+Vector2(sin(stop.yaw),cos(stop.yaw))*0.2,stop.yaw,Vector2(0.8,2.5),3.0,4.0)
    for stop: Dictionary in Taxi.STOPS:
        _close(stop.park+Vector2(cos(stop.yaw),-sin(stop.yaw))*stop.curb,stop.yaw,Vector2(1.1,1.6),3.0,4.0)
    # The bus crosses from the end of the course to the next road here, where the map draws none.
    var from := Vector2(_course.center_x(_course.SPURS[1][0].y),_course.SPURS[1][0].y)
    var half: Vector2 = (_course.SPURS[1][0]-from)*0.5
    _close(from+half,0.0,half,LANE,LANE)
    for route: Dictionary in HaulRoutes.TRAILER_ROUTES:
        _close(route.center,route.yaw,HaulRoutes.ZONE_SIZE*0.5,2.5,2.5)
    for body: Node in _course.get_children():
        if body.is_in_group("SceneryCollision"):
            var box := (body.get_child(0) as CollisionShape3D).shape as BoxShape3D
            if box != null:
                _close(Vector2(body.position.x,body.position.z),body.rotation.y,Vector2(box.size.x,box.size.z)*0.5,0.6,0.6)

func _close(at: Vector2, yaw: float, half: Vector2, clear: float, clear_of_ferns: float) -> void:
    var site := [at,yaw,half,clear+REACH,clear_of_ferns+REACH]
    var reach: Vector2 = Vector2.ONE*(half.length()+site[4])
    var first := Vector2i(((at-reach)/SITE_TILE).floor())
    var last := Vector2i(((at+reach)/SITE_TILE).floor())
    for x in range(first.x,last.x+1):
        for z in range(first.y,last.y+1):
            _sites.get_or_add(Vector2i(x,z),[]).append(site)

## Height, rise and colour of the ground that is drawn at `p`. False: none was handed over, or it is too steep.
func _find_ground(p: Vector2) -> bool:
    for piece: Array in _grounds.get(Vector2i((p/GROUND_TILE).floor()),[]):
        var width: int = piece[0]
        var rows: PackedFloat32Array = piece[1]
        var row := rows.bsearch(p.y)-1
        if row < 0 or row >= rows.size()-1:
            continue
        var v: PackedVector3Array = piece[2]
        var t := (p.y-rows[row])/(rows[row+1]-rows[row])
        var low := row*width # the last vertex of the row that is west of the point
        var high := low+width-1
        if p.x < lerpf(v[low].x,v[low+width].x,t) or p.x >= lerpf(v[high].x,v[high+width].x,t):
            continue
        while high-low > 1:
            var middle := (low+high)/2
            if p.x < lerpf(v[middle].x,v[middle+width].x,t): high = middle
            else: low = middle
        var a := v[low]
        var b := v[low+1]
        var c := v[low+width]
        var d := v[low+width+1]
        if p.x < lerpf(b.x,c.x,t):
            var rise := (b.y-a.y)/(b.x-a.x)
            _level = Vector3(0.0,rise,(c.y-a.y-rise*(c.x-a.x))/(c.z-a.z))
            _level.x = a.y+_level.y*(p.x-a.x)+_level.z*(p.y-a.z)
        else:
            var rise := (d.y-c.y)/(d.x-c.x)
            _level = Vector3(0.0,rise,(d.y-b.y-rise*(d.x-b.x))/(d.z-b.z))
            _level.x = d.y+_level.y*(p.x-d.x)+_level.z*(p.y-d.z)
        var colors: PackedColorArray = piece[3]
        _tone = colors[low].lerp(colors[low+width],t).lerp(colors[low+1].lerp(colors[low+width+1],t),(p.x-a.x)/(b.x-a.x))
        return _level.y*_level.y+_level.z*_level.z < STEEP
    return false

# ---------------------------------------------------------------------------- what

func _make_patterns() -> void:
    for kind in KINDS:
        _patterns[kind] = []
        var many := FERNS if kind == &"fern" else TUFTS
        for number in PATTERNS:
            var data := PackedFloat32Array()
            var ranks := PackedFloat32Array()
            for i in many:
                var seed_ := Vector2(number*31+i,many)
                var from := _chance(seed_,1)*TAU
                var away := REACH*sqrt((i+_chance(seed_,2))/many)
                var yaw := _chance(seed_,3)*TAU
                var size := _chance(seed_,4)
                var height := lerpf(0.36,0.60,size) if kind == &"fern" else lerpf(0.20,0.45,size)
                var turn := Basis(Vector3.UP,yaw).scaled_local(Vector3.ONE*height)
                var warm := _chance(seed_,5)-0.5 # some more yellow, some darker
                data.append_array(PackedFloat32Array([
                    turn.x.x,turn.y.x,turn.z.x,cos(from)*away,
                    turn.x.y,turn.y.y,turn.z.y,0.0,
                    turn.x.z,turn.y.z,turn.z.z,sin(from)*away,
                    1.0,1.0,1.0,1.0,1.0+0.24*warm,1.0+0.12*warm,0.94-0.16*warm,_chance(seed_,6)]))
                ranks.append((i+_chance(seed_,7))/many)
            _patterns[kind].append([data,ranks])

func _add_group(p: Vector2, kind: StringName) -> void:
    var pattern: Array = _patterns[kind][floori(_chance(p,7)*(PATTERNS-0.001))]
    var key := [kind,Vector2i((p/CELL).floor())]
    if not _beds.has(key):
        _beds[key] = [PackedFloat32Array(),PackedFloat32Array(),AABB(Vector3(p.x,_level.x,p.y),Vector3.ZERO)]
    var bed: Array = _beds[key]
    var data: PackedFloat32Array = bed[0]
    var ranks: PackedFloat32Array = bed[1]
    var tint := _tone.lerp(FERN_GREEN,0.6) if kind == &"fern" else _tone.lerp(GREEN,0.5)
    var group := _chance(p,8)
    var i := data.size()
    data.append_array(pattern[0])
    for rank: float in pattern[1]:
        var x := data[i+3]
        var z := data[i+11]
        data[i+3] = p.x+x
        data[i+7] = _level.x+_level.y*x+_level.z*z
        data[i+11] = p.y+z
        data[i+16] *= tint.r
        data[i+17] *= tint.g
        data[i+18] *= tint.b
        i += STRIDE
        # Half of the groups with half of their plants make a quarter: groups stay groups on a phone.
        var last := maxf(group,rank)
        ranks.append(last*last)
    bed[2] = bed[2].expand(Vector3(p.x,_level.x,p.y))

func _commit(pause := Callable()) -> void:
    var fresh := ShaderMaterial.new()
    fresh.shader = load(SHADER)
    fresh.set_shader_parameter("level_from",0.0)
    fresh.set_shader_parameter("wind_to",Forest.WIND_SHARE*to_m)
    var models := {}
    var scene: Node = (load(MODELS) as PackedScene).instantiate()
    for kind in KINDS:
        models[kind] = (scene.get_node(String(kind)+("_pc" if detail else "")) as MeshInstance3D).mesh
    scene.free()
    var next := {}
    for key: Array in _beds:
        var data := _thinned(_beds[key])
        if data.is_empty():
            continue
        var node := Forest._batch(models[key[0]],data,true)
        node.name = "%s_%d_%d" % [key[0],key[1].x,key[1].y]
        node.material_override = fresh
        # The middles of the groups, with their plants, on ground that may fall away under them.
        var box: AABB = _beds[key][2].grow(REACH*1.7)
        node.multimesh.custom_aabb = box
        node.visibility_range_end = to_m+box.size.length()*0.5
        _fresh.append(node)
        next[key] = [node.multimesh,data]
        if pause.is_valid():
            await pause.call()
    for node in get_children():
        remove_child(node)
        node.free()
    for node in _fresh:
        add_child(node)
    _fresh = []
    _batches = next
    _upright = {}
    material = fresh
    set_snow(_snow)

func _notification(what: int) -> void:
    if what == NOTIFICATION_PREDELETE: # the game ends in the middle of a change
        for node in _fresh:
            node.free()

## The instance data of the plants that the profile keeps.
func _thinned(bed: Array) -> PackedFloat32Array:
    if ratio >= 1.0:
        return bed[0].duplicate() # press() writes into it
    var data := PackedFloat32Array()
    var ranks: PackedFloat32Array = bed[1]
    for i in ranks.size():
        if ranks[i] < ratio:
            data.append_array((bed[0] as PackedFloat32Array).slice(i*STRIDE,(i+1)*STRIDE))
    return data

## 0..1, always the same for a place.
static func _chance(p: Vector2, salt: int) -> float:
    return (hash(Vector3i(roundi(p.x*1000.0),roundi(p.y*1000.0),salt))&0xffff)/65535.0
