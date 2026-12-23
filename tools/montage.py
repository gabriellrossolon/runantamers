"""Empilha várias imagens numa folha (para revisar prévias de rig de uma vez).
uso: python tools/montage.py <saida.png> <a.png> [b.png ...]"""
import sys
from PIL import Image

ims = [Image.open(p) for p in sys.argv[2:]]
w = max(i.width for i in ims)
out = Image.new("RGB", (w, sum(i.height for i in ims)), (20, 20, 24))
y = 0
for i in ims:
    out.paste(i, (0, y))
    y += i.height
out.save(sys.argv[1])
