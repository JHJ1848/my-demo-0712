"""Pack both eight-way actions, or use --import-only for a fresh checkout."""
import argparse
import hashlib
import json
import runpy
import shutil
from pathlib import Path

from PIL import Image

ROOT = Path(__file__).resolve().parents[1]
SOURCE = ROOT / "assets/source/blender/workers"
RUNTIME = Path("assets/processed/main/role_anim")
ACTORS = ("male", "female")
ACTIONS = ("chop", "mine")
W, H = 136, 128


def compare(stage):
    """Preview the projected contacts at four times map scale using the original renders."""
    frames = [Image.new("RGB", (640, 560), "#899d78") for _ in range(16)]
    for x, (action, row, asset, dx, dy) in enumerate([
        ("chop", 1, "item-002", 75, 22), ("mine", 2, "item-016", 74, 44)
    ]):
        raw = Image.open(ROOT / "assets/processed/main/decoration" / f"{asset}.png")
        ground = raw.crop((0, 0, raw.width, raw.getbbox()[3]))
        target = ground.resize((128, round(128 * ground.height / ground.width)), Image.Resampling.LANCZOS)
        for y, actor in enumerate(ACTORS):
            for col, canvas in enumerate(frames):
                u, v = 320*x, 280*y
                canvas.paste(target, (u+146+dx-64, v+228+dy-target.height), target)
                pose = Image.open(stage / action / actor / f"{row}-{col+1:02}.png")
                canvas.paste(pose, (u-30, v-8), pose)
    frames[0].save(SOURCE / "worker-chop-mine.webp", save_all=True, append_images=frames[1:],
                   duration=[62, 63]*8, loop=0, lossless=True)


def pack(stage, action):
    stage = stage / action
    columns = [Image.new("RGB", (W * 8, H * 2), "#819272") for _ in range(16)]
    strip = Image.new("RGB", (W * 8, H * 4), "#819272")
    report = {"action": action, "fps": 16, "size": [W, H], "pivot": [68, 108.07], "frames": 16,
              "yaw": [45, 90, 135, 180, 225, 270, 315, 0]}
    seen = set()
    for index, actor in enumerate(ACTORS):
        sheet = Image.new("RGBA", (W * 16, H * 8))
        margin = [W, H, W, H]
        for row in range(8):
            for col in range(16):
                source = stage / actor / f"{row}-{col+1:02}.png"
                raw = Image.open(source)
                assert raw.size == (352, 352) and raw.mode == "RGBA", source
                # Downsample premultiplied alpha, then crop the same gate for every pose.
                full = raw.convert("RGBa").resize((176, 176), Image.Resampling.LANCZOS)
                left, top, right, bottom = full.getbbox()
                gaps = [left-20, top-10, 156-right, 138-bottom]
                assert min(gaps) >= 3, (source, gaps)
                margin = list(map(min, margin, gaps))
                frame = full.crop((20, 10, 156, 138)).convert("RGBA")
                digest = hashlib.sha256(frame.tobytes()).digest()
                assert digest not in seen, source
                seen.add(digest)
                sheet.paste(frame, (col*W, row*H))
                columns[col].paste(frame, (row*W, index*H), frame)
                if row == 1:
                    strip.paste(frame, (col%8*W, (index*2+col//8)*H), frame)
        name = f"{actor}-worker-{action}-8way.png"
        sheet.save(stage / name)
        report[actor] = {"margin_ltrb": margin, "sha256": hashlib.sha256((stage / name).read_bytes()).hexdigest(),
                         "rig": json.loads((stage / f"{actor}.json").read_text(encoding="utf-8"))}
    report["unique_frames"] = len(seen)
    strip.save(stage / f"worker-{action}-poses.png")
    # Alternating millisecond durations preserve the one-second cycle exactly.
    columns[0].save(stage / f"worker-{action}-loop.webp", save_all=True, append_images=columns[1:],
                    duration=[62, 63]*8, loop=0, lossless=True)
    (stage / f"worker-{action}.json").write_text(json.dumps(report, indent=2) + "\n", encoding="utf-8")
    print(report)


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    group = parser.add_mutually_exclusive_group(required=True)
    group.add_argument("--stage", type=Path)
    group.add_argument("--import-only", action="store_true")
    parser.add_argument("--godot", type=Path)
    args = parser.parse_args()
    sheets = [f"{actor}-worker-{action}-8way.png" for action in ACTIONS for actor in ACTORS]
    if args.stage:
        # Validate both actions before replacing either runtime sheet.
        for action in ACTIONS:
            pack(args.stage, action)
        compare(args.stage)
        for action in ACTIONS:
            stage = args.stage / action
            for actor in ACTORS:
                shutil.copy(stage / f"{actor}-worker-{action}-8way.png", ROOT / RUNTIME)
                shutil.copy(stage / f"{actor}-worker-{action}.blend", SOURCE)
            for suffix in ("-poses.png", "-loop.webp", ".json"):
                shutil.copy(stage / f"worker-{action}{suffix}", SOURCE)
    else:
        importer = runpy.run_path(str(ROOT / "tools/import-foundation-mine-textures.py"))
        importer["import_textures"](args.godot or importer["DEFAULT_GODOT"], RUNTIME, sheets)
