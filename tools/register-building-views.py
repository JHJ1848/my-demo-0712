"""Refresh only the oriented world sprites and their two native HUD card pairs."""
import hashlib
import json
import math
from pathlib import Path

from PIL import Image

ROOT = Path(__file__).resolve().parents[1]
MANIFEST = ROOT / "assets/processed/manifest.json"
WORLD = Path("assets/processed/main/building")
MINE = Path("assets/processed/mine/foundation")
TRAY = Path("assets/ui/processed/build-tray")


def register(data):
    by_path = {item.get("output"): item for item in data["items"]}
    views = [
        ([WORLD / "item-001.png"], "assets/source/main/building/orientations/residence-front.png", 128),
        (WORLD.glob("item-001-r*.png"), "assets/source/main/building/orientations/residence.png", 128),
        (WORLD.glob("lumberjack*.png"), "assets/source/blender/sawmill/sawmill.blend", 168),
        (MINE.glob("*-mine*.png"), "assets/source/blender/underground-mine-demo/mine-motion.blend", 160),
        (TRAY.glob("building-10-*.png"), (MINE / "stone-mine.png").as_posix(), 0),
        (TRAY.glob("building-13-*.png"), "assets/source/blender/sawmill/sawmill.blend", 0),
    ]
    for paths, source, width in views:
        assert (ROOT / source).is_file()
        for path in sorted(paths):
            name = path.as_posix()
            scenario = "ui" if not width else "mine" if path.parent == MINE else "main"
            record = by_path.get(name)
            if record is None:
                logical = f"{scenario}.building.{path.stem}"
                record = {"id": logical, "logical_id": logical, "scenario": scenario, "category": "building"}
                data["items"].append(record)
            with Image.open(ROOT / path) as image:
                w, h = image.size
            cols = 8 if path.stem.endswith("-working") else 1
            rows = 2 if cols == 8 and path.parent == MINE else 1
            display = [width * cols, math.ceil(h * width * cols / w)] if width else [w, h]
            if "component_label" in record:
                # The original segmentation measurements describe the archived full-size front.
                extraction = {k: record.pop(k) for k in list(record) if k not in ("id", "scenario", "category", "semantic")}
                record["source_extraction"] = extraction
            record.pop("crop_box", None)
            record.update(source=source, source_path=source, output=name, runtime_path=name,
                          output_size=[w, h], display_px=display, filter="linear", mipmaps=bool(width),
                          output_sha256=hashlib.sha256((ROOT / path).read_bytes()).hexdigest())
            if width:
                record["anchor_recommendation"] = [w // cols // 2, h // rows]
            if cols > 1:
                record.update(frame_size=[w // cols, h // rows], frame_count=cols * rows, fps=8)


if __name__ == "__main__":
    import os
    os.chdir(ROOT)
    data = json.loads(MANIFEST.read_text(encoding="utf8"))
    register(data)
    MANIFEST.write_text(json.dumps(data, ensure_ascii=False, indent=2) + "\n", encoding="utf8", newline="\n")
