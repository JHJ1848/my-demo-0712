"""Verify waterworks art, or bake the HUD cards and register the complete set with --publish."""

import argparse
from hashlib import sha256
import json
from math import sqrt
from pathlib import Path
from tempfile import TemporaryDirectory

from PIL import Image

from prepare_hud_thumbnails import ROOT, UI, WORLD, resize, writeTexture

MANIFEST = ROOT / "assets/processed/manifest.json"
MODELS = Path("assets/source/forma/waterworks")
ICON_SIZE = (100, 92)  # WaterworksMenu uses 50x46. The next two mip levels serve the HUD.
WHEELS = [f"wheel-{axis}" for axis in ("xp", "xm", "yp", "ym")]
BRIDGES = [f"{material}-{part}-{axis}" for material in ("wood", "stone")
           for part in ("bridge", "end") for axis in ("x", "y")]


def worldPath(stem):
    return WORLD / "waterworks" / f"{stem}.png"


def worldRecord(stem):
    wheel = stem in WHEELS
    frame = (256, 256) if wheel else (96, 128)
    grid = 4 if wheel else 1
    path = worldPath(stem)
    with Image.open(ROOT / path) as image:
        if image.size != tuple(n * grid for n in frame) or image.mode != "RGBA":
            raise ValueError(f"{path}: unexpected {image.size} {image.mode}")
        alpha = image.getchannel("A")
        for i in range(grid * grid):
            x, y = i % grid * frame[0], i // grid * frame[1]
            tile = alpha.crop((x, y, x + frame[0], y + frame[1]))
            if tile.getextrema() != (0, 255):
                raise ValueError(f"{path}: check opacity of frame {i}")
            left, top, right, bottom = tile.getbbox()
            if min(left, top, frame[0] - right, frame[1] - bottom) < 1:
                raise ValueError(f"{path}: clipped frame {i}")
    key = "waterworks." + stem
    source = (MODELS / "model.py").as_posix()
    return {
        "id": key, "logical_id": key, "scenario": "main", "category": "water",
        "source": source, "source_path": source, "renderer": (MODELS / "render.py").as_posix(),
        "output": path.as_posix(), "runtime_path": path.as_posix(),
        "output_size": list(image.size), "display_px": [n // 2 for n in image.size],
        "frame_px": list(frame), "frame_display_px": [n // 2 for n in frame],
        "pivot_px": [128, 176] if wheel else [48, 64],
        "columns": grid, "rows": grid, "frame_count": grid * grid,
        **({"fps": 10} if wheel else {}),
        "output_sha256": sha256((ROOT / path).read_bytes()).hexdigest(),
        "filter": "linear_mipmap", "mipmaps": True,
    }


def bridgeArt(segment, end):
    # Project each cell from the origin so fractional Y steps never accumulate rounding error.
    offsets = [(32 * i, round(32 * i / sqrt(3))) for i in range(4)]
    canvas = Image.new("RGBA", (96 + offsets[-1][0], 128 + offsets[-1][1]))
    for tile, offset in zip((end, segment, segment, end), offsets):
        canvas.alpha_composite(tile, offset)
    return canvas


def cards(temp):
    for kind, stem in (("wheel", "wheel-xp"), ("wood_bridge", "wood-bridge-x"),
                       ("stone_bridge", "stone-bridge-x")):
        source = worldPath(stem)
        with Image.open(ROOT / source) as original:
            if kind == "wheel":
                art = original.crop((0, 0, 256, 256))
            else:
                end = worldPath(stem.replace("-bridge-", "-end-"))
                with Image.open(ROOT / end) as cap:
                    art = bridgeArt(original, cap)
        crop = art.getchannel("A").getbbox()
        art = art.crop(crop)
        width, height = ICON_SIZE
        scale = min((width - 6) / art.width, (height - 6) / art.height, 1.0)
        sprite = resize(art, (round(art.width * scale), round(art.height * scale)))
        icon = Image.new("RGBA", ICON_SIZE)
        icon.paste(sprite, ((width - sprite.width) // 2, (height - sprite.height) // 2))
        output = UI / "waterworks" / f"{kind.replace('_', '-')}.png"
        item = writeTexture(temp, output, "ui.waterworks." + kind, source, crop, icon)
        item.update(display_px=[50, 46], filter="linear_mipmap", mipmaps=True,
                    source_sha256=sha256((ROOT / source).read_bytes()).hexdigest())
        if kind != "wheel":
            # The crop is relative to the assembled bridge, not one 96x128 tile.
            item["assembly_crop_box"] = item.pop("crop_box")
            item["end_path"] = end.as_posix()
            item["end_sha256"] = sha256((ROOT / end).read_bytes()).hexdigest()
        yield item


def merge(items, records):
    # Refuse duplicate keys or a path already owned by another entry.
    for record in records:
        key, path = record["id"], record["output"]
        matches = [item for item in items if key in (item.get("id"), item.get("logical_id"))
                   or path in (item.get("output"), item.get("runtime_path"))]
        if not matches:
            items.append(record)
        elif len(matches) == 1 and all(matches[0].get(k) == record[k] for k in
                                      ("id", "logical_id", "output", "runtime_path")):
            matches[0].update(record)
        else:
            raise ValueError(f"Manifest conflict: {key} / {path}")


def prepare(publish):
    missing = [stem for stem in WHEELS + BRIDGES if not (ROOT / worldPath(stem)).is_file()]
    if missing:
        raise SystemExit("Missing world PNGs: " + ", ".join(missing))
    records = [worldRecord(stem) for stem in WHEELS + BRIDGES]
    before = MANIFEST.read_bytes()
    manifest = json.loads(before)
    newline = "\r\n" if b"\r\n" in before else "\n"

    def encoded():
        return (json.dumps(manifest, ensure_ascii=False, indent=2) + "\n").replace("\n", newline).encode()

    if publish and encoded() != before:
        raise SystemExit("Manifest formatting changed. Refusing to rewrite other records.")
    with TemporaryDirectory(prefix="hydro-cards-") as folder:
        temp = Path(folder)
        icons = list(cards(temp))
        records.extend(icons)
        merge(manifest["items"], records)
        if publish:
            after = encoded()
            for item in icons:
                destination = ROOT / item["output"]
                destination.parent.mkdir(parents=True, exist_ok=True)
                data = (temp / item["output"]).read_bytes()
                if not destination.exists() or destination.read_bytes() != data:
                    destination.write_bytes(data)
            if MANIFEST.read_bytes() != before:
                raise SystemExit("Manifest changed during bake. Rerun against the new revision.")
            if before != after:
                MANIFEST.write_bytes(after)
        elif manifest != json.loads(before):
            raise SystemExit("Waterworks records are missing or outdated.")
    for item in records:
        path = ROOT / item["output"]
        if sha256(path.read_bytes()).hexdigest() != item["output_sha256"]:
            raise ValueError(f"Stale texture: {path}")
        if not publish:
            flags = Path(str(path) + ".import").read_text(encoding="utf-8").splitlines()
            if "mipmaps/generate=" + str(item["mipmaps"]).lower() not in flags:
                raise ValueError(f"Check mipmaps: {path}")
    print(f"Waterworks: {len(records) - len(icons)} world textures, {len(icons)} HUD cards")


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--publish", action="store_true", help="Write HUD textures and manifest before import")
    prepare(parser.parse_args().publish)
