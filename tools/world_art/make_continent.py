"""Builds the lands of the creature stage: height, light, ground colour and biomes.

    python3 tools/world_art/make_continent.py [--preview out.png]
    godot --headless --path . -s tools/world_art/pack_continent.gd

Rain carves the valleys: the land is pushed up where mountains should be while water, routed
downhill over the whole map, cuts it back. The old island stays untouched as the southern cape.
World x runs east, z south; the nest is at (0, 0). Needs numpy, scipy, numba and Pillow.
"""
import sys
from pathlib import Path

import numpy as np
from numba import njit
from PIL import Image
from scipy import ndimage as ndi

OUT = Path(__file__).resolve().parent / "build"
SIZE = 3200.0
CENTER = (0.0, -1060.0)
FINE = 2048
MID = 1024
WATER = 0.25
H_MIN, H_MAX = -24.0, 232.0  # range of the 16 bit heights

BIOMES = ["beach", "lagoon", "forest", "grove", "ridge", "steppe", "jungle", "canyon", "snow", "ash", "swamp", "crystal"]
BEACH, LAGOON, FOREST, GROVE, RIDGE, STEPPE, JUNGLE, CANYON, SNOW, ASH, SWAMP, CRYSTAL = range(12)


def axes(n):
    c = (np.arange(n) + 0.5) / n * SIZE - SIZE / 2
    return np.meshgrid(c + CENTER[0], c + CENTER[1])


def smooth(a, b, v):
    t = np.clip((v - a) / (b - a), 0.0, 1.0)
    return t * t * (3.0 - 2.0 * t)


@njit(cache=True)
def _lattice(ix, iy, seed):
    h = (ix * 374761393 + iy * 668265263 + seed * 144269) & 0xFFFFFFFF
    h = ((h ^ (h >> 13)) * 1274126177) & 0xFFFFFFFF
    return ((h ^ (h >> 16)) & 0xFFFFFFFF) / 4294967295.0


@njit(cache=True)
def _noise(xs, ys, seed):
    out = np.empty(xs.shape)
    for i in range(xs.shape[0]):
        for j in range(xs.shape[1]):
            x, y = xs[i, j], ys[i, j]
            ix, iy = int(np.floor(x)), int(np.floor(y))
            fx, fy = x - ix, y - iy
            ux = fx * fx * fx * (fx * (fx * 6 - 15) + 10)
            uy = fy * fy * fy * (fy * (fy * 6 - 15) + 10)
            a = _lattice(ix, iy, seed) * (1 - ux) + _lattice(ix + 1, iy, seed) * ux
            b = _lattice(ix, iy + 1, seed) * (1 - ux) + _lattice(ix + 1, iy + 1, seed) * ux
            out[i, j] = (a * (1 - uy) + b * uy) * 2 - 1
    return out


def fbm(x, z, size, octaves, seed, ridged=False):
    total, amp, norm = 0.0, 1.0, 0.0
    for o in range(octaves):
        a = 0.6 * o
        u, v = (x * np.cos(a) - z * np.sin(a)) / size, (x * np.sin(a) + z * np.cos(a)) / size
        n = _noise(u + 31.7 * o, v - 17.3 * o, seed + o)
        total = total + amp * ((1 - 2 * np.abs(n)) if ridged else n)
        norm += amp
        amp *= 0.5
        size *= 0.5
    return total / norm


@njit(cache=True)
def _fill(h, sea):
    """Priority flood: every place drains to the sea, so rivers never end in a pit."""
    n = h.shape[0]
    out = h.copy()
    done = np.zeros(n * n, np.uint8)
    heap_k = np.empty(n * n + 1)
    heap_i = np.empty(n * n + 1, np.int64)
    size = 0

    def push(k, i, size):
        c = size
        while c > 0:
            p = (c - 1) >> 1
            if heap_k[p] <= k:
                break
            heap_k[c], heap_i[c] = heap_k[p], heap_i[p]
            c = p
        heap_k[c], heap_i[c] = k, i
        return size + 1

    for i in range(n):
        for j in range(n):
            if h[i, j] <= sea or i == 0 or j == 0 or i == n - 1 or j == n - 1:
                size = push(h[i, j], i * n + j, size)
                done[i * n + j] = 1
    while size > 0:
        k, at = heap_k[0], heap_i[0]
        size -= 1
        lk, li = heap_k[size], heap_i[size]
        c = 0
        while True:
            m = 2 * c + 1
            if m >= size:
                break
            if m + 1 < size and heap_k[m + 1] < heap_k[m]:
                m += 1
            if heap_k[m] >= lk:
                break
            heap_k[c], heap_i[c] = heap_k[m], heap_i[m]
            c = m
        heap_k[c], heap_i[c] = lk, li
        i, j = at // n, at % n
        for di in range(-1, 2):
            for dj in range(-1, 2):
                a, b = i + di, j + dj
                if a < 0 or b < 0 or a >= n or b >= n or done[a * n + b]:
                    continue
                done[a * n + b] = 1
                out[a, b] = max(h[a, b], k + 1e-4)
                size = push(out[a, b], a * n + b, size)
    return out


@njit(cache=True)
def _route(h, cell):
    n = h.shape[0]
    to = np.arange(n * n)
    dist = np.ones(n * n)
    for i in range(1, n - 1):
        for j in range(1, n - 1):
            best = 0.0
            for di in range(-1, 2):
                for dj in range(-1, 2):
                    if di == 0 and dj == 0:
                        continue
                    d = cell * (1.41421356 if di and dj else 1.0)
                    s = (h[i, j] - h[i + di, j + dj]) / d
                    if s > best:
                        best = s
                        to[i * n + j] = (i + di) * n + j + dj
                        dist[i * n + j] = d
    order = np.argsort(h.ravel())
    area = np.full(n * n, cell * cell)
    for k in range(n * n - 1, -1, -1):
        c = order[k]
        if to[c] != c:
            area[to[c]] += area[c]
    return to, dist, order, area


@njit(cache=True)
def _cut(h, uplift, rock, to, dist, order, area, dt, sea):
    """One implicit step of river incision, downstream first."""
    f = h.ravel().copy()
    up, k = uplift.ravel(), rock.ravel()
    for c in order:
        r = to[c]
        if f[c] <= sea and up[c] <= 0.0:
            continue
        f[c] += up[c] * dt
        if r != c:
            w = k[c] * dt * area[c] ** 0.45 / dist[c]
            f[c] = (f[c] + w * min(f[r], f[c])) / (1.0 + w)
    return f.reshape(h.shape)


def erode(h, uplift, rock, cell, steps, dt, creep):
    for _ in range(steps):
        filled = _fill(h, 0.0)
        to, dist, order, area = _route(filled, cell)
        h = _cut(filled, uplift, rock, to, dist, order, area, dt, 0.0)
        lap = ndi.laplace(h)
        h = np.where(h > 0.0, h + creep * lap, h)
        # Slopes steeper than rock can hold slide down.
        blur = ndi.uniform_filter(h, 3)
        gz, gx = np.gradient(h, cell)
        steep = smooth(1.0, 1.7, np.hypot(gx, gz))
        h = h + (blur - h) * steep * 0.6
    return h, area.reshape(h.shape)


def bump(x, z, cx, cz, rx, rz, turn=0.0):
    a = np.radians(turn)
    u = ((x - cx) * np.cos(a) + (z - cz) * np.sin(a)) / rx
    v = (-(x - cx) * np.sin(a) + (z - cz) * np.cos(a)) / rz
    return np.exp(-(u * u + v * v))


def home_height(x, z):
    """The first island exactly as it was hand-made, sea bed included."""
    s = 1.9
    radius = 58.0 * s
    r = np.hypot(x, z)
    fall = np.clip(1.0 - r / radius, -0.45, 1.0)
    u, v = x / s, z / s
    hills = np.sin(u * 0.085) * np.cos(v * 0.075) * 1.9 + np.sin((u + v) * 0.055) * 1.15
    h = fall * 3.85 + hills * np.clip(fall + 0.18, 0.0, 1.0)
    rt = np.clip(1.0 - np.hypot(x + 14 * s, z - 20 * s) / (18 * s), 0.0, 1.0)
    h += rt * rt * (5.4 + 1.3 * np.abs(np.sin(x * 0.17 - z * 0.14))) * np.clip(fall + 0.1, 0.0, 1.0)
    gt = np.clip(1.0 - np.hypot(x + 18 * s, z + 14 * s) / (15 * s), 0.0, 1.0)
    h += (2.35 + np.sin(x * 0.16) * np.cos(z * 0.16) * 0.55 - h) * gt * 0.55
    lt = np.clip(1.0 - np.hypot(x - 18 * s, z - 14 * s) / (10.5 * s), 0.0, 1.0)
    h -= lt * (2.0 - lt) * 4.6
    h += (np.sin(x * 0.19 + 1.3) * np.cos(z * 0.17) * 0.55 + np.sin((x - z) * 0.10) * 0.45) * smooth(1.0, 2.4, h)
    ct = np.clip(1.0 - r / 6.5, 0.0, 1.0)
    h += (3.6 - h) * ct * 0.65
    under = WATER - h
    ang = np.arctan2(z, x)
    bars = np.sin(r * 0.21 + np.sin(ang * 5.0) * 1.6) * 0.16 * smooth(0.25, 0.8, under)
    shelf = smooth(radius * 1.12, radius * 1.55, r + np.sin(ang * 3.0 + 0.8) * 9.0)
    return np.where(under <= 0.0, h, WATER - under * (1.0 + under * 0.9) - bars - shelf * 9.0)


def home_weight(x, z):
    """1 on the old island. Northwards it runs out into the new land."""
    r = np.hypot(x, z)
    north = smooth(-0.15, 0.55, -z / np.maximum(r, 1.0))
    return 1.0 - smooth(82.0 + 70.0 * (1 - north), 122.0 + 110.0 * (1 - north), r)


# Islands to discover: x, z, radius, height, theme. Sandbars lead there through the deep sea.
ISLES = [
    (-930.0, 130.0, 285.0, 0.05, "atoll"),
    (900.0, 190.0, 250.0, 0.16, "grove"),
    (1390.0, -780.0, 165.0, 0.06, "steppe"),
    (1260.0, -2260.0, 250.0, 0.85, "ice"),
    (-1200.0, -2270.0, 270.0, 0.30, "canyon"),
    (-1400.0, -1010.0, 165.0, 0.22, "jungle"),
]


def isle(x, z, spec):
    """Signed distance to the shore of one island, positive on land."""
    cx, cz, r = spec[:3]
    s = int(abs(cx)) % 97
    wx = x - cx + r * (0.62 * fbm(x, z, r * 0.9, 4, 200 + s))
    wz = z - cz + r * (0.62 * fbm(x, z, r * 0.9, 4, 300 + s))
    d = np.hypot(wx, wz)
    out = r - d
    if spec[4] == "atoll":
        # A broken ring around a warm lagoon, with one hill inside.
        gap = 70 * bump(wx, wz, 0, r * 0.8, 60, 90) + 70 * bump(wx, wz, -r * 0.8, -40, 90, 50)
        out = np.maximum(np.minimum(out, d - r * 0.62) - gap, r * 0.24 - np.hypot(wx + 20, wz + 15))
    return np.clip(out, -400.0, None)


def coast(x, z):
    return np.max([mainland(x, z)] + [isle(x, z, s) for s in ISLES], axis=0)


def mainland(x, z):
    """Signed distance-like value of the continent outline, positive on land."""
    wx = x + 430 * fbm(x, z, 560, 4, 11) + 90 * fbm(x, z, 150, 3, 12)
    calm = 1 - 0.85 * np.exp(-((x / 260.0) ** 2 + ((z + 170) / 260.0) ** 2))
    wx = x + (wx - x) * calm
    wz = z + (430 * fbm(x, z, 560, 4, 21) + 90 * fbm(x, z, 150, 3, 22)) * calm
    body = 1.0 - np.hypot((wx - 10) / 985.0, (wz + 1130.0) / 900.0)
    east = 0.42 * bump(x, z, 760, -520, 260, 200)
    gulf = 0.50 * bump(x, z, -330, -170, 170, 120) + 0.62 * bump(x, z, 470, -120, 230, 170)
    fjord = 0.34 * bump(x, z, 980, -1260, 330, 60, 14) + 0.40 * bump(x, z, -1010, -1290, 380, 62, -10)
    neck = 0.30 * np.exp(-(x / 120.0) ** 2) * smooth(-560, -330, z) * (1 - smooth(-110, -20, z))
    return (body + east - gulf - fjord + neck) * 900.0


def make_land():
    n = 512
    x, z = axes(n)
    cell = SIZE / n
    shore = coast(x, z)
    land = shore > 0
    inland = smooth(0, 170, shore)
    peak = bump(x, z, -70, -1290, 330, 250, 24)
    spine = bump(x, z, 330, -1420, 420, 130, -20) + bump(x, z, -470, -1190, 330, 120, 32) + 0.7 * bump(x, z, 60, -930, 110, 260, 8)
    jungle_hills = bump(x, z, -660, -800, 300, 270)
    plateau = bump(x, z, -520, -1720, 300, 190, -14)
    mesa = bump(x, z, 640, -900, 320, 270)
    uplift = inland * (0.055 + 1.25 * peak + 0.62 * spine + 0.20 * jungle_hills + 0.34 * plateau + 0.30 * mesa)
    uplift *= 1.0 + 0.45 * fbm(x, z, 260, 4, 31)
    for s in ISLES:
        near = smooth(0, s[2] * 0.6, isle(x, z, s))
        uplift += s[3] * near * (1.0 + 0.4 * fbm(x, z, 120, 3, 33))
    flat = np.clip(bump(x, z, -430, -430, 230, 170, -20) + 0.9 * bump(x, z, 150, -470, 260, 130), 0, 1)
    uplift *= 1.0 - 0.80 * flat
    uplift = np.where(land, np.maximum(uplift, 0.012), 0.0)
    rock = 0.030 * (1.0 + 0.5 * fbm(x, z, 180, 3, 41)) * (1.0 - 0.35 * peak)
    h = np.where(land, 2.0 + 5.0 * inland + 3.0 * fbm(x, z, 200, 5, 51), -3.0)
    h, _ = erode(h, uplift, rock, cell, 130, 2.2, 0.06)

    # Finer valleys at twice the resolution.
    x, z = axes(MID)
    zoom = lambda a: ndi.zoom(a, 2, order=1, mode="nearest", grid_mode=True)
    shore = coast(x, z)
    h = ndi.gaussian_filter(zoom(h), 1.0) + 0.9 * fbm(x, z, 40, 4, 61) * smooth(10, 60, shore)
    h = np.where(shore > 0, np.maximum(h, 0.4), -3.0)
    h, area = erode(h, zoom(uplift) * (shore > 0), zoom(rock), SIZE / MID, 14, 1.6, 0.05)
    return x, z, shore, h, area


def shape(x, z, shore, h, area):
    """Rescales the raw relief and adds what water alone does not make."""
    top = np.percentile(h[shore > 0], 99.95)
    h = np.where(h > 0, h / top, h)
    h = np.where(h > 0, 178.0 * np.maximum(h, 0) ** 0.94, h)

    # Volcano: concave cone with a crater and radial gullies.
    vx, vz = 600.0, -1560.0
    ang = np.arctan2(z - vz, x - vx)
    vr = np.hypot(x - vx, z - vz) * (1 + 0.07 * np.sin(ang * 3 + 1) + 0.05 * fbm(x, z, 90, 3, 71))
    cone = 158.0 * np.exp(-vr / 105.0) * (1 + 0.10 * fbm(np.cos(ang) * 160, np.sin(ang) * 160, 26, 3, 72, True) * smooth(20, 80, vr))
    rim = 40.0
    cone = np.where(vr < rim, 158 * np.exp(-rim / 105.0) - (1 - (vr / rim) ** 2) * 36.0, cone)
    w = 1 - smooth(150, 330, vr)
    h = np.where(shore > 0, h * (1 - 0.85 * w) + cone * smooth(0, 50, shore), h)

    # Canyon land: strata stand as steps, rivers cut slots between table mountains.
    dry = smooth(0.32, 0.62, bump(x, z, 640, -900, 330, 280) + 0.42 * fbm(x, z, 170, 4, 81))
    dry = np.maximum(dry, smooth(-60, 0, isle(x, z, ISLES[4])))
    tables = smooth(0.02, 0.16, fbm(x, z, 210, 3, 82) + 0.05 * fbm(x, z, 40, 3, 83)) * 34.0
    tables += smooth(0.24, 0.33, fbm(x, z, 120, 3, 84) + 0.04 * fbm(x, z, 30, 2, 85)) * 20.0
    slot = smooth(3.9, 5.2, np.log10(np.maximum(area, 1.0)))
    red = 5.0 + h * 0.35 + tables * (1 - ndi.gaussian_filter(slot, 2.5) * 0.9) * smooth(40, 150, shore)
    step = 7.5
    k = red / step
    red = (np.floor(k) + smooth(0.52, 0.98, k - np.floor(k))) * step * 0.8 + red * 0.2
    h = np.where(shore > 0, h * (1 - dry) + red * dry, h)

    # Crystal highland: a broad table with a cliff edge.
    qx, qz = x + 150 * fbm(x, z, 260, 4, 93), z + 150 * fbm(x, z, 260, 4, 94)
    high = smooth(0.38, 0.56, bump(qx, qz, -520, -1720, 330, 200, -14) + 0.42 * fbm(x, z, 150, 4, 91))
    terrace = 14.0 * smooth(-0.05, 0.05, fbm(x, z, 190, 3, 95))
    h = np.where(shore > 0, h + (np.maximum(46.0 + terrace + 9.0 * fbm(x, z, 120, 4, 92), h * 0.9) - h) * high * smooth(20, 110, shore), h)

    # Rivers reach down to sea level in the lowlands, so the sea fills them.
    flow = np.log10(np.maximum(area, 1.0))
    big = flow > 4.95
    far, idx = ndi.distance_transform_edt(~big, return_indices=True)
    far = far * SIZE / MID
    width = 5.0 + 11.0 * smooth(4.95, 5.9, flow[tuple(idx)])
    bed_h = ndi.gaussian_filter(h, 3)[tuple(idx)]
    low = 1 - smooth(7.0, 15.0, bed_h)
    near = 1 - smooth(width * 0.55, width * 2.6, far)
    bed = -1.5 - 0.9 * smooth(width, 0.0, far)
    inland = smooth(-10, 30, shore)
    river = near * low * inland
    h = np.where(shore > -10, h + (np.minimum(h, bed) - h) * river, h)

    # Swamp: a drowned plain, half land and half pools.
    wet = smooth(0.30, 0.62, bump(x, z, -430, -430, 235, 165, -20) + 0.40 * fbm(x, z, 130, 3, 101))
    pools = 1.40 + 1.5 * fbm(x, z, 46, 4, 102) + 0.7 * fbm(x, z, 130, 2, 103)
    h = np.where(shore > 0, h + (pools - h) * wet * smooth(8, 60, shore), h)

    # Beaches slope gently, the shelf falls away outside.
    edge = shore
    wide = 0.045 + 0.10 * smooth(-0.25, 0.25, fbm(x, z, 240, 2, 105))
    on = np.maximum(edge, 0.0)
    ramp = 0.35 + wide * on + 0.02 * on ** 1.55
    # Low land behind the beach is meadow, not a sand flat; rivers and pools stay.
    dry_land = (1 - smooth(0.0, 0.25, river)) * (1 - wet)
    h = h + (np.maximum(h, 1.5 + 0.5 * fbm(x, z, 40, 3, 106)) - h) * dry_land * smooth(14, 40, edge)
    h = h + (np.maximum(h, 0.5) - h) * (1 - smooth(8, 26, np.abs(edge - 8))) * (h > -0.9)
    h = np.where(edge > 0, np.minimum(h, ramp), np.maximum(-15.0, 0.35 + 0.075 * edge + 0.5 * np.sin(edge * 0.12) * smooth(-10, -40, edge)))
    # Sandbars from the mainland to every island: warm shallow water, safe from what lives below.
    main = mainland(x, z)
    yy, xx = np.nonzero(main > 5)
    for s in ISLES:
        k = np.argmin(np.hypot(x[yy, xx] - s[0], z[yy, xx] - s[1]))
        a, c = np.array([x[yy[k], xx[k]], z[yy[k], xx[k]]]), np.array(s[:2])
        way = c - a
        length = np.hypot(*way)
        way /= length
        t = (x - a[0]) * way[0] + (z - a[1]) * way[1]
        off = -(x - a[0]) * way[1] + (z - a[1]) * way[0] + 38 * np.sin(t / 47.0) + 24 * fbm(x, z, 70, 3, 141)
        over = smooth(-40, 0, t) * (1 - smooth(length, length + 30, t))
        bar = -1.5 - 0.7 * fbm(x, z, 45, 3, 142) - 14 * smooth(16, 62, np.abs(off))
        # A few cays to rest on.
        bar += 3.4 * smooth(0.90, 1.0, np.cos(t / 21.0 + s[0])) * (1 - smooth(3, 17, np.abs(off)))
        h = np.where((edge < 0) & (over > 0), np.maximum(h, -15 + (bar + 15) * over), h)
    return h, dry, wet, high, vr


def finish(x, z, h, dry, high):
    """To full resolution with the small relief a runner feels under the feet."""
    up = lambda a: ndi.zoom(a, FINE // MID, order=3, mode="nearest", grid_mode=True)
    X, Z = axes(FINE)
    H = up(h)
    D, P = np.clip(up(dry), 0, 1), np.clip(up(high), 0, 1)
    on_land = smooth(0.9, 3.0, H)
    tall = smooth(24.0, 90.0, H)
    H += on_land * (1 - D) * (0.75 * fbm(X, Z, 34, 3, 111) + tall * (2.6 * fbm(X, Z, 30, 5, 112, True) + 0.6 * fbm(X, Z, 6, 2, 113)))
    H += on_land * D * 0.5 * fbm(X, Z, 14, 3, 114)
    w = home_weight(X, Z)
    H = H * (1 - w) + home_height(X, Z) * w
    # The way north stays dry and gentle.
    path_x = 26 * np.sin(Z / 70.0)
    way = np.exp(-((X - path_x) / 34.0) ** 2) * smooth(-420, -330, Z) * (1 - smooth(-112, -84, Z))
    H = H + (np.maximum(H, 2.2 + 0.8 * np.sin(Z / 31.0) + 0.6 * np.sin(X / 17.0)) - H) * way
    return X, Z, H


def biomes(X, Z, H, dry, wet, high, vr):
    j = lambda a, b, o: fbm(X, Z, a, 3, o) * b
    slope = np.hypot(*np.gradient(H, SIZE / FINE))
    snow = smooth(66, 88, H + j(90, 34, 121)) * (vr > 300) * (1 - dry) * (1 - high)
    ash = 1 - smooth(230, 285, vr + j(120, 190, 122))
    jungle = smooth(0.42, 0.56, bump(X, Z, -660, -800, 330, 290) + j(170, 0.55, 123)) * (1 - high)
    steppe = smooth(0.40, 0.54, bump(X, Z, 230, -520, 390, 210, 6) + j(170, 0.50, 124)) * (1 - dry)
    home = np.hypot(X, Z)
    grove = smooth(-20, 5, isle(X, Z, ISLES[1]))
    jungle = np.maximum(jungle, np.maximum(smooth(-20, 5, isle(X, Z, ISLES[5])), smooth(-20, 5, isle(X, Z, ISLES[0]))))
    steppe = np.maximum(steppe, smooth(-20, 5, isle(X, Z, ISLES[2])))
    ice = smooth(10, 60, isle(X, Z, ISLES[3]) + j(60, 30, 125))
    snow = np.maximum(snow, ice)
    b = np.full(H.shape, FOREST, np.uint8)
    b[(slope > 0.62) & (H > 8)] = RIDGE
    b[(H > 46)] = RIDGE
    b[grove > 0.5] = GROVE
    b[steppe > 0.5] = STEPPE
    b[jungle > 0.5] = JUNGLE
    b[dry > 0.5] = CANYON
    b[wet > 0.5] = SWAMP
    b[high > 0.5] = CRYSTAL
    b[snow > 0.5] = SNOW
    b[ash > 0.5] = ASH
    b[(H < 0.78) & (wet < 0.5)] = BEACH
    near = home < 118
    cape = np.full(H.shape, FOREST, np.uint8)
    cape[np.hypot(X + 34.2, Z + 26.6) < 28.5 * 0.92] = GROVE
    cape[(H > 4.25) | ((np.hypot(X + 26.6, Z - 38.0) < 34.2 * 0.78) & (H > 3.1))] = RIDGE
    cape[H < 0.78] = BEACH
    cape[(np.hypot(X - 34.2, Z - 26.6) < 19.95 * 0.86) & (H < 0.78)] = LAGOON
    b[near] = cape[near]
    return b, dict(grove=grove, snow=snow, ash=ash, jungle=jungle, steppe=steppe, slope=slope)


def ground(X, Z, H, b, m, dry, wet, high):
    """sRGB meadow or soil colour, and how much grass stands there."""
    lerp = lambda a, c, t: a + (np.array(c) - a) * t[..., None]
    t = np.clip((H - 0.8) / 3.2, 0, 1)
    col = np.array([0.36, 0.55, 0.20]) + (np.array([0.30, 0.49, 0.23]) - np.array([0.36, 0.55, 0.20])) * t[..., None]
    grow = np.ones(H.shape)
    r_grove, r_ridge = np.hypot(X + 34.2, Z + 26.6), np.hypot(X + 26.6, Z - 38.0)
    col = lerp(col, (0.27, 0.49, 0.25), 1 - smooth(15.7, 29.9, r_grove))
    ridge = 1 - smooth(15.4, 32.5, r_ridge)
    col = lerp(col, (0.46, 0.50, 0.32), ridge * 0.8)
    grow *= 1 - ridge * 0.45
    alpine = smooth(26, 60, H) * (1 - high) * (1 - dry)
    col = lerp(col, (0.47, 0.50, 0.30), alpine)
    grow *= 1 - 0.55 * alpine
    col = lerp(col, (0.24, 0.44, 0.36), m["grove"])
    col = lerp(col, (0.72, 0.60, 0.25), m["steppe"])
    col = lerp(col, (0.17, 0.42, 0.20), m["jungle"])
    col = lerp(col, (0.25, 0.38, 0.20), wet)
    col = lerp(col, (0.22, 0.44, 0.56), high)
    grow *= 1 - 0.35 * high
    strata = 0.5 + 0.5 * np.sin(H * 1.9 + 1.2 * fbm(X, Z, 90, 2, 131)) * smooth(3, 9, H)
    red = np.array([0.76, 0.43, 0.25]) + (np.array([0.60, 0.29, 0.19]) - np.array([0.76, 0.43, 0.25])) * strata[..., None]
    red = lerp(red, (0.86, 0.66, 0.44), smooth(0.72, 0.95, 0.5 + 0.5 * np.sin(H * 0.83 + 0.6)))
    col = col + (red - col) * dry[..., None]
    grow *= 1 - 0.94 * dry
    col = lerp(col, (0.17, 0.15, 0.15), m["ash"])
    grow *= 1 - m["ash"]
    col = lerp(col, (0.90, 0.94, 0.98), m["snow"])
    grow *= 1 - m["snow"]
    grow *= 1 - smooth(0.42, 0.75, m["slope"])
    grow *= smooth(1.6, 4.2, np.hypot(X, Z))
    return np.clip(col, 0, 1), np.clip(grow, 0, 1)


def open_sea(H):
    """Below water: 1 in the open sea where rollers break, 0 in rivers, ponds and lagoons."""
    water = H < WATER
    wide = ndi.distance_transform_edt(water) > 24
    label, _ = ndi.label(wide)
    sea = label == label[4, 4]
    reach = ndi.distance_transform_edt(~sea)
    return np.clip(1 - (reach - 24) / 14, 0, 1)


def main():
    OUT.mkdir(exist_ok=True)
    x, z, shore, h, area = make_land()
    h, dry, wet, high, vr = shape(x, z, shore, h, area)
    X, Z, H = finish(x, z, h, dry, high)
    H = np.clip(H, H_MIN + 0.1, H_MAX - 0.1)
    up = lambda a: np.clip(ndi.zoom(a, FINE // MID, order=1, mode="nearest", grid_mode=True), 0, None)
    DRY, WET, HIGH, VR = up(dry), up(wet), up(high), up(vr)
    away = np.hypot(X, Z) > 122
    b, m = biomes(X, Z, H, DRY * away, WET * away, HIGH, VR)
    col, grow = ground(X, Z, H, b, m, DRY, WET, HIGH)

    u16 = np.round((H - H_MIN) / (H_MAX - H_MIN) * 65535).astype("<u2")
    u16.tofile(OUT / "height.bin")
    cell = SIZE / FINE
    out = ndi.distance_transform_edt(H < WATER) - ndi.distance_transform_edt(H >= WATER)
    pair = np.stack([(H - WATER).astype("<f2"), (np.clip(out, -32, 32) * cell).astype("<f2")], -1)
    pair.tofile(OUT / "shore.bin")

    half = lambda a: a.reshape(MID, 2, MID, 2, *a.shape[2:]).mean((1, 3))
    sea = half(open_sea(H))
    Hm = half(H)
    a = np.where(Hm < WATER + 0.02, sea, half(grow))
    np.round(np.dstack([half(col), a]) * 255).astype(np.uint8).tofile(OUT / "ground.bin")

    # Slopes, sky seen from each place, and gullies, for relief that outlives coarse meshes.
    gz, gx = np.gradient(H, cell)
    n = np.dstack([-gx, -gz])
    n /= np.sqrt(1 + (n ** 2).sum(-1, keepdims=True))
    sky = np.ones_like(H)
    for s in (3, 10, 30):
        sky -= 0.30 * np.clip((ndi.gaussian_filter(H, s) - H) / (s * cell * 0.55), -0.3, 1)
    vein = np.clip((ndi.gaussian_filter(H, 2.2) - H) / 0.9 * 0.5 + 0.5, 0, 1)
    light = np.dstack([half(n[..., 0]) * 0.5 + 0.5, half(n[..., 1]) * 0.5 + 0.5, np.clip(half(sky) * 0.8, 0, 1), half(vein)])
    np.round(light * 255).astype(np.uint8).tofile(OUT / "light.bin")

    kinds = np.dstack([half(m["snow"]), half(DRY), half(m["ash"]), np.maximum(half(HIGH), half(WET))])
    np.round(np.clip(kinds, 0, 1) * 255).astype(np.uint8)[::2, ::2].tofile(OUT / "kinds.bin")
    b[::2, ::2].tofile(OUT / "biome.bin")

    land = H > WATER
    print("land %.2f km2, top %.0f m" % (land.mean() * SIZE * SIZE / 1e6, H.max()))
    for i, name in enumerate(BIOMES):
        print("%-8s %5.1f %%" % (name, 100 * ((b == i) & land).sum() / land.sum()))
    lit = np.clip((n[..., 0] * -0.55 + n[..., 1] * -0.45 + 0.75) , 0.15, 1.5)
    rgb = col * lit[..., None] * 1.15 * np.clip(sky, 0.4, 1.1)[..., None]
    deep = smooth(0, 9, WATER - H)[..., None]
    blue = np.array([0.25, 0.75, 0.74]) * (1 - deep) + np.array([0.04, 0.28, 0.50]) * deep
    rgb = np.where(land[..., None], rgb, blue)
    sand = land & (H < 1.0)
    rgb[sand] = np.array([0.88, 0.79, 0.60]) * np.clip(lit[sand], 0.8, 1.1)[:, None]
    picture = Image.fromarray((np.clip(rgb, 0, 1) * 255).astype(np.uint8))
    (OUT / "map.bin").write_bytes(picture.resize((768, 768), Image.LANCZOS).tobytes())
    if "--preview" in sys.argv:
        picture.save(sys.argv[sys.argv.index("--preview") + 1])


if __name__ == "__main__":
    main()
