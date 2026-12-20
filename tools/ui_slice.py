"""Recorta folhas de UI geradas pelo GPT (docs/UI_ARTE.md).

Uso:
    python tools/ui_slice.py assets/ui/raw/<lote> assets/ui/<lote> [--size 256] [--pad 8] [--min 900] [--join 2]

Para cada PNG/JPG/WEBP em <entrada>:
  * tira o fundo (usa o alfa se a imagem já for transparente; senão remove a cor da borda,
    branco ou xadrez cinza, por inundação a partir das bordas, sem comer o branco de dentro);
  * acha cada item (componentes conectados no alfa) e ignora sujeira menor que --min pixels;
  * apara, centraliza num quadrado com --pad de folga e redimensiona para --size;
  * salva <saída>/<folha>_<nn>.png em ordem de leitura (linha a linha, da esquerda para a direita)
    e uma prévia numerada <saída>/_preview.png.
Peças de 9-slice (molduras) saem no tamanho real, sem quadrado: use --keep para isso.
"""
import argparse
import os
import sys

import numpy as np
from PIL import Image, ImageDraw
from scipy import ndimage


def remove_background(img: Image.Image, tol: int) -> Image.Image:
    rgba = np.array(img.convert("RGBA")).astype(np.int16)
    alpha = rgba[..., 3]
    if (alpha < 250).mean() > 0.05:
        return img.convert("RGBA")  # já tem transparência
    rgb = rgba[..., :3]
    h, w = alpha.shape
    border = np.concatenate([rgb[0], rgb[-1], rgb[:, 0], rgb[:, -1]])
    # Cores de fundo: as mais comuns na borda (branco, ou as duas do xadrez).
    keys, counts = np.unique((border // 8), axis=0, return_counts=True)
    bg_colors = keys[np.argsort(-counts)[:3]] * 8 + 4
    near = np.zeros((h, w), bool)
    for c in bg_colors:
        near |= (np.abs(rgb - c).max(axis=2) <= tol)
    # Só o fundo ligado à borda (o branco dentro do desenho fica).
    labels, _ = ndimage.label(near)
    edge_labels = set(np.unique(np.concatenate([labels[0], labels[-1], labels[:, 0], labels[:, -1]]))) - {0}
    bg = np.isin(labels, list(edge_labels))
    out = rgba.copy()
    out[..., 3] = np.where(bg, 0, 255)
    # Borda suave: 1 px de transição.
    soft = ndimage.binary_dilation(~bg) & bg
    out[..., 3][soft] = 0
    return Image.fromarray(out.astype(np.uint8), "RGBA")


def items(img: Image.Image, min_px: int, join: int, split: int = 0, grid: tuple | None = None):
    alpha = np.array(img)[..., 3] > 24
    if grid:
        # Folha em grade: cada pedaço solto vai para o item da célula onde está o centro dele.
        cols, rows = grid
        pieces, n = ndimage.label(alpha)
        labels = np.zeros_like(pieces)
        h, w = alpha.shape
        for i, (cy, cx) in enumerate(ndimage.center_of_mass(alpha, pieces, range(1, n + 1)), start=1):
            cell = int(min(cy * rows // h, rows - 1)) * cols + int(min(cx * cols // w, cols - 1)) + 1
            labels[pieces == i] = cell
    elif split > 0:
        # Itens encostados: encolhe para separar, rotula e devolve cada pixel ao item mais próximo.
        core = ndimage.binary_erosion(alpha, iterations=split)
        labels, n = ndimage.label(core)
        sizes = ndimage.sum(core, labels, range(1, n + 1))
        for i, sz in enumerate(sizes, start=1):
            if sz < min_px / 4:
                labels[labels == i] = 0
        _, (iy, ix) = ndimage.distance_transform_edt(labels == 0, return_indices=True)
        labels = np.where(alpha, labels[iy, ix], 0)
    else:
        # Junta pedaços próximos do mesmo item (brilhos soltos, estrelinhas).
        joined = ndimage.binary_dilation(alpha, iterations=join) if join > 0 else alpha
        labels, n = ndimage.label(joined)
        labels = np.where(alpha, labels, 0)
    boxes = []
    for i, sl in enumerate(ndimage.find_objects(labels), start=1):
        if sl is None:
            continue
        mask = labels[sl] == i
        if mask.sum() < min_px:
            continue
        boxes.append((sl[0].start, sl[1].start, sl[0].stop, sl[1].stop, i))
    # Ordem de leitura: agrupa por linha (centro vertical) e ordena por x.
    boxes.sort(key=lambda b: (b[0] + b[2]) / 2)
    rows, current = [], []
    for b in boxes:
        if current and (b[0] + b[2]) / 2 - (current[-1][0] + current[-1][2]) / 2 > (b[2] - b[0]) * 0.5:
            rows.append(current)
            current = []
        current.append(b)
    if current:
        rows.append(current)
    ordered = []
    for row in rows:
        ordered.extend(sorted(row, key=lambda b: b[1]))
    return ordered, labels


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("src")
    ap.add_argument("dst")
    ap.add_argument("--size", type=int, default=256)
    ap.add_argument("--pad", type=int, default=8)
    ap.add_argument("--min", type=int, default=900)
    ap.add_argument("--tol", type=int, default=28)
    ap.add_argument("--join", type=int, default=2, help="px para juntar pedaços soltos do mesmo item")
    ap.add_argument("--split", type=int, default=0, help="px de erosão para separar itens encostados")
    ap.add_argument("--grid", default=None, help="folha em grade, ex.: 6x4 (colunas x linhas)")
    ap.add_argument("--keep", action="store_true", help="não quadra nem redimensiona (molduras 9-slice)")
    args = ap.parse_args()
    os.makedirs(args.dst, exist_ok=True)
    outputs = []
    for name in sorted(os.listdir(args.src)):
        if not name.lower().endswith((".png", ".jpg", ".jpeg", ".webp")):
            continue
        sheet = os.path.splitext(name)[0]
        img = remove_background(Image.open(os.path.join(args.src, name)), args.tol)
        grid = tuple(int(v) for v in args.grid.lower().split("x")) if args.grid else None
        found, labels = items(img, args.min, args.join, args.split, grid)
        for k, (y0, x0, y1, x1, lab) in enumerate(found, start=1):
            arr = np.array(img)[y0:y1, x0:x1].copy()
            arr[..., 3] = np.where(labels[y0:y1, x0:x1] == lab, arr[..., 3], 0)  # só o próprio item
            piece = Image.fromarray(arr, "RGBA")
            if not args.keep:
                side = max(piece.size) + args.pad * 2
                square = Image.new("RGBA", (side, side), (0, 0, 0, 0))
                square.paste(piece, ((side - piece.width) // 2, (side - piece.height) // 2))
                piece = square.resize((args.size, args.size), Image.LANCZOS)
            path = os.path.join(args.dst, f"{sheet}_{k:02d}.png")
            piece.save(path)
            outputs.append(path)
    if not outputs:
        print("nenhum item encontrado", file=sys.stderr)
        return 1
    # Prévia numerada sobre xadrez.
    cell = 160
    cols = 8
    rows = (len(outputs) + cols - 1) // cols
    preview = Image.new("RGBA", (cols * cell, rows * (cell + 22)), (40, 42, 60, 255))
    draw = ImageDraw.Draw(preview)
    for i, path in enumerate(outputs):
        im = Image.open(path)
        im.thumbnail((cell - 12, cell - 12))
        x, y = (i % cols) * cell, (i // cols) * (cell + 22)
        for cy in range(0, cell, 16):
            for cx in range(0, cell, 16):
                if (cx // 16 + cy // 16) % 2 == 0:
                    draw.rectangle([x + cx, y + cy, x + cx + 15, y + cy + 15], fill=(58, 60, 80, 255))
        preview.alpha_composite(im, (x + (cell - im.width) // 2, y + (cell - im.height) // 2))
        draw.text((x + 6, y + cell + 4), os.path.basename(path), fill=(255, 230, 150, 255))
    preview.save(os.path.join(args.dst, "_preview.png"))
    print(f"{len(outputs)} itens -> {args.dst}")
    return 0


if __name__ == "__main__":
    sys.exit(main())
