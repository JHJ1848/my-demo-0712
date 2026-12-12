"""Stage 8 construction sheets outside the project. After isolated import, repeat with --publish."""

import argparse
from hashlib import md5, sha256
import json
from pathlib import Path
from shutil import copyfile

from PIL import Image

from audit_image_scale import audit_single_image, load_manifest_display_map


ROOT = Path(__file__).resolve().parents[1]
SOURCE = Path("assets/source/forma/construction/frames")
WORLD = Path("assets/processed/main/building")
MANIFEST = Path("assets/processed/manifest.json")
STEMS = [name + suffix for name in ("item-001", "lumberjack")
         for suffix in ("", "-r90", "-r180", "-r270")]
SIDE = 5
COUNT = SIDE * SIDE


def digest(path):
    return sha256(path.read_bytes()).hexdigest()


def framePath(stem, index):
    return SOURCE / stem / f"{index:02}.png"


def readFrame(path, size):
    with Image.open(path) as image:
        if image.mode != "RGBA" or image.size != size:
            raise ValueError(f"{path}: expected RGBA {size}, got {image.mode} {image.size}")
        alpha = image.getchannel("A")
        if alpha.getextrema() != (0, 255):
            raise ValueError(f"{path}: empty or missing opacity range")
        x, y, right, bottom = alpha.getbbox()
        # Both cell dimensions divide by four. Keep a transparent texel at mip level two.
        margin = min(x, y, size[0] - right, size[1] - bottom)
        if margin < 4:
            raise ValueError(f"{path}: only {margin}px transparent border")
        return image.copy(), margin


def pack(stem, stage, publish):
    house = stem.startswith("item-001")
    size = (320, 320) if house else (320, 272)
    display = [180, 180] if house else [168, 143]
    still = WORLD / (stem + ".png")
    reference, _ = readFrame(ROOT / still, size)
    sheet = Image.new("RGBA", (size[0] * SIDE, size[1] * SIDE))
    margins = []
    previous = None
    for index in range(COUNT):
        source = framePath(stem, index)
        tile, margin = readFrame(ROOT / source, size)
        margins.append(margin)
        visible = tile.convert("RGBa").tobytes()
        if visible == previous:
            raise ValueError(f"{source}: repeated visible step")
        previous = visible
        if index == 0 and tile.tobytes() == reference.tobytes():
            raise ValueError(f"{source}: empty site already shows the finished building")
        if index == COUNT - 1 and tile.tobytes() != reference.tobytes():
            raise ValueError(f"{source}: final pixels differ from {still}")
        # Never trim, resample or apply the alpha channel as a second mask.
        sheet.paste(tile, (index % SIDE * size[0], index // SIDE * size[1]))

    output = WORLD / "construction" / still.name
    file = stage / output
    if not publish:
        file.parent.mkdir(parents=True, exist_ok=True)
        sheet.save(file)
        side = output.with_suffix(".png.import")
        if (ROOT / side).is_file():
            copyfile(ROOT / side, stage / side)
    with Image.open(file) as saved:
        if saved.size != sheet.size or saved.tobytes() != sheet.tobytes():
            raise ValueError(f"{output}: packed pixels do not match source frames")
    key = "main.building.construction." + stem
    source = framePath(stem, 0).as_posix()
    print(f"{stem}: {sheet.size}, border >= {min(margins)}px, final matches {still.name}")
    return {
        "id": key, "logical_id": key, "scenario": "main", "category": "building",
        "source": source, "source_path": source, "source_sequence": f"{SOURCE.as_posix()}/{stem}/%02d.png",
        "output": output.as_posix(), "runtime_path": output.as_posix(),
        "output_size": list(sheet.size), "display_px": [n * SIDE for n in display],
        "frame_size": list(size), "frame_display_px": display, "frame_count": COUNT,
        "columns": SIDE, "rows": SIDE, "finished_path": still.as_posix(),
        "anchor_recommendation": [160, 202.16] if house else [160, 266],
        "anchor_type": "ground_center" if house else "visible_bottom",
        "output_sha256": digest(file), "filter": "linear_mipmap", "mipmaps": True,
    }


def prepare(stage, publish):
    if stage.is_relative_to(ROOT):
        raise SystemExit("Use an isolated staging directory outside the game project.")
    missing = [framePath(s, i) for s in STEMS for i in range(COUNT) if not (ROOT / framePath(s, i)).is_file()]
    if missing:
        raise SystemExit(f"{len(missing)} source frames missing, first: {missing[0]}")
    before = (ROOT / MANIFEST).read_bytes()
    data = json.loads(before)
    newline = "\r\n" if b"\r\n" in before else "\n"

    def encode():
        return (json.dumps(data, indent=2, ensure_ascii=False) + "\n").replace("\n", newline).encode()

    if encode() != before:
        raise ValueError("Manifest format changed, refusing to reformat unrelated entries")
    files = []
    for stem in STEMS:
        item = pack(stem, stage, publish)
        path = item["output"]
        files.append(Path(path))
        hits = [r for r in data["items"] if item["id"] in (r.get("id"), r.get("logical_id"))
                or path in (r.get("output"), r.get("runtime_path"))]
        if not hits:
            data["items"].append(item)
        elif len(hits) == 1 and all(hits[0].get(k) == item[k] for k in ("id", "logical_id", "output", "runtime_path")):
            hits[0].update(item)
        else:
            raise ValueError(f"Conflicting manifest record for {path}")

    (stage / MANIFEST).write_bytes(encode())
    scales = load_manifest_display_map(stage / MANIFEST)
    for file in files:
        check = audit_single_image(file.as_posix(), stage / file, scales)
        if check["tier"] != "OK":
            raise ValueError(check)
    if not publish:
        return

    # Validate every sidecar before touching the shared output. Editor caches stay in staging.
    sides = []
    for file in files:
        side = file.with_suffix(".png.import")
        flags = (stage / side).read_text(encoding="utf8").splitlines()
        required = {"mipmaps/generate=true", "compress/mode=0", "process/fix_alpha_border=true",
                    f'source_file="res://{file.as_posix()}"'}
        if not required.issubset(flags):
            raise ValueError(f"Check import settings: {side}")
        # A sidecar can survive a repack. Require the cache to match the current PNG.
        cache_line = next(line for line in flags if line.startswith('path="res://.godot/imported/'))
        cache = stage / cache_line.removeprefix('path="res://').removesuffix('"')
        checksums = cache.with_suffix(".md5").read_text().splitlines()
        for key, path in (("source", stage / file), ("dest", cache)):
            if f'{key}_md5="{md5(path.read_bytes()).hexdigest()}"' not in checksums:
                raise ValueError(f"Reimport stale texture: {file}")
        if (ROOT / side).exists() and (ROOT / side).read_text() != (stage / side).read_text():
            raise ValueError(f"Existing import differs: {side}")
        sides.append(side)
    if (ROOT / MANIFEST).read_bytes() != before:
        raise ValueError("Manifest changed during packing")
    (ROOT / WORLD / "construction").mkdir(exist_ok=True)
    for file in files + sides:
        if not (ROOT / file).exists() or digest(ROOT / file) != digest(stage / file):
            copyfile(stage / file, ROOT / file)
    if before != encode():
        copyfile(stage / MANIFEST, ROOT / MANIFEST)


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--stage", type=Path, required=True, help="Isolated Godot project root")
    parser.add_argument("--publish", action="store_true", help="Verify and publish the imported stage")
    args = parser.parse_args()
    prepare(args.stage.resolve(), args.publish)
