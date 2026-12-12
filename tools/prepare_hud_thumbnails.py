#!/usr/bin/env python3
"""Bake both native HUD texture tiers from the existing building, icon and role art."""

from __future__ import annotations

import argparse
from hashlib import sha256
import json
from pathlib import Path

from PIL import Image

from prescale_images import alpha_bleed, compute_prescale_steps


ROOT = Path(__file__).resolve().parent.parent
UI = Path("assets/ui/processed")
WORLD = Path("assets/processed/main")
# Match FoundationArt.building_path and the warehouse entry in Main.BUILDING_ASSET_PATHS.
TOWN_BUILDINGS = {
    0: WORLD / "building/item-001.png",
    1: WORLD / "building/farm.png",
    2: WORLD / "building/kitchen.png",
    5: WORLD / "building/item-006.png",
    10: Path("assets/processed/mine/foundation/stone-mine.png"),
    13: WORLD / "building/lumberjack.png",
    14: WORLD / "building/foundry.png",
    15: WORLD / "building/market.png",
    16: WORLD / "building/workshop.png",
    17: WORLD / "building/ranch.png",
}
CATEGORIES = ("base", "production", "storage", "trade", "decoration")
TIERS = (
    ("standard", (120, 108), 6, 24, 32),
    ("compact", (64, 58), 3, 14, 18),
)
# Horizontal center and square span in source pixels, in saved avatar_index order.
# A small transparent top margin keeps hats and hair off the frame edge.
PORTRAIT_WINDOWS = (
    (63, 136), (75, 150), (102, 140), (80, 136),
    (61, 132), (64, 136), (105, 146), (65, 136),
    (66, 132), (71, 136), (98, 132), (59, 124),
    (88, 132), (58, 128), (78, 134), (75, 134),
)


def resize(image: Image.Image, size: tuple[int, int]) -> Image.Image:
    image = alpha_bleed(image)
    for step in compute_prescale_steps(image.size, size):
        image = image.resize(step, Image.Resampling.LANCZOS)
    return image


def fitBuilding(image: Image.Image, size: tuple[int, int], padding: int) -> Image.Image:
    width, height = size
    # All cards share one visible bottom line and keep the source silhouette in proportion.
    scale = min((width - 2 * padding) / image.width, (height - 2 * padding) / image.height, 1.0)
    sprite = resize(image, (round(image.width * scale), round(image.height * scale)))
    canvas = Image.new("RGBA", size)
    canvas.paste(sprite, ((width - sprite.width) // 2, height - padding - sprite.height))
    return canvas


def writeTexture(
    outputRoot: Path, output: Path, logicalId: str, source: Path,
    crop: tuple[int, int, int, int], image: Image.Image,
) -> dict:
    target = outputRoot / output
    target.parent.mkdir(parents=True, exist_ok=True)
    image = alpha_bleed(image)
    # Identical RGBA cards may use a different PNG encoding. Preserve their recorded file hashes.
    unchanged = False
    if logicalId.startswith("ui.build-tray.building.") and target.is_file():
        with Image.open(target) as current:
            unchanged = current.size == image.size and current.convert("RGBA").tobytes() == image.tobytes()
    if not unchanged:
        image.save(target, optimize=True)
    return {
        "id": logicalId,
        "logical_id": logicalId,
        "scenario": "ui",
        "category": "component",
        "source": source.as_posix(),
        "source_path": source.as_posix(),
        "output": output.as_posix(),
        "runtime_path": output.as_posix(),
        "crop_box": list(crop),
        "output_size": list(image.size),
        "display_px": list(image.size),
        "output_sha256": sha256(target.read_bytes()).hexdigest(),
        "filter": "linear",
        "mipmaps": False,
    }


def bakeBuildings(outputRoot: Path, sources: dict[int, Path]) -> list[dict]:
    records = []
    for index, source in sources.items():
        with Image.open(ROOT / source) as original:
            image = original.convert("RGBA")
        crop = image.getchannel("A").getbbox()
        image = image.crop(crop)
        for tier, size, padding, _, _ in TIERS:
            output = UI / f"build-tray/building-{index:02}-{tier}.png"
            records.append(writeTexture(outputRoot, output, f"ui.build-tray.building.{index}.{tier}",
                                        source, crop, fitBuilding(image, size, padding)))

    return records


def bake(outputRoot: Path) -> list[dict]:
    # Keep the original twelve IDs available to older saves and map legends.
    sources = {index: WORLD / f"building/item-{index + 1:03}.png" for index in range(12)}
    records = bakeBuildings(outputRoot, sources | TOWN_BUILDINGS)
    for key in CATEGORIES:
        source = UI / f"icon-cat-{key}.png"
        with Image.open(ROOT / source) as original:
            image = original.convert("RGBA")
        crop = (0, 0, image.width, image.height)
        for tier, _, _, size, _ in TIERS:
            output = UI / f"build-tray/category-{key}-{tier}.png"
            records.append(writeTexture(outputRoot, output, f"ui.build-tray.category.{key}.{tier}",
                                        source, crop, resize(image, (size, size))))

    for index, (center, span) in enumerate(PORTRAIT_WINDOWS):
        source = WORLD / f"role/item-{index + 1:03}.png"
        left, top = center - span // 2, -8
        crop = (left, top, left + span, top + span)
        with Image.open(ROOT / source) as original:
            image = original.convert("RGBA").crop(crop)
        for tier, _, _, _, size in TIERS:
            output = UI / f"worker-portraits/worker-{index:02}-{tier}.png"
            records.append(writeTexture(outputRoot, output, f"ui.worker-portrait.{index}.{tier}",
                                        source, crop, resize(image, (size, size))))
    return records


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--output-root", type=Path, default=ROOT)
    parser.add_argument("--town-buildings", action="store_true", help="Bake only current town building cards")
    parser.add_argument("--manifest-records", action="store_true", help="Print only the new manifest entries as JSON")
    args = parser.parse_args()
    records = bakeBuildings(args.output_root, TOWN_BUILDINGS) if args.town_buildings else bake(args.output_root)
    if args.manifest_records:
        print(json.dumps(records, indent=2))
    else:
        print(f"Baked {len(records)} HUD textures.")


if __name__ == "__main__":
    main()
