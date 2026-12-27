#!/usr/bin/env python3
"""Check exact changed cells, all alpha margins and cyclic derived frames."""
from PIL import Image, ImageChops
from pathlib import Path
import json
ROOT=Path(__file__).resolve().parent.parent/"Source"/"Resources"
original=Image.open(ROOT/"spritesheet.webp").convert("RGBA")
fixed=Image.open(ROOT/"atlas-fixed.png").convert("RGBA")
assert original.size==fixed.size==(1536,2288)
changed=[]
for row in range(11):
 for col in range(8):
  box=(col*192,row*208,(col+1)*192,(row+1)*208)
  if original.crop(box).tobytes()!=fixed.crop(box).tobytes():changed.append([row,col])
assert changed==[[1,0],[2,0],[2,4],[2,5],[2,7]],changed
def bbox(im):return im.getchannel("A").point(lambda p:255 if p>24 else 0).getbbox()
fixed_count=0
for row,n in enumerate([7,8,8,4,5,8,6,6,6,8,8]):
 for col in range(n):
  b=bbox(fixed.crop((col*192,row*208,(col+1)*192,(row+1)*208)))
  assert b and min(b[0],b[1],192-b[2],208-b[3])>=3
  fixed_count+=1
stats={}
for side in ("right","left"):
 im=Image.open(ROOT/f"crawl-{side}.png").convert("RGBA")
 assert im.size==(2048,1664)
 fs=[im.crop(((i%8)*256,(i//8)*208,(i%8+1)*256,(i//8+1)*208)) for i in range(64)]
 widths=[];margins=[];delta=[]
 for i,f in enumerate(fs):
  b=bbox(f);assert b
  widths.append(b[2]-b[0]);margins.append(min(b[0],b[1],256-b[2],208-b[3]))
  a=f.getchannel("A");z=fs[(i+1)%64].getchannel("A")
  diff=ImageChops.difference(a,z).histogram()
  delta.append(sum(x*n for x,n in enumerate(diff))/(256*208))
 assert min(margins)>=3 and max(widths)-min(widths)>=25
 # Last→first should be no bigger discontinuity than other consecutive changes.
 assert delta[-1]<=max(delta[:-1])+1e-5
 stats[side]={"min_alpha_margin_px":min(margins),"width_range_px":[min(widths),max(widths)],"max_consecutive_alpha_MAE_0_255":round(max(delta),4),"wrap_alpha_MAE":round(delta[-1],4)}
print(json.dumps({"changed_cells_zero_index":changed,"validated_source_cells":fixed_count,"crawl_frames":128,"gait":stats},ensure_ascii=False,indent=2))
