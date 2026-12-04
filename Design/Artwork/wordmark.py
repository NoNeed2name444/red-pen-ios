"""Rasterize the original prescription-pen lettering as a tintable alpha mask."""
from pathlib import Path

from PIL import Image, ImageDraw

# Each row is a pen stroke: start, then three control points per cubic segment.
# The joins, crossbars and baseline are deliberately drawn by hand.
strokes = [
    [(39, 23), (69, 5), (45, 0), (27, 10), (6, 20), (8, 29), (26, 34),
     (59, 42), (25, 61), (10, 59), (0, 59), (4, 51), (12, 47)],
    [(33, 50), (44, 47), (51, 33), (59, 17), (57, 31), (41, 57), (51, 53),
     (58, 51), (65, 40), (72, 34), (84, 24), (87, 40), (68, 44),
     (65, 53), (74, 56), (84, 49), (94, 41), (98, 26), (106, 16),
     (101, 30), (92, 48), (95, 52), (103, 58), (124, 24), (129, 12),
     (136, -1), (145, 4), (135, 19), (126, 34), (112, 43), (110, 53),
     (116, 44), (128, 30), (133, 34), (139, 38), (120, 56), (132, 53),
     (138, 52), (140, 41), (148, 36), (155, 31), (165, 34), (160, 42),
     (155, 53), (141, 55), (141, 47), (142, 39), (157, 34), (161, 39),
     (164, 44), (173, 42), (178, 33), (174, 40), (174, 43), (181, 45),
     (192, 49), (174, 59), (169, 53), (165, 49), (178, 45), (191, 43),
     (201, 33), (215, 28), (214, 36), (211, 41), (204, 39), (208, 35),
     (200, 37), (192, 48), (198, 52), (205, 59), (221, 42), (225, 38),
     (231, 33), (244, 32), (241, 42), (237, 53), (222, 56), (222, 47),
     (221, 41), (234, 34), (240, 38), (246, 42), (251, 38), (255, 30),
     (258, 34), (249, 44), (249, 49), (258, 40), (265, 31), (267, 33),
     (267, 40), (275, 38), (280, 34), (291, 26), (298, 38), (277, 45),
     (272, 57), (286, 57), (300, 50), (307, 46), (314, 39), (320, 35)],
    [(45, 32), (51, 33), (59, 31), (65, 29)],
    [(88, 29), (97, 29), (104, 28), (112, 25)],
    [(81, 66), (137, 58), (207, 65), (281, 59), (301, 57), (317, 52), (329, 45)],
]

scale = 5
padding = 10
image = Image.new("RGBA", (350 * scale, 87 * scale))
ink = ImageDraw.Draw(image)

for index, stroke in enumerate(strokes):
    a = stroke[0]
    for segment in range(1, len(stroke), 3):
        b, c, d = stroke[segment:segment + 3]
        for step in range(241):
            t = step / 240
            u = 1 - t
            x, y = (u**3*a[k] + 3*u*u*t*b[k] + 3*u*t*t*c[k] + t**3*d[k] for k in (0, 1))
            dx, dy = (u*u*(b[k]-a[k]) + 2*u*t*(c[k]-b[k]) + t*t*(d[k]-c[k]) for k in (0, 1))
            # The broader downstrokes and narrow upstrokes come from the same nib.
            radius = (1.18 + 1.68 * max(0, dy) / max(1, abs(dx)+abs(dy))) if index < 2 else 1.27
            if segment == 1 and t < 0.26:
                radius *= 0.70 + 1.15 * t
            if segment == len(stroke)-3 and t > 0.64:
                radius *= 1 - (t-0.64) * 1.60
            ink.ellipse(((x + padding - radius) * scale, (y + padding - radius) * scale,
                         (x + padding + radius) * scale, (y + padding + radius) * scale), fill=(0, 0, 0, 255))
        a = d

x0, y0, x1, y1 = image.getbbox()
margin = scale * 2
image = image.crop((x0-margin, y0-margin, x1+margin, y1+margin))
image.thumbnail((990, 300), Image.Resampling.LANCZOS)
assets = Path(__file__).resolve().parents[2] / "App/Assets.xcassets/StudyWordmark.imageset"
image.save(assets / "prescription.png", optimize=True)
