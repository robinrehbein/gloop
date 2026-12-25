#!/usr/bin/env python3
"""Misst die fertigen WAVs von der Platte: Pegel, Lautheit, DC, Naht, Spektrum."""
import cmath
import glob
import math
import os
import struct
import sys
import wave

from dsp import LOOP_GUARD, LOOP_LEAD, loudness
from make_audio import ROOT


def db(x):
    return 20.0 * math.log10(max(x, 1e-9))


def rms(b):
    return math.sqrt(sum(x * x for x in b) / max(1, len(b)))


def fft(x):
    n = len(x)
    if n == 1:
        return x
    e, o = fft(x[::2]), fft(x[1::2])
    t = [cmath.exp(-2j * math.pi * k / n) * o[k] for k in range(n // 2)]
    return [a + b for a, b in zip(e, t)] + [a - b for a, b in zip(e, t)]


def spectrum(b, sr):
    """Leistungsgewichteter Schwerpunkt, Anteil ueber 200 Hz und ueber 4 kHz."""
    size = 2048
    power = [0.0] * (size // 2)
    hop = max(size, len(b) // 40)
    for s in range(0, max(1, len(b) - size // 2), hop):
        f = b[s:s + size] + [0.0] * max(0, size - len(b[s:s + size]))
        f = [v * (0.5 - 0.5 * math.cos(2 * math.pi * i / size)) for i, v in enumerate(f)]
        for k, c in enumerate(fft(f)[:size // 2]):
            power[k] += abs(c) ** 2
    tot = sum(power) or 1e-12
    hzs = [k * sr / size for k in range(size // 2)]
    return (sum(p * h for p, h in zip(power, hzs)) / tot, sum(p for p, h in zip(power, hzs) if h > 200) / tot,
            sum(p for p, h in zip(power, hzs) if h > 4000) / tot)


def main():
    bad = []
    total = 0
    print("%-20s %6s %6s %6s %6s %8s %6s %5s %5s  Naht" % ("Datei", "s", "Peak", "RMS", "LUFS", "DC", "Hz", ">200", ">4k"))
    for path in sorted(glob.glob(os.path.join(ROOT, "*", "*.wav"))):
        name = os.path.basename(path)[:-4]
        if len(sys.argv) > 1 and not name.startswith(tuple(sys.argv[1:])):
            continue
        total += os.path.getsize(path)
        music = os.sep + "music" + os.sep in path
        with wave.open(path) as w:
            sr, n = w.getframerate(), w.getnframes()
            b = [v / 32768.0 for v in struct.unpack("<%dh" % n, w.readframes(n))]
        if music:  # nur die eigentliche Schleife messen
            b = b[LOOP_LEAD:-LOOP_GUARD]
            n = len(b)
        peak = max(abs(v) for v in b)
        dc = sum(b) / n
        cen, above, high = spectrum(b, sr)
        seam = ""
        if music:
            steps = sorted(abs(b[i + 1] - b[i]) for i in range(n - 1))
            jump, typ = abs(b[0] - b[-1]), steps[int(n * 0.99)]
            k = sr // 2
            edge = db(rms(b[-k:] + b[:k])) - db(rms(b))
            seam = "Sprung %.4f (P99 %.4f), Rand %+.1f dB" % (jump, typ, edge)
            if jump > typ or edge < -6.0:
                bad.append(name + ": Naht")
        elif abs(b[0]) > 0.01 or abs(b[-1]) > 0.01:
            bad.append(name + ": harter Rand")
        print("%-20s %6.2f %6.1f %6.1f %6.1f %8.5f %6.0f %5.2f %5.2f  %s" % (
            name, n / sr, db(peak), db(rms(b)), loudness(b, sr, not music), dc, cen, above, high, seam))
        if peak > 0.9:
            bad.append(name + ": Spitze")
        if abs(dc) > 0.002:
            bad.append(name + ": DC")
        if cen > 2200 or high > 0.15:
            bad.append(name + ": schrill")
        if above < 0.4:
            bad.append(name + ": auf Handylautsprecher duenn")
    print("Gesamt %.2f MB" % (total / 1e6))
    print("Auffaellig: " + (", ".join(bad) if bad else "nichts"))


if __name__ == "__main__":
    main()
