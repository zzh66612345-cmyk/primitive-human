#!/usr/bin/env python3
"""Deterministic original surface textures for V0.12.4. Pillow is needed to regenerate them."""

from math import cos, pi, sin
from pathlib import Path
from random import Random

from PIL import Image, ImageDraw, ImageFilter

ROOT = Path(__file__).resolve().parents[2] / "assets/terrain/v0124"
ROOT.mkdir(parents=True, exist_ok=True)
ORIGINAL = ROOT.parents[1] / "art/v011/candidates"


def foliage() -> None:
    size = 512
    rng = Random(4141)
    image = Image.new("RGB", (size, size))
    pixels = []
    for y in range(size):
        for x in range(size):
            u, v = x / size, y / size
            midrib = max(0.0, 1.0 - abs(u - 0.5) * 110.0) * 25
            veins = max(0.0, cos((v * 16 + abs(u - 0.5) * 7) * 2 * pi) - 0.85) * 21
            base = round(175 + 27 * sin(pi * v) + 6 * sin(19 * u + v) + rng.uniform(-11, 11))
            pixels.append(tuple(min(255, round(base * c + midrib + veins)) for c in (0.94, 1.0, 0.88)))
    image.putdata(pixels)
    atlas = Image.new("RGBA", (768, 512), (126, 130, 107, 0))
    atlas.paste(image.resize((244, 244), Image.Resampling.LANCZOS), (6, 6))
    for species, indices, start in (("pine", (0, 2), 1), ("broadleaf", (0, 1, 2), 3)):
        for column, index in enumerate(indices, start=start):
            path = ORIGINAL / f"{species}_lod0_{species}_crown_{index}.png"
            source = Image.open(path).convert("RGBA")
            source = source.crop(source.getchannel("A").getbbox())
            if species == "pine" or index == 1:
                source = source.rotate(-90, expand=True)
            source = source.resize((244, 244), Image.Resampling.LANCZOS)
            atlas.paste(source, (256 * (column % 3) + 6, 256 * (column // 3) + 6))
    atlas.save(ROOT / "leaf_surface.png")


def forest_floor() -> None:
    size = 256
    rng = Random(68764)
    image = Image.new("RGB", (size, size))
    data = []
    for y in range(size):
        for x in range(size):
            variation = 9 * sin(2 * pi * (x + 2 * y) / size) + rng.uniform(-14, 14)
            data.append(tuple(round(c + variation) for c in (77, 59, 43)))
    image.putdata(data)
    draw = ImageDraw.Draw(image)
    for i in range(270):
        x, y = rng.uniform(0, size), rng.uniform(0, size)
        length, width = rng.uniform(2.5, 10), rng.uniform(1.5, 3.8)
        angle = rng.uniform(0, 2 * pi)
        shift = rng.randrange(-15, 18)
        tone = tuple(c + shift for c in rng.choice(((111, 81, 49), (144, 108, 64), (92, 71, 48), (124, 92, 55))))
        for dx in (-size, 0, size):
            for dy in (-size, 0, size):
                def transform(a, b):
                    return x + dx + a * cos(angle) - b * sin(angle), y + dy + a * sin(angle) + b * cos(angle)
                shape = [(0, 0), (length * .22, -width * .65), (length * .63, -width), (length, 0),
                         (length * .65, width * .92), (length * .34, width * .64)]
                draw.polygon([transform(a, b) for a, b in shape], fill=tone)
                draw.line([transform(0, 0), transform(length, 0)], fill=tuple(c - 14 for c in tone), width=1)
    for i in range(13):
        x, y = rng.randrange(0, size), rng.randrange(0, size)
        draw.line([(x, y), (x + 5, y - 6), (x + rng.randrange(10, 20), y - 11)], fill=(81, 67, 51), width=2)
    image.filter(ImageFilter.GaussianBlur(0.33)).save(ROOT / "forest_floor.png")


foliage()
forest_floor()
