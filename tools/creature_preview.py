"""Prévia rápida de GLBs de criatura (sem Blender): 3 vistas (frente, lado, 3/4) por splat de pontos com
z-buffer + estatísticas (triângulos, textura, proporções). Serve para identificar a forma do bicho (quadrúpede,
bípede, flutuante) e conferir orientação antes de decimar/rigar.

uso: python tools/creature_preview.py <saida.png> <a.glb> [b.glb ...]
"""
import sys
from pathlib import Path
import numpy as np
import trimesh
from PIL import Image, ImageDraw

CELL = 260


def load(path):
    scene = trimesh.load(path, force="scene")
    meshes = list(scene.dump())
    pts, cols, nrms = [], [], []
    tris = 0
    texinfo = []
    for m in meshes:
        tris += len(m.faces)
        n = min(len(m.faces), 120000)
        idx = np.random.default_rng(0).choice(len(m.faces), n, replace=False) if len(m.faces) > n else np.arange(len(m.faces))
        per = max(1, 250000 // max(1, n) // max(1, len(meshes)))
        samples, fi = trimesh.sample.sample_surface(trimesh.Trimesh(m.vertices, m.faces[idx], process=False), n * per, seed=0)
        fi = idx[fi]
        c = np.full((len(samples), 3), 180.0)
        vis = m.visual
        try:
            if hasattr(vis, "uv") and vis.uv is not None and vis.material.baseColorTexture is not None:
                tex = np.asarray(vis.material.baseColorTexture.convert("RGB"), np.float32)
                texinfo.append(f"{tex.shape[1]}x{tex.shape[0]}")
                # baricêntrico aproximado: UV do vértice mais próximo da face
                f = m.faces[fi]
                d = np.stack([np.linalg.norm(m.vertices[f[:, k]] - samples, axis=1) for k in range(3)], 1)
                w = 1 / np.maximum(d, 1e-6); w /= w.sum(1, keepdims=True)
                uv = (vis.uv[f] * w[..., None]).sum(1)
                h, wd = tex.shape[:2]
                x = np.clip((uv[:, 0] % 1) * (wd - 1), 0, wd - 1).astype(int)
                y = np.clip((1 - uv[:, 1] % 1) * (h - 1), 0, h - 1).astype(int)
                c = tex[y, x]
            elif hasattr(vis, "face_colors"):
                c = vis.face_colors[fi, :3].astype(np.float32)
        except Exception:
            pass
        pts.append(samples); cols.append(c); nrms.append(m.face_normals[fi])
    return np.concatenate(pts), np.concatenate(cols), np.concatenate(nrms), tris, texinfo


def view(P, C, N, yaw, size):
    a = np.radians(yaw)
    R = np.array([[np.cos(a), 0, np.sin(a)], [0, 1, 0], [-np.sin(a), 0, np.cos(a)]])
    Q = P @ R.T; NN = N @ R.T
    lo, hi = Q.min(0), Q.max(0)
    span = max(hi[0] - lo[0], hi[1] - lo[1]) * 1.08
    cx, cy = (lo[0] + hi[0]) / 2, (lo[1] + hi[1]) / 2
    px = ((Q[:, 0] - cx) / span + .5) * (size - 1)
    py = (.5 - (Q[:, 1] - cy) / span) * (size - 1)
    xi, yi = px.astype(int), py.astype(int)
    # câmera olha para -Z (vê o lado +Z): maior z fica na frente
    order = np.argsort(Q[:, 2])
    img = np.full((size, size, 3), 40, np.float32)
    light = np.clip(NN @ np.array([.3, .6, .75]) / np.linalg.norm([.3, .6, .75]), 0, 1) * .6 + .45
    shade = C * light[:, None]
    for r in (0, 1):
        img[np.clip(yi[order] + r, 0, size - 1), np.clip(xi[order], 0, size - 1)] = shade[order]
        img[np.clip(yi[order], 0, size - 1), np.clip(xi[order] + r, 0, size - 1)] = shade[order]
    return np.clip(img, 0, 255).astype(np.uint8)


def main():
    out, files = sys.argv[1], sys.argv[2:]
    rows = []
    for f in files:
        P, C, N, tris, tex = load(f)
        ext = np.ptp(P, 0)
        P = P - (P.min(0) + P.max(0)) / 2
        # glTF: frente costuma ser +Z (Meshy). Vistas: +Z (frente), +X (lado), 3/4.
        tiles = [view(P, C, N, yaw, CELL) for yaw in (0, 90, 35)]
        row = Image.new("RGB", (CELL * 3, CELL + 34), (25, 25, 30))
        for i, t in enumerate(tiles):
            row.paste(Image.fromarray(t), (i * CELL, 34))
        d = ImageDraw.Draw(row)
        d.text((6, 4), f"{Path(f).stem}   tris={tris:,}  tex={','.join(tex) or '-'}", fill=(255, 255, 255))
        d.text((6, 18), f"ext X={ext[0]:.2f} Y={ext[1]:.2f} Z={ext[2]:.2f}  (frente / lado / 3-4)", fill=(190, 190, 190))
        rows.append(row)
        print(Path(f).stem, tris, tex, np.round(ext, 3), flush=True)
    sheet = Image.new("RGB", (CELL * 3, sum(r.height for r in rows)))
    y = 0
    for r in rows:
        sheet.paste(r, (0, y)); y += r.height
    sheet.save(out)


if __name__ == "__main__":
    main()
