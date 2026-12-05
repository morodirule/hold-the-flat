#!/usr/bin/env python3
"""Generuje grafiki wnętrz sklepów i ikony przedmiotów.

Ten skrypt jest jedynym źródłem tych PNG — dzięki temu można je odtworzyć
bez zewnętrznych narzędzi graficznych (tylko Python + Pillow).

Wyjście:
  assets/shops/wnetrze_<shop>.png   — tła 16:9 (1920×1080) dla czterech sklepów
  assets/items/icons/<item_id>.png  — przezroczyste ikony 256×256

Styl: płaskie, przygaszone kolory z grubym konturem, dopasowane do
istniejących rysunków z assets/mapa (sklep/apteka/stonka/galeria).

Uruchomienie:
  python3 tools/generate_shop_assets.py
"""

from __future__ import annotations

import math
import os
import random

from PIL import Image, ImageChops, ImageDraw, ImageFilter

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
SHOPS_DIR = os.path.join(ROOT, "assets", "shops")
ICONS_DIR = os.path.join(ROOT, "assets", "items", "icons")

INK = (22, 19, 15)
SHOPS = {
    "sklep": {
        "wall": (74, 68, 58),
        "wall_dark": (48, 43, 37),
        "shelf": (112, 88, 62),
        "accent": (214, 164, 74),
        "floor": (57, 51, 43),
    },
    "apteka": {
        "wall": (86, 101, 104),
        "wall_dark": (51, 63, 67),
        "shelf": (196, 199, 194),
        "accent": (121, 199, 207),
        "floor": (61, 69, 70),
    },
    "stonka": {
        "wall": (82, 72, 61),
        "wall_dark": (49, 43, 37),
        "shelf": (104, 82, 60),
        "accent": (199, 138, 92),
        "floor": (58, 50, 42),
    },
    "galeria": {
        "wall": (78, 76, 92),
        "wall_dark": (45, 44, 56),
        "shelf": (124, 121, 136),
        "accent": (162, 148, 214),
        "floor": (55, 54, 64),
    },
}


# --------------------------------------------------------------------------- helpers


def outline_poly(draw: ImageDraw.ImageDraw, pts, fill, width=8, ink=INK) -> None:
    draw.polygon(pts, fill=fill)
    draw.line(list(pts) + [pts[0]], fill=ink, width=width, joint="curve")


def outline_rect(draw, box, fill, width=8, radius=0, ink=INK) -> None:
    if radius:
        draw.rounded_rectangle(box, radius=radius, fill=fill, outline=ink, width=width)
    else:
        draw.rectangle(box, fill=fill, outline=ink, width=width)


def outline_ellipse(draw, box, fill, width=8, ink=INK) -> None:
    draw.ellipse(box, fill=fill, outline=ink, width=width)


def scale_palette(color, factor: float):
    return tuple(max(0, min(255, int(c * factor))) for c in color)


def add_glow(img: Image.Image, center, radius, color, alpha=90) -> Image.Image:
    layer = Image.new("RGBA", img.size, (0, 0, 0, 0))
    gd = ImageDraw.Draw(layer)
    x, y = center
    gd.ellipse([x - radius, y - radius, x + radius, y + radius], fill=color + (alpha,))
    layer = layer.filter(ImageFilter.GaussianBlur(radius / 2.4))
    # alpha_composite mutuje `img` w miejscu — dzięki temu `ImageDraw`
    # utworzony wcześniej nadal rysuje po tym samym obrazie.
    img.alpha_composite(layer)
    return img


def vignette(img: Image.Image, strength: float = 0.85) -> Image.Image:
    w, h = img.size
    mask = Image.new("L", (w, h), 0)
    md = ImageDraw.Draw(mask)
    md.ellipse([-w * 0.22, -h * 0.3, w * 1.22, h * 1.32], fill=255)
    mask = mask.filter(ImageFilter.GaussianBlur(260))
    dark = Image.new("RGBA", (w, h), (10, 9, 7, 255))
    out = Image.composite(img, dark, mask)
    # Zachowaj część detalu na brzegach — tło i tak jest przyciemniane w UI.
    return Image.blend(out, img, 1.0 - strength * 0.6)


# ----------------------------------------------------------------------- interiors


def draw_floor(draw: ImageDraw.ImageDraw, w: int, h: int, palette) -> None:
    horizon = int(h * 0.74)
    draw.rectangle([0, horizon, w, h], fill=palette["floor"], outline=INK, width=8)
    for i in range(1, 9):
        t = (i / 9.0) ** 1.7
        x = int(w * t)
        draw.line([(x, horizon), (int(w * (0.5 + (t - 0.5) * 3.2)), h)], fill=INK, width=5)
    for i in range(1, 5):
        y = horizon + int((h - horizon) * (i / 5.0) ** 1.6)
        draw.line([(0, y), (w, y)], fill=INK, width=4)


def draw_ceiling_light(draw, img, w: int, h: int, palette) -> Image.Image:
    draw.rectangle([int(w * 0.18), int(h * 0.05), int(w * 0.82), int(h * 0.075)],
                   fill=(226, 219, 198), outline=INK, width=6)
    img = add_glow(img, (w * 0.5, h * 0.07), w * 0.30, (240, 228, 195), 70)
    return img


def draw_back_shelves(draw, w: int, h: int, palette, rows: int = 3) -> None:
    rng = random.Random(7)
    left, right = int(w * 0.12), int(w * 0.88)
    top = int(h * 0.30)
    gap = int(h * 0.13)
    for row in range(rows):
        y = top + row * gap
        # towary na półce
        x = left + 24
        while x < right - 40:
            kind = rng.random()
            width = rng.randint(18, 40)
            height = rng.randint(28, 64)
            base = scale_palette(palette["accent"], rng.uniform(0.55, 1.0))
            if kind < 0.5:
                outline_rect(draw, [x, y + gap - height, x + width, y + gap], base, width=4)
                draw.line([(x + 4, y + gap - height + 10), (x + width - 4, y + gap - height + 10)],
                          fill=scale_palette(base, 0.7), width=4)
            elif kind < 0.8:
                outline_rect(draw, [x + 5, y + gap - height, x + width - 5, y + gap - height + 14],
                             (180, 178, 168), width=4)
                outline_rect(draw, [x + 4, y + gap - height + 12, x + width - 4, y + gap], base, width=4)
            else:
                outline_ellipse(draw, [x, y + gap - height, x + width, y + gap], scale_palette(base, 0.85), width=4)
                draw.rectangle([x + width // 2 - 4, y + gap - height - 8, x + width // 2 + 4, y + gap - height + 6], fill=INK)
            x += width + rng.randint(12, 30)
        # deska + wspornik
        outline_rect(draw, [left, y + gap, right, y + gap + 16], palette["shelf"], width=6)
        draw.rectangle([left, y + gap + 16, left + 10, h], fill=palette["wall_dark"])
        draw.rectangle([right - 10, y + gap + 16, right, h], fill=palette["wall_dark"])


def draw_wall(draw, w: int, h: int, palette) -> None:
    horizon = int(h * 0.74)
    bands = 10
    for i in range(bands):
        y0 = int(horizon * i / bands)
        y1 = int(horizon * (i + 1) / bands) + 1
        t = i / (bands - 1)
        color = tuple(int(a + (b - a) * t) for a, b in zip(palette["wall_dark"], palette["wall"]))
        draw.rectangle([0, y0, w, y1], fill=color)
    # pionowe fugi płyt
    for i in range(1, 9):
        x = int(w * i / 9)
        draw.line([(x, 0), (x, horizon)], fill=scale_palette(palette["wall_dark"], 0.82), width=4)


def draw_sklep(draw, img, w: int, h: int, palette) -> Image.Image:
    draw_wall(draw, w, h, palette)
    draw_floor(draw, w, h, palette)
    draw_back_shelves(draw, w, h, palette, rows=3)
    # lada przy dolnej krawędzi
    counter_top = int(h * 0.80)
    outline_poly(draw, [(int(w * 0.02), counter_top), (int(w * 0.58), counter_top),
                        (int(w * 0.66), h), (0, h)], (96, 74, 52), width=8)
    outline_rect(draw, [int(w * 0.02), counter_top - 22, int(w * 0.58), counter_top + 8],
                 (140, 112, 76), width=8)
    # kasa
    outline_rect(draw, [int(w * 0.40), counter_top - 90, int(w * 0.52), counter_top - 22],
                 (166, 170, 172), width=6, radius=8)
    outline_rect(draw, [int(w * 0.43), counter_top - 132, int(w * 0.49), counter_top - 92],
                 (120, 128, 132), width=6, radius=8)
    # gazety / koszyk
    outline_rect(draw, [int(w * 0.08), counter_top - 58, int(w * 0.26), counter_top - 24],
                 (198, 186, 160), width=6)
    draw.line([(int(w * 0.17), counter_top - 58), (int(w * 0.17), counter_top - 24)], fill=INK, width=4)
    # plakat (bez liter)
    outline_rect(draw, [int(w * 0.66), int(h * 0.20), int(w * 0.78), int(h * 0.36)],
                 palette["accent"], width=7)
    draw.line([(int(w * 0.68), int(h * 0.30)), (int(w * 0.76), int(h * 0.30))], fill=INK, width=5)
    draw.line([(int(w * 0.68), int(h * 0.32)), (int(w * 0.74), int(h * 0.32))], fill=INK, width=5)
    return draw_ceiling_light(draw, img, w, h, palette)


def draw_apteka(draw, img, w: int, h: int, palette) -> Image.Image:
    draw_wall(draw, w, h, palette)
    draw_floor(draw, w, h, palette)
    draw_back_shelves(draw, w, h, palette, rows=3)
    # zielony krzyż na ścianie
    cx, cy, arm = int(w * 0.82), int(h * 0.24), int(h * 0.055)
    outline_rect(draw, [cx - arm // 3, cy - arm, cx + arm // 3, cy + arm], (120, 196, 150), width=6)
    outline_rect(draw, [cx - arm, cy - arm // 3, cx + arm, cy + arm // 3], (120, 196, 150), width=6)
    img = add_glow(img, (cx, cy), arm * 2.4, (120, 210, 150), 60)
    # lada z szybą
    counter_top = int(h * 0.80)
    outline_poly(draw, [(int(w * 0.04), counter_top), (int(w * 0.62), counter_top),
                        (int(w * 0.68), h), (0, h)], (176, 186, 188), width=8)
    outline_rect(draw, [int(w * 0.04), counter_top - 16, int(w * 0.62), counter_top + 10],
                 (216, 222, 222), width=8)
    for i in range(4):
        x = int(w * (0.09 + i * 0.13))
        outline_rect(draw, [x, counter_top - 70, x + int(w * 0.07), counter_top - 20],
                     (222, 224, 214), width=5, radius=6)
        draw.line([(x + 10, counter_top - 48), (x + int(w * 0.07) - 10, counter_top - 48)], fill=INK, width=4)
    return draw_ceiling_light(draw, img, w, h, palette)


def draw_stonka(draw, img, w: int, h: int, palette) -> Image.Image:
    draw_wall(draw, w, h, palette)
    draw_floor(draw, w, h, palette)
    draw_back_shelves(draw, w, h, palette, rows=3)
    rng = random.Random(21)
    # sterty gratów na podłodze
    horizon = int(h * 0.74)
    for pile in range(3):
        bx = int(w * (0.06 + pile * 0.30))
        by = horizon + int(h * 0.03)
        outline_poly(draw, [(bx, by), (bx + int(w * 0.22), by - 30),
                            (bx + int(w * 0.26), h), (bx + int(w * 0.02), h)],
                     scale_palette(palette["wall"], 0.9), width=8)
        for _ in range(7):
            ox = bx + rng.randint(10, int(w * 0.20))
            oy = by + rng.randint(-20, int(h * 0.12))
            size = rng.randint(30, 80)
            color = scale_palette(palette["accent"], rng.uniform(0.55, 1.0))
            if rng.random() < 0.5:
                outline_rect(draw, [ox, oy, ox + size, oy + size * 0.7], color, width=5)
            else:
                outline_ellipse(draw, [ox, oy, ox + size, oy + size * 0.7], color, width=5)
    # rower w tle
    bx, by = int(w * 0.58), int(h * 0.55)
    outline_ellipse(draw, [bx, by, bx + 90, by + 90], (60, 58, 55), width=7)
    outline_ellipse(draw, [bx + 150, by, bx + 240, by + 90], (60, 58, 55), width=7)
    draw.line([(bx + 45, by + 45), (bx + 120, by - 30), (bx + 195, by + 45)], fill=INK, width=8)
    draw.line([(bx + 120, by - 30), (bx + 120, by + 45)], fill=INK, width=8)
    # goła żarówka
    draw.line([(w * 0.50, 0), (w * 0.50, h * 0.16)], fill=INK, width=5)
    img = add_glow(img, (w * 0.50, h * 0.19), w * 0.13, (236, 214, 160), 90)
    outline_ellipse(draw, [w * 0.50 - 22, h * 0.17, w * 0.50 + 22, h * 0.21], (246, 230, 186), width=5)
    return img


def draw_galeria(draw, img, w: int, h: int, palette) -> Image.Image:
    draw_wall(draw, w, h, palette)
    draw_floor(draw, w, h, palette)
    # pasaż: trzy zamknięte lokale w głębi, rozdzielone filarami
    units = [(0.06, 0.30), (0.34, 0.62), (0.66, 0.90)]
    top, bottom = int(h * 0.27), int(h * 0.58)
    for (u0, u1) in units:
        left, right = int(w * u0), int(w * u1)
        # szyld lokalu
        outline_rect(draw, [left + 8, top - int(h * 0.055), right - 8, top - 6],
                     scale_palette(palette["accent"], 0.85), width=6)
        # roleta
        outline_rect(draw, [left + 8, top, right - 8, bottom],
                     scale_palette(palette["wall_dark"], 1.2), width=7)
        for i in range(1, 9):
            y = top + int((bottom - top) * i / 9)
            draw.line([(left + 16, y), (right - 16, y)],
                      fill=scale_palette(palette["wall_dark"], 0.82), width=4)
    # filary między lokalami
    for x in (0.31, 0.63, 0.92):
        outline_rect(draw, [int(w * x), int(h * 0.20), int(w * x) + 26, int(h * 0.62)],
                     scale_palette(palette["wall"], 0.9), width=6)
    # ruchome schody po prawej (ukośna wstęga ze stopniami) — za straganami
    sx, sy = int(w * 0.72), int(h * 0.92)
    for i in range(9):
        px = sx + i * 26
        py = sy - i * 34
        outline_poly(draw, [(px, py), (px + 46, py - 6), (px + 46, py - 34), (px, py - 28)],
                     scale_palette(palette["shelf"], 0.6 + i * 0.02), width=5)
    # kałuże — stonowane, bez mocnego kontrastu
    puddle = scale_palette(palette["floor"], 1.35)
    for (px, py, rx, ry) in ((0.16, 0.90, 0.10, 0.018), (0.46, 0.96, 0.13, 0.022), (0.82, 0.91, 0.08, 0.016)):
        box = [int(w * (px - rx)), int(h * (py - ry)), int(w * (px + rx)), int(h * (py + ry))]
        draw.ellipse(box, fill=puddle, outline=scale_palette(palette["floor"], 0.8), width=4)
    # otwarte stragany na pierwszym planie
    for (kx, kw) in ((0.05, 0.24), (0.36, 0.22)):
        x0, x1 = int(w * kx), int(w * (kx + kw))
        ct = int(h * 0.84)
        # markiza nad straganem
        outline_poly(draw, [(x0 - 12, int(h * 0.58)), (x1 + 12, int(h * 0.58)),
                            (x1 - 2, int(h * 0.625)), (x0 + 2, int(h * 0.625))],
                     scale_palette(palette["accent"], 0.8), width=6)
        # korpus lady
        outline_rect(draw, [x0, ct, x1, h], scale_palette(palette["wall_dark"], 0.8), width=8)
        for i in range(1, 4):
            bx = x0 + int((x1 - x0) * i / 4)
            draw.line([(bx, ct + 30), (bx, h)], fill=INK, width=5)
        # blat
        outline_rect(draw, [x0 - 12, ct - 22, x1 + 12, ct + 10], palette["shelf"], width=7)
        # towar na blacie
        rng = random.Random(int(kx * 100))
        x = x0 + 18
        while x < x1 - 46:
            bw = rng.randint(34, 58)
            bh = rng.randint(30, 56)
            outline_rect(draw, [x, ct - 22 - bh, x + bw, ct - 18],
                         scale_palette(palette["accent"], rng.uniform(0.55, 1.0)), width=4)
            x += bw + 12
    img = add_glow(img, (w * 0.5, h * 0.08), w * 0.36, (196, 202, 226), 55)
    return img


INTERIOR_BUILDERS = {
    "sklep": draw_sklep,
    "apteka": draw_apteka,
    "stonka": draw_stonka,
    "galeria": draw_galeria,
}


def build_interior(shop_id: str) -> None:
    palette = SHOPS[shop_id]
    w, h = 1920, 1080
    img = Image.new("RGBA", (w, h), (12, 10, 8, 255))
    draw = ImageDraw.Draw(img)
    img = INTERIOR_BUILDERS[shop_id](draw, img, w, h, palette)
    img = vignette(img, strength=0.9)
    os.makedirs(SHOPS_DIR, exist_ok=True)
    out = os.path.join(SHOPS_DIR, f"wnetrze_{shop_id}.png")
    img.convert("RGB").save(out, optimize=True)
    print("zapisano", out)


# --------------------------------------------------------------------------- ikony

SIZE = 256


def icon_canvas() -> tuple[Image.Image, ImageDraw.ImageDraw]:
    img = Image.new("RGBA", (SIZE, SIZE), (0, 0, 0, 0))
    return img, ImageDraw.Draw(img)


def icon_food() -> Image.Image:
    img, d = icon_canvas()
    # chleb
    outline_poly(d, [(36, 200), (36, 130), (58, 100), (110, 88), (156, 108), (168, 150), (168, 200)],
                 (196, 150, 92), width=7)
    for i in range(3):
        d.line([(64 + i * 30, 112), (78 + i * 30, 142)], fill=INK, width=6)
    # puszka
    outline_rect(d, [172, 96, 226, 200], (146, 152, 158), width=7, radius=8)
    outline_rect(d, [172, 128, 226, 172], (178, 66, 46), width=6)
    outline_ellipse(d, [172, 88, 226, 108], (196, 200, 204), width=6)
    # makaron
    outline_poly(d, [(96, 206), (150, 196), (164, 240), (110, 250)], (214, 186, 96), width=6)
    return img


def icon_water() -> Image.Image:
    img, d = icon_canvas()
    outline_rect(d, [96, 74, 160, 216], (168, 205, 216), width=7, radius=14)
    outline_rect(d, [118, 46, 138, 76], (168, 205, 216), width=6)
    outline_rect(d, [110, 28, 146, 50], (78, 122, 140), width=6, radius=6)
    outline_rect(d, [96, 122, 160, 178], (232, 236, 232), width=6)
    d.line([(112, 138), (112, 164)], fill=(78, 122, 140), width=6)
    d.line([(124, 134), (124, 168)], fill=(78, 122, 140), width=6)
    return img


def icon_sugar_food() -> Image.Image:
    img, d = icon_canvas()
    outline_rect(d, [38, 110, 168, 206], (104, 66, 42), width=7, radius=6)
    for i in range(1, 4):
        d.line([(38 + i * 32, 110), (38 + i * 32, 206)], fill=INK, width=5)
    outline_rect(d, [38, 96, 168, 118], (176, 62, 52), width=5)
    # cukierek
    outline_ellipse(d, [146, 62, 202, 118], (222, 132, 150), width=6)
    outline_poly(d, [(146, 90), (120, 74), (126, 106)], (222, 132, 150), width=5)
    outline_poly(d, [(202, 90), (228, 74), (222, 106)], (222, 132, 150), width=5)
    return img


def icon_toilet_paper() -> Image.Image:
    img, d = icon_canvas()
    outline_rect(d, [64, 74, 196, 212], (232, 226, 210), width=7, radius=16)
    outline_ellipse(d, [64, 58, 196, 106], (244, 240, 226), width=6)
    outline_ellipse(d, [104, 68, 156, 96], (150, 142, 124), width=6)
    outline_ellipse(d, [112, 73, 148, 91], (72, 66, 56), width=4)
    d.line([(196, 130), (228, 150), (222, 196), (196, 190)], fill=INK, width=6)
    d.line([(196, 130), (228, 150), (222, 196), (196, 190)], fill=(232, 226, 210), width=2)
    return img


def icon_heart_meds() -> Image.Image:
    img, d = icon_canvas()
    outline_rect(d, [26, 96, 140, 208], (198, 202, 206), width=7, radius=10)
    for row in range(2):
        for col in range(3):
            cx = 48 + col * 32
            cy = 122 + row * 38
            outline_ellipse(d, [cx, cy, cx + 22, cy + 22], (236, 232, 220), width=4)
    outline_rect(d, [148, 66, 228, 210], (168, 108, 56), width=7, radius=10)
    outline_rect(d, [152, 54, 224, 80], (232, 228, 214), width=6, radius=5)
    outline_rect(d, [152, 118, 224, 168], (236, 232, 219), width=5)
    d.line([(160, 132), (216, 132)], fill=(170, 60, 56), width=5)
    d.line([(160, 148), (204, 148)], fill=INK, width=4)
    return img


def icon_insulin() -> Image.Image:
    img, d = icon_canvas()
    outline_rect(d, [46, 96, 114, 212], (196, 222, 226), width=7, radius=12)
    outline_rect(d, [46, 142, 114, 196], (240, 238, 228), width=5)
    outline_rect(d, [58, 82, 102, 100], (206, 130, 66), width=6, radius=4)
    # strzykawka
    outline_rect(d, [132, 118, 220, 150], (214, 222, 226), width=6, radius=6)
    d.line([(220, 134), (244, 112)], fill=INK, width=5)
    d.line([(220, 134), (244, 112)], fill=(198, 202, 206), width=2)
    outline_rect(d, [118, 128, 136, 140], (206, 208, 212), width=4)
    d.line([(140, 134), (206, 134)], fill=(198, 202, 206), width=4)
    return img


def icon_hearing_batteries() -> Image.Image:
    img, d = icon_canvas()
    outline_rect(d, [24, 74, 232, 190], (214, 208, 190), width=7, radius=10)
    for i in range(3):
        cx = 56 + i * 58
        outline_ellipse(d, [cx, 100, cx + 44, 144], (206, 166, 46), width=6)
        outline_ellipse(d, [cx + 12, 112, cx + 32, 132], (150, 118, 30), width=4)
    d.line([(40, 160), (216, 160)], fill=INK, width=4)
    return img


def icon_pads() -> Image.Image:
    img, d = icon_canvas()
    outline_rect(d, [52, 66, 204, 214], (216, 150, 170), width=7, radius=12)
    outline_rect(d, [70, 92, 186, 188], (240, 230, 226), width=5, radius=8)
    outline_poly(d, [(100, 158), (108, 120), (128, 108), (148, 120), (156, 158),
                     (140, 176), (116, 176)], (226, 226, 218), width=5)
    d.line([(128, 118), (128, 168)], fill=(198, 150, 160), width=5)
    d.arc([122, 178, 134, 190], 200, 340, fill=INK, width=4)
    return img


def icon_fuel() -> Image.Image:
    img, d = icon_canvas()
    outline_poly(d, [(52, 214), (52, 84), (98, 84), (108, 44), (164, 44), (174, 84),
                     (208, 84), (208, 214)], (178, 64, 44), width=8)
    outline_rect(d, [108, 34, 164, 58], (124, 46, 32), width=6, radius=6)
    d.line([(72, 116), (72, 186)], fill=(214, 120, 80), width=8)
    d.line([(118, 122), (118, 182)], fill=INK, width=6)
    d.line([(140, 122), (140, 182)], fill=INK, width=6)
    d.line([(118, 132), (140, 132)], fill=INK, width=5)
    d.line([(118, 172), (140, 172)], fill=INK, width=5)
    return img


ICON_BUILDERS = {
    "food": icon_food,
    "water": icon_water,
    "sugar_food": icon_sugar_food,
    "toilet_paper": icon_toilet_paper,
    "heart_meds": icon_heart_meds,
    "insulin": icon_insulin,
    "hearing_batteries": icon_hearing_batteries,
    "pads": icon_pads,
    "fuel": icon_fuel,
}


def build_icons() -> None:
    os.makedirs(ICONS_DIR, exist_ok=True)
    for item_id, builder in ICON_BUILDERS.items():
        img = builder()
        out = os.path.join(ICONS_DIR, f"{item_id}.png")
        img.save(out, optimize=True)
        print("zapisano", out)


def main() -> None:
    for shop_id in INTERIOR_BUILDERS:
        build_interior(shop_id)
    build_icons()


if __name__ == "__main__":
    main()
