"""Trilha do trailer Runan Tamers (épico/aventura, Ré menor, 100 BPM, ~32 s).
Orquestra = MIDI renderizado no FluidSynth (MuseScore_General.sf2).
Design de som (braams, impactos, risers, taikos) = síntese em numpy.
Uso: python music.py <fluidsynth.exe> <sf2> <outdir>
"""
import sys, os, subprocess
import numpy as np
import mido
from scipy import signal
from scipy.io import wavfile

FS_EXE, SF2, OUT = sys.argv[1], sys.argv[2], sys.argv[3]
os.makedirs(OUT, exist_ok=True)
SR = 48000
BPM = 100
BEAT = 60 / BPM            # 0.6 s
BAR = 4 * BEAT             # 2.4 s
LEN = 33.5                 # segundos totais
N = int(LEN * SR)
TPB = 480

# ---------------------------------------------------------------- grade do roteiro
T_FOREST = 2.4
T_EGG = 4.8
T_BATTLE = 7.2
T_REACT = 9.6
T_TAME = 12.0
T_TEAM = 13.2
T_EVO = 14.4
T_SILENCE = 16.8
T_BOSS = 18.0
T_FIGHT = 20.4
T_RAGE = 25.2
T_FINAL = 27.6
T_LOGO = 28.2
T_SOON = 30.0

# ---------------------------------------------------------------- MIDI helpers
NOTE = {n: i for i, n in enumerate(['C', 'C#', 'D', 'D#', 'E', 'F', 'F#', 'G', 'G#', 'A', 'A#', 'B'])}
NOTE.update({'Db': 1, 'Eb': 3, 'Gb': 6, 'Ab': 8, 'Bb': 10})


def m(name):
    p, o = (name[:-1], int(name[-1]))
    return 12 * (o + 1) + NOTE[p]


class Song:
    def __init__(self):
        self.ev = []  # (time_s, kind, ch, a, b)
        self.prog = {}

    def program(self, ch, prog):
        self.prog[ch] = prog

    def note(self, ch, t, dur, pitch, vel):
        if isinstance(pitch, str):
            pitch = m(pitch)
        vel = int(max(1, min(127, vel)))
        self.ev.append((t, 1, ch, pitch, vel))
        self.ev.append((t + dur, 0, ch, pitch, 0))

    def chord(self, ch, t, dur, pitches, vel):
        for p in pitches:
            self.note(ch, t, dur, p, vel)

    def cc(self, ch, t, num, val):
        self.ev.append((t, 2, ch, num, int(max(0, min(127, val)))))

    def ramp(self, ch, t0, t1, v0, v1, num=11, steps=24):
        for i in range(steps + 1):
            a = i / steps
            self.cc(ch, t0 + (t1 - t0) * a, num, v0 + (v1 - v0) * a)

    def save(self, path):
        mf = mido.MidiFile(ticks_per_beat=TPB)
        tr = mido.MidiTrack()
        mf.tracks.append(tr)
        tr.append(mido.MetaMessage('set_tempo', tempo=mido.bpm2tempo(BPM)))
        for ch, p in self.prog.items():
            tr.append(mido.Message('program_change', channel=ch, program=p, time=0))
            tr.append(mido.Message('control_change', channel=ch, control=91, value=70, time=0))  # reverb
            tr.append(mido.Message('control_change', channel=ch, control=7, value=110, time=0))
        evs = sorted(self.ev, key=lambda e: (e[0], e[1]))
        last = 0
        for t, kind, ch, a, b in evs:
            tick = int(round(t / BEAT * TPB))
            dt = max(0, tick - last)
            last = tick if tick > last else last
            if kind == 1:
                tr.append(mido.Message('note_on', channel=ch, note=a, velocity=b, time=dt))
            elif kind == 0:
                tr.append(mido.Message('note_off', channel=ch, note=a, velocity=0, time=dt))
            else:
                tr.append(mido.Message('control_change', channel=ch, control=a, value=b, time=dt))
        mf.save(path)


# canais
STR, LOWSTR, HORN, TBN, CHOIR, HARP, CELESTA, BASS, STAB, TIMP, TAIKO = 0, 1, 2, 3, 4, 5, 6, 7, 8, 10, 11
orch = Song()
orch.program(STR, 48)      # String Ensemble 1
orch.program(LOWSTR, 48)   # cordas graves (ostinato)
orch.program(HORN, 60)     # French Horn
orch.program(TBN, 57)      # Trombone
orch.program(CHOIR, 52)    # Choir Aahs
orch.program(HARP, 46)     # Harp
orch.program(CELESTA, 8)   # Celesta
orch.program(BASS, 43)     # Contrabass
orch.program(STAB, 61)     # Brass Section

perc = Song()
perc.program(TIMP, 47)     # Timpani
perc.program(TAIKO, 116)   # Taiko

chords = {
    'Dm': ['D3', 'A3', 'D4', 'F4', 'A4'],
    'Bb': ['Bb2', 'F3', 'Bb3', 'D4', 'F4'],
    'F': ['F2', 'C3', 'F3', 'A3', 'C4'],
    'C': ['C3', 'G3', 'C4', 'E4', 'G4'],
    'Gm': ['G2', 'D3', 'G3', 'Bb3', 'D4'],
    'A': ['A2', 'E3', 'A3', 'C#4', 'E4'],
    'D': ['D3', 'A3', 'D4', 'F#4', 'A4'],
}
roots = {'Dm': 'D2', 'Bb': 'Bb1', 'F': 'F2', 'C': 'C2', 'Gm': 'G1', 'A': 'A1', 'D': 'D2'}

# --- A: intro misteriosa (0 – 4.8)
orch.ramp(STR, 0, 4.6, 20, 85)
orch.chord(STR, 0.0, 4.8, ['D3', 'A3', 'F4'], 60)
orch.chord(CHOIR, 0.6, 4.2, ['A4', 'D5'], 45)
orch.ramp(CHOIR, 0.6, 4.6, 30, 80)
arp = ['D4', 'F4', 'A4', 'D5', 'F5', 'A5', 'D5', 'A4']
for i in range(16):
    orch.note(HARP, i * BEAT / 2, 1.2, arp[i % 8], 62 + i)
# motivo do Mossy na celesta (gancho)
for t, n in [(0.3, 'D6'), (0.9, 'A5'), (1.5, 'F5'), (2.1, 'E5'), (2.7, 'D5'), (3.6, 'A5')]:
    orch.note(CELESTA, t, 0.9, n, 72)
orch.note(BASS, 2.4, 2.4, 'D2', 55)

# --- B: construção (4.8 – 14.4)  Dm Bb F C
prog = ['Dm', 'Bb', 'F', 'C']
for i, c in enumerate(prog):
    t0 = T_EGG + i * BAR
    v = 70 + i * 10
    orch.chord(STR, t0, BAR, chords[c], v)
    orch.note(BASS, t0, BAR, roots[c], v)
    # ostinato de cordas graves em colcheias com acento
    r = m(roots[c]) + 12
    for k in range(8 if i < 2 else 16):
        step = BEAT / 2 if i < 2 else BEAT / 4
        acc = 20 if (k % (2 if i < 2 else 4)) == 0 else 0
        orch.note(LOWSTR, t0 + k * step, step * 0.8, r + (12 if k % 4 == 3 and i >= 2 else 0), 70 + acc + i * 6)
    if i >= 1:
        orch.chord(CHOIR, t0, BAR, chords[c][2:], 55 + i * 10)
orch.ramp(STR, T_EGG, T_EVO, 70, 115)
orch.ramp(CHOIR, T_EGG, T_EVO, 60, 110)
# tema nas trompas (compassos 4–6)
theme = [
    [('D4', 1), ('A4', 1), ('G4', .5), ('F4', .5), ('E4', 1)],
    [('F4', 1), ('G4', .5), ('A4', .5), ('Bb4', 2)],
    [('A4', 1), ('F4', 1), ('C5', 2)],
    [('C5', 1), ('Bb4', .5), ('A4', .5), ('G4', 1), ('E4', 1)],
]
for i, bar in enumerate(theme):
    t = T_EGG + i * BAR
    for n, d in bar:
        orch.note(HORN, t, d * BEAT * 0.95, n, 85 + i * 8)
        orch.note(HORN, t, d * BEAT * 0.95, m(n) - 12, 70 + i * 8)
        t += d * BEAT

# --- C: evolução (14.4 – 16.8), degraus subindo
evo = [(T_EVO, 'Gm'), (T_EVO + 0.6, 'A'), (T_EVO + 1.2, 'Bb'), (T_EVO + 1.8, 'A')]
for i, (t, c) in enumerate(evo):
    d = 0.55 if i < 3 else 1.0
    orch.chord(STAB, t, d, [p for p in chords[c][1:]], 90 + i * 10)
    orch.chord(STR, t, d, chords[c], 95 + i * 8)
    orch.note(BASS, t, d, roots[c], 100)
    orch.chord(CHOIR, t, d, chords[c][2:], 90 + i * 10)
orch.ramp(STR, T_EVO, T_SILENCE, 100, 127)
# --- D: silêncio (16.8 – 18.0) -> nada na orquestra

# --- E: revelação do Runebark (18.0 – 20.4)
orch.ramp(STR, T_BOSS - 0.01, T_BOSS, 127, 127)
orch.chord(TBN, T_BOSS, BAR, ['D2', 'A2', 'D3', 'F3'], 120)
orch.chord(STAB, T_BOSS, BAR, ['D3', 'A3', 'D4', 'F4'], 110)
orch.chord(CHOIR, T_BOSS, BAR, ['D4', 'F4', 'A4', 'D5'], 110)
orch.chord(STR, T_BOSS, BAR, ['D2', 'D3', 'A3', 'F4', 'D5'], 110)
orch.note(BASS, T_BOSS, BAR, 'D1', 120)
orch.ramp(STR, T_BOSS, T_FIGHT, 127, 90)

# --- F: batalha final (20.4 – 27.6)  Dm | Bb | C A
battle = [('Dm', T_FIGHT, BAR), ('Bb', T_FIGHT + BAR, BAR), ('C', T_RAGE, BAR / 2), ('A', T_RAGE + BAR / 2, BAR / 2)]
for c, t0, d in battle:
    orch.chord(STR, t0, d, chords[c], 115)
    orch.chord(TBN, t0, d, [p for p in chords[c][:3]], 105)
    orch.chord(CHOIR, t0, d, chords[c][2:], 115)
    orch.note(BASS, t0, d, roots[c], 120)
orch.ramp(STR, T_FIGHT, T_FINAL, 100, 127)
orch.ramp(CHOIR, T_FIGHT, T_FINAL, 95, 127)
# ostinato em semicolcheias (D D F D A D F D...)
pat = [0, 0, 3, 0, 7, 0, 3, 0, 0, 0, 3, 0, 7, 5, 3, 2]
for bi, (c, t0, d) in enumerate(battle):
    base = m(roots[c]) + 24
    if c in ('Bb', 'C', 'F'):
        intervals = [0, 0, 4, 0, 7, 0, 4, 0, 0, 0, 4, 0, 7, 5, 4, 2]
    elif c == 'A':
        intervals = [0, 0, 4, 0, 7, 0, 4, 0, 0, 0, 4, 0, 7, 5, 4, 2]
    else:
        intervals = pat
    steps = int(round(d / (BEAT / 4)))
    for k in range(steps):
        orch.note(LOWSTR, t0 + k * BEAT / 4, BEAT / 4 * 0.75, base + intervals[k % 16], 100 + (18 if k % 4 == 0 else 0))
# tema heróico fortíssimo
hero = [
    (T_FIGHT, [('D5', 1.5), ('A4', .5), ('D5', 1), ('E5', 1)]),
    (T_FIGHT + BAR, [('F5', 1.5), ('E5', .5), ('D5', 1), ('Bb4', 1)]),
    (T_RAGE, [('G5', 1), ('E5', 1), ('E5', 1), ('C#5', 1)]),
]
for t, bar in hero:
    for n, d in bar:
        for oct_, v in ((0, 120), (-12, 112), (-24, 100)):
            orch.note(HORN, t, d * BEAT * 0.95, m(n) + oct_, v)
        orch.note(STAB, t, d * BEAT * 0.9, m(n) - 12, 105)
        t += d * BEAT
# stabs de fúria no último compasso
for k in range(4):
    orch.chord(STAB, T_RAGE + k * BEAT, 0.18, ['A3', 'C#4', 'E4'] if k >= 2 else ['C4', 'E4', 'G4'], 120)

# --- G: golpe final + logo (27.6 – fim)
orch.chord(STAB, T_FINAL, 0.5, ['D3', 'A3', 'D4', 'F4', 'A4'], 127)
orch.chord(TBN, T_FINAL, 0.6, ['D2', 'A2', 'D3'], 127)
orch.chord(STR, T_FINAL, 0.5, chords['Dm'], 127)
orch.note(BASS, T_FINAL, 0.8, 'D1', 127)
orch.ramp(STR, T_FINAL + 0.4, T_LOGO, 127, 70)
# resolução luminosa: Bb(add9) -> Ré maior
orch.chord(STR, T_LOGO, 1.8, ['Bb2', 'F3', 'C4', 'D4', 'F4'], 85)
orch.chord(CHOIR, T_LOGO, 1.8, ['D4', 'F4', 'C5'], 80)
orch.chord(STR, T_SOON, 3.4, ['D3', 'A3', 'D4', 'F#4', 'A4', 'D5'], 95)
orch.chord(CHOIR, T_SOON, 3.4, ['D4', 'F#4', 'A4', 'D5'], 90)
orch.chord(HORN, T_SOON, 3.2, ['D4', 'A4', 'F#4'], 85)
orch.note(BASS, T_SOON, 3.4, 'D2', 90)
orch.ramp(STR, T_SOON + 1.2, LEN - 0.2, 110, 0)
orch.ramp(CHOIR, T_SOON + 1.2, LEN - 0.2, 110, 0)
orch.ramp(HORN, T_SOON + 1.2, LEN - 0.2, 110, 0)
orch.ramp(BASS, T_SOON + 1.2, LEN - 0.2, 110, 0)
for t, n in [(T_SOON, 'D6'), (T_SOON + 0.15, 'A6'), (T_SOON + 0.3, 'F#6'), (T_SOON + 0.45, 'D7')]:
    orch.note(CELESTA, t, 2.5, n, 95)
for i, n in enumerate(['D5', 'F#5', 'A5', 'D6', 'F#6', 'A6']):
    orch.note(HARP, T_LOGO + 0.1 + i * 0.12, 1.6, n, 80)
for c in (HORN, TBN):
    orch.cc(c, 0, 11, 120)
for c in (LOWSTR, BASS, STAB, HARP, CELESTA):
    orch.cc(c, 0, 11, 115)

# --- percussão orquestral (tímpanos + taiko GM)
for i in range(4):
    perc.note(TIMP, T_EGG + i * BAR, 1.2, 'D2', 80 + i * 10)
for k in range(12):   # rufo de tímpano subindo na evolução
    perc.note(TIMP, T_EVO + k * 0.2, 0.3, 'A1' if k < 8 else 'D2', 70 + k * 4)
for k in range(int(BAR / (BEAT / 4))):   # rufo na revelação
    perc.note(TIMP, T_BOSS + 0.6 + k * BEAT / 4, 0.2, 'D2', 60 + k * 3)
for t in [T_FIGHT, T_FIGHT + BAR, T_RAGE, T_RAGE + BAR / 2, T_FINAL]:
    perc.note(TIMP, t, 1.0, 'D2' if t != T_RAGE else 'C2', 127)
for k in range(8):
    perc.note(TAIKO, T_RAGE + BAR - BEAT * 2 + k * BEAT / 4, 0.2, 'D3', 90 + k * 4)

orch.save(os.path.join(OUT, 'orch.mid'))
perc.save(os.path.join(OUT, 'perc.mid'))


def render(mid, wav, gain):
    subprocess.run([FS_EXE, '-ni', '-q', '-g', str(gain), '-r', str(SR), '-F', wav, SF2, mid], check=True)
    sr, x = wavfile.read(wav)
    x = x.astype(np.float32) / 32768.0
    out = np.zeros((N, 2), np.float32)
    k = min(N, len(x))
    out[:k] = x[:k]
    return out


orch_wav = render(os.path.join(OUT, 'orch.mid'), os.path.join(OUT, 'orch.wav'), 0.5)
perc_wav = render(os.path.join(OUT, 'perc.mid'), os.path.join(OUT, 'perc.wav'), 0.6)

# ---------------------------------------------------------------- design de som (numpy)
rng = np.random.default_rng(7)
fx = np.zeros((N, 2), np.float32)


def add(buf, t, sig, gain=1.0, pan=0.0):
    i = int(t * SR)
    if sig.ndim == 1:
        l, r = np.cos((pan + 1) * np.pi / 4), np.sin((pan + 1) * np.pi / 4)
        sig = np.stack([sig * l * 1.414, sig * r * 1.414], 1)
    j = min(N, i + len(sig))
    if j > i:
        buf[i:j] += sig[: j - i] * gain


def env(n, a, d, shape=4.0):
    t = np.arange(n) / SR
    e = np.minimum(1, t / max(a, 1e-4)) * np.exp(-np.maximum(0, t - a) * shape / d)
    return e


def lp(x, f, order=2):
    b, a = signal.butter(order, f / (SR / 2), 'low')
    return signal.lfilter(b, a, x)


def hp(x, f, order=2):
    b, a = signal.butter(order, f / (SR / 2), 'high')
    return signal.lfilter(b, a, x)


def bp(x, f1, f2, order=2):
    b, a = signal.butter(order, [f1 / (SR / 2), f2 / (SR / 2)], 'band')
    return signal.lfilter(b, a, x)


def saw(freq, n, detune=0.0, phase=0.0):
    t = np.arange(n) / SR
    return 2 * ((t * freq * (1 + detune) + phase) % 1) - 1


def braam(dur=3.2, root=36.71):
    n = int(dur * SR)
    out = np.zeros(n)
    for mult in (1, 2, 3, 4):
        for d in (-0.006, 0, 0.007):
            out += saw(root * mult, n, d, rng.random()) / mult
    t = np.arange(n) / SR
    # "abre" o filtro rápido e fecha devagar
    a = lp(np.tanh(out * 1.6), 900, 2)
    b = lp(np.tanh(out * 2.5), 2600, 2) * np.exp(-t * 2.2)
    sub = np.sin(2 * np.pi * root * t) * 1.2
    s = (a * 0.7 + b * 0.5 + sub) * env(n, 0.04, dur, 3.0)
    return s / np.max(np.abs(s))


def impact(dur=2.5, f0=70, f1=32):
    n = int(dur * SR)
    t = np.arange(n) / SR
    f = f1 + (f0 - f1) * np.exp(-t * 6)
    boom = np.sin(2 * np.pi * np.cumsum(f) / SR) * np.exp(-t * 2.0)
    nz = lp(rng.standard_normal(n), 1800) * np.exp(-t * 9) * 0.6
    click = hp(rng.standard_normal(n), 3000) * np.exp(-t * 60) * 0.25
    s = np.tanh((boom * 1.2 + nz + click) * 1.5)
    return s / np.max(np.abs(s))


def taiko(vel=1.0):
    n = int(0.9 * SR)
    t = np.arange(n) / SR
    f = 48 + 40 * np.exp(-t * 25)
    body = np.sin(2 * np.pi * np.cumsum(f) / SR) * np.exp(-t * 5.5)
    skin = lp(rng.standard_normal(n), 900) * np.exp(-t * 30) * 0.7
    s = np.tanh((body + skin) * 1.8) * vel
    return s / 1.0


def riser(dur, f0=150, f1=1800):
    n = int(dur * SR)
    t = np.arange(n) / SR
    k = (t / dur)
    f = f0 * (f1 / f0) ** k
    ph = np.cumsum(f) / SR
    tone = sum(np.sin(2 * np.pi * ph * h + h) / h for h in (1, 1.5, 2, 3))
    nz = hp(rng.standard_normal(n), 2500) * 0.6
    s = (tone * 0.5 + nz) * (k ** 2.2)
    return s / np.max(np.abs(s))


def whoosh(dur=0.7, rev=False):
    n = int(dur * SR)
    t = np.arange(n) / SR
    e = np.sin(np.pi * t / dur) ** 2
    s = bp(rng.standard_normal(n), 400, 5000) * e
    if rev:
        s = s * (t / dur) ** 3
    return s / np.max(np.abs(s))


def rumble(dur):
    n = int(dur * SR)
    t = np.arange(n) / SR
    s = lp(rng.standard_normal(n), 60, 4) * 8 + np.sin(2 * np.pi * 31 * t) * 0.6
    s *= np.minimum(1, t / 0.3) * (0.6 + 0.4 * np.sin(2 * np.pi * 7 * t))
    return s / np.max(np.abs(s))


def bell(f=1174.66, dur=3.0):
    n = int(dur * SR)
    t = np.arange(n) / SR
    s = sum(a * np.sin(2 * np.pi * f * r * t) * np.exp(-t * dcy)
            for r, a, dcy in ((1, 1, 1.2), (2.01, .5, 2), (2.76, .35, 3), (4.07, .2, 4.5), (5.43, .12, 6)))
    return s / np.max(np.abs(s))


def reverse_cymbal(dur=1.2):
    n = int(dur * SR)
    t = np.arange(n) / SR
    s = hp(rng.standard_normal(n), 5000) * (t / dur) ** 4
    return s / np.max(np.abs(s))


# intro: braam distante + whoosh de entrada da floresta
add(fx, 0.0, hp(lp(braam(4.5), 500), 60), 0.2)
add(fx, T_FOREST - 0.35, whoosh(0.7), 0.25, -0.3)
# ovo chocando: impacto + whoosh
add(fx, T_EGG - 0.6, reverse_cymbal(0.6), 0.3)
add(fx, T_EGG, impact(2.0), 0.6)
# taikos de construção
build_pat = [0, 1.5, 2, 3, 3.5]
for i in range(4):
    t0 = T_EGG + i * BAR
    pat_i = build_pat if i < 2 else [0, 0.75, 1.5, 2, 2.5, 3, 3.25, 3.5, 3.75]
    for b in pat_i:
        add(fx, t0 + b * BEAT, taiko(0.9 if b in (0, 2) else 0.6), 0.55, (-0.4 if (b * 2) % 2 else 0.4))
# "Batalhe", reação, "Dome", "Monte sua equipe" = hits
for t, g in [(T_BATTLE, 0.5), (T_REACT, 0.55), (T_TAME, 0.45), (T_TEAM, 0.35)]:
    add(fx, t, impact(1.4, 90, 40), g)
    add(fx, t - 0.3, whoosh(0.35), 0.18, 0.5)
# evolução: riser + hits por estágio
add(fx, T_TAME + 0.2, riser(T_SILENCE - T_TAME - 0.2, 120, 2400), 0.28)
for i, (t, _) in enumerate(evo):
    add(fx, t, impact(1.0, 110, 50), 0.35 + i * 0.1)
# silêncio: só tremor de chão
add(fx, T_SILENCE + 0.05, rumble(T_BOSS - T_SILENCE - 0.05), 0.55)
add(fx, T_BOSS - 0.45, reverse_cymbal(0.45), 0.35)
# revelação: BRAAM gigante
add(fx, T_BOSS, braam(3.4), 0.95)
add(fx, T_BOSS, impact(3.0, 60, 28), 0.8)
# batalha: taikos pesados
fight_pat = [0, 0.75, 1.5, 2, 2.5, 3, 3.25, 3.5, 3.75]
for i in range(3):
    t0 = T_FIGHT + i * BAR
    for b in fight_pat:
        add(fx, t0 + b * BEAT, taiko(1.0 if b in (0, 1.5, 2, 3) else 0.7), 0.7, (-0.5 if (b * 4) % 2 else 0.5))
add(fx, T_RAGE, braam(1.4, 41.2), 0.55)       # fase enfurecida
add(fx, T_RAGE, impact(1.5), 0.6)
for k in range(8):                              # rufo final
    add(fx, T_FINAL - BEAT * 2 + k * BEAT / 4, taiko(0.6 + k * 0.05), 0.6, -0.5 + k / 7)
add(fx, T_FINAL - 1.2, riser(1.2, 200, 3000), 0.35)
# golpe final
add(fx, T_FINAL, impact(3.5, 80, 26), 1.0)
add(fx, T_FINAL, braam(3.0), 0.7)
add(fx, T_FINAL + 0.02, whoosh(0.5), 0.3)
# logo + EM BREVE
add(fx, T_LOGO, impact(2.0, 70, 40), 0.35)
add(fx, T_SOON, bell(1174.66), 0.35, -0.2)
add(fx, T_SOON + 0.08, bell(1760.0), 0.2, 0.3)

# reverb de sala no FX (IR sintético estéreo)
ir_n = int(2.2 * SR)
ti = np.arange(ir_n) / SR
irL = rng.standard_normal(ir_n) * np.exp(-ti * 3.2)
irR = rng.standard_normal(ir_n) * np.exp(-ti * 3.2)
irL, irR = lp(irL, 5000) / 60, lp(irR, 5000) / 60
wetL = signal.fftconvolve(fx[:, 0], irL)[:N]
wetR = signal.fftconvolve(fx[:, 1], irR)[:N]
fx_rv = fx + np.stack([wetL, wetR], 1).astype(np.float32) * 0.5

# ---------------------------------------------------------------- mix + master
def norm(x):
    return x / (np.max(np.abs(x)) + 1e-9)


orch_n = norm(orch_wav)
perc_n = norm(perc_wav)
fx_n = norm(fx_rv)

t = np.arange(N) / SR
# ducking leve da orquestra nos impactos grandes
duck = np.ones(N)
for hit in (T_BOSS, T_FINAL):
    duck -= 0.35 * np.exp(-np.maximum(0, t - hit) * 4) * (t >= hit)
# silêncio absoluto na orquestra durante a pausa dramática
gate = np.ones(N)
gate[(t > T_SILENCE + 0.15) & (t < T_BOSS)] = 0.0
fade = np.clip((t - (T_SILENCE)) / 0.15, 0, 1)
gate = np.where((t >= T_SILENCE) & (t <= T_SILENCE + 0.15), 1 - fade, gate)

def low_shelf_cut(x, f, keep):
    """Mantém `keep` (0..1) da energia abaixo de f; resto intacto."""
    lo = lp(x, f, 2)
    return x - lo * (1 - keep)


# limpa o grave: orquestra e percussão perdem o subgrave (o sub fica só nos impactos)
orch_c = np.stack([low_shelf_cut(hp(orch_n[:, c], 40), 120, 0.55) for c in range(2)], 1)
perc_c = np.stack([low_shelf_cut(hp(perc_n[:, c], 40), 100, 0.6) for c in range(2)], 1)
fx_c = np.stack([hp(fx_n[:, c], 32) for c in range(2)], 1)

mix = orch_c * 0.95 * (duck * gate)[:, None] + perc_c * 0.55 * gate[:, None] + fx_c * 0.8

# curva de intensidade do trailer (dB): calmo -> cresce -> silêncio -> pico na batalha
keys = [(0, 16), (2.3, 16), (2.4, 15), (4.7, 15), (4.8, 6), (12.0, 4.5), (14.4, 3), (16.8, 4),
        (18.0, 0), (20.4, 0), (25.2, 0.8), (27.5, 1.2), (27.6, 1.5), (28.4, 4), (30.0, 6), (LEN, 6)]
kt, kv = zip(*keys)
g = 10 ** (np.interp(t, kt, kv) / 20)
mix = mix * g[:, None]
# soft clip leve (só pega os picos)
mix = mix / np.max(np.abs(mix)) * 1.15
mix = np.tanh(mix) / np.tanh(1.15)
mix *= 10 ** (-1 / 20)
# fade final
fo = np.clip((LEN - t) / 1.2, 0, 1)
mix *= fo[:, None]

out = os.path.join(OUT, 'trilha_v1_raw.wav')
wavfile.write(out, SR, (mix * 32767).astype(np.int16))
print('ok', out, f'{LEN:.1f}s')
