# Roteiro do trailer HORIZONTAL (1920x1080), gravado em 16:9 (pasta raw_h). Mesma trilha e grade.
# Uso: SPEC=spec_horizontal.py python edit_trailer.py raw_h musica.wav logo.png saida.mp4
W, H = 1920, 1080

SEGMENTS = [
    ("04_mossy_close.mp4", 0.4, 2.4, dict(zoom=0.06)),
    ("02_explorar.mp4", 1.6, 1.2, dict(zoom=0.06, tr=("zoomin", 0.35))),
    ("03_aerea_mossy.mp4", 2.2, 1.2, dict(zoom=0.05)),
    ("01_ovo.mp4", 4.2, 1.6, dict(zoom=0.08, tr=("circleopen", 0.4))),
    ("01_ovo.mp4", 7.0, 0.8, dict(shake=(10, 0.3), tr=("fadewhite", 0.25))),
    ("05_batalha.mp4", 0.8, 1.2, dict(shake=(14, 0.3), zoom=0.06, tr=("smoothleft", 0.3))),
    ("05_batalha.mp4", 2.0, 1.2, dict(zoom=0.06, tr=("fade", 0.25))),
    ("05_batalha.mp4", 3.8, 1.2, dict(shake=(12, 0.3), tr=("fade", 0.25))),
    ("07_ascensao.mp4", 1.8, 1.2, dict(zoom=0.08, tr=("circleopen", 0.35))),
    ("06_domar.mp4", 2.6, 1.2, dict(shake=(8, 0.25), tr=("smoothleft", 0.3))),
    ("08_time.mp4", 4.0, 1.2, dict(zoom=0.05, tr=("smoothup", 0.3))),
    ("09_evo_jovem.mp4", 5.6, 1.2, dict(zoom=0.06, tr=("fadewhite", 0.35))),
    ("10_evo_adulto.mp4", 9.8, 1.2, dict(shake=(16, 0.35), zoom=0.08, tr=("fadewhite", 0.3))),
    (None, 0, 1.2, dict(black=True, tr=("fade", 0.45))),
    ("11_boss_a.mp4", 2.0, 1.2, dict(shake=(18, 0.5), zoom=0.12, tr=("fade", 0.3))),
    ("11_boss_a.mp4", 3.4, 1.2, dict(zoom=0.10, tr=("zoomin", 0.25))),
    ("12_boss_b.mp4", 5.0, 1.2, dict(shake=(18, 0.35), tr=("fade", 0.2))),
    ("12_boss_b.mp4", 7.0, 1.2, dict(shake=(14, 0.3), tr=("fade", 0.2))),
    ("12_boss_b.mp4", 10.0, 1.2, dict(shake=(12, 0.3), zoom=0.06, tr=("fade", 0.2))),
    ("12_boss_b.mp4", 17.2, 1.2, dict(shake=(20, 0.4), tr=("fadewhite", 0.2))),
    ("12_boss_b.mp4", 12.5, 1.2, dict(shake=(14, 0.3), zoom=0.06, tr=("zoomin", 0.25))),
    ("13_boss_c.mp4", 0.5, 1.2, dict(zoom=0.10, tr=("fade", 0.25))),
    ("13_boss_c.mp4", 15.8, 5.9, dict(speed=0.6, blur=4, dark=0.1, zoom=0.05, tr=("fadewhite", 0.3))),
]

TEXTS = [
    (0.25, 2.05, [("UM MUNDO DE", 56, WHITE), ("CRIATURAS RÚNICAS", 84, GOLD)], 850),
    (2.5, 2.2, [("EXPLORE", 120, GOLD)], 870),
    (4.9, 2.2, [("CHOQUE SEU", 56, WHITE), ("RUNAN", 130, GOLD)], 850),
    (7.3, 2.2, [("BATALHE", 120, GOLD)], 870),
    (10.85, 1.1, [("ASCENDA", 120, GOLD)], 870),
    (12.05, 1.1, [("DOME", 130, GOLD)], 870),
    (13.25, 1.1, [("MONTE SEU", 56, WHITE), ("TIME", 130, GOLD)], 850),
    (14.5, 2.2, [("EVOLUA", 130, GOLD)], 870),
    (17.0, 1.0, [("ALGO DESPERTOU...", 64, WHITE)], 540),
    (18.35, 2.0, [("O GUARDIÃO", 92, GOLD), ("DA FLORESTA", 64, WHITE)], 850),
    (26.5, 1.05, [("VENÇA!", 130, GOLD)], 870),
]

FLASHES = [(4.8, 0.35, "white"), (15.6, 0.45, "white"), (18.0, 0.4, "white"),
           (22.8, 0.3, "white"), (25.2, 0.3, "white"), (27.6, 0.7, "white")]

END = dict(logo_at=28.2, logo_w=760, logo_y=420, cta_at=30.0,
           cta=[("EM BREVE", 100, GOLD), ("NO ROBLOX", 70, WHITE)], cta_y=820)
