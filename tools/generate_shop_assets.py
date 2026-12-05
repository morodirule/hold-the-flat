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

from PIL import Image, ImageChops, ImageDraw, ImageFilter, ImageFont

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


def draw_reference_shop(draw, img, w: int, h: int, palette, shop_id: str) -> Image.Image:
    """Wspólny układ wnętrza: szyld, półki po lewej i lada po prawej."""
    # Matowa, lekko nierówna ściana i ciemniejsza wnęka przy kasie.
    for y in range(h):
        t = y / h
        shade = 0.92 + 0.12 * t
        color = scale_palette(palette["wall"], shade)
        draw.line([(0, y), (w, y)], fill=color)
    split = int(w * 0.70)
    draw.rectangle([split, 0, w, h], fill=palette["wall_dark"])
    for x in (int(w * 0.70), int(w * 0.76), int(w * 0.98)):
        draw.line([(x, 0), (x, int(h * 0.62))],
                  fill=scale_palette(palette["wall"], 0.70), width=max(5, w // 320))

    # Szyld nad główną półką — wielkie, proste litery jak w przykładzie.
    sign = [int(w * 0.08), int(h * 0.055), int(w * 0.68), int(h * 0.265)]
    draw.rounded_rectangle(sign, radius=18, fill=scale_palette(palette["wall"], 1.10),
                           outline=INK, width=max(8, w // 220))
    draw.rounded_rectangle([sign[0] + 10, sign[1] + 10, sign[2] - 10, sign[3] - 10],
                           radius=12, outline=scale_palette(palette["wall_dark"], 0.9),
                           width=max(3, w // 480))
    labels = {"sklep": "SKLEP", "apteka": "APTEKA", "stonka": "STONKA", "galeria": "GALERIA"}
    label = labels[shop_id]
    font_path = os.path.join(ROOT, "assets", "fonts", "Video.otf")
    try:
        font = ImageFont.truetype(font_path, int(h * 0.145))
    except OSError:
        font = ImageFont.load_default()
    bbox = draw.textbbox((0, 0), label, font=font, stroke_width=3)
    text_w, text_h = bbox[2] - bbox[0], bbox[3] - bbox[1]
    text_x = sign[0] + (sign[2] - sign[0] - text_w) // 2
    text_y = sign[1] + (sign[3] - sign[1] - text_h) // 2 - bbox[1]
    draw.text((text_x + 5, text_y + 6), label, font=font, fill=palette["wall_dark"],
              stroke_width=5, stroke_fill=INK)
    draw.text((text_x, text_y), label, font=font, fill=scale_palette(palette["accent"], 0.85),
              stroke_width=3, stroke_fill=INK)

    # Regał na pierwszym planie, z grubymi deskami i metalowymi wspornikami.
    left, right = int(w * 0.10), int(w * 0.66)
    top, shelf_y1, shelf_y2 = int(h * 0.30), int(h * 0.625), int(h * 0.91)
    draw.rectangle([left, top, right, int(h * 0.93)],
                   fill=scale_palette(palette["wall"], 0.82),
                   outline=INK, width=max(8, w // 240))
    # Delikatne pęknięcia / zabrudzenia na ścianie.
    draw.line([(right - 180, top + 8), (right - 150, top + 45),
               (right - 168, top + 82), (right - 120, top + 112)],
              fill=scale_palette(palette["wall_dark"], 0.8), width=5)
    draw.arc([right - 280, top - 8, right + 5, top + 175], 195, 335,
             fill=INK, width=4)
    for dx in (0, 16, 34, 55):
        draw.arc([right - 205 + dx, top + 4, right + dx, top + 150],
                 205, 330, fill=INK, width=3)

    rng = random.Random({"sklep": 11, "apteka": 17, "stonka": 23, "galeria": 29}[shop_id])
    accent = palette["accent"]
    product_colors = [
        scale_palette(accent, 0.72), scale_palette(accent, 0.94),
        (194, 184, 155), (112, 137, 130), scale_palette(palette["shelf"], 1.2),
    ]
    for row, shelf_y in enumerate((shelf_y1, shelf_y2)):
        x = left + 24
        while x < right - 28:
            pw = rng.randint(48, 94)
            ph = rng.randint(70, 145) if row == 0 else rng.randint(82, 156)
            base = product_colors[rng.randrange(len(product_colors))]
            bottom = shelf_y - 10
            kind = rng.random()
            if kind < 0.48:
                # Pudełko / opakowanie
                draw.rectangle([x, bottom - ph, x + pw, bottom], fill=base,
                               outline=INK, width=5)
                draw.line([(x + 9, bottom - ph + 20), (x + pw - 9, bottom - ph + 20)],
                          fill=INK, width=4)
                draw.line([(x + 10, bottom - 25), (x + pw - 10, bottom - 25)],
                          fill=scale_palette(base, 0.68), width=4)
            elif kind < 0.82:
                # Butelka
                neck = max(16, pw // 3)
                draw.rounded_rectangle([x + 5, bottom - ph + 24, x + pw - 5, bottom],
                                       radius=12, fill=base, outline=INK, width=5)
                draw.rectangle([x + (pw - neck) // 2, bottom - ph, x + (pw + neck) // 2,
                                bottom - ph + 34], fill=base, outline=INK, width=5)
                draw.rectangle([x + (pw - neck) // 2 - 3, bottom - ph - 8,
                                x + (pw + neck) // 2 + 3, bottom - ph + 8],
                               fill=palette["shelf"], outline=INK, width=4)
            else:
                # Worek / nieregularny towar
                draw.ellipse([x, bottom - ph, x + pw, bottom], fill=base,
                             outline=INK, width=5)
                draw.line([(x + pw // 2, bottom - ph + 14),
                           (x + pw // 2 + 8, bottom - ph + 48)], fill=INK, width=4)
            x += pw + rng.randint(22, 42)

        # Deska półki, podwójny kontur i widoczne wsporniki.
        board_h = max(26, h // 34)
        draw.rectangle([left - 10, shelf_y - board_h // 2, right + 10, shelf_y + board_h // 2],
                       fill=palette["shelf"], outline=INK, width=7)
        draw.line([(left, shelf_y - 5), (right, shelf_y - 5)],
                  fill=scale_palette(palette["shelf"], 1.18), width=5)
        for support_x in (left + 20, right - 28):
            draw.line([(support_x, shelf_y + board_h // 2),
                       (support_x, min(h - 12, shelf_y + int(h * 0.15)))],
                      fill=scale_palette(palette["wall_dark"], 0.82), width=13)

    # Dodatkowy regał w tle po prawej, tak jak w referencji.
    back_left, back_right = int(w * 0.80), int(w * 0.99)
    for y in (int(h * 0.20), int(h * 0.36), int(h * 0.52)):
        draw.rectangle([back_left, y, back_right, y + 15],
                       fill=palette["shelf"], outline=INK, width=5)
    draw.line([(back_left, int(h * 0.10)), (back_left, int(h * 0.58))],
              fill=INK, width=10)

    # Lada ukośnie wchodząca z prawej strony; front jasny, mocno obrysowany.
    counter_y = int(h * 0.69)
    draw.polygon([(int(w * 0.66), counter_y), (w, int(h * 0.61)),
                  (w, h), (int(w * 0.64), h)],
                 fill=scale_palette(palette["wall"], 1.22), outline=INK)
    draw.line([(int(w * 0.66), counter_y), (w, int(h * 0.61))],
              fill=INK, width=12)
    draw.polygon([(int(w * 0.66), counter_y - 22), (w, int(h * 0.61) - 22),
                  (w, int(h * 0.64)), (int(w * 0.66), counter_y + 4)],
                 fill=palette["shelf"], outline=INK)

    # Prosty terminal płatniczy na blacie.
    tx, ty = int(w * 0.80), int(h * 0.60)
    draw.polygon([(tx, ty + 48), (tx + 125, ty + 18), (tx + 155, ty + 92),
                  (tx + 22, ty + 126)], fill=palette["wall_dark"], outline=INK)
    draw.rectangle([tx + 36, ty + 42, tx + 112, ty + 65],
                   fill=scale_palette(palette["wall"], 0.7), outline=INK, width=4)
    for i in range(3):
        for j in range(3):
            cx, cy = tx + 48 + j * 20, ty + 78 + i * 14
            draw.ellipse([cx, cy, cx + 7, cy + 7], fill=INK)

    # Sklepowa sygnatura, bez zmieniania wspólnej kompozycji.
    if shop_id == "apteka":
        cx, cy, arm = int(w * 0.89), int(h * 0.12), int(h * 0.035)
        draw.rectangle([cx - arm // 3, cy - arm, cx + arm // 3, cy + arm],
                       fill=(120, 196, 150), outline=INK, width=5)
        draw.rectangle([cx - arm, cy - arm // 3, cx + arm, cy + arm // 3],
                       fill=(120, 196, 150), outline=INK, width=5)
    elif shop_id == "stonka":
        # Mała wisząca żarówka i ślady zaniedbania.
        draw.line([(int(w * 0.75), 0), (int(w * 0.75), int(h * 0.12))], fill=INK, width=5)
        draw.ellipse([int(w * 0.75) - 22, int(h * 0.11),
                      int(w * 0.75) + 22, int(h * 0.15)],
                     fill=(229, 205, 153), outline=INK, width=5)
    return img


def draw_sklep(draw, img, w: int, h: int, palette) -> Image.Image:
    return draw_reference_shop(draw, img, w, h, palette, "sklep")


def draw_apteka(draw, img, w: int, h: int, palette) -> Image.Image:
    return draw_reference_shop(draw, img, w, h, palette, "apteka")


def draw_stonka(draw, img, w: int, h: int, palette) -> Image.Image:
    return draw_reference_shop(draw, img, w, h, palette, "stonka")


def draw_galeria(draw, img, w: int, h: int, palette) -> Image.Image:
    return draw_reference_shop(draw, img, w, h, palette, "galeria")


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
    img = vignette(img, strength=0.45)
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
