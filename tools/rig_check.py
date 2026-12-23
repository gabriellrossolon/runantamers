"""Teste de estresse dos rigs: simula uma pose forçada (cabeça virada, braços erguidos, perna levantada,
cauda virada) com skinning linear e mede quanto cada aresta da malha estica.

Aresta que cresce muito = triângulo ponte entre dois ossos (peça que "derrete" ou fio esticado no jogo).
Mostra, por modelo, as piores arestas: ossos envolvidos e onde ficam (coordenadas normalizadas do rig,
mesmas do rig_auto: y 0..1 de baixo para cima, frente = -z).

uso: python tools/rig_check.py [Nome ...]   (sem nomes: todos de assets/creatures/rigged)
"""
from pathlib import Path
import json
import struct
import sys
import numpy as np

ROOT = Path(__file__).resolve().parent.parent
RIGGED = ROOT / "assets/creatures/rigged"
FMT = {5126: "<f4", 5123: "<u2", 5121: "u1", 5125: "<u4"}
SIZE = {"SCALAR": 1, "VEC3": 3, "VEC4": 4, "MAT4": 16}


def rot(ax, deg):
    c, s = np.cos(np.radians(deg)), np.sin(np.radians(deg))
    i, j = [(1, 2), (2, 0), (0, 1)][ax]
    m = np.eye(3)
    m[i, i], m[i, j], m[j, i], m[j, j] = c, -s, s, c
    return m


# Poses no limite do que o Lib/CreaturePose faz de verdade (golpe com braço a ~70 graus, cabeça olhando ~35,
# passo ~20, cauda ~25), com os dois sinais.
POSES = [
    {"Crown": rot(0, -25) @ rot(1, 35), "ArmL": rot(0, 70), "ArmR": rot(0, -40), "SleeveL": rot(2, 25),
     "SleeveR": rot(0, -20), "FootL": rot(0, -20), "FootR": rot(0, 20), "RearL": rot(0, 20), "RearR": rot(0, -20),
     "Tail": rot(1, 25) @ rot(0, 15)},
    {"Crown": rot(0, 25) @ rot(1, -35), "ArmL": rot(0, -40), "ArmR": rot(0, 70), "SleeveL": rot(0, 20),
     "SleeveR": rot(2, -25), "FootL": rot(0, 20), "FootR": rot(0, -20), "RearL": rot(0, -20), "RearR": rot(0, 20),
     "Tail": rot(1, -25) @ rot(0, -15)},
]


def read(path):
    raw = path.read_bytes()
    n = struct.unpack_from("<I", raw, 12)[0]
    doc = json.loads(raw[20:20 + n])
    data = raw[28 + n:]

    def acc(i):
        a = doc["accessors"][i]
        bv = doc["bufferViews"][a["bufferView"]]
        start = bv.get("byteOffset", 0) + a.get("byteOffset", 0)
        k = SIZE[a["type"]]
        arr = np.frombuffer(data, FMT[a["componentType"]], a["count"] * k, start)
        return arr.reshape(a["count"], k) if k > 1 else arr

    prim = doc["meshes"][0]["primitives"][0]
    v = acc(prim["attributes"]["POSITION"]).astype(float)
    tri = acc(prim["indices"]).reshape(-1, 3)
    J = acc(prim["attributes"]["JOINTS_0"]).astype(int)
    W = acc(prim["attributes"]["WEIGHTS_0"]).astype(float)
    skin = doc["skins"][0]
    # posição de mundo de cada nó (soma das translações pela hierarquia)
    parent = {}
    for i, nd in enumerate(doc["nodes"]):
        for c in nd.get("children", []):
            parent[c] = i

    def world(i):
        p = np.zeros(3)
        while i is not None:
            p += doc["nodes"][i].get("translation", [0, 0, 0])
            i = parent.get(i)
        return p

    names = [doc["nodes"][j]["name"] for j in skin["joints"]]
    pivots = np.array([world(j) for j in skin["joints"]])
    return v, tri, J, W, names, pivots


def check(path, limit=.06):
    v, tri, J, W, names, pivots = read(path)
    lo, hi = v.min(0), v.max(0)
    ext = (hi - lo) * [-1, 1, -1]
    base = (lo + hi) / 2 - ext * [0, .5, 0]
    height = hi[1] - lo[1]
    E = np.unique(np.sort(np.concatenate([tri[:, [0, 1]], tri[:, [1, 2]], tri[:, [2, 0]]]), axis=1), axis=0)
    rest = np.linalg.norm(v[E[:, 0]] - v[E[:, 1]], axis=1)
    worst = np.zeros(len(E))
    for pose in POSES:
        out = np.zeros_like(v)
        for k in range(4):
            j = J[:, k]
            for b, name in enumerate(names):
                sel = (j == b) & (W[:, k] > 0)
                if not sel.any():
                    continue
                R = pose.get(name, np.eye(3))
                p = pivots[b]
                out[sel] += W[sel, k, None] * ((v[sel] - p) @ R.T + p)
        new = np.linalg.norm(out[E[:, 0]] - out[E[:, 1]], axis=1)
        worst = np.maximum(worst, (new - rest) / height)
    dom = np.array([names[J[i, np.argmax(W[i])]] for i in range(len(v))])
    bad = np.where(worst > limit)[0]
    print(f"{path.stem}: {len(bad)} arestas esticam > {limit:.0%} da altura (pior {worst.max():.1%})")
    if not len(bad):
        return 0
    # agrupa por par de ossos
    groups = {}
    for e in bad:
        a, b = E[e]
        key = " / ".join(sorted({dom[a], dom[b]}))
        groups.setdefault(key, []).append(e)
    for key, es in sorted(groups.items(), key=lambda kv: -max(worst[kv[1]])):
        mid = (v[E[es, 0]] + v[E[es, 1]]) / 2
        P = (mid - base) / ext
        c = P.mean(0)
        print(f"   {key:22s} {len(es):4d}  pior {worst[es].max():5.1%}  em x={abs(P[:, 0]).min():.2f}..{abs(P[:, 0]).max():.2f}"
              f" y={P[:, 1].min():.2f}..{P[:, 1].max():.2f} z={P[:, 2].min():.2f}..{P[:, 2].max():.2f}")
    return len(bad)


if __name__ == "__main__":
    names = sys.argv[1:]
    paths = [RIGGED / f"{n}.glb" for n in names] if names else sorted(RIGGED.glob("*.glb"))
    for p in paths:
        check(p)
