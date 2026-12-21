"""Original 48 kHz mono loops: four unequal exhaust arrivals per 720° cycle.
The reference loop contains eight whole engine cycles in one second.
Regenerate with python3 audio/generate_boxer.py; no external samples.
"""
from pathlib import Path
import math
import random
import struct
import wave

BASE = Path(__file__).parent
RATE = 48_000
TAU = math.tau
CYCLE = 1 / 8
# Four evenly fired cylinders at the ports. Unequal runner arrivals vary
# the tailpipe spacings and pulse strengths. Positions are in 720° cycles.
ARRIVALS = [(0.01, 1.00), (0.32, 0.65), (0.51, 0.97), (0.82, 0.68)]
rng = random.Random(452)
textures = [(n * 8, rng.uniform(-0.02, 0.02), rng.uniform(0, TAU)) for n in range(25, 82, 2)]


def synth(t):
    cycle = t % CYCLE
    body, edge = 0.0, 0.0
    for frac, amp in ARRIVALS:
        dt = (cycle - frac * CYCLE) % CYCLE
        a = min(1.0, dt * 810)
        body += amp * a * (
            0.30 * math.exp(-dt * 125) * math.sin(TAU * 39 * dt + 0.2)
            + 0.32 * math.exp(-dt * 146) * math.sin(TAU * 75 * dt)
            + 0.12 * math.exp(-dt * 195) * math.sin(TAU * 127 * dt + 0.3)
            + 0.055 * math.exp(-dt * 240) * math.sin(TAU * 202 * dt)
        )
        edge += amp * a * (
            0.19 * math.exp(-dt * 225) * math.sin(TAU * 140 * dt + 0.2)
            + 0.24 * math.exp(-dt * 350) * math.sin(TAU * 258 * dt)
            + 0.12 * math.exp(-dt * 410) * math.sin(TAU * 392 * dt + 0.3)
            + 0.06 * math.exp(-dt * 610) * math.sin(TAU * 580 * dt)
        )
    edge += sum(a * math.sin(TAU * k * t + p) for k, a, p in textures) * 0.33
    return body, edge


def write(name, signal, peak):
    mean = sum(signal) / len(signal)
    shaped = [math.tanh((s - mean) * 1.4) for s in signal]
    center = sum(shaped) / len(shaped)
    scale = peak / max(abs(s - center) for s in shaped)
    with wave.open(str(BASE / name), "wb") as fd:
        fd.setparams((1, 2, RATE, 0, "NONE", "not compressed"))
        fd.writeframes(struct.pack(f"<{RATE}h", *(int((s - center) * scale * 32767) for s in shaped)))


body, edge = zip(*(synth(i / RATE) for i in range(RATE)))
write("boxer_exhaust.wav", body, 0.88)
write("boxer_edge.wav", edge, 0.80)
