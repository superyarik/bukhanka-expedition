"""Generate the seamless fictional turbine loop used by Cyberbukhanka."""
from math import sin, tau
import random
import struct
import wave
from pathlib import Path

sample_rate = 48000
rng = random.Random(231)
# Integer frequencies over one second keep the loop seam continuous.
air = [(f, 0.045 / ((f - 215) / 105 + 1), rng.uniform(0, tau))
       for f in rng.sample(range(216, 3100), 43)]
tone = [(64, .29, .2), (131, .13, 1.2), (233, .14, .3),
        (347, .10, 4.1), (579, .06, 2.4), (811, .024, 1.0)]
out = bytearray()
for n in range(sample_rate):
    t = n / sample_rate
    modulation = .94 + .045 * sin(tau * 17 * t) + .015 * sin(tau * 31 * t)
    value = sum(a * sin(tau * f * t + p) for f, a, p in tone) * modulation
    value += sum(a * sin(tau * f * t + p) for f, a, p in air)
    out.extend(struct.pack("<h", round(value * 27000)))
with wave.open(str(Path(__file__).with_name("cyber_flight.wav")), "wb") as wav:
    wav.setparams((1, 2, sample_rate, 0, "NONE", "not compressed"))
    wav.writeframes(out)
