"""Build replaceable 2x HUD layers from the two transparent town-skin sheets."""
import argparse
import json
from pathlib import Path
import runpy

from PIL import Image, ImageDraw, ImageFilter, ImageOps

from prepare_hud_thumbnails import ROOT, UI, resize, writeTexture


OUT = UI / "town-skin"
# Sheet window, logical size and nine-slice border in logical pixels. Zero means a whole ornament.
SURFACES = {
    "board": ((0, 0, 627, 627), (192, 192), 14),
    "paper": ((627, 0, 1254, 627), (192, 192), 10),
    "dark-wood": ((0, 627, 627, 1254), (144, 144), 7),
    "warm-paper": ((627, 627, 1254, 1254), (128, 128), 9),
}
FITTINGS = {
    "wood": ((0, 0, 425, 400), (92, 36), 8),
    "blue": ((425, 0, 830, 400), (92, 36), 8),
    "gold": ((830, 0, 1254, 400), (92, 36), 8),
    "corner": ((0, 400, 418, 820), (24, 24), 0),
    "rivet": ((418, 400, 836, 820), (7, 7), 0),
    "crest": ((836, 400, 1254, 820), (28, 23), 0),
    "divider": ((0, 820, 425, 1254), (128, 19), 0),
    "red": ((425, 820, 837, 1254), (92, 36), 8),
    "slot": ((837, 820, 1254, 1254), (32, 30), 4),
}


def remove_studs(image):
    # Independent fasteners must not stretch with a tall button or sit under its text.
    w, h = image.size
    for x, dx in ((round(w * 0.083), 48), (round(w * 0.917), -48)):
        mask = Image.new("L", image.size)
        ImageDraw.Draw(mask).ellipse((x - 16, h // 2 - 17, x + 16, h // 2 + 17), fill=255)
        image.paste(image.crop((dx, 0, w + dx, h)), (0, 0), mask.filter(ImageFilter.GaussianBlur(1.5)))


def match_edges(image, margin):
    # Blend only the join of repeating center strips. Keep all outer bevels intact.
    for axis in (0, 1):
        if axis:
            image = image.transpose(Image.Transpose.TRANSPOSE)
        for i in range(12):
            x, y = margin + i, image.width - margin - 1 - i
            a = image.crop((x, 0, x + 1, image.height))
            b = image.crop((y, 0, y + 1, image.height))
            weight = 0.5 * (1 - i / 12) ** 2
            image.paste(Image.blend(a, b, weight), (x, 0))
            image.paste(Image.blend(b, a, weight), (y, 0))
        if axis:
            image = image.transpose(Image.Transpose.TRANSPOSE)
    return image


def bake():
    for sheet, definitions in (("surfaces", SURFACES), ("fittings", FITTINGS)):
        source = Path(f"assets/source/ui/town-skin/{sheet}.png")
        with Image.open(ROOT / source) as original:
            for key, (window, size, border) in definitions.items():
                cell = original.crop(window)
                box = cell.getchannel("A").point(lambda a: 255 if a > 40 else 0).getbbox()
                crop = tuple(v + window[i % 2] for i, v in enumerate(box))
                image = cell.crop(box)
                if key in ("wood", "blue", "gold", "red"):
                    remove_studs(image)
                image = resize(image, (size[0] * 2, size[1] * 2))
                if border:
                    image = match_edges(image, border * 2)
                layers = {key: image}
                if key == "corner":
                    layers.update({"corner-tr": ImageOps.mirror(image), "corner-bl": ImageOps.flip(image),
                                   "corner-br": image.rotate(180)})
                for name, layer in layers.items():
                    record = writeTexture(ROOT, OUT / f"{name}.png", f"ui.town-skin.{name}", source, crop, layer)
                    record.update(display_px=list(size), slice_px=border * 2, mipmaps=True, filter="linear_mipmap")
                    yield record


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--import-textures", action="store_true")
    parser.add_argument("--godot", type=Path)
    args = parser.parse_args()
    records = list(bake())
    manifest = ROOT / "assets/processed/manifest.json"
    data = json.loads(manifest.read_text(encoding="utf8"))
    ids = {r["id"] for r in records}
    data["items"] = [r for r in data["items"] if r.get("id") not in ids] + records
    manifest.write_bytes((json.dumps(data, ensure_ascii=False, indent=2) + "\n").encode("utf8"))
    if args.import_textures:
        importer = runpy.run_path(str(ROOT / "tools/import-foundation-mine-textures.py"))
        importer["import_textures"](args.godot or importer["DEFAULT_GODOT"], OUT,
                                    [Path(r["output"]).name for r in records], mipmaps=True)
