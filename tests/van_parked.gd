extends "res://tests/van_fit.gd"
## The vans that stand in the garages and in the hangar, and the kit of the orange one: what they cost, that a parked van
## is the driven one to look at, and that each keeps its paint, its number and its mud through all swaps.
const MobileQuality = preload("res://mobile_quality.gd")
const MOST_PARKED := 9000 # triangles of a parked van with its wheels
const NEAR := 0.01 # m
## The looks of seams_closed that go deep all the same, of 25000 to 64000 at each wall; the rear has none. On the sides
## most of them go in at the ends of the front door over the arch or through the wall along the edge of the recess of the
## filler, the others at single spots that are not named here; the upright ones pass the corner of a pane. In front
## they go over the top of the bumper, past the corner of a headlamp and along the lower edge of the windscreen.
const FEW := {"left":10,"right":7,"left, upright":2,"right, upright":2,"front":2,"front, upright":10}
const SKINS := {"olive":false,"Clear glazing":false,"cabin":true,"rim":false} # material: drawn from one side only
## The boxes of the groups of the kit in the frame of the van, as they were when it was 94 meshes: how far it flies and
## drifts, and the two corners. The carrier is without the spare wheel and the ladder that hang on it.
const BOXES := {
    "RoofRack":[[0,0,Vector3(-0.7950,1.6345,-1.6300),Vector3(0.7950,1.9340,1.6300)],[1,0,Vector3(-0.7155,1.6432,-1.6300),Vector3(0.7155,1.7930,1.6300)],
        [0,1,Vector3(-0.7950,1.6432,-1.3458),Vector3(0.7950,1.7930,0.8058)],[1,1,Vector3(-0.7155,1.6432,-1.3458),Vector3(0.7155,1.7930,0.8058)]],
    "FrontBullbar":[[0,0,Vector3(-0.9950,0.1285,-2.4190),Vector3(0.9950,0.9290,-2.0550)],[1,0,Vector3(-0.9950,0.1649,-2.3241),Vector3(0.9950,0.7732,-2.0074)],
        [0,1,Vector3(-0.9950,0.3885,-2.3841),Vector3(0.9950,1.1890,-2.0674)],[1,1,Vector3(-0.9950,0.4249,-2.3241),Vector3(0.9950,1.0332,-2.0074)]],
    "RearCarrier":[[0,0,Vector3(-0.9400,0.2250,2.0450),Vector3(0.9400,0.9330,2.2725)],[1,0,Vector3(-0.9400,0.3550,2.0365),Vector3(0.9400,1.0630,2.2140)],
        [0,1,Vector3(-0.9400,0.2138,2.0450),Vector3(0.9400,0.8863,2.2725)],[1,1,Vector3(-0.9400,0.3437,2.0365),Vector3(0.9400,1.0164,2.2140)]],
    "RearCarrier/RearLadder":[[0,0,Vector3(0.5470,0.3700,1.6285),Vector3(0.8330,1.9199,2.2180)],[1,0,Vector3(0.5470,0.5000,1.7116),Vector3(0.8330,2.0499,2.1714)],
        [0,1,Vector3(0.6670,0.3023,1.6285),Vector3(0.9530,1.5686,2.2180)],[1,1,Vector3(0.6670,0.4323,1.7116),Vector3(0.9530,1.6986,2.1714)]],
    "RearCarrier/RearSpare":[[0,0,Vector3(-0.3291,0.5109,2.1500),Vector3(0.3691,1.2091,2.4500)],[1,0,Vector3(-0.3291,0.6409,2.1184),Vector3(0.3691,1.3391,2.3524)],
        [0,1,Vector3(-0.3291,0.4853,2.1500),Vector3(0.3691,1.1487,2.4500)],[1,1,Vector3(-0.3291,0.6153,2.1184),Vector3(0.3691,1.2787,2.3524)]]}

func _run() -> void:
    if not ResourceLoader.exists(PARKED):
        check(false,"parked_budget: there is no "+PARKED)
        quit(1)
        return
    game = load("res://lab.tscn").instantiate()
    root.add_child(game)
    current_scene = game
    await physics_frame
    var bay: Vector2 = game.garage.approach(0)
    game._teleport(Vector3(bay.x,game.course.sample(bay.x,bay.y)+0.62,bay.y),PI)
    for i in 240: # until it stands still
        await physics_frame
    body = game.body_art
    mint_is_ready()
    parked_budget()
    parked_is_shut()
    parked_is_the_driven_one()
    parked_stands()
    kit_surfaces()
    kit_moves()
    swaps_keep_the_looks()
    if MobileQuality.wanted():
        kit_goes_with_its_van()
    print("VAN_PARKED failures=",failures)
    quit(int(failures != 0))

func parts_of(top: Node3D) -> Array:
    return top.find_children("*","MeshInstance3D",true,false)

func skin_of(part: MeshInstance3D, label: String) -> StandardMaterial3D:
    for i in part.mesh.get_surface_count():
        var own := part.mesh.surface_get_material(i)
        if own and own.resource_name == label:
            return part.get_active_material(i)
    return null

## The colour that a part of the model has before anyone paints it: that of the olive van.
func own_colour(part: MeshInstance3D, label: String) -> Color:
    for i in part.mesh.get_surface_count():
        var own := part.mesh.surface_get_material(i) as StandardMaterial3D
        if own and own.resource_name == label:
            return own.albedo_color
    return Color.TRANSPARENT

## The seven places where a van may stand.
func stands() -> Array:
    return game.garage.slot_vis.map(func(slot: Dictionary) -> Node3D: return slot.art)+[game.mountain_fleet.stock_art]

## The driven van has its mesh for two colours before the first change to Mint, with the detail levels of the import.
func mint_is_ready() -> void:
    for art: Node3D in [body,game.taxi.door_art]:
        var mesh: ArrayMesh = parts_of(art).filter(func(part: MeshInstance3D) -> bool: return skin_of(part,"olive") != null)[0].mesh
        if not mesh.has_meta("fleet_height_mesh"):
            check(false,"mint_is_ready: %s has to be laid out in the middle of the game" % art.name)
            continue
        var levels := []
        for one: ArrayMesh in [mesh,mesh.get_meta("fleet_height_mesh")]:
            levels.append(range(one.get_surface_count()).map(func(i: int) -> Array:
                return RenderingServer.mesh_get_surface(one.get_rid(),i).get("lods",[]).map(func(level: Dictionary) -> Array: return [level.edge_length,hash(level.index_data)])))
        check(levels[0] == levels[1] and levels[0].any(func(own: Array) -> bool: return own.size() > 1),"mint_is_ready: %s has %s detail levels in its surfaces, in two colours as in one" % [art.name,levels[1].map(func(own: Array) -> int: return own.size())])

func parked_budget() -> void:
    var all := meshes(PARKED)
    check(all.size() == 1,"parked_budget: it is one mesh: %d" % all.size())
    var triangles := all[0].get_faces().size()/3
    check(triangles <= MOST_PARKED,"parked_budget: %d triangles with the four wheels, at most %d" % [triangles,MOST_PARKED])
    var found := {}
    for i in all[0].get_surface_count():
        var coat := all[0].surface_get_material(i) as StandardMaterial3D
        found[coat.resource_name] = coat.cull_mode == BaseMaterial3D.CULL_BACK
        check((all[0].surface_get_arrays(i)[Mesh.ARRAY_COLOR] != null) == (coat.resource_name == "cabin") and coat.albedo_texture == null,"parked_budget: %s has %s" % [coat.resource_name,"its colours in the vertices" if coat.resource_name == "cabin" else "one colour"])
    check(found == SKINS,"parked_budget: its surfaces are %s" % [found])
    for art: Node3D in stands():
        var drawn_parts := parts_of(art).filter(func(part: MeshInstance3D) -> bool: return not game.garage.slot_vis.any(func(slot: Dictionary) -> bool: return slot.plate.is_ancestor_of(part)) and not (art.has_node("FleetGear") and art.get_node("FleetGear").is_ancestor_of(part)))
        if drawn_parts.size() != 1 or drawn_parts[0].mesh != all[0]:
            check(false,"parked_budget: %s is drawn in %d meshes" % [art.get_path(),drawn_parts.size()])

## No look at the walls goes in through a seam, and none at the side door.
func parked_is_shut() -> void:
    var van := surfaces(PARKED)
    seams_closed(van,{},FEW)
    seams_hold(van,{})
    welds_closed("the driven van",surfaces(BODY))
    welds_closed("the parked van",van)
    var deep := 0
    for i in 101:
        for j in 141:
            var from := Vector3(1.5,0.12+j*0.01,-0.30+i*0.01)
            var hit := meets([van],from,Vector3.LEFT)
            deep += int(hit.is_empty() or hit.at.x < (0.93 if from.y < 0.95 else 0.80)-0.065)
    check(deep == 0,"parked_is_shut: %d of %d looks at the side door go through it" % [deep,101*141])

## Where two panels of a wall are welded there is a gap of 2 mm with a band of paint before it. Aslant, at 45 to 70
## degrees, one must not look under the edge of the band through the gap.
func welds_closed(label: String, van: Dictionary) -> void:
    var deep := []
    for weld: Array in [[-1.0,-0.272],[-1.0,0.668],[-1.0,1.621],[1.0,1.621]]: # side, z
        var open := 0
        for j in 70:
            var y := 0.18+j*0.019
            var wall := INF
            for aside: float in [-0.03,0.03]:
                var beside := meets([van],Vector3(weld[0]*1.5,y,weld[1]+aside),Vector3(-weld[0],0,0))
                wall = minf(wall,absf(beside.at.x) if not beside.is_empty() else 0.0)
            for i in 16:
                for slant: float in [-70.0,-60.0,-45.0,45.0,60.0,70.0]:
                    var way := Vector3(-weld[0]*cos(deg_to_rad(slant)),0,sin(deg_to_rad(slant)))
                    var hit := meets([van],Vector3(weld[0]*wall,y,weld[1]-0.015+i*0.002)-way*0.6,way)
                    open += int(hit.is_empty() or weld[0]*hit.at.x < wall-0.03)
        deep.append(open)
    check(deep == [0,0,0,0],"welds_closed: %s: %s of 6720 looks aslant at each of the four welds go through the gap" % [label,deep])

## Seen from every side the parked van ends where the driven one ends: a look that meets one of them and misses the other
## has one beside it, a centimetre further, that does not; but for one, past the last lug under a tyre. And where both
## are met, it is at the same depth: what differs by more than 3 cm are single looks along an edge or past the axles.
func parked_is_the_driven_one() -> void:
    var extra := ["PlushShark","BusPlate"].map(func(name: String) -> Node3D: return body.get_node(name))
    for thing: Node3D in extra: # a passenger, and the number that both have
        thing.hide()
    var driven := drawn(game.car)
    for thing: Node3D in extra:
        thing.show()
    var there := surfaces(PARKED)
    for look: Array in [["from the left",Vector3(-3.0,0,0),Vector3(0,0,1),Vector3.UP],["from the right",Vector3(3.0,0,0),Vector3(0,0,1),Vector3.UP],
        ["from the front",Vector3(0,0,-4.0),Vector3.RIGHT,Vector3.UP],["from behind",Vector3(0,0,4.0),Vector3.RIGHT,Vector3.UP],["from above",Vector3(0,4.0,0),Vector3.RIGHT,Vector3(0,0,1)]]:
        var way: Vector3 = -look[1].normalized()
        var outline := 0
        var deep := 0
        var both := 0
        var last := Vector3.ZERO
        for i in range(-122,123):
            for j in (range(-122,123) if look[3] == Vector3(0,0,1) else range(-25,87)):
                var from: Vector3 = look[1]+look[2]*(i*0.02+0.0013)+look[3]*(j*0.02+0.0017)
                var one := meets([driven],from,way)
                var two := meets([there],from,way)
                if one.is_empty() and two.is_empty():
                    continue
                if not one.is_empty() and not two.is_empty():
                    both += 1
                    deep += int(absf(one.far-two.far) > 0.03)
                    continue
                var missed := [there] if two.is_empty() else [driven]
                if range(8).all(func(k: int) -> bool: return meets(missed,from+(look[2]*cos(TAU*k/8.0)+look[3]*sin(TAU*k/8.0))*NEAR,way).is_empty()):
                    outline += 1
                    last = from
        check(outline < 2,"parked_is_the_driven_one: %s %d looks are further than 1 cm from the outline of the other, the last at %.2v" % [look[0],outline,last])
        check(deep*25 < both,"parked_is_the_driven_one: %s %d of %d looks meet it at another depth" % [look[0],deep,both])

## Each of the seven stands on the floor under it as the driven van does, with its wheels neither in the air nor in it.
func parked_stands() -> void:
    var space := game.get_world_3d().direct_space_state
    var gaps := []
    for art: Node3D in stands():
        var query := PhysicsRayQueryParameters3D.create(art.global_position+Vector3(TRACK_X,0.3,AXLE_Z),art.global_position+Vector3(TRACK_X,-2.0,AXLE_Z))
        query.exclude = [(art.get_parent() as StaticBody3D).get_rid()]
        var hit := space.intersect_ray(query)
        var lowest := INF
        for part: MeshInstance3D in parts_of(art):
            lowest = minf(lowest,(part.global_transform*part.get_aabb()).position.y)
        gaps.append(snappedf(lowest-float(hit.get("position",Vector3.INF).y),0.001))
    check(gaps.all(func(gap: float) -> bool: return absf(gap) < NEAR),"parked_stands: so far are the wheels over the floor: %s" % [gaps])
    var ground: float = body.global_position.y-game.course.sample(body.global_position.x,body.global_position.z)
    check(absf(ground-Variants.STANDS) < NEAR,"parked_stands: the driven van stands %.3f m over the ground, a parked one %.3f m" % [ground,Variants.STANDS])

## A kit, as it hangs on the driven van after all: one mesh for each group that moves, one surface for each material.
func kit_surfaces() -> void:
    var gear := Variants.decorate(body,game.garage.wheels,game.taxi.door_art,2)
    var all := parts_of(gear)
    var count := 0
    for part: MeshInstance3D in all:
        count += part.mesh.get_surface_count()
        var skins := range(part.mesh.get_surface_count()).map(func(i: int) -> Material: return part.mesh.surface_get_material(i))
        check(skins.all(func(skin: Material) -> bool: return skin.resource_name == "fleet_gear" and skins.count(skin) == 1),"kit_surfaces: %s has one surface for each of its %d materials" % [gear.get_path_to(part),skins.size()])
    check(all.size() == BOXES.size() and count >= 8 and count <= 12,"kit_surfaces: %d meshes with %d surfaces, 8 to 12" % [all.size(),count])
    var again := Variants._make_expedition()
    check(parts_of(again).map(func(part: MeshInstance3D) -> Mesh: return part.mesh) == all.map(func(part: MeshInstance3D) -> Mesh: return part.mesh),"kit_surfaces: the next van takes the same meshes")
    again.free()

func kit_moves() -> void:
    var gear := body.get_node("FleetGear") as Node3D
    for group: String in BOXES:
        var worst := 0.0
        var seen := {}
        for pose: Array in BOXES[group]:
            Variants.transform_gear(gear,pose[0],pose[1])
            var part := gear.get_node(group+"/Mesh") as MeshInstance3D
            var box := AABB()
            for i in part.mesh.get_surface_count():
                var some := box_of(gear.global_transform.affine_inverse()*part.global_transform*points(part.mesh,i))
                box = some if i == 0 else box.merge(some)
            seen[box.position.snapped(Vector3.ONE*0.005)] = true
            for k in 3:
                worst = maxf(worst,maxf(absf(box.position[k]-pose[2][k]),absf(box.end[k]-pose[3][k])))
        check(worst < 0.005 and seen.size() == 4,"kit_moves: %s is within %.1f mm of its former box in %d poses" % [group,worst*1000.0,seen.size()])
    Variants.decorate(body,game.garage.wheels,game.taxi.door_art,0)

## Every van once out of one garage and back in the other: at each step all seven places are checked.
func swaps_keep_the_looks() -> void:
    var garage: Node3D = game.garage
    var wrong := []
    for step in [0,1,2,5,4,3]:
        var trim: int = garage.active_id
        game.grime.set_grime(0.15*(trim+1))
        garage.swap_at(step)
        if not is_equal_approx(garage.stored_grime[trim],0.15*(trim+1)) or not is_equal_approx(game.grime.level,garage.stored_grime[garage.active_id]):
            wrong.append("the mud of %d" % trim)
        for i in 6:
            wrong.append_array(unlike(garage.slot_vis[i].art,garage.slots[i%3]))
            var number: String = garage.slot_vis[i].plate.get_node("Number").text
            if number != str(Routes.VAN_ROUTE[garage.slots[i%3]]):
                wrong.append("the number %s of %d" % [number,garage.slots[i%3]])
        game.mountain_fleet.set_active(0,garage.active_id)
        wrong.append_array(unlike(game.mountain_fleet.stock_art,garage.active_id))
        game.mountain_fleet.set_active(-1,garage.active_id)
        wrong.append_array(unlike(body,garage.active_id))
        var gear := body.get_node_or_null("FleetGear") as Node3D
        if gear != null and gear.visible and not parts_of(gear).all(func(part: MeshInstance3D) -> bool: return range(part.mesh.get_surface_count()).all(func(i: int) -> bool: return game.grime.paint_passes.has(part.get_active_material(i)))):
            wrong.append("no mud for the kit")
    check(wrong.is_empty(),"swaps_keep_the_looks: paint, rims, kit, number and mud of all vans through six swaps, but for %s" % [wrong])
    check(garage.active_id == 0 and garage.slots == [1,2,3],"swaps_keep_the_looks: at the end each van is where it was: %d, %s" % [garage.active_id,garage.slots])

func unlike(van: Node3D, trim: int) -> Array:
    var wrong := []
    var part: MeshInstance3D = parts_of(van)[0]
    var paint := skin_of(part,"olive")
    var tint: Color = Variants.TINT[trim] if trim > 0 else own_colour(part,"olive")
    if trim == 3:
        var mesh_uv: PackedVector2Array
        for i in part.mesh.get_surface_count():
            if part.mesh.surface_get_material(i).resource_name == "olive":
                mesh_uv = part.mesh.surface_get_arrays(i)[Mesh.ARRAY_TEX_UV]
                var at := points(part.mesh,i)
                if range(at.size()).any(func(k: int) -> bool: return absf(mesh_uv[k].y-clampf(at[k].y*0.5,0.005,0.995)) > 0.001):
                    wrong.append("the height of the two colours")
        if paint.albedo_texture != Variants.mint_texture or not paint.albedo_color.is_equal_approx(Color.WHITE):
            wrong.append("the two colours")
    elif paint.albedo_texture != null or not paint.albedo_color.is_equal_approx(tint):
        wrong.append("the paint of %d" % trim)
    var rim := skin_of(part,"rim")
    if rim != null and not rim.albedo_color.is_equal_approx(Variants.RIMS[trim] if trim > 0 else own_colour(part,"rim")):
        wrong.append("the rims of %d" % trim)
    var gear := van.get_node_or_null("FleetGear") as Node3D
    if (gear != null and gear.visible) != (trim == 2):
        wrong.append("the kit on %d" % trim)
    return wrong

## On a phone small things are drawn to 50 m only and cast no shadow: the kit casts none either, but goes with its van.
func kit_goes_with_its_van() -> void:
    for slot: Dictionary in game.garage.slot_vis:
        var all := parts_of(slot.art).filter(func(part: MeshInstance3D) -> bool: return not slot.plate.is_ancestor_of(part))
        var far: float = all[0].visibility_range_end
        check(far > 130.0 and all.all(func(part: MeshInstance3D) -> bool: return part.visibility_range_end == far),"kit_goes_with_its_van: %s and the %d meshes of a kit are drawn to %.0f m" % [slot.art.get_parent().name,all.size()-1,far])
        check(all.slice(1).all(func(part: MeshInstance3D) -> bool: return part.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF),"kit_goes_with_its_van: the kit casts no shadow")
