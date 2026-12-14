#!/usr/bin/env python3
"""Deterministic tileable isotropic value noise. No directional harmonic stripes."""
import math
import pathlib
import random
import sys
from PIL import Image

size=512
def channel(seed):
    layers=[]
    for frequency, weight in [(4,.38),(9,.27),(21,.16),(47,.10),(95,.045)]:
        rng=random.Random(seed+frequency*917)
        layers.append((frequency,weight,[rng.random() for _ in range(frequency*frequency)]))
    def sample(x,y):
        total=.5
        for f,w,grid in layers:
            sx=x*f/size; sy=y*f/size
            ix=int(sx); iy=int(sy)
            a=sx-ix; b=sy-iy
            a=a*a*(3-2*a); b=b*b*(3-2*b)
            def at(i,j):return grid[(j%f)*f+(i%f)]
            top=at(ix,iy)*(1-a)+at(ix+1,iy)*a
            bottom=at(ix,iy+1)*(1-a)+at(ix+1,iy+1)*a
            total+=w*(top*(1-b)+bottom*b-.5)
        return max(0,min(255,round(total*255)))
    return [sample(x,y) for y in range(size) for x in range(size)]
r=channel(111); g=channel(191)
img=Image.new("RGB",(size,size))
img.putdata(list(zip(r,g,[0]*(size*size))))
out=pathlib.Path(sys.argv[1]); out.parent.mkdir(parents=True,exist_ok=True)
img.save(out)
print("ISOTROPIC_GROUND_VARIATION",out)
