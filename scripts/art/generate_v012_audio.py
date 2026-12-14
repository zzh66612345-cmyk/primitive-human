"""Original synthesized music and nature ambience. No third-party audio inputs."""
from pathlib import Path
import math
import subprocess
import tempfile
import wave
import numpy as np

RATE=24000
ROOT=Path("assets/audio/v012")
ROOT.mkdir(parents=True,exist_ok=True)
rng=np.random.default_rng(128304)

def write(name,x):
    if x.ndim==1: x=np.column_stack([x,x])
    x=np.tanh(x).astype(np.float32)
    with tempfile.TemporaryDirectory() as tmp:
        src=Path(tmp)/"track.wav"
        with wave.open(str(src),"wb") as w:
            w.setnchannels(2); w.setsampwidth(2); w.setframerate(RATE)
            w.writeframes((np.clip(x,-1,1)*32760).astype("<i2").tobytes())
        subprocess.run(["ffmpeg","-hide_banner","-loglevel","error","-y","-i",str(src),"-c:a","libvorbis","-q:a","5",str(ROOT/(name+".ogg"))],check=True)
    print(name,round(len(x)/RATE,2),"seconds")

def synth(freq,dur,kind):
    t=np.arange(int(dur*RATE),dtype=np.float32)/RATE
    if kind=="flute":
        breath=rng.standard_normal(len(t)).astype(np.float32)
        wobble=0.0025*np.sin(2*np.pi*4.1*t)+0.0012*np.sin(2*np.pi*2.3*t)
        p=2*np.pi*freq*t+wobble*freq
        y=np.sin(p)+0.24*np.sin(2*p)+0.07*np.sin(3*p)+0.025*breath
        env=np.minimum(t/0.26,1)*np.minimum((dur-t)/0.45,1)
    elif kind=="drum":
        p=2*np.pi*(freq*t+16*(1-np.exp(-t*9))/9)
        y=np.sin(p)+0.28*np.sin(p*1.78)+0.12*rng.standard_normal(len(t))
        env=np.minimum(t/0.013,1)*np.exp(-t*4.0)
    else:
        p=2*np.pi*freq*t
        y=np.sin(p)+0.37*np.sin(2.01*p)+0.13*np.sin(3.02*p)+0.05*np.sin(4.04*p)
        env=np.minimum(t/0.035,1)*np.exp(-t*1.5)*np.minimum((dur-t)/0.20,1)
    return (y*env).astype(np.float32)

def add(dst,at,y,gain,pan=0.0):
    # Circular mixing preserves ringing notes across the loop seam.
    start=int(at*RATE)%len(dst)
    i=(start+np.arange(len(y)))%len(dst)
    dst[i,0]+=y*gain*math.sqrt((1-pan)/2)
    dst[i,1]+=y*gain*math.sqrt((1+pan)/2)

# A 4 minute original D-minor pentatonic work with open fifths,
# overlapping plucked strings, breathy flute and restrained frame drum.
length=240
music=np.zeros((RATE*length,2),dtype=np.float32)
beat=0.75
hz=lambda midi:440*2**((midi-69)/12)
roots=[50,50,46,48,50,53,46,48]
motifs=[[62,65,67,69,67,65],[62,60,57,60,62,65],[65,67,69,72,69,67],[60,62,65,67,65,62]]
for bar in range(80):
    at=bar*4*beat
    root=roots[(bar//2)%len(roots)]
    for j,note in enumerate([root,root+7,root+12,root+7]):
        add(music,at+j*beat+float(rng.uniform(-0.025,0.025)),synth(hz(note),2.4,"pluck"),0.085+0.012*(j==0),(-0.35 if j%2==0 else 0.35))
    if bar%2==0:
        add(music,at,synth(hz(root-12),5.8,"flute"),0.034,-0.12)
    if 6<=bar<72:
        for tick in ([0,2.5] if bar%4 else [0,1.5,3]):
            add(music,at+tick*beat,synth(58 if tick==0 else 82,1.1,"drum"),0.060 if tick==0 else 0.033,0.08)
    if bar%4 in (0,1) and bar>=2 and bar<76:
        phrase=motifs[(bar//8)%4]
        for j,note in enumerate(phrase[:3] if bar%4==0 else phrase[3:]):
            add(music,at+j*beat*1.25,synth(hz(note),1.2+0.22*(j==2),"flute"),0.070+0.008*np.sin(bar*0.4),0.22)
# Short stereo reflections, not long silent spaces.
dry=music.copy()
for delay,gain in [(0.17,0.13),(0.31,0.085),(0.53,0.045)]:
    music+=np.roll(dry[:,::-1],int(delay*RATE),axis=0)*gain
write("ancient_valley",music)
del music,dry

def soft_noise(seconds,cut):
    n=int(seconds*RATE)
    raw=rng.standard_normal(n).astype(np.float32)
    # Frequency-domain circular smoothing: seamless noise floor.
    spec=np.fft.rfft(raw)
    freq=np.fft.rfftfreq(n,1/RATE)
    spec*=1/np.sqrt(1+(freq/cut)**4)
    v=np.fft.irfft(spec,n)
    return (v/(np.std(v)+1e-9)).astype(np.float32)

seconds=32
t=np.arange(RATE*seconds,dtype=np.float32)/RATE
wind=soft_noise(seconds,220)*(0.042+0.013*np.sin(2*np.pi*t/8))
brook=soft_noise(seconds,1250)*(0.024+0.006*np.sin(2*np.pi*t/4))
rain=soft_noise(seconds,2200)*0.065+soft_noise(seconds,320)*0.024
write("wind",wind)
write("brook",brook)
write("rain",rain)
def chirp(freq,seconds,kind):
    tt=np.arange(int(seconds*RATE),dtype=np.float32)/RATE
    env=np.sin(np.pi*tt/seconds)**2
    if kind=="bird":
        phase=2*np.pi*(freq*tt+240*tt*tt)
        return np.sin(phase)*env*(0.75+0.25*np.sin(2*np.pi*8*tt))
    phase=2*np.pi*freq*tt+6*np.sin(2*np.pi*3*tt)
    return (np.sin(phase)+0.31*np.sin(2*phase))*env
for kind,hz0 in [("bird",1550),("cow",94),("sheep",215),("pig",132),("wolf",410),("dog",300),("rabbit",710)]:
    y=np.zeros((int(RATE*2.2),2),dtype=np.float32)
    for j in range(3 if kind in ("bird","dog") else 1):
        add(y,0.12+j*0.55,chirp(hz0+j*80,0.36 if kind in ("bird","dog") else 1.3,kind),0.12,0.0)
    write(kind,y)
