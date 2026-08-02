#!/usr/bin/env python3
"""Prepare the supplied worker idle sheet as stable, Godot-ready PNG frames."""

from __future__ import annotations

import argparse
import hashlib
import json
import shutil
from pathlib import Path

import numpy as np
from PIL import Image
from scipy import ndimage


FRAME_COLUMNS = 4
FRAME_ROWS = 2
ALPHA_THRESHOLD = 8
TARGET_HEIGHT = 120


def sha256(path: Path) -> str:
    digest = hashlib.sha256()
    with path.open("rb") as stream:
        for chunk in iter(lambda: stream.read(1024 * 1024), b""):
            digest.update(chunk)
    return digest.hexdigest()


def find_worker_boxes(image: Image.Image) -> list[tuple[int, int, int, int]]:
    alpha = np.asarray(image.getchannel("A"), dtype=np.uint8)
    labels, component_count = ndimage.label(alpha >= ALPHA_THRESHOLD)
    boxes: list[tuple[int, int, int, int]] = []
    for label_id in range(1, component_count + 1):
        ys, xs = np.where(labels == label_id)
        if xs.size < 1000:
            continue
        boxes.append((int(xs.min()), int(ys.min()), int(xs.max()) + 1, int(ys.max()) + 1))
    boxes.sort(key=lambda box: (box[1], box[0]))
    expected = FRAME_COLUMNS * FRAME_ROWS
    if len(boxes) != expected:
        raise RuntimeError(f"Expected {expected} worker components, found {len(boxes)}")
    return boxes


def resize_premultiplied(image: Image.Image, size: tuple[int, int]) -> Image.Image:
    """Resize without blending the discarded brown transparent RGB into sprite edges."""
    rgba = np.asarray(image.convert("RGBA"), dtype=np.float32)
    alpha = rgba[:, :, 3:4] / 255.0
    premultiplied = np.concatenate((rgba[:, :, :3] * alpha, rgba[:, :, 3:4]), axis=2).astype(np.uint8)
    resized = Image.fromarray(premultiplied, "RGBA").resize(size, Image.Resampling.LANCZOS)
    result = np.asarray(resized, dtype=np.float32)
    result_alpha = result[:, :, 3:4]
    rgb = np.zeros_like(result[:, :, :3])
    np.divide(result[:, :, :3] * 255.0, result_alpha, out=rgb, where=result_alpha > 0.0)
    return Image.fromarray(np.concatenate((rgb, result_alpha), axis=2).clip(0, 255).astype(np.uint8), "RGBA")


def clean_transparent_pixels(image: Image.Image) -> Image.Image:
    rgba = np.asarray(image.convert("RGBA")).copy()
    rgba[rgba[:, :, 3] < ALPHA_THRESHOLD] = 0
    return Image.fromarray(rgba, "RGBA")


def pack(input_path: Path, source_copy: Path, output_dir: Path, fps: int) -> None:
    if input_path.resolve() == source_copy.resolve():
        raise RuntimeError("The supplied source and preserved source copy must be different files")
    source_copy.parent.mkdir(parents=True, exist_ok=True)
    shutil.copy2(input_path, source_copy)

    source = Image.open(source_copy).convert("RGBA")
    boxes = find_worker_boxes(source)
    max_width = max(right - left for left, _, right, _ in boxes)
    max_height = max(bottom - top for _, top, _, bottom in boxes)
    target_size = (round(max_width * TARGET_HEIGHT / max_height), TARGET_HEIGHT)

    output_dir.mkdir(parents=True, exist_ok=True)
    frames: list[dict[str, object]] = []
    for index, box in enumerate(boxes, start=1):
        left, top, right, bottom = box
        crop = clean_transparent_pixels(source.crop(box))
        # One shared bottom-center canvas preserves the worker's foot pivot across frames.
        canvas = Image.new("RGBA", (max_width, max_height), (0, 0, 0, 0))
        canvas.alpha_composite(crop, ((max_width - crop.width) // 2, max_height - crop.height))
        frame = resize_premultiplied(canvas, target_size)
        frame_path = output_dir / f"{index:03d}.png"
        frame.save(frame_path)
        if frame.getchannel("A").getbbox() is None:
            raise RuntimeError(f"Frame {index} is empty after background removal")
        frames.append({
            "index": index,
            "path": f"res://{frame_path.as_posix()}",
            "source_bbox": [left, top, right, bottom],
            "output_sha256": sha256(frame_path),
        })

    manifest = {
        "schema_version": 1,
        "actor": "worker",
        "action": "idle",
        "fps": fps,
        "loop": True,
        "frame_count": len(frames),
        "source": {
            "path": f"res://{source_copy.as_posix()}",
            "sha256": sha256(source_copy),
            "grid": {"columns": FRAME_COLUMNS, "rows": FRAME_ROWS, "ordering": "left-to-right, top-to-bottom"},
        },
        "processing": {
            "background_removed": True,
            "method": "normalize transparent brown RGB and remove alpha below 8",
            "component_alpha_threshold": ALPHA_THRESHOLD,
            "shared_crop_canvas": [max_width, max_height],
            "output_frame_size": list(target_size),
            "pivot": {"anchor": "bottom_center", "normalized": [0.5, 1.0]},
        },
        "frames": frames,
    }
    (output_dir / "idle-animation.json").write_text(json.dumps(manifest, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")
    print(f"Packed {len(frames)} idle frames at {target_size[0]}x{target_size[1]} into {output_dir}")


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("input", type=Path, help="Supplied sprite sheet; it is never modified")
    parser.add_argument("--source-copy", type=Path, required=True, help="Project-local preserved raw copy")
    parser.add_argument("--output-dir", type=Path, required=True, help="Godot-ready idle frame directory")
    parser.add_argument("--fps", type=int, default=4, help="Loop cadence recorded in metadata")
    args = parser.parse_args()
    if args.fps <= 0:
        raise SystemExit("--fps must be positive")
    pack(args.input, args.source_copy, args.output_dir, args.fps)


if __name__ == "__main__":
    main()
