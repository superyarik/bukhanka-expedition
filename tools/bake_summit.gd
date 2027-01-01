extends SceneTree
## Bakes art/summit/rock.res, the big rock over the mountain hangar with the road to its top, from the land round it
## and from the line of the road below. Run it after a change of the land or of this file:
## HOME=$(mktemp -d) godot --headless --path . --script res://tools/bake_summit.gd [-- --out=<file.res>]
## Twice the same numbers.
##
## The height is a skin stretched between what is given: the land at the foot, the road, the top and the edge of the
## wall over the gate. Layers of rock cut steps into it. The corners of the faces stand on the edges of these steps,
## so that a face is a whole broken piece of a wall or of a ledge and not a square of some grid.
const Terrain = preload("res://expedition_terrain.gd")
const Data = preload("res://summit_rock.gd")
const Layout = preload("res://summit_layout.gd")
const OUT := "res://art/summit/rock.res"
const SEED := 4803

# The road: legs along z, half circles between them.
const START: Array[Vector2] = [Vector2(437,340.5),Vector2(446,343),Vector2(453,346),Vector2(460,351),Vector2(466,359),Vector2(470,370)]
const LEGS: Array[float] = [470.0,494.0,518.0,542.0,566.0]
const TURNS: Array[Vector2] = [Vector2(482,476),Vector2(506,384),Vector2(530,482),Vector2(554,338)]
const RADIUS := 12.0
const FINISH: Array[Vector2] = [Vector2(566,392),Vector2(568,402),Vector2(574,409),Vector2(584,412)]
const NOSE_X := 455.5        # the road comes out of the gravel here
const HALF := 4.9
const HALF_TURN := 6.0
const TOP := Layout.TOP
const TOP_RADIUS := Layout.TOP_RADIUS
const PEAKS := [[Vector2(606,380),13.0,13.0],[Vector2(593,368),8.5,10.0],[Vector2(619,393),9.0,9.0],[Vector2(624,407),4.0,8.0]] # place, height over the top, radius

# The field of heights that is worked out first.
const GRID := Rect2(430,226,292,342)
const STEP := 2.0
const ROUNDS := 420

# The wall over the gate, from south to north.
const WALL_SOUTH := 317.0
const WALL_NORTH := 366.0
const WALL_X := 478.24       # behind the front of the portal
const PORTAL_HALF := 8.25    # the rock ends under the concrete, which goes to 8.48 m
const WALL_TOP_X := 482.4    # about the line of its edge
## It stands nearly upright: pillars of broken rock, some before and some behind the others. Each: where it begins and
## ends, metres behind the front of the portal, height over the floor, and whether the gap after it goes in like a cleft.
const PILLARS := [
    [318.2,321.4,1.9,18.6,false],[322.9,328.3,-0.4,23.4,false],[329.8,333.2,2.0,25.0,true],[334.9,341.2,0.5,29.4,false],
    [342.5,345.6,1.9,28.6,true],[347.1,353.0,0.2,27.6,false],[354.3,357.2,2.3,24.6,false],[358.5,362.5,-0.1,22.6,false],[363.6,365.8,1.3,18.6,false]]

var rng := RandomNumberGenerator.new()
var crest: Array[Vector3] = []         # edge of the wall: x, height over the floor, z
var upright: Array[Vector3] = []       # the corners in the wall, in the world
var ribs := FastNoiseLite.new()
var rough := FastNoiseLite.new()
var road := PackedVector3Array()
var half := PackedFloat32Array()
var along := PackedVector2Array()
var nx := 0
var nz := 0
var field := PackedFloat32Array()
var road_gap := PackedFloat32Array()   # metres from the line of the road
var road_near := PackedInt32Array()
var levels := PackedFloat32Array()
var places := PackedVector2Array()
var heights := PackedFloat32Array()
var kinds := PackedInt32Array()        # ROCK...
var squares := {}
var left_edge := PackedInt32Array()
var right_edge := PackedInt32Array()
var road_shape := PackedVector2Array()
var top_shape := PackedVector2Array()
var cut := PackedVector2Array()        # in front of the wall, south to north
var foot := PackedVector2Array()
var triangles: Array[PackedInt32Array] = []
var out := Data.new()

enum {ROCK, EDGE, ROAD, FOOT, WALL}

func _initialize() -> void:
    _run.call_deferred()

## Of all that decides the numbers: the code of this file without its comments, the constants of the layout and the land.
## tests/summit.gd compares it with that of the baked file.
static func made_from() -> String:
    var parts := PackedStringArray()
    for line in FileAccess.get_file_as_string("res://tools/bake_summit.gd").split("\n"):
        var code := line.strip_edges()
        if code!="" and not code.begins_with("#"): parts.append(code)
    var numbers: Dictionary = (Layout as Script).get_script_constant_map()
    for title: String in numbers:
        if not numbers[title] is Object: parts.append("%s %s" % [title,numbers[title]])
    var site := Layout.BOUNDS.grow(8.0)
    for x in range(int(site.position.x),int(site.end.x),4):
        for z in range(int(site.position.y),int(site.end.y),4): parts.append("%.2f" % Terrain.land(x,z))
    return "\n".join(parts).sha256_text()

func _run() -> void:
    var to := OUT
    for arg in OS.get_cmdline_user_args():
        if arg.begins_with("--out="): to = arg.trim_prefix("--out=")
    rng.seed = SEED
    ribs.seed = SEED
    ribs.frequency = 1.0/46.0
    ribs.fractal_type = FastNoiseLite.FRACTAL_RIDGED
    ribs.fractal_octaves = 2
    rough.seed = SEED+1
    rough.frequency = 1.0/17.0
    rough.fractal_octaves = 2
    _lay_road()
    _lay_wall()
    _outline()
    _stretch()
    _place_corners()
    _join()
    _paint()
    await _split_front()
    _store()
    DirAccess.make_dir_recursive_absolute(to.get_base_dir())
    print("SAVED ",error_string(ResourceSaver.save(out,to,ResourceSaver.FLAG_COMPRESS))," ",to," ",FileAccess.get_file_as_bytes(to).size()," bytes")
    quit()

func land(x: float,z: float) -> float:
    return Terrain.land(x,z)

# ---------------------------------------------------------------------------- the road

func _lay_road() -> void:
    var line := PackedVector2Array(START)
    for i in TURNS.size():
        var north := i%2==0
        for k in range(0,19):
            var a := PI-PI*k/18.0 if north else PI+PI*k/18.0
            line.append(TURNS[i]+Vector2(cos(a),sin(a))*RADIUS)
    line.append_array(PackedVector2Array(FINISH))
    line = _evenly(line,1.0)
    for round_i in 6:
        var was := line.duplicate()
        for i in range(1,line.size()-1): line[i] = (was[i-1]+was[i]*2.0+was[i+1])*0.25
    line = _evenly(line,1.0)
    while line[0].x<NOSE_X: line.remove_at(0)
    # The grade: half of it in the turns, none at the top.
    var turning := PackedFloat32Array()
    for p in line:
        var near := 99.0
        for c in TURNS: near = minf(near,p.distance_to(c))
        turning.append(1.0 if near<RADIUS+1.2 else 0.0)
    turning = _smooth(turning,10)
    var weight := PackedFloat32Array()
    for i in line.size():
        weight.append((1.0-0.5*turning[i])*clampf((line.size()-1-i)/20.0,0.0,1.0))
    weight = _smooth(weight,6)
    var sum := 0.0
    for w in weight: sum += w
    var low := land(line[0].x,line[0].y)
    var grade := (Layout.TOP_Y-low)/sum
    var h := low
    for i in line.size():
        road.append(Vector3(line[i].x,h,line[i].y))
        half.append(lerpf(HALF,HALF_TURN,turning[i]))
        along.append((line[mini(i+1,line.size()-1)]-line[maxi(i-1,0)]).normalized())
        h += weight[i]*grade
    print("ROAD %d m, from %.2f to %.2f m, at most %.1f %%" % [road.size()-1,road[0].y,road[-1].y,grade*100.0])

func _evenly(line: PackedVector2Array,step: float) -> PackedVector2Array:
    var even := PackedVector2Array([line[0]])
    var left := step
    for i in line.size()-1:
        var a := line[i]
        var length := a.distance_to(line[i+1])
        while left<=length:
            even.append(a.lerp(line[i+1],left/length))
            left += step
        left -= length
    return even

func _smooth(values: PackedFloat32Array,rounds: int) -> PackedFloat32Array:
    for r in rounds:
        var was := values.duplicate()
        for i in values.size(): values[i] = (was[maxi(i-1,0)]+was[i]*2.0+was[mini(i+1,values.size()-1)])*0.25
    return values

## The side of the road at metre i, `off` metres to the right of the way up.
func beside(i: int,off: float) -> Vector2:
    return Vector2(road[i].x,road[i].z)+Vector2(-along[i].y,along[i].x)*off

# ---------------------------------------------------------------------------- the wall over the gate

## The corners of the pillars: each has a left and a right edge, broken two times on the way up. Over a break the rock
## stands back on a ledge or comes forward a little.
func _lay_wall() -> void:
    for k in PILLARS.size():
        var pillar: Array = PILLARS[k]
        var tall: float = pillar[3]
        var breaks := [tall*rng.randf_range(0.34,0.46),tall*rng.randf_range(0.66,0.78)]
        var turn := rng.randf_range(-0.45,0.45) # it does not look straight ahead
        var slant := rng.randf_range(0.4,1.3)*(1.0 if k<4 else -1.0)
        var back := [0.0,rng.randf_range(0.5,0.9),0.0]
        back[2] = back[1]+(rng.randf_range(0.5,0.9) if k%3!=1 else -0.35)
        if k%3==2: back[1] = -0.3
        for side in 2:
            var z: float = pillar[side]
            var at := func(y: float,part: int,lean: float) -> Vector3:
                return Vector3(WALL_X+pillar[2]+back[part]+lean+turn*(side*2-1)+rng.randf_range(-.16,.16),Layout.FLOOR+y,z+rng.randf_range(-.18,.18))
            var skew := rng.randf_range(-0.9,0.9)
            var line: Array[Vector3] = []
            line.append(at.call(breaks[0]*0.5,0,0.05))
            line.append(at.call(breaks[0]+skew,0,0.15))
            line.append(at.call(breaks[0]+skew+rng.randf_range(0.8,1.1),1,0.15))
            line.append(at.call((breaks[0]+breaks[1])*0.5,1,0.3))
            line.append(at.call(breaks[1]-skew,1,0.4))
            line.append(at.call(breaks[1]-skew+rng.randf_range(0.8,1.1),2,0.45))
            if tall-breaks[1]>7.0: line.append(at.call((breaks[1]+tall)*0.5+0.5,2,0.6))
            for p in line:
                if p.x<WALL_X+0.25 and absf(p.z-341.0)<PORTAL_HALF+2.5: p.x = WALL_X+0.25
                if (Vector2(p.z,p.y)-Vector2(341.0,Layout.FLOOR+1.5)).length()>PORTAL_HALF+1.1: upright.append(p)
            # The edge is broken off aslant and lies further back.
            crest.append(Vector3(WALL_X+maxf(pillar[2]+back[2],0.0)+rng.randf_range(1.3,2.4),tall+slant*(side*2-1),z))
        if pillar[4]: # the cleft after it
            var z: float = (pillar[1]+PILLARS[k+1][0])*0.5
            var low: float = minf(tall,PILLARS[k+1][3])-0.6
            var deep: float = maxf(pillar[2],PILLARS[k+1][2])+1.9
            for part: float in [0.18,0.38,0.58,0.78]:
                var p := Vector3(WALL_X+deep+part*0.8,Layout.FLOOR+low*part,z+rng.randf_range(-.15,.15))
                if (Vector2(p.z,p.y)-Vector2(341.0,Layout.FLOOR+1.5)).length()>PORTAL_HALF+1.1: upright.append(p)
            crest.append(Vector3(WALL_X+deep+1.4,lerpf(crest[-1].y,PILLARS[k+1][3],0.5)-1.3,z))

# ---------------------------------------------------------------------------- the foot

func _outline() -> void:
    var ends := _wall_ends()
    cut.append(Vector2(400,ends[0][0].z))
    for at: Vector3 in ends[0]: cut.append(Vector2(at.x,at.z))
    for c in crest: cut.append(Vector2(c.x,c.z))
    for k in range(ends[1].size()-1,-1,-1): cut.append(Vector2(ends[1][k].x,ends[1][k].z))
    cut.append(Vector2(400,ends[1][0].z))
    const MIDDLE := Vector2(562,401)
    var corners: Array[float] = []
    for i in 64:
        var a := TAU*i/64.0
        var r := 117.0+10.0*sin(3.0*a+.6)+6.0*sin(5.0*a+1.9)+27.0*absf(sin(a))
        r += 15.0*(ribs.get_noise_2d(cos(a)*95.0+300.0,sin(a)*95.0)-0.1)+rng.randf_range(-4.5,4.5)
        corners.append(r)
    for i in 64:
        var a := TAU*i/64.0
        var p := MIDDLE+Vector2(cos(a),sin(a))*corners[i]
        if p.y<WALL_SOUTH and p.y>286.0: p.x = maxf(p.x,lerpf(470.0,464.0,(WALL_SOUTH-p.y)/31.0)) # clear of the lookout and its stones
        p.x = minf(p.x,Terrain.WORLD_BOUNDS.end.x-24.0)
        foot.append(p)
    var k := 0
    while k<foot.size(): # no side longer than 7 m
        var b := foot[(k+1)%foot.size()]
        if foot[k].distance_to(b)>7.0: foot.insert(k+1,(foot[k]+b)*0.5+(b-foot[k]).orthogonal().normalized()*rng.randf_range(-0.8,0.8))
        else: k += 1

## On the rock: inside of its foot and not before the gate, or on the first metres of the road.
func inside(p: Vector2) -> bool:
    return (Geometry2D.is_point_in_polygon(p,foot) and not before_gate(p)) or on_start(p)

## Metres from the outline.
func to_foot(p: Vector2) -> float:
    var best := INF
    for k in foot.size(): best = minf(best,p.distance_squared_to(Geometry2D.get_closest_point_to_segment(p,foot[k],foot[(k+1)%foot.size()])))
    for k: int in [0,cut.size()-2]: best = minf(best,p.distance_squared_to(Geometry2D.get_closest_point_to_segment(p,cut[k],cut[k+1])))
    return sqrt(best)

func before_gate(p: Vector2) -> bool:
    return Geometry2D.is_point_in_polygon(p,cut)

func on_start(p: Vector2) -> bool:
    var near := INF
    for i in START_METRES: near = minf(near,p.distance_to(Vector2(road[i].x,road[i].z))-half[i])
    return near<SHOULDER-0.05
const START_METRES := 36
const SHOULDER := 2.7        # metres from the edge of the road to the next corners of the rock

# ---------------------------------------------------------------------------- the skin

func _stretch() -> void:
    nx = int(GRID.size.x/STEP)+1
    nz = int(GRID.size.y/STEP)+1
    field.resize(nx*nz)
    road_gap.resize(nx*nz)
    road_gap.fill(99.0)
    road_near.resize(nx*nz)
    for i in road.size():
        var mid := Vector2i(roundi((road[i].x-GRID.position.x)/STEP),roundi((road[i].z-GRID.position.y)/STEP))
        for dz in range(-15,16):
            for dx in range(-15,16):
                var at := Vector2i(mid.x+dx,mid.y+dz)
                if at.x<0 or at.y<0 or at.x>=nx or at.y>=nz: continue
                var gap := Vector2(GRID.position.x+at.x*STEP-road[i].x,GRID.position.y+at.y*STEP-road[i].z).length()
                if gap<road_gap[at.y*nx+at.x]:
                    road_gap[at.y*nx+at.x] = gap
                    road_near[at.y*nx+at.x] = i
    var free := PackedInt32Array()
    for j in nz:
        for i in nx:
            var k := j*nx+i
            var p := GRID.position+Vector2(i,j)*STEP
            if road_gap[k]<half[road_near[k]] and road_near[k]>12:
                field[k] = road[road_near[k]].y
            elif p.distance_to(TOP)<TOP_RADIUS:
                field[k] = Layout.TOP_Y
            elif not inside(p):
                field[k] = land(p.x,p.y)
                if p.y>WALL_SOUTH and p.y<WALL_NORTH and p.x>WALL_TOP_X-4.0 and p.x<500.0: field[k] = Layout.FLOOR+22.0
            elif p.y>WALL_SOUTH and p.y<WALL_NORTH and p.x<WALL_TOP_X+4.0:
                field[k] = Layout.FLOOR+_crest_at(p.y)
            else:
                field[k] = lerpf(land(p.x,p.y),100.0,0.4)
                free.append(k)
    for r in ROUNDS:
        for k in free:
            field[k] += ((field[k-1]+field[k+1]+field[k-nx]+field[k+nx])*0.25-field[k])*1.86
    # Ribs and gullies, and the peaks beside the top.
    for k in free:
        var p := GRID.position+Vector2(k%nx,k/nx)*STEP
        var away := clampf((road_gap[k]-half[road_near[k]])/9.0,0.0,1.0)*clampf((p.distance_to(TOP)-TOP_RADIUS)/9.0,0.0,1.0)
        away *= clampf((p-Vector2(492,341)).length()/22.0-0.6,0.0,1.0)
        var rise := clampf((field[k]-land(p.x,p.y))/14.0,0.0,1.0)
        field[k] += away*rise*(9.0*(ribs.get_noise_2dv(p)-0.1)+3.0*rough.get_noise_2dv(p))
        for peak: Array in PEAKS: field[k] = maxf(field[k],_peak(peak,p))
        field[k] = maxf(field[k],land(p.x,p.y)+0.4)
    var y := 4.0
    while y<150.0:
        levels.append(y)
        y += rng.randf_range(6.0,10.5)

## Steep round the peak, which stands at the edge of the top like the back of a chair.
func _peak(peak: Array,p: Vector2) -> float:
    var d: float = p.distance_to(peak[0])/peak[2]
    return Layout.TOP_Y+peak[1]*(1.0-1.2*maxf(minf(d,1.4)-0.3,0.0))-2.7*peak[2]*maxf(d-1.4,0.0)

func _crest_at(z: float) -> float:
    for i in crest.size()-1:
        if z<=crest[i+1].z: return lerpf(crest[i].y,crest[i+1].y,clampf((z-crest[i].z)/(crest[i+1].z-crest[i].z),0.0,1.0))
    return crest[-1].y

func skin(p: Vector2) -> float:
    var g := (p-GRID.position)/STEP
    var i := clampi(int(g.x),0,nx-2)
    var j := clampi(int(g.y),0,nz-2)
    var u := clampf(g.x-i,0.0,1.0)
    var v := clampf(g.y-j,0.0,1.0)
    var k := j*nx+i
    return lerpf(lerpf(field[k],field[k+1],u),lerpf(field[k+nx],field[k+nx+1],u),v)

func rise(p: Vector2) -> Vector2:
    return Vector2(skin(p+Vector2(2.5,0))-skin(p-Vector2(2.5,0)),skin(p+Vector2(0,2.5))-skin(p-Vector2(0,2.5)))/5.0

## The layers lie a little askew.
func dip(p: Vector2) -> float:
    return (p.x-560.0)*0.055-(p.y-400.0)*0.03

## How much of the steps is there: loose stones lie at the foot, and flat ground has none.
func stepped(p: Vector2) -> float:
    return smoothstep(3.0,11.0,skin(p)-land(p.x,p.y))*smoothstep(0.25,0.6,rise(p).length())

## The skin with its steps: `place` in a layer runs from 0 to 1, the wall takes the last third.
func carve(p: Vector2) -> float:
    var y := skin(p)
    var q := y+dip(p)
    for k in levels.size()-1:
        if q<levels[k+1]:
            var thick := levels[k+1]-levels[k]
            var f := (q-levels[k])/thick
            var g := f*0.35 if f<0.66 else lerpf(0.231,1.0,(f-0.66)/0.34)
            return lerpf(y,levels[k]+thick*g-dip(p),stepped(p))
    return y

# ---------------------------------------------------------------------------- the corners

func add(p: Vector2,y: float,kind: int,clear := 0.0) -> int:
    if clear>0.0 and nearest(p,clear)<clear: return -1
    var key := Vector2i((p/8.0).floor())
    squares.get_or_add(key,[]).append(places.size())
    places.append(p)
    heights.append(y)
    kinds.append(kind)
    return places.size()-1

func nearest(p: Vector2,reach: float) -> float:
    var best := reach
    for x in range(floori((p.x-reach)/8.0),floori((p.x+reach)/8.0)+1):
        for z in range(floori((p.y-reach)/8.0),floori((p.y+reach)/8.0)+1):
            for i: int in squares.get(Vector2i(x,z),[]): best = minf(best,p.distance_to(places[i]))
    return best

## The same for a corner at the height `y`: on a wall corners may stand closer, seen from above.
func crowded(p: Vector2,y: float,clear: float) -> bool:
    for x in range(floori((p.x-clear)/8.0),floori((p.x+clear)/8.0)+1):
        for z in range(floori((p.y-clear)/8.0),floori((p.y+clear)/8.0)+1):
            for i: int in squares.get(Vector2i(x,z),[]):
                var flat := p.distance_squared_to(places[i])
                if flat<4.4 or flat+0.3*pow(y-heights[i],2.0)<clear*clear: return true
    return false

func to_road(p: Vector2) -> float:
    var i := clampi(roundi((p.x-GRID.position.x)/STEP),0,nx-1)
    var j := clampi(roundi((p.y-GRID.position.y)/STEP),0,nz-1)
    if road_gap[j*nx+i]>28.0: return 28.0
    var near: int = road_near[j*nx+i]
    var best := INF
    for m in range(maxi(near-5,0),mini(near+6,road.size())): best = minf(best,p.distance_to(Vector2(road[m].x,road[m].z))-half[m])
    return best

func road_y(i: int,p: Vector2) -> float:
    return lerpf(land(p.x,p.y)-0.14,road[i].y,smoothstep(0.0,13.0,i))

func _place_corners() -> void:
    # The road: rows across it, closer in the turns.
    var rows := PackedInt32Array()
    var i := 0
    while i<road.size():
        rows.append(i)
        i += 3 if half[i]>HALF+0.3 or i<16 else 4
    if rows[-1]!=road.size()-1: rows.append(road.size()-1)
    for row in rows:
        for part: float in [-1.0,-0.36,0.0,0.36,1.0]:
            var p := beside(row,half[row]*part)
            var id := add(p,road_y(row,p),EDGE if absf(part)==1.0 else ROAD)
            if part==-1.0: left_edge.append(id)
            if part==1.0: right_edge.append(id)
    for id in left_edge: road_shape.append(places[id])
    for k in range(right_edge.size()-1,-1,-1): road_shape.append(places[right_edge[k]])
    # The top.
    for k in 30:
        var a := TAU*k/30.0
        var p := TOP+Vector2(cos(a),sin(a))*(TOP_RADIUS+rng.randf_range(-0.7,0.5))
        top_shape.append(p)
        if to_road(p)>1.5: add(p,Layout.TOP_Y,EDGE)
    for k in 200:
        var p := TOP+Vector2(rng.randf_range(-1,1),rng.randf_range(-1,1))*TOP_RADIUS
        if p.distance_to(TOP)<TOP_RADIUS-3.5 and to_road(p)>2.5: add(p,Layout.TOP_Y+rng.randf_range(-.04,.04),ROAD,6.0)
    for peak: Array in PEAKS: # a broken stump, not a point
        var turn := rng.randf()*TAU
        for ring: Array in [[3,0.16,0.26],[6,0.52,0.74]]:
            for k: int in ring[0]:
                var p: Vector2 = peak[0]+Vector2.from_angle(turn+TAU*(k+rng.randf_range(-.2,.2))/ring[0])*peak[2]*rng.randf_range(ring[1],ring[2])
                if p.distance_to(TOP)>TOP_RADIUS+1.8: add(p,maxf(_peak(peak,p)+rng.randf_range(-1.6,0.9)*peak[1]/10.0,skin(p)-1.0),ROCK,1.9)
    # The edge of the wall over the gate and its two ends, down to the ground.
    for c in crest: add(Vector2(c.x,c.z),Layout.FLOOR+c.y,WALL)
    for side: Array in _wall_ends():
        for at: Vector3 in side: add(Vector2(at.x,at.z),at.y,WALL)
    # The foot.
    for k in foot.size():
        if before_gate(foot[k]) or on_start(foot[k]): continue
        add(foot[k],land(foot[k].x,foot[k].y)-1.5,FOOT)
    for k in range(1,12): # along the south end of the wall out to the foot
        var p := cut[1]-Vector2(3.6*k,0)
        if Geometry2D.is_point_in_polygon(p,foot): add(p,land(p.x,p.y)-1.5,FOOT,2.0)
    # Beside the road: the cut above it and the wall under it. Pillars stand close to it, niches go back.
    for side: float in [-1.0,1.0]:
        var at := 1
        var pillar := 0
        while at<road.size()-4:
            var here := at
            pillar += 1
            at += rng.randi_range(4,6)
            var back := rng.randf_range(0.0,0.5) if pillar%3!=2 else rng.randf_range(1.6,3.2)
            var p := beside(here,side*(half[here]+SHOULDER+(back if here>START_METRES else 0.0)))
            if to_road(p)<SHOULDER-0.25: continue
            if here<START_METRES and (not Geometry2D.is_point_in_polygon(p,foot) or before_gate(p)): # the bank of the first metres
                add(p,land(p.x,p.y)-1.5,FOOT,1.5)
                continue
            if not inside(p) or p.distance_to(TOP)<TOP_RADIUS+2.0 or to_foot(p)<2.0: continue
            var far := skin(beside(here,side*(half[here]+9.0)))-road[here].y
            var y := carve(p)
            if here<34 and side<0.0: y = minf(road[here].y-0.4,land(p.x,p.y)-0.6)
            elif far>3.0: y = road[here].y+minf(far*0.8,9.5)*(rng.randf_range(0.55,1.0) if pillar%3!=2 else rng.randf_range(0.1,0.5))
            elif far< -2.0: y = road[here].y+maxf(far*0.55,-7.0)*rng.randf_range(0.55,1.1)
            else: y = clampf(y,road[here].y-0.4,road[here].y+0.9)
            add(p,y,ROCK,3.0)
    # The edges of the layers: a corner at the foot of a wall and one over it.
    var tries: Array[Vector3] = []
    for j in nz-1:
        for n in nx-1:
            var k := j*nx+n
            var p := GRID.position+Vector2(n,j)*STEP
            var q := field[k]+dip(p)
            for to: Vector2 in [Vector2(STEP,0),Vector2(0,STEP)]:
                var q2 := field[k+1 if to.x>0.0 else k+nx]+dip(p+to)
                for level in levels.size()-1:
                    var edge := lerpf(levels[level],levels[level+1],0.83)
                    if (q-edge)*(q2-edge)<0.0: tries.append(Vector3(p.x+to.x*(edge-q)/(q2-q),level,p.y+to.y*(edge-q)/(q2-q)))
    for k in range(tries.size()-1,0,-1): # in a mixed order, so that no row of the grid comes first
        var other := rng.randi_range(0,k)
        var t := tries[k]
        tries[k] = tries[other]
        tries[other] = t
    for t in tries:
        var p := Vector2(t.x,t.z)
        if stepped(p)<0.35: continue
        var up := rise(p)
        if up.length()<0.3: continue
        var steep := up.length()
        up = up.normalized()
        p += up*rng.randf_range(-0.9,0.9)
        var thick := levels[int(t.y)+1]-levels[int(t.y)]
        var lean := clampf(rng.randf_range(0.16,0.28)*thick/steep,0.5,1.5)
        var toe := p-up*lean
        var crest := p+up*lean
        if crowded(p,skin(p),4.5) or not inside(toe) or not inside(crest) or to_foot(toe)<3.0 or to_road(toe)<SHOULDER+1.0 or to_road(crest)<SHOULDER+1.0: continue
        if p.distance_to(TOP)<TOP_RADIUS+4.5 or _near_wall(p)<4.0: continue
        var middle := lerpf(levels[int(t.y)],levels[int(t.y)+1],0.62)-dip(p)
        var tall := thick*rng.randf_range(0.34,0.44)*stepped(p)
        var shift := rng.randf_range(-.35,.35)
        add(toe,middle-tall+shift,ROCK)
        add(crest,middle+tall+shift,ROCK)
    # What is still empty.
    for k in 26000:
        var p := GRID.position+Vector2(rng.randf()*GRID.size.x,rng.randf()*GRID.size.y)
        var loose := 1.0-smoothstep(3.0,11.0,skin(p)-land(p.x,p.y))
        var clear := lerpf(5.2,4.2,loose)
        if crowded(p,skin(p),clear) or to_road(p)<SHOULDER+1.2 or p.distance_to(TOP)<TOP_RADIUS+3.0 or _near_wall(p)<4.0 or not inside(p): continue
        if loose>0.0 and to_foot(p)<3.0: continue
        add(p,maxf(carve(p)+rng.randf_range(-0.35,0.35)+loose*rng.randf_range(-0.9,0.9),land(p.x,p.y)+rng.randf_range(0.0,0.8)),ROCK)
    # Nothing of the rock hangs into the hall behind the gate.
    for k in places.size():
        if kinds[k]==ROCK and absf(places[k].y-341.0)<14.0 and places[k].x<514.0: heights[k] = maxf(heights[k],Layout.FLOOR+13.0)

## The two ends of the wall, from the ground up to its edge, without the edge itself.
func _wall_ends() -> Array:
    var ends := []
    for end: Array in [[Vector3(479.0,land(479,WALL_SOUTH-0.6)-1.2,WALL_SOUTH-0.6),crest[0]],[Vector3(478.6,land(478.6,WALL_NORTH+0.8)-1.2,WALL_NORTH+0.8),crest[-1]]]:
        var top: Vector3 = end[1]+Vector3(0,Layout.FLOOR,0)
        var line: Array[Vector3] = []
        for k in 3:
            var t: float = [0.0,0.38,0.72][k]
            var p: Vector3 = end[0].lerp(top,t)
            line.append(p+Vector3(0.0 if k==0 else [0.0,0.5,-0.3][k],0,0))
        ends.append(line)
    return ends

func _near_wall(p: Vector2) -> float:
    if p.y<WALL_SOUTH-5.0 or p.y>WALL_NORTH+5.0: return 99.0
    var best := 99.0
    for i in range(1,cut.size()-2): best = minf(best,p.distance_to(Geometry2D.get_closest_point_to_segment(p,cut[i],cut[i+1])))
    return best

# ---------------------------------------------------------------------------- the faces

func _join() -> void:
    var origin := Vector2(560,400)
    var near := PackedVector2Array()
    for p in places: near.append(p-origin)
    var tri := Geometry2D.triangulate_delaunay(near)
    for t in range(0,tri.size(),3):
        var a := tri[t]
        var b := tri[t+1]
        var c := tri[t+2]
        var mid := (places[a]+places[b]+places[c])/3.0
        var on_road := Geometry2D.is_point_in_polygon(mid,road_shape) or Geometry2D.is_point_in_polygon(mid,top_shape)
        if not on_road and not inside(mid): continue
        # Under the ground: between corners of the foot, and the one that reaches past the gravel before the gate.
        if kinds[a]==FOOT and kinds[b]==FOOT and kinds[c]==FOOT or places[a].distance_to(places[b])>30.0 or places[b].distance_to(places[c])>30.0: continue
        if (places[b]-places[a]).cross(places[c]-places[a])<0.0:
            var s := b
            b = c
            c = s
        triangles.append(PackedInt32Array([a,b,c,1 if on_road else 0]))
    print("CORNERS %d, faces %d" % [places.size(),triangles.size()])
    for r in 8:
        var turned := _turn_edges()
        if turned==0: break
        print("TURNED %d edges" % turned)

func corner(i: int) -> Vector3:
    return Vector3(places[i].x,heights[i],places[i].y)

static func sharpest(a: Vector3,b: Vector3,c: Vector3) -> float:
    return minf((b-a).angle_to(c-a),minf((a-b).angle_to(c-b),(a-c).angle_to(b-c)))

## Two faces of rock that lie nearly in one plane get the better of the two edges between them.
func _turn_edges() -> int:
    var of := {}
    for t in triangles.size():
        for k in 3:
            var a := triangles[t][k]
            var b := triangles[t][(k+1)%3]
            of.get_or_add(Vector2i(mini(a,b),maxi(a,b)),[]).append(t)
    var turned := 0
    var done := {}
    for edge: Vector2i in of:
        var two: Array = of[edge]
        if two.size()!=2 or done.has(two[0]) or done.has(two[1]) or triangles[two[0]][3]==1 or triangles[two[1]][3]==1: continue
        var a := edge.x
        var b := edge.y
        var c := _third(two[0],edge)
        var d := _third(two[1],edge)
        var side1 := (places[d]-places[c]).cross(places[a]-places[c])
        var side2 := (places[d]-places[c]).cross(places[b]-places[c])
        if side1*side2>=-0.02: continue # not convex seen from above
        var off1 := _misfit(a,b)
        var off2 := _misfit(c,d)
        var fits := off1>=0.0 and off2>=0.0 and off2<off1-0.5
        var n1 := (corner(b)-corner(a)).cross(corner(c)-corner(a)).normalized()
        var n2 := (corner(d)-corner(a)).cross(corner(b)-corner(a)).normalized()
        if not fits and n1.dot(n2)<0.82: continue
        var now := minf(sharpest(corner(a),corner(b),corner(c)),sharpest(corner(a),corner(b),corner(d)))
        var then := minf(sharpest(corner(c),corner(d),corner(a)),sharpest(corner(c),corner(d),corner(b)))
        if (then<0.12 if fits else then<now+0.03 or (off1>=0.0 and off2>off1+0.6)): continue
        for pair: Array in [[two[0],a],[two[1],b]]:
            var f := PackedInt32Array([c,d,pair[1],0])
            if (places[f[1]]-places[f[0]]).cross(places[f[2]]-places[f[0]])<0.0: f = PackedInt32Array([d,c,pair[1],0])
            triangles[pair[0]] = f
            done[pair[0]] = true
        turned += 1
    return turned

## How far the middle of an edge is from the steps of the skin; less than 0 where a corner has a height of its own.
func _misfit(a: int,b: int) -> float:
    if kinds[a]!=ROCK or kinds[b]!=ROCK or absf(heights[a]-carve(places[a]))>1.6 or absf(heights[b]-carve(places[b]))>1.6: return -1.0
    return absf((heights[a]+heights[b])*0.5-carve((places[a]+places[b])*0.5))

func _third(t: int,edge: Vector2i) -> int:
    for k in 3:
        if triangles[t][k]!=edge.x and triangles[t][k]!=edge.y: return triangles[t][k]
    return -1

# ---------------------------------------------------------------------------- the wall over the gate

## Seen from the gravel: its faces are laid out across the wall and not from above. [three corners, ...]
func _wall() -> PackedVector3Array:
    var ends := _wall_ends()
    var rim: Array[Vector3] = [] # round the wall: the foot northwards with the gate in it, up, the edge southwards, down
    rim.append(ends[0][0])
    var feet := func(first: int,last: int) -> void:
        for k in range(first,last):
            for side in 2:
                var z: float = PILLARS[k][side]
                if absf(z-341.0)>PORTAL_HALF+1.0 and z>WALL_SOUTH+2.0 and z<WALL_NORTH-2.0: rim.append(Vector3(WALL_X+PILLARS[k][2],land(WALL_X,z)-1.2,z))
    feet.call(0,4)
    rim.append(Vector3(WALL_X,Layout.FLOOR-0.6,341.0-PORTAL_HALF))
    for k in range(1,14):
        var a := PI*k/14.0
        rim.append(Vector3(WALL_X,Layout.FLOOR+1.54+sin(a)*(5.38+1.25),341.0-cos(a)*PORTAL_HALF))
    rim.append(Vector3(WALL_X,Layout.FLOOR-0.6,341.0+PORTAL_HALF))
    feet.call(4,PILLARS.size())
    rim.append_array(ends[1])
    for k in range(crest.size()-1,-1,-1): rim.append(crest[k]+Vector3(0,Layout.FLOOR,0))
    for k in range(ends[0].size()-1,0,-1): rim.append(ends[0][k])
    var shape := PackedVector2Array()
    for p in rim: shape.append(_upright(p))
    var all: Array[Vector3] = rim.duplicate()
    for p in upright:
        var gap := INF
        for o in rim: gap = minf(gap,_upright(o).distance_to(_upright(p)))
        if gap>0.8 and Geometry2D.is_point_in_polygon(_upright(p),shape): all.append(p)
    for k in 4000: # what is still empty: the middle of the broad faces
        var z := rng.randf_range(WALL_SOUTH,WALL_NORTH)
        var p := Vector3(0,Layout.FLOOR+rng.randf_range(1.5,30.0),z)
        if not Geometry2D.is_point_in_polygon(_upright(p),shape): continue
        var gap := INF
        var sum := 0.0
        var mean := 0.0
        for o in all:
            var far := _upright(o).distance_to(_upright(p))
            gap = minf(gap,far)
            sum += pow(far,-3.0)
            mean += o.x*pow(far,-3.0)
        if gap<2.1: continue
        p.x = maxf(mean/sum+rng.randf_range(-.5,.5),WALL_X+0.25)
        all.append(p)
    var flat := PackedVector2Array()
    for p in all: flat.append(_upright(p))
    var tri := Geometry2D.triangulate_delaunay(flat)
    var faces := PackedVector3Array()
    var sides := {}
    for t in range(0,tri.size(),3):
        var mid := (flat[tri[t]]+flat[tri[t+1]]+flat[tri[t+2]])/3.0
        if not Geometry2D.is_point_in_polygon(mid,shape): continue
        var a := all[tri[t]]
        var b := all[tri[t+1]]
        var c := all[tri[t+2]]
        for k in 3: sides[Vector2i(mini(tri[t+k],tri[t+(k+1)%3]),maxi(tri[t+k],tri[t+(k+1)%3]))] = true
        if (c-a).cross(b-a).x>0.0: faces.append_array([a,c,b]) # a face looks to -X
        else: faces.append_array([a,b,c])
    for k in rim.size():
        var o := (k+1)%rim.size()
        if not sides.has(Vector2i(mini(k,o),maxi(k,o))): printerr("WALL: open between ",rim[k]," and ",rim[o])
    for p in all: wall_corners.append(p)
    return faces
var wall_corners := PackedVector3Array()

## A place in the wall as the faces are joined there: lower than it is, so that the faces stand upright.
func _upright(p: Vector3) -> Vector2:
    return Vector2(p.z-341.0,(p.y-60.0)*0.45)

## How far a place lies behind the rest of the wall round it.
func _recess(at: Vector3) -> float:
    var sum := 0.0
    var mean := 0.0
    for o in wall_corners:
        if absf(o.z-at.z)>6.0 or absf(o.y-at.y)>6.0: continue
        sum += 1.0
        mean += o.x
    return at.x-mean/sum if sum>0.0 else 0.0

# ---------------------------------------------------------------------------- what stands on it

## A block with crooked sides: `at` is the middle of its foot. Its foot is not drawn.
func _block(at: Vector3,turn: Basis,size: Vector3,crooked: float) -> PackedVector3Array:
    var v: Array[Vector3] = []
    for y: float in [0.0,1.0]:
        for c: Vector2 in [Vector2(-.5,-.5),Vector2(.5,-.5),Vector2(.5,.5),Vector2(-.5,.5)]:
            var shrink := 1.0-0.16*y
            v.append(at+turn*(Vector3(c.x*size.x*shrink,y*size.y,c.y*size.z*shrink)+size*crooked*Vector3(rng.randf_range(-1,1),rng.randf_range(-.6,.6)*y,rng.randf_range(-1,1))))
    var faces := PackedVector3Array()
    for q: Array in [[0,1,5,4],[1,2,6,5],[2,3,7,6],[3,0,4,7],[4,5,6,7]]:
        for t: Array in [[q[0],q[1],q[2]],[q[0],q[2],q[3]]]:
            var a := v[t[0]]
            var b := v[t[1]]
            var c := v[t[2]]
            if (c-a).cross(b-a).dot((a+b+c)/3.0-(at+turn*Vector3(0,size.y*.5,0)))<0.0: faces.append_array([a,c,b])
            else: faces.append_array([a,b,c])
    return faces

var look := {} # three corners -> the colour of the face
var surface := {} # square of 8 m -> faces, to stand things on

func _height(p: Vector2) -> float:
    for t: PackedInt32Array in surface.get(Vector2i((p/8.0).floor()),[]):
        var a := places[t[0]]
        var b := places[t[1]]
        var c := places[t[2]]
        var d := (b-a).cross(c-a)
        var u := (p-a).cross(c-a)/d
        var v := (b-a).cross(p-a)/d
        if u>=-0.001 and v>=-0.001 and u+v<=1.001: return heights[t[0]]+(heights[t[1]]-heights[t[0]])*u+(heights[t[2]]-heights[t[0]])*v
    return land(p.x,p.y)

## Where the ground falls away beside the road: for each metre and side.
func _needs_edge(i: int,side: float) -> bool:
    if i<9 or i>road.size()-12: return false
    var drop := 0.0
    for off: float in [2.6,4.0,6.0]: drop = maxf(drop,road[i].y-_height(beside(i,side*(half[i]+off))))
    return drop>1.3

func _edge_stones() -> Array:
    var stones := []
    for side: float in [-1.0,1.0]:
        var wanted := PackedFloat32Array()
        for i in road.size(): wanted.append(1.0 if _needs_edge(i,side) else 0.0)
        wanted = _smooth(wanted,6)
        var i := 0
        while i<road.size()-3:
            if wanted[i+1]<0.45:
                i += 1
                continue
            var ends: Array[Vector3] = []
            for k: int in [i,i+2,i+3]:
                var p := beside(k,side*(half[k]-0.42))
                ends.append(Vector3(p.x,road_y(k,p),p.y))
            stones.append(_edge_stone(ends[0],ends[1]))
            _strip(ends[0],ends[2],Vector2(-along[i].y,along[i].x)*side)
            i += 3
    # Round the top, where the road does not come in and the crags do not stand.
    const RIM := TOP_RADIUS-1.3
    const COUNT := 42
    for k in COUNT:
        var ends: Array[Vector3] = []
        var fall := 0.0
        var way := 99.0
        for turn: float in [0.0,0.72,1.0]:
            var out_way := Vector2.from_angle(TAU*(k+turn)/COUNT)
            var p := TOP+out_way*RIM
            ends.append(Vector3(p.x,Layout.TOP_Y,p.y))
            way = minf(way,to_road(p))
            for off: float in [2.6,4.5]: fall = maxf(fall,Layout.TOP_Y-_height(TOP+out_way*(TOP_RADIUS+off)))
        if fall<1.0 or way<0.4: continue
        stones.append(_edge_stone(ends[0],ends[1]))
        _strip(ends[0],ends[2],Vector2.from_angle(TAU*(k+0.5)/COUNT))
    return stones

func _edge_stone(a: Vector3,b: Vector3) -> PackedVector3Array:
    var turn := Basis.looking_at((b-a).normalized())*Basis(Vector3.UP,rng.randf_range(-.05,.05))
    return _block((a+b)*.5-Vector3(0,.12,0),turn,Vector3(rng.randf_range(.50,.66),rng.randf_range(.76,.94),rng.randf_range(1.75,2.3)),.05)

## What holds a car is the whole line of the stones, not the stones one by one.
func _strip(a: Vector3,b: Vector3,outward: Vector2) -> void:
    var v: Array[Vector3] = []
    for p: Vector3 in [a,b]:
        for o: Vector2 in [Vector2(-.26,-.2),Vector2(-.26,.9),Vector2(.26,.9),Vector2(.26,-.2)]: v.append(p+Vector3(outward.x*o.x,o.y,outward.y*o.x))
    for k in 3: out.loose_faces.append_array([v[k],v[k+1],v[k+5],v[k],v[k+5],v[k+4]])

func _foot_blocks() -> Array:
    var blocks := []
    var spots: Array[Vector2] = []
    for k in 4000:
        if spots.size()>=46: break
        var p := foot[rng.randi_range(0,foot.size()-1)]+Vector2(rng.randf_range(-13,13),rng.randf_range(-13,13))
        var q := Vector2i((p/8.0).floor())
        if p.x>Terrain.WORLD_BOUNDS.end.x-12.0 or to_road(p)<6.0 or (p.x<480.0 and p.y<385.0) or (p.y>300.0 and p.y<372.0 and p.x<479.0): continue
        var near := false
        for s in spots: near = near or s.distance_to(p)<4.0
        if near: continue
        var y := _height(p)
        if y-land(p.x,p.y)>9.0: continue
        spots.append(p)
        var size := pow(rng.randf(),2.2)*3.2+1.0
        var turn := Basis(Vector3.UP,rng.randf()*TAU)*Basis(Vector3.RIGHT,rng.randf_range(-.3,.3))*Basis(Vector3.BACK,rng.randf_range(-.3,.3))
        var block := _block(Vector3(p.x,y-size*.32,p.y),turn,Vector3(size*rng.randf_range(.9,1.5),size*rng.randf_range(.8,1.15),size*rng.randf_range(.8,1.2)),.12)
        # All four corners of its foot go into the ground. Beside the rock its triangles are wide and lie up to half a
        # metre under land(). Where a block would hang over a ledge there is none.
        var feet := Array(block)
        feet.sort_custom(func(a: Vector3,b: Vector3) -> bool: return a.y<b.y)
        var air := 0.0
        for low: Vector3 in feet.slice(0,12):
            var at := Vector2(low.x,low.z)
            air = maxf(air,low.y+0.05-(_height(at) if Geometry2D.is_point_in_polygon(at,foot) else land(at.x,at.y)-0.5))
        if air>size*.35: continue
        for i in block.size(): block[i].y -= air
        blocks.append(block)
    # A cairn on the top, for the flag.
    for k in 6:
        var p := Layout.CAIRN+Vector2.from_angle(k*TAU/5.0)*(0.75 if k<5 else 0.0)
        blocks.append(_block(Vector3(p.x,Layout.TOP_Y-.1+(0.0 if k<5 else .62),p.y),Basis(Vector3.UP,rng.randf()*TAU),Vector3(rng.randf_range(.9,1.25),rng.randf_range(.6,.85),rng.randf_range(.8,1.1)),.10))
    return blocks

# ---------------------------------------------------------------------------- colours, and into the file

# The colours of the rock that stood here before, a third darker than the gravel.
const DARK := Color("#4a4941")
const PALE := Color("#8b8672")
const MOSS := Color("#5b6043")
const STONE := Color("#8f856c")
const TRODDEN := Color("#796c54")  # the gravel of the road is darker and warmer than that before the gate

const DRY := -1.0 # no water, and no snow on the walls (ground_surface.gdshaderinc)
var parts := {} # square of the chunk -> [places, normals, colours, masks]

func _put(faces: PackedVector3Array,paint: Callable,rock: float) -> void:
    for t in range(0,faces.size(),3):
        var mid := (faces[t]+faces[t+1]+faces[t+2])/3.0
        var n := (faces[t+2]-faces[t]).cross(faces[t+1]-faces[t]).normalized()
        var part: Array = _part(mid)
        for k in 3:
            part[0].append(faces[t+k])
            part[1].append(n)
            part[2].append(paint.call(faces[t+k],n,t/3))
            part[3].append(Vector2(DRY,rock))

func _part(mid: Vector3) -> Array:
    var key := Vector2i(clampi(int((mid.x-452.0)/104.0),0,1),clampi(int((mid.z-246.0)/97.0),0,2))
    if key.y==0: key.x = 0 # the two small ones in the north
    if not parts.has(key): parts[key] = [PackedVector3Array(),PackedVector3Array(),PackedColorArray(),PackedVector2Array()]
    return parts[key]

func _rock_tint(at: Vector3,n: Vector3,tone: float) -> Color:
    var q := at.y+dip(Vector2(at.x,at.z))
    var layer := 0
    while layer<levels.size()-2 and levels[layer+1]<q: layer += 1
    var band := 0.46+0.30*sin(layer*2.4+1.0)+tone
    var color := DARK.lerp(PALE,clampf(band,0.0,1.0))
    return color.lerp(MOSS,clampf((n.y-0.70)*2.3,0.0,0.62))

func _paint() -> void:
    for t in triangles:
        var low := places[t[0]].min(places[t[1]]).min(places[t[2]])
        var high := places[t[0]].max(places[t[1]]).max(places[t[2]])
        for x in range(floori(low.x/8.0),floori(high.x/8.0)+1):
            for z in range(floori(low.y/8.0),floori(high.y/8.0)+1): surface.get_or_add(Vector2i(x,z),[]).append(t)
    # How much a corner lies in a hollow: dark there, pale on the edges.
    var sum := PackedFloat32Array()
    var count := PackedFloat32Array()
    var normal := PackedVector3Array()
    sum.resize(places.size())
    count.resize(places.size())
    normal.resize(places.size())
    for t in triangles:
        var n := (corner(t[2])-corner(t[0])).cross(corner(t[1])-corner(t[0]))
        for k in 3:
            for o in [1,2]:
                var a := corner(t[k])
                var b := corner(t[(k+o)%3])
                sum[t[k]] += (b.y-a.y)/a.distance_to(b)
                count[t[k]] += 1.0
            if t[3]==1: normal[t[k]] += n
    # The road first: its faces come first in the file too.
    var road_faces := PackedVector3Array()
    var rock_faces := PackedVector3Array()
    var thin := 0
    for t in triangles:
        var a := corner(t[0])
        var b := corner(t[1])
        var c := corner(t[2])
        if (c-a).cross(b-a).y<0.0:
            var s := b
            b = c
            c = s
            t = PackedInt32Array([t[0],t[2],t[1],t[3]])
        (road_faces if t[3]==1 else rock_faces).append_array([a,b,c])
        if t[3]==0 and sharpest(a,b,c)<deg_to_rad(9.0): thin += 1
        var n := (c-a).cross(b-a).normalized()
        var part := _part((a+b+c)/3.0)
        var painted: int = part[2].size()
        var tone := rng.randf_range(-.13,.13)
        for k in 3:
            var at := corner(t[k])
            part[0].append(at)
            if t[3]==1:
                part[1].append(normal[t[k]].normalized())
                var off := 99.0
                var metre := 0
                for m in road.size():
                    var gap := Vector2(road[m].x-at.x,road[m].z-at.z).length()
                    if gap<off:
                        off = gap
                        metre = m
                # Worn wheel tracks and a dark edge; on the first metres it is still the gravel of the land.
                var worn := smoothstep(8.0,26.0,metre)
                part[2].append(Layout.gravel(places[t[k]]).lerp(TRODDEN,worn*0.62).darkened(worn*0.15*exp(-pow((off-1.0)/0.55,2.0))).lerp(DARK,worn*0.28 if kinds[t[k]]==EDGE else 0.0))
                part[3].append(Vector2.ZERO)
            else:
                part[1].append(n)
                var hollow := sum[t[k]]/count[t[k]]
                var color := _rock_tint((a+b+c)/3.0,n,tone)
                color = color.darkened(clampf(hollow*0.6,0.0,0.34)) if hollow>0.0 else color.lightened(clampf(-hollow*0.2,0.0,0.12))
                if kinds[t[k]]==FOOT: color = color.lerp(Terrain._ground_color(at.x,at.z) if to_road(places[t[k]])>6.0 else Layout.gravel(places[t[k]]),0.7)
                part[2].append(color)
                part[3].append(Vector2(DRY,1))
        look[Vector3i(t[0],t[1],t[2])] = (part[2][painted]+part[2][painted+1]+part[2][painted+2])*(1.0/3.0)
    out.road_corners = road_faces.size()
    var wall := _wall()
    var tones := PackedFloat32Array()
    for k in wall.size()/3: tones.append(rng.randf_range(-.13,.13))
    _put(wall,func(at: Vector3,n: Vector3,k: int) -> Color: 
        var deep := _recess(at)
        return _rock_tint((wall[k*3]+wall[k*3+1]+wall[k*3+2])/3.0,n,tones[k]-0.10).darkened(clampf(deep*0.19,0.0,0.45)).lightened(clampf(-deep*0.05,0.0,0.09)),1.0)
    rock_faces.append_array(wall)
    out.faces = road_faces+rock_faces
    var stones := _edge_stones()
    for stone: PackedVector3Array in stones:
        var tone := rng.randf_range(-.06,.08)
        _put(stone,func(at: Vector3,n: Vector3,k: int) -> Color: return STONE.lightened(maxf(tone,0.0)).darkened(maxf(-tone,0.0)),0.6)
    var blocks := _foot_blocks()
    for block: PackedVector3Array in blocks:
        var tone := rng.randf_range(-.1,.2)
        _put(block,func(at: Vector3,n: Vector3,k: int) -> Color: return DARK.lerp(PALE,0.5+tone).lerp(MOSS,clampf((n.y-.7)*1.4,0.0,.4)),1.0)
        out.loose_faces.append_array(block)
    print("FACES road %d, rock %d (wall %d, thin %d), edge stones %d, blocks %d" % [road_faces.size()/3,rock_faces.size()/3,wall.size()/3,thin,stones.size(),blocks.size()])

const FRONT := Vector2i(-1,-1) # the key of what is seen from before the gate: the first of the chunks

## Before the gate the wall covers most of the rock. What the camera can see from there is a chunk of its own, and the
## others are not drawn at all (summit.gd): the phone would reckon thousands of corners behind the wall.
func _split_front() -> void:
    var hull := CollisionShape3D.new()
    hull.shape = ConcavePolygonShape3D.new()
    hull.shape.backface_collision = true
    hull.shape.set_faces(out.faces)
    var body := StaticBody3D.new()
    body.add_child(hull)
    root.add_child(body)
    await physics_frame
    await physics_frame
    var space := root.world_3d.direct_space_state
    var eyes := PackedVector3Array()
    var box := Layout.BEFORE_GATE
    for i in 21:
        for j in 12:
            var p := Vector2(box.position.x+box.size.x*i/20.0,box.position.z+box.size.z*j/11.0)
            var low := _height(p)+1.0
            for k in 4: eyes.append(Vector3(p.x,lerpf(low,maxf(low,box.end.y),k/3.0),p.y))
    for x: float in [480.0,486.0,494.0,503.0]:
        for z: float in [-7.5,0.0,7.5]:
            for y: float in [1.2,4.0,6.9]: eyes.append(Vector3(x,Layout.FLOOR+y,341.0+z))
    var ray := PhysicsRayQueryParameters3D.new()
    var front := [PackedVector3Array(),PackedVector3Array(),PackedColorArray(),PackedVector2Array()]
    for key: Vector2i in parts:
        var back := [PackedVector3Array(),PackedVector3Array(),PackedColorArray(),PackedVector2Array()]
        var at: PackedVector3Array = parts[key][0]
        for t in range(0,at.size(),3):
            var n := (at[t+2]-at[t]).cross(at[t+1]-at[t]).normalized()
            var spots := PackedVector3Array()
            var fine := clampi(ceili(maxf(at[t].distance_to(at[t+1]),maxf(at[t].distance_to(at[t+2]),at[t+1].distance_to(at[t+2])))/3.0),2,7)
            for i in fine:
                for j in fine-i:
                    var u := (i+0.2)/(fine-0.4)
                    var v := (j+0.2)/(fine-0.4)
                    spots.append(at[t]*(1.0-u-v)+at[t+1]*u+at[t+2]*v+n*0.03)
            var seen := false
            for eye in eyes:
                if n.dot(eye-at[t])<=0.0: continue
                ray.from = eye
                for spot in spots:
                    ray.to = spot
                    seen = space.intersect_ray(ray).is_empty()
                    if seen: break
                if seen: break
            for list in 4: (front if seen else back)[list].append_array(parts[key][list].slice(t,t+3))
        parts[key] = back
    parts[FRONT] = front
    body.free()

func _store() -> void:
    _far_body()
    out.made_from = made_from()
    out.road = road
    out.half = half
    out.outline = foot
    _list_faces()
    var total := 0
    var keys := parts.keys()
    keys.sort()
    for key: Vector2i in keys:
        var arrays := []
        arrays.resize(Mesh.ARRAY_MAX)
        arrays[Mesh.ARRAY_VERTEX] = parts[key][0]
        arrays[Mesh.ARRAY_NORMAL] = parts[key][1]
        arrays[Mesh.ARRAY_COLOR] = parts[key][2]
        arrays[Mesh.ARRAY_TEX_UV2] = parts[key][3]
        out.chunks.append(_shared(arrays))
        total += parts[key][0].size()/3
        print("CHUNK %s %d faces, %d corners" % [key,parts[key][0].size()/3,out.chunks[-1][Mesh.ARRAY_VERTEX].size()])
    _shades()
    var tallest := 0.0
    for p in out.faces: tallest = maxf(tallest,p.y)
    print("DRAWN %d faces, highest %.1f m" % [total,tallest])

## The shadow of the sun reaches 35 m on a phone: there a piece of 100 m would be drawn into it whole.
func _shades() -> void:
    const SIDE := 28.0
    var cells := {}
    for key: Vector2i in parts:
        var at: PackedVector3Array = parts[key][0]
        for t in range(0,at.size(),3):
            if parts[key][3][t].x!=DRY: continue # the road lies on the rock: its shadow is nowhere
            var mid := (at[t]+at[t+1]+at[t+2])/3.0
            var cell := Vector2i((Vector2(mid.x,mid.z)/SIDE).floor())
            if cell.x<18 and cell.y>10 and cell.y<14: cell = Vector2i.ZERO # round the gate one piece: a van before it has all of them in reach
            if not cells.has(cell): cells[cell] = [{},PackedVector3Array(),PackedInt32Array()]
            var piece: Array = cells[cell]
            for k in 3:
                if not piece[0].has(at[t+k]):
                    piece[0][at[t+k]] = piece[1].size()
                    piece[1].append(at[t+k])
                piece[2].append(piece[0][at[t+k]])
    var order := cells.keys()
    order.sort()
    var most := 0
    for cell: Vector2i in order:
        var arrays := []
        arrays.resize(Mesh.ARRAY_MAX)
        arrays[Mesh.ARRAY_VERTEX] = cells[cell][1]
        arrays[Mesh.ARRAY_INDEX] = cells[cell][2]
        out.shades.append(arrays)
        most = maxi(most,cells[cell][2].size()/3)
    print("SHADES %d, at most %d faces" % [order.size(),most])

## Corners that are the same in everything are stored once.
func _shared(arrays: Array) -> Array:
    var seen := {}
    var index := PackedInt32Array()
    var small := [PackedVector3Array(),PackedVector3Array(),PackedColorArray(),PackedVector2Array()]
    for i in arrays[Mesh.ARRAY_VERTEX].size():
        var key := [arrays[Mesh.ARRAY_VERTEX][i],arrays[Mesh.ARRAY_NORMAL][i],arrays[Mesh.ARRAY_COLOR][i],arrays[Mesh.ARRAY_TEX_UV2][i]]
        if not seen.has(key):
            seen[key] = small[0].size()
            for k in 4: small[k].append(key[k])
        index.append(seen[key])
    arrays[Mesh.ARRAY_VERTEX] = small[0]
    arrays[Mesh.ARRAY_NORMAL] = small[1]
    arrays[Mesh.ARRAY_COLOR] = small[2]
    arrays[Mesh.ARRAY_TEX_UV2] = small[3]
    arrays[Mesh.ARRAY_INDEX] = index
    return arrays

## The rock as it is seen from behind the view distance. Of its corners those are taken one after the other that the
## faces so far miss by most; round it lies the hill down to where the haze takes it.
func _far_body() -> void:
    const CORNERS := 420
    var at := PackedVector2Array()
    var y := PackedFloat32Array()
    for k in range(0,foot.size(),3):
        if before_gate(foot[k]): continue
        at.append(foot[k])
        y.append(land(foot[k].x,foot[k].y)-0.5)
    for c in crest:
        at.append(Vector2(c.x,c.z))
        y.append(Layout.FLOOR+c.y)
    for z: float in [WALL_SOUTH-0.6,329.0,341.0,353.0,WALL_NORTH+0.8]:
        at.append(Vector2(WALL_X-0.3,z))
        y.append(land(WALL_X,z)-0.5)
    # Both edges of the road and of the top: the line of the road is what one knows this rock by.
    var metres := PackedInt32Array()
    var metre := 14
    while metre<road.size()-16:
        metres.append(metre)
        metre += 8 if half[metre]>HALF+0.3 else 23
    metres.append(road.size()-16)
    var way_first := at.size()
    for m in metres:
        for side: float in [-1.0,1.0]:
            at.append(beside(m,side*(half[m]+0.6)))
            y.append(road[m].y)
    for k in 9:
        var p := TOP+Vector2.from_angle(TAU*(k+0.5)/9.0)*(TOP_RADIUS+0.5)
        if to_road(p)<4.0: continue
        at.append(p)
        y.append(Layout.TOP_Y)
    var way_end := at.size()
    var free := PackedInt32Array()
    for i in places.size():
        if kinds[i]==ROCK and to_road(places[i])>2.0 and places[i].distance_to(TOP)>TOP_RADIUS+1.0: free.append(i)
    var origin := Vector2(560,400)
    var tri := PackedInt32Array()
    const ROUNDS_FAR := 14
    for r in ROUNDS_FAR+1:
        var near := PackedVector2Array()
        for p in at: near.append(p-origin)
        tri = Geometry2D.triangulate_delaunay(near)
        if r==ROUNDS_FAR: break
        var squares_of := {}
        for t in range(0,tri.size(),3):
            var low := (at[tri[t]].min(at[tri[t+1]]).min(at[tri[t+2]])/16.0).floor()
            var high := (at[tri[t]].max(at[tri[t+1]]).max(at[tri[t+2]])/16.0).floor()
            for x in range(int(low.x),int(high.x)+1):
                for z in range(int(low.y),int(high.y)+1): squares_of.get_or_add(Vector2i(x,z),[]).append(t)
        var worst := {} # face -> [miss, corner]
        for i in free:
            var p := places[i]
            for t: int in squares_of.get(Vector2i((p/16.0).floor()),[]):
                var a := at[tri[t]]
                var b := at[tri[t+1]]
                var c := at[tri[t+2]]
                var d := (b-a).cross(c-a)
                var u := (p-a).cross(c-a)/d
                var v := (b-a).cross(p-a)/d
                if u<0.0 or v<0.0 or u+v>1.0: continue
                var miss := absf(heights[i]-(y[tri[t]]+(y[tri[t+1]]-y[tri[t]])*u+(y[tri[t+2]]-y[tri[t]])*v))
                if minf(p.distance_to(a),minf(p.distance_to(b),p.distance_to(c)))<4.0: miss *= 0.3
                if not worst.has(t) or worst[t][0]<miss: worst[t] = [miss,i]
                break
        var list := worst.values()
        list.sort_custom(func(a: Array,b: Array) -> bool: return a[0]>b[0])
        for k in mini(ceili(float(CORNERS-at.size())/(ROUNDS_FAR-r)),list.size()):
            at.append(places[list[k][1]])
            y.append(heights[list[k][1]])
    var faces := [PackedVector3Array(),PackedVector3Array(),PackedColorArray(),PackedVector2Array()]
    var hill := 0
    # The hill first: it is the part that lets the sky through.
    const SIDES := 22
    const RINGS := [[0.0,1.0],[30.0,1.0],[80.0,0.55],[150.0,0.0]]
    var middle := Vector2(Layout.FAR_MIDDLE.x,Layout.FAR_MIDDLE.z)
    for k in SIDES:
        for ring in RINGS.size()-1:
            var four: Array[Vector3] = []
            var tints: Array[Color] = []
            for c: Array in [[k,ring],[k+1,ring],[k+1,ring+1],[k,ring+1]]:
                var way := Vector2.from_angle(TAU*float(c[0]%SIDES)/SIDES)
                var edge := 60.0
                while edge<170.0 and Geometry2D.is_point_in_polygon(middle+way*(edge+3.0),foot): edge += 2.0
                var p: Vector2 = middle+way*(edge+RINGS[c[1]][0]-3.0)
                four.append(Vector3(p.x,land(p.x,p.y)-0.8,p.y))
                var tint := Color(0,0,0)
                for o: Vector2 in [Vector2(-7,-5),Vector2(6,-8),Vector2(5,7),Vector2(-6,8)]: tint += Terrain._ground_color(p.x+o.x,p.y+o.y)*0.25
                tints.append(Color(tint,RINGS[c[1]][1]))
            for t: Array in [[0,1,2],[0,2,3]]: hill += _far_face(faces,four[t[0]],four[t[1]],four[t[2]],[tints[t[0]],tints[t[1]],tints[t[2]]],0.0)
    for t in range(0,tri.size(),3):
        var mid := (at[tri[t]]+at[tri[t+1]]+at[tri[t+2]])/3.0
        var wall := mid.x>WALL_X-1.5 and mid.y>WALL_SOUTH-1.0 and mid.y<WALL_NORTH+1.0
        if not wall and not on_start(mid) and not Geometry2D.is_point_in_polygon(mid,foot): continue
        var three: Array[Vector3] = []
        for k in 3: three.append(Vector3(at[tri[t+k]].x,y[tri[t+k]],at[tri[t+k]].y))
        var tint := Color(0,0,0)
        var count := 0
        for u: Array in [[.34,.33,.33],[.6,.2,.2],[.2,.6,.2],[.2,.2,.6],[.45,.45,.1],[.1,.45,.45],[.45,.1,.45]]:
            var p := at[tri[t]]*float(u[0])+at[tri[t+1]]*float(u[1])+at[tri[t+2]]*float(u[2])
            var under := _look_at(p)
            if under.a==0.0: continue
            tint += under
            count += 1
        var tall := maxf(y[tri[t]],maxf(y[tri[t+1]],y[tri[t+2]]))-land(mid.x,mid.y)>3.0
        tint = tint*(1.0/count) if count>0 else (DARK.lerp(PALE,0.36) if wall or tall else Terrain._ground_color(mid.x,mid.y))
        if tall: tint *= Color(0.95,0.99,1.06) # with the shadows of the ledges, which it does not have
        if mini(tri[t],mini(tri[t+1],tri[t+2]))>=way_first and maxi(tri[t],maxi(tri[t+1],tri[t+2]))<way_end and (to_road(mid)<0.5 or mid.distance_to(TOP)<TOP_RADIUS): tint = Layout.gravel(mid).lerp(TRODDEN,0.62)
        tint.a = 1.0
        _far_face(faces,three[0],three[1],three[2],[tint,tint,tint],0.0)
    # The gate: a ring of concrete and the dark in it.
    for arch: Array in [[8.4,8.3,Color("#8d8674"),1.0],[7.0,6.9,Color("#26251f"),2.0]]:
        var line: Array[Vector3] = []
        for k in 7:
            var a := PI*k/6.0
            line.append(Vector3(Layout.Hangar.MOUTH.x-0.7,Layout.FLOOR+(arch[1]*sin(a) if k>0 and k<6 else -0.5),341.0-cos(a)*arch[0]))
        for k in range(1,6): _far_face(faces,line[0],line[k],line[k+1],[arch[2],arch[2],arch[2]],arch[3])
    var arrays := []
    arrays.resize(Mesh.ARRAY_MAX)
    var reach := 0.0
    for k in faces[0].size():
        faces[0][k] -= Layout.FAR_MIDDLE
        reach = maxf(reach,faces[0][k].length())
    arrays[Mesh.ARRAY_VERTEX] = faces[0]
    arrays[Mesh.ARRAY_NORMAL] = faces[1]
    arrays[Mesh.ARRAY_COLOR] = faces[2]
    arrays[Mesh.ARRAY_TEX_UV] = faces[3]
    out.far_body = arrays
    print("FAR %d faces, %d of them hill, %.0f m round its middle" % [faces[0].size()/3,hill,reach])

func _far_face(to: Array,a: Vector3,b: Vector3,c: Vector3,tints: Array,on_top: float) -> int:
    var n := (c-a).cross(b-a).normalized()
    if (n.x>0.0 if on_top>0.0 else n.y<0.0):
        n = -n
        to[0].append_array([a,c,b])
        to[2].append_array(PackedColorArray([tints[0],tints[2],tints[1]]))
    else:
        to[0].append_array([a,b,c])
        to[2].append_array(PackedColorArray(tints))
    to[1].append_array([n,n,n])
    to[3].append_array([Vector2(on_top,0),Vector2(on_top,0),Vector2(on_top,0)])
    return 1

## The colour of the near rock at a place; nothing beside it.
func _look_at(p: Vector2) -> Color:
    for t: PackedInt32Array in surface.get(Vector2i((p/8.0).floor()),[]):
        var a := places[t[0]]
        var d := (places[t[1]]-a).cross(places[t[2]]-a)
        var u := (p-a).cross(places[t[2]]-a)/d
        var v := (places[t[1]]-a).cross(p-a)/d
        if u>=-0.001 and v>=-0.001 and u+v<=1.001:
            var key := Vector3i(t[0],t[1],t[2])
            return look[key] if look.has(key) else look[Vector3i(t[0],t[2],t[1])]
    return Color(0,0,0,0)

func _list_faces() -> void:
    var low := Vector2(INF,INF)
    var high := -low
    for p in out.faces:
        low = low.min(Vector2(p.x,p.z))
        high = high.max(Vector2(p.x,p.z))
    out.corner = low.floor()
    out.across = ceili((high.x-out.corner.x)/Layout.CELL)+1
    var deep := ceili((high.y-out.corner.y)/Layout.CELL)+1
    var lists: Array[PackedInt32Array] = []
    lists.resize(out.across*deep)
    for square in lists.size():
        var middle := out.corner+(Vector2(square%out.across,square/out.across)+Vector2(.5,.5))*Layout.CELL
        var best := 16.0
        var metre := -1
        for i in road.size():
            var gap := middle.distance_to(Vector2(road[i].x,road[i].z))
            if gap<best:
                best = gap
                metre = i
        out.road_at.append(metre)
    for t in range(0,out.faces.size(),3):
        var a := Vector2(out.faces[t].x,out.faces[t].z)-out.corner
        var b := Vector2(out.faces[t+1].x,out.faces[t+1].z)-out.corner
        var c := Vector2(out.faces[t+2].x,out.faces[t+2].z)-out.corner
        var first := Vector2i((a.min(b).min(c)/Layout.CELL).floor())
        var last := Vector2i((a.max(b).max(c)/Layout.CELL).floor())
        for z in range(first.y,last.y+1):
            for x in range(first.x,last.x+1):
                # Of the squares round a face only those that it touches.
                var box := PackedVector2Array([Vector2(x,z)*Layout.CELL,Vector2(x+1,z)*Layout.CELL,Vector2(x+1,z+1)*Layout.CELL,Vector2(x,z+1)*Layout.CELL])
                if Geometry2D.intersect_polygons(box,PackedVector2Array([a,b,c])).size()>0: lists[z*out.across+x].append(t)
    for list in lists:
        out.starts.append(out.listed.size())
        out.listed.append_array(list)
    out.starts.append(out.listed.size())
    print("LISTED %.1f faces in a square of %d m" % [float(out.listed.size())/maxi(1,lists.filter(func(l: PackedInt32Array) -> bool: return not l.is_empty()).size()),Layout.CELL])
