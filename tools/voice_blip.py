# Gera o "bip" 8-bit das falas dos NPCs (onda quadrada suave + envelope curto). Uso: python tools/voice_blip.py
import math, struct, wave
RATE, FREQ, DUR = 44100, 587.0, 0.075  # Ré5, 75 ms; o tom de cada NPC muda no jogo (PlaybackSpeed)
n = int(RATE * DUR)
frames = bytearray()
for i in range(n):
    t = i / RATE
    sq = 1.0 if math.sin(2 * math.pi * FREQ * t) >= 0 else -1.0
    tri = 2 / math.pi * math.asin(math.sin(2 * math.pi * FREQ * t))
    s = 0.55 * sq + 0.45 * tri  # quadrada amaciada com triângulo
    attack = min(1.0, t / 0.004)
    decay = math.exp(-t / 0.028)
    frames += struct.pack('<h', int(s * attack * decay * 0.55 * 32767))
with wave.open('assets/audio/voice_blip.wav', 'wb') as w:
    w.setnchannels(1); w.setsampwidth(2); w.setframerate(RATE); w.writeframes(bytes(frames))
print('ok', n)
