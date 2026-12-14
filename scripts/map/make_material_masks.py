#!/usr/bin/env python3
"""Generate original foliage silhouettes and tileable ground and water masks (Pillow)."""
from pathlib import Path
from random import Random
import math

from PIL import Image, ImageDraw

OUTPUT = Path(__file__).resolve().parents[2] / "assets/terrain/v09"


def branch_mask(kind):
    random = Random(141 + len(kind))
    canvas = Image.new("L", (512, 512))
    paint = ImageDraw.Draw(canvas)
    paint.line((64, 422, 450, 95), fill=255, width=10)
    for i in range(2, 20):
        t = i / 21
        x, y = 64 + 386 * t, 422 - 327 * t
        spread = (0.46 + math.sin(t * math.pi) * 0.54) * random.uniform(64, 102)
        for side in (-1, 1):
            tip = (x + side * spread - 12, y - spread)
            paint.line((x, y, *tip), fill=235, width=6)
            for j in range(1, 10):
                progress = j / 11
                px = x + (tip[0] - x) * progress
                py = y + (tip[1] - y) * progress
                size = random.uniform(7, 15) * (1.1 - progress * 0.45)
                if kind == "pine":
                    for k in range(-2, 3):
                        paint.line((px, py, px + side * size * (1.5 + k * 0.13), py - size * (1.5 - k * 0.25)),
                                   fill=random.randrange(200, 256), width=random.randrange(3, 6))
                else:
                    paint.ellipse((px - size, py - size * 1.5, px + size, py + size * 1.5),
                                  fill=random.randrange(205, 256))
    canvas.resize((128, 128), Image.Resampling.LANCZOS).save(OUTPUT / f"{kind}_spray.png")


def noise_map(size, frequencies, seed):
    random = Random(seed)
    harmonics = [(x, y, random.uniform(0, math.tau), gain) for x, y, gain in frequencies]
    return [[sum(math.sin((x * i + y * j) * math.tau / size + phase) * gain
                 for i, j, phase, gain in harmonics) for x in range(size)] for y in range(size)]


def gradient_masks():
    size = 128
    a = noise_map(size, [(1, 2, .21), (2, -1, .13), (3, 3, .08), (8, -5, .03)], 91)
    b = noise_map(size, [(2, 3, .19), (3, -2, .11), (5, -5, .07), (7, 6, .04)], 75)
    terrain = Image.new("RGB", (size, size))
    terrain.putdata([(round(255 * (.5 + a[y][x])), round(255 * (.5 + b[y][x])), 0)
                     for y in range(size) for x in range(size)])
    terrain.save(OUTPUT / "ground_variation.png")
    water = Image.new("RGB", (size, size))
    wave = noise_map(size, [(3, 4, .16), (12, -5, .10), (7, 11, .07), (4, -17, .04)], 164)
    water.putdata([(round(128 + 200 * (wave[y][(x+1) % size] - wave[y][x])),
                    round(128 + 200 * (wave[(y+1) % size][x] - wave[y][x])), round(255 * (.5 + wave[y][x])))
                   for y in range(size) for x in range(size)])
    water.save(OUTPUT / "water_flow.png")


if __name__ == "__main__":
    OUTPUT.mkdir(parents=True, exist_ok=True)
    branch_mask("oak")
    branch_mask("pine")
    gradient_masks()
