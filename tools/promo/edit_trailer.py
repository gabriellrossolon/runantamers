"""Monta um trailer vertical (1080x1920, 30 fps) a partir de clipes brutos + trilha.

Uso:  python edit_trailer.py <pasta_raw> <musica.wav> <logo.png> <saida.mp4>

Tudo que muda de um vídeo para outro está em SEGMENTS, TEXTS, FLASHES e END no topo.
Tempos em segundos na linha do tempo final (grade da música: 1 compasso = 2.4 s a 100 BPM).
Pipeline: (1) cada segmento vira um mp4 intermediário já graduado e no tamanho final;
(2) concatena; (3) sobrepõe textos (PNG feitos com Pillow, com "pop" de escala), flashes e
o final com logo; (4) junta a trilha.
Precisa de ffmpeg no PATH e Pillow.
"""
import os
import shutil
import subprocess
import sys

from PIL import Image, ImageDraw, ImageFilter, ImageFont

W, H, FPS = 1080, 1920, 30
FONT = "C:/Windows/Fonts/seguibl.ttf"  # Segoe UI Black
GOLD = (255, 211, 77)
WHITE = (255, 255, 255)
GRADE = "eq=contrast=1.07:saturation=1.12:gamma=0.98,vignette=PI/5"

# (clipe, início no clipe, duração na linha do tempo, opções)
# opções: speed (<1 = câmera lenta), zoom (ganho de escala ao longo do plano),
#         shake=(amplitude_px, duração_s), blur (sigma), dark (brilho negativo), black=True
# tr = (tipo de xfade, duração) da transição QUE ENTRA neste plano (padrão: dissolução de 0.3 s).
# Tipos úteis: fade, fadewhite, fadeblack, zoomin, circleopen, smoothleft, smoothup.
SEGMENTS = [
    ("04_mossy_gancho.mp4", 2.0, 2.4, dict(zoom=0.10)),
    ("02_portal.mp4", 7.0, 1.2, dict(zoom=0.06, tr=("zoomin", 0.35))),
    ("03_aerea.mp4", 4.5, 1.2, dict(zoom=0.05)),
    ("01_ovo.mp4", 12.0, 1.6, dict(zoom=0.08, tr=("circleopen", 0.4))),
    ("01_ovo.mp4", 15.2, 0.8, dict(shake=(10, 0.3), tr=("fadewhite", 0.25))),
    ("06_batalha_cine.mp4", 2.6, 1.2, dict(shake=(14, 0.3), zoom=0.06, tr=("smoothleft", 0.3))),
    ("06_batalha_cine.mp4", 4.9, 1.2, dict(zoom=0.06, tr=("fade", 0.25))),
    ("06_batalha_cine.mp4", 16.6, 1.2, dict(shake=(12, 0.3), tr=("fade", 0.25))),
    ("09_ascensao.mp4", 6.0, 1.2, dict(zoom=0.08, tr=("circleopen", 0.35))),
    ("07_domar.mp4", 4.6, 1.2, dict(shake=(8, 0.25), tr=("smoothleft", 0.3))),
    ("08_time_c.mp4", 1.7, 1.2, dict(zoom=0.05, tr=("smoothup", 0.3))),
    ("10_evo_jovem.mp4", 11.4, 1.2, dict(zoom=0.06, tr=("fadewhite", 0.35))),
    ("11_evo_adulto.mp4", 12.8, 1.2, dict(shake=(16, 0.35), zoom=0.08, tr=("fadewhite", 0.3))),
    (None, 0, 1.2, dict(black=True, tr=("fade", 0.45))),  # silêncio da trilha
    ("12_boss_revela.mp4", 1.8, 1.2, dict(shake=(18, 0.5), zoom=0.18, tr=("fade", 0.3))),
    ("13_boss_luta.mp4", 6.0, 1.2, dict(shake=(14, 0.3), zoom=0.06, tr=("zoomin", 0.25))),
    ("14_boss_luta2.mp4", 17.5, 1.2, dict(shake=(18, 0.35), tr=("fade", 0.2))),
    ("14_boss_luta2.mp4", 18.55, 1.2, dict(shake=(14, 0.3), tr=("fade", 0.2))),
    ("14_boss_luta2.mp4", 7.6, 1.2, dict(shake=(12, 0.3), zoom=0.06, tr=("fade", 0.2))),
    ("13_boss_luta.mp4", 19.6, 1.2, dict(shake=(20, 0.4), tr=("fadewhite", 0.2))),
    ("13_boss_luta.mp4", 8.2, 1.2, dict(shake=(14, 0.3), zoom=0.06, tr=("zoomin", 0.25))),
    ("13_boss_luta.mp4", 20.8, 1.2, dict(zoom=0.12, tr=("fade", 0.25))),
    # desfecho: o herói (Mossy Adulto) atrás da logo
    ("14_boss_luta2.mp4", 10.6, 5.9, dict(speed=0.75, blur=4, dark=0.1, zoom=0.06, tr=("fadewhite", 0.3))),
]

# (início, duração, linhas [(texto, tamanho, cor)], y do centro)
# Zonas seguras de reels: nada acima de ~12% (230 px) nem abaixo de ~80% (1530 px).
TEXTS = [
    (0.25, 2.05, [("UM MUNDO DE", 70, WHITE), ("CRIATURAS RÚNICAS", 92, GOLD)], 1320),
    (2.5, 2.2, [("EXPLORE", 156, GOLD)], 1350),
    (4.9, 2.2, [("CHOQUE SEU", 70, WHITE), ("RUNAN", 170, GOLD)], 1330),
    (7.3, 2.2, [("BATALHE", 156, GOLD)], 1350),
    (10.85, 1.1, [("ASCENDA", 156, GOLD)], 1350),
    (12.05, 1.1, [("DOME", 170, GOLD)], 1350),
    (13.25, 1.1, [("MONTE SEU", 70, WHITE), ("TIME", 170, GOLD)], 1330),
    (14.5, 2.2, [("EVOLUA", 170, GOLD)], 1350),
    (17.0, 1.0, [("ALGO DESPERTOU...", 74, WHITE)], 960),
    (18.35, 2.0, [("O GUARDIÃO", 104, GOLD), ("DA FLORESTA", 76, WHITE)], 1330),
    (26.5, 1.05, [("VENÇA!", 170, GOLD)], 1350),
]

# (início, duração, cor)
FLASHES = [(4.8, 0.35, "white"), (15.6, 0.45, "white"), (18.0, 0.4, "white"),
           (22.8, 0.3, "white"), (25.2, 0.3, "white"), (27.6, 0.7, "white")]

# Final: logo, depois CTA
END = dict(logo_at=28.2, logo_w=900, logo_y=760, cta_at=30.0,
           cta=[("EM BREVE", 120, GOLD), ("NO ROBLOX", 84, WHITE)], cta_y=1270)


def run(args):
    r = subprocess.run(args, capture_output=True, text=True)
    if r.returncode != 0:
        print("\n".join(l for l in r.stderr.splitlines() if "rror" in l or "nvalid" in l or "ailed" in l)[-3000:])
        raise SystemExit(f"falhou: {' '.join(args[:6])}...")


def text_png(lines, path, gap=6):
    """Texto empilhado e centralizado, contorno escuro e sombra suave."""
    fonts = [ImageFont.truetype(FONT, s) for _, s, _ in lines]
    boxes = [f.getbbox(t, stroke_width=max(4, s // 12)) for (t, s, _), f in zip(lines, fonts)]
    tw = max(b[2] - b[0] for b in boxes) + 80
    th = sum(b[3] - b[1] for b in boxes) + gap * (len(lines) - 1) + 80
    img = Image.new("RGBA", (tw, th), (0, 0, 0, 0))
    shadow = Image.new("RGBA", (tw, th), (0, 0, 0, 0))
    y = 40
    for (t, s, c), f, b in zip(lines, fonts, boxes):
        sw = max(4, s // 12)
        x = (tw - (b[2] - b[0])) // 2 - b[0]
        ImageDraw.Draw(shadow).text((x, y - b[1] + 8), t, font=f, fill=(0, 0, 0, 200),
                                    stroke_width=sw, stroke_fill=(0, 0, 0, 200))
        ImageDraw.Draw(img).text((x, y - b[1]), t, font=f, fill=c + (255,),
                                 stroke_width=sw, stroke_fill=(26, 14, 4, 255))
        y += b[3] - b[1] + gap
    out = shadow.filter(ImageFilter.GaussianBlur(10))
    out.alpha_composite(img)
    if path:
        out.save(path)
    return out


def segment(raw, i, clip, start, dur, o, out, tail=0.0):
    dur = dur + tail  # sobra para a transição de saída
    if o.get("black"):
        run(["ffmpeg", "-y", "-f", "lavfi", "-i", f"color=black:s={W}x{H}:r={FPS}:d={dur}",
             "-c:v", "libx264", "-crf", "16", "-pix_fmt", "yuv420p", out])
        return
    speed = o.get("speed", 1.0)
    zoom = o.get("zoom", 0.0)
    amp, slen = o.get("shake", (0, 0.1))
    base = 1.0 + (0.04 if amp else 0.012)  # margem: tremor sem borda e fontes com proporção um pouco diferente
    # Suavidade: a captura do Studio é VFR (~28.5 fps, com quadros perdidos). Interpola para 30 fps
    # (em vez de duplicar quadros) e faz zoom/tremor em resolução 2x com subpixel, depois reduz.
    sw = f"{2 * W}*({base}+{zoom}*t/{dur})"
    vf = [f"setpts=PTS/{speed}" if speed != 1 else "null",
          f"scale='min(iw,{max(W, H)})':-2:flags=bicubic",  # interpolar em resolução útil (bem mais rápido)
          (f"minterpolate=fps={FPS}:mi_mode=mci:mc_mode=aobmc:me_mode=bidir:vsbmc=1" if os.environ.get("INTERP") == "mci" else f"minterpolate=fps={FPS}:mi_mode=blend"),
          "format=yuv444p",
          f"scale=w='{sw}':h=-1:eval=frame:flags=bicubic",
          f"crop={2 * W}:{2 * H}:x='(iw-{2 * W})/2+{2 * amp}*sin(t*63)*max(0,1-t/{slen})'"
          f":y='(ih-{2 * H})/2+{2 * amp}*cos(t*51)*max(0,1-t/{slen})'",
          f"scale={W}:{H}:flags=lanczos",
          GRADE]
    if o.get("blur"):
        vf.append(f"gblur=sigma={o['blur']}")
    if o.get("dark"):
        vf.append(f"eq=brightness=-{o['dark']}")
    vf.append("format=yuv420p")
    run(["ffmpeg", "-y", "-ss", str(start), "-t", str(dur * speed + 0.2),
         "-i", os.path.join(raw, clip), "-an", "-vf", ",".join(vf), "-t", str(dur),
         "-r", str(FPS), "-c:v", "libx264", "-crf", "16", "-preset", "medium", out])


def anim_frames(img, dur, folder, fade_out=0.2, pop_amt=0.35, pop_len=0.18):
    """Quadros PNG de tamanho fixo: entra com 'pop' de escala + fade, sai com fade."""
    shutil.rmtree(folder, ignore_errors=True)
    os.makedirs(folder)
    cw, ch = int(img.width * (1 + pop_amt)) // 2 * 2 + 2, int(img.height * (1 + pop_amt)) // 2 * 2 + 2
    nfr = max(1, round(dur * FPS))
    for f in range(nfr):
        t = f / FPS
        k = 1 + pop_amt * max(0.0, 1 - t / pop_len) ** 2
        a = min(1.0, t / 0.12) * min(1.0, max(0.0, (dur - t) / fade_out) if fade_out else 1.0)
        fr = img.resize((max(2, int(img.width * k)), max(2, int(img.height * k))), Image.LANCZOS)
        if a < 1:
            fr.putalpha(fr.getchannel("A").point(lambda v: int(v * a)))
        canvas = Image.new("RGBA", (cw, ch), (0, 0, 0, 0))
        canvas.alpha_composite(fr, ((cw - fr.width) // 2, (ch - fr.height) // 2))
        canvas.save(os.path.join(folder, f"{f:04d}.png"))
    return os.path.join(folder, "%04d.png")


def layer(inputs, chains, n, cur, label, img, ts, dur, x_center, y_center, work, fade_out=0.2):
    seq = anim_frames(img, dur, os.path.join(work, label), fade_out)
    inputs += ["-framerate", str(FPS), "-i", seq]
    chains.append(f"[{n}:v]format=rgba,setpts=PTS+{ts}/TB[{label}]")
    chains.append(f"[{cur}][{label}]overlay=x={x_center}-w/2:y={y_center}-h/2:eof_action=pass[o{label}]")
    return f"o{label}"


def main():
    global W, H
    raw, music, logo, out = sys.argv[1:5]
    # SPEC=arquivo.py troca o roteiro (SEGMENTS, TEXTS, FLASHES, END e, se quiser, W/H), ex.: spec_horizontal.py
    if os.environ.get("SPEC"):
        with open(os.environ["SPEC"], encoding="utf-8") as f:
            exec(f.read(), globals())
    work = os.path.join(os.path.dirname(os.path.abspath(out)), "_work_" + os.path.splitext(os.path.basename(out))[0].replace(" ", "_"))
    os.makedirs(work, exist_ok=True)

    def tr_of(k):
        return SEGMENTS[k][3].get("tr", ("fade", 0.3))

    parts, cuts, t, jobs = [], [], 0.0, []
    for i, (clip, start, dur, o) in enumerate(SEGMENTS):
        tail = tr_of(i + 1)[1] if i + 1 < len(SEGMENTS) else 0.0
        if clip:
            length = float(subprocess.run(["ffprobe", "-v", "error", "-show_entries", "format=duration",
                                           "-of", "csv=p=0", os.path.join(raw, clip)],
                                          capture_output=True, text=True).stdout)
            need = start + (dur + tail) * o.get("speed", 1.0)
            if need > length - 0.05:
                raise SystemExit(f"plano {i} ({clip}) pede até {need:.2f}s, mas o clipe tem {length:.2f}s")
        p = os.path.join(work, f"seg{i:02d}.mp4")
        if not (os.path.exists(p) and os.environ.get("REUSE")):
            jobs.append((raw, i, clip, start, dur, o, p, tail))
        parts.append(p)
        cuts.append(t)
        t += dur
        print("plano", i, clip, dur)
    # Planos em paralelo (a interpolação de quadros usa 1 núcleo por processo).
    from concurrent.futures import ThreadPoolExecutor
    with ThreadPoolExecutor(max_workers=max(1, (os.cpu_count() or 2) - 1)) as pool:
        for _ in pool.map(lambda j: segment(*j), jobs):
            pass
    total = t
    base = os.path.join(work, "base.mp4")
    ins, fc, cur = [], [], "0:v"
    for i, p in enumerate(parts):
        ins += ["-i", p]
        if i == 0:
            continue
        kind, d = tr_of(i)
        fc.append(f"[{cur}][{i}:v]xfade=transition={kind}:duration={d}:offset={cuts[i]:.3f}[x{i}]")
        cur = f"x{i}"
    fc.append(f"[{cur}]format=yuv420p[xo]")
    run(["ffmpeg", "-y", *ins, "-filter_complex", ";".join(fc), "-map", "[xo]",
         "-c:v", "libx264", "-crf", "15", "-r", str(FPS), base])

    texts, end = TEXTS, dict(END)
    if os.environ.get("ORIENT") == "land":
        # Horizontal 1920x1080 a partir das cenas em pé: cena no centro, a mesma cena desfocada
        # preenchendo o fundo. Textos e logo reescalados para a nova altura.
        land = os.path.join(work, "base_land.mp4")
        run(["ffmpeg", "-y", "-i", base, "-filter_complex",
             "split[a][b];[a]scale=1920:-2,crop=1920:1080,gblur=sigma=38,eq=brightness=-0.16:saturation=1.1[bg];"
             "[b]scale=-2:1080:flags=lanczos[fg];[bg][fg]overlay=(W-w)/2:0,format=yuv420p",
             "-c:v", "libx264", "-crf", "16", "-r", str(FPS), land])
        base, W, H = land, 1920, 1080
        k = 0.78
        texts = [(ts, d, [(t, round(sz * k), c) for t, sz, c in ln], round(y * 1080 / 1920))
                 for ts, d, ln, y in TEXTS]
        end.update(logo_w=round(END["logo_w"] * 0.8), logo_y=round(END["logo_y"] * 1080 / 1920),
                   cta=[(t, round(sz * k), c) for t, sz, c in END["cta"]],
                   cta_y=round(END["cta_y"] * 1080 / 1920))

    inputs = ["-i", base]
    chains, n = [], 1
    cur = "0:v"
    for k, (ts, dur, lines, y) in enumerate(texts):
        cur = layer(inputs, chains, n, cur, f"t{k}", text_png(lines, None), ts, dur, W // 2, y, work)
        n += 1
    for k, (ts, dur, color) in enumerate(FLASHES):
        chains.append(f"color={color}:s={W}x{H}:r={FPS}:d={dur},format=rgba,"
                      f"fade=out:st=0:d={dur}:alpha=1,setpts=PTS+{ts}/TB[f{k}]")
        chains.append(f"[{cur}][f{k}]overlay=eof_action=pass[fl{k}]")
        cur = f"fl{k}"
    # final: logo + CTA até o fim
    e = end
    lg = Image.open(logo).convert("RGBA")
    lg = lg.resize((e["logo_w"], round(lg.height * e["logo_w"] / lg.width)), Image.LANCZOS)
    cur = layer(inputs, chains, n, cur, "lg", lg, e["logo_at"], total - e["logo_at"] + 0.1,
                W // 2, e["logo_y"], work, fade_out=0)
    n += 1
    cur = layer(inputs, chains, n, cur, "ct", text_png(e["cta"], None, gap=14), e["cta_at"],
                total - e["cta_at"] + 0.1, W // 2, e["cta_y"], work, fade_out=0)
    n += 1
    chains.append(f"[{cur}]fade=out:st={total - 0.6}:d=0.6,format=yuv420p[vout]")
    inputs += ["-i", music]
    run(["ffmpeg", "-y", *inputs, "-filter_complex", ";".join(chains),
         "-map", "[vout]", "-map", f"{n}:a", "-t", str(total),
         "-c:v", "libx264", "-crf", "17", "-preset", "slow", "-profile:v", "high",
         "-pix_fmt", "yuv420p", "-r", str(FPS),
         "-c:a", "aac", "-b:a", "256k", "-movflags", "+faststart", out])
    print("ok", out, total, "s")


if __name__ == "__main__":
    main()
