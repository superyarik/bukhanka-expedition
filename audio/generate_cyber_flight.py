"""Hover drive of the Cyberbukhanka: three seamless layers and three one-shots.

Needs numpy. Regenerate: python3 audio/generate_cyber_flight.py. No external samples.
core    - reactor hum with a slow "wub-wub": the boxer heartbeat turned electric
turbine - spinning blades, whistles and their sidebands
thrust  - torn air under the pods, heard on climb and at speed
"""
from pathlib import Path
import wave

import numpy as np

BASE = Path(__file__).parent
RATE = 32000
SECONDS = 6
TAU = 2 * np.pi
N = RATE * SECONDS
rng = np.random.default_rng(231)


def peak(f, center, q, gain):
    x = f / center
    return gain * (1j * x / q) / (1 - x * x + 1j * x / q)


def lowpass(f, cut, order=2):
    return 1 / (1 + 1j * f / cut) ** order


def save(name, signal, level):
    signal = signal / signal.std() * level
    signal = np.where(np.abs(signal) > 0.7, np.sign(signal) * (0.7 + 0.27 * np.tanh((np.abs(signal) - 0.7) / 0.27)), signal)
    with wave.open(str(BASE / name), "wb") as fd:
        fd.setparams((1, 2, RATE, 0, "NONE", "not compressed"))
        fd.writeframes((signal * 32767).round().astype("<i2").tobytes())


def loops():
    # Every frequency is a multiple of 1/SECONDS, so the seam is continuous.
    t = np.arange(N) / RATE
    f = np.fft.rfftfreq(N, 1 / RATE)
    beat = 0.5 + 0.5 * np.sin(TAU * 6.5 * t + 0.6 * np.sin(TAU * t / 3))
    limp = 0.5 + 0.5 * np.sin(TAU * 3.25 * t + 0.8)
    pulse = 0.42 + 0.44 * beat ** 2 + 0.14 * limp
    hum = sum(a * np.sin(TAU * h * t + p + 0.25 * np.sin(TAU * t / 2 + p)) for h, a, p in [
        (49, 1.0, 0.0), (49.5, 0.6, 1.1), (98, 0.8, 0.4), (98.5, 0.5, 2.0), (147, 0.5, 1.3), (196.5, 0.30, 0.2), (294, 0.16, 2.2)])
    core = np.tanh(hum * pulse * 0.95)
    growl = np.sin(TAU * 98 * t + (1.2 + 1.6 * beat) * np.sin(TAU * 49 * t))
    core += 0.28 * growl * pulse
    core = np.fft.irfft(np.fft.rfft(core) * lowpass(f, 750, 2), N)
    save("cyber_core.wav", core, 0.25)

    flutter = 1 + 0.10 * np.sin(TAU * 13 * t) + 0.06 * np.sin(TAU * 6.5 * t + 1)
    blades = sum(a * np.sin(TAU * h * t + p + d * np.sin(TAU * v / SECONDS * t + p)) for h, a, p, d, v in [
        (233, 0.55, 0.3, 0.8, 3), (349.5, 0.40, 1.7, 0.9, 5), (466.5, 0.42, 4.1, 1.1, 4), (699, 0.26, 2.4, 1.3, 7),
        (932.5, 0.20, 1.0, 1.4, 5), (1398, 0.10, 0.2, 1.8, 8), (1866, 0.055, 2.9, 2.0, 9), (2797, 0.022, 0.9, 2.4, 11)])
    white = np.fft.rfft(rng.normal(size=N))
    whoosh = np.fft.irfft(white * (peak(f, 700, 3, 1.0) + peak(f, 1450, 4, 0.6)) * lowpass(f, 3600, 2), N)
    turbine = blades * flutter + 0.24 * whoosh / whoosh.std()
    save("cyber_turbine.wav", turbine, 0.22)

    white = np.fft.rfft(rng.normal(size=N))
    slow = np.fft.irfft(np.fft.rfft(rng.normal(size=N)) * np.exp(-(f / 9) ** 2), N)
    slow = 1 + 0.30 * slow / slow.std()
    roar = np.fft.irfft(white * (peak(f, 85, 0.9, 1.8) + peak(f, 230, 1.0, 1.0) + peak(f, 620, 1.2, 0.5)) * lowpass(f, 1900, 2) / (1 + (32 / np.maximum(f, 1e-6)) ** 4), N)
    thrust = np.tanh(roar / roar.std() * np.clip(slow, 0.2, 2) * 0.8)
    save("cyber_thrust.wav", thrust, 0.25)


def sweep(seconds, start, end, bend, gain, burst):
    """Turbines gliding between two speeds, air following them, an optional ignition thump."""
    n = int(RATE * seconds)
    t = np.arange(n) / RATE
    f = np.fft.rfftfreq(n, 1 / RATE)
    glide = start + (end - start) * (1 - np.exp(-t / bend)) / (1 - np.exp(-seconds / bend))
    phase = TAU * np.cumsum(glide) / RATE
    tone = sum(a * np.sin(phase * h + p) for h, a, p in [(0.25, 0.9, 0), (0.5, 0.8, 1), (1, 0.55, 2), (1.5, 0.30, 0.5), (2, 0.24, 3), (4, 0.07, 1)])
    air = np.fft.irfft(np.fft.rfft(rng.normal(size=n)) * (peak(f, 180, 0.8, 1.2) + peak(f, 800, 1.0, 0.7)) * lowpass(f, 2600, 2), n)
    sound = tone * gain(t / seconds) + 0.55 * air / air.std() * gain(t / seconds) ** 1.5
    if burst:
        boom = np.sin(TAU * 52 * t + 5.0 * (1 - np.exp(-t / 0.05))) * np.exp(-t / 0.17) * (1 - np.exp(-t / 0.003))
        crack = air / air.std() * np.exp(-t / 0.05)
        sound += burst * (2.4 * boom + 0.9 * crack)
    fade = np.minimum(1, t / 0.004) * np.minimum(1, (seconds - t) / 0.12)
    return np.tanh(sound * 0.7) * fade


if __name__ == "__main__":
    loops()
    save("cyber_start.wav", sweep(1.7, 70, 470, 0.7, lambda x: np.clip(x * 3, 0, 1) * (1 - x) ** 1.3, 0.8), 0.17)
    save("cyber_stop.wav", sweep(1.5, 460, 45, 0.45, lambda x: (1 - x) ** 1.6, 0.0), 0.15)
    save("cyber_relight.wav", sweep(1.0, 190, 640, 0.18, lambda x: (1 - x) ** 1.3, 1.5), 0.19)
