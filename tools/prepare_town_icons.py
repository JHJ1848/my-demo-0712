"""Bake semantic town icons, update their manifest records and optionally import only these PNGs."""
import argparse
import json
import runpy
from pathlib import Path

from PIL import Image

from prepare_hud_thumbnails import ROOT, UI, writeTexture
from prescale_images import compute_prescale_steps


# Each cell specifies its semantic key, optional axle in original sheet pixels and native sizes.
SHEETS = {
    "actions-and-worksites": ((3, 2), {
        (0, 0): ("upgrade", None, {"hud": 24}),
        (1, 0): ("move", None, {"hud": 24}),
        (2, 0): ("delete", None, {"hud": 24}),
        (0, 1): ("recruit", None, {"hud": 24, "world": 48}),
        (1, 1): ("operating", (767, 767), {"world": 54}),
        (2, 1): ("stopped", None, {"world": 54}),
    }),
}
OUTPUT = UI / "town-icons"


def bake():
    records = []
    for sheet, ((cols, rows), entries) in SHEETS.items():
        source = Path(f"assets/source/ui/town-icons/{sheet}.png")
        with Image.open(ROOT / source) as image:
            if image.mode != "RGBA":
                raise ValueError(f"{source} needs an alpha channel")
            for (col, row), (key, pivot, variants) in entries.items():
                x, y = col * image.width // cols, row * image.height // rows
                cell = image.crop((x, y, (col + 1) * image.width // cols, (row + 1) * image.height // rows))
                alpha = cell.getchannel("A")
                box = alpha.point(lambda a: 255 if a > 8 else 0).getbbox()
                if not box or alpha.getextrema()[0] != 0:
                    raise ValueError(f"{sheet}/{key} needs a transparent margin and visible artwork")
                left, top, right, bottom = box
                bounds = (left + x, top + y, right + x, bottom + y)
                cx, cy = pivot or ((bounds[0] + bounds[2]) // 2, (bounds[1] + bounds[3]) // 2)
                # Symmetric source canvas places the mechanical axle at the exact texture center.
                radius = max(cx - bounds[0], cy - bounds[1], bounds[2] - cx, bounds[3] - cy)
                canvas = Image.new("RGBA", (2 * radius, 2 * radius))
                canvas.paste(cell.crop(box), (bounds[0] - cx + radius, bounds[1] - cy + radius))
                for layer, size in variants.items():
                    sprite = canvas.convert("RGBa")
                    for step in compute_prescale_steps(sprite.size, (size - 2, size - 2)):
                        sprite = sprite.resize(step, Image.Resampling.LANCZOS)
                    output = Image.new("RGBA", (size, size))
                    output.paste(sprite.convert("RGBA"), (1, 1))
                    record = writeTexture(ROOT, OUTPUT / f"{key}-{layer}.png", f"ui.town-icon.{key}.{layer}",
                                          source, bounds, output)
                    record.update(pivot_source_px=[cx, cy], mipmaps=layer == "world",
                                  filter="linear_mipmap" if layer == "world" else "linear")
                    records.append(record)
    return records


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--import-textures", action="store_true", help="run a scoped headless Godot import")
    parser.add_argument("--godot", type=Path, help="Godot console executable")
    args = parser.parse_args()
    records = bake()
    manifest = ROOT / "assets/processed/manifest.json"
    data = json.loads(manifest.read_text(encoding="utf-8"))
    ids = {entry["id"] for entry in records}
    data["items"] = [entry for entry in data["items"] if entry.get("id") not in ids] + records
    manifest.write_bytes((json.dumps(data, ensure_ascii=False, indent=2) + "\n").encode("utf-8"))
    if args.import_textures:
        importer = runpy.run_path(str(ROOT / "tools/import-foundation-mine-textures.py"))
        for world in (False, True):
            names = [Path(entry["output"]).name for entry in records if entry["mipmaps"] == world]
            importer["import_textures"](args.godot or importer["DEFAULT_GODOT"], OUTPUT, names, mipmaps=world)
