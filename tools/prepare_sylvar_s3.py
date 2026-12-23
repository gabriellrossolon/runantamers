"""Gera assets/Sylvar_Adulto.glb a partir do original sylvar_s3.glb, sem alterar os demais rigs."""
from pathlib import Path
import subprocess
import sys

import rig_auto as rig
import rig_check


def main():
    root = Path(__file__).resolve().parents[1]
    stage = root / "temp" / "sylvar-stage3"
    stage.mkdir(parents=True, exist_ok=True)
    name = "Sylvar_Adulto"
    source = root / "assets" / "creatures" / "sylvar_s3.glb"
    mesh = stage / f"{name}.glb"
    subprocess.run([sys.executable, root / "tools" / "meshy_decimate.py", source, mesh, "9000"], check=True)
    rig.SRC = rig.PREVIEW = stage
    rig.DST = root / "assets"
    # A galhada passa por cima das costas. O corte pela altura prende todos os
    # galhos à cabeça. A cauda começa depois do último casco traseiro.
    rig.spec(name, dict(Crown=(0, .59, -.29), Foot=(.135, .34, -.24),
                        Rear=(.14, .34, .13), Tail=(0, .48, .21)),
             rig.tail(.252, .045, soft=.105),
             rig.legs(.345, .02, split=-.05, soft=.035),
             rig.top(.545, .135))
    rig.rig(name)
    if rig_check.check(rig.DST / mesh.name):
        raise SystemExit("Revisar as arestas antes de enviar ao Roblox.")


if __name__ == "__main__":
    main()
