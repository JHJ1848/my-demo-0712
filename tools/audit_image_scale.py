#!/usr/bin/env python3
"""图片缩放审计工具：扫描 assets/ 下所有 PNG，推导运行时显示尺寸与缩放比例，执行分级审计。"""

from __future__ import annotations

import argparse
import json
import re
import sys
from pathlib import Path
from typing import Any, Dict, List, Optional, Tuple

from PIL import Image

# ==============================================================================
# 代码常量推导表 (Code Constant Derivation Table)
# 优先级低于 manifest.json，高于模式匹配规则。严格基于 src/ 代码只读提取。
# 格式: relative_path -> ([display_w, display_h], "文件:行号", "推导依据说明")
# ==============================================================================
CODE_DERIVATIONS: Dict[str, Tuple[List[int], str, str]] = {
    # 世界层：生产状态牌与标记图标（根因典型违规项）
    "assets/processed/common/selected.png": (
        [32, 32],
        "src/world/gather_mark_status_icon.gd:6,27",
        "ICON_WORLD_SIZE=32.0，中心旋转正方形绘制",
    ),
    "assets/ui/processed/production-status-stopped-v2.png": (
        [36, 54],
        "src/world/worksite_status_plate.gd:20,134",
        "target_bounds=54x54，源图1024x1536等比缩至36x54",
    ),
    "assets/ui/processed/production-status-operating-v2.png": (
        [36, 54],
        "src/world/worksite_status_plate.gd:19,134",
        "target_bounds=54x54，等比缩至36x54并旋转",
    ),
    "assets/ui/processed/production-status-frame-v2.png": (
        [194, 94],
        "src/world/worksite_status_plate.gd:21",
        "SELECTED_PANEL_WIDTH=194.0，高度按源图94px原样绘制",
    ),
    "assets/ui/processed/production-status-input-v2.png": (
        [24, 24],
        "src/world/worksite_status_plate.gd:149",
        "draw_texture 按原寸24x24绘制",
    ),
    "assets/ui/processed/production-status-output-v2.png": (
        [24, 24],
        "src/world/worksite_status_plate.gd:150",
        "draw_texture 按原寸24x24绘制",
    ),
    "assets/ui/processed/production-status-worker-v2.png": (
        [24, 24],
        "src/world/worksite_status_plate.gd:151",
        "draw_texture 按原寸24x24绘制",
    ),
    # 主场景独立建筑与道路
    "assets/processed/main/building/town-square.png": (
        [320, 320],
        "src/main.gd:184,2507",
        "footprint 10x10 -> (10+10)*16=320px宽等比",
    ),
    "assets/processed/main/building/lumberjack.png": (
        [168, 143],
        "src/main.gd:_anim_building_scale",
        "5x5 投影宽 160px，乘加工厂比例 1.05",
    ),
    "assets/processed/main/building/building_anim.png": (
        [128, 96],
        "src/main.gd:2528",
        "4x4建筑投影宽128px，单帧源图362x271.5等比",
    ),
    "assets/processed/main/road/road_tile.png": (
        [32, 16],
        "src/world/road_network.gd:21",
        "单格菱形宽32高16",
    ),
    # UI面板与贴纸组件
    "assets/ui/processed/panel_detail.png": (
        [382, 442],
        "src/ui/ui_theme.gd:21",
        "DETAIL_SIZE=Vector2(382, 442)",
    ),
    "assets/ui/processed/panel_build_tray_hd.png": (
        [1040, 128],
        "src/ui/hud_controller.gd:814",
        "底部托盘尺寸 tray_size=Vector2(1040, 128)",
    ),
    "assets/ui/processed/inspection_row_sticker_short.png": (
        [101, 36],
        "src/ui/inspection_panel.gd:21,23",
        "DETAIL_ROW_WIDTH=101.0, DETAIL_ROW_HEIGHT=36.0",
    ),
    "assets/ui/processed/inspection_row_sticker_long.png": (
        [204, 36],
        "src/ui/inspection_panel.gd:22,23",
        "DETAIL_LONG_ROW_WIDTH=204.0, DETAIL_ROW_HEIGHT=36.0",
    ),
    "assets/ui/processed/inspection_row_sticker_medium.png": (
        [150, 36],
        "src/ui/inspection_panel.gd:23",
        "中号贴纸估测宽150高36",
    ),
    "assets/ui/processed/scrollbar_bg_v.png": (
        [12, 100],
        "src/ui/ui_theme.gd:106",
        "custom_minimum_size=Vector2(12, 0)，宽度12px",
    ),
    "assets/ui/processed/resource-icon-frame.png": (
        [22, 22],
        "src/ui/hud_controller.gd:950",
        "资源栏图标外框 custom_minimum_size=Vector2(22, 22)",
    ),
    "assets/ui/processed/frame_avatar.png": (
        [48, 48],
        "src/ui/ui_theme.gd:22",
        "头像框标准设计尺寸 48x48",
    ),
    # 全屏启动首页背景与加载转场静态图（按 1920x1080 1:1 渲染）
    "assets/ui/processed/loading-carpenter-still.png": (
        [1920, 1080],
        "assets/processed/manifest.json",
        "女木匠加载转场同构图静态图 (1920x1080)",
    ),
    "assets/ui/processed/loading-miner-still.png": (
        [1920, 1080],
        "assets/processed/manifest.json",
        "男矿工加载转场静态图 (1920x1080)",
    ),
    "assets/ui/processed/title-screen-bg.png": (
        [1920, 1080],
        "assets/processed/manifest.json",
        "开拓者小镇启动首页主视觉背景图 (1920x1080)",
    ),
    # 系统光标
    "assets/ui/cursor_default.png": (
        [32, 32],
        "src/ui/mouse_pointer_manager.gd:44",
        "系统光标Lanczos缩放至32x32",
    ),
    "assets/ui/cursor_click.png": (
        [32, 32],
        "src/ui/mouse_pointer_manager.gd:44",
        "系统光标Lanczos缩放至32x32",
    ),
    "assets/ui/cursor_grab.png": (
        [32, 32],
        "src/ui/mouse_pointer_manager.gd:44",
        "系统光标Lanczos缩放至32x32",
    ),
}

# ==============================================================================
# 代码常量正则推导表 (Pattern Derivations)
# ==============================================================================
PATTERN_DERIVATIONS = [
    # 顶栏高清图标与世界状态牌微缩图标（按职责解耦）
    (
        re.compile(r"^assets/ui/processed/resource-icon-.*-sm\.png$"),
        [18, 18],
        "src/world/worksite_status_plate.gd:24",
        "RESOURCE_ICON_SIZE=18.0 (世界状态牌微缩资源图标)",
    ),
    (
        re.compile(r"^assets/ui/processed/resource-icon-[^/]+\.png$"),
        [51, 51],
        "src/ui/hud_controller.gd:49",
        "HUD顶部资源栏图标 (按 51x51 渲染)",
    ),
    (
        re.compile(r"^assets/ui/processed/icon-resource-[^/]+\.png$"),
        [18, 18],
        "src/world/worksite_status_plate.gd:24",
        "RESOURCE_ICON_SIZE=18.0",
    ),
    # 全局图标优先改造图标集（64x64 圆徽章与 48x48 2x 视网膜功能图标）
    (
        re.compile(r"^assets/ui/processed/icon-(?:settings|save-seal)\.png$"),
        [32, 32],
        "docs/rule/ui-style-assets.md:84-88",
        "拆自 button_shortcut_03 的 64x64 圆徽章（按 >=32x32 渲染）",
    ),
    (
        re.compile(
            r"^assets/ui/processed/icon-(?:cat-[^/]+|tech|warehouse|gather|recruit|lock|restart|town-star)\.png$"
        ),
        [24, 24],
        "docs/rule/ui-style-assets.md:84-88",
        "48x48 2x视网膜UI图标（按 24x24~36x36 渲染，缩放比>=0.5）",
    ),
    (
        re.compile(r"^assets/ui/processed/icon_resource[^/]*\.png$"),
        [28, 28],
        "src/ui/inspection_panel.gd:24",
        "DETAIL_ICON_SIZE=28.0",
    ),
    (
        re.compile(r"^assets/ui/processed/status_[^/]+\.png$"),
        [28, 28],
        "src/ui/inspection_panel.gd:461",
        "DETAIL_ICON_SIZE=28.0",
    ),
    # 快捷操作按钮与快捷键
    (
        re.compile(r"^assets/ui/processed/button_action[^/]*\.png$"),
        [111, 107],
        "src/ui/ui_theme.gd:23",
        "ACTION_SIZE=Vector2(111, 107)",
    ),
    (
        re.compile(r"^assets/ui/processed/button_shortcut[^/]*\.png$"),
        [64, 64],
        "src/ui/ui_theme.gd:22",
        "SHORTCUT_SIZE=Vector2(64, 64)",
    ),
    (
        re.compile(r"^assets/ui/processed/panel_task_card[^/]*\.png$"),
        [120, 108],
        "src/main.gd:1916",
        "BUILD_CARD_SIZE=120x108",
    ),
    (
        re.compile(r"^assets/ui/processed/panel_[^/]+\.png$"),
        [242, 350],
        "src/ui/ui_theme.gd:18",
        "TOP_RESOURCE_SIZE通用面板尺寸",
    ),
    # 工人待机与行走动画帧：高度 83px，宽度等比
    (
        re.compile(r"^assets/processed/main/role_anim/(?:back|front|idle)/\d+\.png$"),
        "role_anim",
        "src/main.gd:38-39,2488",
        "ROLE_HEIGHT_METERS * ROLE_VISUAL_SCALE * 16 = 83.2px",
    ),
]


def load_manifest_display_map(manifest_path: Path) -> Dict[str, Tuple[List[int], str]]:
    """加载 manifest.json 中登记的 display_px 字段（优先级 1）。"""
    display_map: Dict[str, Tuple[List[int], str]] = {}
    if not manifest_path.exists():
        return display_map

    with open(manifest_path, "r", encoding="utf-8") as f:
        data = json.load(f)

    for item in data.get("items", []) + data.get("worker_animation_frames", []):
        out_rel = item.get("output", "").replace("\\", "/")
        if "display_px" in item and len(item["display_px"]) == 2:
            display_map[out_rel] = (item["display_px"], f"manifest.json (id={item.get('id', '')})")

    for bg in data.get("backgrounds", []):
        out_rel = bg.get("output", "").replace("\\", "/")
        if "display_px" in bg and len(bg["display_px"]) == 2:
            display_map[out_rel] = (bg["display_px"], f"manifest.json (id={bg.get('id', '')})")

    return display_map


def audit_single_image(
    rel_path: str,
    full_path: Path,
    manifest_map: Dict[str, Tuple[List[int], str]],
) -> Dict[str, Any]:
    """对单张图片执行缩放比与分级推导。"""
    im = Image.open(full_path)
    src_w, src_h = im.size

    # 母图源库与备份目录免审（仅作母图归档保护，不属于运行时发布库）
    if rel_path.startswith("assets/source/") or rel_path.startswith("assets/ui/source/") or "backup_" in rel_path:
        return {
            "path": rel_path,
            "src_size": [src_w, src_h],
            "display_px": [src_w, src_h],
            "scale": 1.0,
            "tier": "OK(母图)",
            "ref": "母图源库免审归档 (assets/source/、assets/ui/source/ 或备份目录)",
            "layer": "源图库",
        }

    disp_px: Optional[List[int]] = None
    ref_info: str = ""

    # 优先级 1: manifest.json 明确登记的 display_px
    if rel_path in manifest_map:
        disp_px, ref_info = manifest_map[rel_path]

    # 优先级 2: 代码常量推导表 (精确路径)
    if disp_px is None and rel_path in CODE_DERIVATIONS:
        disp_px, loc, desc = CODE_DERIVATIONS[rel_path]
        ref_info = f"{loc} ({desc})"

    # 优先级 2 辅助: 正则模式匹配推导
    if disp_px is None:
        for pat, target, loc, desc in PATTERN_DERIVATIONS:
            if pat.match(rel_path):
                if target == "role_anim":
                    disp_h = 83
                    disp_w = max(1, int(round(83 * src_w / src_h)))
                    disp_px = [disp_w, disp_h]
                else:
                    disp_px = list(target)
                ref_info = f"{loc} ({desc})"
                break

    if disp_px is None:
        return {
            "path": rel_path,
            "src_size": [src_w, src_h],
            "display_px": None,
            "scale": None,
            "tier": "未知",
            "ref": "未在 manifest 或代码常量中找到显式显示尺寸",
            "layer": "未知",
        }

    disp_w, disp_h = disp_px
    scale_x = disp_w / src_w
    scale_y = disp_h / src_h
    scale = min(scale_x, scale_y)

    # 归属分层（UI 层 vs 世界层）
    if "assets/ui/" in rel_path or "/ui/" in rel_path:
        layer = "UI层"
    else:
        layer = "世界层"

    # 分级规则 (docs/rule/image-scaling-quality.md)
    if scale >= 0.5:
        tier = "OK"
    elif scale >= 0.25:
        tier = "需预缩放"
    else:
        tier = "违规"

    return {
        "path": rel_path,
        "src_size": [src_w, src_h],
        "display_px": [disp_w, disp_h],
        "scale": round(scale, 4),
        "tier": tier,
        "ref": ref_info,
        "layer": layer,
    }


def run_audit(root: Path) -> List[Dict[str, Any]]:
    """扫描 assets/ 下所有 PNG 并执行全量审计。"""
    manifest_path = root / "assets/processed/manifest.json"
    manifest_map = load_manifest_display_map(manifest_path)

    all_png_files = sorted(list((root / "assets").rglob("*.png")))
    records: List[Dict[str, Any]] = []

    for p in all_png_files:
        rel_path = p.relative_to(root).as_posix()
        record = audit_single_image(rel_path, p, manifest_map)
        records.append(record)

    return records


def print_summary(records: List[Dict[str, Any]]) -> None:
    """输出终端高密度纯文本审计结果。"""
    total = len(records)
    tier_counts: Dict[str, int] = {}
    for r in records:
        tier = r["tier"]
        tier_counts[tier] = tier_counts.get(tier, 0) + 1

    ok_count = tier_counts.get("OK", 0)
    prescale_count = tier_counts.get("需预缩放", 0)
    violation_count = tier_counts.get("违规", 0)
    source_count = tier_counts.get("OK(母图)", 0)
    unknown_count = tier_counts.get("未知", 0)

    print("=" * 80)
    print("图片缩放画质审计汇总 (docs/rule/image-scaling-quality.md)")
    print("=" * 80)
    print(f"总位图数量: {total}")
    print(f"  OK (比例 >= 0.5 发布库):  {ok_count} ({ok_count/total*100:.1f}%)")
    print(f"  需预缩放 (0.25 <= 比例 < 0.5): {prescale_count} ({prescale_count/total*100:.1f}%)")
    print(f"  违规 (比例 < 0.25):       {violation_count} ({violation_count/total*100:.1f}%)")
    print(f"  母图源库免审归档:         {source_count} ({source_count/total*100:.1f}%)")
    print(f"  未知 (未推导显示尺寸):    {unknown_count} ({unknown_count/total*100:.1f}%)")
    print("=" * 80)

    # 违规清单 (TOP)
    violations = [r for r in records if r["tier"] == "违规"]
    violations.sort(key=lambda x: x["scale"] if x["scale"] is not None else 1.0)

    print(f"\n[违规项 TOP 清单] (共 {len(violations)} 项，必须离线预缩放):")
    header = f"{'资源路径':<48} | {'源尺寸':<11} | {'目标尺寸':<11} | {'缩放比':<8} | {'分层':<6}"
    print(header)
    print("-" * len(header))
    for v in violations:
        src_str = f"{v['src_size'][0]}x{v['src_size'][1]}"
        disp_str = f"{v['display_px'][0]}x{v['display_px'][1]}"
        scale_str = f"{v['scale']:.4f} (1:{1/v['scale']:.1f})"
        print(f"{v['path']:<48} | {src_str:<11} | {disp_str:<11} | {scale_str:<8} | {v['layer']:<6}")

    # 未知项概览
    unknowns = [r for r in records if r["tier"] == "未知"]
    print(f"\n[未知项概览] (共 {len(unknowns)} 项，主要为源图素材与生成源):")
    dir_summary: Dict[str, int] = {}
    for u in unknowns:
        parts = u["path"].split("/")
        d = "/".join(parts[:2])
        dir_summary[d] = dir_summary.get(d, 0) + 1
    for d, c in sorted(dir_summary.items()):
        print(f"  {d}: {c} 项")


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--root", type=Path, default=Path("."), help="项目仓库根目录")
    parser.add_argument("--json", action="store_true", help="以 JSON 格式输出完整审计记录")
    args = parser.parse_args()

    root = args.root.resolve()
    records = run_audit(root)

    if args.json:
        print(json.dumps(records, indent=2, ensure_ascii=False))
    else:
        print_summary(records)


if __name__ == "__main__":
    main()
