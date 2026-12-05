#!/usr/bin/env python3
"""Generate the btop-like background for the smart display theme.

Draws the dark panels, accent rules and meter tracks that the theme's text and
graph widgets are laid on top of, so the result reads like a TUI.

    .venv/bin/python tools/make_btop_background.py
"""

from pathlib import Path

from PIL import Image, ImageDraw

OUT = Path(__file__).resolve().parent.parent / "res" / "themes" / "btop" / "background.png"

WIDTH, HEIGHT = 480, 320

# btop-ish dark palette
BG = (13, 17, 23)
PANEL = (22, 27, 34)
BORDER = (48, 54, 61)
HEADER_BG = (22, 27, 34)

MARGIN = 6
PANEL_W = 230
GAP = 8

# (x, y, width, height) of each panel
PANELS = [
    (MARGIN, 4, PANEL_W, 152),                    # CPU
    (MARGIN + PANEL_W + GAP, 4, PANEL_W, 152),    # GPU
    (MARGIN, 160, PANEL_W, 156),                  # MEM
    (MARGIN + PANEL_W + GAP, 160, PANEL_W, 156),  # TOP
]

# Accent rules under each panel label, like btop's underlined box titles.
# (x, y, width, color)
ACCENTS = [
    (12, 25, 38, (63, 185, 80)),      # CPU
    (250, 25, 38, (188, 140, 255)),   # GPU
    (12, 185, 38, (88, 166, 255)),    # MEM
    (250, 185, 38, (139, 148, 158)),  # TOP
]

# Tracks for the meters: (x, y, width, height)
TRACKS = [
    (250, 112, 218, 12),  # GPU load
    (12, 266, 224, 14),   # MEM
]

TRACK = (33, 38, 45)


def main():
    image = Image.new("RGB", (WIDTH, HEIGHT), BG)
    draw = ImageDraw.Draw(image)

    # Panels
    for x, y, w, h in PANELS:
        draw.rounded_rectangle((x, y, x + w, y + h), radius=5, fill=PANEL, outline=BORDER, width=1)

    # Accent rules under the labels
    for x, y, width, color in ACCENTS:
        draw.rectangle((x, y, x + width, y + 1), fill=color)

    # Meter tracks, so the filled part of a bar reads against something
    for x, y, width, height in TRACKS:
        draw.rounded_rectangle((x, y, x + width, y + height), radius=3, fill=TRACK)

    OUT.parent.mkdir(parents=True, exist_ok=True)
    image.save(OUT)
    print(f"Wrote {OUT} ({WIDTH}x{HEIGHT})")


if __name__ == "__main__":
    main()
