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
    # arbitrary calibration poses: phone flat-ish, at 60 degrees, upright, rolled, odd mix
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
            var reserved := false
            for rr: Rect2 in lab.camera_reserved:
                reserved = reserved or rr.encloses(r)
            check(reserved,"tilt button is reserved from camera swipes")
            var label: Label = button.get_child(1)
            check(label.text=="НАКЛОН","label shows off state")
            Input.action_press("toggle_tilt")
            await ticks(4)
            Input.action_release("toggle_tilt")
            await ticks(6)
            check(lab.tilt.enabled and label.text=="НАКЛОН ✓","button switches tilt on and shows the check")
            Input.action_press("toggle_tilt")
            await ticks(4)
            Input.action_release("toggle_tilt")
            await ticks(6)
            check(not lab.tilt.enabled and label.text=="НАКЛОН","button switches tilt off")

    var fake := [upright()]
    lab.tilt.gravity_source = func() -> Vector3: return fake[0]
    lab.tilt.set_enabled(true)
    var ride: Vehicle = lab.car
    Input.action_press("toggle_flight")
    await ticks(3)
    Input.action_release("toggle_flight")
    await ticks(200)
    check(lab.flight.active,"took off")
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
