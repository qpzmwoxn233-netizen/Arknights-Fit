"""Rebuild original procedural kill cues and action foley; Python stdlib only."""
from pathlib import Path
from array import array
from math import exp, pi, sin
import random
import sys
import wave

ROOT = Path(__file__).resolve().parents[1] / 'godot' / 'Assets' / 'Presentation'
# key: timbre, melody (MIDI), rhythm
ROSTER = {
 'melan': ('steel',(62,69,74),(.0,.17,.29)),
 'kroos': ('wood',(67,72,76,81),(.0,.11,.25,.39)),
 'fang': ('brass',(57,64,69,76),(.0,.19,.28,.47)),
 'hibisc': ('glass',(74,71,76),(.0,.22,.43)),
 'rope': ('wire',(65,68,60,72),(.0,.09,.29,.40)),
 'glaze': ('snap',(52,64,71),(.0,.27,.39)),
 'greyy': ('arc',(64,67,78,79),(.0,.12,.29,.45)),
 'snakek': ('rubber',(60,65,65,72),(.0,.14,.31,.50)),
 'chen': ('reed',(62,65,70,74,81),(.0,.08,.19,.31,.48)),
 'kaleido': ('crystal',(63,70,75,82),(.0,.19,.33,.53)),
 'folivo': ('shutter',(72,76,69,77),(.0,.15,.36,.57)),
 'makiri': ('paper',(65,60,73,77),(.0,.15,.30,.44)),
 'camera': ('servo',(76,81,79),(.0,.11,.29)),
 'yanyou': ('ember',(60,64,67,76),(.0,.19,.32,.50)),
 'platinum': ('bow',(77,81,86,89),(.0,.09,.32,.45)),
 'wayfarer': ('sonar',(58,65,70,77),(.0,.20,.34,.55)),
 'istina': ('paper',(71,66,74,78),(.0,.10,.25,.43)),
 'fengxu': ('reed',(69,76,81),(.0,.19,.39)),
 'yunji': ('wire',(64,71,78,83),(.0,.12,.24,.39)),
}
FX = ['occupy', 'move', 'task_complete', 'tactic', 'command', 'kill']

RATE=24000

def sample_voice(f,t,material,noise):
    x=2*pi*f*t
    if material=='steel': return .65*sin(x)+.22*exp(-13*t)*sin(2.76*x)+.12*sin(4.12*x)*exp(-21*t)
    if material=='wood': return .65*sin(x)+.3*sin(2*x)*exp(-18*t)+.13*sin(3.02*x)*exp(-20*t)
    if material=='brass': return .57*sin(x+.09*sin(2*pi*5*t))+.20*sin(2*x)+.12*sin(3*x)+.06*sin(4*x)
    if material=='glass': return .5*sin(x)+.21*sin(2.0*x)+.17*exp(-6*t)*sin(3.58*x)
    if material=='wire': return .65*sin(x+.28*sin(2*pi*12*t))+.24*exp(-20*t)*sin(2*x)+.13*noise*exp(-28*t)
    if material=='snap': return .68*sin(x)+.28*sin(1.5*x)*exp(-11*t)+.2*noise*exp(-33*t)
    if material=='arc': return .57*sin(x+.4*sin(2*pi*74*t))+.19*sin(2*x)+.1*noise*sin(2*pi*85*t)
    if material=='rubber': return .67*sin(x+2*exp(-23*t))+.2*exp(-13*t)*sin(1.55*x)
    if material=='reed': return .57*sin(x)+.21*sin(2*x+.1)+.12*sin(3*x)+.08*sin(5*x)*exp(-14*t)
    if material=='crystal': return .56*sin(x)+.21*sin(x*2.03)+.17*sin(x*4.06)*exp(-12*t)
    if material=='shutter': return .62*sin(x)+.2*sin(x*2)+.18*noise*exp(-53*t)
    if material=='paper': return .65*sin(x)+.14*sin(x*3)+.22*noise*exp(-22*t)
    if material=='bow': return .64*sin(x)+.18*sin(2.99*x)*exp(-22*t)+.15*noise*exp(-52*t)
    if material=='sonar': return .65*sin(x+.23*sin(2*pi*8*t))+.16*exp(-4*t)*sin(x*2.01)+.1*exp(-10*t)*sin(x*.5)
    if material=='servo': return .53*sin(x+.25*sin(x*.25))+.19*sin(2*x)+.13*sin(3*x)
    return .56*sin(x)+.16*sin(2.032*x)+.23*noise*exp(-9*t)

# Per-action rhythmic structures vary by instrument; Foley layers are separate from the melody.
PATTERNS = {
 'occupy':((0,.057,.127),(.054,.045,.115),(.49,.63,1.0), .24),
 'move':((0,.054,.106),(.06,.08,.079),(1.04,.76,.50), .21),
 'task_complete':((0,.099,.183,.248),(.12,.11,.17,.23),(.70,.91,1.12,1.47),.51),
 'tactic':((0,.039,.091,.184),(.23,.12,.14,.26),(.42,.68,.93,1.29),.47),
 'command':((0,.132,.239),(.105,.115,.34),(.67,.89,1.34),.61),
}

def sound(path,key,slot,idx,data):
    noise=random.Random(f'roster-fx:{key}:{slot}')
    mat,notes,times=data
    layers=[]
    def note(start,dur,midi,gain):
        layers.append((start,dur,440*2**((midi-69)/12),gain))
    if slot=='kill':
        duration=.83 if key!='neutral' else .34
        for i,(pitch,when) in enumerate(zip(notes,times)):
            note(when, min(duration-when-.025,.35 if i==len(notes)-1 else .21),pitch,.92 if i==len(notes)-1 else .78)
        if key!='neutral': note(times[-1],min(.24,duration-times[-1]-.025),notes[-1]-12,.25)
    else:
        times,lengths,ratios,duration=PATTERNS[slot]
        for i,(when,length,ratio) in enumerate(zip(times,lengths,ratios)):
            variation=(idx%4-1.5)*.010*i
            note(max(0,when+variation),length,notes[i%len(notes)]-12+12*__import__('math').log2(ratio),(.85,.66,.72,.52)[i])
        if slot=='command': note(.016,.23,notes[0]-22,.32)
    out=[]; slow=0
    for i in range(int(RATE*duration)):
        t=i/RATE
        n=noise.uniform(-1,1); slow=slow*.85+n*.15
        value=0
        for start,dur,f,gain in layers:
            q=t-start
            if not 0<=q<dur: continue
            e=min(1,q/.007)*(1-q/dur)**1.45
            fs=f
            if slot=='move': fs=f*(.77+.17*exp(-22*q))
            if slot=='tactic': fs=f*(.77+.28*(1-exp(-19*q)))
            value+=sample_voice(fs,q,mat,n)*e*gain
        if slot=='occupy': value+=(n-slow)*.17*exp(-45*t)+.20*sin(2*pi*113*t)*exp(-24*t)
        if slot=='move': value+=slow*.81*sin(pi*min(1,t/duration))**2*(.73+.13*sin(2*pi*(13+idx%5)*t))
        if slot=='tactic': value+=(n-slow)*.18*sin(pi*min(1,t/.32))**2*(.5+.5*sin(2*pi*(23+idx)*t))
        if slot=='command': value+=.16*sin(2*pi*(92-23*t)*t)*exp(-19*t)
        value*=min(1.0,t/.005,(duration-t)/.034)
        out.append(value)
    peak=max(abs(s) for s in out) or 1
    pcm=array('h',(int(x/peak*(12500 if slot=='kill' else 11000)) for x in out))
    if sys.byteorder!='little': pcm.byteswap()
    with wave.open(str(path),'wb') as w:
        w.setparams((1,2,RATE,0,'NONE','not compressed')); w.writeframes(pcm.tobytes())

def main():
    (ROOT/'Foley').mkdir(exist_ok=True)
    for i,(key,data) in enumerate(ROSTER.items()):
        for slot in FX:
            if key == 'wayfarer' and slot == 'command': continue
            sound(ROOT/'Foley'/f'{key}_{slot}.wav',key,slot,i,data)
    sound(ROOT/'Foley'/'neutral_kill.wav','neutral','kill',0,('wood',(48,43),(.0,.12)))

if __name__=='__main__': main()
