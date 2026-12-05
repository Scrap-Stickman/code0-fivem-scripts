import os
os.makedirs('dds', exist_ok=True)
from PIL import Image
import struct, io, math
S=512; LEVELS=8
# Match cyberpunk mole_004: opaque mid-gray BG + near-black RGB dot (GTA overlays blend RGB, not alpha).
BG=(132,130,132)
DOT=(8,8,8)  # near-black solid beauty mark (was brown 42,28,24)
SLOTS={  # slot: (u, v, radius_px, label) — placements unchanged
 0:(0.415,0.485,3.0,'beauty mark above mouth corner (L)'),
 1:(0.585,0.485,3.0,'beauty mark above mouth corner (R)'),
 2:(0.585,0.556,2.9,'below mouth corner (R)'),
 3:(0.415,0.556,2.9,'below mouth corner (L)'),
 5:(0.330,0.470,3.4,'cheek (L)'),
 6:(0.670,0.470,3.4,'cheek (R)'),
 7:(0.375,0.435,2.8,'under eye (L)'),
 8:(0.625,0.435,2.8,'under eye (R)'),
 9:(0.535,0.600,3.0,'chin, off-centre'),
}
def level_img(u,v,r,size,kind):
    sc=size/S
    cx,cy,rr=u*size,v*size,r*sc
    if kind=='d':
        im=Image.new('RGBA',(size,size),BG+(255,))
    else:
        im=Image.new('RGB',(size,size),(127,127,255))
    if kind=='d' and size>=8:
        px=im.load(); soft=max(1.2*sc,0.6)
        x0,x1=int(cx-rr-soft-2),int(cx+rr+soft+2); y0,y1=int(cy-rr-soft-2),int(cy+rr+soft+2)
        for y in range(max(0,y0),min(size,y1+1)):
            for x in range(max(0,x0),min(size,x1+1)):
                cov=0
                for sy in range(4):
                    for sx in range(4):
                        d=math.hypot(x+(sx+.5)/4-cx,y+(sy+.5)/4-cy)
                        cov+= 1 if d<=rr else max(0,1-(d-rr)/soft)
                cov/=16
                if cov<=0: continue
                # solid near-black core; soft edge blends only toward BG (no brown)
                col=tuple(int(DOT[i]*cov + BG[i]*(1-cov)) for i in range(3))
                px[x,y]=col+(255,)
    return im
def dds_with_mips(imgs,fmt):
    blobs=[]
    for im in imgs:
        b=io.BytesIO(); im.save(b,format='DDS',pixel_format=fmt); blobs.append(b.getvalue())
    hdr=bytearray(blobs[0][:128])
    flags=struct.unpack_from('<I',hdr,8)[0]|0x20000
    struct.pack_into('<I',hdr,8,flags)
    struct.pack_into('<I',hdr,28,len(imgs))
    caps=struct.unpack_from('<I',hdr,108)[0]|0x8|0x400000|0x1000
    struct.pack_into('<I',hdr,108,caps)
    return bytes(hdr)+b''.join(x[128:] for x in blobs)
for slot,(u,v,r,label) in SLOTS.items():
    name=f'mp_fm_faov_mole_{slot:03d}'
    sizes=[S>>i for i in range(LEVELS)]
    base=level_img(u,v,r,S,'d')
    d=[base]+[base.resize((s,s),Image.LANCZOS) for s in sizes[1:]]
    n=[Image.new('RGB',(s,s),(127,127,255)) for s in sizes]
    open(f'dds/{name}.dds','wb').write(dds_with_mips(d,'DXT5'))
    open(f'dds/{name}_n.dds','wb').write(dds_with_mips(n,'DXT1'))
    print(name, label, 'dot', DOT)
