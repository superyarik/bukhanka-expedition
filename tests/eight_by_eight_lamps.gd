extends SceneTree
## Both 8×8 bodies get real head, stop and reversing lenses and the beams, pools and fog lamps follow each vehicle.
const EightArt = preload("res://eight_by_eight_art.gd")
var game: Node3D
var car: Vehicle
var lamps
var fails := 0

func _initialize() -> void:
    call_deferred("_probe")

func check(yes: bool, label: String) -> void:
    print(("PASS " if yes else "FAIL ")+label)
    fails += int(not yes)

func ticks(n: int) -> void:
    for frame in n:
        await physics_frame

func key(c: Key) -> void:
    var e := InputEventKey.new()
    e.physical_keycode = c
    e.pressed = true
    Input.parse_input_event(e)
    await ticks(5)
    e = InputEventKey.new()
    e.physical_keycode = c
    Input.parse_input_event(e)
    await ticks(5)

## Visible meshes that show a lens material of `id` lit above `min_energy`; returns their car-local centres.
func lit_meshes(id: String, min_energy: float) -> Array[Vector3]:
    var found: Array[Vector3] = []
    var mats: Array = lamps.groups.get(id,[])
    for node in car.find_children("*","MeshInstance3D",true,false):
        var mesh := node as MeshInstance3D
        if not mesh.is_visible_in_tree() or mesh.mesh==null:
            continue
        for i in mesh.mesh.get_surface_count():
            var mat := mesh.get_surface_override_material(i)
            if mat==null:
                mat = mesh.mesh.surface_get_material(i)
            if mat in mats and (mat as StandardMaterial3D).emission_energy_multiplier>min_energy:
                found.append(car.to_local(mesh.global_transform*mesh.get_aabb().get_center()))
                break
    return found

func near(a: Vector3, b: Vector3, d: float) -> bool:
    return a.distance_to(b)<=d

func beams_at(head: Array[Vector3], d: float) -> bool:
    for i in 2:
        if not near(lamps.beams[i].position,head[i],d):
            return false
    return true

func fog_at(front: Array[Vector3], rear: Vector3) -> bool:
    # the lenses ride on the active skin so they bank with it; positions are skin-local
    var lens: Array = lamps.fog_front_lenses
    var back: Array = [lamps.fog_rear_lens]
    if lens.size()!=2 or lamps.fog_beams.size()!=2 or not is_instance_valid(lamps.fog_rear_lens) or not lens.all(func(n: Node3D) -> bool: return n.get_parent()==game.big_body_art[car.eight_by_eight_variant] if car.eight_by_eight_variant>=0 else n.get_parent()==game.body_art):
        return false
    if lamps.get_children().any(func(n: Node) -> bool: return n.name.begins_with("FogLens")):
        return false
    for p in front:
        if not lens.any(func(n: Node3D) -> bool: return near(n.position,p,0.01)):
            return false
    return near(back[0].position,rear,0.01)

func _probe() -> void:
    game=load("res://lab.tscn").instantiate()
    root.add_child(game)
    current_scene=game
    car=game.car
    lamps=game.lamps
    await ticks(30)
    var stock := EightArt.lamp_mounts(-1)
    check(beams_at(stock.head,0.001) and fog_at(stock.fog,stock.fog_rear),"stock van starts on its own beam and fog points")
    check(stock.fog_rear.x<0.0 and EightArt.lamp_mounts(0).fog_rear.x<0.0 and EightArt.lamp_mounts(1).fog_rear.x<0.0,"rear fog lamp is on the driver's left (-X) like the trailers")
    var case_shown := func(label: String) -> bool: return lamps.fog_front_lenses.all(func(n: Node3D) -> bool: return n.get_node(label).visible)
    check(case_shown.call("FogCaseRound") and not case_shown.call("FogCaseFlat"),"stock van: round fog lamps on the bumper")
    game.day_night.toggle()
    await ticks(240)
    for variant in [0,1]:
        var name := "van" if variant==0 else "flatbed"
        game._set_eight_variant(variant)
        await ticks(30)
        var m := EightArt.lamp_mounts(variant)
        check(m.head.size()==2 and m.tail.size()==2 and m.fog.size()==2,name+": mounts describe two head, tail and fog lamps")
        check(lamps.energy("head")>1.0,name+": head lenses glow at night")
        var heads := lit_meshes("head",1.0)
        check(heads.filter(func(p: Vector3) -> bool: return p.z<-1.5).size()>=2,name+": glowing head meshes sit at the front")
        check(beams_at(m.head,0.3) and lamps.beams.all(func(b: SpotLight3D) -> bool: return b.visible),name+": beams stand at the headlamps")
        check(fog_at(m.fog,m.fog_rear),name+": fog lamps moved to this body without duplicates")
        check(case_shown.call("FogCaseFlat") and not case_shown.call("FogCaseRound"),name+": rectangular fog lamps under the bumper")
        check(lamps.groups["fog_front"].size()==2 and lamps.groups["fog_rear"].size()==1,name+": one set of fog materials")
        Input.action_press("Brakes")
        await ticks(25)
        # the van has the stock clusters with a stop section, the flatbed one lamp per side for tail and stop
        var stop_id := "stop" if variant==0 else "rear"
        check(lamps.energy(stop_id)>2.0 and lit_meshes(stop_id,2.0).size()>=1,name+": brake lights a visible red stop mesh")
        check(variant!=0 or (lit_meshes("tail",2.0).is_empty() and lit_meshes("tail",0.3).size()>=1),name+": tail sections do not join the stop lamps")
        Input.action_release("Brakes")
        await ticks(25)
        Input.action_press("drive_backward")
        await ticks(60)
        check(lamps.energy("reverse")>1.0 and lit_meshes("reverse",1.0).size()>=1,name+": reverse lights a visible white mesh")
        var white := lit_meshes("reverse",1.0)
        check(white.size()==1 and white[0].x<-0.4 and white[0].z>2.0,name+": one reversing lamp, on the left")
        Input.action_release("drive_backward")
        await ticks(40)
        await key(KEY_O)
        await ticks(10)
        check(lamps.fog_on and lamps.energy("fog_front")>1.0 and lamps.energy("fog_rear")>1.0 and lit_meshes("fog_front",1.0).size()==2,name+": O lights the fog lamps")
        await key(KEY_O)
        await key(KEY_Q)
        await ticks(10)
        check(lamps.energy("head")==0.0 and lit_meshes("head",0.01).is_empty(),name+": Q puts the head lenses out")
        await key(KEY_Q)
        await ticks(10)
        check(lamps.energy("head")>1.0,name+": Q brings them back")
    # The flatbed has rear turn signals: steering left blinks the left amber lens only.
    game._set_eight_variant(1)
    await ticks(30)
    var amber_l: Array = lamps.groups.get("blinker_l",[])
    var rear_pos := {}
    for node in car.find_children("BlinkerLens*","MeshInstance3D",true,false):
        rear_pos[node.name] = car.to_local((node as Node3D).global_position)
    check(rear_pos.has("BlinkerLensL") and rear_pos.has("BlinkerLensR") and rear_pos["BlinkerLensL"].x<-0.5 and rear_pos["BlinkerLensR"].x>0.5 and rear_pos["BlinkerLensL"].z>2.0,"flatbed: amber lenses sit on the rear bumper, left at -X")
    Input.action_press("Steer Left")
    var left_seen := false
    var right_seen := false
    for i in 120:
        await physics_frame
        left_seen = left_seen or lit_meshes("blinker_l",0.6).any(func(p: Vector3) -> bool: return p.z>2.0 and p.x<-0.5)
        right_seen = right_seen or lit_meshes("blinker_r",0.01).size()>0
    Input.action_release("Steer Left")
    check(left_seen and not right_seen,"flatbed: steering left blinks a rear amber lens on the left side only")
    await ticks(60)
    # Lights off, fog on: switching bodies must not relight anything but keeps the fog lamps.
    await key(KEY_Q)
    await key(KEY_O)
    await ticks(10)
    for variant in [0,1,-1,1,-1]:
        game._set_eight_variant(variant)
        await ticks(20)
        var dark: bool = lamps.energy("head")==0.0 and lamps.energy("tail")==0.0 and lamps.energy("corner_l")==0.0 and lit_meshes("head",0.01).is_empty() and lit_meshes("tail",0.01).is_empty() and lit_meshes("stop",0.01).is_empty() and lit_meshes("rear",0.01).is_empty()
        check(dark and lamps.fog_on and lamps.energy("fog_front")>1.0 and lit_meshes("fog_front",1.0).size()==2,"lights off: body %d stays dark, fog lamps stay on"%variant)
    check(beams_at(stock.head,0.001) and fog_at(stock.fog,stock.fog_rear),"back in the stock van: beams and fog on the original points")
    check(lamps.groups["fog_front"].size()==2 and lamps.groups["fog_rear"].size()==1 and lamps.get_children().filter(func(n: Node) -> bool: return n is SpotLight3D).size()==2+2+2,"no duplicated fog groups or lights after many swaps")
    quit(int(fails!=0))
