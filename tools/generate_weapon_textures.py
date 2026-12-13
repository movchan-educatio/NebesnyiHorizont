"""Generate worn-metal / polymer PBR texture sets for the CC0 weapon pods.

Writes 1024x1024 PNGs (albedo + roughness + normal) into
Assets/Models/Weapons/ using only numpy + Pillow (system python):
  python tools/generate_weapon_textures.py

The look is abstract micro-wear (multi-octave value noise, fine grain,
light scratches polished smoother than the base metal) rather than a
photo decal, so it reads well at FPV-pod distance on the iOS renderer
without needing author-grade UVs. Shotgun gets Smart-UV-projected UVs
in build_cc0_weapons_detail.py; MG/GL40 already ship UVs.
"""

import os
import sys

import numpy as np
from PIL import Image, ImageDraw

SIZE = 512
OUT_DIR = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..",
                       "Assets", "Models", "Weapons")
RNG = np.random.default_rng(20261214)


def fbm(octaves=(4, 8, 16, 32, 64, 128), weights=None):
    total = np.zeros((SIZE, SIZE), dtype=np.float32)
    weights = weights or [0.42, 0.26, 0.16, 0.09, 0.05, 0.02][:len(octaves)]
    for grid, weight in zip(octaves, weights):
        small = Image.fromarray(
            (RNG.random((grid, grid)) * 255).astype(np.uint8), mode="L")
        big = small.resize((SIZE, SIZE), Image.BICUBIC)
        total += np.asarray(big, dtype=np.float32) / 255.0 * weight
    return total / max(sum(weights), 1e-6)


def scratches(draw, count, color, width=1, length=(18, 130)):
    for _ in range(count):
        x, y = RNG.integers(0, SIZE, 2)
        ang = RNG.random() * 2 * 3.14159
        ln = RNG.integers(length[0], length[1])
        draw.line([(x, y), (x + ln * np.cos(ang), y + ln * np.sin(ang))],
                  fill=color, width=width)


def blotches(draw, count, color, radius=(14, 90)):
    for _ in range(count):
        x, y = RNG.integers(0, SIZE, 2)
        r = int(RNG.integers(radius[0], radius[1]))
        draw.ellipse([x - r, y - r, x + r, y + r], fill=color)


def normal_from_height(height, strength=1.4):
    gx = np.gradient(height, axis=1) * strength
    gy = np.gradient(height, axis=0) * strength
    nx, ny = -gx, gy
    inv = 1.0 / np.sqrt(nx * nx + ny * ny + 1.0)
    rgb = np.stack([(nx * inv * 0.5 + 0.5) * 255,
                    (ny * inv * 0.5 + 0.5) * 255,
                    (inv * 0.5 + 0.5) * 255], axis=-1)
    return Image.fromarray(np.clip(rgb, 0, 255).astype(np.uint8), mode="RGB")


def save(img, name):
    path = os.path.join(OUT_DIR, name)
    img.save(path)
    print("WROTE", path)


def gunmetal_set():
    noise = fbm()
    fine = fbm(octaves=(32, 64, 128, 256), weights=[0.4, 0.3, 0.2, 0.1])
    shade = 0.88 + 0.24 * noise
    base = np.array([47, 51, 58], dtype=np.float32)
    albedo = np.clip(base[None, None, :] * shade[:, :, None], 0, 255).astype(np.uint8)
    img = Image.fromarray(albedo, mode="RGB")
    overlay = Image.new("RGBA", (SIZE, SIZE), (0, 0, 0, 0))
    draw = ImageDraw.Draw(overlay)
    blotches(draw, 26, (12, 13, 15, 70), radius=(20, 110))
    scratches(draw, 120, (150, 158, 166, 90), width=1, length=(6, 42))
    scratches(draw, 70, (8, 9, 11, 110), width=1, length=(6, 36))
    scratches(draw, 25, (190, 198, 208, 120), width=1, length=(4, 18))
    img.paste(Image.alpha_composite(img.convert("RGBA"), overlay).convert("RGB"), (0, 0))
    save(img, "tex_gunmetal_albedo.png")

    rough = np.clip(108 + (noise - 0.5) * 78 + (fine - 0.5) * 26, 55, 185)
    rimg = Image.fromarray(rough.astype(np.uint8), mode="L").convert("RGB")
    roverlay = Image.new("RGBA", (SIZE, SIZE), (0, 0, 0, 0))
    rdraw = ImageDraw.Draw(roverlay)
    scratches(rdraw, 120, (58, 58, 58, 130), width=1, length=(6, 42))   # polished scratches
    blotches(rdraw, 18, (165, 165, 165, 80), radius=(16, 80))
    rimg.paste(Image.alpha_composite(rimg.convert("RGBA"), roverlay).convert("RGB"), (0, 0))
    save(rimg, "tex_gunmetal_rough.png")
    save(normal_from_height(0.65 * fine + 0.35 * noise, strength=1.1),
         "tex_gunmetal_normal.png")


def polymer_set():
    noise = fbm()
    fine = fbm(octaves=(64, 128, 256), weights=[0.4, 0.35, 0.25])
    shade = 0.84 + 0.30 * noise
    base = np.array([31, 31, 34], dtype=np.float32)
    albedo = np.clip(base[None, None, :] * shade[:, :, None], 0, 255).astype(np.uint8)
    img = Image.fromarray(albedo, mode="RGB")
    overlay = Image.new("RGBA", (SIZE, SIZE), (0, 0, 0, 0))
    draw = ImageDraw.Draw(overlay)
    scratches(draw, 40, (90, 95, 102, 60), width=1, length=(6, 36))
    img.paste(Image.alpha_composite(img.convert("RGBA"), overlay).convert("RGB"), (0, 0))
    save(img, "tex_polymer_albedo.png")

    rough = np.clip(190 + (fine - 0.5) * 44, 150, 235)
    save(Image.fromarray(rough.astype(np.uint8), mode="L").convert("RGB"),
         "tex_polymer_rough.png")
    save(normal_from_height(fine, strength=0.65), "tex_polymer_normal.png")


def main():
    os.makedirs(OUT_DIR, exist_ok=True)
    gunmetal_set()
    polymer_set()
    print("TEXTURES_DONE")


if __name__ == "__main__":
    sys.exit(main())
