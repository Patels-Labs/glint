"""Glint's icons, from one drawing. Edit the geometry or colours here, then run:  python3 Resources/icons.py

The mark is a viewfinder around a solid glint (a four-point sparkle), drawn as one line with a slight tilt, defined
once on a 100-unit grid (glyph()). Every asset uses that same drawing; only the stroke weight changes with size:

  AppIcon.svg       1024 master: blue line on ice                  -> AppIcon.icns (64 px and up), AppIcon.png
  AppIcon-small.svg 16 and 32 px: heavier line                     -> AppIcon.icns (16, 32)
  MenuBarIcon.svg   18 pt template (black on clear; macOS tints it), loaded as SVG at runtime

Same system as Cubby's Resources/icons.py: one line, rounded caps, slight tilt, one solid accent, each app its own
colours. Needs only macOS: `sips` renders SVG and `iconutil` packs the .icns. Generated files are committed.
"""
import math, os, subprocess, tempfile

HERE = os.path.dirname(os.path.abspath(__file__))

PAPER, INK = "#E6EBFF", "#2F4BFF"
TILT = -8      # degrees, about the glyph's centre
SCALE = 7.6    # glyph units -> 1024 px: the mark fills ~70% of the icon body

# Four rounded corners of the viewfinder, each one stroke.
CORNERS = ("M22,38 V30 Q22,22 30,22 H38 M62,22 H70 Q78,22 78,30 V38 "
           "M78,62 V70 Q78,78 70,78 H62 M38,78 H30 Q22,78 22,70 V62")


def sparkle(cx=50, cy=50, R=17, r=5.4):
    pts = []
    for i in range(8):
        a = math.radians(-90 + 45 * i)
        d = R if i % 2 == 0 else r
        pts.append(f"{cx + d * math.cos(a):.2f},{cy + d * math.sin(a):.2f}")
    return "M" + " L".join(pts) + " Z"


def glyph(stroke, color):
    """The viewfinder on a 100-unit grid, centred on (50, 50): four corners and the solid glint."""
    return (f'<g transform="rotate({TILT} 50 50)" stroke="{color}" stroke-linecap="round" stroke-linejoin="round">'
            f'<path d="{CORNERS}" fill="none" stroke-width="{stroke}"/>'
            f'<path d="{sparkle()}" fill="{color}" stroke-width="{stroke * 0.6:.2f}"/></g>')


# The icon body must be exactly Apple's grid shape: an 824 x 824 rounded rect at (100, 100), radius 185.4.
# macOS applies its own continuous corners to that; any other shape (even a close superellipse) gets shown
# shrunk inside a grey tile, and a full-bleed square gets shrunk to fit.
BODY = '<rect x="100" y="100" width="824" height="824" rx="185.4" fill="{fill}"/>'


def app_icon(stroke):
    k, c = SCALE, 512 - 50 * SCALE
    return (f'<svg xmlns="http://www.w3.org/2000/svg" width="1024" height="1024" viewBox="0 0 1024 1024">'
            + BODY.format(fill=PAPER)
            + f'<g transform="translate({c:.1f},{c:.1f}) scale({k})">{glyph(stroke, INK)}</g></svg>\n')


MASTERS = {
    "AppIcon.svg": app_icon(stroke=3.8),
    "AppIcon-small.svg": app_icon(stroke=6.5),
    # Cropped to the tilted viewfinder's own bounds, so it stands as tall as other menu bar icons.
    "MenuBarIcon.svg": ('<svg xmlns="http://www.w3.org/2000/svg" width="18" height="18" viewBox="13 13 74 74">'
                        f'{glyph(stroke=8.5, color="#000")}</svg>\n'),
}


def render(svg, px, out):
    subprocess.run(["sips", "-s", "format", "png", "-z", str(px), str(px), svg, "--out", out], check=True, capture_output=True)


def main():
    for name, svg in MASTERS.items():
        with open(os.path.join(HERE, name), "w") as f:
            f.write(svg)
    big, small = os.path.join(HERE, "AppIcon.svg"), os.path.join(HERE, "AppIcon-small.svg")
    with tempfile.TemporaryDirectory() as tmp:
        iconset = os.path.join(tmp, "AppIcon.iconset")
        os.mkdir(iconset)
        for size in (16, 32, 128, 256, 512):
            for scale in (1, 2):
                px = size * scale
                name = f"icon_{size}x{size}{'@2x' if scale == 2 else ''}.png"
                render(small if px <= 32 else big, px, os.path.join(iconset, name))
        subprocess.run(["iconutil", "-c", "icns", iconset, "-o", os.path.join(HERE, "AppIcon.icns")], check=True)
    render(big, 1024, os.path.join(HERE, "AppIcon.png"))
    print("wrote", ", ".join(list(MASTERS) + ["AppIcon.icns", "AppIcon.png"]))


if __name__ == "__main__":
    main()
