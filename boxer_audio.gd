extends RefCounted
## RPM/pedal-to-sound mapping for the original uneven-pulse flat four loops.
## This does not change Vehicle torque, idle RPM, or rev limits.

const LOOP_RPM := 960.0
const CUT_HZ := 10.8
const CUT_HOLD := 0.20
var pitch := 800.0 / LOOP_RPM
var body_gain := 0.15
var edge_gain := 0.006
var limiter_on := false
var _hold := 0.0
var _phase := 0.0
var _gate := 1.0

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
    if _hold > 0.0:
        _phase = fposmod(_phase + CUT_HZ * dt, 1.0) if limiter_on else 0.0
    else:
        _phase = 0.0
    limiter_on = _hold > 0.0
    var cutting := limiter_on and _phase < 0.46
    _gate = lerpf(_gate, 0.15 if cutting else 1.0, 1.0 - exp(-90.0 * dt))
    pitch = lerpf(pitch, clampf(rpm / LOOP_RPM, 0.57, 8.0), 1.0 - exp(-13.0 * dt))
    var load_mix := clampf(load, 0.0, 1.0)
    # Keep exhaust volume from chasing the physics thread's rapid zero-torque
    # frames during the cut; rhythm is controlled by our smoothed gate.
    if limiter_on:
        load_mix = maxf(load_mix, clampf(pedal, 0.0, 1.0) * 0.7)
    body_gain = lerpf(0.15, 0.33, load_mix) * _gate
    edge_gain = lerpf(0.006, 0.15, load_mix) * lerpf(0.72, 1.0, clampf(ratio, 0.0, 1.0)) * _gate
