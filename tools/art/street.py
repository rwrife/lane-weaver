"""Rebuild original street textures: python tools/art/street.py (numpy, Pillow)."""
import math
import random
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw, ImageFont, ImageFilter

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
    """A single leafy bough, layered in 3D around the branching trunk."""
    im = Image.new("RGBA", (512, 512))
    d = ImageDraw.Draw(im)
    for _ in range(68):
        a = rng.random() * math.tau
        radius = 189 * math.sqrt(rng.random())
        x, y = 256 + math.cos(a)*radius, 244 + math.sin(a)*radius*.90
        d.line((256, 368, (x+256)/2, (y+402)/2, x, y), (74, 63, 37), width=2)
        shade = rng.uniform(-24, 22) + (248-y)*.105
        for _ in range(135):
            b = rng.random()*math.tau
            r = rng.uniform(9, 58)
            u, v = x+r*math.cos(b), y+r*math.sin(b)
            light = round(shade + (y-v)*.53 + rng.gauss(0, 14))
            color = (max(24, 97+light), max(37, 130+light), max(18, 52+light//2))
            length = rng.uniform(3, 9)
            dx, dy = math.cos(b)*length, math.sin(b)*length
            d.polygon([(u-dx, v-dy), (u+.53*dy, v-.53*dx),
                       (u+dx, v+dy), (u-.43*dy, v+.43*dx)], color)
    im.save(OUT/"elm.png", optimize=True)


def repairs():
    """32 m of patched tarmac, scored joints, tar seams and tire deposits."""
    im = Image.new("L", (1024, 2048), 160)
    d = ImageDraw.Draw(im)
    for _ in range(15):
        x, y = rng.randint(52, 850), rng.randint(75, 1740)
        rect = (x, y, x+rng.randint(36, 113), y+rng.randint(57, 235))
        d.rounded_rectangle(rect, 4, fill=rng.randint(115, 155), outline=88, width=2)
    for _ in range(37):
        x, y = rng.randint(62, 940), rng.randrange(2048)
        a = rng.random()*math.tau
        for _ in range(rng.randint(5, 42)):
            a += rng.uniform(-.61, .61)
            nx, ny = x+math.cos(a)*rng.uniform(3, 15), y+math.sin(a)*rng.uniform(4, 20)
            d.line((x, y, nx, ny), fill=rng.randint(47, 109), width=rng.choice([1, 2, 2, 3]))
            if rng.random() < .2:
                d.line((x, y, x+math.sin(a)*19, y-math.cos(a)*19), fill=94)
            x, y = nx, ny
    for lane in (-1, 0, 1):
        y = rng.randrange(150, 1380)
        for side in (-1, 1):
            for offset in [-5, -2, 0, 2, 5]:
                x = 512 + 205*lane + 49*side + offset
                for j in range(450):
                    u = x + (j/94)**2
                    d.line((u, y+j, u+1, y+j), fill=round(160-rng.uniform(22, 67)*math.sin(j*math.pi/450)))
    im.filter(ImageFilter.GaussianBlur(.57)).save(OUT/"repairs.png", optimize=True)


if __name__ == "__main__":
    OUT.mkdir(exist_ok=True)
    street()
    for style in range(3):
        facade(style)
    shop()
    tree()
    repairs()
