"""Rebuild original street textures: python tools/art/street.py (numpy, Pillow)."""
import math
import random
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw, ImageFont

OUT = Path(__file__).resolve().parents[2] / "godot" / "art"
rng = random.Random(671)
noise = np.random.default_rng(4921)


def wear(im, sigma):
    a = np.asarray(im.convert("RGB"), dtype=float)
    a += noise.normal(0, sigma, a.shape[:2])[:, :, None]
    return Image.fromarray(np.uint8(a.clip(0, 255)))


def street():
    size = 768
    a = np.zeros((size, size))
    for scale, amp in [(1, 13), (3, 10), (16, 5), (64, 5)]:
        grains = noise.normal(128, amp, (size//scale, size//scale)).clip(0, 255)
        a += np.asarray(Image.fromarray(np.uint8(grains)).resize((size, size), Image.Resampling.BICUBIC),
                        dtype=float)-128
    im = Image.fromarray(np.uint8((a[:, :, None]+[118,116,112]).clip(0,255)))
    d = ImageDraw.Draw(im)
    for _ in range(16000):
        x,y = rng.randrange(size),rng.randrange(size)
        tone = rng.randrange(66,163)
        d.line((x,y,x+rng.randrange(1,4),y+1),fill=(tone+3,tone+2,tone))
    im.save(OUT/"pavement.jpg", quality=89)


def facade(style):
    w, h = 768, 640
    bases = [(177,138,111),(160,165,164),(114,138,146)]
    base = bases[style]
    im = Image.new("RGB",(w,h),base)
    d = ImageDraw.Draw(im)
    for y in range(0,h,8 if style==0 else 40):
        d.line((0,y,w,y), fill=tuple(c-16 for c in base))
        for x in range(-48+(y//8%2)*24,w,48 if style==0 else 192):
            d.line((x,y,x,y+(7 if style==0 else 40)),fill=tuple(c-12 for c in base))
    for y in [0,320]:
        for col in range(4):
            left = col*192
            x0,x1=left+(24 if style!=2 else 4),left+(168 if style!=2 else 188)
            y0,y1=y+(44 if style!=2 else 10),y+(252 if style!=2 else 310)
            d.rectangle((x0-6,y0-7,x1+6,y1+4),fill=(68,69,67))
            d.rectangle((x0-3,y0-4,x1+3,y1+2),fill=(143,145,137))
            # Reflected sky and the asymmetric silhouette of buildings across the street.
            shift=rng.randrange(-13,15)
            for yy in range(y0,y1):
                t=(yy-y0)/(y1-y0)
                d.line((x0,yy,x1,yy),fill=(int(100-t*44)+shift,int(132-t*47)+shift,int(151-t*44)+shift))
            for x in range(x0,x1,14):
                height= y0+int((y1-y0)*(.46+.19*math.sin(x/69.+y*.02)+.08*math.sin(x//47)))
                d.rectangle((x,height,min(x+13,x1),y1),fill=(53+shift,69+shift,78+shift))
                for yy in range(height+6,y1,18):
                    d.line((x+3,yy,min(x+8,x1),yy),fill=(84+shift,96+shift,99+shift),width=2)
            if style < 2 and rng.random()<.54:
                yb=y0+rng.randint(15,86)
                d.rectangle((x0,y0,x1,yb),fill=(155+shift,151+shift,135+shift))
                for yy in range(y0,yb,5):
                    d.line((x0,yy,x1,yy),fill=(111+shift,110+shift,103+shift))
            for xx in [(x0+x1)//2]:
                d.rectangle((xx-2,y0,xx+3,y1),fill=(54,62,64))
                d.line((xx-2,y0,xx-2,y1),fill=(156,160,151))
            yy = y0+(y1-y0)*.55
            d.rectangle((x0,yy,x1,yy+4),fill=(56,65,68))
            if style != 2:
                d.rectangle((x0-11,y1+5,x1+10,y1+13),fill=tuple(c+19 for c in base))
                d.rectangle((x0-8,y1+14,x1+12,y1+21),fill=tuple(c-40 for c in base))
            if style == 0 and rng.random()<.42:
                d.rectangle((x0+3,y1-33,x0+58,y1+10),fill=(110,108,95))
                for xx in range(x0+7,x0+54,4):
                    d.line((xx,y1-29,xx,y1+4),fill=(65,67,61))
        for yy in [y+290,y+294] if style==0 else [y+318]:
            d.line((0,yy,w,yy),fill=tuple(c-27 for c in base),width=4)
    wear(im,3.8).save(OUT/f"facade{style}.jpg",quality=92)


def shop():
    im=Image.new("RGB",(1024,512))
    d=ImageDraw.Draw(im)
    stores=[("AVENUE COFFEE",(43,72,60)),("NORTHLINE",(53,65,76)),("FRESH MARKET",(123,70,42)),("STATION 08",(58,80,89))]
    for i,(name,base) in enumerate(stores):
        x,y=i%2*512,i//2*256
        d.rectangle((x,y,x+511,y+255),fill=(83,81,75))
        d.rectangle((x+8,y+5,x+503,y+61),fill=base)
        font=ImageFont.load_default(size=38)
        d.text((x+256,y+32),name,font=font,anchor="mm",fill=(235,229,205),stroke_width=0)
        d.rectangle((x+7,y+65,x+503,y+80),fill=(60,60,55))
        for idx in range(5):
            xx=x+12+idx*99
            d.rectangle((xx,y+82,xx+93,y+238),fill=(57,80,85))
            d.polygon([(xx,y+117),(xx+93,y+90),(xx+93,y+123),(xx,y+161)],fill=(74,94,97))
            for q in range(21):
                px=xx+rng.randint(0,83); py=y+rng.randint(155,215)
                col=rng.choice([(113,89,61),(107,110,93),(155,121,73),(84,102,100)])
                d.rectangle((px,py,px+rng.randint(3,10),py+9),fill=col)
            for yy in [156,187,218]:
                d.line((xx,y+yy,xx+93,y+yy),fill=(61,61,55),width=3)
            d.rectangle((xx,y+82,xx+2,y+237),fill=(165,162,143))
            d.line((xx+2,y+95,xx+89,y+95),fill=(198,177,128),width=3)
    wear(im,3).save(OUT/"shops.jpg",quality=92)


def tree():
    im=Image.new("RGBA",(640,768))
    d=ImageDraw.Draw(im)
    clusters=[]

    def branch(x,y,a,length,width,depth):
        b=a+rng.uniform(-.17,.17)
        ex=x+math.sin(b)*length; ey=y-math.cos(b)*length
        d.line((x,y,ex,ey),fill=(76,70,55,255),width=max(1,int(width)))
        d.line((x-width*.23,y,ex-width*.23,ey),fill=(113,102,78,255),width=max(1,int(width*.19)))
        if depth <= 3:
            clusters.append((ex,ey,rng.uniform(14,32)))
        if depth:
            for side in (-1,1):
                branch(ex,ey,b+side*rng.uniform(.31,.77),length*rng.uniform(.62,.82),width*.65,depth-1)
    branch(313,767,-.03,179,25,7)
    branch(315,630,.35,136,18,6)
    for x,y,r in sorted(clusters,key=lambda c:(c[1]*.14-c[0]*.32+rng.uniform(-45,45))):
        shade=rng.randrange(-25,22)
        for _ in range(130):
            a=rng.uniform(0,TAU); rad=r*math.sqrt(rng.random())
            px=x+rad*math.cos(a); py=y+.80*rad*math.sin(a)
            sun=shade+int((-math.sin(a)-math.cos(a))*.34*rad)+rng.randrange(-14,15)
            c=(max(20,73+sun),max(29,94+sun),max(12,46+sun//2),255)
            d.ellipse((px,py,px+rng.uniform(2,7),py+rng.uniform(2,6)),fill=c)
    im.save(OUT/"elm.png",optimize=True)


TAU=math.tau
if __name__ == "__main__":
    OUT.mkdir(exist_ok=True)
    street()
    for style in range(3):
        facade(style)
    shop()
    tree()
