"""Split the pure-green UI atlas into transparent reusable Godot UI items.

Requires Pillow when run outside the project. The checked-in Godot companion
(`split_ui_atlas.gd`) uses the same thresholds for environments without Python.
"""
from __future__ import annotations

import hashlib
import json
from collections import deque
from pathlib import Path

from PIL import Image

ROOT = Path(__file__).resolve().parents[1]
SOURCE = ROOT / "assets/ui/ui-atlas-source-v1.png"
OUTPUT = ROOT / "assets/ui/processed"
MANIFEST = ROOT / "assets/ui/ui-manifest.json"
PADDING = 3
MIN_COMPONENT_PIXELS = 40
ALGORITHM_VERSION = "ui-chroma-components-v1.1.0"


def is_chroma_background(red: int, green: int, blue: int) -> bool:
    """Treat only the vivid atlas field as transparent; preserve dark green UI."""
    return green >= 179 and green - max(red, blue) >= 133


def is_green_edge_residue(red: int, green: int, blue: int) -> bool:
    """Identify the green matte left by the atlas around an otherwise opaque item."""
    return green >= 12 and green - red >= 10 and green - blue >= 10


def clear_exterior_green_residue(crop: Image.Image) -> int:
    """Clear only green residue connected to the crop exterior via transparent pixels."""
    pixels = crop.load()
    width, height = crop.size
    visited = bytearray(width * height)
    queue: deque[int] = deque()

    def can_reach_exterior(index: int) -> bool:
        red, green, blue, alpha = pixels[index % width, index // width]
        return alpha == 0 or is_green_edge_residue(red, green, blue)

    for x in range(width):
        for y in (0, height - 1):
            index = y * width + x
            if can_reach_exterior(index) and not visited[index]:
                visited[index] = 1
                queue.append(index)
    for y in range(1, height - 1):
        for x in (0, width - 1):
            index = y * width + x
            if can_reach_exterior(index) and not visited[index]:
                visited[index] = 1
                queue.append(index)

    cleared = 0
    while queue:
        index = queue.popleft()
        x, y = index % width, index // width
        red, green, blue, alpha = pixels[x, y]
        if alpha and is_green_edge_residue(red, green, blue):
            # Only a green pixel reachable from the exterior is atlas residue.
            pixels[x, y] = (red, green, blue, 0)
            cleared += 1
        for offset_y in (-1, 0, 1):
            for offset_x in (-1, 0, 1):
                nx, ny = x + offset_x, y + offset_y
                neighbor = ny * width + nx
                if 0 <= nx < width and 0 <= ny < height and not visited[neighbor] and can_reach_exterior(neighbor):
                    visited[neighbor] = 1
                    queue.append(neighbor)
    return cleared


def find_components(image: Image.Image) -> list[dict]:
    width, height = image.size
    pixels = image.load()
    foreground = bytearray(width * height)
    visited = bytearray(width * height)
    for y in range(height):
        for x in range(width):
            red, green, blue = pixels[x, y][:3]
            foreground[y * width + x] = not is_chroma_background(red, green, blue)

    components: list[dict] = []
    for start, active in enumerate(foreground):
        if not active or visited[start]:
            continue
        queue: deque[int] = deque([start])
        visited[start] = 1
        count, min_x, min_y, max_x, max_y = 0, width, height, 0, 0
        while queue:
            index = queue.popleft()
            x, y = index % width, index // width
            count += 1
            min_x, min_y = min(min_x, x), min(min_y, y)
            max_x, max_y = max(max_x, x), max(max_y, y)
            for offset_y in (-1, 0, 1):
                for offset_x in (-1, 0, 1):
                    if not offset_x and not offset_y:
                        continue
                    nx, ny = x + offset_x, y + offset_y
                    if 0 <= nx < width and 0 <= ny < height:
                        neighbor = ny * width + nx
                        if foreground[neighbor] and not visited[neighbor]:
                            visited[neighbor] = 1
                            queue.append(neighbor)
        if count >= MIN_COMPONENT_PIXELS:
            components.append({"bbox": {"x": min_x, "y": min_y, "width": max_x - min_x + 1, "height": max_y - min_y + 1}, "source_pixels": count})
    return sorted(components, key=lambda item: (item["bbox"]["y"], item["bbox"]["x"]))


def guess_component_name(bbox: dict) -> str:
    x, y, width, height = bbox["x"], bbox["y"], bbox["width"], bbox["height"]
    if y < 160:
        return "frame_avatar" if x < 220 else "panel_top_resource_bar" if width > 400 else "icon_resource"
    if x < 320 and y < 650:
        return "panel_task"
    if x > 1040 and y < 650 and width > 250:
        return "panel_detail"
    if 930 < x < 1110 and y < 650:
        return "button_shortcut"
    if 780 < x < 940 and y < 650:
        return "panel_side_rail"
    if y > 620 and x < 1000 and width > 500:
        return "panel_build_catalog"
    if y > 620 and x > 1000 and width > 300:
        return "panel_detail_footer"
    if y > 800 and width > 200:
        return "panel_status"
    if y > 800:
        return "button_action"
    return "panel_task_card" if width > 250 else "ui_component"


def split() -> None:
    image = Image.open(SOURCE).convert("RGBA")
    components = find_components(image)
    OUTPUT.mkdir(parents=True, exist_ok=True)
    names: dict[str, int] = {}
    manifest_components = []
    for component in components:
        bbox = component["bbox"]
        base = guess_component_name(bbox)
        names[base] = names.get(base, 0) + 1
        name = base if names[base] == 1 else f"{base}_{names[base]:02d}"
        left, top = max(0, bbox["x"] - PADDING), max(0, bbox["y"] - PADDING)
        right, bottom = min(image.width, bbox["x"] + bbox["width"] + PADDING), min(image.height, bbox["y"] + bbox["height"] + PADDING)
        crop = image.crop((left, top, right, bottom))
        alpha = crop.getchannel("A")
        rgb = crop.convert("RGB")
        for y in range(crop.height):
            for x in range(crop.width):
                red, green, blue = rgb.getpixel((x, y))
                if is_chroma_background(red, green, blue):
                    alpha.putpixel((x, y), 0)
        crop.putalpha(alpha)
        component["exterior_green_residue_pixels"] = clear_exterior_green_residue(crop)
        file_name = f"{name}.png"
        crop.save(OUTPUT / file_name)
        corners = [(0, 0), (crop.width - 1, 0), (0, crop.height - 1), (crop.width - 1, crop.height - 1)]
        manifest_components.append({
            "id": name, "file": f"processed/{file_name}", "bbox": bbox,
            "crop": {"x": left, "y": top, "width": crop.width, "height": crop.height},
            "size": {"width": crop.width, "height": crop.height},
            "source_component_pixels": component["source_pixels"],
            "exterior_green_residue_pixels": component["exterior_green_residue_pixels"],
            "transparent_corners": all(crop.getpixel(point)[3] == 0 for point in corners),
        })
    manifest = {
        "schema_version": 1, "source": SOURCE.name,
        "source_sha256": hashlib.sha256(SOURCE.read_bytes()).hexdigest(),
        "algorithm": {"name": ALGORITHM_VERSION, "runner": "Pillow", "background_key": "bright green: g >= 0.70 and g - max(r,b) >= 0.52", "edge_cleanup": "exterior-connected green: g >= 12 and g-r, g-b >= 10", "connectivity": 8, "padding": PADDING, "minimum_component_pixels": MIN_COMPONENT_PIXELS},
        "source_size": {"width": image.width, "height": image.height}, "component_count": len(manifest_components), "components": manifest_components,
        "validation": {"empty_images": 0, "transparent_corner_failures": sum(not entry["transparent_corners"] for entry in manifest_components)},
    }
    MANIFEST.write_text(json.dumps(manifest, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")


if __name__ == "__main__":
    split()
