"""Gera as texturas recoloridas das variantes elementais (Config/Variants).

Lê a textura base de cada espécie (assets/creatures/rigged/<Espécie>.glb) e repinta só as cores do
corpo, em HSV, preservando olhos (escuros), brilho dos olhos (brancos) e bochechas (rosa claro).
Saída: assets/creatures/variants/<Espécie>_<Elemento>.png e um preview lado a lado.

Uso: python tools/variant_skins.py   (precisa de Pillow + numpy)
"""
import io
import json
import os
import struct

import numpy as np
from PIL import Image

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
SRC = os.path.join(ROOT, "assets", "creatures", "rigged")
OUT = os.path.join(ROOT, "assets", "creatures", "variants")


def glb_texture(path):
    b = open(path, "rb").read()
    jl = struct.unpack("<I", b[12:16])[0]
    j = json.loads(b[20:20 + jl])
    start = 20 + jl + 8
    bv = j["bufferViews"][j["images"][0]["bufferView"]]
    off = start + bv.get("byteOffset", 0)
    return Image.open(io.BytesIO(b[off:off + bv["byteLength"]])).convert("RGBA")


def to_hsv(rgb):
    r, g, b = rgb[..., 0], rgb[..., 1], rgb[..., 2]
    mx = rgb.max(-1)
    mn = rgb.min(-1)
    d = mx - mn
    h = np.zeros_like(mx)
    m = d > 1e-6
    rm = m & (mx == r)
    gm = m & (mx == g) & ~rm
    bm = m & ~rm & ~gm
    h[rm] = ((g - b)[rm] / d[rm]) % 6
    h[gm] = (b - r)[gm] / d[gm] + 2
    h[bm] = (r - g)[bm] / d[bm] + 4
    h = h * 60.0
    s = np.where(mx > 1e-6, d / np.maximum(mx, 1e-6), 0)
    return h, s, mx


def to_rgb(h, s, v):
    h = (h % 360) / 60.0
    i = np.floor(h).astype(int) % 6
    f = h - np.floor(h)
    p = v * (1 - s)
    q = v * (1 - s * f)
    t = v * (1 - s * (1 - f))
    out = np.zeros(h.shape + (3,))
    for k, (a, b_, c) in enumerate([(v, t, p), (q, v, p), (p, v, t), (p, q, v), (t, p, v), (v, p, q)]):
        sel = i == k
        out[sel, 0], out[sel, 1], out[sel, 2] = a[sel], b_[sel], c[sel]
    return out


def band(h, lo, hi, soft=12.0):
    """Peso 0..1 para matiz dentro de [lo, hi] (graus, pode cruzar 0), com borda suave."""
    def dist_in(x):
        if lo <= hi:
            inside = (x >= lo) & (x <= hi)
            d = np.minimum(np.abs(x - lo), np.abs(x - hi))
        else:
            inside = (x >= lo) | (x <= hi)
            d = np.minimum(np.minimum(np.abs(x - lo), 360 - np.abs(x - lo)), np.minimum(np.abs(x - hi), 360 - np.abs(x - hi)))
        return np.where(inside, 1.0, np.clip(1 - d / soft, 0, 1))
    return dist_in(h)


def protect(h, s, v):
    """1 = mexer, 0 = preservar (olhos escuros, brilho branco, bochecha rosa)."""
    eyes = np.clip((0.16 - v) / 0.06, 0, 1)
    shine = np.clip((v - 0.9) / 0.05, 0, 1) * np.clip((0.15 - s) / 0.05, 0, 1)
    cheek = band(h, 335, 360, 8) * np.clip((s - 0.2) / 0.05, 0, 1) * np.clip((0.6 - s) / 0.08, 0, 1) * np.clip((v - 0.8) / 0.05, 0, 1)
    return 1 - np.clip(eyes + shine + cheek, 0, 1)


def lerp(a, b, t):
    return a + (b - a) * t


def apply(img, rules, keep_cheeks=True):
    arr = np.asarray(img).astype(np.float64) / 255.0
    rgb, alpha = arr[..., :3], arr[..., 3:]
    h, s, v = to_hsv(rgb)
    guard = protect(h, s, v)
    nh, ns, nv = h.copy(), s.copy(), v.copy()
    for rule in rules:
        w = rule["mask"](h, s, v) * guard
        th, ts, tv = rule["to"](h, s, v)
        # Matiz: mistura pelo caminho curto.
        dh = ((th - nh + 180) % 360) - 180
        nh = nh + dh * w
        ns = lerp(ns, np.clip(ts, 0, 1), w)
        nv = lerp(nv, np.clip(tv, 0, 1), w)
    out = to_rgb(nh, ns, nv)
    return Image.fromarray((np.concatenate([out, alpha], -1) * 255).round().astype(np.uint8), "RGBA")


def sat_gate(s, lo):
    return np.clip((s - lo) / 0.08, 0, 1)


GREEN = lambda h, s, v: band(h, 55, 170) * sat_gate(s, 0.18)
REDCAP = lambda h, s, v: band(h, 340, 15) * sat_gate(s, 0.55)
CREAM = lambda h, s, v: band(h, 20, 55) * np.clip((0.45 - s) / 0.1, 0, 1) * np.clip((v - 0.6) / 0.1, 0, 1)
BROWN = lambda h, s, v: band(h, 5, 40) * sat_gate(s, 0.3) * np.clip((0.82 - v) / 0.08, 0, 1)
STONE = lambda h, s, v: np.clip((0.32 - s) / 0.1, 0, 1) * np.clip((v - 0.12) / 0.05, 0, 1) * np.clip((0.88 - v) / 0.05, 0, 1)
ORANGE = lambda h, s, v: band(h, 15, 45) * sat_gate(s, 0.45)

RECIPES = {
    # Musgo de pântano: verde vira azul-petróleo profundo, escuro fica quase marinho.
    ("Mossy", "Abyssal"): [{"mask": GREEN, "to": lambda h, s, v: (lerp(225, 190, v), np.clip(s * 1.05 + 0.08, 0, 1), v * 0.95)}],
    # Musgo em brasa: escuro vira vermelho-brasa, claro vira laranja-amarelo.
    ("Mossy", "Igneous"): [{"mask": GREEN, "to": lambda h, s, v: (lerp(-5, 42, v ** 1.4), np.clip(s + 0.25, 0, 1), np.clip(v * 1.05, 0, 1))}],
    # Cogumelo bioluminescente: chapéu azul elétrico, corpo creme vira gelo-ciano.
    ("Shroom", "Abyssal"): [
        {"mask": REDCAP, "to": lambda h, s, v: (np.full_like(h, 212), s, v * 0.95)},
        {"mask": CREAM, "to": lambda h, s, v: (np.full_like(h, 190), s * 0.9 + 0.12, v)},
    ],
    # Cogumelo encantado: chapéu roxo-magenta, corpo lavanda.
    ("Shroom", "Arcane"): [
        {"mask": REDCAP, "to": lambda h, s, v: (np.full_like(h, 285), s * 0.9, v * 0.92)},
        {"mask": CREAM, "to": lambda h, s, v: (np.full_like(h, 275), s * 0.8 + 0.1, v)},
    ],
    # Tronco em brasa: madeira carbonizada, folhas viram labaredas.
    ("Bark", "Igneous"): [
        {"mask": BROWN, "to": lambda h, s, v: (np.full_like(h, 12), s * 0.45, v * 0.42)},
        {"mask": GREEN, "to": lambda h, s, v: (lerp(5, 45, v), np.clip(s + 0.3, 0, 1), np.clip(v * 1.1, 0, 1))},
    ],
    # Tronco petrificado: madeira vira pedra cinza, folhas viram musgo seco.
    ("Bark", "Titanic"): [
        {"mask": BROWN, "to": lambda h, s, v: (np.full_like(h, 30), s * 0.12, v * 0.95)},
        {"mask": GREEN, "to": lambda h, s, v: (np.full_like(h, 75), s * 0.45, v * 0.85)},
    ],
    # Golem de magma: pedra vira basalto, musgo vira lava.
    ("Grumble", "Igneous"): [
        {"mask": STONE, "to": lambda h, s, v: (np.full_like(h, 10), np.full_like(s, 0.25), v * 0.45)},
        {"mask": GREEN, "to": lambda h, s, v: (lerp(0, 48, v ** 1.2), np.ones_like(s), np.clip(v * 1.15, 0, 1))},
        {"mask": ORANGE, "to": lambda h, s, v: (np.full_like(h, 45), np.ones_like(s), np.ones_like(v))},
    ],
    # Golem tomado pela floresta: pedra esverdeada e musgo vivo.
    ("Grumble", "Sylvan"): [
        {"mask": STONE, "to": lambda h, s, v: (np.full_like(h, 105), np.full_like(s, 0.32), v * 0.95)},
        {"mask": GREEN, "to": lambda h, s, v: (np.full_like(h, 120), np.clip(s + 0.15, 0, 1), v)},
    ],
    # Espírito das estrelas: escuro vira azul-noite, claro vira dourado.
    ("Sylvar", "Astral"): [
        {"mask": GREEN, "to": lambda h, s, v: (lerp(235, 48, np.clip((v - 0.35) / 0.45, 0, 1)), lerp(0.7, 0.55, v), lerp(0.4, 1.0, v))},
    ],
    # Espírito corrompido: tudo roxo-escuro, claros violeta.
    ("Sylvar", "Void"): [
        {"mask": GREEN, "to": lambda h, s, v: (lerp(265, 285, v), np.clip(s * 0.9 + 0.15, 0, 1), v * 0.72)},
    ],
}


def main():
    os.makedirs(OUT, exist_ok=True)
    cache, tiles = {}, []
    for (species, element), rules in RECIPES.items():
        if species not in cache:
            cache[species] = glb_texture(os.path.join(SRC, f"{species}.glb"))
        out = apply(cache[species], rules)
        path = os.path.join(OUT, f"{species}_{element}.png")
        out.save(path)
        print("ok", path)
        tiles.append((cache[species], out))
    prev = Image.new("RGB", (256 * len(tiles), 512))
    for i, (a, b) in enumerate(tiles):
        prev.paste(a.convert("RGB").resize((256, 256)), (256 * i, 0))
        prev.paste(b.convert("RGB").resize((256, 256)), (256 * i, 256))
    prev.save(os.path.join(OUT, "_preview.png"))


if __name__ == "__main__":
    main()
