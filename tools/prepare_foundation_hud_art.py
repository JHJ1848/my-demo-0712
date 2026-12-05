#!/usr/bin/env python3
"""Bake the plank resource icons and the sawmill card without rebaking other HUD art."""

import argparse
import json
from pathlib import Path

from PIL import Image, ImageDraw

from prepare_hud_thumbnails import ROOT, TIERS, UI, WORLD, fitBuilding, resize, writeTexture


PLANK_SOURCE = Path("assets/source/main/building/lumberjack.png")
SAWMILL_SOURCE = WORLD / "building/lumberjack.png"
PLANK_CROP = (1055, 632, 1291, 768)
# Trace the stacked boards along their cut ends and outer edges, leaving the ground out.
PLANK_OUTLINE = (
    (1057, 705), (1077, 694), (1097, 684), (1111, 676), (1132, 664),
    (1158, 651), (1177, 642), (1194, 634), (1204, 634), (1216, 640),
    (1234, 646), (1267, 655), (1275, 663), (1273, 676), (1287, 673),
    (1289, 676), (1282, 687), (1270, 698), (1250, 709), (1244, 721),
    (1231, 733), (1211, 744), (1193, 755), (1172, 765), (1160, 767),
    (1137, 761), (1121, 752), (1099, 746), (1082, 742), (1064, 737),
    (1056, 728),
)


def cutPlanks() -> Image.Image:
    with Image.open(ROOT / PLANK_SOURCE) as source:
        image = source.convert("RGBA").crop(PLANK_CROP)
    left, top, _, _ = PLANK_CROP
    # Rasterize the edge at 2x and reduce to source scale for subpixel coverage.
    mask = Image.new("L", (image.width * 2, image.height * 2))
    ImageDraw.Draw(mask).polygon([((x - left) * 2, (y - top) * 2) for x, y in PLANK_OUTLINE], fill=255)
    image.putalpha(mask.resize(image.size, Image.Resampling.BOX))
    return image


def bake(outputRoot: Path) -> list[dict]:
    records = []
    planks = cutPlanks()
    for tier, suffix, size, padding, display_size in (("standard", "", 64, 3, 64), ("compact", "-sm", 36, 2, 18)):
        width = size - 2 * padding
        sprite = resize(planks, (width, round(planks.height * width / planks.width)))
        canvas = Image.new("RGBA", (size, size))
        canvas.paste(sprite, ((size - sprite.width) // 2, (size - sprite.height) // 2))
        record = writeTexture(
            outputRoot, UI / f"resource-icon-plank{suffix}.png", f"ui.resource-icon.plank.{tier}",
            PLANK_SOURCE, PLANK_CROP, canvas,
        )
        record["display_px"] = [display_size, display_size]
        records.append(record)

    with Image.open(ROOT / SAWMILL_SOURCE) as source:
        sawmill = source.convert("RGBA")
    crop = sawmill.getchannel("A").getbbox()
    sawmill = sawmill.crop(crop)
    for tier, size, padding, _, _ in TIERS:
        records.append(writeTexture(
            outputRoot, UI / f"build-tray/building-13-{tier}.png", f"ui.build-tray.building.13.{tier}",
            SAWMILL_SOURCE, crop, fitBuilding(sawmill, size, padding),
        ))
    return records


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--output-root", type=Path, default=ROOT)
    args = parser.parse_args()
    print(json.dumps(bake(args.output_root), indent=2))
