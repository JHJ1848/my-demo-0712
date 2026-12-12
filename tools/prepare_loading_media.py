#!/usr/bin/env python3
"""离线加工「开拓者小镇」启动首页背景图与加载转场视频/静态衔接图。

职责：
1. 从素材压缩包安全提取女木匠 mp4（跳过误打包录屏）并经 FFmpeg 转码为静音 Ogg Theora (.ogv)。
2. 留档 3 张原始母图至 assets/ui/source/，保障可逆复现。
3. 对女木匠静态图右下角半透明四芒星水印执行反混合 + 边缘消缝修复，保持与视频 100% 同构图。
4. 按 docs/rule/image-scaling-quality.md 执行分步 Lanczos 预缩放与轻度微锐化，输出 1920x1080 发布图。
5. 可选同步更新 assets/processed/manifest.json 的 display_px 与 SHA-256 登记。
"""

from __future__ import annotations

import argparse
import hashlib
import io
import json
import subprocess
import tempfile
import zipfile
from pathlib import Path
from typing import Any

import cv2
import imageio_ffmpeg
import numpy as np
from PIL import Image, ImageFilter

ROOT = Path(__file__).resolve().parent.parent
DEFAULT_ZIP = Path(r"C:\Users\jinghongjie\Desktop\QQ_2026-12-10_15-56-32.zip")
DEFAULT_TITLE_RAW = Path(
    r"C:\Users\jinghongjie\.gemini\antigravity\brain\f0c7539d-3fca-465c-9c59-200765701433\title_screen_bg_raw_1796922954089.jpg"
)

TARGET_SIZE = (1920, 1080)
VIDEO_OUT = ROOT / "assets/video/loading-carpenter.ogv"
SOURCE_DIR = ROOT / "assets/ui/source"
PROCESSED_DIR = ROOT / "assets/ui/processed"
MANIFEST_PATH = ROOT / "assets/processed/manifest.json"

CARPENTER_RAW = SOURCE_DIR / "loading-carpenter-raw.png"
MINER_RAW = SOURCE_DIR / "loading-miner-raw.png"
TITLE_RAW = SOURCE_DIR / "title-screen-bg-raw.png"

CARPENTER_STILL = PROCESSED_DIR / "loading-carpenter-still.png"
MINER_STILL = PROCESSED_DIR / "loading-miner-still.png"
TITLE_BG = PROCESSED_DIR / "title-screen-bg.png"


def _decode_zip_name(info: zipfile.ZipInfo) -> str:
    """兼容 UTF-8 与 GBK/CP437 编码解析压缩包内中文文件名。"""
    if info.flag_bits & 0x800:
        return info.filename
    try:
        return info.filename.encode("cp437").decode("gbk")
    except (UnicodeEncodeError, UnicodeDecodeError):
        return info.filename


def _locate_zip_entries(zf: zipfile.ZipFile) -> dict[str, zipfile.ZipInfo]:
    """按关键字稳健匹配女木匠视频、女木匠静态图与男矿工静态图，严格忽略录屏 mp4。"""
    entries: dict[str, zipfile.ZipInfo] = {}
    for info in zf.infolist():
        if info.is_dir():
            continue
        decoded = _decode_zip_name(info)
        lower = decoded.lower()
        if lower.endswith(".mp4"):
            if "qq_" in lower:
                continue
            if "worker_animation" in lower or "5ab3d3bf" in lower:
                entries["carpenter_mp4"] = info
        elif lower.endswith(".png"):
            if "f4edc2e4" in lower:
                entries["carpenter_png"] = info
            elif "worker-male" in lower or "0365543c" in lower:
                entries["miner_png"] = info

    missing = [k for k in ("carpenter_mp4", "carpenter_png", "miner_png") if k not in entries]
    if missing:
        raise FileNotFoundError(f"压缩包缺少预期素材条目: {missing}")
    return entries


def _remove_carpenter_star_watermark(im: Image.Image) -> tuple[Image.Image, float]:
    """采用物理反混合 + 极窄边缘消缝去除右下角半透明白星水印，保留底层木纹且不偏移构图。"""
    rgb = np.array(im.convert("RGB"), dtype=np.float32)
    h, w = rgb.shape[:2]

    # 水印位于右下角固定区域（2720x1530 下中心约 (2464, 1275)，按比例换算兼容任意分辨率）
    roi_x0 = int(round(w * (2400.0 / 2720.0)))
    roi_x1 = int(round(w * (2530.0 / 2720.0)))
    roi_y0 = int(round(h * (1210.0 / 1530.0)))
    roi_y1 = int(round(h * (1340.0 / 1530.0)))
    roi = rgb[roi_y0:roi_y1, roi_x0:roi_x1]

    hsv = cv2.cvtColor(roi.astype(np.uint8), cv2.COLOR_RGB2HSV)
    sat = hsv[..., 1].astype(np.float32)
    val = hsv[..., 2].astype(np.float32)

    # 暖棕木板上叠加半透明纯白四芒星具有低饱和度、高亮度特征，提取最大连通主体
    cand = ((sat < 72.0) & (val > 125.0)).astype(np.uint8)
    num_labels, labels, stats, _ = cv2.connectedComponentsWithStats(cand, connectivity=8)
    if num_labels <= 1:
        return im.convert("RGB"), 0.0

    best_label = 1 + int(np.argmax(stats[1:, cv2.CC_STAT_AREA]))
    star_roi = (labels == best_label).astype(np.uint8)
    star_roi = cv2.morphologyEx(star_roi, cv2.MORPH_CLOSE, np.ones((5, 5), np.uint8))

    full_mask = np.zeros((h, w), dtype=np.uint8)
    full_mask[roi_y0:roi_y1, roi_x0:roi_x1] = star_roi

    # 网格搜索最优混合透明度 a，使反混合后星内边缘环与星外相邻木板环中值色差最小
    in_ring = (cv2.erode(full_mask, np.ones((5, 5), np.uint8)) - cv2.erode(full_mask, np.ones((13, 13), np.uint8))) > 0
    out_ring = (cv2.dilate(full_mask, np.ones((13, 13), np.uint8)) - cv2.dilate(full_mask, np.ones((5, 5), np.uint8))) > 0
    out_med = np.median(rgb[out_ring], axis=0)

    best_alpha = 0.51
    best_loss = 1e9
    for cand_a in np.linspace(0.42, 0.70, 57):
        recovered = (rgb[in_ring] - cand_a * 255.0) / (1.0 - cand_a)
        loss = float(np.linalg.norm(np.median(recovered, axis=0) - out_med))
        if loss < best_loss:
            best_loss = loss
            best_alpha = float(cand_a)

    # 仅在星标局部包围盒内执行反混合与 4px 边界消缝，完全不触碰图像其余像素
    pad = 24
    bx0, by0 = max(0, roi_x0 - pad), max(0, roi_y0 - pad)
    bx1, by1 = min(w, roi_x1 + pad), min(h, roi_y1 + pad)
    sub_rgb = rgb[by0:by1, bx0:bx1]
    sub_mask = full_mask[by0:by1, bx0:bx1]

    alpha_map = cv2.GaussianBlur(sub_mask.astype(np.float32), (3, 3), 0.65) * best_alpha
    unblended = (sub_rgb - alpha_map[..., None] * 255.0) / np.maximum(0.2, 1.0 - alpha_map[..., None])
    unblended_u8 = np.clip(unblended, 0.0, 255.0).astype(np.uint8)

    edge_ring = cv2.dilate(sub_mask, np.ones((5, 5), np.uint8)) - cv2.erode(sub_mask, np.ones((5, 5), np.uint8))
    repaired_patch = cv2.inpaint(unblended_u8, edge_ring, 3, cv2.INPAINT_TELEA)

    out_rgb = rgb.astype(np.uint8)
    out_rgb[by0:by1, bx0:bx1] = repaired_patch
    return Image.fromarray(out_rgb, mode="RGB"), best_alpha


def _prescale_lanczos(im: Image.Image, target_size: tuple[int, int]) -> Image.Image:
    """按图片画质规范执行单步不超过 2:1 的分步 Lanczos 缩放，并在缩后施以轻度微锐化。"""
    cur = im.convert("RGB")
    tw, th = target_size
    while cur.width > tw * 2 or cur.height > th * 2:
        next_w = max(tw, int(round(cur.width * 0.5)))
        next_h = max(th, int(round(cur.height * 0.5)))
        cur = cur.resize((next_w, next_h), Image.Resampling.LANCZOS)

    if cur.size != target_size:
        cur = cur.resize(target_size, Image.Resampling.LANCZOS)

    # 缩放后轻度微锐化（radius=0.4, percent=40，遵守 0.3~0.6 / <=60% 规范）
    return cur.filter(ImageFilter.UnsharpMask(radius=0.4, percent=40, threshold=2))


def _transcode_to_ogv(mp4_bytes: bytes, output_path: Path) -> None:
    """使用 imageio_ffmpeg 内置 FFmpeg 转码为 Godot 4.7 原生静音 Ogg Theora (.ogv)。"""
    output_path.parent.mkdir(parents=True, exist_ok=True)
    ffmpeg_exe = imageio_ffmpeg.get_ffmpeg_exe()
    with tempfile.TemporaryDirectory() as tmp_dir:
        tmp_mp4 = Path(tmp_dir) / "carpenter_src.mp4"
        tmp_mp4.write_bytes(mp4_bytes)
        cmd = [
            ffmpeg_exe,
            "-y",
            "-i",
            str(tmp_mp4),
            "-an",
            "-c:v",
            "libtheora",
            "-q:v",
            "8",
            "-pix_fmt",
            "yuv420p",
            "-r",
            "24",
            "-s",
            f"{TARGET_SIZE[0]}x{TARGET_SIZE[1]}",
            str(output_path),
        ]
        result = subprocess.run(cmd, capture_output=True, text=True)
        if result.returncode != 0:
            raise RuntimeError(f"FFmpeg 转码失败 (exit={result.returncode}):\n{result.stderr}")


def _sha256_file(path: Path) -> str:
    return hashlib.sha256(path.read_bytes()).hexdigest()


def _update_manifest(records: list[dict[str, Any]]) -> None:
    """增量更新 assets/processed/manifest.json 中的全屏加载与首页 UI 图条目，保持既有结构不变。"""
    data = json.loads(MANIFEST_PATH.read_text(encoding="utf-8"))
    items: list[dict[str, Any]] = data.get("items", [])
    by_id = {item.get("id"): idx for idx, item in enumerate(items)}

    for rec in records:
        rec_id = rec["id"]
        if rec_id in by_id:
            items[by_id[rec_id]] = rec
        else:
            items.append(rec)

    data["items"] = items
    MANIFEST_PATH.write_text(json.dumps(data, indent=2, ensure_ascii=False) + "\n", encoding="utf-8")


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--zip", type=Path, default=DEFAULT_ZIP, help="素材压缩包路径")
    parser.add_argument("--title-raw", type=Path, default=DEFAULT_TITLE_RAW, help="首页主视觉原始插画路径")
    parser.add_argument("--from-saved-sources", action="store_true", help="跳过提取，直接从 assets/ui/source/ 重建发布图")
    parser.add_argument("--skip-video", action="store_true", help="跳过 OGV 视频转码")
    parser.add_argument("--no-manifest", action="store_true", help="不更新 manifest.json")
    args = parser.parse_args()

    SOURCE_DIR.mkdir(parents=True, exist_ok=True)
    PROCESSED_DIR.mkdir(parents=True, exist_ok=True)

    # 1. 提取源图留档与视频转码
    if not args.from_saved_sources:
        if not args.zip.exists():
            raise FileNotFoundError(f"未找到素材压缩包: {args.zip}")
        with zipfile.ZipFile(args.zip, "r") as zf:
            entries = _locate_zip_entries(zf)
            CARPENTER_RAW.write_bytes(zf.read(entries["carpenter_png"]))
            MINER_RAW.write_bytes(zf.read(entries["miner_png"]))
            if not args.skip_video:
                _transcode_to_ogv(zf.read(entries["carpenter_mp4"]), VIDEO_OUT)

        if not args.title_raw.exists():
            raise FileNotFoundError(f"未找到首页主视觉原画: {args.title_raw}")
        with Image.open(args.title_raw) as title_src:
            title_src.convert("RGB").save(TITLE_RAW, format="PNG", optimize=True)

    # 2. 女木匠静态图去星标并预缩放至 1920x1080
    with Image.open(CARPENTER_RAW) as raw_carpenter:
        cleaned_carpenter, star_alpha = _remove_carpenter_star_watermark(raw_carpenter)
        processed_carpenter = _prescale_lanczos(cleaned_carpenter, TARGET_SIZE)
        processed_carpenter.save(CARPENTER_STILL, format="PNG", optimize=True)

    # 3. 男矿工静态图预缩放至 1920x1080
    with Image.open(MINER_RAW) as raw_miner:
        processed_miner = _prescale_lanczos(raw_miner, TARGET_SIZE)
        processed_miner.save(MINER_STILL, format="PNG", optimize=True)

    # 4. 首页主视觉背景图预缩放至 1920x1080
    with Image.open(TITLE_RAW) as raw_title:
        processed_title = _prescale_lanczos(raw_title, TARGET_SIZE)
        processed_title.save(TITLE_BG, format="PNG", optimize=True)

    # 5. 更新 manifest.json 登记 display_px 与哈希
    if not args.no_manifest:
        manifest_entries = [
            {
                "id": "ui.loading.carpenter-still",
                "logical_id": "ui.loading.carpenter-still",
                "scenario": "ui",
                "category": "screen",
                "semantic": "loading-carpenter-still",
                "source": "assets/ui/source/loading-carpenter-raw.png",
                "source_path": "assets/ui/source/loading-carpenter-raw.png",
                "output": "assets/ui/processed/loading-carpenter-still.png",
                "runtime_path": "assets/ui/processed/loading-carpenter-still.png",
                "output_size": [TARGET_SIZE[0], TARGET_SIZE[1]],
                "display_px": [TARGET_SIZE[0], TARGET_SIZE[1]],
                "source_sha256": _sha256_file(CARPENTER_RAW),
                "output_sha256": _sha256_file(CARPENTER_STILL),
                "filter": "linear",
                "mipmaps": False,
            },
            {
                "id": "ui.loading.miner-still",
                "logical_id": "ui.loading.miner-still",
                "scenario": "ui",
                "category": "screen",
                "semantic": "loading-miner-still",
                "source": "assets/ui/source/loading-miner-raw.png",
                "source_path": "assets/ui/source/loading-miner-raw.png",
                "output": "assets/ui/processed/loading-miner-still.png",
                "runtime_path": "assets/ui/processed/loading-miner-still.png",
                "output_size": [TARGET_SIZE[0], TARGET_SIZE[1]],
                "display_px": [TARGET_SIZE[0], TARGET_SIZE[1]],
                "source_sha256": _sha256_file(MINER_RAW),
                "output_sha256": _sha256_file(MINER_STILL),
                "filter": "linear",
                "mipmaps": False,
            },
            {
                "id": "ui.title.screen-bg",
                "logical_id": "ui.title.screen-bg",
                "scenario": "ui",
                "category": "screen",
                "semantic": "title-screen-bg",
                "source": "assets/ui/source/title-screen-bg-raw.png",
                "source_path": "assets/ui/source/title-screen-bg-raw.png",
                "output": "assets/ui/processed/title-screen-bg.png",
                "runtime_path": "assets/ui/processed/title-screen-bg.png",
                "output_size": [TARGET_SIZE[0], TARGET_SIZE[1]],
                "display_px": [TARGET_SIZE[0], TARGET_SIZE[1]],
                "source_sha256": _sha256_file(TITLE_RAW),
                "output_sha256": _sha256_file(TITLE_BG),
                "filter": "linear",
                "mipmaps": False,
            },
        ]
        _update_manifest(manifest_entries)

    # 打印产出汇总供核验
    print(f"Watermark reverse-blend alpha: {star_alpha:.4f}")
    if VIDEO_OUT.exists():
        print(f"VIDEO: {VIDEO_OUT.relative_to(ROOT).as_posix()} ({VIDEO_OUT.stat().st_size / (1024 * 1024):.2f} MB)")
    for p in (CARPENTER_RAW, MINER_RAW, TITLE_RAW, CARPENTER_STILL, MINER_STILL, TITLE_BG):
        with Image.open(p) as check_im:
            print(
                f"IMAGE: {p.relative_to(ROOT).as_posix():<48s} "
                f"{check_im.width}x{check_im.height} {check_im.mode:<4s} "
                f"{p.stat().st_size / 1024:.1f} KB"
            )


if __name__ == "__main__":
    main()
