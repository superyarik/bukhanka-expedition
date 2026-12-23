extends Node3D
## Live axles of the stock van: a beam between the two wheel hubs, the differential housing to the
## right of the centre, and a propeller shaft to the transfer case in the body model. One mesh and
## one draw call per axle. Add it to the body skin: the skin banks in flight and hides on the 8×8.
## `setup` makes the beams follow the wheels of a driven van, `park` poses them once for a parked one.
const MobileQuality = preload("res://mobile_quality.gd")
const CyberFlight = preload("res://cyber_flight.gd")
const HUB := 0.74 # half the track: the hub centres in axle coordinates
const BEAM := 0.60 # half the beam; the wheel's inner face is at 0.58
const TUBE := 0.048 # beam tube radius
const DIFF_X := 0.19 # the housing is right of the centre on both axles
const DIFF_RADIUS := 0.155
const SEAM := 0.012 # the flange of the housing halves stands this far out
const AXLE_Z := 1.15
## Where the shafts enter the transfer case, in body coordinates. The case is part of
## `art/bukhanka_body.glb` (x 0.05..0.29, y -0.09..0.16, z -0.26..0.16), see
## `art/tools/strip_static_axles.py`.
const PINS: Array[Vector3] = [Vector3(DIFF_X,0.02,-0.22),Vector3(DIFF_X,0.02,0.12)]
## Shaft length from the beam axis; a little longer than the longest reach, so the far end stays
## inside the case over the whole suspension travel.
const SHAFT: Array[float] = [0.975,1.07]
const SEGMENTS := 12
static var _meshes: Array[ArrayMesh] = []
static var _paint: StandardMaterial3D

var beams: Array[MeshInstance3D] = []
var car: Vehicle
var flight: CyberFlight
var left: Array[Wheel] = []
var right: Array[Wheel] = []

func _init() -> void:
    name = "Axles"
    for i in 2:
        var beam := MeshInstance3D.new()
        beam.name = "FrontAxle" if i==0 else "RearAxle"
        beam.mesh = mesh(i)
        add_child(beam)
        beams.append(beam)

func _ready() -> void:
    # A node with `_process` starts processing on its own; only a driven van needs it.
    set_process(is_instance_valid(car))

## Follows the wheels of `vehicle`; `hover` is the `CyberFlight` node. The wheels of the first
## two axles of the stock solver are taken once, so a later swap to the 8×8 does not matter.
func setup(vehicle: Vehicle, hover: CyberFlight) -> void:
    car = vehicle
    flight = hover
    left = [car.front_left_wheel,car.rear_left_wheel]
    right = [car.front_right_wheel,car.rear_right_wheel]
    # After the wheels have moved their visuals in this frame.
    process_priority = 100
    if MobileQuality.wanted():
        for beam in beams:
            beam.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
    set_process(true)
    _follow()

## A parked van: both beams at the height of its wheel centres, in body coordinates. No shadows:
## the van stands under a roof.
func park(hub_y: float) -> void:
    for i in 2:
        var z := -AXLE_Z if i==0 else AXLE_Z
        beams[i].cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
        beams[i].transform = pose(i,Vector3(-HUB,hub_y,z),Vector3(HUB,hub_y,z))

func _process(_dt: float) -> void:
    _follow()

func _follow() -> void:
    if not is_visible_in_tree():
        return
    # 1 on the ground; in flight the axles draw back into the transfer case while the wheels
    # fold, and are gone before the wheels lie flat.
    var grown := 1.0
    if flight.active:
        grown = 1.0-smoothstep(0.05,0.75,smoothstep(0.0,CyberFlight.FOLDED,flight.gear_tuck))
    var skin := get_parent_node_3d()
    var into_skin := (car.global_transform.affine_inverse()*skin.global_transform).affine_inverse()
    for i in 2:
        var beam := beams[i]
        beam.visible = grown>0.02
        if not beam.visible:
            continue
        var a := into_skin*_hub(left[i])
        var b := into_skin*_hub(right[i])
        var placed := pose(i,a,b)
        if grown<1.0:
            placed = Transform3D(placed.basis.scaled(Vector3.ONE*grown),PINS[i]+(placed.origin-PINS[i])*grown)
        beam.transform = placed

## Centre of the drawn wheel in car coordinates. On the ground it hangs straight below the wheel's
## place: the steering angle must not reach the beam, not even through the one degree of camber
## of the suspension ray. In flight `CyberFlight` poses the wheel itself.
func _hub(wheel: Wheel) -> Vector3:
    if flight.active:
        return wheel.transform*wheel.wheel_node.position
    return wheel.position+Vector3(0,wheel.wheel_node.position.y,0)

## Beam `index` (0 front, 1 rear) between the hub centres `a` (left) and `b` (right): the middle of
## the beam is between the hubs and it tilts with their height difference. It never turns with the
## steering, because only the hub centres are used. The whole axle is turned about the beam so that
## its propeller shaft points at the transfer case; the beam and the housing are round about that
## axis, so only the shaft is seen to swing.
static func pose(index: int, a: Vector3, b: Vector3) -> Transform3D:
    var middle := (a+b)*0.5
    var along := (b-a).normalized()
    var reach := PINS[index]-(middle+along*DIFF_X)
    var shaft := (reach-along*reach.dot(along)).normalized()
    if index==1:
        shaft = -shaft # the rear mesh carries its shaft along -Z
    return Transform3D(Basis(along,shaft.cross(along),shaft),middle)

static func paint() -> StandardMaterial3D:
    if _paint==null:
        _paint = StandardMaterial3D.new()
        # The name puts the axles under the mud coat of `VanGrime.add_gear`.
        _paint.resource_name = "steel dark"
        _paint.albedo_color = Color("#2c302e")
        _paint.metallic = 0.35
        _paint.roughness = 0.58
    return _paint

## The axle in its own coordinates: the beam along X with the hubs at x ±HUB, the propeller shaft
## along +Z on the front axle (0) and along -Z on the rear one (1). Built once and shared.
static func mesh(index: int) -> ArrayMesh:
    if _meshes.is_empty():
        for i in 2:
            _meshes.append(_build(i))
    return _meshes[index]

static func _build(index: int) -> ArrayMesh:
    var points := PackedVector3Array()
    var normals := PackedVector3Array()
    var order := PackedInt32Array()
    var across := Transform3D.IDENTITY
    _lathe(points,normals,order,across,[Vector2(-BEAM,TUBE),Vector2(BEAM,TUBE)],false,false)
    # The tube swells towards the housing on both sides.
    _lathe(points,normals,order,across,[Vector2(DIFF_X-0.27,TUBE),Vector2(DIFF_X-0.10,0.078)],false,false)
    _lathe(points,normals,order,across,[Vector2(DIFF_X+0.10,0.078),Vector2(DIFF_X+0.27,TUBE)],false,false)
    var ball: Array[Vector2] = []
    for step in 9:
        var angle := PI*step/8.0
        ball.append(Vector2(DIFF_X-0.125*cos(angle),DIFF_RADIUS*sin(angle)))
    _lathe(points,normals,order,across,ball,false,false)
    # The bolted seam of the two housing halves.
    _lathe(points,normals,order,across,[Vector2(DIFF_X-0.014,DIFF_RADIUS+SEAM),Vector2(DIFF_X+0.014,DIFF_RADIUS+SEAM)],true,true)
    for side: float in [-1.0,1.0]:
        if index==0:
            # Steering knuckle balls: the front wheels turn about them.
            var knuckle: Array[Vector2] = []
            for step in 7:
                var angle := PI*step/6.0
                knuckle.append(Vector2(side*0.585-0.088*cos(angle),0.088*sin(angle)))
            _lathe(points,normals,order,across,knuckle,false,false)
        else:
            # Brake backing plates just inside the rear wheels.
            var inner := minf(side*0.545,side*0.58)
            _lathe(points,normals,order,across,[Vector2(inner,0.15),Vector2(inner+0.035,0.15)],true,true)
    # Pinion nose, flange and propeller shaft with a joint at each end, towards the transfer case.
    var way := 1.0 if index==0 else -1.0
    var fore := Transform3D(Basis(Vector3(0,0,way),Vector3(way,0,0),Vector3.UP),Vector3(DIFF_X,0,0))
    var far := SHAFT[index]
    _lathe(points,normals,order,fore,[Vector2(0.09,0.088),Vector2(0.225,0.056)],false,false)
    _lathe(points,normals,order,fore,[Vector2(0.225,0.066),Vector2(0.245,0.066)],true,true)
    _lathe(points,normals,order,fore,[Vector2(0.245,0.043),Vector2(0.315,0.043)],false,true)
    _lathe(points,normals,order,fore,[Vector2(0.315,0.029),Vector2(far-0.07,0.029)],false,false)
    _lathe(points,normals,order,fore,[Vector2(far-0.07,0.043),Vector2(far,0.043)],true,true)
    var arrays := []
    arrays.resize(Mesh.ARRAY_MAX)
    arrays[Mesh.ARRAY_VERTEX] = points
    arrays[Mesh.ARRAY_NORMAL] = normals
    arrays[Mesh.ARRAY_INDEX] = order
    var made := ArrayMesh.new()
    made.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
    made.surface_set_material(0,paint())
    return made

## A body of revolution about the X axis of `frame`. `profile` holds (place along the axis, radius)
## with the place growing; the normals are smooth along it. The caps close the first and last ring.
static func _lathe(points: PackedVector3Array, normals: PackedVector3Array, order: PackedInt32Array, frame: Transform3D, profile: Array[Vector2], cap_first: bool, cap_last: bool) -> void:
    var first := points.size()
    var rows := profile.size()
    var ring := SEGMENTS+1
    for row in rows:
        # Outward slope: the average of the two profile segments that meet here.
        var before := profile[row]-profile[maxi(row-1,0)]
        var after := profile[mini(row+1,rows-1)]-profile[row]
        var slope := Vector2(-before.y,before.x).normalized()+Vector2(-after.y,after.x).normalized()
        slope = slope.normalized()
        for step in ring:
            var angle := TAU*step/SEGMENTS
            var out := Vector3(0,cos(angle),sin(angle))
            points.append(frame*(Vector3(profile[row].x,0,0)+out*profile[row].y))
            normals.append(frame.basis*(Vector3(slope.x,0,0)+out*slope.y).normalized())
    for row in rows-1:
        for step in SEGMENTS:
            var at := first+row*ring+step
            order.append_array([at,at+ring,at+1,at+ring,at+ring+1,at+1])
    for cap in 2:
        if not (cap_first if cap==0 else cap_last):
            continue
        var row := 0 if cap==0 else rows-1
        var facing := frame.basis*(Vector3.LEFT if cap==0 else Vector3.RIGHT)
        var centre := points.size()
        points.append(frame*Vector3(profile[row].x,0,0))
        normals.append(facing)
        for step in ring:
            points.append(points[first+row*ring+step])
            normals.append(facing)
        for step in SEGMENTS:
            if cap==0:
                order.append_array([centre,centre+1+step,centre+2+step])
            else:
                order.append_array([centre,centre+2+step,centre+1+step])
