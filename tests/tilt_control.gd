extends SceneTree
## Optional tilt flight control: off by default, saved, calibrated at take-off.
## Sign convention (Godot master, platform/android/java/lib/src/main/java/org/godotengine/godot/input/):
##  - GodotInputHandler.onSensorChanged rotates the sensor vector for the display rotation, so for
##    a landscape game the axes are the screen's: x right, y up, z out of the screen toward the player;
##  - InputEventRunnable (case SENSOR) negates it: GodotLib.gravity(-v0,-v1,-v2). Android's gravity sensor
##    points up (+9.8 on z for a phone flat on its back), so Godot's vector is real gravity, pointing down.
## Hence: upright phone = (0,-g,0); top edge toward the player turns the screen toward the floor, so the
## screen normal gets a downward part and z goes positive (away from the player: z negative, flat face up
## is (0,0,-g)); rotating the phone clockwise seen from the player lets x go positive.
const TiltControl = preload("res://tilt_control.gd")
const G := 9.80665
var fails := 0

func _initialize() -> void:
    call_deferred("_probe")

func check(yes: bool, label: String) -> void:
    print(("PASS " if yes else "FAIL ")+label)
    fails += int(not yes)

func ticks(n: int) -> void:
    for frame in n:
        await physics_frame

## Phone top edge tilted toward the player by `deg`, in the y-z plane (angle grows toward the player).
func pitched(g: Vector3, deg: float) -> Vector3:
    var a := atan2(g.z,-g.y)+deg_to_rad(deg)
    var r := Vector2(g.y,g.z).length()
    return Vector3(g.x,-r*cos(a),r*sin(a))

## Phone turned clockwise like a steering wheel, in the x-y plane.
func rolled(g: Vector3, deg: float) -> Vector3:
    var b := atan2(g.x,-g.y)+deg_to_rad(deg)
    var r := Vector2(g.x,g.y).length()
    return Vector3(r*sin(b),-r*cos(b),g.z)

func upright() -> Vector3:
    return Vector3(0,-G,0)

## Phone reclined `deg` from upright, top edge away from the player: 0 is upright (0,-9.8,0),
## 90 is flat face up (0,0,-9.8), more than 90 is past flat. Pushing the top edge away adds degrees.
func reclined(deg: float) -> Vector3:
    var a := deg_to_rad(deg)
    return Vector3(0,-9.8*cos(a),-9.8*sin(a))

func near(a: float, b: float, eps := 0.02) -> bool:
    return absf(a-b)<eps

func _probe() -> void:
    var t = TiltControl.new()
    var cfg := "user://tilt_unit.cfg"
    DirAccess.remove_absolute(ProjectSettings.globalize_path(cfg))
    t.load_setting(cfg)
    check(not t.enabled,"off by default")
    t.set_enabled(true)
    var again = TiltControl.new()
    again.load_setting(cfg)
    check(again.enabled,"setting saved and reloaded")
    again.set_enabled(false)
    var third = TiltControl.new()
    third.load_setting(cfg)
    check(not third.enabled,"off state saved too")
    check(t.gravity_source.is_valid(),"default gravity source is callable")

    var off = TiltControl.new()
    off.calibrate(upright())
    check(off.read(pitched(upright(),20)) == Vector2.ZERO,"disabled reads zero")

    # physical anchors, literal vectors (no helper): sign errors cannot hide behind pitched()/rolled()
    var d20 := deg_to_rad(20.0)
    t.calibrate(Vector3(0,-9.8,0))
    check(t.read(Vector3(0,-9.8*cos(d20),9.8*sin(d20))).y>0.1,"anchor: upright, top edge toward the player (z>0) climbs")
    check(t.read(Vector3(0,-9.8*cos(d20),-9.8*sin(d20))).y<-0.1,"anchor: upright, top edge away from the player (z<0) descends")
    check(t.read(Vector3(9.8*sin(d20),-9.8*cos(d20),0)).x>0.1,"anchor: clockwise from upright (x>0) steers right")
    check(t.read(Vector3(-9.8*sin(d20),-9.8*cos(d20),0)).x<-0.1,"anchor: counter-clockwise (x<0) steers left")
    var c45 := cos(deg_to_rad(45.0))
    t.calibrate(Vector3(0,-9.8*c45,-9.8*c45)) # reclined 45 degrees, screen facing up toward the player
    # more upright by 15 degrees = top edge toward the player: angle from vertical 45 -> 30
    check(t.read(Vector3(0,-9.8*cos(deg_to_rad(30.0)),-9.8*sin(deg_to_rad(30.0)))).y>0.3,"anchor: reclined 45, 15 degrees more upright climbs")
    check(t.read(Vector3(0,-9.8*cos(deg_to_rad(60.0)),-9.8*sin(deg_to_rad(60.0)))).y<-0.3,"anchor: reclined 45, 15 degrees flatter descends")
    # held reclined or flat (lap, table, lying down): "away" must still descend. z alone has two
    # pitch solutions here; the old code took the smaller one and climbed instead.
    check(reclined(0.0).is_equal_approx(Vector3(0,-9.8,0)) and reclined(90.0).is_equal_approx(Vector3(0,0,-9.8)),"reclined() helper: 0 is upright, 90 is flat face up")
    for push in [10.0,20.0,30.0]:
        t.calibrate(reclined(80.0))
        check(t.read(reclined(80.0+push)).y<0.0,"anchor: reclined 80, top edge %d degrees away descends (y %.2f)" % [push,t.read(reclined(80.0+push)).y])
    t.calibrate(reclined(80.0))
    check(t.read(reclined(60.0)).y>0.0,"anchor: reclined 80, top edge 20 degrees toward climbs")
    for push in [10.0,15.0,20.0,25.0,30.0]:
        var p := deg_to_rad(push)
        t.calibrate(Vector3(0,0,-9.8))
        # away from flat: the top edge drops below the bottom one, gravity points to the top edge (y>0)
        var away: Vector2 = t.read(Vector3(0,9.8*sin(p),-9.8*cos(p)))
        check(away.y<0.0,"anchor: flat face up, top edge %d degrees away descends (y %.2f)" % [push,away.y])
        var toward: Vector2 = t.read(Vector3(0,-9.8*sin(p),-9.8*cos(p)))
        check(toward.y>0.0,"anchor: flat face up, top edge %d degrees toward climbs (y %.2f)" % [push,toward.y])
    var d15 := deg_to_rad(15.0)
    var r70 := 9.8*cos(deg_to_rad(70.0))
    t.calibrate(reclined(70.0))
    var wheel: Vector2 = t.read(Vector3(r70*sin(d15),-r70*cos(d15),-9.8*sin(deg_to_rad(70.0))))
    check(wheel.x>0.0 and absf(wheel.y)<0.05,"anchor: reclined 70, turned 15 degrees clockwise steers right (%s)" % wheel)
    # flat, the wheel turn is invisible to gravity; dipping the right edge (x>0) steers right, no climb
    t.calibrate(Vector3(0,0,-9.8))
    var dip: Vector2 = t.read(Vector3(9.8*sin(d15),0,-9.8*cos(d15)))
    check(dip.x>0.4 and absf(dip.y)<0.05,"anchor: flat face up, right edge dipped 15 degrees steers right only (%s)" % dip)
    check(t.read(Vector3(-9.8*sin(d15),0,-9.8*cos(d15))).x<-0.4,"anchor: flat face up, left edge dipped steers left")
    # no reading at take-off (sensor missing or still starting): the first valid reading is neutral
    var late = TiltControl.new()
    late.enabled = true
    late.calibrate(upright())
    late.calibrate(Vector3.ZERO)
    check(not late.is_calibrated(),"take-off without a reading drops the old neutral")
    check(late.read(Vector3.ZERO)==Vector2.ZERO and not late.is_calibrated(),"no reading still reads zero")
    check(late.read(reclined(50.0))==Vector2.ZERO and late.is_calibrated(),"first valid reading becomes neutral and reads zero (not 50 degrees away from upright)")
    check(late.read(reclined(50.0))==Vector2.ZERO,"that pose then stays neutral")
    check(late.read(reclined(25.0)).y>0.9,"tilting toward from that neutral climbs")
    # arbitrary calibration poses: upright, 30 and 60 degrees toward the player, rolled, reclined
    # about 49 degrees with a slight roll, odd mix
    for cal: Vector3 in [Vector3(0,-G,0), pitched(upright(),30), pitched(upright(),60), rolled(pitched(upright(),35),20), Vector3(0.3,-6.0,-7.0), Vector3(-2.0,-8.0,-4.5)]:
        t.calibrate(cal)
        check(t.read(cal) == Vector2.ZERO,"same gravity reads zero (cal %s)" % cal)
        check(t.read(pitched(cal,3))==Vector2.ZERO and t.read(rolled(cal,3))==Vector2.ZERO,"3 degrees stays in the dead zone (cal %s)" % cal)
        var up: Vector2 = t.read(pitched(cal,14.5))
        check(up.y>0.4 and up.y<0.6 and absf(up.x)<0.05,"14.5 degrees toward the player is half up (cal %s) got %s" % [cal,up])
        check(t.read(pitched(cal,25)).y>0.97 and t.read(pitched(cal,28)).y==1.0,"25 degrees and more is full up (cal %s)" % cal)
        check(t.read(pitched(cal,-40)).y==-1.0,"away from the player is full down (cal %s)" % cal)
    # roll needs a phone that is not flat; skip the flat poses
    for cal: Vector3 in [Vector3(0,-G,0), pitched(upright(),30), pitched(upright(),60), Vector3(-2.0,-8.0,-4.5)]:
        t.calibrate(cal)
        var right: Vector2 = t.read(rolled(cal,14.5))
        check(right.x>0.4 and right.x<0.6,"14.5 degrees clockwise is half right (cal %s) got %s" % [cal,right])
        check(t.read(rolled(cal,30)).x==1.0 and t.read(rolled(cal,-30)).x==-1.0,"full wheel both ways (cal %s)" % cal)
    t.calibrate(upright())
    var combo: Vector2 = t.read(rolled(pitched(upright(),25),25))
    check(combo.x>0.9 and combo.y>0.9,"pitch and roll at once")
    check(t.read(Vector3.ZERO)==Vector2.ZERO and t.read(Vector3(0,-0.5,0))==Vector2.ZERO,"no gravity reads zero")
    check(near(t.read(pitched(upright(),4+21.0*0.25)).y,0.25),"linear between dead zone and full deflection")

    # ---- lab integration
    DirAccess.remove_absolute(ProjectSettings.globalize_path("user://settings.cfg")) # throwaway HOME only
    var lab: Node3D = load("res://lab.tscn").instantiate()
    root.add_child(lab)
    current_scene = lab
    await ticks(60)
    check(lab.get("tilt")!=null and not lab.tilt.enabled,"lab owns a TiltControl, off by default")
    var button: TouchScreenButton = null
    for b in lab.find_children("*","TouchScreenButton",true,false):
        if String(b.action)=="toggle_tilt":
            button = b
    if not lab.touch_ui:
        check(button==null,"no tilt button without --touch")
    else:
        check(button!=null,"tilt button exists on touch")
        if button!=null:
            var r := Rect2(button.position-button.shape.size*0.5,button.shape.size)
            var overlap := false
            for other in lab.find_children("*","TouchScreenButton",true,false):
                if other==button:
                    continue
                if r.intersects(Rect2(other.position-other.shape.size*0.5,other.shape.size)):
                    overlap = true
                    print("overlap with ",other.name)
            check(not overlap,"tilt button overlaps no other button")
            check(not r.intersects(Rect2(380,180,200,220)),"tilt button is off the vehicle zone")
            # the right thumb works ВЫШЕ/НИЖЕ/ВЫКЛ. ДВИГ./ПОЛЁТ in flight: keep at least 16 px clear of them
            for other in lab.find_children("*","TouchScreenButton",true,false):
                if String(other.action) in ["flight_up","flight_down","flight_cut_engines","toggle_flight"]:
                    var o := Rect2(other.position-other.shape.size*0.5,other.shape.size)
                    check(not r.grow(16.0).intersects(o),"tilt button is 16+ px from %s (%s vs %s)" % [other.action,r,o])
            for other in lab.find_children("*","TouchScreenButton",true,false):
                if other!=button:
                    var o := Rect2(other.position-other.shape.size*0.5,other.shape.size)
                    if r.grow(15.0).intersects(o):
                        print("tilt button close to ",other.action," ",o)
            var reserved := false
            for rr: Rect2 in lab.camera_reserved:
                reserved = reserved or rr.encloses(r)
            check(reserved,"tilt button is reserved from camera swipes")
            var label: Label = button.get_child(1)
            check(label.text=="НАКЛОН","label shows off state")
            lab.tilt.gravity_source = func() -> Vector3: return Vector3.ZERO # a phone without the sensor
            Input.action_press("toggle_tilt")
            await ticks(4)
            Input.action_release("toggle_tilt")
            await ticks(6)
            check(lab.tilt.enabled and label.text=="НАКЛОН ✓","button switches tilt on and shows the check")
            check(lab.message.text=="Датчик наклона недоступен","no sensor: switching tilt on says so (%s)" % lab.message.text)
            Input.action_press("toggle_tilt")
            await ticks(4)
            Input.action_release("toggle_tilt")
            await ticks(6)
            lab.tilt.gravity_source = func() -> Vector3: return upright()
            Input.action_press("toggle_tilt")
            await ticks(4)
            Input.action_release("toggle_tilt")
            await ticks(6)
            check(lab.tilt.enabled and lab.message.text=="Наклон телефона: руль, а в полёте ещё и высота","with the sensor: the usual notice (%s)" % lab.message.text)
            Input.action_press("toggle_tilt")
            await ticks(4)
            Input.action_release("toggle_tilt")
            await ticks(6)
            check(not lab.tilt.enabled and label.text=="НАКЛОН","button switches tilt off")

    # ---- ground steering
    var level := [upright()]
    lab.tilt.gravity_source = func() -> Vector3: return level[0]
    var van: Vehicle = lab.car
    lab.tilt.enabled = true
    lab.tilt.calibrate(Vector3.ZERO) # setting restored at start: no neutral yet
    level[0] = rolled(upright(),30)
    await ticks(10)
    check(van.steering_input==0.0 and not lab.tilt.is_calibrated(),"ground: no steering before the first pedal press")
    level[0] = upright()
    Input.action_press("Throttle")
    await ticks(10)
    check(lab.tilt.is_calibrated() and van.steering_input==0.0,"ground: the first pedal press takes the neutral")
    level[0] = rolled(upright(),30)
    await ticks(60)
    check(van.steering_input<-0.4 and van.front_left_wheel.rotation.y<-0.1,"ground: clockwise turn steers right (%.2f)" % van.steering_input)
    level[0] = rolled(upright(),-30)
    await ticks(60)
    check(van.steering_input>0.4,"ground: counter-clockwise steers left (%.2f)" % van.steering_input)
    level[0] = rolled(upright(),-12)
    await ticks(60)
    var half: float = van.steering_input
    check(half>0.05 and half<0.45,"ground: a small turn steers a little (%.2f)" % half)
    level[0] = pitched(upright(),25)
    await ticks(60)
    check(absf(van.steering_input)<0.02,"ground: tilting toward the player does not steer")
    level[0] = rolled(upright(),30)
    Input.action_press("Steer Left")
    await ticks(60)
    check(absf(van.steering_input)<0.05,"ground: the button adds to the tilt")
    Input.action_release("Steer Left")
    # take-off in the middle of a turn keeps the steering neutral and renews the climbing one
    level[0] = rolled(pitched(upright(),20),30)
    lab.tilt.calibrate_pitch(level[0])
    var kept: Vector2 = lab.tilt.read(level[0])
    check(kept.x>0.9 and absf(kept.y)<0.05,"take-off in a turn: still steers right, climb is neutral (%s)" % kept)
    lab.tilt.enabled = false
    await ticks(60)
    check(absf(van.steering_input)<0.01,"ground: tilt off has no effect")
    Input.action_release("Throttle")
    lab._teleport(lab.last_safe,lab.last_safe_yaw)
    await ticks(90)

    var fake := [Vector3.ZERO] # take-off before the sensor gives anything (or with no sensor at all)
    lab.tilt.gravity_source = func() -> Vector3: return fake[0]
    lab.tilt.set_enabled(true)
    lab.tilt.calibrate(upright()) # an earlier flight left an upright neutral behind
    var ride: Vehicle = lab.car
    Input.action_press("toggle_flight")
    await ticks(3)
    Input.action_release("toggle_flight")
    await ticks(2)
    check(lab.message.text.ends_with(": взлёт · Датчик наклона недоступен"),"take-off with tilt on and no sensor says so (%s)" % lab.message.text)
    await ticks(198)
    check(lab.flight.active,"took off")
    # the first valid reading in flight is the neutral pose, not an old or upright calibration
    var h_late := ride.global_position.y
    fake[0] = reclined(-30.0) # top edge 30 degrees toward the player: full climb against an upright neutral
    await ticks(150)
    check(absf(ride.global_position.y-h_late)<1.0 and lab.tilt.is_calibrated(),"first reading in flight is neutral (height change %.2f)" % (ride.global_position.y-h_late))
    fake[0] = upright()
    lab.tilt.calibrate(upright()) # as at take-off with the sensor running
    await ticks(30)
    var h0 := ride.global_position.y
    await ticks(120)
    var hover := ride.global_position.y-h0
    fake[0] = Vector3(0,-G*cos(deg_to_rad(30.0)),G*sin(deg_to_rad(30.0))) # literal: top edge toward the player
    await ticks(150)
    var rise := ride.global_position.y-h0
    check(rise>hover+2.5,"toward the player after calibration climbs without buttons (rise %.2f, hover drift %.2f)" % [rise,hover])
    fake[0] = pitched(upright(),-30)
    await ticks(240)
    check(ride.global_position.y<h0+rise-3.0,"away from the player descends")
    fake[0] = upright()
    await ticks(60)
    var yaw0: float = lab.flight.yaw
    fake[0] = rolled(upright(),30)
    await ticks(120)
    var turned := wrapf(lab.flight.yaw-yaw0,-PI,PI)
    check(turned<-0.5,"clockwise turn steers right (yaw %.2f)" % turned)
    fake[0] = rolled(upright(),-30)
    await ticks(240)
    check(wrapf(lab.flight.yaw-yaw0,-PI,PI)>turned+0.5,"counter-clockwise steers left")
    fake[0] = upright()
    await ticks(30)
    lab.tilt.set_enabled(false)
    var y1: float = lab.flight.yaw
    var h1 := ride.global_position.y
    fake[0] = rolled(pitched(upright(),30),30)
    await ticks(120)
    check(absf(wrapf(lab.flight.yaw-y1,-PI,PI))<0.05 and absf(ride.global_position.y-h1)<1.0,"tilt off has no effect")
    lab.tilt.set_enabled(true)
    # buttons keep working next to the tilt
    fake[0] = upright()
    await ticks(30)
    var h2 := ride.global_position.y
    Input.action_press("flight_up")
    await ticks(100)
    Input.action_release("flight_up")
    check(ride.global_position.y>h2+2.0,"ВЫШЕ still works with tilt on")
    lab.tilt.set_enabled(false)
    print("TILT failures=",fails)
    quit(int(fails!=0))
