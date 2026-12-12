"""Bake the six town cards and four goods, and register the model team's world renders."""
import argparse
from hashlib import sha256
import json
from pathlib import Path
import runpy

from PIL import Image

from prepare_hud_thumbnails import ROOT, TIERS, UI, WORLD, fitBuilding, resize, writeTexture


BUILDINGS = {1: "farm", 2: "kitchen", 14: "foundry", 15: "market", 16: "workshop", 17: "ranch"}
GOODS = ("meat", "wool", "leather", "crafts")
TRAY = UI / "build-tray"
MANIFEST = ROOT / "assets/processed/manifest.json"


def goods():
    source = Path("assets/source/ui/town-icons/goods.png")
    with Image.open(ROOT / source) as sheet:
        assert sheet.mode == "RGBA"
        w, h = sheet.width // 2, sheet.height // 2
        for i, key in enumerate(GOODS):
            x, y = i % 2 * w, i // 2 * h
            cell = sheet.crop((x, y, x + w, y + h))
            left, top, right, bottom = cell.getchannel("A").point(lambda a: 255 if a > 8 else 0).getbbox()
            crop = (x + left, y + top, x + right, y + bottom)
            art = sheet.crop(crop)
            for tier, suffix, size, pad, display in (("standard", "", 64, 3, 36), ("compact", "-sm", 36, 2, 18)):
                scale = (size - 2 * pad) / max(art.size)
                icon = resize(art, (round(art.width * scale), round(art.height * scale)))
                canvas = Image.new("RGBA", (size, size))
                canvas.paste(icon, ((size - icon.width) // 2, (size - icon.height) // 2))
                record = writeTexture(ROOT, UI / f"resource-icon-{key}{suffix}.png",
                                      f"ui.resource-icon.{key}.{tier}", source, crop, canvas)
                record.update(display_px=[display, display], mipmaps=tier == "compact")
                yield record


def cards():
    for index, key in BUILDINGS.items():
        source = WORLD / f"building/{key}.png"
        with Image.open(ROOT / source) as original:
            crop = original.getchannel("A").getbbox()
            for tier, size, pad, _, _ in TIERS:
                yield writeTexture(ROOT, TRAY / f"building-{index:02}-{tier}.png",
                                   f"ui.build-tray.building.{index}.{tier}", source, crop,
                                   fitBuilding(original.crop(crop), size, pad))


def views():
    # All views use the same ground pivot. Five 32 px diamonds span the 284 px base.
    display = round(320 * 160 / 284)
    for key in BUILDINGS.values():
        source = f"assets/source/blender/town-six/{key}.blend"
        assert (ROOT / source).is_file()
        for turn in ("", "-r90", "-r180", "-r270"):
            for suffix, cols, rows in (("", 1, 1), ("-working", 6, 4)):
                path = WORLD / f"building/{key}{turn}{suffix}.png"
                with Image.open(ROOT / path) as image:
                    assert image.size == (320 * cols, 320 * rows), path
                logical = f"main.building.{path.stem}"
                record = dict(id=logical, logical_id=logical, scenario="main", category="building",
                              source=source, source_path=source, output=path.as_posix(), runtime_path=path.as_posix(),
                              output_size=[320 * cols, 320 * rows], display_px=[display * cols, display * rows],
                              anchor_recommendation=[160, 202.16], filter="linear", mipmaps=True,
                              output_sha256=sha256((ROOT / path).read_bytes()).hexdigest())
                if suffix:
                    record.update(frame_size=[320, 320], columns=cols, rows=rows, frame_count=24, fps=10)
                yield record


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--ui-only", action="store_true", help="bake cards and goods while motion sheets are rendering")
    parser.add_argument("--import-textures", action="store_true")
    parser.add_argument("--godot", type=Path)
    args = parser.parse_args()
    ui = [*goods(), *cards()]
    records = ui if args.ui_only else ui + list(views())
    data = json.loads(MANIFEST.read_text(encoding="utf8"))
    # Farm and kitchen reuse existing card keys. Replace those records in place.
    updates = {r["output"]: r for r in records}
    data["items"] = [updates.pop(r.get("output"), r) for r in data["items"]]
    data["items"].extend(updates.values())
    MANIFEST.write_bytes((json.dumps(data, ensure_ascii=False, indent=2) + "\n").encode("utf8"))
    if args.import_textures:
        importer = runpy.run_path(str(ROOT / "tools/import-foundation-mine-textures.py"))
        for directory, mipmaps in ((UI, False), (UI, True), (TRAY, False)):
            names = [Path(r["output"]).name for r in ui
                     if Path(r["output"]).parent == directory and r["mipmaps"] == mipmaps]
            importer["import_textures"](args.godot or importer["DEFAULT_GODOT"], directory, names, mipmaps=mipmaps)
