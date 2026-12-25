"""Klangbausteine fuer make_audio.py. Nur Standardbibliothek, deterministisch."""
import math
import random
import struct
import wave
import zlib

TAU = 2.0 * math.pi


def rng_for(name):
    return random.Random(zlib.crc32(name.encode("utf-8")))


def hz(midi):
    return 440.0 * 2.0 ** ((midi - 69) / 12.0)


def zeros(n):
    return [0.0] * int(n)


def add(dst, src, pos, gain=1.0):
    """Mischt linear, dst waechst bei Bedarf."""
    pos = int(pos)
    need = pos + len(src)
    if need > len(dst):
        dst.extend([0.0] * (need - len(dst)))
    dst[pos:need] = [a + b * gain for a, b in zip(dst[pos:need], src)]


def add_wrap(dst, src, pos, gain=1.0):
    """Mischt modulo Schleifenlaenge: Ausklang laeuft in den Anfang."""
    size = len(dst)
    pos = int(pos) % size
    done = 0
    while done < len(src):
        n = min(size - pos, len(src) - done)
        dst[pos:pos + n] = [a + b * gain for a, b in zip(dst[pos:pos + n], src[done:done + n])]
        done += n
        pos = 0


def shape(buf, sr, attack, release):
    """Weicher Cosinus-An- und Ausklang."""
    n = len(buf)
    a = min(n // 2, max(1, int(attack * sr)))
    r = min(n - a, max(1, int(release * sr)))
    for i in range(a):
        buf[i] *= 0.5 - 0.5 * math.cos(math.pi * i / a)
    for i in range(r):
        buf[n - 1 - i] *= 0.5 - 0.5 * math.cos(math.pi * i / r)
    return buf


def damped(freq, parts, dur, sr, attack=0.002):
    """Summe gedaempfter Teiltoene: (Verhaeltnis, Pegel, T60)."""
    n = int(dur * sr)
    out = zeros(n)
    for ratio, amp, t60 in parts:
        f = freq * ratio
        if f > sr * 0.42:
            continue
        w = TAU * f / sr
        d = 10.0 ** (-3.0 / (t60 * sr))
        c1 = 2.0 * d * math.cos(w)
        c2 = d * d
        y1 = 0.0
        y2 = -math.sin(w) * amp / d
        for i in range(n):
            y = c1 * y1 - c2 * y2
            out[i] += y
            y2 = y1
            y1 = y
    return shape(out, sr, attack, min(0.08, dur * 0.3))


def glass(f, dur, sr, bright=1.0):
    return damped(f, [(1.0, 1.0, dur * 1.1), (1.0035, 0.35, dur), (2.0, 0.22 * bright, dur * 0.55),
                      (2.76, 0.16 * bright, dur * 0.3), (5.4, 0.05 * bright, dur * 0.12)], dur, sr, 0.004)


def marimba(f, dur, sr, bright=1.0):
    return damped(f, [(1.0, 1.0, dur), (2.0, 0.12, dur * 0.5), (3.93, 0.28 * bright, dur * 0.28),
                      (9.2, 0.06 * bright, dur * 0.09)], dur, sr, 0.002)


def kalimba(f, dur, sr, bright=1.0):
    return damped(f, [(1.0, 1.0, dur), (2.0, 0.30, dur * 0.6), (3.0, 0.10 * bright, dur * 0.4),
                      (5.42, 0.10 * bright, dur * 0.12)], dur, sr, 0.003)


def pluck(f, dur, sr, bright=1.0):
    parts = [(k * (1.0 + 0.0004 * k * k), bright ** (k - 1) / k ** 1.25, dur / (1.0 + 0.45 * (k - 1)))
             for k in range(1, 9)]
    return damped(f, parts, dur, sr, 0.003)


def bass(f, dur, sr, bright=1.0):
    """Grundton mit kraeftigen Obertoenen, damit Handylautsprecher ihn hoerbar machen."""
    return damped(f, [(1.0, 1.0, dur), (2.0, 0.6 * bright, dur * 0.8), (3.0, 0.35 * bright, dur * 0.6),
                      (4.0, 0.16 * bright, dur * 0.4)], dur, sr, 0.012)


def pad(f, dur, sr, rnd, bright=0.5, attack=0.35, release=0.45):
    n = int(dur * sr)
    out = zeros(n)
    for k in range(1, 7):
        for det in (-0.0021, 0.0019):
            fk = f * k * (1.0 + det * (0.7 + 0.6 * rnd.random()))
            if fk > sr * 0.4:
                continue
            w = TAU * fk / sr
            ph = rnd.random() * TAU
            amp = bright ** (k - 1) / k * 0.5
            c = 2.0 * math.cos(w)
            y1 = math.sin(ph) * amp
            y2 = math.sin(ph - w) * amp
            for i in range(n):
                out[i] += y1
                y1, y2 = c * y1 - y2, y1
    # Leistungsgleiche Flanken: ueberlappende Akkorde blenden ohne Lautstaerkeloch.
    a, r = int(n * attack), int(n * release)
    for i in range(a):
        out[i] *= math.sin(0.5 * math.pi * i / a)
    for i in range(r):
        out[n - 1 - i] *= math.sin(0.5 * math.pi * i / r)
    return out


def drop(f, dur, sr, bend=-0.35, bend_time=0.02, over=0.12):
    """Tropfen: Blasenresonanz, die auf den Zielton gleitet."""
    n = int(dur * sr)
    out = zeros(n)
    ph = 0.0
    k_env = math.log(1000.0) / (dur * sr)
    step = TAU / sr
    decay = math.exp(-1.0 / (bend_time * sr))
    b = bend
    for i in range(n):
        ph += f * (1.0 + b) * step
        b *= decay
        out[i] = (math.sin(ph) + over * math.sin(2.0 * ph)) * math.exp(-k_env * i)
    return shape(out, sr, 0.004, min(0.05, dur * 0.3))


def chirp(f0, f1, dur, sr, over=0.2, vib=0.0, vib_rate=0.0, curve=1.0):
    n = int(dur * sr)
    out = zeros(n)
    ph = 0.0
    ratio = f1 / f0
    for i in range(n):
        x = i / n
        f = f0 * ratio ** (x ** curve)
        if vib:
            f *= 1.0 + vib * math.sin(TAU * vib_rate * i / sr)
        ph += TAU * f / sr
        out[i] = (math.sin(ph) + over * math.sin(2 * ph) + over * 0.4 * math.sin(3 * ph)) * (1.0 - x) ** 1.6
    return shape(out, sr, 0.006, dur * 0.3)


def noise(dur, sr, rnd, f0, f1=None, q=1.2, mode="bp", attack=0.004, power=2.0):
    """Gefiltertes Rauschen (SVF) mit gleitender Mittenfrequenz."""
    n = int(dur * sr)
    f1 = f1 or f0
    out = zeros(n)
    low = band = 0.0
    damp = 1.0 / q
    g = 0.0
    uni = rnd.uniform
    for i in range(n):
        if i & 31 == 0:
            g = 2.0 * math.sin(math.pi * min(sr / 7.0, f0 * (f1 / f0) ** (i / n)) / sr)
        low += g * band
        high = uni(-1.0, 1.0) - low - damp * band
        band += g * high
        out[i] = (band if mode == "bp" else low) * (1.0 - i / n) ** power
    return shape(out, sr, attack, dur * 0.25)


def drum(f, dur, sr, rnd, slap=0.25, punch=1.2):
    n = int(dur * sr)
    out = zeros(n)
    ph = 0.0
    k_env = math.log(1000.0) / (dur * sr)
    for i in range(n):
        ph += TAU * f * (1.0 + punch * math.exp(-i / (0.018 * sr))) / sr
        s = math.sin(ph) + 0.35 * math.sin(1.59 * ph) + 0.22 * math.sin(2.14 * ph)
        out[i] = math.tanh(1.5 * s) * math.exp(-k_env * i)
    shape(out, sr, 0.002, dur * 0.3)
    add(out, noise(0.045, sr, rnd, 1400.0, 700.0, 0.9), 0, slap)
    return out


FORMANTS = {
    "a": (800.0, 1250.0, 2700.0), "e": (460.0, 1950.0, 2700.0), "i": (320.0, 2250.0, 3000.0),
    "o": (460.0, 850.0, 2600.0), "u": (330.0, 760.0, 2400.0), "m": (260.0, 900.0, 2200.0),
}


def _formant_gain(f, fm):
    g = 0.0
    for centre, width, level in zip(fm, (110.0, 160.0, 240.0), (1.0, 0.55, 0.22)):
        x = (f - centre) / width
        g += level / (1.0 + x * x)
    return g + 0.02


def voice(pitch, vowels, dur, sr, rnd, size=1.2, vib=0.012, vib_rate=6.0, rough=0.0,
          breath=0.04, attack=0.03, release=0.12, tilt=0.8):
    """Formantstimme. pitch/vowels sind Stuetzpunkte, ueber die Dauer verteilt."""
    n = int(dur * sr)
    out = zeros(n)
    block = 64
    ph = 0.0
    jitter = 0.0

    def lerp_points(points, x):
        p = x * (len(points) - 1)
        i = min(int(p), len(points) - 2) if len(points) > 1 else 0
        t = p - i
        t = t * t * (3.0 - 2.0 * t)
        return points[i], points[min(i + 1, len(points) - 1)], t

    prev = None
    for start in range(0, n, block):
        x = start / n
        a, b, t = lerp_points(pitch, x)
        jitter = jitter * 0.9 + rnd.uniform(-1.0, 1.0) * 0.0022
        f = a * (b / a) ** t * (1.0 + jitter + vib * min(1.0, x * 3.0) * math.sin(TAU * vib_rate * start / sr))
        va, vb, t = lerp_points(vowels, x)
        fm = [(p + (q - p) * t) * size for p, q in zip(FORMANTS[va], FORMANTS[vb])]
        count = max(1, min(26, int(min(5200.0, sr * 0.42) / f)))
        amps = [_formant_gain(f * k, fm) / k ** tilt for k in range(1, count + 1)]
        amps[0] += 0.18
        old = (prev or [0.0] * count)[:count]
        old += [0.0] * (count - len(old))
        w = TAU * f / sr
        m = min(block, n - start)
        for k in range(count):
            a0 = old[k]
            da = (amps[k] - a0) / block
            kw = w * (k + 1)
            p0 = ph * (k + 1)
            for i in range(m):
                out[start + i] += (a0 + da * i) * math.sin(p0 + kw * i)
        ph = ph + w * m
        prev = amps
        if rough:
            for i in range(m):
                out[start + i] *= 1.0 - rough * (0.5 + 0.5 * math.sin((ph - w * (m - i)) * 0.5))
    if breath:
        air = noise(dur, sr, rnd, 1500.0 * size, None, 0.8, attack=attack, power=0.6)
        add(out, air, 0, breath)
    return shape(out[:n], sr, attack, release)


def one_pole(buf, sr, cutoff, high=False, circular=False):
    a = 1.0 - math.exp(-TAU * cutoff / sr)
    s = 0.0
    if circular:
        for x in buf:
            s += a * (x - s)
    out = zeros(len(buf))
    for i, x in enumerate(buf):
        s += a * (x - s)
        out[i] = x - s if high else s
    return out


def reverb(buf, sr, wet, decay=2.0, damp=0.35, tail=0.0, circular=False):
    """Kleiner Hall. circular: erster Durchlauf fuellt die Speicher, zweiter ist eingeschwungen."""
    src = list(buf) + zeros(tail * sr)
    n = len(src)
    acc = zeros(n)
    for ms in (29.7, 37.1, 41.1, 43.7):
        size = int(ms * 0.001 * sr)
        fb = 10.0 ** (-3.0 * ms * 0.001 / decay)
        line = zeros(size)
        p = 0
        lp = 0.0
        for run in range(2 if circular else 1):
            last = run == (1 if circular else 0)
            for i in range(n):
                y = line[p]
                lp = y + (lp - y) * damp
                line[p] = src[i] + lp * fb
                p += 1
                if p == size:
                    p = 0
                if last:
                    acc[i] += y
    for ms in (5.0, 1.7):
        size = int(ms * 0.001 * sr)
        line = zeros(size)
        p = 0
        for run in range(2 if circular else 1):
            last = run == (1 if circular else 0)
            res = zeros(n) if last else None
            for i in range(n):
                y = line[p]
                x = acc[i] + y * 0.6
                line[p] = x
                p += 1
                if p == size:
                    p = 0
                if last:
                    res[i] = y - x * 0.6
        acc = res
    g = wet * 0.25
    return [d + w * g for d, w in zip(src, acc)]


def _biquad(buf, b0, b1, b2, a1, a2):
    x1 = x2 = y1 = y2 = 0.0
    out = zeros(len(buf))
    for i, x in enumerate(buf):
        y = b0 * x + b1 * x1 + b2 * x2 - a1 * y1 - a2 * y2
        x2, x1, y2, y1 = x1, x, y1, y
        out[i] = y
    return out


def k_weight(buf, sr):
    """K-Bewertung nach ITU-R BS.1770, fuer beliebige Abtastrate berechnet."""
    gain = 10.0 ** (3.99984385397 / 40.0)
    w = TAU * 1681.9744509555319 / sr
    al = math.sin(w) / (2.0 * 0.7071752369554193)
    c = math.cos(w)
    r = 2.0 * math.sqrt(gain) * al
    a0 = (gain + 1) - (gain - 1) * c + r
    out = _biquad(buf, gain * ((gain + 1) + (gain - 1) * c + r) / a0,
                  -2 * gain * ((gain - 1) + (gain + 1) * c) / a0,
                  gain * ((gain + 1) + (gain - 1) * c - r) / a0,
                  2 * ((gain - 1) - (gain + 1) * c) / a0, ((gain + 1) - (gain - 1) * c - r) / a0)
    w = TAU * 38.13547087613982 / sr
    al = math.sin(w) / (2.0 * 0.5003270373253953)
    c = math.cos(w)
    a0 = 1 + al
    return _biquad(out, (1 + c) / 2 / a0, -(1 + c) / a0, (1 + c) / 2 / a0, -2 * c / a0, (1 - al) / a0)


def loudness(buf, sr, momentary):
    """LUFS (mono). momentary: lautestes 400-ms-Fenster, sonst Mittel ueber alles."""
    sq = [x * x for x in k_weight(buf, sr)]
    if momentary:
        win = int(0.4 * sr)
        cur = best = sum(sq[:win])
        for i in range(win, len(sq)):
            cur += sq[i] - sq[i - win]
            if cur > best:
                best = cur
        power = best / win
    else:
        power = sum(sq) / len(sq)
    return -0.691 + 10.0 * math.log10(max(power, 1e-12))


def level(buf, sr, target, ceiling_db, momentary):
    g = 10.0 ** ((target - loudness(buf, sr, momentary)) / 20.0)
    peak = max(abs(x) for x in buf) or 1.0
    g = min(g, 10.0 ** (ceiling_db / 20.0) / peak)
    return [x * g for x in buf]


# QOA beginnt mit ungeuebtem Praediktor und liest am Schleifenende einen Wert zu weit:
# ohne Vorlauf (genau ein QOA-Frame) und Nachlauf knackt es bei jeder Wiederholung.
LOOP_LEAD = 5120
LOOP_GUARD = 256


def write_wav(path, buf, sr, loop=False):
    begin, end = LOOP_LEAD, LOOP_LEAD + len(buf)
    if loop:
        buf = buf[-LOOP_LEAD:] + buf + buf[:LOOP_GUARD]
    data = struct.pack("<%dh" % len(buf), *[max(-32767, min(32767, int(round(x * 32767.0)))) for x in buf])
    with wave.open(path, "wb") as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(sr)
        w.writeframes(data)
    if loop:  # smpl-Block: Godot liest Schleifenpunkte beim Import daraus
        body = struct.pack("<9I", 0, 0, int(1e9 / sr), 60, 0, 0, 0, 1, 0)
        body += struct.pack("<6I", 0, 0, begin, end, 0, 0)
        with open(path, "r+b") as f:
            f.seek(0, 2)
            f.write(b"smpl" + struct.pack("<I", len(body)) + body)
            size = f.tell()
            f.seek(4)
            f.write(struct.pack("<I", size - 8))
