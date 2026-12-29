"""Build display sheets from the unchanged high-resolution GIFs (Pillow, NumPy, OpenCV).

Usage: python fit_stickers.py OUTPUT_DIRECTORY
Frame timings are read from the GIFs. Geometry is calibrated once per drawing,
never fitted to a changing frame bounding box.
"""
import json
import math
import sys
from pathlib import Path

import cv2
import numpy as np
from PIL import Image

SOURCE = Path(__file__).resolve().parents[1] / "stickers"
FLOOR = 201
# Standing rig: cheek to cheek 131, torso at mid-chest 73, chin to floor 41.
# Native GIF landmarks: skull width, cheek midpoint X, trunk midpoint X,
# torso width, chin-to-sole length, sole Y. Hats, sleeves, tails, friends excluded.
UP = {"look": (153, 82, 76, 61, 55, 261),
      "back": (165, 117, 129, 68, 49, 239),
      "atlas": (130, 155, 158, 70, 50, 190)}
# Curled rig: skull width in its own plane ~128, exposed haunch ~65 by 72.
# Skull diameter, head centre X, shoulder X, shoulder-to-rump, rump thickness.
LOW = {"nap": (146, 112, 178, 68, 79), "flop": (148, 112, 177, 79, 76)}
SHORT = ("nap", "flop", "roll")
DENSITY = 4/3

def remap(rgba, u, v):
    return cv2.remap(rgba, u.astype("f"), v.astype("f"), cv2.INTER_CUBIC,
                     borderMode=cv2.BORDER_CONSTANT)

def place(key, rgba, x, y, feet):
    if key in UP:
        skull, head_x, torso_x, torso_w, torso_h, sole = UP[key]
        k, by, bx = 131/skull, 41/torso_h, 73/torso_w
        jaw = sole-torso_h
        v = np.where(y < FLOOR-41, jaw+(y-FLOOR+41)/k, sole+(y-FLOOR)/by)
        if key == "look":
            # Only the speech bubble reaches above source row 52. Keep its top in bounds.
            stop = FLOOR-41+(52-jaw)*k
            v = np.where(y<stop, (y-3)*52/(stop-3), v)
        t=np.clip((v-jaw)/16,0,1); t=t*t*(3-2*t)
        centre=(1-t)*(120+(torso_x-head_x)*k)+t*125
        sx=k+(bx-k)*t; dist=x-centre; half=torso_w/2
        # Keep the body's own width at the rib cage. Outside it, do not stretch the tail or props.
        u=torso_x+np.sign(dist)*(np.minimum(abs(dist)/sx,half)+np.maximum(0,abs(dist)-half*sx)/k)
        if key!="atlas":return remap(rgba,u,v)
        # The map meets the boot shadow in the source. Separate it along the ground seam
        # and lay it in the foreground, instead of grounding the cat by the map's bottom.
        sy,sx=np.indices(rgba.shape[:2]);cut=np.interp(sx,[0,108,121,135,246],[173,181,189,192,194])
        cat=rgba.copy();cat[sy>cut]=0;prop=rgba.copy();prop[sy<=cut]=0
        front=remap(cat,u,v);paper=remap(prop,(x-16)/.49,202+(y-198)/.49)
        return np.uint8(np.clip(front.astype("f")+paper*(1-front[:,:,3:4].astype("f")/255),0,255))
    if key in LOW:
        skull,cx,shoulder,rump_len,rump_h=LOW[key]
        k=128/skull; sx=65/rump_len; sy=72/rump_h; joint=113+(shoulder-cx)*k
        u=np.where(x<joint,cx+(x-113)/k,shoulder+(x-joint)/sx)
        t=np.clip((u-shoulder)/19,0,1);t=t*t*(3-2*t)
        v=feet+(y-FLOOR)/(k+(sy-k)*t)
    else:
        # When rolling, the two paws and skull overlap. One rigid scale also
        # maps the folded belly's measured 82 px to 72, without pulling the paws apart.
        k=128/146;u=145+(x-130)/k;v=feet+(y-FLOOR)/k
    return remap(rgba,u,v)

def build(key, dst):
    g=Image.open(SOURCE/(key+".gif"));frames=[];soles=[];ends=[];clock=0
    for i in range(g.n_frames):
        g.seek(i);v=np.array(g.convert("RGBA"));v[v[:,:,3]==0]=0;frames.append(v)
        if key in SHORT:
            dark=(v[:,:,3]>128)&(v[:,:,:3].max(2)<145)
            bottom=np.where(dark,np.arange(v.shape[0])[:,None],-1).max(0)
            soles.append(float(np.percentile(bottom[bottom>=0],97)))
        else:soles.append(UP[key][-1])
        clock+=g.info["duration"];ends.append(clock)
    # Only a translation is allowed for rolling ground contact. Subtle pose changes remain.
    soles=np.asarray(soles);soles=.25*np.roll(soles,1)+.5*soles+.25*np.roll(soles,-1)
    w,h=round(290*DENSITY),round(236*DENSITY)
    yy,xx=np.indices((h,w),dtype="f");x=(xx+.5)/DENSITY;y=(yy+.5)/DENSITY
    mapped=[];bounds=[]
    for rgba,sole in zip(frames,soles):
        v=place(key,rgba,x,y,sole);a=v[:,:,3].astype("f")
        # Remapped RGB is premultiplied. Restore straight alpha for PNG compositing.
        v[:,:,:3]=np.uint8(np.clip(np.rint(v[:,:,:3]*255./np.maximum(1,a[:,:,None])),0,255))
        f=Image.fromarray(v);bounds.append(f.getbbox());mapped.append(f)
    box=tuple(fn(b[i] for b in bounds) for i,fn in enumerate((min,min,max,max)))
    tw,th=box[2]-box[0],box[3]-box[1];cols=math.ceil(math.sqrt(len(frames)*th/tw))
    sheet=Image.new("RGBA",(tw*cols,th*math.ceil(len(frames)/cols)))
    assert max(sheet.size)<=4096, (key,sheet.size)
    for i,f in enumerate(mapped):sheet.paste(f.crop(box),(i%cols*tw,i//cols*th))
    sheet.save(dst/(key+".png"),compress_level=6)
    print(key,len(frames),"frames; stage bounds",tuple(round(n/DENSITY,1) for n in box),flush=True)
    return dict(w=tw,h=th,cols=cols,ends=ends,x=box[0]/DENSITY,y=box[1]/DENSITY,scale=1/DENSITY)

if __name__=="__main__":
    dst=Path(sys.argv[1]);dst.mkdir(parents=True,exist_ok=True)
    cv2.setNumThreads(2)
    table={k:build(k,dst) for k in ("nap","flop","back","roll","look","atlas")}
    (dst/"clips.js").write_text("const stickerClips="+json.dumps(table,separators=(",",":"))+";\n")
