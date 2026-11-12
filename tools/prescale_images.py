#!/usr/bin/env python3
"""离线预缩放工具：采用 Lanczos 分步缩小、Alpha Bleeding 边缘扩展与轻度 Unsharp Mask。"""

from __future__ import annotations

import argparse
import sys
from pathlib import Path
from typing import List, Tuple

import numpy as np
from PIL import Image, ImageFilter
from scipy.ndimage import distance_transform_edt


def alpha_bleed(image: Image.Image) -> Image.Image:
    """透明像素 RGB 扩展（Alpha Bleeding）：防止半透明与透明像素插值时混入黑/白杂色。"""
    rgba = np.array(image.convert("RGBA"))
    rgb = rgba[:, :, :3]
    alpha = rgba[:, :, 3]
    opaque_mask = alpha > 0

    # 全透明或全不透明时无需做颜色扩展
    if not np.any(opaque_mask) or np.all(opaque_mask):
        return image

    # 计算每个透明像素到最近不透明像素的最近邻索引，并取其 RGB 值
    _, indices = distance_transform_edt(~opaque_mask, return_indices=True)
    nearest_rgb = rgb[indices[0], indices[1]]

    bled_rgba = np.dstack((nearest_rgb, alpha))
    return Image.fromarray(bled_rgba, mode="RGBA")


def compute_prescale_steps(
    cur_size: Tuple[int, int], target_size: Tuple[int, int]
) -> List[Tuple[int, int]]:
    """计算分步缩小序列：单步单边缩小比例不超过 2:1（即缩放比 >= 0.5）。"""
    steps: List[Tuple[int, int]] = []
    cur_w, cur_h = cur_size
    tgt_w, tgt_h = target_size

    if tgt_w > cur_w or tgt_h > cur_h:
        # 不支持放大
        steps.append(target_size)
        return steps

    while cur_w > tgt_w or cur_h > tgt_h:
        # 单步最多缩小一半，直至达到目标尺寸
        next_w = max(tgt_w, int(np.ceil(cur_w * 0.5)))
        next_h = max(tgt_h, int(np.ceil(cur_h * 0.5)))
        steps.append((next_w, next_h))
        cur_w, cur_h = next_w, next_h

    return steps


def prescale_image(
    source_path: Path,
    output_path: Path,
    target_size: Tuple[int, int],
    unsharp: bool = False,
    unsharp_radius: float = 0.5,
    unsharp_percent: int = 50,
    dry_run: bool = False,
) -> None:
    """执行预缩放流程：打开图像 -> Alpha Bleeding -> Lanczos分步缩小 -> 可选Unsharp -> 写入输出。"""
    image = Image.open(source_path).convert("RGBA")
    src_w, src_h = image.size
    tgt_w, tgt_h = target_size

    steps = compute_prescale_steps((src_w, src_h), (tgt_w, tgt_h))

    print(f"源图: {source_path} 尺寸: {src_w}x{src_h}")
    print(f"目标尺寸: {tgt_w}x{tgt_h} (最终缩放比: {tgt_w / src_w:.4f} x {tgt_h / src_h:.4f})")
    print(f"分步计划 ({len(steps)} 步):")
    prev_w, prev_h = src_w, src_h
    for idx, (st_w, st_h) in enumerate(steps, 1):
        ratio_w = st_w / prev_w
        ratio_h = st_h / prev_h
        print(f"  步骤 {idx}: ({prev_w}, {prev_h}) -> ({st_w}, {st_h}) [单步比: {ratio_w:.3f}, {ratio_h:.3f}]")
        prev_w, prev_h = st_w, st_h

    if unsharp:
        print(f"后期锐化参数: UnsharpMask(radius={unsharp_radius}, percent={unsharp_percent}%)")

    if dry_run:
        print("[dry-run] 演练完成，未产生或修改任何物理文件。")
        return

    # 1. 缩放前 Alpha Bleeding 扩展透明边缘色
    image = alpha_bleed(image)

    # 2. Lanczos 分步平滑缩小
    for st_w, st_h in steps:
        image = image.resize((st_w, st_h), resample=Image.Resampling.LANCZOS)

    # 3. 缩小完成后可选轻度 Unsharp Mask 锐化（规范：半径 0.3~0.6，强度 <= 60%）
    if unsharp:
        image = image.filter(
            ImageFilter.UnsharpMask(radius=unsharp_radius, percent=unsharp_percent, threshold=3)
        )

    # 4. 写入输出
    output_path.parent.mkdir(parents=True, exist_ok=True)
    image.save(output_path, format="PNG")
    print(f"成功写入目标文件: {output_path}")


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--input", "-i", type=Path, required=True, help="输入 PNG 源文件路径")
    parser.add_argument("--output", "-o", type=Path, required=True, help="输出预缩放 PNG 文件路径")
    parser.add_argument(
        "--target-size",
        nargs=2,
        type=int,
        metavar=("WIDTH", "HEIGHT"),
        help="目标显式像素尺寸，如 32 32",
    )
    parser.add_argument("--scale", type=float, help="等比缩放因子，如 0.25")
    parser.add_argument("--unsharp", action="store_true", help="启用后期轻度 Unsharp Mask")
    parser.add_argument("--unsharp-radius", type=float, default=0.5, help="锐化半径（默认 0.5）")
    parser.add_argument("--unsharp-percent", type=int, default=50, help="锐化强度百分比（默认 50）")
    parser.add_argument("--dry-run", action="store_true", help="仅打印缩放步骤与尺寸，不写入物理文件")

    args = parser.parse_args()

    input_path = args.input.resolve(strict=False)
    output_path = args.output.resolve(strict=False)

    if not input_path.exists():
        sys.exit(f"错误: 输入文件不存在: {input_path}")
    if input_path.suffix.lower() != ".png" or output_path.suffix.lower() != ".png":
        sys.exit("错误: 输入与输出文件必须均为 PNG 格式")
    if input_path == output_path:
        sys.exit("错误: 禁止原地覆盖，--input 与 --output 路径必须不同！")

    im = Image.open(input_path)
    src_w, src_h = im.size

    if args.target_size:
        tgt_w, tgt_h = args.target_size
    elif args.scale:
        if args.scale <= 0 or args.scale > 1.0:
            sys.exit("错误: --scale 必须在 (0.0, 1.0] 范围内")
        tgt_w = max(1, int(round(src_w * args.scale)))
        tgt_h = max(1, int(round(src_h * args.scale)))
    else:
        sys.exit("错误: 必须指定 --target-size 或 --scale")

    prescale_image(
        source_path=input_path,
        output_path=output_path,
        target_size=(tgt_w, tgt_h),
        unsharp=args.unsharp,
        unsharp_radius=args.unsharp_radius,
        unsharp_percent=args.unsharp_percent,
        dry_run=args.dry_run,
    )


if __name__ == "__main__":
    main()
