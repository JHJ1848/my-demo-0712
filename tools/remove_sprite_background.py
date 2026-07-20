#!/usr/bin/env python3
"""Remove a flat sprite or sprite-sheet background and write an alpha PNG."""

from __future__ import annotations

import argparse
from pathlib import Path
from statistics import median

from PIL import Image, ImageFilter


def parse_color(value: str) -> tuple[int, int, int]:
    raw = value.strip().lstrip("#")
    if len(raw) != 6:
        raise ValueError("--key must be a hex color such as #ffffff")
    return int(raw[0:2], 16), int(raw[2:4], 16), int(raw[4:6], 16)


def sample_border_color(image: Image.Image) -> tuple[int, int, int]:
    width, height = image.size
    pixels = image.load()
    band = max(1, min(width, height, 8))
    samples: list[tuple[int, int, int]] = []
    for x in range(width):
        for y in range(band):
            samples.extend((pixels[x, y][:3], pixels[x, height - 1 - y][:3]))
    for y in range(height):
        for x in range(band):
            samples.extend((pixels[x, y][:3], pixels[width - 1 - x, y][:3]))
    return tuple(int(round(median(sample[index] for sample in samples))) for index in range(3))


def color_distance(left: tuple[int, int, int], right: tuple[int, int, int]) -> int:
    return max(abs(left[index] - right[index]) for index in range(3))


def remove_background(
    source: Path,
    output: Path,
    key: tuple[int, int, int] | None,
    tolerance: int,
    feather: float,
    edge_contract: int,
) -> None:
    image = Image.open(source).convert("RGBA")
    key_color = key or sample_border_color(image)
    pixels = image.load()

    # Convert only matching pixels to alpha; the source file remains untouched.
    for y in range(image.height):
        for x in range(image.width):
            red, green, blue, alpha = pixels[x, y]
            if color_distance((red, green, blue), key_color) <= tolerance:
                pixels[x, y] = (0, 0, 0, 0)
            else:
                pixels[x, y] = (red, green, blue, alpha)

    alpha_channel = image.getchannel("A")
    for _ in range(edge_contract):
        alpha_channel = alpha_channel.filter(ImageFilter.MinFilter(3))
    if feather > 0:
        alpha_channel = alpha_channel.filter(ImageFilter.GaussianBlur(radius=feather))
    image.putalpha(alpha_channel)

    output.parent.mkdir(parents=True, exist_ok=True)
    image.save(output)
    print(f"Wrote {output}")
    print(f"Removed key color #{key_color[0]:02x}{key_color[1]:02x}{key_color[2]:02x}")


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("input", type=Path, help="Input sprite or sprite sheet")
    parser.add_argument("output", type=Path, help="Output transparent PNG")
    parser.add_argument("--key", help="Explicit key color, for example #ffffff")
    parser.add_argument("--tolerance", type=int, default=30, help="Key match tolerance")
    parser.add_argument("--feather", type=float, default=0.0, help="Optional alpha feather")
    parser.add_argument("--edge-contract", type=int, default=0, help="Alpha erosion passes")
    args = parser.parse_args()
    if args.output.suffix.lower() != ".png":
        raise SystemExit("Output must be PNG to preserve alpha")
    if args.tolerance < 0 or args.feather < 0 or args.edge_contract < 0:
        raise SystemExit("Tolerance, feather, and edge contract must be nonnegative")
    # Never overwrite a source sprite in place.
    if args.input.resolve(strict=False) == args.output.resolve(strict=False):
        raise SystemExit("Input and output paths must differ")
    remove_background(
        args.input,
        args.output,
        parse_color(args.key) if args.key else None,
        args.tolerance,
        args.feather,
        args.edge_contract,
    )


if __name__ == "__main__":
    main()
