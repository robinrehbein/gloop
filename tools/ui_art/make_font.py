"""Builds "Gloop Tropfen", the game's own display font (standard library only).

Every glyph is a set of centre lines. The stroke gets heavier towards the
baseline, like liquid gathering in a hanging drop, and all dots are drops.
Usage: python3 tools/ui_art/make_font.py
"""
import math
import os
import struct

UPM, ASC, DESC = 1000, 960, -260
B, CAP, X, ASCL = 62, 656, 470, 700


def radius(y):
    k = max(-0.25, min(1.2, y / 700.0))
    return 80.0 - 34.0 * k


def parse(spec):
    """Turns 'M x y L x y C .. A cx cy rx ry a0 a1' into polylines."""
    tok, i, lines, cur = spec.split(), 0, [], []
    num = lambda n: [float(v) for v in tok[i + 1:i + 1 + n]]
    while i < len(tok):
        c = tok[i]
        if c == "M":
            if len(cur) > 1:
                lines.append(cur)
            cur = [tuple(num(2))]
            i += 3
        elif c == "L":
            (x0, y0), (x1, y1) = cur[-1], num(2)
            cur += [(x0 + (x1 - x0) * t / 6, y0 + (y1 - y0) * t / 6) for t in range(1, 7)]
            i += 3
        elif c == "C":
            x0, y0 = cur[-1]
            x1, y1, x2, y2, x3, y3 = num(6)
            for t in (k / 14 for k in range(1, 15)):
                u = 1 - t
                cur.append((u**3 * x0 + 3 * u * u * t * x1 + 3 * u * t * t * x2 + t**3 * x3,
                            u**3 * y0 + 3 * u * u * t * y1 + 3 * u * t * t * y2 + t**3 * y3))
            i += 7
        elif c == "A":
            cx, cy, rx, ry, a0, a1 = num(6)
            n = max(4, int(abs(a1 - a0) / 10))
            for k in range(0 if not cur else 1, n + 1):
                a = math.radians(a0 + (a1 - a0) * k / n)
                cur.append((cx + rx * math.cos(a), cy + ry * math.sin(a)))
            i += 7
        else:
            raise ValueError(spec)
    if len(cur) > 1:
        lines.append(cur)
    out = []
    for ln in lines:  # sharp corners become separate strokes with round joins
        seg = [ln[0]]
        for k in range(1, len(ln)):
            if math.dist(seg[-1], ln[k]) < 0.5:
                continue
            seg.append(ln[k])
            if k + 1 < len(ln):
                a = math.atan2(ln[k][1] - seg[-2][1], ln[k][0] - seg[-2][0])
                b = math.atan2(ln[k + 1][1] - ln[k][1], ln[k + 1][0] - ln[k][0])
                if abs(math.remainder(b - a, math.tau)) > 0.6:
                    out.append(seg)
                    seg = [ln[k]]
        out.append(seg)
    return [s for s in out if len(s) > 1]


def stroke(pts):
    left, right, dirs = [], [], []
    for k, (x, y) in enumerate(pts):
        p, q = pts[max(0, k - 1)], pts[min(len(pts) - 1, k + 1)]
        d = math.atan2(q[1] - p[1], q[0] - p[0])
        dirs.append(d)
        r = radius(y)
        left.append((x - math.sin(d) * r, y + math.cos(d) * r))
        right.append((x + math.sin(d) * r, y - math.cos(d) * r))

    def cap(pt, start):
        r = radius(pt[1])
        return [(pt[0] + math.cos(start - math.pi * t / 8) * r, pt[1] + math.sin(start - math.pi * t / 8) * r) for t in range(1, 8)]
    return left + cap(pts[-1], dirs[-1] + math.pi / 2) + right[::-1] + cap(pts[0], dirs[0] - math.pi / 2)


def drop(x, y, r, lean=0.0):
    """Clockwise drop: round belly, tip pointing up."""
    body = [(x + r * math.cos(math.radians(a)), y + r * math.sin(math.radians(a))) for a in range(20, -201, -14)]
    return [(x + lean, y + r * 1.75), (x + r * 0.42 + lean * 0.5, y + r * 1.05)] + body + [(x - r * 0.42 + lean * 0.5, y + r * 1.05)]


BOWL = "A 190 266 190 204 0 360"
UML = [(-88, 0), (88, 0)]
S_UP = "M 372 560 C 325 635 260 656 192 656 C 80 656 12 600 12 512 C 12 400 120 382 197 364 C 295 341 392 312 392 208 C 392 112 300 62 200 62 C 110 62 40 100 0 165"
GLYPHS = {
    "A": "M 0 62 L 0 430 A 200 430 200 226 180 0 L 400 62 M 0 262 L 400 262",
    "B": "M 0 62 L 0 656 L 170 656 A 170 514 142 142 90 -90 L 0 372 M 170 372 L 195 372 A 195 217 155 155 90 -90 L 0 62",
    "C": "A 215 359 215 297 46 314",
    "D": "M 0 62 L 0 656 L 130 656 A 130 359 270 297 90 -90 L 0 62",
    "E": "M 335 656 L 120 656 A 120 536 120 120 90 180 L 0 182 A 120 182 120 120 180 270 L 340 62 M 0 365 L 285 365",
    "F": "M 335 656 L 120 656 A 120 536 120 120 90 180 L 0 62 M 0 345 L 275 345",
    "G": "A 215 359 215 297 48 350 M 427 318 L 260 318",
    "H": "M 0 62 L 0 656 M 400 62 L 400 656 M 0 365 L 400 365",
    "I": "M 0 62 L 0 656",
    "J": "M 290 656 L 290 212 A 145 212 145 150 0 -165",
    "K": "M 0 62 L 0 656 M 365 656 L 70 350 L 380 62 M 0 350 L 70 350",
    "L": "M 0 656 L 0 182 A 120 182 120 120 180 270 L 320 62",
    "M": "M 0 62 L 0 656 L 255 270 L 510 656 L 510 62",
    "N": "M 0 62 L 0 656 L 410 62 L 410 656",
    "O": "A 235 359 235 297 0 360",
    "P": "M 0 62 L 0 656 L 190 656 A 190 490 175 166 90 -90 L 0 324",
    "Q": "A 235 359 235 297 0 360 M 300 205 L 450 30",
    "R": "M 0 62 L 0 656 L 190 656 A 190 490 175 166 90 -90 L 0 324 M 195 324 L 370 62",
    "S": S_UP,
    "T": "M 0 656 L 440 656 M 220 656 L 220 62",
    "U": "M 0 656 L 0 262 A 200 262 200 200 180 360 L 400 656",
    "V": "M 0 656 L 215 62 L 430 656",
    "W": "M 0 656 L 160 62 L 330 520 L 500 62 L 660 656",
    "X": "M 0 656 L 400 62 M 400 656 L 0 62",
    "Y": "M 0 656 L 205 340 L 410 656 M 205 340 L 205 62",
    "Z": "M 0 656 L 380 656 L 0 62 L 390 62",
    "a": BOWL + " M 380 470 L 380 62",
    "b": "M 0 700 L 0 62 M 380 266 " + BOWL,
    "c": "A 188 266 188 204 50 310",
    "d": BOWL + " M 380 700 L 380 62",
    "e": "M 6 270 L 376 270 A 190 266 188 204 0 308",
    "f": "M 262 694 C 140 712 92 640 92 540 L 92 62 M 0 455 L 225 455",
    "g": BOWL + " M 380 470 L 380 -10 A 200 -15 180 140 0 -145",
    "h": "M 0 700 L 0 62 M 0 300 A 172 300 172 170 180 0 L 344 62",
    "i": "M 0 470 L 0 62",
    "j": "M 110 470 L 110 -20 C 110 -120 60 -152 -20 -148",
    "k": "M 0 700 L 0 62 M 285 470 L 60 262 L 305 62 M 0 262 L 60 262",
    "l": "M 0 700 L 0 170 C 0 95 40 62 105 64",
    "m": "M 0 470 L 0 62 M 0 330 A 145 330 145 140 180 0 L 290 62 M 290 330 A 435 330 145 140 180 0 L 580 62",
    "n": "M 0 470 L 0 62 M 0 300 A 172 300 172 170 180 0 L 344 62",
    "o": BOWL,
    "p": "M 0 470 L 0 -150 M 380 266 " + BOWL,
    "q": BOWL + " M 380 470 L 380 -150",
    "r": "M 0 470 L 0 62 M 0 280 C 10 400 90 474 205 462",
    "s": "M 305 405 C 268 458 215 470 162 470 C 70 470 16 432 16 370 C 16 292 100 284 167 270 C 250 252 324 232 324 160 C 324 95 250 62 167 62 C 92 62 36 85 0 132",
    "t": "M 92 640 L 92 180 C 92 92 140 58 228 66 M 0 470 L 222 470",
    "u": "M 0 470 L 0 232 A 170 232 170 170 180 360 M 340 470 L 340 62",
    "v": "M 0 470 L 172 62 L 344 470",
    "w": "M 0 470 L 135 62 L 280 385 L 425 62 L 560 470",
    "x": "M 0 470 L 320 62 M 320 470 L 0 62",
    "y": "M 0 470 L 0 232 A 170 232 170 170 180 360 M 340 470 L 340 -5 A 170 -10 170 145 0 -145",
    "z": "M 0 470 L 310 470 L 0 62 L 320 62",
    "ß": "M 0 62 L 0 540 C 0 650 78 700 165 700 C 262 700 320 648 320 568 C 320 480 250 440 180 402 C 300 402 382 335 382 228 C 382 122 305 62 185 62",
    "0": "A 195 359 195 297 0 360",
    "1": "M 0 530 L 160 656 L 160 62",
    "2": "M 12 520 C 35 620 110 656 190 656 C 300 656 370 592 370 500 C 370 360 150 250 0 62 L 390 62",
    "3": "M 20 590 C 70 640 120 656 180 656 C 280 656 350 602 350 516 C 350 422 270 374 170 374 M 170 374 C 290 374 382 320 382 218 C 382 120 290 62 185 62 C 110 62 40 90 0 150",
    "4": "M 275 62 L 275 656 L 0 230 L 395 230",
    "5": "M 350 656 L 70 656 L 40 372 C 90 412 140 427 195 427 C 312 427 386 350 386 245 C 386 130 300 62 185 62 C 110 62 40 90 0 145",
    "6": "M 325 640 C 150 600 10 430 10 245 A 195 245 185 183 180 540",
    "7": "M 0 656 L 385 656 L 130 62",
    "8": "A 190 512 158 144 0 360 M 380 215 A 190 215 190 153 0 360",
    "9": "M 380 473 A 195 473 185 183 0 360 M 380 473 C 380 298 240 118 65 78",
    "-": "M 0 290 L 190 290", "–": "M 0 290 L 330 290", "—": "M 0 290 L 620 290", "−": "M 0 330 L 300 330",
    "+": "M 0 330 L 320 330 M 160 490 L 160 170", "=": "M 0 420 L 320 420 M 0 230 L 320 230",
    "/": "M 0 0 L 270 720", "(": "M 130 760 C -30 560 -30 160 130 -60", ")": "M 0 760 C 160 560 160 160 0 -60",
    "×": "M 0 450 L 250 200 M 250 450 L 0 200", "!": "M 0 700 L 0 270", "?": "M 0 545 C 25 640 95 680 165 680 C 265 680 330 620 330 535 C 330 420 175 400 172 265",
    ",": "M 22 70 C 26 20 10 -30 -25 -65", ";": "M 22 70 C 26 20 10 -30 -25 -65", "'": "M 0 700 L 0 580", "\"": "M 0 700 L 0 580 M 150 700 L 150 580",
    "&": "M 425 62 L 95 470 C 40 545 80 656 185 656 C 290 656 320 540 235 470 C 160 405 10 350 10 215 C 10 120 85 62 180 62 C 300 62 385 160 405 300",
    "%": "A 95 550 95 100 0 360 M 505 165 A 410 165 95 100 0 360 M 440 690 L 70 30",
    "→": "M 0 330 L 400 330 M 260 480 L 410 330 L 260 180", "←": "M 410 330 L 10 330 M 150 480 L 0 330 L 150 180",
    "<": "M 260 510 L 0 330 L 260 150", ">": "M 0 510 L 260 330 L 0 150",
}
DOTS = {
    "i": [(0, 632, 58)], "j": [(110, 632, 58)], ".": [(0, 62, 64)], ":": [(0, 62, 62), (0, 372, 56)], ";": [(10, 372, 56)],
    "!": [(0, 62, 64)], "?": [(172, 62, 64)], "…": [(0, 62, 62), (190, 62, 62), (380, 62, 62)], "·": [(0, 290, 60)], "•": [(0, 290, 82)],
}


def umlaut(base, y):
    pts = [p for st in parse(GLYPHS[base]) for p in st]
    mid = (min(p[0] for p in pts) + max(p[0] for p in pts)) / 2
    return [(mid + dx, y, 54) for dx, _ in UML]


for up in "AOU":
    GLYPHS["ÄÖÜ"["AOU".index(up)]] = GLYPHS[up]
    DOTS["ÄÖÜ"["AOU".index(up)]] = umlaut(up, 812)
for lo in "aou":
    GLYPHS["äöü"["aou".index(lo)]] = GLYPHS[lo]
    DOTS["äöü"["aou".index(lo)]] = umlaut(lo, 632)


def outlines(ch):
    cs = [stroke(p) for p in parse(GLYPHS.get(ch, ""))] + [drop(*d) for d in DOTS.get(ch, [])]
    xs = [p[0] for c in cs for p in c]
    lo, hi = min(xs), max(xs)
    if ch.isdigit():  # equal widths keep counters from jittering
        adv = 580
        shift = (adv - (hi - lo)) / 2 - lo
    else:
        shift, adv = 34 - lo, hi - lo + 68
    return [[(round(x + shift), round(y)) for x, y in c] for c in cs], round(adv)


def glyf(contours):
    if not contours:
        return b""
    pts = [p for c in contours for p in c]
    ends, n = [], -1
    for c in contours:
        n += len(c)
        ends.append(n)
    xs, ys = [p[0] for p in pts], [p[1] for p in pts]
    out = struct.pack(">hhhhh", len(contours), min(xs), min(ys), max(xs), max(ys))
    out += struct.pack(f">{len(ends)}H", *ends) + struct.pack(">H", 0)
    out += bytes([0x41] + [0x01] * (len(pts) - 1))  # on-curve, first flag marks overlaps
    for vals in (xs, ys):
        prev = 0
        for v in vals:
            out += struct.pack(">h", v - prev)
            prev = v
    return out + b"\0" * (-len(out) % 4)


def build(path):
    chars = sorted(set(GLYPHS) | set(DOTS))
    box = [[(60, 0), (60, 650), (440, 650), (440, 0)], [(120, 60), (380, 60), (380, 590), (120, 590)]]
    glyphs = [(box, 500), ([], 250), ([], 250)] + [outlines(c) for c in chars]
    cmap = {32: 1, 160: 2, **{ord(c): i + 3 for i, c in enumerate(chars)}}
    data, loca, hmtx = b"", [0], b""
    allp = [p for g, _ in glyphs for c in g for p in c]
    for g, adv in glyphs:
        data += glyf(g)
        loca.append(len(data))
        hmtx += struct.pack(">Hh", adv, min((p[0] for c in g for p in c), default=0))
    x0, x1 = min(p[0] for p in allp), max(p[0] for p in allp)
    y0, y1 = min(p[1] for p in allp), max(p[1] for p in allp)
    advs = [a for _, a in glyphs]
    codes = sorted(cmap)
    segs = [(c, c, (cmap[c] - c) & 0xFFFF) for c in codes] + [(0xFFFF, 0xFFFF, 1)]
    n = len(segs)
    sr = 2 ** int(math.log2(n)) * 2
    sub = struct.pack(">HHHHHHH", 4, 16 + 8 * n, 0, n * 2, sr, int(math.log2(sr // 2)), n * 2 - sr)
    sub += b"".join(struct.pack(">H", s[1]) for s in segs) + b"\0\0" + b"".join(struct.pack(">H", s[0]) for s in segs)
    sub += b"".join(struct.pack(">H", s[2]) for s in segs) + b"\0\0" * n
    names = {0: "Made for Gloop", 1: "Gloop Tropfen", 2: "Regular", 3: "Gloop Tropfen 1.0", 4: "Gloop Tropfen", 5: "Version 1.0", 6: "GloopTropfen-Regular"}
    recs, strs = b"", b""
    for k, v in names.items():
        e = v.encode("utf-16-be")
        recs += struct.pack(">HHHHHH", 3, 1, 0x409, k, len(e), len(strs))
        strs += e
    maxpts = max(sum(len(c) for c in g) for g, _ in glyphs)
    maxct = max(len(g) for g, _ in glyphs)
    tables = {
        "OS/2": struct.pack(">HhHHHhhhhhhhhhhh10sIIII4sHHHhhhHHIIhhHHH", 4, sum(advs) // len(advs), 700, 5, 0, 650, 600, 0, 75, 650, 600, 0, 350, 50, 280, 0,
                            b"\0" * 10, 3, 0, 0, 0, b"GLOP", 0x40, min(codes), max(codes), ASC, DESC, 0, max(ASC, y1), max(-DESC, -y0), 1, 0, 521, 700, 0, 32, 1),
        "cmap": struct.pack(">HHHHI", 0, 1, 3, 1, 12) + sub,
        "glyf": data,
        "head": struct.pack(">IIIIHHQQhhhhHHhhh", 0x10000, 0x10000, 0, 0x5F0F3CF5, 3, UPM, 0, 0, x0, y0, x1, y1, 0, 8, 2, 1, 0),
        "hhea": struct.pack(">IhhhHhhhhhhhhhhhH", 0x10000, ASC, DESC, 0, max(advs), 0, 0, x1, 1, 0, 0, 0, 0, 0, 0, 0, len(glyphs)),
        "hmtx": hmtx,
        "loca": struct.pack(f">{len(loca)}I", *loca),
        "maxp": struct.pack(">IHHHHHHHHHHHHHH", 0x10000, len(glyphs), maxpts, maxct, 0, 0, 1, 0, 0, 0, 0, 0, 0, 0, 0),
        "name": struct.pack(">HHH", 0, len(names), 6 + len(recs)) + recs + strs,
        "post": struct.pack(">IIhhIIIII", 0x30000, 0, -100, 60, 0, 0, 0, 0, 0),
    }
    csum = lambda b: sum(struct.unpack(f">{(len(b) + 3) // 4}I", b + b"\0" * (-len(b) % 4))) & 0xFFFFFFFF
    k = len(tables)
    p = 2 ** int(math.log2(k))
    head = struct.pack(">IHHHH", 0x10000, k, p * 16, int(math.log2(p)), (k - p) * 16)
    off, body = 12 + 16 * k, b""
    for tag in sorted(tables):
        t = tables[tag]
        head += struct.pack(">4sIII", tag.encode(), csum(t), off + len(body), len(t))
        body += t + b"\0" * (-len(t) % 4)
    font = bytearray(head + body)
    pos = font.index(tables["head"]) + 8
    font[pos:pos + 4] = struct.pack(">I", (0xB1B0AFBA - csum(bytes(font))) & 0xFFFFFFFF)
    with open(path, "wb") as fh:
        fh.write(font)
    print(path, len(font), "bytes,", len(glyphs), "glyphs")


if __name__ == "__main__":
    build(os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..", "assets", "fonts", "GloopTropfen.ttf"))
