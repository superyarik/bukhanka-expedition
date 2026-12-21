"""Generate a quiet, dull 16-second tire texture, not a rising hiss.

Process circular noise using a warm-up from the end of the same block.
No envelopes or crossfades at the seam; no speed-based resampling in Godot.
Only standard Python is needed.
"""
from pathlib import Path
import math
import random
import struct
import wave

RATE = 24_000
COUNT = RATE * 16


def lowpass(block, hz):
    mix = -math.expm1(-math.tau * hz / RATE)
    state = 0.0
    for sample in block[-4096:]:
        state += mix * (sample - state)
    result = []
    for sample in block:
        state += mix * (sample - state)
        result.append(state)
    return result


def generate():
    rng = random.Random(75824)
    raw = [rng.uniform(-1, 1) for _ in range(COUNT)]
    dull = lowpass(lowpass(raw, 410), 560)
    thuds = lowpass(dull, 98)
    dc = lowpass(thuds, 37)
    samples = [0.67 * a + 0.33 * b - c for a, b, c in zip(dull, thuds, dc)]
    peak = max(abs(s) for s in samples)
    pcm = struct.pack(f"<{COUNT}h", *(int(s / peak * 24500) for s in samples))
    save = Path(__file__).with_name("tire_texture.wav")
    with wave.open(str(save), "wb") as fd:
        fd.setparams((1, 2, RATE, 0, "NONE", "not compressed"))
        fd.writeframes(pcm)


if __name__ == "__main__":
    generate()
