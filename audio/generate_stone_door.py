"""Stone door of the lost temple: a heavy slab grinds along its groove and stops with a thud.

No numpy and no external samples. Regenerate: python3 audio/generate_stone_door.py
stone_door - 2.5 s of grinding (stick-slip of stone on stone over a low rumble), then the stop
"""
from pathlib import Path
import math
import random
import struct
import wave

BASE = Path(__file__).parent
RATE = 32000
GRIND = 2.5      # seconds the slab moves; the game moves the door for the same time
TAIL = 0.9       # the thud and the dust after it
rng = random.Random(4172)


def one_pole(signal, cut):
    """Low-pass filter, 6 dB per octave."""
    k = 1.0 - math.exp(-2.0 * math.pi * cut / RATE)
    y = 0.0
    out = []
    for x in signal:
        y += k * (x - y)
        out.append(y)
    return out


def band(signal, low, high):
    lowered = one_pole(signal, high)
    floor = one_pole(lowered, low)
    return [a - b for a, b in zip(lowered, floor)]


def smooth_steps(count, rate_hz, low, high):
    """A random level that changes `rate_hz` times a second and glides between the values."""
    out = []
    step = max(1, int(RATE / rate_hz))
    a = rng.uniform(low, high)
    b = rng.uniform(low, high)
    for i in range(count):
        t = (i % step) / step
        if i % step == 0:
            a, b = b, rng.uniform(low, high)
        out.append(a + (b - a) * (t * t * (3.0 - 2.0 * t)))
    return out


def main():
    n_grind = int(RATE * GRIND)
    n = n_grind + int(RATE * TAIL)
    white = [rng.uniform(-1.0, 1.0) for _ in range(n)]
    rumble = band(white, 28.0, 95.0)
    body = band(white, 140.0, 520.0)
    grit = band(white, 900.0, 3200.0)
    slip = smooth_steps(n, 23.0, 0.15, 1.0)   # the slab catches and lets go
    drag = smooth_steps(n, 3.1, 0.55, 1.0)    # slower changes of the load
    out = [0.0] * n
    for i in range(n_grind):
        t = i / RATE
        start = min(1.0, t / 0.12)
        end = min(1.0, (GRIND - t) / 0.06)
        gain = start * end * drag[i]
        groan = math.sin(2.0 * math.pi * (47.0 + 5.0 * math.sin(t * 2.3)) * t)
        out[i] = gain * (5.2 * rumble[i] + 2.6 * body[i] * slip[i] + 1.15 * grit[i] * slip[i] ** 2 + 0.16 * groan)
    for i in range(n_grind - int(0.02 * RATE), n):
        t = (i - n_grind) / RATE
        if t < 0.0:
            continue
        knock = math.sin(2.0 * math.pi * (38.0 + 44.0 * math.exp(-t * 16.0)) * t) * math.exp(-t * 7.5)
        crack = body[i] * 5.0 * math.exp(-t * 24.0)
        dust = grit[i] * 0.55 * math.exp(-t * 5.0) * min(1.0, t / 0.03)
        out[i] += 0.95 * knock + crack + dust
    top = max(abs(x) for x in out)
    frames = b"".join(struct.pack("<h", int(max(-1.0, min(1.0, x / top * 0.89)) * 32767)) for x in out)
    with wave.open(str(BASE / "stone_door.wav"), "wb") as f:
        f.setnchannels(1)
        f.setsampwidth(2)
        f.setframerate(RATE)
        f.writeframes(frames)


if __name__ == "__main__":
    main()
