"""Draws the app icon: an open progress ring around a wheat ear. Needs Pillow."""
import math
import pathlib

from PIL import Image, ImageDraw

SIZE, SCALE = 1024, 3
OUT = pathlib.Path(__file__).parent.parent / "Nuvia/Resources/Assets.xcassets/AppIcon.appiconset"


def leaf(angle, length, width, fill, side):
    """A grain: the intersection of two arcs, rotated, with its base at the canvas centre."""
    img = Image.new("RGBA", (side, side))
    c = side / 2
    pts = []
    for i in range(41):
        t = i / 40
        pts.append((c + math.sin(t * math.pi) ** 0.8 * width / 2, c - t * length))
    for i in range(41):
        t = 1 - i / 40
        pts.append((c - math.sin(t * math.pi) ** 0.8 * width / 2, c - t * length))
    ImageDraw.Draw(img).polygon(pts, fill=fill)
    return img.rotate(-angle, resample=Image.BICUBIC, center=(c, c))


def icon(name, top, bottom, track, ring, grain, mode="RGB"):
    s = SIZE * SCALE
    img = Image.new("RGB", (1, s))
    for y in range(s):
        t = y / (s - 1)
        img.putpixel((0, y), tuple(round(a + (b - a) * t) for a, b in zip(top, bottom)))
    img = img.resize((s, s)).convert("RGBA")
    d = ImageDraw.Draw(img)
    c, r, w = s / 2, s * 0.315, s * 0.078
    box = [c - r - w / 2, c - r - w / 2, c + r + w / 2, c + r + w / 2]
    d.arc(box, 0, 360, fill=track, width=round(w))
    start, end = -90, 180
    d.arc(box, start, end, fill=ring, width=round(w))
    for a in (start, end):
        x, y = c + r * math.cos(math.radians(a)), c + r * math.sin(math.radians(a))
        d.ellipse([x - w / 2, y - w / 2, x + w / 2, y + w / 2], fill=ring)

    side = round(s * 0.5)
    length, width = s * 0.125, s * 0.062
    stem_top, stem_bottom = c - s * 0.07, c + s * 0.185
    d.line([(c, stem_top), (c, stem_bottom)], fill=grain, width=round(s * 0.016))
    for i, y in enumerate((c - s * 0.055, c + s * 0.02, c + s * 0.095)):
        for sign in (-1, 1):
            part = leaf(sign * 42, length, width, grain, side)
            img.alpha_composite(part, (round(c - side / 2 + sign * s * 0.008), round(y - side / 2)))
    part = leaf(0, length * 1.05, width, grain, side)
    img.alpha_composite(part, (round(c - side / 2), round(c - s * 0.075 - side / 2)))
    img.convert("RGB").resize((SIZE, SIZE), Image.LANCZOS).convert(mode).save(OUT / name, optimize=True)


icon("icon-light.png", (34, 128, 94), (19, 84, 64), (70, 148, 119), (255, 255, 255), (255, 255, 255))
icon("icon-dark.png", (28, 33, 30), (12, 15, 13), (46, 54, 49), (88, 199, 156), (230, 240, 235))
icon("icon-tinted.png", (0, 0, 0), (0, 0, 0), (60, 60, 60), (235, 235, 235), (255, 255, 255), mode="L")
