"""Lay out pointer frames for the shared SwiftUI motion atlas player."""
import json
import sys
from pathlib import Path

from PIL import Image

renders = Path(sys.argv[1])
catalog = Path(__file__).resolve().parents[2] / "App/Assets.xcassets"
folder = catalog / "Motion-guideArrow.imageset"
folder.mkdir(exist_ok=True)
side = 144
atlas = Image.new("RGBA", (side * 8, side * 4))
for frame in range(32):
    with Image.open(renders / f"{frame:02}.png") as image:
        atlas.paste(image.convert("RGBA"), (side * (frame % 8), side * (frame // 8)))
atlas.save(folder / "frames.png", optimize=True)
contents = {
    "images": [{"filename": "frames.png", "idiom": "universal"}],
    "info": {"author": "xcode", "version": 1},
}
(folder / "Contents.json").write_text(json.dumps(contents, indent=2) + "\n")
