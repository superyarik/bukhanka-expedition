extends RefCounted
## RPM/pedal-to-sound mapping for the rendered engine loops (`audio/generate_boxer.py`).
## This does not change Vehicle torque, idle RPM, or rev limits.
##
## A stream holds LAYERS loops of whole engine cycles: five rpm bands under load, the same five
## coasting, and the fuel cut. One pitch drives them all, so the bands never drift apart.
## Gains are linear and belong to those loops; `level` is the loudness of the whole engine.

const IDLE_RPM := 800.0
# Centre of every band as a multiple of the lowest one, as rendered.
const BANDS: Array[float] = [1.0,1.6875,2.6875,4.125,6.125]
const LAYERS := 11
const LIMITER := 10
const CUT_HOLD := 0.20
const NO_POP := 0
const CRACKLE := 1
const BANG := 2
# Lift off above this share of max rpm after a hard pull, and the exhaust pops.
const POP_RPM := 0.62

# kind: which set of loops; tune: small shift of tone and speed; level: loudness;
# bark: extra loudness under load; pops: chance of a backfire;
# eq: dB at 32, 100, 320, 1000, 3200 and 10000 Hz.
const STOCK: Array[Dictionary] = [
    {"kind":"boxer","tune":1.0,"level":1.0,"bark":1.0,"pops":0.65,"eq":[0.0,0.0,0.0,0.0,0.0,0.0]}, # olive
    {"kind":"boxer","tune":0.955,"level":1.0,"bark":0.94,"pops":0.35,"eq":[1.0,2.0,0.5,-2.5,-3.0,-3.0]}, # grey: softer and deeper
    {"kind":"boxer","tune":0.975,"level":1.03,"bark":1.08,"pops":0.95,"eq":[0.5,0.5,2.5,2.5,1.0,0.0]}, # Expedition: open, raspy pipe
    {"kind":"boxer","tune":1.045,"level":0.97,"bark":1.0,"pops":0.65,"eq":[-1.0,0.5,0.0,2.0,2.0,1.0]}, # mint: brighter
]
const EIGHT: Array[Dictionary] = [
    {"kind":"diesel","tune":1.0,"level":1.0,"bark":1.0,"pops":0.0,"eq":[1.0,1.5,0.0,-1.0,-1.5,-1.0]}, # van
    {"kind":"diesel","tune":0.95,"level":1.0,"bark":1.05,"pops":0.0,"eq":[1.0,1.0,1.5,2.0,1.0,0.0]}, # Golovastik: more tractor
]

var profile: Dictionary = STOCK[0]
var pitch := 1.0
var level := 0.0
var load_mix := 0.0
var limiter_mix := 0.0
var limiter_on := false
var gains := PackedFloat32Array()
# What the exhaust fires this frame: NO_POP, CRACKLE or BANG.
var pop_due := NO_POP
var _crawl_share := 0.0
var _crawl_gear := 0
var _crawl_shift := 0.0
var _hold := 0.0
var _rpm := IDLE_RPM
var _clock := 0.0
var _armed := 0.0
var _pops_left := 0
var _pop_wait := 0.0
var _pop_bang := 0.0
var _rng := RandomNumberGenerator.new()

func _init() -> void:
    gains.resize(LAYERS)

static func profile_for(eight_variant: int, trim: int) -> Dictionary:
    return EIGHT[eight_variant] if eight_variant >= 0 else STOCK[clampi(trim,0,STOCK.size()-1)]

func advance(dt: float, rpm: float, max_rpm: float, pedal: float, load: float, redline: bool) -> void:
    var ratio := rpm / maxf(max_rpm, 1.0)
    # GEVP cuts above max_rpm * 1.1. Hold around the sawtooth instead of
    # depending on one render frame seeing the plug-in's one-tick cut state.
    if pedal <= 0.30 or ratio < 1.035:
        _hold = 0.0
    elif redline or ratio >= 1.085:
        _hold = CUT_HOLD
    else:
        _hold = maxf(0.0, _hold - dt)
    limiter_on = _hold > 0.0
    limiter_mix = lerpf(limiter_mix, 1.0 if limiter_on else 0.0, 1.0 - exp(-45.0 * dt))

    # An idling engine hunts a little; the solver holds it at exactly idle_rpm.
    _clock = fposmod(_clock + dt, 1000.0)
    var hunting := 1.0 - smoothstep(IDLE_RPM * 1.05, IDLE_RPM * 1.6, rpm)
    var sway := 1.0 + hunting * (0.012 * sin(_clock * 2.3) + 0.009 * sin(_clock * 5.1 + 1.0))
    _rpm = lerpf(_rpm, rpm, 1.0 - exp(-16.0 * dt))
    pitch = clampf(_rpm / IDLE_RPM * sway * float(profile.tune), 0.57, 9.1) # the drift kit revs to 6930

    # The physics thread zeroes the throttle during a fuel cut: keep the pull by the pedal.
    var wanted := clampf(load, 0.0, 1.0)
    if limiter_on:
        wanted = maxf(wanted, clampf(pedal, 0.0, 1.0))
    load_mix = lerpf(load_mix, wanted, 1.0 - exp(-(22.0 if wanted > load_mix else 13.0) * dt))
    # Coasting falls back below idle loudness, a pull rises with the revs.
    var revs := clampf((ratio - 0.17) / 0.83, 0.0, 1.0)
    var pull := pow(load_mix, 0.75)
    level = float(profile.level) * lerpf(lerpf(0.27, 0.21, revs), lerpf(0.36, 0.46, revs) * float(profile.bark), pull)
    _mix_bands()
    _advance_pops(dt, ratio, pedal, load)

## The 8x8 drive reports rpm by effort, so full throttle is one flat note from the start.
## For the ear only: a heavy flywheel and two ranges that wind up with road speed.
## `effort` is the solver's rpm share, `travel` the share of top speed; returns the rpm share.
func crawl(dt: float, effort: float, travel: float) -> float:
    var gear := _crawl_gear
    if travel > 0.55:
        gear = 1
    elif travel < 0.42:
        gear = 0
    if gear != _crawl_gear:
        _crawl_gear = gear
        _crawl_shift = 0.22
    _crawl_shift = maxf(0.0, _crawl_shift - dt)
    var wound := travel / 0.55 * 0.86 if gear == 0 else remap(travel, 0.42, 1.0, 0.46, 0.92)
    var target := clampf(maxf(wound, effort * 0.42), 0.0, 0.92)
    _crawl_share = lerpf(_crawl_share, target, 1.0 - exp(-(4.0 if target > _crawl_share else 6.0) * dt))
    return _crawl_share

## Pull of the 8x8 engine: turning on the spot loads it too, a range change lets go for a moment.
func crawl_load(throttle: float, steering: float) -> float:
    return maxf(throttle, 0.55 * absf(steering)) * (0.25 if _crawl_shift > 0.0 else 1.0)

func _mix_bands() -> void:
    gains.fill(0.0)
    var on := sin(load_mix * PI * 0.5) * (1.0 - limiter_mix)
    var off := cos(load_mix * PI * 0.5) * (1.0 - limiter_mix)
    var top := BANDS.size() - 1
    var low := 0
    while low < top - 1 and pitch >= BANDS[low + 1]:
        low += 1
    var blend := clampf(log(pitch / BANDS[low]) / log(BANDS[low + 1] / BANDS[low]), 0.0, 1.0)
    for pair in [[low, cos(blend * PI * 0.5)], [low + 1, sin(blend * PI * 0.5)]]:
        gains[pair[0]] = pair[1] * on
        gains[pair[0] + BANDS.size()] = pair[1] * off
    gains[LIMITER] = limiter_mix

func _advance_pops(dt: float, ratio: float, pedal: float, load: float) -> void:
    pop_due = NO_POP
    if ratio > POP_RPM and load > 0.55:
        _armed = 0.35
    else:
        _armed = maxf(0.0, _armed - dt)
    if _armed > 0.0 and pedal < 0.08:
        _armed = 0.0
        if _rng.randf() < float(profile.pops):
            _pops_left = _rng.randi_range(3, 7)
            _pop_bang = 0.85
            _pop_wait = _rng.randf_range(0.05, 0.16)
    if _pops_left > 0:
        _pop_wait -= dt
        if pedal > 0.2:
            _pops_left = 0
        elif _pop_wait <= 0.0:
            _pops_left -= 1
            # Fuel left in the pipe goes off in clumps: quick pairs, then a gap, fewer bangs each time.
            _pop_wait = _rng.randf_range(0.035, 0.09) if _rng.randf() < 0.6 else _rng.randf_range(0.13, 0.28)
            pop_due = BANG if _rng.randf() < _pop_bang else CRACKLE
            _pop_bang *= 0.72

## Ground sound is gone (flight, mute): forget scheduled backfires.
func hush() -> void:
    _pops_left = 0
    _armed = 0.0
    pop_due = NO_POP
