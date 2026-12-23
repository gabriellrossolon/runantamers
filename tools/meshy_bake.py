"""Versão de qualidade do meshy_decimate.py (teste no Bark, 21/12/2026: "a textura piorou em relação ao original").

O que o meshy_decimate perdia e este recupera:
  * normal map: o Meshy manda cor + normal + metal/rugosidade; o decimate só levava a cor. Aqui o relevo do
    modelo original (geometria de ~1M de triângulos + o normal map dele) é assado no espaço tangente da malha leve;
  * rugosidade/metal (RoughnessMap e MetalnessMap do SurfaceAppearance);
  * normais suaves sem costura: calculadas na malha soldada, antes do atlas duplicar vértices nas bordas de UV;
  * cor sem serrilhado: cada texel é a média de 2x2 amostras (supersampling).
Alvo de triângulos mais alto (padrão 15000; o Roblox aceita até 20k por MeshPart).

Saída: o GLB (cor + normal + metal/rugosidade no material) e os PNGs soltos em assets/creatures/maps/<Nome>_*.png
(o upload de Model só traz a cor; os outros mapas sobem como imagem e o install_creatures liga no SurfaceAppearance).

uso: python tools/meshy_bake.py <entrada.glb> <saida.glb> [alvo_triangulos]
"""
import sys
from pathlib import Path

import numpy as np
import pymeshlab
import trimesh
import xatlas
from PIL import Image
from scipy import ndimage
from scipy.spatial import cKDTree

src, dst = sys.argv[1], sys.argv[2]
target = int(sys.argv[3]) if len(sys.argv) > 3 else 15000
RES = 1024  # limite de textura do Roblox
SS = 2  # supersampling por eixo
R2 = RES * SS
name = Path(dst).stem
MAPS = Path(__file__).resolve().parent.parent / "assets/creatures/maps"


def unit(v):
    return v / np.maximum(np.linalg.norm(v, axis=-1, keepdims=True), 1e-12)


def tex_array(img, mode):
    return None if img is None else np.asarray(img.convert(mode), dtype=np.float32)


def bilinear(tex, uv):
    h, w = tex.shape[:2]
    tx = np.clip(uv[:, 0] % 1.0 * (w - 1), 0, w - 1)
    ty = np.clip((1 - uv[:, 1] % 1.0) * (h - 1), 0, h - 1)
    x0 = np.floor(tx).astype(np.int32); y0 = np.floor(ty).astype(np.int32)
    x1 = np.minimum(x0 + 1, w - 1); y1 = np.minimum(y0 + 1, h - 1)
    fx = (tx - x0)[:, None]; fy = (ty - y0)[:, None]
    t = tex if tex.ndim == 3 else tex[..., None]
    out = t[y0, x0] * (1 - fx) * (1 - fy) + t[y0, x1] * fx * (1 - fy) + t[y1, x0] * (1 - fx) * fy + t[y1, x1] * fx * fy
    return out


def face_tangents(V, F, UV, N):
    """Tangente (por face) a partir das derivadas de UV, ortogonal à normal da face, e o sinal da bitangente."""
    v0, v1, v2 = V[F[:, 0]], V[F[:, 1]], V[F[:, 2]]
    t0, t1, t2 = UV[F[:, 0]], UV[F[:, 1]], UV[F[:, 2]]
    e1, e2 = v1 - v0, v2 - v0
    d1, d2 = t1 - t0, t2 - t0
    det = d1[:, 0] * d2[:, 1] - d2[:, 0] * d1[:, 1]
    r = np.where(np.abs(det) > 1e-12, 1 / np.where(det == 0, 1, det), 0)[:, None]
    T = (e1 * d2[:, 1:2] - e2 * d1[:, 1:2]) * r
    B = (e2 * d1[:, 0:1] - e1 * d2[:, 0:1]) * r
    T = unit(T - N * np.einsum("ij,ij->i", T, N)[:, None])
    sign = np.where(np.einsum("ij,ij->i", np.cross(N, T), B) < 0, -1.0, 1.0)
    return T, sign


# ---------------------------------------------------------------- original (alta)
orig = list(trimesh.load(src, force="scene").dump())[0]
OV, OF, OUV = np.asarray(orig.vertices), np.asarray(orig.faces), np.asarray(orig.visual.uv)
mat = orig.visual.material
ocol = tex_array(mat.baseColorTexture, "RGB")
onrm = tex_array(getattr(mat, "normalTexture", None), "RGB")
omr = tex_array(getattr(mat, "metallicRoughnessTexture", None), "RGB")
OVN = np.asarray(orig.vertex_normals)
OFN = np.asarray(orig.face_normals)
oT, osign = face_tangents(OV, OF, OUV, OFN)

# Amostras densas na superfície original: posição, cor, normal detalhada (vértice suave + normal map), metal/rugosidade.
rng = np.random.default_rng(0)
per = int(np.clip(5_000_000 // len(OF), 2, 12))
fi = np.repeat(np.arange(len(OF)), per)
r1, r2 = rng.random((len(fi), 1)), rng.random((len(fi), 1))
s = np.sqrt(r1); a, b, c = 1 - s, s * (1 - r2), s * r2
tri = OF[fi]
spos = a * OV[tri[:, 0]] + b * OV[tri[:, 1]] + c * OV[tri[:, 2]]
suv = a * OUV[tri[:, 0]] + b * OUV[tri[:, 1]] + c * OUV[tri[:, 2]]
sn = unit(a * OVN[tri[:, 0]] + b * OVN[tri[:, 1]] + c * OVN[tri[:, 2]])
scol = bilinear(ocol, suv).astype(np.float32)
if onrm is not None:
    tn = bilinear(onrm, suv) / 127.5 - 1  # glTF: OpenGL, +Y
    T = unit(oT[fi] - sn * np.einsum("ij,ij->i", oT[fi], sn)[:, None])
    B = np.cross(sn, T) * osign[fi][:, None]
    sdn = unit(T * tn[:, 0:1] + B * tn[:, 1:2] + sn * tn[:, 2:3]).astype(np.float32)
else:
    sdn = sn.astype(np.float32)
smr = bilinear(omr, suv).astype(np.float32) if omr is not None else None
del tri, a, b, c, r1, r2, s
tree = cKDTree(spos)
print(f"original: {len(OF)} tris, {len(spos)} amostras, mapas: cor{' normal' if onrm is not None else ''}{' metal/rug' if omr is not None else ''}")

# ---------------------------------------------------------------- malha leve
ms = pymeshlab.MeshSet()
ms.add_mesh(pymeshlab.Mesh(vertex_matrix=OV.astype(np.float64), face_matrix=OF.astype(np.int32)))
ms.meshing_merge_close_vertices()
ms.meshing_decimation_quadric_edge_collapse(targetfacenum=target, qualitythr=0.5, preservenormal=True,
                                            optimalplacement=True, planarquadric=True, autoclean=True)
dm = ms.current_mesh()
low = trimesh.Trimesh(dm.vertex_matrix(), dm.face_matrix(), process=False)
low.fix_normals()
DV, DF = np.asarray(low.vertices), np.asarray(low.faces)
DVN = np.asarray(low.vertex_normals)  # soldada: sem costura de sombreamento nas bordas do atlas

# Rosto com mais textura (dono, 22/12/2026: "detalhes pixelados"): o xatlas dá a cada ilha uma área
# proporcional à área 3D. Antes de passar a malha para ele, "amplia" a região do rosto com uma lupa radial
# monotônica (sem dobrar a malha): dentro de r1 tudo cresce FACE_ZOOM vezes, entre r1 e r2 volta a 1.
# Só o atlas vê a malha ampliada; o bake usa as posições reais. Rosto = média dos pixels bem escuros (olhos)
# virados para a frente (+z no GLB do Meshy; o importador do Roblox gira 180 graus).
FACE_ZOOM = 2.0
height = np.ptp(OV[:, 1])
dark = (scol.max(1) < 45) & (sn[:, 2] > 0.3)
if dark.sum() > 200:
    face = np.median(spos[dark], axis=0)
else:
    face = np.array([np.median(OV[:, 0]), OV[:, 1].min() + height * 0.65, OV[:, 2].max()])
r1 = height * 0.2
r2 = r1 * FACE_ZOOM * 1.6  # > FACE_ZOOM*r1: a faixa de transição comprime sem inverter
rel = DV - face
dist = np.maximum(np.linalg.norm(rel, axis=1), 1e-9)
# Raio novo f(d): Z*d até r1; reta de Z*r1 a r2 entre r1 e r2; d depois de r2. Contínua e crescente.
newd = np.where(dist < r1, FACE_ZOOM * dist,
                np.where(dist < r2, FACE_ZOOM * r1 + (dist - r1) * (r2 - FACE_ZOOM * r1) / (r2 - r1), dist))
AV = face + rel * (newd / dist)[:, None]
print(f"rosto em {np.round((face - OV.min(0)) / np.ptp(OV, 0), 2)} (fração da caixa), {int(dark.sum())} pixels de olho")

atlas = xatlas.Atlas()
atlas.add_mesh(AV.astype(np.float32), DF.astype(np.uint32))
po = xatlas.PackOptions(); po.resolution = RES; po.padding = 4; po.bilinear = True
atlas.generate(pack_options=po)
vmap, NF, NUV = atlas[0]
NF = NF.astype(np.int64)
NV, NN = DV[vmap], DVN[vmap]

# Tangente por vértice (média das faces), ortogonal à normal do vértice.
fT, fsign = face_tangents(NV, NF, NUV, unit(np.cross(NV[NF[:, 1]] - NV[NF[:, 0]], NV[NF[:, 2]] - NV[NF[:, 0]])))
VT = np.zeros_like(NV); VS = np.zeros(len(NV))
for k in range(3):
    np.add.at(VT, NF[:, k], fT)
    np.add.at(VS, NF[:, k], fsign)
VT = unit(VT - NN * np.einsum("ij,ij->i", VT, NN)[:, None])
VW = np.where(VS < 0, -1.0, 1.0)

# ---------------------------------------------------------------- rasterização (R2 x R2)
px_l, py_l, P_l, N_l, T_l, W_l = [], [], [], [], [], []
for f in NF:
    uv = NUV[f] * R2
    uv = np.column_stack([uv[:, 0], R2 - uv[:, 1]])
    x0, y0 = np.floor(uv.min(0)).astype(int); x1, y1 = np.ceil(uv.max(0)).astype(int)
    xs, ys = np.meshgrid(np.arange(max(x0, 0), min(x1, R2 - 1) + 1), np.arange(max(y0, 0), min(y1, R2 - 1) + 1))
    p = np.column_stack([xs.ravel() + 0.5, ys.ravel() + 0.5])
    A, Bv, C = uv
    m = np.array([[Bv[0] - A[0], C[0] - A[0]], [Bv[1] - A[1], C[1] - A[1]]])
    if abs(np.linalg.det(m)) < 1e-12:
        continue
    lb = np.linalg.solve(m, (p - A).T).T
    w1, w2 = lb[:, 0], lb[:, 1]; w0 = 1 - w1 - w2
    ok = (w0 >= -0.02) & (w1 >= -0.02) & (w2 >= -0.02)
    if not ok.any():
        continue
    w = np.column_stack([w0, w1, w2])[ok]
    px_l.append(xs.ravel()[ok]); py_l.append(ys.ravel()[ok])
    P_l.append(w @ NV[f]); N_l.append(w @ NN[f]); T_l.append(w @ VT[f]); W_l.append(w @ VW[f])
px = np.concatenate(px_l); py = np.concatenate(py_l)
P = np.concatenate(P_l); N = unit(np.concatenate(N_l)); T = np.concatenate(T_l); W = np.concatenate(W_l)
T = unit(T - N * np.einsum("ij,ij->i", T, N)[:, None])
Bt = np.cross(N, T) * np.where(W < 0, -1.0, 1.0)[:, None]
del px_l, py_l, P_l, N_l, T_l, W_l

# Para cada texel: a amostra original mais próxima virada para o mesmo lado (evita pegar a outra face de
# uma orelha fina ou de um braço encostado).
# Cor: a amostra mais próxima (nitidez). Relevo: média das vizinhas viradas para o mesmo lado, pesada pela
# distância (uma amostra só deixa o normal map pontilhado).
best = np.empty(len(P), np.int64)
dn = np.empty((len(P), 3), np.float32)
CH = 400_000
for i in range(0, len(P), CH):
    d, idx = tree.query(P[i:i + CH], k=8, workers=-1)
    dots = np.einsum("nkj,nj->nk", sn[idx], N[i:i + CH])
    good = dots > 0.2
    good[~good.any(1), 0] = True
    choice = np.argmax(good, axis=1)
    best[i:i + CH] = idx[np.arange(len(idx)), choice]
    wgt = good / (d + d[:, :1] * 0.5 + 1e-9)
    dn[i:i + CH] = unit(np.einsum("nk,nkj->nj", wgt, sdn[idx]))

col = scol[best]
tsn = np.column_stack([np.einsum("ij,ij->i", dn, T), np.einsum("ij,ij->i", dn, Bt), np.einsum("ij,ij->i", dn, N)])
tsn[:, 2] = np.maximum(tsn[:, 2], 0.05)
tsn = unit(tsn)
mr = smr[best] if smr is not None else None


def reduce(values, fill):
    """Grade R2 -> RES com média 2x2 (só texels cobertos) + dilatação nas bordas das ilhas."""
    ch = values.shape[1]
    acc = np.zeros((R2, R2, ch), np.float64); cov = np.zeros((R2, R2), np.float64)
    acc[py, px] = values; cov[py, px] = 1
    acc = acc.reshape(RES, SS, RES, SS, ch).sum((1, 3)); cov = cov.reshape(RES, SS, RES, SS).sum((1, 3))
    mask = cov > 0
    img = np.zeros((RES, RES, ch), np.float64)
    img[mask] = acc[mask] / cov[mask][:, None]
    for _ in range(16):
        grown = ndimage.binary_dilation(mask)
        ring = grown & ~mask
        if not ring.any():
            break
        a2 = np.zeros_like(img); cnt = np.zeros((RES, RES))
        for dy in (-1, 0, 1):
            for dx in (-1, 0, 1):
                sm = np.roll(np.roll(mask, dy, 0), dx, 1)
                a2 += np.roll(np.roll(img, dy, 0), dx, 1) * sm[..., None]; cnt += sm
        img[ring] = a2[ring] / np.maximum(cnt[ring], 1)[:, None]
        mask = grown
    img[~mask] = fill
    return img


color = reduce(col, col.mean(0))
nmap = reduce(tsn, np.array([0, 0, 1.0]))
nmap = unit(nmap)
nimg = Image.fromarray(np.clip((nmap * 0.5 + 0.5) * 255 + 0.5, 0, 255).astype(np.uint8))
cimg = Image.fromarray(np.clip(color + 0.5, 0, 255).astype(np.uint8))
if mr is not None:
    mrr = reduce(mr, mr.mean(0))
    mrimg = Image.fromarray(np.clip(mrr + 0.5, 0, 255).astype(np.uint8))
else:
    mrimg = Image.fromarray(np.full((RES, RES, 3), (0, 217, 0), np.uint8))  # rugosidade 0,85, sem metal

out = trimesh.Trimesh(vertices=NV, faces=NF, vertex_normals=NN, process=False)
out.visual = trimesh.visual.TextureVisuals(uv=NUV, material=trimesh.visual.material.PBRMaterial(
    name="Body", baseColorTexture=cimg, normalTexture=nimg, metallicRoughnessTexture=mrimg,
    metallicFactor=1.0, roughnessFactor=1.0))
trimesh.Scene(out).export(dst)

MAPS.mkdir(parents=True, exist_ok=True)
cimg.save(MAPS / f"{name}_color.png")
nimg.save(MAPS / f"{name}_normal.png")
rough = np.asarray(mrimg)[..., 1]; metal = np.asarray(mrimg)[..., 2]
Image.fromarray(rough).save(MAPS / f"{name}_rough.png")
Image.fromarray(metal).save(MAPS / f"{name}_metal.png")
print(f"{name}: {len(OF)} -> {len(NF)} tris, {len(NV)} verts; rug. média {rough.mean() / 255:.2f}, metal média {metal.mean() / 255:.2f}")
