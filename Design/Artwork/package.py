"""Install the Blender renders as Xcode image sets."""
import json
import sys
from pathlib import Path

from PIL import Image, ImageChops, ImageFilter


def preserve_contact_shadow(image):
    """Keep the Cycles contact shadow while fading the distant studio floor."""
    alpha = image.getchannel('A')
    ramp = Image.linear_gradient('L').resize(image.size)
    corners = ImageChops.darker(ramp, ramp.transpose(Image.Transpose.FLIP_TOP_BOTTOM))
    corners = ImageChops.darker(corners, corners.rotate(90))
    edge = corners.point(lambda a: min(255, round(255 * (a / 36)**2)))
    shadow = alpha.filter(ImageFilter.GaussianBlur(1.4))
    shadow = ImageChops.multiply(shadow.point(lambda a: round(max(0, a - 5) * .52)), edge)
    object_coverage = alpha.point(lambda a: min(255, max(0, (a - 62) * 3)))
    muted_floor = Image.new('RGBA', image.size, (29, 41, 39))
    muted_floor.putalpha(shadow)
    combined = Image.composite(image, muted_floor, object_coverage)
    border_fade = corners.point(lambda a: min(255, round(255 * a / 10)))
    combined.putalpha(ImageChops.multiply(combined.getchannel('A'), border_fade))
    return combined

renders = Path(sys.argv[1])
catalog = Path(__file__).resolve().parents[2] / "App/Assets.xcassets"
for path in sorted(renders.glob("*.png")):
    name = path.stem
    folder = catalog / f"StudyArt-{name}.imageset"
    folder.mkdir(exist_ok=True)
    catalog_file = folder / "Contents.json"
    contents = json.loads(catalog_file.read_text()) if catalog_file.exists() else {
        "images": [{"filename": "art.png", "idiom": "universal"}],
        "info": {"author": "xcode", "version": 1},
    }
    filename = contents["images"][0]["filename"]
    with Image.open(path) as render:
        image = render.convert("RGBA").resize((384, 384), Image.Resampling.LANCZOS)
    preserve_contact_shadow(image).save(folder / filename, optimize=True)
    catalog_file.write_text(json.dumps(contents, indent=2) + "\n")
