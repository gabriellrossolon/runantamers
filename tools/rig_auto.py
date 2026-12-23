"""Auto-rig declarativo das criaturas (sucessor do rig_creatures.py para os modelos novos).

Cada modelo tem pivôs e regras em SPECS, em coordenadas normalizadas do rig (espaço Roblox, depois do giro de
180 graus do importador):
  x: -0,5..0,5 (lado; |x| nas regras, osso espelhado L/R)   y: 0 (chão)..1 (topo)
  z: -0,5..0,5, FRENTE = -z (cabeça), traseira/cauda = +z
Ossos (os nomes que Lib/CreaturePose anima): Crown (cabeça), FootL/R (pata/perna da frente ou perna do bípede),
RearL/R (pata traseira), ArmL/R (braço), Tail (cauda/copa), SleeveL/R (manga/asa de flutuante).

Regra = (osso, portões, rampas): portões são limites duros (eixo, min, max); rampas (eixo, a, b) dão peso
suave: sobe de a para b (ou desce, se a > b). A primeira regra cujos portões passam decide o osso do vértice;
o resto do peso fica no PoseRoot.

uso:
  python tools/rig_auto.py grid  <Nome> ...   -> prévia com grade (para escolher pivôs)  [scratch/rig_<Nome>.png]
  python tools/rig_auto.py rig   <Nome> ...   -> assets/creatures/rigged/<Nome>.glb + prévia colorida por osso
  (sem nomes: todos de SPECS)
"""
from pathlib import Path
import json
import os
import struct
import sys
import numpy as np
from PIL import Image, ImageDraw

ROOT = Path(__file__).resolve().parent.parent
SRC = ROOT / "assets/creatures/roblox"
DST = ROOT / "assets/creatures/rigged"
PREVIEW = Path(os.environ.get("RIG_PREVIEW", ROOT / "temp/rig_preview"))


def ramp(lo, hi, x):
    u = np.clip((x - lo) / (hi - lo), 0, 1)
    return u * u * (3 - 2 * u)


# ---------------------------------------------------------------- peças de regra
# Combinar na ordem: extremidades (cauda, braços, pernas) antes de cabeça/corpo; a primeira que pegar vence.
def tail(z, y=0.0, soft=.1):
    """Cauda: tudo atrás de z (e acima de y)."""
    return [("Tail", [("z", z, 9), ("y", y, 9)], [("z", z, z + soft)])]


def back(y, z=-9, soft=.1):
    """Copa/árvore/manto nas costas como osso Tail: acima de y e atrás de z."""
    return [("Tail", [("y", y, 9), ("z", z, 9)], [("y", y, y + soft)])]


def legs(y, x=.06, split=None, soft=.06, front="Foot*"):
    """Pernas abaixo de y, fora de |x| > x. split=None: bípede (só Foot). split=z: Foot na frente, Rear atrás.
    front="Arm*": patas dianteiras como braço (chefe: CreaturePose levanta para o golpe)."""
    ramps = [("y", y, y * .45), ("x", x, x + soft)]
    if split is None:
        return [("Foot*", [("y", -1, y), ("x", x, 9)], ramps)]
    return [(front, [("y", -1, y), ("x", x, 9), ("z", -9, split)], ramps),
            ("Rear*", [("y", -1, y), ("x", x, 9), ("z", split, 9)], ramps)]


def arms(x, lo, hi, bone="Arm*", soft=.07):
    """Braços (ou mangas/asas com bone="Sleeve*"): fora de |x| > x, na faixa de altura lo..hi."""
    return [(bone, [("x", x, 9), ("y", lo, hi)], [("x", x, x + soft), ("y", hi, hi - .05)])]


def top(y, soft=.1):
    """Cabeça/topo (folha, cristal, copa, chapéu): o peso sobe de y para y+soft."""
    return [("Crown", [], [("y", y, y + soft)])]


def head(z, y=0.0, soft=.1):
    """Cabeça na frente (quadrúpede): à frente de z (z negativo) e acima de y."""
    return [("Crown", [("z", -9, z), ("y", y, 9)], [("z", z, z - soft), ("y", y, y + .08)])]


def low(y, soft=.12):
    """Ponta de baixo de flutuante (cauda espectral) como Tail."""
    return [("Tail", [("y", -1, y)], [("y", y, y - soft)])]


# ---------------------------------------------------------------- pivôs + regras por modelo
# Pivôs: (x, y, z) normalizados; x > 0 cria par L/R. Escolhidos olhando a prévia "grid" de cada modelo.
SPECS: dict = {}


def spec(name, pivots, *rules, cut=()):
    """cut: pares de ossos (sem lado) cujos triângulos-ponte são apagados. Ex.: ("Arm", "Foot") quando a
    garra encosta na raiz e a malha veio soldada: sem cortar, vira um fio esticado ao mexer o braço."""
    SPECS[name] = dict(pivots=pivots, rules=[r for group in rules for r in group], cut=cut)


# ---------------------------------------------------------------- GLB
def read_glb(path):
    raw = path.read_bytes()
    n = struct.unpack_from("<I", raw, 12)[0]
    doc = json.loads(raw[20:20 + n])
    data = bytearray(raw[28 + n:])
    attrs = doc["meshes"][0]["primitives"][0]["attributes"]
    pos = doc["accessors"][attrs["POSITION"]]
    start = doc["bufferViews"][pos["bufferView"]].get("byteOffset", 0) + pos.get("byteOffset", 0)
    verts = np.frombuffer(data, "<f4", pos["count"] * 3, start).reshape(-1, 3).copy()
    return doc, data, attrs, verts


def frame(verts):
    # O importador do Roblox gira o GLB 180 graus em Y: x e z trocam de sinal.
    extent = np.ptp(verts, axis=0) * [-1, 1, -1]
    base = (verts.min(0) + verts.max(0)) / 2 - extent * [0, .5, 0]
    return base, extent


AX = {"x": 0, "y": 1, "z": 2}


def assign(rules, P):
    """P: pontos normalizados (N,3). Devolve (nome do osso sem lado, lado, peso) por vértice."""
    n = len(P)
    bone = np.full(n, "", object)
    weight = np.zeros(n)
    free = np.ones(n, bool)
    side = np.where(P[:, 0] > 0, "R", "L")
    for name, gates, ramps in rules:
        ok = free.copy()
        for ax, lo, hi in gates:
            v = np.abs(P[:, 0]) if ax == "x" else P[:, AX[ax]]
            ok &= (v >= lo) & (v < hi)
        w = np.ones(n)
        for ax, a, b in ramps:
            v = np.abs(P[:, 0]) if ax == "x" else P[:, AX[ax]]
            w *= ramp(a, b, v) if a < b else 1 - ramp(b, a, v)
        bone[ok] = name
        weight[ok] = w[ok]
        free &= ~ok
    full = np.array([(b[:-1] + s) if b.endswith("*") else b for b, s in zip(bone, side)], object)
    return full, weight


def rig(name):
    sp = SPECS[name]
    path = SRC / f"{name}.glb"
    doc, data, attrs, verts = read_glb(path)
    base, extent = frame(verts)
    anchors = {"PoseRoot": np.zeros(3)}
    for key, (x, y, z) in sp["pivots"].items():
        if x:
            anchors[key + "L"] = base + extent * [-x, y, z]
            anchors[key + "R"] = base + extent * [x, y, z]
        else:
            anchors[key] = base + extent * [0, y, z]
    P = (verts - base) / extent
    full, w = assign(sp["rules"], P)
    names = list(anchors)
    missing = {b for b in full if b} - set(names)
    assert not missing, f"{name}: regra usa osso sem pivô: {missing}"
    ids = list(range(1, len(anchors) + 1))
    doc["nodes"][0].update(name="Body", skin=0)
    doc["scenes"][0]["nodes"].append(1)
    inverse = np.tile(np.eye(4, dtype="<f4"), (len(ids), 1, 1))
    first = len(doc["nodes"])
    for i, (joint, v) in enumerate(anchors.items()):
        doc["nodes"].append(dict(name=joint, translation=v.tolist()))
        inverse[i, 3, :3] = -v
    ids = list(range(first, first + len(anchors)))
    doc["nodes"][first]["children"] = ids[1:]
    doc["scenes"][0]["nodes"][-1] = first
    joints = np.zeros((len(verts), 4), dtype="<u2")
    weights = np.zeros((len(verts), 4), dtype="<f4")
    for i in range(len(verts)):
        if full[i]:
            joints[i, 1] = names.index(full[i])
            weights[i, :2] = 1 - w[i], w[i]
        else:
            weights[i, 0] = 1
    used = {names[j] for j in set(joints[weights[:, 1] > .5, 1])}
    unused = set(names[1:]) - used
    assert not unused, f"{name}: osso sem vértice dominante: {unused}"

    def add(array, kind, fmt):
        doc["bufferViews"].append(dict(buffer=0, byteOffset=len(data), byteLength=array.nbytes))
        data.extend(array.tobytes())
        doc["accessors"].append(dict(bufferView=len(doc["bufferViews"]) - 1, componentType=fmt, count=len(array), type=kind))
        return len(doc["accessors"]) - 1

    if sp["cut"]:
        prim = doc["meshes"][0]["primitives"][0]
        acc = doc["accessors"][prim["indices"]]
        view = doc["bufferViews"][acc["bufferView"]]
        fmt = {5123: "<u2", 5125: "<u4"}[acc["componentType"]]
        start = view.get("byteOffset", 0) + acc.get("byteOffset", 0)
        tri = np.frombuffer(bytes(data), fmt, acc["count"], start).reshape(-1, 3)
        dom = np.array([full[i][:-1] if full[i] and full[i][-1] in "LR" and w[i] > .5 else (full[i] if w[i] > .5 else "")
                        for i in range(len(verts))], object)
        pairs = {frozenset(p) for p in sp["cut"]}
        keep = np.ones(len(tri), bool)
        for k, t in enumerate(tri):
            names_ = {dom[v] for v in t} - {""}
            if len(names_) == 2 and frozenset(names_) in pairs:
                keep[k] = False
        print(f"   corte {sp['cut']}: {int((~keep).sum())} triângulos-ponte apagados")
        prim["indices"] = add(np.ascontiguousarray(tri[keep]).astype(fmt).reshape(-1), "SCALAR", acc["componentType"])
    attrs["JOINTS_0"] = add(joints, "VEC4", 5123)
    attrs["WEIGHTS_0"] = add(weights, "VEC4", 5126)
    doc["skins"] = [dict(joints=ids, skeleton=first, inverseBindMatrices=add(inverse, "MAT4", 5126))]
    doc["buffers"][0]["byteLength"] = len(data)
    header = json.dumps(doc, separators=(",", ":")).encode()
    header += b" " * (-len(header) % 4)
    DST.mkdir(exist_ok=True)
    out = DST / path.name
    out.write_bytes(struct.pack("<4sIII4s", b"glTF", 2, 28 + len(header) + len(data), len(header), b"JSON")
                    + header + struct.pack("<I4s", len(data), b"BIN\0") + data)
    preview(name, *surface(name, sp["rules"]), sp["pivots"])
    counts = {b: int(((full == b) & (w > .5)).sum()) for b in names[1:]}
    print(f"{out.name}: {len(names) - 1} ossos {counts}")


# ---------------------------------------------------------------- prévias
COLORS = {"Crown": (255, 210, 60), "Foot": (70, 150, 255), "Rear": (60, 220, 140), "Arm": (255, 90, 90),
          "Tail": (220, 100, 255), "Sleeve": (255, 150, 40)}


def surface(name, rules=None):
    """Pontos densos na superfície (normalizados) + osso/peso de cada um, para a prévia."""
    import trimesh
    m = list(trimesh.load(SRC / f"{name}.glb", force="scene").dump())[0]
    base, extent = frame(np.asarray(m.vertices))
    pts, _ = trimesh.sample.sample_surface(m, 90000, seed=1)
    P = (pts - base) / extent
    if rules is None:
        return P, None, None
    full, w = assign(rules, P)
    return P, full, w


def preview(name, P, full=None, w=None, pivots=None):
    S = 420
    img = Image.new("RGB", (S * 2, S + 24), (28, 28, 34))
    d = ImageDraw.Draw(img)
    views = [(0, "frente (x,y)  R=direita da tela"), (2, "lado (z,y)  frente = esquerda")]
    for vi, (ax, label) in enumerate(views):
        ox = vi * S
        to = lambda h, v: (ox + 30 + (h + .5) * (S - 60), 24 + (1 - v) * (S - 40) + 10)
        for g in np.arange(-.5, .51, .1):
            a, b = to(g, 0), to(g, 1)
            d.line([a, b], fill=(60, 60, 70) if abs(g) > 1e-6 else (110, 110, 120))
            d.text((a[0] - 8, a[1] + 2), f"{g:+.1f}"[:4], fill=(120, 120, 130))
        for g in np.arange(0, 1.01, .1):
            a, b = to(-.5, g), to(.5, g)
            d.line([a, b], fill=(60, 60, 70))
            d.text((ox + 2, a[1] - 6), f"{g:.1f}", fill=(120, 120, 130))
        # profundidade: na frente fica o ponto mais perto da câmera (frente: menor z; lado: maior x = lado R)
        depth = -P[:, 2] if ax == 0 else P[:, 0]
        order = np.argsort(depth)
        dn = (depth - depth.min()) / max(1e-6, np.ptp(depth))
        for i in order:
            h = P[i, ax]
            x, y = to(h, P[i, 1])
            g = int(70 + 150 * dn[i])
            c = (g, g, g)
            if full is not None and full[i]:
                key = full[i].rstrip("LR") if full[i] not in COLORS else full[i]
                base = COLORS.get(key, (255, 255, 255))
                t = w[i]
                c = tuple(int((g * (1 - t) + base[k] * t) * (.55 + .45 * dn[i])) for k in range(3))
                if full[i].endswith("L") and ax == 0:
                    c = tuple(int(v * .7) for v in c)
            d.point((x, y), fill=c)
        if pivots:
            for key, (px, py, pz) in pivots.items():
                for sgn in ((1, -1) if px else (1,)):
                    h = sgn * px if ax == 0 else pz
                    x, y = to(h, py)
                    d.ellipse([x - 4, y - 4, x + 4, y + 4], outline=(255, 255, 255))
                    d.text((x + 5, y - 5), key, fill=(255, 255, 255))
        d.text((ox + 30, 4), f"{name}: {label}", fill=(230, 230, 230))
    PREVIEW.mkdir(parents=True, exist_ok=True)
    img.save(PREVIEW / f"rig_{name}.png")


def grid(name):
    preview(name, surface(name)[0])


# ================================================================ MODELOS
# (preenchido modelo a modelo a partir das prévias "grid")

# Bark: quadrúpede no filhote (rig_creatures.py), bípede de braços curtos no Jovem, ent no Adulto.
spec("Bark_Jovem", dict(Crown=(0, .66, 0), Arm=(.3, .44, 0), Foot=(.15, .17, 0)),
     arms(.3, .18, .5), legs(.17, .04), top(.66))
# Mossy: quadrúpede com cauda e broto/árvore nas costas (Crown = broto; a cara é o corpo).
# Revisão 21/12/2026 (dono viu peças mexendo juntas): Crown = cara + chifres da frente; o broto nas costas
# fica preso ao corpo.
spec("Mossy_Jovem", dict(Crown=(0, .5, -.3), Foot=(.25, .24, -.3), Rear=(.25, .24, .1), Tail=(0, .35, .2)),
     tail(.2, .2), legs(.25, .1, split=-.1),
     [("Crown", [("z", -9, -.25), ("y", .25, .85)], [("z", -.25, -.32), ("y", .25, .32)])])
# Grumble: golem bípede de braços longos. Cabeça inteira (do pescoço para cima), sem cortar a cara.
spec("Grumble_Jovem", dict(Crown=(0, .64, -.05), Arm=(.27, .62, 0), Foot=(.13, .27, 0)),
     arms(.27, .15, .66), legs(.27, .03), [("Crown", [("x", 0, .25)], [("y", .6, .66), ("x", .25, .18)])])
# A garra encosta na raiz do pé (malha soldada ali): corta a ponte Arm/Foot.
spec("Bark_Adulto", dict(Crown=(0, .68, 0), Arm=(.22, .58, -.1), Foot=(.1, .27, 0)),
     arms(.2, .15, .58), legs(.25, .03), top(.68), cut=[("Arm", "Foot")])
# Adulto: Crown = cara + chifres (frente). A copa nas costas fica presa ao corpo (antes ia junto com os
# chifres, que mexiam com a árvore: bug visto pelo dono em 21/12/2026).
spec("Mossy_Adulto", dict(Crown=(0, .45, -.25), Foot=(.27, .25, -.28), Rear=(.27, .25, .1), Tail=(0, .4, .22)),
     tail(.22, .25), legs(.25, .1, split=-.1),
     [("Crown", [("z", -9, -.2), ("y", .2, .8)], [("z", -.2, -.28), ("y", .2, .28)])])
# Grumble Adulto: corcunda, braços até o chão (apoia nos punhos); cabeça baixa na frente, pedras nas costas.
spec("Grumble_Adulto", dict(Crown=(0, .5, -.1), Arm=(.27, .62, -.05), Foot=(.12, .3, .05)),
     arms(.24, -1, .62), legs(.3, .03), head(-.05, .4), cut=[("Arm", "Foot")])
# Shroom: bípede de bracinhos; chapéu = Crown.
spec("Shroom_Jovem", dict(Crown=(0, .55, 0), Arm=(.2, .4, 0), Foot=(.1, .08, 0)),
     arms(.2, .08, .48), legs(.08, .03), top(.55))
# Adulto: Crown = só o chapéu grande (os chapeuzinhos laterais ficam presos ao corpo, sem esticar).
spec("Shroom_Adulto", dict(Crown=(0, .76, 0), Arm=(.18, .48, 0), Foot=(.1, .38, 0)),
     arms(.17, .2, .5), legs(.35, .03), top(.75, .04))
# Sylvar Jovem: cervo (quadrúpede de pernas longas), cabeça no pescoço à frente, cauda felpuda.
spec("Sylvar_Jovem", dict(Crown=(0, .58, -.3), Foot=(.12, .42, -.27), Rear=(.12, .42, .18), Tail=(0, .48, .27)),
     tail(.25, .25), legs(.42, .03, split=-.15), head(-.25, .55))  # passada aberta: casco cruza z=-0,05
# Void: flutuante; lâminas laterais = Sleeve, ponta de baixo = Tail, capuz/halo = Crown.
spec("Void_Jovem", dict(Crown=(0, .75, 0), Sleeve=(.28, .5, 0), Tail=(0, .28, -.1)),
     arms(.28, .22, .52, "Sleeve*"), low(.25), top(.75))
# Adulto: a lua atrás da cabeça vai inteira com a cabeça (não estica).
spec("Void_Adulto", dict(Crown=(0, .68, 0), Sleeve=(.2, .6, 0), Tail=(0, .32, -.2)),
     [("Crown", [("z", .15, 9), ("y", .6, 9)], [])],
     arms(.2, .12, .66, "Sleeve*"), low(.3), top(.68))

# Chime (Arcano): bolinha com pezinhos, bracinhos e cauda de barbatana -> quadrúpede de chifres -> cervo de cauda-garra.
spec("Chime", dict(Crown=(0, .72, 0), Arm=(.38, .3, 0), Foot=(.12, .08, -.25), Tail=(0, .3, .25)),
     tail(.25, .15), arms(.38, .15, .42), legs(.08, .05), top(.72))
spec("Chime_Jovem", dict(Crown=(0, .5, -.22), Foot=(.25, .22, -.28), Rear=(.25, .22, .2), Tail=(0, .55, .32)),
     tail(.3, .35), legs(.22, .1, split=-.05),
     [("Crown", [("z", -9, 0), ("y", .48, 9)], [("y", .48, .55)])])  # cabeça inteira (fica em cima do corpo)
spec("Chime_Adulto", dict(Crown=(0, .6, -.33), Foot=(.2, .25, -.38), Rear=(.2, .25, 0), Tail=(0, .5, .12)),
     tail(.12, .3), legs(.25, .05, split=-.2), head(-.25, .55))

# Eclipse (Astral): flutua em todas as formas. Filhote = bola de chifres com barbatanas (Sleeve) e cauda.
# Filhote: casca rígida. Crown = metade de cima do corpo com transição longa (inclina inteiro, sem dobrar
# os chifres no meio).
spec("Eclipse", dict(Crown=(0, .4, 0), Sleeve=(.38, .25, -.1), Tail=(0, .25, .25)),
     tail(.25, -1), arms(.38, -1, .32, "Sleeve*"), top(.3, .35))
# Jovem: o anel crescente é uma peça só e fica preso ao corpo; Sleeve = só as folhas de baixo.
spec("Eclipse_Jovem", dict(Crown=(0, .75, 0), Sleeve=(.27, .45, 0), Tail=(0, .22, 0)),
     arms(.27, .28, .52, "Sleeve*"), low(.2), [("Crown", [("x", 0, .25), ("z", -9, .25)], [("y", .75, .85)])])
# Adulto: o sol/halo atrás das costas vai inteiro com a cabeça; crescentes inteiros nas mangas (sem dobrar).
spec("Eclipse_Adulto", dict(Crown=(0, .6, 0), Sleeve=(.25, .6, 0), Tail=(0, .22, -.2)),
     [("Crown", [("z", .25, 9)], [])], arms(.25, .3, .92, "Sleeve*", soft=.015), low(.2), top(.6))

# Loom (Arcano): casulo flutuante -> quadrúpede de seda -> quadrúpede com manto (Tail = manto nas costas).
spec("Loom", dict(Crown=(0, .85, 0), Tail=(0, .15, 0)),
     low(.14), top(.85))

# Dewy (Abissal): bolinha com folha, nadadeiras e cauda -> lagarto de babados -> salamandra.
spec("Dewy", dict(Crown=(0, .6, 0), Arm=(.33, .28, 0), Foot=(.12, .08, -.1), Tail=(0, .22, .3)),
     [("Tail", [("z", .36, 9), ("y", -1, .32)], [("z", .36, .44)])], arms(.33, .12, .38), legs(.08, .05), top(.6))
spec("Dewy_Jovem", dict(Crown=(0, .55, -.2), Foot=(.25, .3, -.28), Rear=(.25, .3, .05), Tail=(0, .4, .25)),
     tail(.2, .2), legs(.3, .12, split=-.1),
     head(-.1, .2, soft=.22))  # cabeça enorme: transição longa no pescoço, queixo inteiro
spec("Dewy_Adulto", dict(Crown=(0, .5, -.3), Foot=(.3, .22, -.3), Rear=(.3, .22, 0), Tail=(0, .4, .18)),
     tail(.15, .18), legs(.22, .1, split=-.15), head(-.22, .3))

spec("Loom_Jovem", dict(Crown=(0, .55, -.28), Foot=(.25, .25, -.22), Rear=(.25, .25, .18), Tail=(0, .5, .35)),
     tail(.35, .3), legs(.25, .12, split=-.03), head(-.2, .3))
# Loom Adulto: o manto fica preso ao corpo (o Tail abana rápido e chacoalharia o manto); Tail = ponta de trás.
# Pernas só até 0,19: as pontas do manto descem até 0,2 e não podem ir com as pernas.
spec("Loom_Adulto", dict(Crown=(0, .7, -.33), Foot=(.1, .19, -.38), Rear=(.1, .19, .15), Tail=(0, .35, .38)),
     tail(.38, .15), legs(.19, .03, split=-.1), head(-.28, .6))

# Garras descem até 0,13: o braço começa em 0,1 (senão as pontas ficam presas ao corpo).
spec("Wick_Jovem", dict(Crown=(0, .62, 0), Arm=(.28, .5, 0), Foot=(.12, .18, 0)),
     arms(.28, .1, .55), legs(.18, .03), top(.62))
spec("Wick_Adulto", dict(Crown=(0, .8, 0), Arm=(.27, .72, 0), Foot=(.12, .35, 0)),
     arms(.25, .2, .75), legs(.35, .03), top(.8))

# Wick (Ígneo): bolinha de chama com pezinhos e bracinhos -> bípede de madeira carbonizada.
spec("Wick", dict(Crown=(0, .62, 0), Arm=(.35, .38, 0), Foot=(.12, .08, 0)),
     arms(.35, .12, .48), legs(.08, .05), top(.62))

# Thorg (chefe, substitui o modelo do Runebark): quadrúpede; patas dianteiras = Arm (golpe do chefe em
# CreaturePose), traseiras = Rear, cabeça baixa na frente. Mesmos ossos do Runebark antigo.
spec("Thorg", dict(Crown=(0, .45, -.3), Arm=(.3, .32, -.3), Rear=(.3, .32, .3)),
     legs(.32, .12, split=0, front="Arm*"), head(-.2, .3))

if __name__ == "__main__":
    mode, names = sys.argv[1], sys.argv[2:] or list(SPECS)
    for n in names:
        (rig if mode == "rig" else grid)(n)
