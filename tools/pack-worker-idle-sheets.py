"""Pack the six --idle-eight render banks with the two approved diagonals."""
import argparse
import hashlib
import json
from pathlib import Path
import runpy

from PIL import Image, ImageOps

ROOT = Path(__file__).resolve().parents[1]
ANIM = Path("assets/processed/main/role_anim")
SHEETS = tuple(f"{sex}-worker-idle-8way.png" for sex in ("male", "female"))


def pack(stage):
    manifest = ROOT / "assets/processed/manifest.json"
    data = json.loads(manifest.read_text(encoding="utf-8"))
    records = data["worker_animation_frames"]
    for sex, name in zip(("male", "female"), SHEETS):
        approved = ROOT / ANIM
        if sex == "female":
            approved /= "female-worker"
        sheet = Image.new("RGBA", (576, 672))
        for row in range(8):
            for col in range(8):
                file = f"{col + 1:03}.png"
                if row in (1, 7):
                    frame = Image.open(approved / ("idle" if row == 1 else "idle-left") / file)
                    if row == 7:
                        frame = ImageOps.mirror(frame)
                else:
                    raw = Image.open(stage / sex / f"idle-{row}" / file)
                    frame = raw.convert("RGBa").resize((96, 96), Image.Resampling.LANCZOS).convert("RGBA")
                    box = (12, 6, 84, 90)
                    left, top, right, bottom = frame.getchannel("A").getbbox()
                    assert left >= 12 and top >= 6 and right <= 84 and bottom <= 90
                    frame = frame.crop(box)
                sheet.paste(frame, (72 * col, 84 * row))
        path = ANIM / name
        sheet.save(ROOT / path)
        record = dict(id=f"main.{sex}-worker.idle.8way", output=path.as_posix(),
                      display_px=[288, 336], frame_px=[72, 84], frame_display_px=[36, 42],
                      columns=8, rows=8, sha256=hashlib.sha256((ROOT / path).read_bytes()).hexdigest())
        records[:] = [r for r in records if r["id"] != record["id"]] + [record]
    manifest.write_text(json.dumps(data, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("stage", type=Path, nargs="?", help="parent of male/ and female/; omit to import existing sheets")
    args = parser.parse_args()
    if args.stage:
        pack(args.stage)
    importer = runpy.run_path(str(ROOT / "tools/import-foundation-mine-textures.py"))
    importer["import_textures"](importer["DEFAULT_GODOT"], ANIM, SHEETS)
