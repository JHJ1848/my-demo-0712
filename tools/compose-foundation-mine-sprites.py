#!/usr/bin/env python3
"""旧红瓦矿井复刻。正式蓝瓦矿井由 render/pack-mine-directions.py 构建。"""

from pathlib import Path
from PIL import Image, ImageChops, ImageDraw

from prescale_images import alpha_bleed, compute_prescale_steps


ROOT = Path(__file__).resolve().parents[1]
# 高清透明母图（已完成白底抠图、内部井架镂空与白底去色溢）
BASE_HD = ROOT / "assets/source/main/building/underground-mine.png"
ICONS = ROOT / "assets/source/ui"
OUTPUT_MINE = ROOT / "assets/source/main/building/legacy-mine"
OUTPUT_MAIN = OUTPUT_MINE

# 2x 世界渲染清晰度目标尺寸 (宽度 320px，高度等比取偶数以满足 display_px 精确半整除)
OUTPUT_WIDTH = 320
# 高清母图 (1014x938) 矿车车斗开口内沿对齐参数，按各矿料图标纵横比微调使堆叠高度一致饱满
CARGO_SPECS = {
    "stone": {"icon": "stone", "center_x": 674, "bottom": 626, "width": 162},
    "iron": {"icon": "iron-ore", "center_x": 674, "bottom": 632, "width": 148},
    "coal": {"icon": "coal", "center_x": 674, "bottom": 630, "width": 152},
}


def resize_sprite(sprite: Image.Image, target_size: tuple[int, int]) -> Image.Image:
    """使用预乘 Alpha 分步 Lanczos 降采样并做 alpha_bleed，避免透明像素参与插值产生白边或黑边。"""
    sprite = alpha_bleed(sprite)
    premult = sprite.convert("RGBa")
    for step in compute_prescale_steps(premult.size, target_size):
        premult = premult.resize(step, Image.Resampling.LANCZOS)
    return alpha_bleed(premult.convert("RGBA"))


def main() -> None:
    """在高清母图上合成车斗矿料，并统一烘焙输出 320px 宽的四张世界贴图。"""
    with Image.open(BASE_HD) as source:
        base = source.convert("RGBA")

    # 目标高度等比取偶数
    target_height = round(base.height * OUTPUT_WIDTH / base.width)
    if target_height % 2 != 0:
        target_height += 1
    target_size = (OUTPUT_WIDTH, target_height)

    # 矿车车斗前挡板与左右铁框遮挡多边形（前框内沿折线 (592,550)->(696,616)->(758,576) 以下填 0 遮挡矿物下半截）
    rim = Image.new("L", base.size, 255)
    draw_rim = ImageDraw.Draw(rim)
    front_poly = [
        (540, 510),
        (592, 550),
        (696, 616),
        (758, 576),
        (805, 548),
        (820, 548),
        (820, 760),
        (540, 760),
    ]
    draw_rim.polygon(front_poly, fill=0)

    OUTPUT_MINE.mkdir(parents=True, exist_ok=True)
    OUTPUT_MAIN.mkdir(parents=True, exist_ok=True)

    # 1. 烘焙基础空车版 item-011.png (320xH)
    base_320 = resize_sprite(base, target_size)
    base_320.save(OUTPUT_MAIN / "item-011.png", optimize=True)
    print(f"Baked {OUTPUT_MAIN / 'item-011.png'}: {base_320.size}")

    # 2. 烘焙三矿种变体石材、铁矿、煤炭 (320xH)
    for mine, spec in CARGO_SPECS.items():
        with Image.open(ICONS / f"resource-icon-{spec['icon']}.png") as source:
            cargo = source.convert("RGBA")
        cargo_bbox = cargo.getchannel("A").getbbox()
        cargo_cropped = cargo.crop(cargo_bbox)
        cargo_w = spec["width"]
        cargo_h = round(cargo_cropped.height * cargo_w / cargo_cropped.width)
        cargo_scaled = cargo_cropped.convert("RGBa").resize((cargo_w, cargo_h), Image.Resampling.LANCZOS).convert("RGBA")

        position = (spec["center_x"] - cargo_w // 2, spec["bottom"] - cargo_h)
        right, bottom = position[0] + cargo_w, position[1] + cargo_h
        rim_crop = rim.crop((*position, right, bottom))
        cargo_scaled.putalpha(ImageChops.multiply(cargo_scaled.getchannel("A"), rim_crop))

        variant = base.copy()
        variant.alpha_composite(cargo_scaled, position)
        variant_320 = resize_sprite(variant, target_size)
        variant_path = OUTPUT_MINE / f"{mine}-mine.png"
        variant_320.save(variant_path, optimize=True)
        print(f"Baked {variant_path}: {variant_320.size}")


if __name__ == "__main__":
    main()
