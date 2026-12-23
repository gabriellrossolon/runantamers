"""Reduz GLBs do Meshy para uso no Roblox: decimação só da geometria + atlas UV novo (xatlas, com padding)
+ rebake da cor a partir da textura original (1024). Evita as manchas que a decimação com textura criava
(o atlas do Meshy não tem padding e as ilhas vazavam umas nas outras).

Fluxo das criaturas:
  1. Meshy -> assets/creatures/<arquivo>.glb
  2. python tools/meshy_decimate.py assets/creatures/<arquivo>.glb assets/creatures/roblox/<Especie>.glb 6000
  3. Upload (Open Cloud, pasta assets/ aprovada no Assistant -> Permissões MCP), inserir no Studio,
     virar Model "<Especie>" com PrimaryPart "Body" (MeshPart + SurfaceAppearance), pivô na base
     (Body.PivotOffset; CreatureVisual.asset também força), frente -Z, em ReplicatedStorage/Assets/Creatures.

Dependências: pip install pymeshlab trimesh pillow numpy scipy xatlas
uso: python meshy_decimate.py <entrada.glb> <saida.glb> <alvo_triangulos>
"""
import sys
import numpy as np
import pymeshlab
import trimesh
import xatlas
from PIL import Image
from scipy.spatial import cKDTree
from scipy import ndimage

src, dst, target = sys.argv[1], sys.argv[2], int(sys.argv[3])
RES = 1024

orig = list(trimesh.load(src, force="scene").dump())[0]
OV, OF, OUV = np.asarray(orig.vertices), np.asarray(orig.faces), np.asarray(orig.visual.uv)
otex = np.asarray(orig.visual.material.baseColorTexture.convert("RGB"), dtype=np.float32)
th, tw = otex.shape[:2]
onorm = orig.face_normals

# 1) geometry-only decimation
ms = pymeshlab.MeshSet()
ms.add_mesh(pymeshlab.Mesh(vertex_matrix=OV.astype(np.float64), face_matrix=OF.astype(np.int32)))
ms.meshing_merge_close_vertices()
ms.meshing_decimation_quadric_edge_collapse(targetfacenum=target, qualitythr=0.5, preservenormal=True,
                                            optimalplacement=True, planarquadric=True, autoclean=True)
dm = ms.current_mesh()
DV, DF = dm.vertex_matrix(), dm.face_matrix()

# 2) new atlas
atlas = xatlas.Atlas()
atlas.add_mesh(DV.astype(np.float32), DF.astype(np.uint32))
po = xatlas.PackOptions(); po.resolution = RES; po.padding = 4; po.bilinear = True
atlas.generate(pack_options=po)
vmap, NF, NUV = atlas[0]
NV = DV[vmap]

# 3) dense samples of original surface -> (pos, uv, normal)
rng = np.random.default_rng(0)
# Malhas gigantes (2M+ tris) já são densas: menos amostras por face cabem na memória sem perder detalhe.
per = int(np.clip(4_000_000 // len(OF), 2, 12))
r1, r2 = rng.random((len(OF) * per, 1)), rng.random((len(OF) * per, 1))
s = np.sqrt(r1); a, b, c = 1 - s, s * (1 - r2), s * r2
fi = np.repeat(np.arange(len(OF)), per)
tri = OF[fi]
spos = a * OV[tri[:, 0]] + b * OV[tri[:, 1]] + c * OV[tri[:, 2]]
suv = a * OUV[tri[:, 0]] + b * OUV[tri[:, 1]] + c * OUV[tri[:, 2]]
snrm = onorm[fi]
# include vertices/centroids too
tree = cKDTree(spos)

# 4) rasterize new atlas
img = np.zeros((RES, RES, 3), np.float32)
mask = np.zeros((RES, RES), bool)
nnorm = trimesh.Trimesh(NV, NF, process=False).face_normals
px_all, py_all, P_all, N_all = [], [], [], []
for f_i, f in enumerate(NF):
    uv = NUV[f] * RES  # pixel space, v up
    uv = np.column_stack([uv[:, 0], RES - uv[:, 1]])
    x0, y0 = np.floor(uv.min(0)).astype(int); x1, y1 = np.ceil(uv.max(0)).astype(int)
    xs, ys = np.meshgrid(np.arange(max(x0, 0), min(x1, RES - 1) + 1), np.arange(max(y0, 0), min(y1, RES - 1) + 1))
    p = np.column_stack([xs.ravel() + 0.5, ys.ravel() + 0.5])
    A, B, C = uv
    m = np.array([[B[0] - A[0], C[0] - A[0]], [B[1] - A[1], C[1] - A[1]]])
    if abs(np.linalg.det(m)) < 1e-12:
        continue
    lb = np.linalg.solve(m, (p - A).T).T
    w1, w2 = lb[:, 0], lb[:, 1]; w0 = 1 - w1 - w2
    e = -0.02  # little overdraw covers edge texels
    ok = (w0 >= e) & (w1 >= e) & (w2 >= e)
    if not ok.any():
        continue
    w = np.column_stack([w0, w1, w2])[ok]
    P = w @ NV[f]
    px_all.append(xs.ravel()[ok]); py_all.append(ys.ravel()[ok]); P_all.append(P)
    N_all.append(np.repeat(nnorm[f_i][None], len(P), 0))
px = np.concatenate(px_all); py = np.concatenate(py_all); P = np.concatenate(P_all); N = np.concatenate(N_all)

K = 8
d, idx = tree.query(P, k=K, workers=-1)
dots = np.einsum("nkj,nj->nk", snrm[idx], N)
choice = np.argmax(dots > 0.2, axis=1)  # first neighbour facing the same way, else nearest
choice[~(dots > 0.2).any(1)] = 0
best = idx[np.arange(len(idx)), choice]
uvs = suv[best]
tx = np.clip(uvs[:, 0] % 1.0 * (tw - 1), 0, tw - 1)
ty = np.clip((1 - uvs[:, 1] % 1.0) * (th - 1), 0, th - 1)
x0 = np.floor(tx).astype(int); y0 = np.floor(ty).astype(int)
x1 = np.minimum(x0 + 1, tw - 1); y1 = np.minimum(y0 + 1, th - 1)
fx = (tx - x0)[:, None]; fy = (ty - y0)[:, None]
col = (otex[y0, x0] * (1 - fx) * (1 - fy) + otex[y0, x1] * fx * (1 - fy)
       + otex[y1, x0] * (1 - fx) * fy + otex[y1, x1] * fx * fy)
img[py, px] = col
mask[py, px] = True

# 5) dilate into empty texels (no bleeding at mip levels)
for _ in range(16):
    grown = ndimage.binary_dilation(mask)
    ring = grown & ~mask
    if not ring.any():
        break
    acc = np.zeros_like(img); cnt = np.zeros((RES, RES), np.float32)
    for dy in (-1, 0, 1):
        for dx in (-1, 0, 1):
            sm = np.roll(np.roll(mask, dy, 0), dx, 1)
            si = np.roll(np.roll(img, dy, 0), dx, 1)
            acc += si * sm[..., None]; cnt += sm
    img[ring] = acc[ring] / np.maximum(cnt[ring], 1)[:, None]
    mask = grown
img[~mask] = img[mask].mean(0)

tex = Image.fromarray(np.clip(img, 0, 255).astype(np.uint8))
out = trimesh.Trimesh(vertices=NV, faces=NF, process=False)
out.visual = trimesh.visual.TextureVisuals(uv=NUV, material=trimesh.visual.material.PBRMaterial(
    name="Body", baseColorTexture=tex, metallicFactor=0.0, roughnessFactor=0.85))
out.fix_normals()
trimesh.Scene(out).export(dst)
print(f"{src.split('/')[-1]}: {len(OF)} -> {len(NF)} tris, {len(NV)} verts, orig tex {tw}x{th}")
