"""Monta as imagens finais da UI (docs/UI_ARTE.md) a partir dos recortes de tools/ui_slice.py.

Uso: python tools/ui_atlas.py
Saída em assets/ui/final/:
  * icons_<n>.png  folhas 1024x1024 com 16 ícones de 256 px (4x4), na ordem de ICONS;
  * frame_<Nome>.png  molduras para 9-slice (lado maior <= 1024);
  * manifest.json  nome -> folha/célula ou moldura + SliceCenter calculado.
Depois do upload, os IDs vão para src/shared/Config/UiArt.luau.
"""
import json
import os

import numpy as np
from PIL import Image

ROOT = os.path.join(os.path.dirname(__file__), "..", "assets", "ui")
OUT = os.path.join(ROOT, "final")

ICONS = [
    # lote 2 (HUD)
    ("lote2/icones", ["Coin", "Gear", "Close", "Check", "Plus", "Lock", "Unlock", "Heart", "Power", "Up", "Down",
                      "XpStar", "Barn", "Bag", "Trophy", "Book", "Spell", "Dodge", "Shield", "Crown", "Hourglass",
                      "Sparkle", "Paw", "Sign"]),
    # lote 4 (raridades e selos; o 07 é a faixa, vai como moldura)
    ("lote4/selos", ["RarityCommon", "RarityUncommon", "RarityRare", "RarityEpic", "RarityLegendary", "RaritySecret",
                     None, "Medal", "Bubble", "StarFrame"]),
    # lote 5 (árvore do Domador)
    ("lote5/arvore", ["BranchTamer", "Vigor", "Breath", "Pockets", "Study", "Stone", "BranchTeam", "Claws", "Hide",
                      "Instinct", "Rest", "Focus", "BranchArcane", "Sharp", "Overload", "Mercy"]),
    # lote 3 (comidas: linha = tipo, coluna = qualidade; nome = "Food_" .. Id do item em Config.Food)
    ("lote3/comidas", ["Food_Veg1", "Food_Veg2", "Food_Veg3", "Food_Veg4",
                       "Food_Meat1", "Food_Meat2", "Food_Meat3", "Food_Meat4",
                       "Food_Sweet1", "Food_Sweet2", "Food_Sweet3", "Food_Sweet4"]),
]

FRAMES = {
    "ButtonGreen": "lote1/botoes_01", "ButtonRed": "lote1/botoes_02", "ButtonGold": "lote1/botoes_03",
    "ButtonBlue": "lote1/botoes_04", "ButtonPurple": "lote1/botoes_05", "ButtonGray": "lote1/botoes_06",
    "BarFrame": "lote1/botoes_07", "BarFill": "lote1/botoes_08",
    "Panel": "lote1/paineis_01", "Header": "lote1/paineis_02", "Card": "lote1/paineis_03",
    "Slot": "lote1/paineis_04", "Pill": "lote1/paineis_05", "Ribbon": "lote4_keep/selos_07",
}


def slice_center(img: Image.Image):
    """Retângulo do meio que estica: fora dele ficam os cantos chanfrados e o aro."""
    a = np.array(img)
    alpha = a[..., 3] > 40
    h, w = alpha.shape
    ys, xs = np.nonzero(alpha)
    top, bottom, left, right = ys.min(), ys.max(), xs.min(), xs.max()
    # Chanfro: onde a silhueta começa na linha do topo (2 px para dentro).
    row = np.nonzero(alpha[top + 2])[0]
    chamfer = max(row.min() - left, 0) if len(row) else 0
    # Aro: no meio da altura, do começo da silhueta até o fim da faixa clara/escura da borda.
    lum = a[..., :3].mean(axis=2)
    mid = lum[(top + bottom) // 2, left:(left + right) // 2]
    dark_inside = np.nonzero(mid < 45)[0]
    rim = 0
    if len(dark_inside):
        # pula o contorno escuro externo (primeiros px) e acha o interior escuro
        start = next((i for i in dark_inside if i > 12), None)
        rim = start if start is not None else 0
    if rim == 0:
        rim = int(min(h, w) * 0.18)
    m = int(chamfer + rim * 0.6 + 4)
    mx = min(m, w // 2 - 2)
    my = min(m, h // 2 - 2)
    return [int(mx), int(my), int(w - mx), int(h - my)]


def main():
    os.makedirs(OUT, exist_ok=True)
    manifest = {"icons": {}, "frames": {}}
    sheet, cell = None, 0
    sheets = 0

    def flush():
        nonlocal sheet
        if sheet is not None:
            sheet.save(os.path.join(OUT, f"icons_{sheets}.png"))
            sheet = None

    for prefix, names in ICONS:
        for i, name in enumerate(names, start=1):
            if name is None:
                continue
            if sheet is None or cell == 16:
                flush()
                sheets += 1
                sheet = Image.new("RGBA", (1024, 1024), (0, 0, 0, 0))
                cell = 0
            icon = Image.open(os.path.join(ROOT, f"{prefix}_{i:02d}.png")).convert("RGBA").resize((256, 256), Image.LANCZOS)
            x, y = (cell % 4) * 256, (cell // 4) * 256
            sheet.paste(icon, (x, y))
            manifest["icons"][name] = {"Sheet": sheets, "Offset": [x, y], "Size": [256, 256]}
            cell += 1
    flush()

    for name, src in FRAMES.items():
        img = Image.open(os.path.join(ROOT, f"{src}.png")).convert("RGBA")
        scale = min(1.0, 1024 / max(img.size))
        if scale < 1:
            img = img.resize((round(img.width * scale), round(img.height * scale)), Image.LANCZOS)
        img.save(os.path.join(OUT, f"frame_{name}.png"))
        manifest["frames"][name] = {"Size": list(img.size), "Slice": slice_center(img)}

    with open(os.path.join(OUT, "manifest.json"), "w", encoding="utf-8") as f:
        json.dump(manifest, f, indent=1)
    print(f"{sheets} folhas de ícones, {len(FRAMES)} molduras -> {OUT}")


if __name__ == "__main__":
    main()
