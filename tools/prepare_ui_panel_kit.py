#!/usr/bin/env python3
"""Bake the fixed-size mine-town UI panels from the panel-kit-v2 source sheet."""

from __future__ import annotations

import argparse
import hashlib
import json
from pathlib import Path

from PIL import Image

from prescale_images import alpha_bleed, compute_prescale_steps


ROOT = Path(__file__).resolve().parent.parent
SOURCE = ROOT / "assets/source/ui/panel-kit-v2"
RUNTIME = ROOT / "assets/ui/processed/panel-kit-v2"


def fitWidth(panel: Image.Image, width: int) -> Image.Image:
    """Join or reflect the straight center strips, keeping both outer ends intact."""
    oldWidth, height = panel.size
    if width == oldWidth:
        return panel

    result = Image.new("RGBA", (width, height))
    if width < oldWidth:
        # Crossfade only the strips bordering the removed center; all pixels keep their scale.
        overlap = min(16, width // 4)
        left = (width - overlap) // 2
        right = left + oldWidth - width
        a = panel.crop((left, 0, left + overlap, height))
        b = panel.crop((right, 0, right + overlap, height))
        ramp = bytes(round(255 * x / (overlap - 1)) for x in range(overlap))
        mask = Image.frombytes("L", (overlap, 1), ramp).resize((overlap, height))
        result.paste(panel.crop((0, 0, left, height)))
        result.paste(Image.composite(b, a, mask), (left, 0))
        result.paste(panel.crop((right + overlap, 0, oldWidth, height)), (left + overlap, 0))
    else:
        # Reflect a strip back toward the seam, then return to the original center.
        added = width - oldWidth
        center = oldWidth // 2
        half = (added + 1) // 2
        strip = panel.crop((center - half, 0, center, height))
        result.paste(panel.crop((0, 0, center, height)))
        result.paste(strip.transpose(Image.Transpose.FLIP_LEFT_RIGHT), (center, 0))
        result.paste(strip.crop((half * 2 - added, 0, half, height)), (center + half, 0))
        result.paste(panel.crop((center, 0, oldWidth, height)), (center + added, 0))
    return result


def bake(panel: Image.Image, scale: float, size: tuple[int, int]) -> Image.Image:
    scaledSize = tuple(round(side * scale) for side in panel.size)
    for step in compute_prescale_steps(panel.size, scaledSize):
        panel = panel.resize(step, Image.Resampling.LANCZOS)
    panel = fitWidth(panel, size[0]).transpose(Image.Transpose.TRANSPOSE)
    panel = fitWidth(panel, size[1]).transpose(Image.Transpose.TRANSPOSE)
    # Remove Lanczos ringing in the transparent corner pixels.
    panel.putalpha(panel.getchannel("A").point(lambda a: 0 if a <= 2 else a))
    return alpha_bleed(panel)


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--output-dir", type=Path, default=RUNTIME)
    args = parser.parse_args()

    recipe = json.loads((SOURCE / "recipe.json").read_text(encoding="utf-8"))
    sheetPath = SOURCE / recipe["sheet"]
    if hashlib.sha256(sheetPath.read_bytes()).hexdigest() != recipe["source_sha256"]:
        raise ValueError(f"{sheetPath.name} does not match recipe.json")

    levels = recipe["alpha_levels"]
    low = levels["transparent_at_or_below"]
    high = levels["opaque_at_or_above"]
    with Image.open(sheetPath) as sheet:
        # Keep edge coverage while removing faint gutter alpha and restoring opaque interiors.
        alpha = sheet.getchannel("A").point(lambda a: max(0, min(255, round((a - low) * 255 / (high - low)))))
        sheet.putalpha(alpha)
        components = {
            name: alpha_bleed(sheet.crop(record["crop_box"]))
            for name, record in recipe["components"].items()
        }

    args.output_dir.mkdir(parents=True, exist_ok=True)
    for item in recipe["outputs"].values():
        panel = bake(components[item["component"]], item["scale"], tuple(item["display_px"]))
        panel.save(args.output_dir / item["file"], optimize=True)
        print(f"{item['file']}: {panel.width}x{panel.height}")


if __name__ == "__main__":
    main()
