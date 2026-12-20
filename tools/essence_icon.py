import math, sys
from PIL import Image, ImageDraw, ImageFilter
S = 1024  # desenha grande e reduz (antialias)
img = Image.new("RGBA", (S, S), (0,0,0,0))
cx, cy = S/2, S/2 + 20
# cristal: losango alongado com "cintura" (8 vértices)
top, bot = cy-400, cy+360
pts = [(cx, top), (cx+170, cy-150), (cx+250, cy+40), (cx+150, cy+230), (cx, bot), (cx-150, cy+230), (cx-250, cy+40), (cx-170, cy-150)]
mid = (cx-20, cy+10)
OUT = (18, 22, 48, 255)
# glow atrás
glow = Image.new("RGBA", (S, S), (0,0,0,0))
gd = ImageDraw.Draw(glow)
gd.ellipse([cx-330, cy-360, cx+330, cy+340], fill=(90, 240, 220, 150))
glow = glow.filter(ImageFilter.GaussianBlur(70))
img.alpha_composite(glow)
d = ImageDraw.Draw(img)
# contorno grosso: polígono expandido
def grow(p, k):
    return [(cx + (x-cx)*k, cy + (y-cy)*k) for x,y in p]
d.polygon(grow(pts, 1.13), fill=OUT)
# facetas (luz vinda de cima-esquerda)
cols = [(200,255,245),(130,240,225),(70,200,200),(40,150,170),(30,110,150),(50,140,175),(110,225,230),(175,255,245)]
for i in range(8):
    a, b = pts[i], pts[(i+1)%8]
    d.polygon([a, b, mid], fill=cols[i]+(255,))
# linhas das facetas
for p in pts:
    d.line([p, mid], fill=(20,60,90,140), width=6)
# brilho interno (runa simples)
rune = [(cx-20, cy-170), (cx-20, cy+170)]
d.line(rune, fill=(255,255,255,200), width=22)
d.line([(cx-20, cy-60), (cx+70, cy-130)], fill=(255,255,255,200), width=22)
d.line([(cx-20, cy+40), (cx-110, cy-30)], fill=(255,255,255,200), width=22)
# reflexo
d.polygon([(cx-150, cy-120), (cx-90, cy-210), (cx-60, cy-180), (cx-125, cy-90)], fill=(255,255,255,230))
# faíscas (estrela de 4 pontas, contorno escuro)
def star(x, y, r, col):
    s = [(x, y-r), (x+r*0.28, y-r*0.28), (x+r, y), (x+r*0.28, y+r*0.28), (x, y+r), (x-r*0.28, y+r*0.28), (x-r, y), (x-r*0.28, y-r*0.28)]
    d.polygon([(x+(a-x)*1.35, y+(b-y)*1.35) for a,b in s], fill=OUT)
    d.polygon(s, fill=col)
star(cx+290, cy-300, 75, (255, 245, 190, 255))
star(cx-300, cy+230, 55, (190, 255, 245, 255))
star(cx+300, cy+260, 40, (255, 255, 255, 255))
out = img.resize((256, 256), Image.LANCZOS)
out.save(sys.argv[1])
