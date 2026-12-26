"""Bakes the textures of the living world: sea, surf, caustics, clouds, foliage and ground noise.

Everything is computed, nothing is painted or taken from elsewhere:
  sea_waves.png     RG slope and B height of a wind sea (directional spectrum), A foam lace
  caustics.png      light focused by such waves on a flat sea bed (photon count)
  clouds.png        ray-marched cumulus panorama: R lit from the right, G from the left, B from above, A cover
  foliage.png       leaf clusters, palm frond and grass: R shade, G tint, B thinness, A shape
  ground_noise.png  tileable noise: R broad, G fine, B sand ripples, A clumps

Run: pip install numpy scipy pillow numba && python3 tools/world_art/make_world_art.py [names]
"""
import math
import os
import sys

import numpy as np
from numba import njit, prange
from PIL import Image
from scipy import ndimage

OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..", "assets", "textures", "world")


def save(name, arr, mode):
    os.makedirs(OUT, exist_ok=True)
    img = np.clip(arr * 255.0 + 0.5, 0, 255).astype(np.uint8)
    Image.fromarray(img, mode).save(os.path.join(OUT, name), optimize=True)
    print(name, img.shape)


def smooth(a, b, x):
    t = np.clip((x - a) / (b - a), 0.0, 1.0)
    return t * t * (3.0 - 2.0 * t)


# --- Tileable building blocks ---------------------------------------------------------------------

def spectrum_field(n, seed, k_lo, k_hi, power, wind=None, spread=2.0):
    """Tileable random surface with a power-law spectrum, optionally running with the wind."""
    rng = np.random.default_rng(seed)
    k = np.fft.fftfreq(n, 1.0 / n)
    kx, ky = np.meshgrid(k, k)
    kk = np.hypot(kx, ky)
    amp = np.where((kk >= k_lo) & (kk <= k_hi), np.maximum(kk, 1e-6) ** -power, 0.0)
    amp *= np.exp(-((kk / k_hi) ** 4))
    if wind is not None:
        c = (kx * math.cos(wind) + ky * math.sin(wind)) / np.maximum(kk, 1e-6)
        amp *= 0.12 + np.abs(c) ** spread
    spec = amp * (rng.normal(size=(n, n)) + 1j * rng.normal(size=(n, n)))
    h = np.fft.ifft2(spec).real
    return h / h.std()


def slopes(h):
    gx = (np.roll(h, -1, 1) - np.roll(h, 1, 1)) * 0.5
    gy = (np.roll(h, -1, 0) - np.roll(h, 1, 0)) * 0.5
    return gx, gy


def fbm(n, seed, base, octaves=5, gain=0.5):
    f = sum(gain ** o * spectrum_field(n, seed + o, base * 2 ** o * 0.6, base * 2 ** o * 1.4, 0.5) for o in range(octaves))
    f = f / f.std()
    return np.clip(0.5 + f * 0.19, 0.0, 1.0)


def warp(img, dx, dy):
    n = img.shape[0]
    y, x = np.mgrid[0:n, 0:n].astype(float)
    return ndimage.map_coordinates(img, [y + dy, x + dx], order=1, mode="wrap")


def cells(n, count, seed):
    """Distances to the two nearest points of a tileable random set."""
    rng = np.random.default_rng(seed)
    side = int(round(math.sqrt(count)))
    gy, gx = np.mgrid[0:side, 0:side]
    pts = (np.stack([gx, gy], -1).reshape(-1, 2) + rng.uniform(0.0, 1.0, (side * side, 2))) / side * n
    from scipy.spatial import cKDTree
    tree = cKDTree(np.mod(pts, n), boxsize=n)
    y, x = np.mgrid[0:n, 0:n]
    d, _ = tree.query(np.stack([x, y], -1).reshape(-1, 2) + 0.25, k=2)
    return d[:, 0].reshape(n, n) * side / n, d[:, 1].reshape(n, n) * side / n


# --- Sea ------------------------------------------------------------------------------------------

def make_waves(n=512):
    h = spectrum_field(n, 7, 3, 90, 2.05, wind=0.55, spread=2.5) + 0.35 * spectrum_field(n, 8, 9, 120, 1.7, wind=1.5, spread=1.0)
    h /= h.std()
    # Sharper crests, flatter troughs.
    h = h + 0.16 * (h * h - 1.0)
    gx, gy = slopes(h)
    s = max(gx.std(), gy.std())
    wx, wy = (spectrum_field(n, 30 + i, 2, 14, 1.4) * 9.0 for i in range(2))
    lace = np.zeros((n, n))
    for count, weight, seed, sharp in ((90, 1.0, 1, 0.26), (420, 0.72, 2, 0.30), (1900, 0.45, 3, 0.36)):
        f1, f2 = cells(n, count, seed)
        web = 1.0 - smooth(0.0, sharp, f2 - f1)
        lace = np.maximum(lace, warp(web, wx, wy) * weight)
    patch = fbm(n, 50, 4, 4)
    lace = np.clip(lace * (0.45 + 0.9 * patch) + (patch - 0.5) * 0.35, 0.0, 1.0)
    lace = ndimage.gaussian_filter(lace, 0.6, mode="wrap")
    lace = (lace - lace.min()) / (lace.max() - lace.min())
    rgba = np.stack([0.5 + gx / s * 0.16, 0.5 + gy / s * 0.16, np.clip(0.5 + h * 0.15, 0, 1), lace], -1)
    save("sea_waves.png", rgba, "RGBA")


def make_caustics(n=512, rays=6):
    h = spectrum_field(n, 21, 4, 11, 1.2)
    gx, gy = slopes(h)
    s = max(gx.std(), gy.std())
    out = np.zeros((n, n))
    big = n * rays
    y, x = np.mgrid[0:big, 0:big].astype(np.float32) / rays
    for focus, weight in ((11.0, 0.55), (15.0, 0.45)):
        # A thicker water column bends the same ray further from its start.
        px = x - ndimage.map_coordinates(gx / s, [y, x], order=1, mode="wrap") * focus
        py = y - ndimage.map_coordinates(gy / s, [y, x], order=1, mode="wrap") * focus
        hits, _, _ = np.histogram2d(np.mod(py, n).ravel(), np.mod(px, n).ravel(), bins=n, range=[[0, n], [0, n]])
        out += weight * hits / (rays * rays)
    out = ndimage.gaussian_filter(out, 0.7, mode="wrap")
    out = np.clip((out - 0.45) / 4.2, 0.0, 1.0) ** 0.80
    save("caustics.png", out, "L")


# --- Clouds ---------------------------------------------------------------------------------------

BASE, TOP, REACH, CELL = 1.0, 2.7, 42.0, 0.06  # kilometres


@njit(parallel=True, fastmath=True, cache=True)
def _fill(grid, puffs):
    nz, ny, nx = grid.shape
    for i in prange(ny):
        for p in range(puffs.shape[0]):
            cx, cy, cz, r = puffs[p]
            y = i * CELL - REACH
            dy = y - cy
            if abs(dy) > r:
                continue
            x0 = max(0, int((cx - r + REACH) / CELL))
            x1 = min(nx - 1, int((cx + r + REACH) / CELL) + 1)
            for k in range(nz):
                dz = (BASE + k * CELL - cz) * 1.0
                rest = r * r - dy * dy - dz * dz
                if rest <= 0.0:
                    continue
                for j in range(x0, x1 + 1):
                    dx = j * CELL - REACH - cx
                    d = 1.0 - (dx * dx + dy * dy + dz * dz) / (r * r)
                    if d > 0.0:
                        grid[k, i, j] += d * d


@njit(fastmath=True, inline="always")
def _tri(g, z, y, x):
    nz, ny, nx = g.shape
    if z < 0 or y < 0 or x < 0 or z >= nz - 1 or y >= ny - 1 or x >= nx - 1:
        return 0.0
    k, i, j = int(z), int(y), int(x)
    fz, fy, fx = z - k, y - i, x - j
    a = (g[k, i, j] * (1 - fx) + g[k, i, j + 1] * fx) * (1 - fy) + (g[k, i + 1, j] * (1 - fx) + g[k, i + 1, j + 1] * fx) * fy
    b = (g[k + 1, i, j] * (1 - fx) + g[k + 1, i, j + 1] * fx) * (1 - fy) + (g[k + 1, i + 1, j] * (1 - fx) + g[k + 1, i + 1, j + 1] * fx) * fy
    return a * (1 - fz) + b * fz


@njit(fastmath=True, inline="always")
def _wrap(g, z, y, x):
    n = g.shape[0]
    z, y, x = z % n, y % n, x % n
    k, i, j = int(z), int(y), int(x)
    k1, i1, j1 = (k + 1) % n, (i + 1) % n, (j + 1) % n
    k, i, j = k % n, i % n, j % n
    fz, fy, fx = z - int(z), y - int(y), x - int(x)
    a = (g[k, i, j] * (1 - fx) + g[k, i, j1] * fx) * (1 - fy) + (g[k, i1, j] * (1 - fx) + g[k, i1, j1] * fx) * fy
    b = (g[k1, i, j] * (1 - fx) + g[k1, i, j1] * fx) * (1 - fy) + (g[k1, i1, j] * (1 - fx) + g[k1, i1, j1] * fx) * fy
    return a * (1 - fz) + b * fz


@njit(fastmath=True, inline="always")
def _density(grid, noise, x, y, z):
    body = _tri(grid, (z - BASE) / CELL, (y + REACH) / CELL, (x + REACH) / CELL)
    if body <= 0.0:
        return 0.0
    n = noise.shape[0]
    # Slow roll-off: the noise has a thick skin to carve billows and wisps out of.
    body = body / (body + 0.9)
    big = _wrap(noise, z * n / 2.6, y * n / 2.6, x * n / 2.6)
    d = body * 1.55 - 0.55 * big
    if d <= 0.18:
        return 0.0
    mid = _wrap(noise, z * n / 1.05, y * n / 1.05 + 7.0, x * n / 1.05 + 3.0)
    small = _wrap(noise, z * n / 0.36, y * n / 0.36 + 31.0, x * n / 0.36 + 11.0)
    d -= 0.52 * mid + 0.34 * small + 0.02
    d *= min(1.0, max(0.0, (z - BASE - 0.10 * mid) / 0.13))
    return min(1.0, max(0.0, d * 1.9))


@njit(parallel=True, fastmath=True, cache=True)
def _march(out, grid, noise, el_top, el_pow):
    hh, ww, _ = out.shape
    sigma = 26.0
    for row in prange(hh):
        v = (row + 0.5) / hh
        el = el_top * (1.0 - v) ** el_pow + 0.004
        se, ce = math.sin(el), math.cos(el)
        t0, t1 = BASE / se, min(TOP / se, REACH * 0.98 / ce)
        for col in range(ww):
            az = (col + 0.5) / ww * 2.0 * math.pi
            dx, dy = math.cos(az) * ce, math.sin(az) * ce
            rx, ry = -math.sin(az), math.cos(az)
            trans = 1.0
            r = g = b = 0.0
            t = t0 + ((row * 0.7548776662 + col * 0.5698402910) % 1.0) * 0.03
            while t < t1 and trans > 0.01:
                step = 0.012 + 0.0022 * t
                x, y, z = dx * t, dy * t, se * t
                d = _density(grid, noise, x, y, z)
                if d <= 0.0:
                    t += step * 1.6
                    continue
                a = 1.0 - math.exp(-d * sigma * step)
                lr = ll = lt = 0.0
                for s in range(1, 7):
                    q = 0.045 * s * s * 0.55 + 0.02
                    w = 0.045 * s
                    lr += w * _density(grid, noise, x + rx * q * 0.80, y + ry * q * 0.80, z + q * 0.60)
                    ll += w * _density(grid, noise, x - rx * q * 0.80, y - ry * q * 0.80, z + q * 0.60)
                    lt += w * _density(grid, noise, x, y, z + q)
                powder = 1.0 - 0.45 * math.exp(-d * 5.0)
                # Two exponents stand in for light that is scattered many times.
                r += trans * a * powder * (0.72 * math.exp(-lr * 7.0) + 0.28 * math.exp(-lr * 1.4))
                g += trans * a * powder * (0.72 * math.exp(-ll * 7.0) + 0.28 * math.exp(-ll * 1.4))
                b += trans * a * (0.65 * math.exp(-lt * 6.0) + 0.35 * math.exp(-lt * 1.2))
                trans *= 1.0 - a
                t += step
            al = 1.0 - trans
            if al > 0.002:
                out[row, col, 0] = r / al
                out[row, col, 1] = g / al
                out[row, col, 2] = b / al
            out[row, col, 3] = al


def _billow_noise(n=96, seed=5):
    """Tileable 3D noise made of inverted cell distances, so it reads as cauliflower."""
    from scipy.spatial import cKDTree
    rng = np.random.default_rng(seed)
    z, y, x = np.mgrid[0:n, 0:n, 0:n]
    at = np.stack([z, y, x], -1).reshape(-1, 3).astype(float)
    total = np.zeros(n ** 3)
    for side, w in ((3, 0.6), (6, 0.27), (12, 0.13)):
        g = np.stack(np.mgrid[0:side, 0:side, 0:side], -1).reshape(-1, 3)
        pts = np.mod((g + rng.uniform(0, 1, g.shape)) / side * n, n)
        d, _ = cKDTree(pts, boxsize=n).query(at, k=1)
        total += w * np.clip(d * side / n, 0, 1.1)
    total = (total - total.min()) / (total.max() - total.min())
    return total.reshape(n, n, n).astype(np.float32)


def make_clouds(w=4096, h=1024):
    rng = np.random.default_rng(int(os.environ.get("CLOUD_SEED", "12")))
    size = int(2 * REACH / CELL)
    grid = np.zeros((int((TOP - BASE) / CELL) + 2, size, size), np.float32)
    puffs = []
    centres = []
    tries = 0
    while len(centres) < 230 and tries < 9000:
        tries += 1
        rad = REACH * math.sqrt(rng.uniform(0.006, 0.95))
        az = rng.uniform(0, 2 * math.pi)
        # Streets of cloud along the wind instead of an even scatter.
        cx, cy = rad * math.cos(az), rad * math.sin(az)
        street = 0.5 + 0.5 * math.sin((cx * 0.35 + cy * 0.94) * 0.62 + 1.3 * math.sin(cx * 0.12))
        if rng.uniform() > 0.15 + 0.85 * street:
            continue
        big = rng.uniform() ** 2.0
        reach = 0.55 + 1.9 * big
        if any((cx - a) ** 2 + (cy - b) ** 2 < (0.9 * (reach + c)) ** 2 for a, b, c in centres):
            continue
        centres.append((cx, cy, reach))
        lean = rng.uniform(-0.5, 0.5)
        turn = rng.uniform(0, math.pi)
        for _ in range(int(10 + 34 * big)):
            u, a = rng.uniform() ** 0.6, rng.uniform(0, 2 * math.pi)
            qx, qy = reach * u * math.cos(a), reach * u * math.sin(a) * 0.6
            px, py = qx * math.cos(turn) - qy * math.sin(turn), qx * math.sin(turn) + qy * math.cos(turn)
            tall = (0.12 + 0.95 * big) * (1.0 - u) * rng.uniform(0.0, 1.0)
            r = (0.42 + 0.42 * big) * (1.15 - 0.50 * u) * rng.uniform(0.75, 1.2)
            puffs.append((cx + px + lean * tall, cy + py, BASE + 0.12 + tall, r))
    _fill(grid, np.array(puffs, np.float64))
    out = np.zeros((h, w, 4), np.float64)
    _march(out, grid, _billow_noise(), math.radians(72.0), 1.55)
    rgb, a = out[..., :3], out[..., 3]
    # Spread the light values under the soft edge so filtering finds no black.
    weight = np.stack([ndimage.gaussian_filter(a, 6, mode=("nearest", "wrap"))] * 3, -1)
    soft = np.stack([ndimage.gaussian_filter(rgb[..., c] * a, 6, mode=("nearest", "wrap")) for c in range(3)], -1)
    fill = soft / np.maximum(weight, 1e-3)
    rgb = np.where(a[..., None] > 0.02, rgb, fill)
    save("clouds.png", np.concatenate([np.clip(rgb, 0, 1), a[..., None]], -1), "RGBA")


# --- Foliage atlas (2048 x 1024): four leaf clusters | palm frond | grass over fern ----------------

@njit(fastmath=True, cache=True)
def _leaf(img, x0, y0, x1, y1, bx, by, ang, length, width, shade, tint, bend, tip):
    """One drop-shaped leaf: belly near the stalk, drawn-in tip, raised rib."""
    ca, sa = math.cos(ang), math.sin(ang)
    ext = length + width
    for py in range(max(y0, int(by - ext)), min(y1, int(by + ext) + 1)):
        for px in range(max(x0, int(bx - ext)), min(x1, int(bx + ext) + 1)):
            dx, dy = px + 0.5 - bx, py + 0.5 - by
            u = (dx * ca + dy * sa) / length
            if u < 0.0 or u > 1.0:
                continue
            v = -dx * sa + dy * ca - bend * length * u * u
            half = width * 0.5 * (u ** 0.55) * ((1.0 - u) ** tip) * 2.05
            if half < 0.35:
                half = 0.35
            e = abs(v) / half
            cover = min(1.0, max(0.0, half - abs(v) + 0.5))
            if cover <= 0.0:
                continue
            rib = math.exp(-((v / (0.05 * width + 0.6)) ** 2)) * (1.0 - 0.6 * u)
            veins = 0.5 + 0.5 * math.cos((u * 9.0 - e * 1.1) * 2.0 * math.pi)
            side = 0.10 if v > 0.0 else -0.07
            s = shade * (0.74 + 0.36 * u + side - 0.05 * veins * (1.0 - rib)) + 0.16 * rib
            thin = 0.45 + 0.55 * e
            o = img[py, px]
            o[0] = o[0] * (1 - cover) + s * cover
            o[1] = o[1] * (1 - cover) + tint * cover
            o[2] = o[2] * (1 - cover) + thin * cover
            o[3] = o[3] * (1 - cover) + cover


def _cluster(img, ox, oy, n, rng, leaves):
    cx, cy = ox + n / 2, oy + n / 2
    m = n * 0.02
    box = (int(ox + m), int(oy + m), int(ox + n - m), int(oy + n - m))
    # Back to front: dark leaves far out, bright ones in the middle on top.
    for i in range(leaves):
        depth = i / (leaves - 1)
        rad = n * 0.40 * (1.0 - depth) ** 0.62 * rng.uniform(0.70, 1.08)
        a = i * 2.39996 + rng.uniform(-0.35, 0.35)
        bx, by = cx + math.cos(a) * (rad * 0.80 - n * 0.055), cy + math.sin(a) * (rad * 0.80 - n * 0.055)
        ang = a + rng.uniform(-0.75, 0.75)
        length = n * rng.uniform(0.135, 0.195) * (1.0 - 0.10 * depth)
        _leaf(img, *box, bx, by, ang, length, length * rng.uniform(0.44, 0.58), 0.40 + 0.52 * depth + rng.uniform(-0.07, 0.07),
              rng.uniform(0.0, 1.0), rng.uniform(-0.22, 0.22), 0.80)


def make_foliage(ss=2):
    big = np.zeros((1024 * ss, 2048 * ss, 4), np.float64)
    rng = np.random.default_rng(4)
    half = 512 * ss
    for i in range(4):
        _cluster(big, (i % 2) * half, (i // 2) * half, half, rng, (96, 84, 104, 90)[i])
    # Palm frond: x across, stalk at the bottom, tip at the top.
    ox, w, h = 1024 * ss, 512 * ss, 1024 * ss
    mid = ox + w / 2
    count = 62
    for i in range(count):
        for s in (-1, 1):
            t = (i + 0.5 + 0.18 * s) / count
            y = h * (0.985 - 0.95 * t)
            reach = w * 0.55 * (math.sin(math.pi * min(1.0, 0.16 + 0.88 * t)) ** 0.62) * rng.uniform(0.86, 1.04)
            ang = math.radians(-90.0 + s * (62.0 - 38.0 * t + rng.uniform(-4.0, 4.0)))
            reach = min(reach, y * 0.94 / max(0.25, -math.sin(ang)))
            _leaf(big, ox + 6, 6, ox + w - 6, h - 4, mid, y, ang, max(reach, w * 0.05), w * rng.uniform(0.034, 0.046),
                  0.66 + 0.26 * t + rng.uniform(-0.12, 0.12), rng.uniform(0.0, 1.0), s * rng.uniform(-0.14, -0.02), 0.35)
    for py in range(int(h * 0.05), h):
        t = 1.0 - py / h
        r = w * (0.004 + 0.012 * (1.0 - t))
        x0, x1 = int(mid - r), int(mid + r) + 1
        big[py, x0:x1] = (0.95, 0.9, 0.2, 1.0)
    # Grass clump: blades fan out from the bottom edge.
    ox = 1536 * ss
    for i in range(46):
        depth = i / 45
        x = ox + half * (0.5 + rng.uniform(-0.26, 0.26))
        lean = (x - ox - half / 2) / half * 1.5 + rng.uniform(-0.30, 0.30)
        length = half * rng.uniform(0.50, 0.93) * (1.0 - abs(lean) * 0.25)
        _leaf(big, ox + 6, 6, ox + half - 6, half - 2, x, half * 0.998, -math.pi / 2 + lean * 0.55, length, half * rng.uniform(0.030, 0.050),
              0.55 + 0.38 * depth, rng.uniform(0.0, 1.0), lean * 0.22, 0.45)
    # Fern frond: paired drops that shrink towards the tip.
    for i in range(20):
        for s in (-1, 1):
            t = (i + 0.5) / 20
            y = half + half * (0.97 - 0.90 * t)
            reach = half * 0.50 * (1.0 - t) ** 0.75 * min(1.0, 0.45 + t * 4.0)
            _leaf(big, ox + 6, half + 6, ox + half - 6, half * 2 - 4, ox + half / 2, y, math.radians(-90 + s * (74 - 22 * t)), max(reach, half * 0.05),
                  half * 0.075 * (1.0 - 0.45 * t), 0.66 + 0.26 * t, rng.uniform(0.0, 1.0), -s * 0.10, 0.6)
    small = big.reshape(1024, ss, 2048, ss, 4)
    a = small[..., 3:].mean((1, 3))
    rgb = (small[..., :3] * small[..., 3:]).mean((1, 3)) / np.maximum(a, 1e-4)
    # Bleed colours outwards, otherwise the small mips grow dark seams.
    idx = ndimage.distance_transform_edt(a[..., 0] < 0.05, return_distances=False, return_indices=True)
    rgb = rgb[idx[0], idx[1]]
    save("foliage.png", np.concatenate([rgb, a], -1), "RGBA")


# --- Ground ---------------------------------------------------------------------------------------

def make_ground(n=512):
    broad = fbm(n, 60, 3, 5, 0.55)
    fine = np.clip(0.5 + 0.16 * spectrum_field(n, 70, 24, 200, 0.6), 0, 1)
    y, x = np.mgrid[0:n, 0:n] / n
    bend = spectrum_field(n, 80, 2, 8, 1.4) * 0.014
    ripple = np.sin(2 * np.pi * (y * 22 + x * 3 + bend * 22))
    ripple = 0.5 + 0.5 * np.sign(ripple) * np.abs(ripple) ** 0.9
    ripple = 0.5 + (ripple - 0.5) * smooth(0.25, 0.7, fbm(n, 90, 3, 3))
    f1, _ = cells(n, 500, 11)
    dx, dy = (spectrum_field(n, 95 + i, 3, 24, 1.0) * 5.0 for i in range(2))
    clumps = np.clip(1.0 - warp(f1, dx, dy) * 1.05, 0, 1)
    save("ground_noise.png", np.stack([broad, fine, ripple, clumps], -1), "RGBA")


ALL = {"waves": make_waves, "caustics": make_caustics, "clouds": make_clouds, "foliage": make_foliage, "ground": make_ground}

if __name__ == "__main__":
    for key in sys.argv[1:] or ALL:
        ALL[key]()
