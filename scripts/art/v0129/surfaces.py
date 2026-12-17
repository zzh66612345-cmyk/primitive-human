"""Original tileable hide grain and flowing fibres, bright values tintable with vertex dyes."""
from pathlib import Path
import sys
from PIL import Image
import numpy as np
from scipy.ndimage import gaussian_filter, map_coordinates

out=Path(sys.argv[1])
r=np.random.default_rng(1289)
y,x=np.mgrid[:1024,:1024]
def field(h,w):
    m=gaussian_filter(r.normal(size=x.shape),(h,w),mode='wrap')
    return m/m.std()
def save(name,a):
    img=Image.fromarray(np.clip(a,0,255).astype('uint8')).convert('RGB')
    img.save(out/(name+'.jpg'), quality=92)
grain=field(1,1)
raw=195+field(50,48)*14+field(10,11)*10+field(3,3)*7+grain*14+field(0,0)*11
raw-=np.maximum(0,abs(grain)-1.35)*29
save('buckskin',raw)
bend=field(62,50)*7+field(17,20)*1.65
fibers=field(20,.64)*31+field(6,.45)*23+field(1,.3)*8+field(70,4)*14
save('coat',182+map_coordinates(fibers,[y,x+bend],mode='grid-wrap')+field(33,28)*14)
# Iris, limbus, pupil, and shadow from the upper lid.
y,x=np.mgrid[-1:1:512j,-1:1:512j]
r=np.hypot(x,y-.062)
t=np.arctan2(y-.062,x)
g=np.clip(.81+.60*y,.43,.92)
iris=np.array([105,72,44])*(.97+.19*np.sin(68*t+5*r)+.18*np.cos(91*t-21*r))[:,:,None]
eye=np.where((r<.392)[:,:,None],np.array([39,23,16]),np.array([182,164,151]))
eye=np.where((r<.334)[:,:,None],iris,eye)
eye=np.where((r<.162)[:,:,None],np.array([16,11,9]),eye)
Image.fromarray((eye*g[:,:,None]).astype('uint8')).save(out/'iris.jpg',quality=97)
