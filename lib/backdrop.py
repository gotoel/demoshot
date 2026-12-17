"""Backdrops and album covers for demos: soft, abstract, the same for the same seed.

    backdrop.py PRESET SEED WIDTH HEIGHT OUT.png   presets below, or a colour like #1e1e2e
    backdrop.py covers DIR                         cover1.png .. cover3.png
"""
import random, sys
from PIL import Image, ImageDraw, ImageFilter

# base colour, blob colours, how much the top fades (0 none .. 1 all), the colour it fades to
PRESETS = {
    "aurora": ((14, 14, 22), [(52, 30, 92), (20, 52, 88), (88, 30, 70), (18, 60, 64)], 0.65, (8, 8, 12)),
    "ember": ((20, 12, 10), [(110, 40, 20), (130, 70, 20), (90, 24, 40), (60, 20, 10)], 0.65, (12, 8, 8)),
    "ocean": ((8, 14, 24), [(16, 60, 110), (10, 90, 100), (40, 40, 120), (10, 40, 70)], 0.65, (6, 8, 14)),
    "forest": ((10, 16, 12), [(30, 80, 40), (60, 90, 30), (20, 70, 70), (40, 50, 20)], 0.65, (6, 10, 8)),
    "dusk": ((24, 16, 30), [(140, 60, 110), (220, 120, 90), (80, 60, 150), (180, 90, 140)], 0.4, (20, 12, 28)),
    "paper": ((236, 234, 228), [(210, 220, 236), (236, 214, 220), (214, 232, 220), (230, 226, 206)], 0.0, None),
}


def blobs(size, base, colours, count, blur, seed):
    rnd = random.Random(seed)
    img = Image.new("RGB", size, base)
    d = ImageDraw.Draw(img)
    w, h = size
    for i in range(count):
        c = colours[i % len(colours)]
        r = rnd.uniform(0.25, 0.6) * max(w, h)
        x, y = rnd.uniform(-0.1, 1.1) * w, rnd.uniform(-0.1, 1.1) * h
        d.ellipse([x - r, y - r, x + r, y + r], fill=c)
    return img.filter(ImageFilter.GaussianBlur(blur))


def backdrop(preset, seed, w, h, out):
    if preset.startswith("#"):
        Image.new("RGB", (w, h), preset).save(out)
        return
    base, colours, shade, dark = PRESETS[preset]
    # Drawn small and scaled up: blurring a full-size picture is slow and looks the same.
    sw, sh = 1600, max(1, round(1600 * h / w))
    img = blobs((sw, sh), base, colours, 7, 160, seed)
    if shade:  # darker at the top, where bars, notches and title bars sit
        ramp = Image.linear_gradient("L").resize((sw, sh)).point(lambda v: int(255 * (1 - shade) + v * shade))
        img = Image.composite(img, Image.new("RGB", (sw, sh), dark), ramp)
    img.resize((w, h), Image.LANCZOS).save(out)


def covers(out):
    for i, (base, colours, seed) in enumerate([
        ((40, 10, 60), [(255, 92, 140), (255, 170, 70), (150, 60, 255)], 11),
        ((6, 26, 40), [(40, 200, 220), (40, 110, 255), (120, 255, 200)], 23),
        ((30, 34, 8), [(190, 240, 60), (255, 220, 60), (40, 170, 90)], 31),
    ]):
        img = blobs((480, 480), base, colours, 6, 50, seed)
        d = ImageDraw.Draw(img)
        rnd = random.Random(seed)
        for _ in range(3):  # a few crisp rings, so it reads as artwork, not a blur
            r = rnd.uniform(60, 200)
            x, y = rnd.uniform(100, 380), rnd.uniform(100, 380)
            d.ellipse([x - r, y - r, x + r, y + r], outline=(255, 255, 255), width=3)
        img.save(f"{out}/cover{i + 1}.png")


if __name__ == "__main__":
    if sys.argv[1] == "covers":
        import os
        os.makedirs(sys.argv[2], exist_ok=True)
        covers(sys.argv[2])
    else:
        preset, seed, w, h, out = sys.argv[1:6]
        if preset not in PRESETS and not preset.startswith("#"):
            sys.exit(f"unknown backdrop {preset}; one of: {', '.join(PRESETS)}, or a colour like #1e1e2e")
        backdrop(preset, int(seed), int(w), int(h), out)
