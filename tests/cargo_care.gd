extends SceneTree
## Cargo integrity without the game: jolts, smooth driving, teleports, tipping over, penalties and stars.
const DT := 1.0/120.0
var Care: GDScript
var care: RefCounted
var failures := 0

func _initialize() -> void:
    if ResourceLoader.exists("res://cargo_care.gd"):
        Care = load("res://cargo_care.gd")
    if Care==null:
        check(false,"the cargo care model exists")
        quit(1)
        return
    _driving()
    _jolts()
    _teleports()
    _skipping()
    _tipping()
    _penalties()
    _stars()
    _profiles()
    print("CARGO CARE failures=",failures)
    quit(int(failures!=0))

func check(ok: bool, label: String) -> void:
    print(("PASS " if ok else "FAIL ") + label)
    failures += int(not ok)

func fresh() -> void:
    care = Care.new()

func hold(seconds: float, velocity: Vector3, up := Vector3.UP) -> void:
    for i in roundi(seconds/DT):
        care.step(DT,velocity,up)

## The speed along `axis` goes up for 0.5 s and down for 0.5 s with the same acceleration.
func saw(seconds: float, accel: float, axis: Vector3) -> void:
    var speed := 0.0
    for i in roundi(seconds/DT):
        speed += (accel if i%120<60 else -accel)*DT
        care.step(DT,axis*speed,Vector3.UP)

## A constant acceleration from rest, then the speed it gave.
func push(seconds: float, accel: Vector3, rest := 1.0) -> void:
    hold(DT,Vector3.ZERO)
    for i in roundi(seconds/DT):
        care.step(DT,accel*(i+1)*DT,Vector3.UP)
    hold(rest,accel*seconds)

func _driving() -> void:
    fresh()
    hold(30.0,Vector3(0,0,15))
    check(care.integrity==100.0,"30 s at a constant speed take nothing (%.2f)" % care.integrity)

    fresh()
    for i in roundi(5.0/DT):
        care.step(DT,Vector3(0,0,3.0*i*DT),Vector3.UP)
    check(care.integrity==100.0,"5 s of 3 m/s² take nothing (%.2f)" % care.integrity)

    fresh()
    saw(2.0,20.0,Vector3.RIGHT)
    check(care.integrity<90.0,"2 s of a horizontal 20 m/s² saw take more than 10 (%.2f)" % care.integrity)

    var before: float = care.integrity
    care.step(0.0,Vector3(0,10,0),Vector3.RIGHT)
    check(care.integrity==before,"a step of zero time changes nothing (%.2f)" % care.integrity)

    care.reset()
    check(care.integrity==100.0,"reset gives whole cargo")
    hold(1.0,Vector3(0,0,12))
    check(care.integrity==100.0,"the first frame after a reset does not count (%.2f)" % care.integrity)

func _jolts() -> void:
    fresh()
    push(2.0,Vector3(0,0,-7.5))
    check(care.integrity==100.0,"2 s of firm braking at 7.5 m/s² take nothing (%.2f)" % care.integrity)

    fresh()
    push(2.0,Vector3(0,0,-9.5))
    check(care.integrity==100.0,"2 s of a horizontal 9.5 m/s² take nothing (%.2f)" % care.integrity)

    for speed: float in [20.0,30.0]:
        fresh()
        hold(1.0,Vector3(0,0,speed))
        hold(1.0,Vector3.ZERO)
        check(care.integrity<=40.0,"a stop from %.0f m/s in one frame takes at least 60 (%.2f)" % [speed,care.integrity])

    fresh()
    push(0.2,Vector3(20,0,0))
    check(care.integrity>=85.0 and care.integrity<=98.0,"0.2 s of a horizontal 20 m/s² take from 2 to 15 (%.2f)" % care.integrity)

    fresh()
    saw(2.0,1.9,Vector3.UP)
    var gentle: float = care.integrity
    check(gentle==100.0,"2 s of a vertical 1.9 m/s² saw take nothing (%.2f)" % gentle)
    fresh()
    saw(2.0,6.0,Vector3.UP)
    check(care.integrity>=25.0 and care.integrity<=52.0,"a vertical 6 m/s² saw takes from 48 to 75 (%.2f)" % care.integrity)

    fresh()
    hold(1.0,Vector3(0,0,10))
    hold(DT,Vector3(0,0,5))
    hold(1.0,Vector3.ZERO)
    check(care.integrity>=25.0 and care.integrity<=75.0,"a stop from 10 m/s in two frames takes from 25 to 75 (%.2f)" % care.integrity)

    fresh()
    hold(DT,Vector3.ZERO)
    var speed := 0.0
    for i in roundi(0.45/DT):
        speed += (-9.8 if i<roundi(0.3/DT) else 20.0)*DT
        care.step(DT,Vector3(0,speed,0),Vector3.UP)
    hold(1.0,Vector3(0,speed,0))
    check(care.integrity>=56.0 and care.integrity<=72.0,"0.3 s of free fall and the landing take from 28 to 44 (%.2f)" % care.integrity)

func _teleports() -> void:
    fresh()
    hold(1.0,Vector3.ZERO)
    hold(1.0,Vector3(50,0,0))
    check(care.integrity==100.0,"a 50 m/s change in one frame is a teleport (%.2f)" % care.integrity)

    fresh()
    hold(1.0,Vector3.ZERO)
    care.skip()
    hold(1.0,Vector3(10,0,0))
    check(care.integrity==100.0,"a skipped 10 m/s change takes nothing (%.2f)" % care.integrity)
    hold(1.0,Vector3.ZERO)
    check(care.integrity<100.0,"the same change without a skip is a jolt (%.2f)" % care.integrity)

func _skipping() -> void:
    fresh()
    hold(1.0,Vector3.ZERO)
    care.skip()
    hold(DT,Vector3(10,0,0))
    check(care.integrity==100.0,"a plain skip covers the next frame (%.2f)" % care.integrity)
    hold(DT,Vector3.ZERO)
    check(care.integrity<100.0,"and only that one (%.2f)" % care.integrity)

    # The second and the third case: a later shorter skip and a reset do not cut the window.
    for later: String in ["","skip","reset"]:
        fresh()
        hold(1.0,Vector3.ZERO)
        care.skip(1.5)
        if later!="":
            care.call(later)
        saw(1.4,20.0,Vector3.UP)
        check(care.integrity==100.0,"1.4 s of a strong saw in a 1.5 s skip%s take nothing (%.2f)" % [" and a later "+later if later!="" else "",care.integrity])
        saw(0.5,20.0,Vector3.UP)
        check(care.integrity<100.0,"the saw counts after the skip (%.2f)" % care.integrity)

    fresh()
    care.skip(1.5)
    hold(1.4,Vector3.ZERO,Vector3.RIGHT)
    check(care.integrity==100.0,"lying on the side is free in a skip (%.2f)" % care.integrity)
    hold(0.5,Vector3.ZERO,Vector3.RIGHT)
    check(care.integrity<100.0,"and counts after it (%.2f)" % care.integrity)

func _tipping() -> void:
    fresh()
    hold(2.0,Vector3.ZERO,Vector3.RIGHT)
    check(care.integrity>=49.0 and care.integrity<=51.0,"2 s on the side take half (%.2f)" % care.integrity)
    hold(10.0,Vector3.ZERO,Vector3.RIGHT)
    check(care.integrity==0.0,"integrity stops at 0 (%.2f)" % care.integrity)

func _penalties() -> void:
    fresh()
    care.penalize(15.0)
    check(care.integrity==85.0,"a penalty of 15 leaves 85 (%.2f)" % care.integrity)
    care.penalize(80.0)
    care.penalize(15.0)
    check(care.integrity==0.0,"a penalty of 15 from 5 leaves 0 (%.2f)" % care.integrity)

func _stars() -> void:
    for sample: Array in [[95.0,false,3],[90.0,false,3],[89.9,false,2],[70.0,false,2],[69.9,false,1],[0.0,false,1],[100.0,true,1]]:
        var got: int = Care.stars(sample[0],sample[1])
        check(got==sample[2],"%.1f %% with flew=%s give %d stars (%d)" % [sample[0],sample[1],sample[2],got])

## The sensitivity is in fields: the defaults are those of the cargo, the bus sets its own.
func _profiles() -> void:
    fresh()
    check([care.a0,care.gain,care.a0_flat,care.gain_flat]==[Care.A0,Care.GAIN,Care.A0_FLAT,Care.GAIN_FLAT],"a new object has the profile of the cargo")
    # What the constants give, computed here and not read from the calibration.
    for sample: Array in [[Vector3.UP,Care.A0+3.0,Care.A0,Care.GAIN],[Vector3.RIGHT,Care.A0_FLAT+5.0,Care.A0_FLAT,Care.GAIN_FLAT]]:
        fresh()
        push(1.0,sample[0]*sample[1],0.0)
        var due: float = sample[3]*_above(sample[1],sample[2],1.0)
        check(due>10.0 and absf(100.0-care.integrity-due)<0.01,"1 s of %.0f m/s² along %s takes %.3f, as the constants say (%.3f)" % [sample[1],sample[0],due,100.0-care.integrity])
    var bus: GDScript = load("res://shark_bus.gd") if ResourceLoader.exists("res://shark_bus.gd") else null
    check(bus!=null,"the bus has a profile of its own")
    if bus==null:
        return
    for sample: Array in [[4.0,true],[8.0,false]]:
        fresh()
        for field: String in bus.COMFORT:
            care.set(field,bus.COMFORT[field])
        push(1.0,Vector3(0,0,-sample[0]))
        check((care.integrity==100.0)==sample[1],"passengers: 1 s of braking at %.0f m/s² %s (%.2f)" % [sample[0],"takes nothing" if sample[1] else "costs comfort",care.integrity])

## The integral of the smoothed acceleration above `limit`, m/s, frame by frame.
func _above(accel: float, limit: float, seconds: float) -> float:
    var sum := 0.0
    for i in roundi(seconds/DT):
        sum += maxf(0.0,accel*(1.0-exp(-(i+1)*DT/Care.TAU))-limit)*DT
    return sum
