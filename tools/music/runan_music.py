"""Trilha sonora original do Runan Tamers.

Substitui as faixas APM (licenciadas só dentro do Roblox, geram Content ID em vídeos de gameplay).
Orquestra = MIDI composto aqui e renderizado no FluidSynth com MuseScore_General.sf2 (licença MIT).
Taikos, pratos reversos e impactos = síntese em numpy.

Uso:  python runan_music.py <fluidsynth.exe> <arquivo.sf2> <pasta_saida> [faixa ...]
Faixas: explore1 explore2 battle1 battle2 (sem nome = todas).
Saída: <faixa>.wav (para ouvir) e <faixa>.ogg (para enviar ao Roblox).
Todas saem em loop perfeito: o fim emenda no começo (AudioPlayer.Looping).
"""
import os
import re
import subprocess
import sys

import mido
import numpy as np
from scipy import signal
from scipy.io import wavfile

SR = 48000
TPB = 480
TARGET_LUFS = -14.0

# ============================================================ teoria
PC = {'C': 0, 'C#': 1, 'Db': 1, 'D': 2, 'D#': 3, 'Eb': 3, 'E': 4, 'F': 5, 'F#': 6, 'Gb': 6,
      'G': 7, 'G#': 8, 'Ab': 8, 'A': 9, 'A#': 10, 'Bb': 10, 'B': 11}
QUAL = {'': [0, 4, 7], 'm': [0, 3, 7], '7': [0, 4, 7, 10], 'm7': [0, 3, 7, 10], 'maj7': [0, 4, 7, 11],
        'sus4': [0, 5, 7], 'sus2': [0, 2, 7], 'dim': [0, 3, 6], 'add9': [0, 4, 7, 2]}


def m(name):
    if isinstance(name, (int, np.integer)):
        return int(name)
    mt = re.fullmatch(r'([A-G][#b]?)(-?\d)', name)
    assert mt, name
    return 12 * (int(mt.group(2)) + 1) + PC[mt.group(1)]


def chord(sym):
    mt = re.fullmatch(r'([A-G][#b]?)([^/]*)(?:/([A-G][#b]?))?', sym)
    assert mt and mt.group(2) in QUAL, sym
    root = PC[mt.group(1)]
    ints = QUAL[mt.group(2)]
    return {'root': root, 'pcs': {(root + i) % 12 for i in ints},
            'third': 3 if 3 in ints else 4, 'bass': PC[mt.group(3)] if mt.group(3) else root}


def tones(sym, lo, hi):
    pcs = chord(sym)['pcs']
    return [p for p in range(lo, hi + 1) if p % 12 in pcs]


def lowest(pc, lo):
    p = lo
    while p % 12 != pc:
        p += 1
    return p


def chart(text):
    return text.split()


def parse_mel(text):
    out = []
    for i, bar in enumerate(text.split('|')):
        tot = 0.0
        for tok in bar.split():
            p, d = tok.split(':')
            d = float(d)
            tot += d
            out.append((None if p == 'r' else m(p), d))
        assert abs(tot - 4) < 1e-6, f'compasso {i + 1} soma {tot}: {bar}'
    return out


# ============================================================ partitura
class Song:
    def __init__(self, name, bpm, bars, loop=False, seed=1, swing=0.0, human=0.012):
        self.name, self.bpm, self.bars, self.loop = name, bpm, bars, loop
        self.beats = bars * 4
        self.ev = []  # (beat, ordem, canal, a, b) ordem: 0 off, 1 cc, 2 on
        self.chan = {}
        self.fx = []  # (beat, tipo, ganho, pan)
        self.rng = np.random.default_rng(seed)
        self.swing, self.human = swing, human
        self.fx_level = 1.0
        self.eq = [(6000, 3.0, 'high')]

    @property
    def spb(self):
        return 60.0 / self.bpm

    def inst(self, ch, prog, vol=100, pan=64, rev=50, cho=0):
        self.chan[ch] = (prog, vol, pan, rev, cho)
        self.cc(ch, 0, 11, 127)

    def note(self, ch, t, dur, p, vel, hum=1.0):
        p = m(p)
        if self.swing and abs((t * 2) % 2 - 1) < 1e-6:
            t += self.swing
        j = float(np.clip(self.rng.normal(0, self.human * hum), -2.5 * self.human, 2.5 * self.human))
        vel = int(np.clip(vel + self.rng.integers(-4, 5) * hum, 1, 127))
        on = max(0.0, t + j)
        self.ev.append((on, 2, ch, p, vel))
        self.ev.append((on + max(0.05, dur), 0, ch, p, 0))

    def chord_at(self, ch, t, dur, pitches, vel, hum=1.0):
        for p in pitches:
            self.note(ch, t, dur, p, vel, hum)

    def cc(self, ch, t, num, val):
        self.ev.append((t, 1, ch, num, int(np.clip(val, 0, 127))))

    def ramp(self, ch, t0, t1, v0, v1, num=11):
        steps = max(2, int((t1 - t0) * 4))
        for i in range(steps + 1):
            a = i / steps
            self.cc(ch, t0 + (t1 - t0) * a, num, v0 + (v1 - v0) * a)

    # ---- frases
    def mel(self, ch, t, text, vel=90, leg=0.92, octave=0, accent=8, hum=1.0):
        for p, d in parse_mel(text):
            if p is not None:
                v = vel + (accent if t % 4 < 1e-6 else accent // 2 if t % 1 < 1e-6 else 0)
                self.note(ch, t, d * leg, p + octave, v, hum)
            t += d
        return t

    def pad(self, ch, t0, chords, vel, lo, hi, beats=4, leg=1.0):
        for i, c in enumerate(chords):
            self.chord_at(ch, t0 + i * beats, beats * leg, tones(c, lo, hi), vel, 0.5)

    def guide(self, ch, t0, chords, lo, hi, vel, per=4, beats=4, start=None):
        prev = start if start is not None else (lo + hi) // 2
        for i, c in enumerate(chords):
            for k in range(int(beats / per)):
                cands = tones(c, lo, hi)
                best = min(cands, key=lambda p: (abs(p - prev), self.rng.random()))
                self.note(ch, t0 + i * beats + k * per, per * 0.98, best, vel, 0.5)
                prev = best

    def arp(self, ch, t0, chords, pattern, step, lo, vel, span=19, leg=1.6, beats=4):
        for i, c in enumerate(chords):
            ts = tones(c, lo, lo + span)
            for k in range(int(round(beats / step))):
                p = ts[min(pattern[k % len(pattern)], len(ts) - 1)]
                self.note(ch, t0 + i * beats + k * step, step * leg, p, vel + (6 if k == 0 else 0), 0.6)

    def bass(self, ch, t0, chords, pattern, lo, vel, beats=4):
        """pattern: (batida, duração, grau) com grau em r, 3, 5, 8."""
        for i, c in enumerate(chords):
            info = chord(c)
            r = lowest(info['bass'], lo)
            deg = {'r': r, '8': r + 12,
                   '5': lowest((info['root'] + 7) % 12, r + 1),
                   '3': lowest((info['root'] + info['third']) % 12, r + 1)}
            for b, d, g in pattern:
                self.note(ch, t0 + i * beats + b, d, deg[g], vel + (6 if b == 0 else 0), 0.5)

    def ostinato(self, ch, t0, chords, ints, step, lo, vel, acc=(0,), acc_amt=18, leg=0.8, beats=4):
        for i, c in enumerate(chords):
            info = chord(c)
            r = lowest(info['root'], lo)
            n = int(round(beats / step))
            for k in range(n):
                iv = ints[k % len(ints)]
                if iv == 't':
                    iv = info['third']
                elif iv == 'T':
                    iv = info['third'] + 12
                v = vel + (acc_amt if k % (n if n < 16 else 16) in acc else 0)
                self.note(ch, t0 + i * beats + k * step, step * leg, r + iv, v, 0.35)

    def stabs(self, ch, t0, chords, hits, lo, hi, vel, beats=4, every=1, offset=0):
        for i, c in enumerate(chords):
            if (i - offset) % every:
                continue
            for b, d in hits:
                self.chord_at(ch, t0 + i * beats + b, d, tones(c, lo, hi), vel, 0.4)

    def drum(self, t0, bars, pattern, vel_scale=1.0, beats=4):
        for i in range(bars):
            for num, hits in pattern.items():
                for b, v in hits:
                    self.note(9, t0 + i * beats + b, 0.1, num, v * vel_scale, 0.4)

    def sfx(self, t, kind, gain=1.0, pan=0.0):
        self.fx.append((t, kind, gain, pan))

    # ---- MIDI
    def save(self, path, iterations, tail_beats):
        mf = mido.MidiFile(ticks_per_beat=TPB)
        tr = mido.MidiTrack()
        mf.tracks.append(tr)
        tr.append(mido.MetaMessage('set_tempo', tempo=mido.bpm2tempo(self.bpm)))
        for ch, (prog, vol, pan, rev, cho) in sorted(self.chan.items()):
            tr.append(mido.Message('program_change', channel=ch, program=prog, time=0))
            for num, val in ((7, vol), (10, pan), (91, rev), (93, cho)):
                tr.append(mido.Message('control_change', channel=ch, control=num, value=val, time=0))
        evs = []
        for k in range(iterations):
            off = k * self.beats
            evs += [(b + off, o, ch, a, v) for b, o, ch, a, v in self.ev]
        end = iterations * self.beats + tail_beats
        evs.append((end, 1, 15, 121, 0))  # evento mudo só para o arquivo durar até o fim do rabo
        evs.sort(key=lambda e: (e[0], e[1]))
        last = 0
        for b, o, ch, a, v in evs:
            tick = int(round(b * TPB))
            dt = max(0, tick - last)
            last = max(last, tick)
            if o == 2:
                tr.append(mido.Message('note_on', channel=ch, note=a, velocity=v, time=dt))
            elif o == 0:
                tr.append(mido.Message('note_off', channel=ch, note=a, velocity=0, time=dt))
            else:
                tr.append(mido.Message('control_change', channel=ch, control=a, value=v, time=dt))
        mf.save(path)


# ============================================================ síntese (numpy)
FXRNG = np.random.default_rng(99)


def lp(x, f, order=2):
    b, a = signal.butter(order, f / (SR / 2), 'low')
    return signal.lfilter(b, a, x)


def hp(x, f, order=2):
    b, a = signal.butter(order, f / (SR / 2), 'high')
    return signal.lfilter(b, a, x)


def fx_taiko(pitch=48.0):
    n = int(0.9 * SR)
    t = np.arange(n) / SR
    f = pitch + pitch * 0.85 * np.exp(-t * 25)
    body = np.sin(2 * np.pi * np.cumsum(f) / SR) * np.exp(-t * 5.5)
    skin = lp(FXRNG.standard_normal(n), 900) * np.exp(-t * 30) * 0.7
    return np.tanh((body + skin) * 1.8)


def fx_boom():
    n = int(2.2 * SR)
    t = np.arange(n) / SR
    f = 30 + 40 * np.exp(-t * 6)
    boom = np.sin(2 * np.pi * np.cumsum(f) / SR) * np.exp(-t * 2.2)
    nz = lp(FXRNG.standard_normal(n), 1500) * np.exp(-t * 10) * 0.5
    s = np.tanh((boom * 1.2 + nz) * 1.4)
    return s / np.max(np.abs(s))


def fx_revcym(dur):
    n = int(dur * SR)
    t = np.arange(n) / SR
    s = hp(FXRNG.standard_normal(n), 3500) * (t / dur) ** 3
    s = lp(s, 11000)
    return s / np.max(np.abs(s))


def fx_shimmer(dur=2.0):
    n = int(dur * SR)
    t = np.arange(n) / SR
    s = sum(np.sin(2 * np.pi * f * t + FXRNG.random() * 6) * np.exp(-t * (1.2 + k * 0.4))
            for k, f in enumerate((1568, 1976, 2349, 3136, 3951)))
    s *= np.minimum(1, t / 0.01)
    return s / np.max(np.abs(s))


def make_ir(seconds=1.6, decay=4.5):
    n = int(seconds * SR)
    t = np.arange(n) / SR
    ir = np.stack([lp(FXRNG.standard_normal(n), 6000), lp(FXRNG.standard_normal(n), 6000)], 1)
    ir *= np.exp(-t * decay)[:, None]
    ir[:int(0.012 * SR)] = 0  # pre-delay
    return ir / np.sqrt(np.sum(ir ** 2) / 2)


def render_fx(song, n, wrap):
    buf = np.zeros((n, 2), np.float32)
    for beat, kind, gain, pan in song.fx:
        if kind == 'taiko':
            sig = fx_taiko(48)
        elif kind == 'taikohi':
            sig = fx_taiko(88) * 0.8
        elif kind == 'boom':
            sig = fx_boom()
        elif kind.startswith('revcym'):
            d = float(kind[6:]) * song.spb
            sig = fx_revcym(d)
            beat -= float(kind[6:])
        elif kind == 'shimmer':
            sig = fx_shimmer()
        else:
            raise ValueError(kind)
        i = int(round(beat * song.spb * SR))
        l, r = np.cos((pan + 1) * np.pi / 4) * 1.414, np.sin((pan + 1) * np.pi / 4) * 1.414
        st = np.stack([sig * l, sig * r], 1) * gain * song.fx_level
        idx = i + np.arange(len(st))
        if wrap:
            buf[idx % n] += st
        else:
            ok = (idx >= 0) & (idx < n)
            buf[idx[ok]] += st[ok]
    # sala para casar com o reverb da orquestra
    ir = make_ir()
    wet = np.zeros_like(buf)
    if wrap:
        for c in range(2):
            wet[:, c] = np.real(np.fft.ifft(np.fft.fft(buf[:, c]) * np.fft.fft(ir[:, c], n)))
    else:
        for c in range(2):
            wet[:, c] = signal.fftconvolve(buf[:, c], ir[:, c])[:n]
    return buf + wet * 0.22


# ============================================================ render e master
def run(cmd):
    return subprocess.run(cmd, check=True, capture_output=True, text=True)


def fluid(fs_exe, sf2, mid, wav):
    run([fs_exe, '-ni', '-q', '-g', '0.45', '-r', str(SR), '-O', 'float', '-T', 'wav',
         '-o', 'synth.polyphony=1024', '-F', wav, sf2, mid])
    sr, x = wavfile.read(wav)
    assert sr == SR
    if x.dtype == np.int16:
        return x.astype(np.float32) / 32768.0
    return x.astype(np.float32)


def lufs(path):
    r = subprocess.run(['ffmpeg', '-hide_banner', '-nostats', '-i', path, '-af', 'ebur128=peak=true',
                        '-f', 'null', '-'], capture_output=True, text=True)
    i = re.findall(r'I:\s+(-?[\d.]+) LUFS', r.stderr)[-1]
    pk = re.findall(r'Peak:\s+(-?[\d.inf]+) dBFS', r.stderr)
    return float(i), (float(pk[-1]) if pk else None)


def softclip(x, knee=0.7, ceil=0.89):
    a = np.abs(x)
    over = a > knee
    y = x.copy()
    y[over] = np.sign(x[over]) * (knee + (ceil - knee) * np.tanh((a[over] - knee) / (ceil - knee)))
    return y


def write(path, x):
    wavfile.write(path, SR, x.astype(np.float32))


def shelf(x, f0, gain_db, kind):
    """Shelf RBJ (S=1)."""
    A = 10 ** (gain_db / 40)
    w = 2 * np.pi * f0 / SR
    al = np.sin(w) / 2 * np.sqrt(2)
    c, sq = np.cos(w), 2 * np.sqrt(A) * al
    if kind == 'low':
        b = [A * ((A + 1) - (A - 1) * c + sq), 2 * A * ((A - 1) - (A + 1) * c), A * ((A + 1) - (A - 1) * c - sq)]
        a = [(A + 1) + (A - 1) * c + sq, -2 * ((A - 1) + (A + 1) * c), (A + 1) + (A - 1) * c - sq]
    else:
        b = [A * ((A + 1) + (A - 1) * c + sq), -2 * A * ((A - 1) + (A + 1) * c), A * ((A + 1) + (A - 1) * c - sq)]
        a = [(A + 1) - (A - 1) * c + sq, 2 * ((A - 1) - (A + 1) * c), (A + 1) - (A - 1) * c - sq]
    return signal.lfilter(b, a, x, axis=0)


def master(x, tmp, eq, loop):
    n = len(x)
    if loop:  # filtra 3 voltas e fica com a do meio: o estado do filtro emenda certinho
        x = np.concatenate([x, x, x])
    x = signal.lfilter(*signal.butter(2, 28 / (SR / 2), 'high'), x, axis=0)
    for f0, g, kind in eq:
        x = shelf(x, f0, g, kind)
    if loop:
        x = x[n:2 * n]
    x = x.astype(np.float32)
    x /= np.max(np.abs(x)) + 1e-9
    for _ in range(3):
        write(tmp, softclip(x))
        cur, _pk = lufs(tmp)
        g = 10 ** ((TARGET_LUFS - cur) / 20)
        if abs(TARGET_LUFS - cur) < 0.3:
            break
        x *= g
    return softclip(x)


def build(song, fs_exe, sf2, out):
    base = os.path.join(out, song.name)
    tail = 10
    iters = 2 if song.loop else 1
    song.save(base + '.mid', iters, tail)
    x = fluid(fs_exe, sf2, base + '.mid', base + '_raw.wav')
    L = int(round(song.beats * song.spb * SR))
    if song.loop:
        x = x[L:2 * L]
        if len(x) < L:
            x = np.pad(x, ((0, L - len(x)), (0, 0)))
        n = L
    else:
        # corta silêncio final e faz fade curto
        n = min(len(x), L + int(4.5 * SR))
        x = x[:n]
    fx = render_fx(song, n, song.loop)
    orch_rms, fx_rms = np.sqrt(np.mean(x ** 2)), np.sqrt(np.mean(fx ** 2)) if song.fx else 0
    mix = x + fx
    if not song.loop:
        f = int(3.0 * SR)
        mix[-f:] *= np.linspace(1, 0, f)[:, None] ** 2
    y = master(mix, base + '_tmp.wav', song.eq, song.loop)
    write(base + '.wav', y)
    os.remove(base + '_tmp.wav')
    os.remove(base + '_raw.wav')
    run(['ffmpeg', '-y', '-hide_banner', '-i', base + '.wav', '-c:a', 'libvorbis', '-q:a', '6', base + '.ogg'])
    i, pk = lufs(base + '.wav')
    seam = 0.0
    if song.loop:  # salto na emenda comparado ao salto normal entre amostras
        d = np.abs(np.diff(y, axis=0))
        seam = float(np.max(np.abs(y[0] - y[-1])) / np.percentile(d, 99.9))
    print(f'{song.name}: {len(y) / SR:.1f}s  {i:.1f} LUFS  pico {pk} dBFS  '
          f'orq/fx rms {20 * np.log10(orch_rms + 1e-9):.1f}/{20 * np.log10(fx_rms + 1e-9):.1f} dB'
          + (f'  emenda {seam:.2f}x p99.9' if song.loop else ''))


# ============================================================ faixas
# canais: 9 = bateria GM

def explore1():
    """Floresta dos Runans: aventura leve, Sol maior, 96 BPM, loop de 2m10s."""
    s = Song('explore1', 96, 52, loop=True, seed=11)
    FL, CL, PZ, HP, PAD, VN, CB, HN, CE, GL, OB, TI = 0, 1, 2, 3, 4, 5, 6, 7, 8, 10, 11, 12
    s.inst(FL, 73, 108, 70, 60)
    s.inst(CL, 71, 92, 54, 55)
    s.inst(PZ, 45, 96, 76, 45)
    s.inst(HP, 46, 92, 50, 60)
    s.inst(PAD, 49, 82, 64, 70)
    s.inst(VN, 48, 96, 58, 60)
    s.inst(CB, 43, 92, 64, 45)
    s.inst(HN, 60, 96, 72, 65)
    s.inst(CE, 8, 92, 80, 70)
    s.inst(GL, 9, 74, 84, 70)
    s.inst(OB, 68, 100, 60, 60)
    s.inst(TI, 47, 92, 64, 55)
    s.inst(9, 0, 82, 64, 40)

    A = chart('G D/F# Em C G Bm C D')
    B = chart('Em C G D Em C Am7 D')
    MA = ('B4:1.5 A4:.5 G4:1 D5:1 | C5:1.5 B4:.5 A4:2 | G4:1 B4:1 E5:1.5 D5:.5 | C5:1 B4:.5 A4:.5 G4:2 |'
          'B4:1.5 A4:.5 G4:1 D5:1 | F#5:1.5 E5:.5 D5:2 | E5:1 D5:.5 C5:.5 B4:1 A4:1 | A4:1 B4:.5 C5:.5 D5:2')
    MB = ('E5:2 B4:1 G4:1 | C5:1.5 D5:.5 E5:2 | D5:1.5 B4:.5 G4:2 | A4:1 F#4:1 A4:1 D5:1 |'
          'E5:1.5 F#5:.5 G5:2 | G5:1 E5:1 C5:2 | C5:1 B4:.5 A4:.5 E5:2 | D5:2 C5:1 A4:1')
    MOTIF = 'B5:.5 A5:.5 G5:.5 D6:1.5 r:1'
    SHAKE = {70: [(k * .5, 46 if k % 2 else 34) for k in range(8)]}
    TRI = {81: [(0, 44)]}
    TAMB = {54: [(1, 40), (3, 46)]}
    PIZZ = [(0, .5, 'r'), (1.5, .4, '5'), (2, .5, '8'), (3, .4, '5')]
    ARP8 = [0, 1, 2, 3, 4, 3, 2, 1]

    def bar(n):
        return n * 4

    # intro (0-3)
    I = chart('G C Em D')
    s.pad(PAD, 0, I, 62, 55, 71)
    s.ramp(PAD, 0, bar(3), 45, 110)
    s.arp(HP, 0, I, ARP8, .5, 55, 62)
    s.mel(CE, bar(0), MOTIF, 70)
    s.mel(CE, bar(2), 'G5:.5 F#5:.5 E5:.5 B5:1.5 r:1', 70)
    s.bass(CB, bar(2), I[2:], [(0, 4, 'r')], 36, 55)
    s.sfx(bar(0), 'shimmer', 0.25, 0.3)

    # A (4-11)
    s.mel(FL, bar(4), MA, 86)
    s.bass(PZ, bar(4), A, PIZZ, 43, 74)
    s.arp(HP, bar(4), A, ARP8, .5, 55, 56)
    s.pad(PAD, bar(4), A, 48, 52, 67)
    s.cc(PAD, bar(4), 11, 90)
    s.drum(bar(4), 8, SHAKE)
    s.drum(bar(4), 8, TRI, 1.0)

    # A2 (12-19)
    s.mel(FL, bar(12), MA, 90)
    s.mel(CL, bar(12), MA, 70, octave=-12)
    s.guide(VN, bar(12), A, 67, 79, 58, per=2)
    s.mel(GL, bar(16), ' | '.join(MA.split('|')[4:]), 52, leg=.6)
    s.bass(PZ, bar(12), A, PIZZ, 43, 78)
    s.arp(HP, bar(12), A, ARP8, .5, 55, 56)
    s.pad(PAD, bar(12), A, 52, 52, 67)
    s.bass(CB, bar(12), A, [(0, 4, 'r')], 36, 50)
    s.drum(bar(12), 8, {**SHAKE, **TAMB, **TRI})
    s.sfx(bar(20), 'revcym2', 0.18)

    # B (20-27)
    s.mel(OB, bar(20), MB, 88)
    s.guide(HN, bar(20), B, 55, 67, 66)
    s.pad(PAD, bar(20), B, 66, 52, 71)
    s.cc(PAD, bar(20), 11, 112)
    s.bass(CB, bar(20), B, [(0, 2.9, 'r'), (3, 1, '5')], 36, 72)
    s.arp(HP, bar(20), B, [0, 2, 4, 2], 1, 55, 60, leg=2.2)
    s.bass(PZ, bar(20), B, [(0, .5, 'r'), (2, .5, '8')], 43, 64)
    for b in (20, 24):
        s.note(TI, bar(b), 2, lowest(chord(B[b - 20])['root'], 40), 72)
    s.drum(bar(20), 8, SHAKE, 0.9)
    s.drum(bar(20), 8, {81: [(0, 40)]})

    # pausa (28-31)
    BR = chart('Em C G D')
    s.pad(PAD, bar(28), BR, 55, 55, 71)
    s.cc(PAD, bar(28), 11, 92)
    s.arp(HP, bar(28), BR, ARP8, .5, 55, 52)
    s.mel(CE, bar(28), 'B5:.5 A5:.5 G5:.5 E6:1.5 r:1', 70)
    s.mel(CE, bar(30), MOTIF, 72)
    s.bass(CB, bar(28), BR, [(0, 4, 'r')], 36, 48)
    s.sfx(bar(32), 'revcym4', 0.22)

    # A3 (32-39) tutti
    s.mel(FL, bar(32), MA, 92, octave=12)
    s.mel(VN, bar(32), MA, 82)
    s.guide(CL, bar(32), A, 55, 67, 64, per=2)
    s.mel(GL, bar(36), ' | '.join(MA.split('|')[4:]), 56, leg=.6)
    s.bass(PZ, bar(32), A, PIZZ, 43, 80)
    s.arp(HP, bar(32), A, ARP8, .5, 55, 58)
    s.pad(PAD, bar(32), A, 60, 52, 69)
    s.cc(PAD, bar(32), 11, 105)
    s.bass(CB, bar(32), A, [(0, 2, 'r'), (2, 2, '5')], 36, 66)
    s.note(TI, bar(32), 2, 'G2', 80)
    s.drum(bar(32), 8, {**SHAKE, **TAMB, **TRI})
    s.sfx(bar(32), 'shimmer', 0.2, -0.3)

    # B2 (40-47) clímax
    s.mel(HN, bar(40), MB, 96, octave=-12)
    s.mel(VN, bar(40), MB, 90)
    s.mel(FL, bar(44), ' | '.join(MB.split('|')[4:]), 80, octave=12)
    s.pad(PAD, bar(40), B, 74, 52, 72)
    s.cc(PAD, bar(40), 11, 122)
    s.bass(CB, bar(40), B, [(0, 2.9, 'r'), (3, 1, '5')], 36, 80)
    s.arp(HP, bar(40), B, ARP8, .5, 55, 60)
    s.bass(PZ, bar(40), B, PIZZ, 43, 74)
    for b in (40, 44, 46):
        s.note(TI, bar(b), 2, lowest(chord(B[b - 40])['root'], 40), 82)
    for k in range(8):
        s.note(TI, bar(47) + k * .5, .4, 'D3', 60 + k * 5)
    s.drum(bar(40), 8, {**SHAKE, **TAMB})
    s.drum(bar(40), 1, {49: [(0, 52)]})

    # ponte de volta (48-51): desacelera e cai no início do loop
    O = chart('C D Em D')
    s.pad(PAD, bar(48), O, 62, 52, 71)
    s.ramp(PAD, bar(48), bar(52) - .25, 115, 48)
    s.arp(HP, bar(48), O, ARP8, .5, 55, 56)
    s.mel(FL, bar(48), 'E5:1.5 D5:.5 C5:1 E5:1 | F#5:1.5 E5:.5 D5:1 A4:1 | B4:2 G4:2 | A4:2 F#4:1 A4:1', 80)
    s.ramp(FL, bar(50), bar(52) - .25, 127, 96)
    s.cc(FL, bar(52) - .1, 11, 127)
    s.bass(CB, bar(48), O, [(0, 4, 'r')], 36, 56)
    s.mel(CE, bar(50), 'G5:.5 F#5:.5 E5:.5 B5:1.5 r:1', 62)
    s.drum(bar(48), 2, SHAKE, 0.7)
    s.drum(bar(50), 2, SHAKE, 0.5)
    return s


def explore2():
    """Trilha Travessa: brincalhona e misteriosa, Mi dórico, 104 BPM com swing, loop de 2m."""
    s = Song('explore2', 104, 52, loop=True, seed=22, swing=0.07)
    CL, BN, PZ, MR, PAD, FL, GL, VN, HP, OB, HN, XY = 0, 1, 2, 3, 4, 5, 6, 7, 8, 10, 11, 12
    s.inst(CL, 71, 104, 58, 50)
    s.inst(BN, 70, 100, 66, 40)
    s.inst(PZ, 45, 88, 80, 45)
    s.inst(MR, 12, 86, 46, 45)
    s.inst(PAD, 49, 78, 64, 70)
    s.inst(FL, 73, 102, 74, 60)
    s.inst(GL, 9, 70, 88, 65)
    s.inst(VN, 48, 94, 56, 60)
    s.inst(HP, 46, 88, 50, 60)
    s.inst(OB, 68, 100, 62, 55)
    s.inst(HN, 60, 90, 72, 65)
    s.inst(XY, 13, 74, 84, 50)
    s.inst(9, 0, 84, 64, 35)

    A = chart('Em A Em A C D Bm B7')
    B = chart('Am Em Am B7 C G Am B7')
    MA = ('E4:.5 G4:.5 B4:.5 r:.5 A4:.5 G4:.5 F#4:1 | E4:.5 F#4:.5 A4:.5 C#5:.5 r:.5 B4:.5 A4:1 |'
          'B4:.5 G4:.5 E5:1 D5:.5 B4:.5 G4:1 | A4:.5 C#5:.5 E5:.5 r:.5 C#5:.5 A4:.5 E4:1 |'
          'G4:.5 C5:.5 E5:1.5 D5:.5 C5:1 | F#4:.5 A4:.5 D5:1.5 C5:.5 A4:1 |'
          'B4:1 F#4:.5 B4:.5 D5:1 C#5:.5 B4:.5 | A4:.5 B4:.5 D#5:1 F#5:1.5 r:.5')
    MB = ('C5:1.5 B4:.5 A4:1 E4:1 | G4:1.5 F#4:.5 E4:2 | A4:1 C5:1 E5:1 D5:.5 C5:.5 | B4:2 A4:1 F#4:1 |'
          'E5:1.5 D5:.5 C5:1 G4:1 | D5:1.5 C5:.5 B4:2 | C5:1 A4:1 E5:1 C5:1 | B4:2 D#5:1 F#5:1')
    OOMPAH = [(0, .35, 'r'), (1, .35, '5'), (2, .35, 'r'), (3, .35, '5'), (3.5, .3, '3')]
    MAR = [0, 2, 1, 2, 0, 2, 1, 3]
    WOOD = {77: [(0, 62), (2, 54)], 76: [(1.5, 44), (3.5, 50)]}
    TAMB = {54: [(1, 46), (3, 52)]}
    SHK = {70: [(k * .5, 30 if k % 2 == 0 else 44) for k in range(8)]}
    STAB = [(.5, .18), (1.5, .18), (2.5, .18), (3.5, .18)]

    def bar(n):
        return n * 4

    # intro (0-3)
    I = chart('Em A Em A')
    s.arp(MR, 0, I, MAR, .5, 59, 64, leg=.9)
    s.drum(0, 4, WOOD)
    s.bass(PZ, 0, I, [(0, .4, 'r'), (2, .4, '5')], 40, 70)
    s.mel(GL, bar(2), 'B5:.5 E6:.5 r:3 | C#6:.5 E6:.5 r:3', 62, leg=.5)

    # A (4-11)
    s.mel(CL, bar(4), MA, 88, leg=.55)
    s.bass(BN, bar(4), A, OOMPAH, 40, 84)
    s.arp(MR, bar(4), A, MAR, .5, 59, 56, leg=.9)
    s.stabs(PZ, bar(4), A, STAB, 55, 67, 52)
    s.drum(bar(4), 8, WOOD)

    # A2 (12-19)
    s.mel(FL, bar(12), MA, 84, leg=.5, octave=12)
    s.mel(CL, bar(12), MA, 80, leg=.55)
    s.mel(XY, bar(16), ' | '.join(MA.split('|')[4:]), 58, leg=.5, octave=12)
    s.bass(BN, bar(12), A, OOMPAH, 40, 86)
    s.arp(MR, bar(12), A, MAR, .5, 59, 54, leg=.9)
    s.stabs(PZ, bar(12), A, STAB, 55, 67, 50)
    s.pad(PAD, bar(12), A, 44, 52, 67)
    s.drum(bar(12), 8, {**WOOD, **TAMB})
    s.sfx(bar(20), 'revcym2', 0.15)

    # B (20-27) lírico
    s.mel(OB, bar(20), MB, 90)
    s.guide(HN, bar(20), B, 52, 64, 60)
    s.pad(PAD, bar(20), B, 62, 52, 71)
    s.arp(HP, bar(20), B, [0, 1, 2, 3, 4, 3, 2, 1], .5, 52, 54)
    s.bass(BN, bar(20), B, [(0, 1.8, 'r'), (2, 1.8, '5')], 40, 70)
    s.bass(PZ, bar(20), B, [(0, .4, 'r'), (2, .4, '8')], 40, 60)
    s.drum(bar(20), 8, SHK)
    s.drum(bar(20), 8, {81: [(0, 42)]})
    s.sfx(bar(28), 'revcym2', 0.15)

    # A3 (28-35)
    s.mel(CL, bar(28), MA, 92, leg=.55)
    s.mel(XY, bar(28), MA, 56, leg=.5, octave=12)
    s.bass(BN, bar(28), A, OOMPAH, 40, 88)
    s.arp(MR, bar(28), A, MAR, .5, 59, 58, leg=.9)
    s.stabs(PZ, bar(28), A, STAB, 55, 67, 56)
    s.guide(VN, bar(28), A, 64, 76, 50, per=2)
    s.drum(bar(28), 8, {**WOOD, **TAMB, **SHK})

    # B2 (36-43)
    s.mel(FL, bar(36), MB, 88, octave=12)
    s.mel(VN, bar(36), MB, 84)
    s.guide(HN, bar(36), B, 52, 64, 66)
    s.pad(PAD, bar(36), B, 66, 52, 71)
    s.arp(HP, bar(36), B, [0, 1, 2, 3, 4, 3, 2, 1], .5, 52, 56)
    s.bass(BN, bar(36), B, OOMPAH, 40, 82)
    s.arp(MR, bar(36), B, MAR, .5, 59, 50, leg=.9)
    s.drum(bar(36), 8, {**WOOD, **TAMB})

    # parada (44-47)
    T = chart('C D B7 B7')
    for i, c in enumerate(T[:3]):
        for ch, lo, hi, v in ((PZ, 48, 67, 82), (HN, 52, 64, 74), (VN, 60, 72, 74)):
            s.chord_at(ch, bar(44 + i), .4, tones(c, lo, hi), v)
        s.bass(BN, bar(44 + i), [c], [(0, .4, 'r')], 40, 92)
    s.drum(bar(44), 3, {77: [(0, 80)]})
    s.mel(CL, bar(44), 'G4:.5 C5:.5 E5:.5 G5:.5 r:2 | A4:.5 D5:.5 F#5:.5 A5:.5 r:2 |'
          'D#5:.25 E5:.25 D#5:.25 E5:.25 D#5:.25 F#5:.25 A5:.25 B5:.25 r:2 | r:4', 92, leg=.6)
    s.mel(XY, bar(46), 'D#6:.25 E6:.25 D#6:.25 E6:.25 D#6:.25 F#6:.25 A6:.25 B6:.25 r:2', 56, leg=.6)
    s.pad(PAD, bar(47), ['B7'], 50, 52, 71)
    s.mel(GL, bar(47), 'r:2 F#6:.5 D#6:.5 B5:1', 60, leg=.6)
    s.sfx(bar(48), 'revcym4', 0.18)

    # ponte de volta (48-51): o groove se desmonta até sobrar o da introdução
    O = chart('Em A Em A')
    s.mel(CL, bar(48), ' | '.join(MA.split('|')[:2]) + ' | r:4 | r:4', 84, leg=.55)
    s.arp(MR, bar(48), O, MAR, .5, 59, 60, leg=.9)
    s.bass(BN, bar(48), O[:2], OOMPAH, 40, 76)
    s.bass(PZ, bar(50), O[2:], [(0, .4, 'r'), (2, .4, '5')], 40, 68)
    s.mel(GL, bar(50), 'B5:.5 E6:.5 r:3 | C#6:.5 E6:.5 r:3', 58, leg=.5)
    s.drum(bar(48), 2, {**WOOD, **TAMB}, 0.9)
    s.drum(bar(50), 2, WOOD, 0.9)
    return s


def battle1():
    """Duelo Runan: épica e urgente, Ré menor, 144 BPM, loop de 60 s."""
    s = Song('battle1', 144, 36, loop=True, seed=33, human=0.008)
    s.fx_level = 0.32
    s.eq = [(110, -5.0, 'low'), (6000, 4.0, 'high')]
    OS, CB, HN, TP, TB, BR, VN, CH, TR, TI, TK = 0, 1, 2, 3, 4, 5, 6, 7, 8, 10, 11
    s.inst(OS, 48, 100, 60, 40)
    s.inst(CB, 43, 100, 64, 40)
    s.inst(HN, 60, 108, 72, 60)
    s.inst(TP, 56, 100, 56, 55)
    s.inst(TB, 57, 100, 68, 50)
    s.inst(BR, 61, 94, 64, 50)
    s.inst(VN, 48, 92, 54, 60)
    s.inst(CH, 52, 88, 64, 75)
    s.inst(TR, 44, 84, 72, 65)
    s.inst(TI, 47, 104, 64, 55)
    s.inst(TK, 116, 96, 64, 45)
    s.inst(9, 48, 90, 64, 40)  # kit orquestral

    A = chart('Dm Dm Bb C Dm Dm Bb A')
    B = chart('Dm Bb F C Gm Bb A A')
    C = chart('Bb C Dm Dm Bb C A A')
    D = chart('Gm Gm Dm Dm Eb Eb A A')
    E = chart('Dm Bb C A')
    OST = [0, 0, 12, 0, 7, 0, 12, 0, 0, 0, 12, 0, 7, 12, 7, 5]
    MB = ('D5:1.5 A4:.5 D5:1 E5:1 | F5:1.5 E5:.5 D5:1 Bb4:1 | C5:1.5 A4:.5 C5:1 F5:1 | E5:2 D5:1 C5:1 |'
          'D5:1.5 Bb4:.5 G4:1 D5:1 | F5:1.5 G5:.5 F5:1 D5:1 | E5:2 C#5:1 E5:1 | A5:3 r:1')
    MC = ('F5:1 D5:.5 F5:.5 Bb5:2 | G5:1 E5:.5 G5:.5 C6:2 | A5:1.5 G5:.5 F5:1 E5:1 | D5:2 A4:1 D5:1 |'
          'F5:1 D5:.5 F5:.5 Bb5:2 | C6:1 Bb5:.5 A5:.5 G5:2 | A5:1.5 G5:.5 F5:1 E5:1 | C#5:2 E5:1 A5:1')
    ME = 'D5:1.5 A4:.5 D5:1 E5:1 | F5:1.5 E5:.5 D5:1 Bb4:1 | G5:1 E5:1 C5:1 E5:1 | C#5:2 E5:1 A5:1'
    KIT = {36: [(0, 96), (1.5, 76)], 38: [(1, 62), (3, 70)]}
    KIT_A = {36: [(0, 90), (1.5, 70)]}

    def bar(n):
        return n * 4

    def taikos(b0, bars, dense=True, g=1.0):
        for i in range(bars):
            t = bar(b0 + i)
            hits = [(0, 1), (.75, .55), (1.5, .8), (2, .7), (3, .9), (3.5, .6)] if dense else [(0, 1), (2, .8)]
            for b, v in hits:
                s.sfx(t + b, 'taiko', 0.5 * v * g, -0.25)
            if dense:
                s.sfx(t + 3.75, 'taikohi', 0.3 * g, 0.3)

    # A (0-7): ostinato e brasas
    s.ostinato(OS, 0, A, OST, .25, 45, 84, acc=(0, 4, 8, 12))
    s.bass(CB, 0, A, [(0, 1.4, 'r'), (1.5, 1.4, 'r'), (3, .9, '8')], 26, 92)
    s.stabs(BR, 0, A, [(0, .35), (1.5, .35), (3, .25), (3.5, .45)], 55, 70, 96, every=2, offset=1)
    s.guide(HN, bar(4), A[4:], 57, 69, 80)
    s.pad(TB, 0, A, 74, 38, 52)
    s.drum(0, 8, KIT_A)
    taikos(0, 8, g=.8)
    s.note(TI, 0, 1, 'D2', 112)
    s.sfx(0, 'boom', 0.45)
    s.drum(0, 1, {49: [(0, 90)]})
    s.sfx(bar(8), 'revcym2', 0.3)

    # B (8-15): tema
    s.mel(HN, bar(8), MB, 106, octave=-12)
    s.mel(TP, bar(8), MB, 98)
    s.ostinato(OS, bar(8), B, OST, .25, 45, 86, acc=(0, 4, 8, 12))
    s.bass(CB, bar(8), B, [(0, 1.4, 'r'), (1.5, 1.4, 'r'), (3, .9, '8')], 26, 96)
    s.pad(VN, bar(8), B, 64, 62, 74)
    s.pad(CH, bar(8), B, 66, 55, 69)
    s.pad(TB, bar(8), B, 80, 38, 52)
    s.drum(bar(8), 8, KIT)
    s.drum(bar(8), 1, {49: [(0, 96)]})
    taikos(8, 8)
    s.note(TI, bar(8), 1, 'D2', 116)
    s.note(TI, bar(12), 1, 'C2', 104)
    s.drum(bar(15) + 3, 1, {38: [(k * .25, 60 + k * 10) for k in range(4)]})
    s.sfx(bar(16), 'revcym2', 0.3)

    # C (16-23): tema no agudo + coro
    s.mel(TP, bar(16), MC, 104)
    s.mel(VN, bar(16), MC, 96)
    s.mel(HN, bar(16), MC, 100, octave=-12)
    s.ostinato(OS, bar(16), C, OST, .25, 45, 90, acc=(0, 4, 8, 12))
    s.bass(CB, bar(16), C, [(0, 1.4, 'r'), (1.5, 1.4, 'r'), (3, .9, '8')], 26, 100)
    s.pad(CH, bar(16), C, 92, 55, 72)
    s.pad(TB, bar(16), C, 90, 38, 55)
    s.stabs(BR, bar(16), C, [(3, .25), (3.5, .45)], 55, 70, 100, every=2, offset=1)
    s.drum(bar(16), 8, KIT, 1.08)
    s.drum(bar(16), 1, {49: [(0, 104)]})
    taikos(16, 8, g=1.1)
    for b in (16, 18, 20, 22):
        s.note(TI, bar(b), 1, lowest(chord(C[b - 16])['root'], 38), 112)
    s.sfx(bar(16), 'boom', 0.5)

    # D (24-31): tensão em meio-tempo
    for ch, v in ((CH, 96), (TR, 100)):
        s.cc(ch, bar(24), 11, v)
    s.pad(TR, bar(24), D, 78, 62, 77)
    s.pad(CH, bar(24), D, 80, 53, 67)
    s.ramp(TR, bar(28), bar(32) - .5, 100, 127)
    s.ostinato(OS, bar(24), D[:6], OST[::2], .5, 45, 74, acc=(0, 2, 4, 6), acc_amt=14)
    s.ostinato(OS, bar(30), D[6:], OST, .25, 45, 88, acc=(0, 4, 8, 12))
    s.bass(CB, bar(24), D, [(0, 2.4, 'r'), (2.5, 1.4, 'r')], 26, 96)
    s.stabs(TB, bar(24), D[:6], [(0, .6), (2.5, .6)], 38, 55, 104)
    s.stabs(BR, bar(30), D[6:], [(0, .3), (1, .3), (2, .3), (3, .3)], 55, 70, 100)
    s.mel(HN, bar(24), 'G4:1.5 D5:.5 Bb4:2 | r:4 | A4:1.5 D5:.5 F5:2 | r:4 |'
          'G4:1.5 Bb4:.5 Eb5:2 | r:4 | E5:1 C#5:1 A4:2 | r:4', 104)
    s.mel(TP, bar(31), 'A4:.5 C#5:.5 E5:.5 A5:.5 C#6:.5 E6:.5 A5:1', 90, leg=.8)
    taikos(24, 6, dense=False, g=.9)
    for k in range(16):
        s.sfx(bar(30) + k * .5, 'taiko' if k % 2 == 0 else 'taikohi', 0.25 + k * 0.025, -0.2 if k % 2 else 0.2)
    for k in range(32):
        s.note(TI, bar(30) + k * .25, .2, 'A1', 60 + k * 2)
    s.drum(bar(24), 1, {49: [(0, 70)]})
    s.sfx(bar(32), 'revcym4', 0.36)

    # E (32-35): volta com tudo e emenda no início
    for ch in (CH, TR):
        s.cc(ch, bar(32), 11, 127)
    s.mel(TP, bar(32), ME, 106)
    s.mel(HN, bar(32), ME, 104, octave=-12)
    s.mel(VN, bar(32), ME, 92, octave=12)
    s.ostinato(OS, bar(32), E, OST, .25, 45, 90, acc=(0, 4, 8, 12))
    s.bass(CB, bar(32), E, [(0, 1.4, 'r'), (1.5, 1.4, 'r'), (3, .9, '8')], 26, 100)
    s.pad(CH, bar(32), E, 90, 55, 72)
    s.pad(TB, bar(32), E, 88, 38, 55)
    s.drum(bar(32), 4, KIT, 1.05)
    s.drum(bar(32), 1, {49: [(0, 104)]})
    s.drum(bar(35) + 2, 1, {38: [(k * .25, 56 + k * 7) for k in range(8)]})
    taikos(32, 4, g=1.05)
    s.note(TI, bar(32), 1, 'D2', 116)
    s.sfx(bar(32), 'boom', 0.5)
    s.sfx(bar(36), 'revcym2', 0.26)  # cai no começo do loop
    return s


def battle2():
    """Fúria Selvagem: galope 3+3+2, Mi menor, 150 BPM, loop de 64 s."""
    s = Song('battle2', 150, 40, loop=True, seed=44, human=0.008)
    s.fx_level = 0.32
    s.eq = [(110, -5.0, 'low'), (6000, 4.0, 'high')]
    OS, CB, HN, TP, TB, BR, VN, CH, TR, TI, XY = 0, 1, 2, 3, 4, 5, 6, 7, 8, 10, 12
    s.inst(OS, 48, 100, 66, 40)
    s.inst(CB, 43, 100, 64, 40)
    s.inst(HN, 60, 106, 74, 60)
    s.inst(TP, 56, 100, 54, 55)
    s.inst(TB, 57, 100, 66, 50)
    s.inst(BR, 61, 96, 60, 50)
    s.inst(VN, 48, 96, 52, 60)
    s.inst(CH, 52, 86, 64, 75)
    s.inst(TR, 44, 84, 76, 65)
    s.inst(TI, 47, 104, 64, 55)
    s.inst(XY, 13, 76, 86, 50)
    s.inst(9, 48, 90, 64, 40)

    A = chart('Em Em C D Em Em C B')
    B = chart('Em C G D Am C B B')
    C = chart('C D Bm Em C D B B')
    D = chart('Am Am Em Em F F B B')
    E = chart('Em C D B Em C D B')
    GAL = [0, 12, 7, 0, 12, 7, 0, 12, 7, 0, 12, 7, 0, 12, 'T', 12]
    ACC = (0, 6, 12)
    BASS = [(0, 1.3, 'r'), (1.5, 1.3, 'r'), (3, .9, '8')]
    HITS = [(0, .4), (1.5, .4), (3, .3)]
    MB = ('E5:1.5 G5:1.5 B5:1 | C6:1.5 B5:1.5 G5:1 | B5:1.5 A5:1.5 G5:1 | F#5:2 A5:1 F#5:1 |'
          'E5:1.5 A5:1.5 C6:1 | G5:1.5 E5:1.5 C5:1 | D#5:1.5 F#5:1.5 A5:1 | B5:3 r:1')
    MC = ('E5:1 G5:1 C6:2 | D6:1 C6:.5 B5:.5 A5:2 | B5:1 F#5:1 D5:2 | E5:1 G5:1 B5:2 |'
          'C6:1 B5:.5 A5:.5 G5:2 | A5:1 B5:.5 C6:.5 D6:2 | D#6:2 C6:1 A5:1 | B5:4')
    ME = ('B4:.5 E5:.5 G5:.5 B5:1.5 A5:.5 G5:.5 | G5:1.5 E5:.5 C5:1 E5:1 | F#5:1.5 A5:.5 D6:2 | D#6:1.5 B5:.5 F#5:2 |'
          'G5:1 F#5:.5 E5:.5 B5:2 | C6:1 B5:.5 A5:.5 G5:1 E5:1 | F#5:1 G5:.5 A5:.5 D6:1 C6:1 | B5:3 D#5:1')
    KIT = {36: [(0, 96), (1.5, 80), (3, 86)], 38: [(1, 60), (2, 72), (3.5, 50)]}
    KIT_A = {36: [(0, 92), (1.5, 74), (3, 80)]}

    def bar(n):
        return n * 4

    def taikos(b0, bars, g=1.0, sparse=False):
        for i in range(bars):
            t = bar(b0 + i)
            hits = [(0, 1), (2, .7)] if sparse else [(0, 1), (1.5, .85), (3, .9), (3.5, .45), (3.75, .55)]
            for b, v in hits:
                s.sfx(t + b, 'taiko' if b < 3.5 else 'taikohi', 0.5 * v * g, 0.25 if b % 1 else -0.2)

    # A (0-7)
    s.ostinato(OS, 0, A, GAL, .25, 47, 84, acc=ACC)
    s.bass(CB, 0, A, BASS, 28, 94)
    s.stabs(BR, 0, A, HITS, 55, 71, 92)
    s.guide(HN, 0, A, 55, 67, 76, per=4)
    s.drum(0, 8, KIT_A)
    taikos(0, 8, .85)
    s.note(TI, 0, 1, 'E2', 112)
    s.sfx(0, 'boom', 0.45)
    s.drum(0, 1, {49: [(0, 92)]})
    s.mel(XY, bar(6), 'B5:.5 E6:.5 G6:.5 B6:.5 r:2 | B5:.5 D#6:.5 F#6:.5 B6:.5 r:2', 62, leg=.5)
    s.sfx(bar(8), 'revcym2', 0.3)

    # B (8-15) tema nos trompetes
    s.mel(TP, bar(8), MB, 102)
    s.mel(HN, bar(8), MB, 100, octave=-12)
    s.ostinato(OS, bar(8), B, GAL, .25, 47, 86, acc=ACC)
    s.bass(CB, bar(8), B, BASS, 28, 96)
    s.pad(CH, bar(8), B, 70, 55, 70)
    s.pad(TB, bar(8), B, 80, 40, 55)
    s.drum(bar(8), 8, KIT)
    s.drum(bar(8), 1, {49: [(0, 98)]})
    taikos(8, 8)
    s.note(TI, bar(8), 1, 'E2', 114)
    s.drum(bar(15) + 3, 1, {38: [(k * .25, 60 + k * 10) for k in range(4)]})
    s.sfx(bar(16), 'revcym2', 0.28)

    # C (16-23) cordas cantam, trompas respondem
    s.mel(VN, bar(16), MC, 100)
    s.mel(XY, bar(16), MC, 50, leg=.4, octave=12)
    s.guide(HN, bar(16), C, 55, 67, 86, per=2)
    s.ostinato(OS, bar(16), C, GAL, .25, 47, 84, acc=ACC)
    s.bass(CB, bar(16), C, BASS, 28, 96)
    s.pad(CH, bar(16), C, 80, 55, 72)
    s.stabs(BR, bar(16), C, HITS, 55, 71, 90, every=2, offset=1)
    s.drum(bar(16), 8, KIT)
    s.drum(bar(16), 1, {49: [(0, 100)]})
    taikos(16, 8)
    s.sfx(bar(16), 'boom', 0.45)

    # D (24-31) tensão
    for ch, v in ((CH, 96), (TR, 100)):
        s.cc(ch, bar(24), 11, v)
    s.pad(TR, bar(24), D, 80, 62, 77)
    s.pad(CH, bar(24), D, 82, 53, 69)
    s.ramp(TR, bar(28), bar(32) - .5, 100, 127)
    s.ostinato(OS, bar(24), D[:6], [0, 12, 7, 0, 12, 7, 0, 12], .5, 47, 72, acc=(0, 3, 6), acc_amt=14)
    s.ostinato(OS, bar(30), D[6:], GAL, .25, 47, 90, acc=ACC)
    s.bass(CB, bar(24), D, [(0, 2.9, 'r'), (3, .9, 'r')], 28, 94)
    s.stabs(TB, bar(24), D[:6], [(0, 1.2), (1.5, 1.2)], 40, 55, 100, every=2)
    s.mel(HN, bar(24), 'E4:1.5 A4:1.5 C5:1 | r:4 | B4:1.5 E5:1.5 G5:1 | r:4 | C5:1.5 F5:1.5 A5:1 | r:4 |'
          'B4:1.5 D#5:1.5 F#5:1 | r:4', 104)
    s.mel(TP, bar(30), 'r:4 | B4:.5 D#5:.5 F#5:.5 B5:.5 D#6:.5 F#6:.5 B5:1', 90, leg=.8)
    s.stabs(BR, bar(30), D[6:], [(0, .3), (1.5, .3), (3, .3)], 55, 71, 100)
    taikos(24, 6, .9, sparse=True)
    for k in range(16):
        s.sfx(bar(30) + k * .5, 'taiko' if k % 2 == 0 else 'taikohi', 0.25 + k * 0.025, -0.2 if k % 2 else 0.2)
    for k in range(32):
        s.note(TI, bar(30) + k * .25, .2, 'B1', 60 + k * 2)
    s.drum(bar(24), 1, {49: [(0, 72)]})
    s.sfx(bar(32), 'revcym4', 0.36)

    # E (32-39) tudo junto, emenda no início
    for ch in (CH, TR):
        s.cc(ch, bar(32), 11, 127)
    s.mel(TP, bar(32), ME, 106)
    s.mel(HN, bar(32), ME, 102, octave=-12)
    s.mel(VN, bar(32), ME, 90)
    s.ostinato(OS, bar(32), E, GAL, .25, 47, 90, acc=ACC)
    s.bass(CB, bar(32), E, BASS, 28, 100)
    s.pad(CH, bar(32), E, 90, 55, 72)
    s.pad(TB, bar(32), E, 86, 40, 55)
    s.stabs(BR, bar(32), E, [(3, .3)], 55, 71, 96)
    s.drum(bar(32), 8, KIT, 1.06)
    s.drum(bar(32), 1, {49: [(0, 104)]})
    s.drum(bar(36), 1, {49: [(0, 90)]})
    s.drum(bar(39) + 2, 1, {38: [(k * .25, 56 + k * 7) for k in range(8)]})
    taikos(32, 8, 1.05)
    s.note(TI, bar(32), 1, 'E2', 116)
    s.sfx(bar(32), 'boom', 0.5)
    s.sfx(bar(40), 'revcym2', 0.26)
    return s


TRACKS = {'explore1': explore1, 'explore2': explore2, 'battle1': battle1, 'battle2': battle2}

if __name__ == '__main__':
    fs_exe, sf2, out = sys.argv[1:4]
    os.makedirs(out, exist_ok=True)
    for name in (sys.argv[4:] or list(TRACKS)):
        build(TRACKS[name](), fs_exe, sf2, out)
