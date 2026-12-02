"""Original deterministic synthesized combat sounds, no external recordings."""
import math
import random
import struct
import wave
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]/'assets/audio'
RATE = 22050


def render(name, duration, seed):
    rng = random.Random(seed)
    values = []
    low = 0
    for i in range(round(duration*RATE)):
        t = i/RATE
        noise = rng.uniform(-1,1)
        low = .80*low+.20*noise
        attack = min(1,t/.0015)
        if name == 'revolver_fire':
            # Sharp ignition, short low-pressure body, decaying outdoor tail.
            value = (noise*.85*math.exp(-t*100)+low*1.8*math.exp(-t*17)
                     +.4*math.sin(2*math.pi*(92*t-65*t*t))*math.exp(-t*28))
        elif name == 'bullet_shatter':
            value = noise*.65*math.exp(-t*55)
            for f in (2640,3910,5820):
                value += .17*math.sin(2*math.pi*f*t)*math.exp(-t*32)
            for delay in (.018,.032,.049):
                if t >= delay: value += noise*.12*math.exp(-(t-delay)*160)
        elif name == 'bullet_reflect':
            value = noise*.32*math.exp(-t*100)
            for f in (1680,2780,4320):
                value += .21*math.sin(2*math.pi*(f*t-260*t*t))*math.exp(-t*14)
        else:
            f = {'blade_block':1120,'blade_clash':1420,'blade_bind':2240}[name]
            strength = .55 if name != 'blade_bind' else .28
            value = noise*strength*math.exp(-t*80)
            for multiple in (1,1.83,2.67):
                value += strength*.45*math.sin(2*math.pi*f*multiple*t)*math.exp(-t*(17 if name != 'blade_bind' else 40))
        values.append(value*attack*min(1,(duration-t)/.012))
    peak = max(abs(v) for v in values)
    gain = .78/peak
    with wave.open(str(ROOT/(name+'.wav')),'wb') as out:
        out.setparams((1,2,RATE,len(values),'NONE','not compressed'))
        out.writeframes(b''.join(struct.pack('<h',round(v*gain*32767)) for v in values))


def main():
    ROOT.mkdir(parents=True,exist_ok=True)
    for seed,(name,duration) in enumerate((('revolver_fire',.30),('bullet_shatter',.16),('bullet_reflect',.30),('blade_block',.22),('blade_clash',.25),('blade_bind',.12))):
        render(name,duration,284+seed)
    print('COMBAT_AUDIO_BAKED 6 original mono PCM effects')


if __name__ == '__main__': main()
