#!/usr/bin/env python3
"""Checks the text contrast of every theme (WCAG, 4.5:1) and of the marks that carry meaning (3:1)."""
import pathlib
import re
import sys

ROOT = pathlib.Path(__file__).parent.parent / "Nuvia"
source = (ROOT / "Design/AppTheme.swift").read_text()
SURFACE = (0xFFFFFF, 0x191C1A)


def luminance(colour):
    parts = [(colour >> shift & 255) / 255 for shift in (16, 8, 0)]
    parts = [p / 12.92 if p <= 0.04045 else ((p + 0.055) / 1.055) ** 2.4 for p in parts]
    return 0.2126 * parts[0] + 0.7152 * parts[1] + 0.0722 * parts[2]


def contrast(a, b):
    high, low = sorted((luminance(a), luminance(b)), reverse=True)
    return (high + 0.05) / (low + 0.05)


roles = {}
for role, block in re.findall(r"var (\w+): Pair \{\n(.*?)\n    \}", source, re.S):
    roles[role] = {name: (int(light, 16), int(dark, 16)) for name, light, dark in
                   re.findall(r"\.(\w+): Pair\(light: (0x\w+), dark: (0x\w+)\)", block)}

failed = False
for theme in roles["brand"]:
    for mode, name in enumerate(("light", "dark")):
        brand = roles["brand"][theme][mode]
        checks = {"text on accent": contrast(brand, roles["onBrand"][theme][mode]),
                  "accent on page": contrast(brand, roles["page"][theme][mode]),
                  "accent on surface": contrast(brand, SURFACE[mode])}
        low = {k: round(v, 2) for k, v in checks.items() if v < 4.5}
        failed |= bool(low)
        print(f"{theme:11}{name:6}", *(f"{k} {v:.1f}" for k, v in checks.items()), "FAIL" if low else "")

# Nutrient and BMI colours are bars and dots, always next to the same information in words.
for file in sorted(ROOT.rglob("*.swift")):
    for name, light, dark in re.findall(
            r"(?:case \.|static let )(\w+)(?:: | = )Color\(light: (0x\w+), dark: (0x\w+)\)", file.read_text()):
        if name in ("surface", "track", "page"):
            continue
        values = [contrast(int(colour, 16), surface) for colour, surface in zip((light, dark), SURFACE)]
        failed |= min(values) < 3
        print(f"{name:16} light {values[0]:.1f} dark {values[1]:.1f}", "FAIL" if min(values) < 3 else "")
sys.exit(failed)
