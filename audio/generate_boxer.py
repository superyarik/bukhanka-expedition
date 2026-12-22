"""Original engine loops: a flat four with unequal-length headers and a heavy diesel cousin.

Needs numpy (python3 -m pip install numpy). Regenerate: python3 audio/generate_boxer.py
Everything is synthesised; no external samples.

Every loop holds a whole number of 720-degree cycles, SAMPLES per cycle, all starting at the
same crank angle. The game plays them in one AudioStreamSynchronized at one pitch
(engine rpm / reference rpm), so neighbouring rpm bands stay in phase while they crossfade.
Pipes and body resonances are fixed in hertz, that is why each band is rendered separately:
speeding one loop up five times would drag the bass up with it.
"""
from pathlib import Path
import wave

import numpy as np

BASE = Path(__file__).parent
CYCLES = 40
SAMPLES = 3600
LIMIT_CYCLES = 80
TAU = 2 * np.pi
# Both rows share the ratios in BANDS of boxer_audio.gd; the diesel turns 0.82 times slower.
BANDS = {"boxer": [800, 1350, 2150, 3300, 4900], "diesel": [656, 1107, 1763, 2706, 4018]}
# Firing angle in degrees, strength, bank. The left bank breathes through the longer header,
# so its pulses arrive late and softer: strong-weak-strong-weak, "bu-bu-bu".
FIRING = {
    "boxer": [(0, 1.00, 0), (222, 0.50, 1), (366, 0.86, 0), (590, 0.60, 1)],
    "diesel": [(0, 1.00, 0), (190, 0.70, 1), (360, 0.90, 0), (556, 0.62, 1)],
}


def peak(f, center, q, gain):
    """Resonance as a complex gain added to a flat response."""
    x = f / center
    return gain * (1j * x / q) / (1 - x * x + 1j * x / q)


def lowpass(f, cut, order=2):
    return 1 / (1 + 1j * f / cut) ** order


def pipe(f, length, reflect, damp):
    """Standing waves of an open pipe filled with hot gas."""
    trip = 2 * length / 470.0
    loss = reflect * np.exp(-np.sqrt(f) / damp)
    return 1 / (1 + loss * np.exp(-1j * TAU * f * trip))


def render(kind, rpm, load, seed, cycles=CYCLES, limiter=False):
    rng = np.random.default_rng(seed)
    n = cycles * SAMPLES
    rate = SAMPLES * rpm / 120
    f = np.fft.rfftfreq(n, 1 / rate)
    diesel = kind == "diesel"
    high = np.clip((rpm - 800) / 4000, 0, 1)
    # The engine hunts most at idle and settles as it spins up.
    wobble = (0.10 if not load else 0.06) * (1 - 0.65 * high)
    shake = 5.0 * (1 - 0.6 * high)
    hits = [np.zeros(n), np.zeros(n)]
    cracks = np.zeros(n)
    for c in range(cycles):
        # Limiter: two cycles firing, two cycles cut.
        cut = limiter and c % 4 >= 2
        for index, (angle, strength, bank) in enumerate(FIRING[kind]):
            amp = strength * (1 - 0.22 * high * bank + 0.16 * high * (index == 0)) * (1 + rng.normal(0, wobble))
            if cut:
                amp *= 0.05
            elif limiter:
                amp *= 1.0 + 0.25 * (c % 4 == 0)
            # A longer pipe is a fixed delay in time, so in degrees it grows with the revs.
            angle += 16 * high * bank
            spread = rng.normal(0, shake * (1.6 if limiter else 1.0))
            at = ((c * 720 + angle + spread) / 720 * SAMPLES) % n
            i = int(at)
            hits[bank][i] += amp * (1 - at + i)
            hits[bank][(i + 1) % n] += amp * (at - i)
            # Unburnt mixture lights up in the hot pipe right as the spark is cut and returns.
            if limiter and index == 0 and c % 4 in (0, 2):
                cracks[(i + int(rng.uniform(0, 0.12) * SAMPLES)) % n] += rng.uniform(0.55, 1.0) * (1.0 if c % 4 == 2 else 0.55)
    t = np.arange(n) / rate
    cycle = 120 / rpm

    def shape(rise, fall):
        s = (1 - np.exp(-t / rise)) * np.exp(-t / fall)
        return np.fft.rfft(s / s.sum())

    blow = cycle * 0.030 + 0.0008
    rise = 0.0005 if load else 0.0011
    right = np.fft.rfft(hits[0]) * shape(rise, blow)
    left = np.fft.rfft(hits[1]) * shape(rise * 1.7, blow * 1.25) * lowpass(f, 900, 1)
    gas = right * pipe(f, 2.5, 0.62, 34) + left * pipe(f, 3.1, 0.62, 34)
    if diesel:
        tone = 0.50 + peak(f, 44, 1.3, 0.8) + peak(f, 72, 1.5, 1.5) + peak(f, 125, 1.8, 1.7) + peak(f, 215, 2.0, 1.1) + peak(f, 340, 2.4, 0.7)
    else:
        tone = 0.40 + peak(f, 52, 1.3, 0.55) + peak(f, 88, 1.5, 1.5) + peak(f, 150, 1.8, 1.9) + peak(f, 260, 2.0, 1.5) + peak(f, 430, 2.4, 0.8)
    muffler = lowpass(f, (620 if load else 420) * (1 + 0.8 * high), 2)
    subsonic = 1 / (1 + (31 / np.maximum(f, 1e-6)) ** 4)
    body = np.fft.irfft(gas * tone * muffler * subsonic, n)
    body /= body.std()
    # Overdriven pipe: adds the upper harmonics that carry the bass on small speakers.
    drive = (0.85 if load else 0.50) + 0.25 * high
    body = np.tanh(body * drive + 0.18) - np.tanh(0.18)
    body /= body.std()

    # Gas rushing out behind every pulse.
    puff = np.fft.irfft(np.fft.rfft(hits[0] + hits[1]) * shape(0.0015, cycle * 0.09 + 0.002), n)
    puff = np.clip(puff / puff.max(), 0, None)
    white = np.fft.rfft(rng.normal(size=n))
    hiss = np.fft.irfft(white * peak(f, 420, 0.7, 1.0) * lowpass(f, 1500 + 1600 * high, 2), n)
    hiss = hiss / hiss.std() * (0.12 + puff)
    sound = body + hiss * ((0.10 + 0.10 * high) if load else (0.05 + 0.04 * high))

    if load:
        # Hard bark of an open throttle, only above idle.
        bark = np.fft.irfft(gas * (peak(f, 480, 1.8, 1.0) + peak(f, 830, 2.2, 0.6)) * lowpass(f, 2400, 2), n)
        bark = np.tanh(bark / bark.std() * 0.9)
        sound += bark * (0.36 + 0.24 * high)

    # Valve gear: tiny ticks at the camshaft rate.
    ticks = np.zeros(n)
    for k in range(cycles * 8):
        ticks[int((k + rng.normal(0, 0.03)) * SAMPLES / 8) % n] += rng.uniform(0.4, 1.0)
    ring = sum(a * np.sin(TAU * h * t) * np.exp(-t / d) for h, a, d in [(1350, 1.0, 0.0022), (2300, 0.7, 0.0015), (3600, 0.35, 0.001)])
    tick = np.fft.irfft(np.fft.rfft(ticks) * np.fft.rfft(ring), n)
    sound += tick / np.abs(tick).max() * (0.02 if diesel else 0.075)

    if diesel:
        # Combustion rumble of a big compression-ignition block. Every firing shakes loose a cloud of
        # small dull impacts, and the iron answers with noise: a few clean ringing tones sound like wood.
        knock = np.zeros(n)
        for c in range(cycles):
            for angle, strength, _bank in FIRING[kind]:
                force = strength * rng.uniform(0.8, 1.1)
                for _ in range(16):
                    at = (c * 720 + angle + rng.gamma(2.0, 24)) / 720 * SAMPLES
                    knock[int(at) % n] += force * rng.uniform(-1, 1)
        iron = rng.normal(size=n) * (1 - np.exp(-t / 0.002)) * np.exp(-t / 0.016)
        grain = peak(f, 210, 0.8, 1.0) + peak(f, 480, 0.8, 0.8) + peak(f, 1050, 0.9, 0.45)
        rattle = np.fft.irfft(np.fft.rfft(knock) * np.fft.rfft(iron) * grain * lowpass(f, 1700, 2), n)
        rattle = np.tanh(rattle / rattle.std() * 0.7)
        sound += rattle / rattle.std() * (0.26 if load else 0.19) * (1 + 0.25 * high)
        # Straight-cut gears and a lazy turbo: whole orders of the cycle keep the loop seamless.
        turn = TAU * np.arange(n) / SAMPLES
        sway = 0.35 * np.sin(turn / 4)
        gears = np.sin(38 * turn + sway) + 0.45 * np.sin(76 * turn + 2 * sway) + 0.3 * np.sin(57 * turn + 1.0)
        sound += gears * (0.035 + 0.045 * high) * (1.0 + 0.3 * np.sin(turn / 2))
        if load:
            sound += np.sin(139 * turn + 1.5 * np.sin(turn / 5)) * 0.045 * high

    if limiter:
        noise = rng.normal(size=n)
        bang = np.fft.irfft(np.fft.rfft(cracks) * shape(0.0003, 0.006), n)
        bang = np.clip(bang / bang.max(), 0, None)
        burst = np.fft.irfft(np.fft.rfft(noise * bang) * (0.5 + peak(f, 240, 1.2, 1.6) + peak(f, 700, 1.5, 1.0)) * lowpass(f, 2600, 2), n)
        thump = np.fft.irfft(np.fft.rfft(cracks) * shape(0.0008, 0.005) * (peak(f, 85, 1.6, 1.5) + peak(f, 190, 2.0, 1.0)), n)
        sound += burst / np.abs(burst).max() * 2.0 + thump / np.abs(thump).max() * 1.5

    spectrum = np.fft.rfft(sound)
    spectrum *= subsonic / (1 + (f / 11000) ** 12)
    spectrum[0] = 0
    return np.fft.irfft(spectrum, n)


def save(name, signal, rate, level=0.25):
    """Same loudness for every loop; the game sets the balance."""
    signal = signal / signal.std() * level
    signal = np.where(np.abs(signal) > 0.7, np.sign(signal) * (0.7 + 0.27 * np.tanh((np.abs(signal) - 0.7) / 0.27)), signal)
    with wave.open(str(BASE / name), "wb") as fd:
        fd.setparams((1, 2, round(rate), 0, "NONE", "not compressed"))
        fd.writeframes((signal * 32767).round().astype("<i2").tobytes())


def pop(seed, small=False):
    """Unburnt fuel going off in the hot pipe after the driver lifts off: a shock wave, not a thud.

    A steep front with a short suction behind it rings the pipe, tears the air into a hiss and
    comes back once or twice from the closed end. `small` is the dry crackle between the bangs.
    """
    rng = np.random.default_rng(seed)
    rate, n = 32000, 5760 if small else 9600
    t = np.arange(n) / rate
    f = np.fft.rfftfreq(n, 1 / rate)
    width = rng.uniform(0.00030, 0.00050) if small else rng.uniform(0.0007, 0.0012)
    # Friedlander blast wave, softened over a fraction of a millisecond.
    shock = (1 - t / width) * np.exp(-t / width) * (1 - np.exp(-t / 0.00006))
    # The charge rarely burns in one go: a few fronts chase each other.
    fronts = np.zeros(n)
    fronts[int(0.001 * rate)] = 1.0
    for _ in range(2 if small else 4):
        fronts[int((0.001 + rng.uniform(0.0006, 0.009)) * rate)] += rng.uniform(0.25, 0.7) * rng.choice([1, 1, -1])
    trip = rng.uniform(0.0085, 0.0115)
    for k, gain in enumerate([-0.42, 0.20], 1):
        fronts[int((0.001 + k * trip) * rate)] += gain
    blast = np.fft.rfft(shock) * np.fft.rfft(fronts)
    ring = 0.9
    for center, q, gain in [(135, 1.6, 2.6), (250, 1.8, 2.4), (470, 2.0, 1.8), (820, 2.2, 1.1), (1350, 2.2, 0.6)]:
        ring = ring + peak(f, center * rng.uniform(0.88, 1.14), q, gain * (0.45 if small and center < 400 else 1.0))
    body = np.fft.irfft(blast * ring * lowpass(f, 5200, 1), n)
    body /= np.abs(body).max()
    tear = rng.normal(size=n) * (1 - np.exp(-t / 0.0002)) * (np.exp(-t / 0.0035) + 0.16 * np.exp(-t / 0.022))
    tear = np.roll(tear, int(0.001 * rate))
    tear = np.fft.irfft(np.fft.rfft(tear) * (peak(f, 750, 0.9, 1.0) + peak(f, 2100, 0.9, 0.9)) * lowpass(f, 6500, 2), n)
    tear /= np.abs(tear).max()
    sound = np.tanh(1.7 * (body + (0.55 if small else 0.42) * tear))
    sound = np.fft.irfft(np.fft.rfft(sound) / (1 + (45 / np.maximum(f, 1e-6)) ** 4), n)
    return sound * np.minimum(1, (n - 1 - np.arange(n)) / 1600)


def save_pop(name, signal, top):
    signal = signal / np.abs(signal).max() * top
    with wave.open(str(BASE / name), "wb") as fd:
        fd.setparams((1, 2, 32000, 0, "NONE", "not compressed"))
        fd.writeframes((signal * 32767).round().astype("<i2").tobytes())


if __name__ == "__main__":
    for kind, bands in BANDS.items():
        rate = SAMPLES * bands[0] / 120
        for i, rpm in enumerate(bands):
            save(f"{kind}_load_{i}.wav", render(kind, rpm, 1, 100 + i), rate)
            save(f"{kind}_coast_{i}.wav", render(kind, rpm, 0, 200 + i), rate)
        save(f"{kind}_limiter.wav", render(kind, bands[-1] * 1.05, 1, 300, LIMIT_CYCLES, True), rate)
    for i in range(5):
        save_pop(f"boxer_pop_{i}.wav", pop(400 + i), 0.92)
        save_pop(f"boxer_crackle_{i}.wav", pop(500 + i, True), 0.80)
