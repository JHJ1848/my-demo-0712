"""Pack 16 transparent Blender renders into the 5x5 mine's fixed footprint."""
import hashlib
import json
import sys
from pathlib import Path

from PIL import Image

root = Path(__file__).resolve().parents[1]
stage = Path(sys.argv[1])
images = [Image.open(stage / f"{i:02}.png").convert("RGBA") for i in range(16)]
# Use a shared alpha bound and pivot for the complete cycle.
bounds = [image.getchannel("A").getbbox() for image in images]
box = tuple(fn(b[i] for b in bounds) for i, fn in enumerate((min, min, max, max)))
width, height = box[2] - box[0], box[3] - box[1]
target = (320, round(height * 320 / width))
folder = root / "assets/processed/main/mine-hoist"
folder.mkdir(exist_ok=True)
manifest = root / "assets/processed/manifest.json"
data = json.loads(manifest.read_text(encoding="utf-8"))
data["items"] = [r for r in data["items"] if not r["id"].startswith("main.mine-hoist.")]
for i, image in enumerate(images):
    output = folder / f"{i:02}.png" if i else folder.parent / "building/item-011.png"
    frame = image.crop(box).convert("RGBa")
    while frame.width > 2 * target[0]:
        frame = frame.resize(((frame.width+1)//2, (frame.height+1)//2), Image.Resampling.LANCZOS)
    frame.resize(target, Image.Resampling.LANCZOS).convert("RGBA").save(output)
    row = dict(id=f"main.mine-hoist.{i:02}", scenario="main", category="building", semantic="underground_mine",
               source="assets/building/underground-mine/mine-hoist.blend", output=output.relative_to(root).as_posix(),
               output_size=list(target), display_px=[160, round(target[1]/2)], anchor_recommendation=[160,target[1]],
               output_sha256=hashlib.sha256(output.read_bytes()).hexdigest())
    if i == 0:
        row["id"] = "main.building.011"
        index = next(j for j,r in enumerate(data["items"]) if r["id"] == row["id"])
        data["items"][index] = row
    else:
        data["items"].append(row)
manifest.write_text(json.dumps(data, ensure_ascii=False, indent=2)+"\n", encoding="utf-8")
