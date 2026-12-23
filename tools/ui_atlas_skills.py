"""Monta as folhas dos ícones de poderes (docs/UI_ARTE.md, Lote 9) a partir de assets/ui/lote9.

Uso: python tools/ui_atlas_skills.py
Entrada: assets/ui/lote9/skill_NN.png, recortados da folha do GPT na ordem de IDS (falta = espaço vazio).
Saída: assets/ui/final/icons_skills_<n>.png (1024x1024, 16 ícones de 256 px) e skills_manifest.json.
Depois do upload, os IDs das folhas vão para src/shared/Config/UiArt.luau (Icons "Skill_<Id>").
"""
import json
import os

from PIL import Image

ROOT = os.path.join(os.path.dirname(__file__), "..", "assets", "ui")
OUT = os.path.join(ROOT, "final")

# Ordem da prompt do Lote 9. A folha v1 veio sem a Supernova: o arquivo dela entra quando chegar
# (assets/ui/lote9/supernova.png); os outros são skill_01..39 da folha v1.
IDS = ["Strike", "Claws", "PowerShot", "Volley", "Fan", "VenomShot", "LifeSeed",
       "BarkSkin", "ThornShell", "Snare", "ToxicCloud", "Bloom", "Harmony", "HunterMark", "PressureJet", "Curse",
       "Quake", "Fury", "Rockfall", "GiantWeb", "ToxicBurst", "Garden", "Symphony", "Tide", "DrainBeam",
       "Explosion", "Bombard",
       "RootBastion", "BloomFortress", "AncientHeart", "Earthquake", "Pestilence", "SilkCocoon", "SacredGrove",
       "GrandConcert", "WindDance", "SwiftTide", "VoidCollapse", "Supernova", "Moonfall"]
FILES = {id_: f"skill_{i + 1:02d}.png" for i, id_ in enumerate(IDS[:38])}
FILES["Moonfall"] = "skill_39.png"
FILES["Supernova"] = "supernova.png"


def main():
    manifest = {}
    sheets = []
    for i, id_ in enumerate(IDS):
        n, cell = divmod(i, 16)
        if cell == 0:
            sheets.append(Image.new("RGBA", (1024, 1024), (0, 0, 0, 0)))
        path = os.path.join(ROOT, "lote9", FILES[id_])
        x, y = (cell % 4) * 256, (cell // 4) * 256
        if os.path.exists(path):
            sheets[n].paste(Image.open(path).convert("RGBA").resize((256, 256), Image.LANCZOS), (x, y))
            manifest[id_] = {"Sheet": n + 1, "Offset": [x, y]}
        else:
            print("faltando:", id_)
    for n, sheet in enumerate(sheets):
        sheet.save(os.path.join(OUT, f"icons_skills_{n + 1}.png"))
    with open(os.path.join(OUT, "skills_manifest.json"), "w", encoding="utf-8") as f:
        json.dump(manifest, f, indent=1)
    print(f"{len(manifest)} ícones em {len(sheets)} folhas -> {OUT}")


if __name__ == "__main__":
    main()
