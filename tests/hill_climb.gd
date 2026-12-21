extends SceneTree
## Hill-climb bench. Same start every run: brake hold for 150 physics steps,
## then full throttle, no steering, automatic gearbox. Run with --fixed-fps 120.
## Platforms sit far above the terrain (one at a time, always at the same spot inside the lab's play bounds), so their node group is the tire surface
## (the lab's surface_at_contact only overrides colliders with terrain meta).
var game: Node3D
var car: Vehicle
var failures := 0
var expected_failures := 0
var table: Array[String] = []
var global_min_gap := 99.0

const PLATFORM_Y := 600.0
const BRAKE_STEPS := 150
const HZ := 120.0
const SURFACES := {"dirt": "Dirt", "clay": "WetClay", "grass": "Grass"}

func _initialize() -> void:
    call_deferred("_probe")

func check(ok: bool, label: String) -> void:
    print(("PASS " if ok else "FAIL ") + label)
    failures += int(not ok)

## Documented expected failure: printed clearly, not counted in the failure total.
func check_expected_fail(ok: bool, label: String, until: String) -> void:
    if ok:
        print("PASS " + label + " (marker can be removed)")
    else:
        print("EXPECTED-FAIL until " + until + ": " + label)
        expected_failures += 1

func ticks(n: int) -> void:
    for i in n:
        await physics_frame

func make_platform(surface: String, grade: float) -> Dictionary:
    var body := StaticBody3D.new()
    body.add_to_group(surface)
    var shape := CollisionShape3D.new()
    var box := BoxShape3D.new()
    box.size = Vector3(40.0,0.5,260.0)
    shape.shape = box
    body.add_child(shape)
    game.add_child(body)
    var origin := Vector3(300.0,PLATFORM_Y,0.0)
    body.global_transform = Transform3D(Basis(Vector3.RIGHT,-atan(grade)),origin)
    var start: Vector3 = body.global_transform * Vector3(0.0,0.25+0.65,-60.0)
    return {"body": body, "start": start, "yaw": PI, "basis": body.global_transform.basis * Basis(Vector3.UP,PI)}

func reset_drivetrain(mode: int) -> void:
    Input.action_release("Throttle")
    game.manual_transmission = false
    game.set_mode(mode,false)
    for axle in car.axles:
        axle.rotation_split = 0.0
    game.reverse = false
    game.shift_cooldown = 0.0

## Returns {advance, lateral, heading_deg, rpm_peak_first, time_over_4400_first, upshift_time, surfaces_ok}
func drive(start: Vector3, yaw: float, expect_surface: String, mode: int, seconds: float, basis := Basis.IDENTITY) -> Dictionary:
    reset_drivetrain(mode)
    game._teleport(start,yaw)
    if basis != Basis.IDENTITY:
        # Sit the van parallel to the slope, as it would be after driving onto it.
        car.transform = Transform3D(basis,start)
        PhysicsServer3D.body_set_state(car.get_rid(),PhysicsServer3D.BODY_STATE_TRANSFORM,car.transform)
        car.previous_global_position = start
    Input.action_press("Brakes")
    await ticks(BRAKE_STEPS)
    var surfaces_ok := true
    if expect_surface != "":
        surfaces_ok = car.wheel_array.all(func(w: Wheel) -> bool: return w.is_colliding() and w.surface_type == expect_surface)
    Input.action_release("Brakes")
    Input.action_press("Throttle")
    var p0 := car.global_position
    var fwd0 := -car.global_basis.z
    fwd0.y = 0.0
    fwd0 = fwd0.normalized()
    var side0 := Vector3.UP.cross(fwd0)
    var head0 := atan2(fwd0.x,fwd0.z)
    var rpm_peak := 0.0
    var over := 0
    var upshift := -1.0
    var slip_sum := 0.0
    var slip_n := 0
    var tcs_ticks := 0
    var shifts: Array = []
    var speeds: Array[float] = []
    var prev_gear := car.current_gear
    var steps := int(seconds*HZ)
    for i in steps:
        await physics_frame
        speeds.append(car.linear_velocity.length()*3.6)
        if car.current_gear != prev_gear and car.current_gear > 0 and prev_gear > 0:
            shifts.append({"t": float(i+1)/HZ, "i": i, "from": prev_gear, "to": car.current_gear, "kmh": speeds[i]})
        prev_gear = car.current_gear
        slip_sum += car.drive_slip_ratio
        slip_n += 1
        tcs_ticks += int(car.tcs_active)
        if car.current_gear == 1:
            rpm_peak = maxf(rpm_peak,car.motor_rpm)
            if car.motor_rpm > 4400.0:
                over += 1
        elif upshift < 0.0 and car.current_gear >= 2:
            upshift = float(i+1)/HZ
    Input.action_release("Throttle")
    var d := car.global_position-p0
    d.y = 0.0
    var fwd := -car.global_basis.z
    fwd.y = 0.0
    var head := atan2(fwd.x,fwd.z)
    var min_gap := 99.0
    for k in range(1,shifts.size()):
        min_gap = minf(min_gap,shifts[k]["t"]-shifts[k-1]["t"])
    var worst_drop := 0.0
    for sh in shifts:
        if sh["to"] > sh["from"]:
            for j in range(sh["i"]+1,mini(sh["i"]+1+int(HZ),speeds.size())):
                worst_drop = maxf(worst_drop,sh["kmh"]-speeds[j])
    return {
        "shifts": shifts, "min_gap": min_gap, "worst_upshift_drop": worst_drop,
        "advance": d.dot(fwd0), "lateral": d.dot(side0),
        "heading_deg": rad_to_deg(wrapf(head-head0,-PI,PI)),
        "rpm_peak_first": rpm_peak, "time_over_4400_first": float(over)/HZ,
        "upshift_time": upshift, "surfaces_ok": surfaces_ok,
        "slip_avg": slip_sum/maxf(1.0,float(slip_n)), "tcs_time": float(tcs_ticks)/HZ,
    }

## surface: "dirt" | "clay" | "grass"; grade: rise/run, e.g. 0.2; mode: 0 2H, 1 4H, 2 4L, 3 4L+lock
func run(surface: String, grade: float, mode: int, seconds: float) -> Dictionary:
    var key: String = SURFACES[surface]
    var platform := make_platform(key,grade)
    var r := await drive(platform["start"],platform["yaw"],key,mode,seconds,platform["basis"])
    (platform["body"] as Node).free()
    if not r["surfaces_ok"]:
        print("  wheels: ",car.wheel_array.map(func(w: Wheel) -> String: return "%s/%s" % [w.is_colliding(),w.surface_type]))
    check(r["surfaces_ok"],"%s %d%% mode %d: all wheels read surface %s" % [surface,int(grade*100.0),mode,key])
    record("%s %d%% mode %d, %.0f s" % [surface,int(grade*100.0),mode,seconds],r)
    return r

func run_main_climb(mode: int, seconds: float) -> Dictionary:
    var z := 318.0
    var course: Node = game.course
    var r := await drive(course.point_at(z)+Vector3.UP*0.63,course.yaw_at(z),"",mode,seconds)
    record("main climb z=318 mode %d, %.0f s" % [mode,seconds],r)
    return r

func shift_log(r: Dictionary) -> String:
    var parts: Array[String] = []
    for sh in r["shifts"]:
        parts.append("%.2fs %d>%d @%.1f km/h" % [sh["t"],sh["from"],sh["to"],sh["kmh"]])
    return "none" if parts.is_empty() else ", ".join(parts)

func record(label: String, r: Dictionary) -> void:
    if r["min_gap"] < global_min_gap:
        global_min_gap = r["min_gap"]
    var line := "BENCH | %-34s | adv %7.2f | lat %6.2f | head %6.1f | rpm1 %5.0f | >4400 %4.2f s | up %5.2f | slip %5.3f | tcs %4.2f s" % [
        label,r["advance"],r["lateral"],r["heading_deg"],r["rpm_peak_first"],r["time_over_4400_first"],r["upshift_time"],r["slip_avg"],r["tcs_time"]]
    table.append(line)
    print(line)

func _probe() -> void:
    game = load("res://lab.tscn").instantiate()
    root.add_child(game)
    current_scene = game
    car = game.car
    await ticks(62)
    check(car.eight_by_eight_variant < 0 and car.rear_axle.differential_lock_torque < 0.0,"stock van with open axles (differential_lock_torque < 0)")

    # Gating landmarks (4H = mode 1)
    var flat := await run("dirt",0.0,1,6.0)
    check(flat["advance"] > 20.0 and absf(flat["lateral"]) < 0.5,"flat dirt 4H 6 s: moved > 20 m (%.1f), sideways drift < 0.5 m (%.2f)" % [flat["advance"],flat["lateral"]])
    check(flat["advance"] > 20.0 and absf(flat["heading_deg"]) < 3.0,"flat dirt 4H 6 s: heading change < 3 deg (%.1f)" % flat["heading_deg"])
    var steep := await run("dirt",0.20,1,6.0)
    check(steep["advance"] >= 12.0,"dirt 20%% 4H 6 s: at least 12 m (%.1f)" % steep["advance"])
    var main := await run_main_climb(1,4.0)
    check(main["advance"] > 0.0,"main climb 4H 4 s: advances, no roll back (%.1f)" % main["advance"])
    check(flat["time_over_4400_first"] <= 0.0,"flat dirt 4H: no time above 4400 rpm in 1st gear (%.2f s)" % flat["time_over_4400_first"])

    # Ruling P3: traction control must not cost progress. Every climb is run with it off from the same start.
    var clay_on := {}
    var clay_off := {}
    for climb in [["dirt",0.10],["dirt",0.20],["clay",0.10],["clay",0.20],["grass",0.10],["grass",0.20],["main",1],["main",2]]:
        var on: Dictionary
        var off: Dictionary
        # The first run after a different climb comes out a few percent off (state the 150-step brake
        # hold does not settle), so the traction-control-on climb runs once as a discarded warm-up.
        for flag in [true,true,false]:
            game.test_traction_control_allowed = flag
            var r: Dictionary
            if climb[0] == "main":
                r = await run_main_climb(climb[1],4.0)
            else:
                r = await run(climb[0],climb[1],1,6.0)
            if flag:
                on = r
            else:
                off = r
        game.test_traction_control_allowed = true
        var name := "%s %s mode %d" % [climb[0],("z=318" if climb[0] == "main" else "%d%%" % int(climb[1]*100.0)),(climb[1] if climb[0] == "main" else 1)]
        var floor_adv: float = off["advance"]-maxf(0.03*absf(off["advance"]),0.2)
        check(on["advance"] >= floor_adv,"%s: advance on %.2f m >= off %.2f m - max(3%%, 0.2 m) = %.2f" % [name,on["advance"],off["advance"],floor_adv])
        if climb[0] == "clay" and climb[1] == 0.20:
            clay_on = on
            clay_off = off
    check(clay_on["slip_avg"] < clay_off["slip_avg"],"clay 20%% 4H: mean drive-wheel slip lower with traction control (%.3f vs %.3f)" % [clay_on["slip_avg"],clay_off["slip_avg"]])
    check(clay_on["tcs_time"] > 0.0 and clay_off["tcs_time"] == 0.0,"tcs_active fires with traction control (%.2f s) and never without (%.2f s)" % [clay_on["tcs_time"],clay_off["tcs_time"]])
    check(flat["tcs_time"] < 2.0,"flat dirt: traction control mostly stays out of the way (%.2f s)" % flat["tcs_time"])
    # Rpm-aware automatic gearbox (release 0.29.0, task 5).
    var low := await run("dirt",0.0,2,6.0)
    print("SHIFTS dirt 0% 4L: ",shift_log(low))
    check(low["upshift_time"] > 0.0,"flat dirt 4L: the automatic reaches 2nd within 6 s (%.2f s)" % low["upshift_time"])
    print("SHIFTS dirt 0% 4H: ",shift_log(flat))
    var hill := await run("dirt",0.20,1,14.0)
    print("SHIFTS dirt 20% 4H, 14 s: ",shift_log(hill))
    check(hill["worst_upshift_drop"] <= 1.0,"dirt 20%% 4H: no upshift is followed by a speed drop over 1 km/h within 1 s (%.2f km/h, %d shifts)" % [hill["worst_upshift_drop"],hill["shifts"].size()])
    check(global_min_gap >= 0.7,"every interval between shifts is at least 0.7 s (smallest so far %.2f s)" % global_min_gap)

    await ticks(2)
    check(car.traction_control_enabled,"lab enables traction control on the stock van on the ground")
    game.drift.progress = 1.0
    await ticks(3)
    check(game.drift.blend >= 0.48 and not car.traction_control_enabled,"lab disables traction control in the drift zone (blend %.2f)" % game.drift.blend)
    await ticks(240)
    check(game.drift.blend == 0.0 and car.traction_control_enabled,"traction control returns once the drift blend has faded")
    car.set_eight_by_eight(0)
    await ticks(3)
    check(not car.traction_control_enabled,"lab keeps traction control off on the 8x8")
    car.set_eight_by_eight(-1)
    await ticks(30)
    check(car.eight_by_eight_variant < 0 and car.traction_control_enabled,"traction control is back after leaving the 8x8")

    game.flight.start()
    await ticks(5)
    check(game.flight.active and not car.traction_control_enabled,"lab keeps traction control off in flight")

    check(global_min_gap >= 0.7,"every interval between shifts, all runs, is at least 0.7 s (smallest %.2f s)" % global_min_gap)
    print("BENCH TABLE")
    for line in table:
        print(line)
    print("EXPECTED-FAIL count (not in total): ",expected_failures)
    quit(int(failures != 0))
