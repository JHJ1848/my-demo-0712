"""将矿区图库裁成可直接挂载的透明 PNG；保留非纯白的接地阴影。"""
from pathlib import Path
from PIL import Image, ImageChops


ROOT = Path(__file__).resolve().parents[3]
OUTPUT = ROOT / "assets" / "processed" / "mine"


def crop_sprite(source: str, cell: tuple[int, int], name: str) -> None:
    image = Image.open(ROOT / source).convert("RGBA")
    columns, rows = 4, 3
    width, height = image.size
    column, row = cell
    tile = image.crop((column * width // columns, row * height // rows, (column + 1) * width // columns, (row + 1) * height // rows))
    rgb = tile.convert("RGB")
    # 近白背景转透明，较深的地面阴影不会被清掉。
    alpha = Image.eval(ImageChops.invert(ImageOps.grayscale(rgb)), lambda value: 0 if value < 42 else min(255, (value - 42) * 6))
    tile.putalpha(alpha)
    bbox = alpha.getbbox()
    if bbox is None:
        raise RuntimeError(f"{source} 的 {cell} 没有可用像素")
    # 多裁两像素，避免削掉接地阴影的柔边。
    left, top, right, bottom = bbox
    bbox = (max(0, left - 2), max(0, top - 2), min(tile.width, right + 2), min(tile.height, bottom + 2))
    tile.crop(bbox).save(OUTPUT / name)


if __name__ == "__main__":
    from PIL import ImageOps
    OUTPUT.mkdir(parents=True, exist_ok=True)
    crop_sprite("assets/building/building-mine.png", (1, 0), "mine_sorter.png")
    crop_sprite("assets/road/road-mine.png", (0, 0), "mine_road.png")
    crop_sprite("assets/role/role-mine.png", (0, 0), "mine_worker.png")
    crop_sprite("assets/decoration/decoration-mine.png", (0, 0), "mine_rock.png")
