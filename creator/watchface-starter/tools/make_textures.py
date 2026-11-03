#!/usr/bin/env python3
"""Render the optional near-black dial textures (mottled washi, snowfall, birch bark, windswept).

Needs pillow + numpy. Run from creator/watchface-starter:  python3 tools/make_textures.py
Writes resources-round-<N>x<N>/drawables/tex_<name>.png at the strongest ("Bold") level,
dithered to RGB565 (the Venu 3's 16-bit colour). The watch tints them darker for the
weaker Texture Strength settings, so one image per pattern covers every strength.
1.4.1: every pattern catches the light (relief stronger toward the upper left, a slightly darker
rim, calmer fine grain); mottled washi is lower in contrast; Windswept is new. Same maths as the
approved 1.4.1 design preview.
"""
import os
import numpy as np
from PIL import Image

# Calibration knobs: judge on the watch, tweak, re-run.
BASE = 26.0   # dial grey at Bold (0-255); the watch scales it down for weaker strengths
AMP = 34.0    # relief at Bold; Medium (x0.55) is a little above the preview's "visible" setting
RIM = 0.22    # how much darker the dial gets toward the rim
WASHI = (0.85, 0.72)   # washi base / relief multipliers: nearly black at wrist distance


def perm(seed):
    p = list(range(256))
    s = seed
    for i in range(255, 0, -1):
        s = (s * 16807) % 2147483647
        j = s % (i + 1)
        p[i], p[j] = p[j], p[i]
    return np.array(p + p, dtype=np.int64)


def value_noise(p):
    def n(x, y):
        fx, fy = np.floor(x), np.floor(y)
        xi, yi = fx.astype(np.int64) & 255, fy.astype(np.int64) & 255
        u, v = x - fx, y - fy
        u, v = u * u * (3 - 2 * u), v * v * (3 - 2 * v)
        h = lambda i, j: p[p[i] + j] / 255.0
        a, b, c, d = h(xi, yi), h(xi + 1, yi), h(xi, yi + 1), h(xi + 1, yi + 1)
        return a + (b - a) * u + (c - a) * v + (a - b - c + d) * u * v
    return n


N1, N2, N3 = value_noise(perm(7)), value_noise(perm(19)), value_noise(perm(31))


def smooth(e0, e1, v):
    t = np.clip((v - e0) / (e1 - e0), 0.0, 1.0)
    return t * t * (3 - 2 * t)


def windswept(x, y):
    """Patches of short straight brush strokes in three directions, gently warped."""
    wx = x + 16 * (fbm(N3, x / 90, y / 90, 2) - 0.5)
    wy = y + 16 * (fbm(N2, x / 90 + 7, y / 90 + 3, 2) - 0.5)
    def layer(th, n):
        c, s = np.cos(th), np.sin(th)
        return fbm(n, (wx * c + wy * s) / 20, (-wx * s + wy * c) / 1.7, 3)
    wa = np.exp(12 * fbm(N1, x / 80 + 11, y / 80 + 5, 3))
    wb = np.exp(12 * fbm(N2, x / 80 + 23, y / 80 + 17, 3))
    wc = np.exp(12 * fbm(N3, x / 80 + 31, y / 80 + 29, 3))
    streak = (layer(0.5, N1) * wa + layer(-0.7, N2) * wb + layer(1.4, N3) * wc) / (wa + wb + wc)
    patch = smooth(0.4, 0.62, fbm(N2, x / 60, y / 60, 4))
    return streak * (0.45 + 0.55 * patch) * 0.8 + patch * 0.2


def fbm(n, x, y, octaves):
    s, a, t = 0.0, 0.5, 0.0
    for _ in range(octaves):
        s = s + a * n(x, y)
        t += a
        x, y, a = x * 2.03, y * 2.03, a * 0.5
    return s / t


HEIGHT = {   # 1.4.1: the fine-grain octave is calmer than in 1.4.0
    "washi": lambda x, y: np.clip((fbm(N1, x / 55, y / 55, 5) - 0.38) * 3.2, 0, 1) * 0.88 + fbm(N2, x / 6, y / 6, 2) * 0.12,
    "snowfall": lambda x, y: fbm(N1, x / 7, y / 9, 3) * 0.82 + fbm(N3, x / 2.6, y / 2.6, 2) * 0.18,
    "birch": lambda x, y: fbm(N1, x / 3.2, y / 48, 3) * 0.82 + fbm(N2, x / 24, y / 7, 2) * 0.18,
    "windswept": windswept,
}


def render(kind, n):
    y, x = np.mgrid[0:n + 2, 0:n + 2].astype(np.float64)
    h = HEIGHT[kind](x, y)
    gx = h[1:-1, 2:] - h[1:-1, :-2]
    gy = h[2:, 1:-1] - h[:-2, 1:-1]
    shade = (gx + gy) * 0.7071 + (h[1:-1, 1:-1] - 0.5) * 0.15   # relief lit from the upper left
    yy, xx = np.mgrid[0:n, 0:n].astype(np.float64)
    d = np.hypot(xx - n / 2, yy - n / 2) / (n / 2)
    light = np.clip(1 - np.hypot(xx - n * 0.2, yy - n * 0.15) / (n * 1.1), 0, 1)
    base = BASE * (1 - RIM * smooth(0.55, 1.0, d))      # slightly darker toward the rim
    amp = AMP * (0.5 + 0.5 * light)                     # relief catches the light up-left
    if kind == "washi":
        base, amp = base * WASHI[0], amp * WASHI[1]
    v = base + amp * shade / np.abs(shade).max()
    return np.stack([v, v, v + 1.5], axis=-1)


def dither565(img):
    h, w, _ = img.shape
    out = np.zeros((h, w, 3), np.uint8)
    for ch, bits in enumerate((5, 6, 5)):
        top = (1 << bits) - 1
        p = img[..., ch].tolist()
        o = out[..., ch]
        for yy in range(h):
            row, nxt = p[yy], p[yy + 1] if yy + 1 < h else None
            for xx in range(w):
                q = min(top, max(0, round(row[xx] * top / 255)))
                err = row[xx] - q * 255 / top
                o[yy, xx] = (q << (8 - bits)) | (q >> (2 * bits - 8))
                if xx + 1 < w:
                    row[xx + 1] += err * 7 / 16
                if nxt is not None:
                    if xx > 0:
                        nxt[xx - 1] += err * 3 / 16
                    nxt[xx] += err * 5 / 16
                    if xx + 1 < w:
                        nxt[xx + 1] += err / 16
    return out


if __name__ == "__main__":
    for n in (454, 390):   # venu3, venu3s
        folder = f"resources-round-{n}x{n}/drawables"
        os.makedirs(folder, exist_ok=True)
        for kind in HEIGHT:
            path = f"{folder}/tex_{kind}.png"
            Image.fromarray(dither565(render(kind, n))).save(path, optimize=True)
            print(f"wrote {path}  {os.path.getsize(path) // 1024} KB")
