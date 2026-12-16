"""Рисует иконку NERD AI без внешних ассетов.

Запуск: python scripts/make_icon.py
"""

from __future__ import annotations

import math
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw, ImageFilter


S = 2048  # рисуем в 2x и уменьшаем
OUT = Path(__file__).resolve().parent.parent / "NERDAI" / "Resources" / "Assets.xcassets" / "AppIcon.appiconset" / "AppIcon-1024.png"


def gradient(size: tuple[int, int], stops: list[tuple[float, tuple[int, int, int]]], angle: float = 135.0) -> Image.Image:
    w, h = size
    ys, xs = np.mgrid[0:h, 0:w].astype(np.float32)
    rad = math.radians(angle)
    dx, dy = math.cos(rad), math.sin(rad)
    t = (xs / max(1, w - 1)) * dx + (ys / max(1, h - 1)) * dy
    t = t - t.min()
    t = t / max(1e-6, t.max())

    stops = sorted(stops, key=lambda s: s[0])
    out = np.zeros((h, w, 3), dtype=np.float32)
    for i in range(len(stops) - 1):
        t0, c0 = stops[i]
        t1, c1 = stops[i + 1]
        mask = (t >= t0) & (t <= t1)
        k = np.clip((t - t0) / max(1e-6, t1 - t0), 0, 1)
        for ch in range(3):
            out[..., ch] = np.where(mask, c0[ch] + (c1[ch] - c0[ch]) * k, out[..., ch])
    # края
    for ch in range(3):
        out[..., ch] = np.where(t < stops[0][0], stops[0][1][ch], out[..., ch])
        out[..., ch] = np.where(t > stops[-1][0], stops[-1][1][ch], out[..., ch])
    return Image.fromarray(np.clip(out, 0, 255).astype(np.uint8), "RGB")


def rounded_mask(size: tuple[int, int], radius: int) -> Image.Image:
    mask = Image.new("L", size, 0)
    d = ImageDraw.Draw(mask)
    d.rounded_rectangle((0, 0, size[0] - 1, size[1] - 1), radius=radius, fill=255)
    return mask


def paste_gradient(canvas: Image.Image, box: tuple[int, int, int, int], radius: int,
                   stops: list[tuple[float, tuple[int, int, int]]], angle: float = 135.0) -> None:
    x0, y0, x1, y1 = box
    w, h = x1 - x0, y1 - y0
    layer = gradient((w, h), stops, angle).convert("RGBA")
    layer.putalpha(rounded_mask((w, h), radius))
    canvas.alpha_composite(layer, (x0, y0))


def ellipse_gradient(canvas: Image.Image, box: tuple[int, int, int, int],
                     stops: list[tuple[float, tuple[int, int, int]]], angle: float = 135.0) -> None:
    x0, y0, x1, y1 = box
    w, h = x1 - x0, y1 - y0
    layer = gradient((w, h), stops, angle).convert("RGBA")
    mask = Image.new("L", (w, h), 0)
    ImageDraw.Draw(mask).ellipse((0, 0, w - 1, h - 1), fill=255)
    layer.putalpha(mask)
    canvas.alpha_composite(layer, (x0, y0))


def soft_shadow(canvas: Image.Image, box: tuple[int, int, int, int], radius: int,
                blur: int, alpha: int = 180, offset: tuple[int, int] = (0, 0)) -> None:
    x0, y0, x1, y1 = box
    w, h = x1 - x0, y1 - y0
    mask = Image.new("L", canvas.size, 0)
    d = ImageDraw.Draw(mask)
    d.rounded_rectangle((x0 + offset[0], y0 + offset[1], x1 + offset[0] - 1, y1 + offset[1] - 1),
                        radius=radius, fill=alpha)
    mask = mask.filter(ImageFilter.GaussianBlur(blur))
    shadow = Image.new("RGBA", canvas.size, (0, 0, 0, 0))
    shadow.putalpha(mask)
    canvas.alpha_composite(shadow)


def glow(canvas: Image.Image, center: tuple[int, int], radius: int, color: tuple[int, int, int], alpha: int) -> None:
    layer = Image.new("RGBA", canvas.size, (0, 0, 0, 0))
    d = ImageDraw.Draw(layer)
    d.ellipse((center[0] - radius, center[1] - radius, center[0] + radius, center[1] + radius),
              fill=(*color, alpha))
    layer = layer.filter(ImageFilter.GaussianBlur(radius // 2))
    canvas.alpha_composite(layer)


def build() -> Image.Image:
    img = Image.new("RGBA", (S, S), (5, 7, 6, 255))

    # Мягкая подсветка фона
    glow(img, (S // 2, int(S * 0.54)), int(S * 0.42), (98, 150, 124), 38)
    glow(img, (int(S * 0.74), int(S * 0.25)), int(S * 0.28), (199, 243, 107), 22)
    # Виньетка
    vig = gradient((S, S), [(0.0, (3, 4, 4)), (0.55, (5, 7, 6)), (1.0, (2, 3, 3))], 90).convert("RGBA")
    vig.putalpha(90)
    img.alpha_composite(vig)

    cx, cy = S // 2, int(S * 0.53)
    # Тень под роботом
    soft_shadow(img, (cx - int(S * 0.32), cy + int(S * 0.23), cx + int(S * 0.32), cy + int(S * 0.30)),
                radius=int(S * 0.035), blur=int(S * 0.035), alpha=190)

    # Уши
    for side, angle in ((-1, 135), (1, 45)):
        ex = cx + side * int(S * 0.272)
        ear_w, ear_h = int(S * 0.072), int(S * 0.155)
        box = (ex - ear_w // 2, cy - ear_h // 2 + int(S * 0.008), ex + ear_w // 2, cy + ear_h // 2 + int(S * 0.008))
        soft_shadow(img, box, radius=ear_w // 2, blur=int(S * 0.022), alpha=170, offset=(0, int(S * 0.012)))
        ellipse_gradient(img, box, [(0.0, (176, 203, 191)), (0.42, (120, 149, 137)), (1.0, (58, 80, 69))], angle)
        # блик
        gl = Image.new("RGBA", img.size, (0, 0, 0, 0))
        gd = ImageDraw.Draw(gl)
        gd.ellipse((box[0] + ear_w * 0.2, box[1] + ear_h * 0.12, box[0] + ear_w * 0.55, box[1] + ear_h * 0.45),
                   fill=(235, 248, 240, 80))
        gl = gl.filter(ImageFilter.GaussianBlur(int(S * 0.012)))
        img.alpha_composite(gl)

    # Корпус
    head_w, head_h = int(S * 0.47), int(S * 0.39)
    hx0, hy0 = cx - head_w // 2, cy - head_h // 2
    hx1, hy1 = cx + head_w // 2, cy + head_h // 2
    soft_shadow(img, (hx0, hy0, hx1, hy1), radius=int(S * 0.12), blur=int(S * 0.05),
                alpha=200, offset=(0, int(S * 0.032)))
    paste_gradient(img, (hx0, hy0 + int(S * 0.012), hx1, hy1 + int(S * 0.012)), int(S * 0.115),
                   [(0.0, (56, 71, 65)), (1.0, (24, 33, 29))], 90)
    paste_gradient(img, (hx0, hy0, hx1, hy1), int(S * 0.115),
                   [(0.0, (197, 218, 208)), (0.35, (157, 184, 171)), (0.75, (100, 128, 115)), (1.0, (63, 84, 73))], 135)

    # Объёмный блик по верхней кромке корпуса
    hi = Image.new("RGBA", img.size, (0, 0, 0, 0))
    hd = ImageDraw.Draw(hi)
    hd.arc((hx0 + int(S * 0.025), hy0 + int(S * 0.012), hx1 - int(S * 0.025), hy0 + int(S * 0.14)),
           start=196, end=344, fill=(250, 255, 252, 150), width=int(S * 0.008))
    hi = hi.filter(ImageFilter.GaussianBlur(int(S * 0.007)))
    img.alpha_composite(hi)

    # Экран
    scr_w, scr_h = int(S * 0.36), int(S * 0.25)
    sx0, sy0 = cx - scr_w // 2, cy - scr_h // 2 - int(S * 0.003)
    sx1, sy1 = cx + scr_w // 2, cy + scr_h // 2 - int(S * 0.003)
    soft_shadow(img, (sx0, sy0, sx1, sy1), radius=int(S * 0.075), blur=int(S * 0.018), alpha=120)
    paste_gradient(img, (sx0, sy0, sx1, sy1), int(S * 0.082),
                   [(0.0, (67, 72, 69)), (0.35, (35, 38, 37)), (0.72, (16, 18, 17)), (1.0, (7, 8, 8))], 90)
    # Тёмная окантовка/глубина экрана
    border = Image.new("RGBA", img.size, (0, 0, 0, 0))
    bd = ImageDraw.Draw(border)
    bd.rounded_rectangle((sx0, sy0, sx1, sy1), radius=int(S * 0.082), outline=(0, 0, 0, 130),
                         width=int(S * 0.018))
    border = border.filter(ImageFilter.GaussianBlur(int(S * 0.012)))
    img.alpha_composite(border)
    # Верхний глянец экрана
    gloss = Image.new("RGBA", img.size, (0, 0, 0, 0))
    gd = ImageDraw.Draw(gloss)
    gd.rounded_rectangle((sx0 + int(S * 0.015), sy0 + int(S * 0.008), sx1 - int(S * 0.015), sy0 + int(S * 0.09)),
                         radius=int(S * 0.06), fill=(255, 255, 255, 26))
    gloss = gloss.filter(ImageFilter.GaussianBlur(int(S * 0.018)))
    img.alpha_composite(gloss)

    # Глаза
    eye_w, eye_h = int(S * 0.045), int(S * 0.083)
    gap = int(S * 0.083)
    for side in (-1, 1):
        ecx = cx + side * gap // 2
        ecy = cy - int(S * 0.005)
        box = (ecx - eye_w // 2, ecy - eye_h // 2, ecx + eye_w // 2, ecy + eye_h // 2)
        glow(img, (ecx, ecy), int(S * 0.052), (230, 255, 235), 45)
        layer = Image.new("RGBA", img.size, (0, 0, 0, 0))
        d = ImageDraw.Draw(layer)
        d.rounded_rectangle(box, radius=eye_w // 2, fill=(250, 253, 250, 255))
        # лёгкий градиент внутри глаза
        overlay = gradient((eye_w, eye_h), [(0.0, (255, 255, 255)), (0.6, (241, 247, 241)), (1.0, (206, 222, 210))], 90).convert("RGBA")
        overlay.putalpha(rounded_mask((eye_w, eye_h), eye_w // 2))
        layer.alpha_composite(overlay, (box[0], box[1]))
        img.alpha_composite(layer)

    # Искорка-акцент в углу (фирменный лайм)
    sp = Image.new("RGBA", img.size, (0, 0, 0, 0))
    sd = ImageDraw.Draw(sp)
    r = int(S * 0.018)
    sx, sy = int(S * 0.80), int(S * 0.18)
    sd.ellipse((sx - r, sy - r, sx + r, sy + r), fill=(200, 245, 107, 235))
    sp = sp.filter(ImageFilter.GaussianBlur(int(S * 0.004)))
    img.alpha_composite(sp)

    return img.resize((1024, 1024), Image.LANCZOS).convert("RGB")


if __name__ == "__main__":
    OUT.parent.mkdir(parents=True, exist_ok=True)
    icon = build()
    icon.save(OUT, "PNG", optimize=True)
    print(f"Saved {OUT} ({icon.size[0]}x{icon.size[1]})")
