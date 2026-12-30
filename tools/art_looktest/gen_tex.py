# Generates small hand-painted-style textures (nearest-filtered in engine) for the look test.
import numpy as np, random
from PIL import Image, ImageDraw, ImageFilter, ImageFont
import os
OUT=os.path.join(os.path.dirname(os.path.abspath(__file__)),"tex")+"/"
rng=np.random.default_rng(7); random.seed(7)

def noise(w,h,scale,amp):
    small=rng.random((max(1,h//scale),max(1,w//scale)))
    im=Image.fromarray((small*255).astype(np.uint8)).resize((w,h),Image.BILINEAR)
    return (np.asarray(im).astype(np.int16)-128)*amp/128

def clamp(a): return np.clip(a,0,255).astype(np.uint8)

def facade(name, wall, shutter, floors=4, bays=4, shop=True, seed=0):
    r=np.random.default_rng(seed)
    W=bays*32; H=floors*32
    base=np.zeros((H,W,3),np.int16); base[:]=wall
    # mottled paint, large + small
    m=noise(W,H,8,22)+noise(W,H,2,8)
    for c in range(3): base[:,:,c]+=m.astype(np.int16)
    im=Image.fromarray(clamp(base)); d=ImageDraw.Draw(im)
    em=Image.new('RGB',(W,H),(0,0,0)); de=ImageDraw.Draw(em)
    dark=tuple(int(c*0.45) for c in wall)
    for f in range(floors):
        y0=H-(f+1)*32
        # floor band / slab line
        d.rectangle([0,y0+29,W,y0+31],fill=tuple(int(c*0.7) for c in wall))
        if f==0 and shop:
            for b in range(bays):
                x=b*32
                if r.random()<0.6:  # rolling shutter
                    d.rectangle([x+2,y0+10,x+29,y0+31],fill=(118,112,104))
                    for yy in range(y0+11,y0+31,2): d.line([x+2,yy,x+29,yy],fill=(92,88,82))
                else:  # open shop, dark interior with goods
                    d.rectangle([x+2,y0+10,x+29,y0+31],fill=(40,30,24))
                    de.rectangle([x+2,y0+10,x+29,y0+31],fill=(230,190,120))
                    for k in range(6):
                        cx=x+4+r.integers(0,22); cy=y0+14+r.integers(0,14)
                        d.rectangle([cx,cy,cx+3,cy+2],fill=tuple(int(v) for v in r.integers(80,220,3)))
            continue
        for b in range(bays):
            x=b*32
            kind=r.integers(0,3)
            # window frame
            d.rectangle([x+8,y0+6,x+23,y0+24],fill=dark)
            if kind==0:   # wooden louvred shutters
                d.rectangle([x+9,y0+7,x+15,y0+23],fill=shutter); d.rectangle([x+16,y0+7,x+22,y0+23],fill=shutter)
                for yy in range(y0+8,y0+23,2): d.line([x+9,yy,x+22,yy],fill=tuple(int(c*0.7) for c in shutter))
            elif kind==1: # grille over dark glass
                d.rectangle([x+9,y0+7,x+22,y0+23],fill=(34,30,34))
                for xx in range(x+9,x+23,3): d.line([xx,y0+7,xx,y0+23],fill=(20,20,20))
                d.line([x+9,y0+15,x+22,y0+15],fill=(20,20,20))
            else:         # open window warm interior, curtain
                d.rectangle([x+9,y0+7,x+22,y0+23],fill=(60,40,30))
                d.rectangle([x+9,y0+7,x+14,y0+23],fill=tuple(int(v) for v in r.integers(90,200,3)))
            if r.random()<0.45:
                warmc=[(255,160,60),(255,190,90),(170,210,255)][r.integers(0,3) if r.random()<0.3 else 0]
                de.rectangle([x+9,y0+7,x+22,y0+23],fill=warmc)
                if kind==1:
                    for xx in range(x+9,x+23,3): de.line([xx,y0+7,xx,y0+23],fill=(0,0,0))
            # sill
            d.rectangle([x+6,y0+24,x+25,y0+25],fill=tuple(min(255,int(c*1.1)) for c in wall))
    a=np.asarray(im).astype(np.int16)
    # water stains: streaks running down from sills and the parapet
    stain=np.zeros((H,W),np.float32)
    for f in range(floors):
        for b in range(bays):
            if r.random()<0.55:
                x=b*32+6+r.integers(-2,3); y=H-(f+1)*32+25; L=r.integers(8,40); w=r.integers(8,22)
                for yy in range(y,min(H,y+L)):
                    k=(1-(yy-y)/L)
                    stain[yy,x:x+w]=np.maximum(stain[yy,x:x+w],k*(0.25+0.2*r.random()))
    for i in range(bays*3):  # long streaks from the parapet
        x=r.integers(0,W-4); L=r.integers(20,H); w=r.integers(2,7)
        for yy in range(0,L): stain[yy,x:x+w]=np.maximum(stain[yy,x:x+w],(1-yy/L)*0.35)
    si=Image.fromarray((stain*255).astype(np.uint8)).filter(ImageFilter.GaussianBlur(1.2))
    st=np.asarray(si).astype(np.float32)/255*(0.8+0.4*rng.random((H,W)))
    a=(a*(1-st[:,:,None])+np.array([30,40,20])*st[:,:,None]*0.5).astype(np.int16)
    # top grime
    for yy in range(0,10): a[yy]=(a[yy]*(0.6+0.04*yy)).astype(np.int16)
    # ground grime
    for yy in range(H-6,H): a[yy]=(a[yy]*0.8).astype(np.int16)
    Image.fromarray(clamp(a)).save(OUT+name+'.png')
    em.save(OUT+name+'_em.png')

facade('facade_ochre',(214,150,62),(70,98,74),floors=5,bays=5,seed=1)
facade('facade_blue',(118,150,170),(150,90,60),floors=4,bays=4,seed=2)
facade('facade_pink',(200,120,110),(60,90,110),floors=4,bays=3,seed=3)
facade('facade_cream',(214,196,160),(110,70,50),floors=6,bays=5,seed=4)
facade('facade_green',(140,160,110),(120,60,40),floors=3,bays=4,seed=5)

def tile(name,w,h,base,amp,fn=None):
    a=np.zeros((h,w,3),np.int16); a[:]=base
    n=noise(w,h,4,amp)+noise(w,h,1,amp*0.5)
    for c in range(3): a[:,:,c]+=n.astype(np.int16)
    im=Image.fromarray(clamp(a))
    if fn: fn(im,ImageDraw.Draw(im))
    im.save(OUT+name+'.png')

def road(im,d):
    W,H=im.size
    for i in range(30):
        x=random.randrange(W);y=random.randrange(H)
        d.ellipse([x,y,x+random.randrange(3,10),y+random.randrange(2,6)],fill=(52,48,46))
tile('asphalt',64,64,(78,72,70),18,road)
def paving(im,d):
    W,H=im.size
    for y in range(0,H,8): d.line([0,y,W,y],fill=(96,84,76))
    for y in range(0,H,8):
        off=4 if (y//8)%2 else 0
        for x in range(off,W,8): d.line([x,y,x,y+7],fill=(96,84,76))
tile('paving',32,32,(150,130,112),14,paving)
def kerb(im,d):
    W,H=im.size
    for x in range(0,W,16):
        d.rectangle([x,0,x+7,H],fill=(220,180,40)); d.rectangle([x+8,0,x+15,H],fill=(30,28,26))
tile('kerb',32,4,(0,0,0),0,kerb)

def plaid(name,c1,c2,c3,s=4):
    W=H=16
    a=np.zeros((H,W,3),np.int16); a[:]=c1
    for i in range(0,W,s*2): a[:,i:i+s]=(a[:,i:i+s]+np.array(c2))//2
    for j in range(0,H,s*2): a[j:j+s,:]=(a[j:j+s,:]+np.array(c3))//2
    n=noise(W,H,1,10)
    for c in range(3): a[:,:,c]+=n.astype(np.int16)
    Image.fromarray(clamp(a)).save(OUT+name+'.png')
plaid('cloth_teal',(52,118,120),(30,84,90),(80,150,150))
plaid('cloth_check_blue',(170,180,205),(110,120,160),(210,210,225))
plaid('cloth_check_yellow',(210,180,90),(170,130,60),(230,210,140))
tile('denim',16,16,(78,88,118),20)
tile('cloth_white',16,16,(220,214,200),10)
tile('cloth_orange',16,16,(214,92,52),14)
tile('skin',8,8,(150,96,64),8)
tile('hair',8,8,(26,22,22),6)
tile('cloth_dark',16,16,(52,50,56),10)
tile('cloth_khaki',16,16,(150,130,96),12)

# leaf card: chunky square pixel clusters with alpha (the reference's signature foliage)
def leaves(name,base,seed):
    r=np.random.default_rng(seed); W=H=32
    a=np.zeros((H,W,4),np.uint8)
    cx,cy=W/2,H/2
    for y in range(H):
        for x in range(W):
            dd=((x-cx)**2+(y-cy)**2)**0.5/(W/2)
            if r.random() > dd*1.15 - 0.15 and r.random()<0.85:
                k=r.random()
                shade = 0.55+0.6*k*(1-y/H)+0.15
                a[y,x,:3]=np.clip(np.array(base)*shade,0,255); a[y,x,3]=255
    Image.fromarray(a,'RGBA').save(OUT+name+'.png')
leaves('leaves_a',(96,110,40),1)
leaves('leaves_b',(70,96,40),2)

# signboards: chunky low-res, invented names
def sign(name,bg,fg,text):
    im=Image.new('RGB',(64,12),bg); d=ImageDraw.Draw(im)
    d.rectangle([0,0,63,11],outline=tuple(int(c*0.6) for c in bg))
    d.text((3,0),text,fill=fg)
    im.save(OUT+name+'.png')
sign('sign_red',(170,40,30),(250,230,180),'SHREE SAI')
sign('sign_yellow',(220,170,40),(60,30,20),'KAKA TEA')
sign('sign_blue',(40,70,140),(240,240,240),'NEW LAXMI')
sign('sign_green',(40,110,70),(250,240,200),'MEDICAL')

# bus livery and taxi
im=Image.new('RGB',(64,32),(180,36,28)); d=ImageDraw.Draw(im)
for row in (4,18):
    for x in range(2,62,6): d.rectangle([x,row,x+4,row+7],fill=(40,34,34))
d.rectangle([0,14,63,15],fill=(230,200,150)); d.rectangle([0,28,63,31],fill=(90,24,20))
im.save(OUT+'bus.png')
tile('tarp_blue',16,16,(40,90,170),20)
tile('steel',16,16,(130,128,124),24)
tile('wood',16,16,(110,72,44),20)
print('ok')

# ---- atlases: 4x4 grid of 16px swatches, one texture per family = one draw call per object
def atlas(name, cells):
    A=Image.new('RGB',(64,64),(255,0,255))
    for i,src in enumerate(cells):
        if isinstance(src,tuple):
            t=np.zeros((16,16,3),np.int16); t[:]=src
            n=noise(16,16,2,10)
            for c in range(3): t[:,:,c]+=n.astype(np.int16)
            im=Image.fromarray(clamp(t))
        else:
            im=Image.open(OUT+src+'.png').convert('RGB').resize((16,16),Image.NEAREST)
        A.paste(im,((i%4)*16,(i//4)*16))
    A.save(OUT+name+'.png')
# char cells: 0 teal 1 checkblue 2 checkyellow 3 denim 4 white 5 orange 6 skin 7 hair
# 8 dark 9 khaki 10 shoe white 11 bag black 12 tote cream 13 maroon 14 skin light 15 sandal brown
atlas('char_atlas',['cloth_teal','cloth_check_blue','cloth_check_yellow','denim','cloth_white','cloth_orange','skin','hair',
  'cloth_dark',(150,130,96),(236,232,222),(30,30,34),(214,196,160),(120,40,50),(176,118,82),(90,56,36)])
# prop cells: 0 steel 1 wood 2 tarp 3 iron 4 AC white 5 taxi yellow 6 taxi black 7 chrome
# 8 glass 9 red 10 bun 11 laundry pink 12 laundry white 13 laundry blue 14 bark 15 lamp glow
atlas('prop_atlas',['steel','wood','tarp_blue',(34,32,34),(205,200,190),(232,168,20),(26,24,24),(170,166,158),
  (40,46,56),(176,40,30),(214,150,70),(220,120,130),(230,226,214),(70,110,170),(84,62,46),(255,210,140)])
print('atlas ok')
