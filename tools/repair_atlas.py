#!/usr/bin/env python3
"""Deterministic repair/warp of user-provided Manqu atlas; no synthesized artwork.
Pillow required. Each crawl frame is an inverse warp of a single clean original
side-facing sprite. Head is translated rigidly; only the soft posterior deforms.
"""
from pathlib import Path
from collections import deque
import math
from PIL import Image
ROOT=Path(__file__).resolve().parent.parent/"Source"/"Resources"
SRC=Image.open(ROOT/"spritesheet.webp").convert("RGBA")
W,H=192,208
N=64
def cell(row,col):return SRC.crop((col*W,row*H,(col+1)*W,(row+1)*H))
def edge_runs(im,which):
    a=im.getchannel("A");b=a.point(lambda p:255 if p>24 else 0).getbbox()
    x=b[0] if which=="L" else b[2]-1
    runs=[]; n=0
    for y in range(H):
        if a.getpixel((x,y))>24:n+=1
        else:runs.append(n);n=0
    return max(runs+[n])
def components(im):
    a=im.getchannel("A");p=a.load()
    mask={(x,y) for y in range(H) for x in range(W) if p[x,y]>24};out=[]
    while mask:
        q=[mask.pop()]
        for x,y in q:
            for dx,dy in ((1,0),(-1,0),(0,1),(0,-1),(1,1),(-1,-1),(1,-1),(-1,1)):
                k=(x+dx,y+dy)
                if k in mask:mask.remove(k);q.append(k)
        if len(q)>20:out.append((len(q),(min(x for x,y in q),min(y for x,y in q),max(x for x,y in q)+1,max(y for x,y in q)+1)))
    return sorted(out,reverse=True)
fixed=SRC.copy()
def replace(r,c,im):fixed.paste(im,(c*W,r*H))
# Frames 1:0 and 2:0 face exactly the opposite of their row, so swap them.
replace(1,0,cell(2,0));replace(2,0,cell(1,0))
# Clear interior clipping boundaries in left-run frames 4 and 5.
# The opposite side's clean same-phase image is an exact existing asset, mirrored.
for i in (4,5):
    print(f"2:{i} left edge run {edge_runs(cell(2,i),'L')}px; replace with mirror 1:{i}")
    replace(2,i,cell(1,i).transpose(Image.Transpose.FLIP_LEFT_RIGHT))
# The 2:7 central sprite is intact; discard two detached pieces and undo the
# erroneous auto-fit that shrank the central sprite. No missing pixels invented.
frag=cell(2,7);cc=components(frag);print("2:7 components",cc)
assert len(cc)==3
b=cc[0][1];core=frag.crop((b[0]-2,b[1]-2,b[2]+2,b[3]+2))
scale=182/core.width
core=core.resize((182,round(core.height*scale)),Image.Resampling.LANCZOS)
out=Image.new("RGBA",(W,H));out.paste(core,((W-core.width)//2,(H-core.height)//2))
replace(2,7,out)
fixed.save(ROOT/"atlas-fixed.png",optimize=True)

def smooth(x):x=max(0,min(1,x));return x*x*(3-2*x)
def crawl_source(left):
    # Clean, long, unobstructed poses with original facial expression retained.
    im=cell(2 if left else 1,6)
    if left:im=im.transpose(Image.Transpose.FLIP_LEFT_RIGHT)
    bb=im.getchannel("A").point(lambda p:255 if p>12 else 0).getbbox()
    im=im.crop((bb[0]-2,bb[1]-2,bb[2]+2,bb[3]+2))
    # Scale once, not frame by frame: head stays the same size throughout the gait.
    im=im.resize((round(im.width*1.2),round(im.height*1.2)),Image.Resampling.LANCZOS)
    canvas=Image.new("RGBA",(256,208))
    canvas.paste(im,((256-im.width)//2,196-im.height))
    return canvas

def warp(im,u):
    # Longitudinal body shortening and mid-body arch. Internal x coordinate
    # mapping is monotone so no seams/overlaps/tearing. Head remains rigid.
    k=(1-math.cos(2*math.pi*u))/2
    c=32*k
    tail=18.;neck=111.
    def fx(x):
        q=(x-tail)/(neck-tail)
        q=max(0,min(1,q))
        # Nearly uniform compression over the soft body; ease into rigid head.
        # This avoids pinching the arch into a sharp corner.
        t=(q-.8)/.2
        stretch=q/0.9 if q<=.8 else 8/9+(2*t-t*t)/9
        return x+c*(1-stretch)-c/2
    def fy(x):
        q=(fx(x)-fx(tail))/(fx(neck)-fx(tail))
        bend=math.sin(math.pi*max(0,min(1,q)))**2
        # Broad rounded, slightly thickened arch; the ends remain grounded.
        return -(24*k*bend + 2.5*k*smooth((x-neck)/55)),1+0.14*k*bend
    # Piecewise affine mesh, one source pixel per slice; coordinates are
    # output-boundary aligned for continuous interpolation across slices.
    src_x=[]
    for dx in range(257):
        lo,hi=-64.,320.
        for _ in range(18):
            mid=(lo+hi)/2
            if fx(mid)<dx:lo=mid
            else:hi=mid
        src_x.append((lo+hi)/2)
    mesh=[]
    for x in range(256):
        a,b=src_x[x],src_x[x+1];(ya,sa),(yb,sb)=fy(a),fy(b)
        inv=lambda y,delta,scale:176+(y-176-delta)/scale
        mesh.append(((x,0,x+1,208),(a,inv(0,ya,sa),a,inv(208,ya,sa),b,inv(208,yb,sb),b,inv(0,yb,sb))))
    return im.transform((256,208),Image.Transform.MESH,mesh,Image.Resampling.BICUBIC)

for left in (False,True):
    source=crawl_source(left)
    sheet=Image.new("RGBA",(8*256,8*208))
    for i in range(N):
        frame=warp(source,i/N)
        if left:frame=frame.transpose(Image.Transpose.FLIP_LEFT_RIGHT)
        sheet.paste(frame,((i%8)*256,(i//8)*208))
    name="crawl-left.png" if left else "crawl-right.png"
    sheet.save(ROOT/name,optimize=True)
    print("generated",name,sheet.size)
