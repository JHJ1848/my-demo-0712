"""Check the published sheets, native cards and import policy. Write a four-view motion proof."""
import hashlib
import json
from pathlib import Path

from PIL import Image

ROOT = Path(__file__).resolve().parents[1]
MAIN = ROOT / "assets/processed/main/building"
MINE = ROOT / "assets/processed/mine/foundation"
TRAY = ROOT / "assets/ui/processed/build-tray"
OUT = ROOT / "artifacts/screenshots/building-activity"


def verify():
    manifest = json.loads((ROOT / "assets/processed/manifest.json").read_text(encoding="utf8"))
    records = {item["output"]: item for item in manifest["items"]}
    checked = set()

    def read(path):
        record = records[path.relative_to(ROOT).as_posix()]
        assert hashlib.sha256(path.read_bytes()).hexdigest() == record["output_sha256"], path
        options = path.with_suffix(".png.import").read_text(encoding="utf8")
        assert ("mipmaps/generate=true" in options) == record["mipmaps"] == (path.parent != TRAY), path
        image = Image.open(path).convert("RGBA")
        assert list(image.size) == record["output_size"], path
        assert min(a / b for a, b in zip(record["display_px"], image.size)) >= .5, path
        checked.add(path)
        return image

    for index in (10, 13):
        for tier in ("compact", "standard"):
            read(TRAY / f"building-{index}-{tier}.png")
    frames = [Image.new("RGBA", (1280, 592), (54, 61, 60, 255)) for _ in range(16)]
    for q, suffix in enumerate(("", "-r90", "-r180", "-r270")):
        read(MAIN / f"item-001{suffix}.png")
        ores = ("stone",) if q == 2 else ("stone", "iron", "coal")
        minerals = set()
        for kind in (*ores, "mill"):
            mill = kind == "mill"
            base = MAIN / "lumberjack" if mill else MINE / f"{kind}-mine"
            still = read(base.with_name(base.name + suffix + ".png"))
            sheet = read(base.with_name(base.name + suffix + "-working.png"))
            w, h = still.size
            assert sheet.size == (w * 8, h if mill else h * 2)
            poses = []
            for i in range(8 if mill else 16):
                x, y = i % 8 * w, i // 8 * h
                poses.append(sheet.crop((x, y, x + w, y + h)))
            assert poses[0].tobytes() == still.tobytes(), base
            assert len({p.tobytes() for p in poses}) == len(poses), base
            assert len({p.getbbox() for p in poses}) == 1, base
            if not mill:
                minerals.add(still.tobytes())
            if mill or kind == ("stone", "iron", "stone", "coal")[q]:
                for i, frame in enumerate(frames):
                    frame.alpha_composite(poses[i % len(poses)], (q * 320, 320 if mill else 0))
        assert len(minerals) == len(ores), suffix
    OUT.mkdir(parents=True, exist_ok=True)
    frames[0].save(OUT / "mechanisms.webp", save_all=True, append_images=frames[1:],
                   duration=125, loop=0, lossless=True)
    print(f"{len(checked)} textures verified, 14 loops, 192 poses")


if __name__ == "__main__":
    verify()
