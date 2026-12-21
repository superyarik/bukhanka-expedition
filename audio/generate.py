"""Generate original loopable mono legacy engine and UI audio. No external samples."""
import math, wave, struct
from pathlib import Path
base=Path(__file__).parent
n=24000
def write(name, samples):
    with wave.open(str(base/name),'wb') as f:
        f.setparams((1,2,n,0,'NONE','not compressed'))
        f.writeframes(b''.join(struct.pack('<h',int(max(-.99,min(.99,x))*32767)) for x in samples))
# Periodic integer harmonics and rotating mechanical envelope, 30 Hz combustion pulses.
write('motor.wav',[(sum(a*math.sin(2*math.pi*k*i/n+p) for k,a,p in [(30,.32,.5),(60,.20,1.3),(90,.13,.1),(120,.074,2.1),(150,.041,1.0),(210,.028,2.3),(270,.023,1.0),(435,.009,1.3),(15,.09,0),(46,.02,3)]) * (.86+.11*math.sin(2*math.pi*15*i/n))) for i in range(n)])
for name, freqs in [('gate.wav',[440,660]),('finish.wav',[392,494,587,784])]:
    sound=[]
    for j,k in enumerate(freqs):
        for i in range(n//7):
            t=i/n
            env=min(t*90,1)*math.exp(-t*14)*min(1,(n//7-1-i)/250)
            sound.append(env*(.24*math.sin(2*math.pi*k*t)+.06*math.sin(4*math.pi*k*t)))
    write(name,sound)
