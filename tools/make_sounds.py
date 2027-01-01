"""Makes the short sounds of the app: python tools/make_sounds.py"""
import math
import struct
import wave
from pathlib import Path

RATE = 44100
OUT = Path(__file__).resolve().parent.parent / "Resources" / "Sounds"


def tone(length, freq, partials, decay, attack=0.004, glide=1.0):
    """A struck note: partials are (ratio, volume, decay factor); glide bends the pitch."""
    n = int(length * RATE)
    out = [0.0] * n
    for ratio, volume, faster in partials:
        phase = 0.0
        for i in range(n):
            t = i / RATE
            f = freq * ratio * glide ** min(1.0, t / 0.07)
            phase += 2 * math.pi * f / RATE
            rise = min(1.0, t / attack)
            out[i] += math.sin(phase) * volume * rise * math.exp(-t * faster / decay)
    return out


def mix(length, *parts):
    """Puts (start, volume, samples) together."""
    out = [0.0] * int(length * RATE)
    for start, volume, samples in parts:
        at = int(start * RATE)
        for i, s in enumerate(samples):
            if at + i < len(out):
                out[at + i] += s * volume
    return out


def save(name, samples, peak):
    top = max(abs(s) for s in samples) or 1
    n = len(samples)
    fade = int(0.03 * RATE)
    data = bytearray()
    for i, s in enumerate(samples):
        end = min(1.0, (n - i) / fade)
        data += struct.pack("<h", int(s / top * peak * end * 32767))
    OUT.mkdir(parents=True, exist_ok=True)
    with wave.open(str(OUT / f"{name}.wav"), "wb") as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(RATE)
        w.writeframes(bytes(data))
    print(f"{name}: {n / RATE:.2f} s")


SOFT = [(1, 1.0, 1.0), (2, 0.25, 1.8), (3, 0.08, 2.6)]
GLASS = [(1, 1.0, 1.0), (2.76, 0.35, 2.2), (5.4, 0.12, 3.6)]
BELL = [(0.5, 0.35, 0.6), (1, 1.0, 1.0), (1.19, 0.45, 1.3), (1.5, 0.3, 1.6), (2, 0.5, 1.7), (2.74, 0.25, 2.4), (3.76, 0.12, 3.4)]
SQUARE = [(1, 1.0, 1.0), (3, 0.3, 1.0), (5, 0.12, 1.0)]

save("tick", mix(0.18, (0, 1, tone(0.16, 1568, GLASS, 0.035, 0.001)), (0.045, 0.7, tone(0.13, 2093, SOFT, 0.03, 0.001))), 0.45)
save("success", mix(0.95, *[(i * 0.075, 0.8 + 0.08 * i, tone(0.6, f, SOFT, 0.17)) for i, f in enumerate([523.25, 659.25, 783.99, 1046.5])]), 0.6)
save("bell", tone(2.2, 587.33, BELL, 0.62, 0.002), 0.75)
save("chime", mix(1.7, (0, 1, tone(1.2, 1318.5, GLASS, 0.36)), (0.16, 1, tone(1.4, 987.77, GLASS, 0.44))), 0.7)
save("soft", mix(1.3, (0, 1, tone(0.9, 440, SOFT, 0.3, 0.03)), (0.2, 1, tone(1.05, 659.25, SOFT, 0.34, 0.03))), 0.7)
save("pop", mix(0.55, (0, 1, tone(0.25, 420, [(1, 1.0, 1.0)], 0.07, 0.002, 2.6)), (0.17, 0.8, tone(0.3, 560, [(1, 1.0, 1.0)], 0.08, 0.002, 2.4))), 0.8)
save("digital", mix(0.62, *[(s, 1, tone(0.1, f, SQUARE, 0.12, 0.002)) for s, f in [(0, 1046.5), (0.12, 1046.5), (0.3, 1318.5), (0.42, 1318.5)]]), 0.5)
