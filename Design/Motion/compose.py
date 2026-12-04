"""Pack the Blender renders into the app's transparent Core Animation atlases."""

import json
import math
import sys
from pathlib import Path

from PIL import Image, ImageDraw

SIZE = 192
COLUMNS = 8
root = Path(sys.argv[1])
dest = Path(__file__).resolve().parents[2] / "App/Assets.xcassets"
info = {"author": "xcode", "version": 1}


def save_atlas(name, image):
    folder = dest / f"Motion-{name}.imageset"
    folder.mkdir(exist_ok=True)
    image.save(folder / "frames.png", optimize=True)
    catalog = {
        "images": [{"filename": "frames.png", "idiom": "universal"}],
        "info": info,
    }
    (folder / "Contents.json").write_text(json.dumps(catalog, indent=2) + "\n")


def scan_plate(lines, size):
    # Blender provides the visible strokes in this frame's camera coordinates.
    scale = 3
    alpha = Image.new("L", (size * scale, size * scale))
    draw = ImageDraw.Draw(alpha)
    for line in lines:
        points = [(x * scale, y * scale) for x, y in line["points"]]
        draw.line(
            points,
            fill=round(255 * line["alpha"]),
            width=round(line["width"] * scale),
            joint="curve",
        )
    result = Image.new("RGBA", (size, size), "white")
    result.putalpha(alpha.resize(result.size, Image.Resampling.LANCZOS))
    return result


frame_counts = {
    "launch": 26, "setup": 73, "generation": 48, "results": 32,
}
for kind in sys.argv[2:] or frame_counts:
    count = frame_counts[kind]
    folder = root / kind
    sheet = Image.new("RGBA", (COLUMNS * SIZE, math.ceil(count / COLUMNS) * SIZE))
    if kind == "generation":
        projected = json.loads((folder / "scan.json").read_text())
        if len(projected) != count:
            raise ValueError("Missing per-frame scan registration")
        masks = Image.new("RGBA", sheet.size)
    for i in range(count):
        with Image.open(folder / f"{i:02}.png") as src:
            image = src.convert("RGBA")
        if image.size != (256, 256):
            raise ValueError(f"Unexpected render size for {kind} frame {i}")
        origin = (i % COLUMNS * SIZE, i // COLUMNS * SIZE)
        # Filter cels independently. The edge of one tile never bleeds into its neighbour.
        sheet.paste(image.resize((SIZE, SIZE), Image.Resampling.LANCZOS), origin)
        if kind == "generation":
            plate = scan_plate(projected[i], image.width)
            masks.paste(plate.resize((SIZE, SIZE), Image.Resampling.LANCZOS), origin)
    save_atlas(kind, sheet)
    if kind == "generation":
        save_atlas("generation-ink", masks)
    if kind == "launch":
        poster_dir = dest / "LaunchDesk.imageset"
        poster_dir.mkdir(exist_ok=True)
        images = []
        with Image.open(folder / "00.png") as poster:
            for scale in (1, 2, 3):
                filename = f"desk-{scale}x.png"
                poster.resize(
                    (176 * scale, 176 * scale), Image.Resampling.LANCZOS
                ).save(poster_dir / filename)
                images.append(
                    {"filename": filename, "idiom": "universal", "scale": f"{scale}x"}
                )
        (poster_dir / "Contents.json").write_text(
            json.dumps({"images": images, "info": info}, indent=2) + "\n"
        )
