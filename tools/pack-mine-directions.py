"""Pack Blender's fixed-camera frames and the two native mine card sizes."""
import sys
from pathlib import Path

from PIL import Image
from prepare_hud_thumbnails import ROOT, TIERS, fitBuilding
from prescale_images import alpha_bleed


def pack(stage):
    dest = ROOT / "assets/processed/mine/foundation"
    for ore in ("stone", "iron", "coal"):
        for q in range(4):
            if q == 2 and ore != "stone":
                continue  # Neither the skip nor the stockpile is visible from behind.
            name = ore + "-mine" + (f"-r{90*q}" if q else "")
            sheet = Image.new("RGBA", (2560, 640))
            for i in range(16):
                suffix = "-half" if i % 2 else ""
                source = Image.open(stage / f"{ore}-{q}-{i // 2}{suffix}.png").convert("RGBa")
                frame = alpha_bleed(source.resize((320, 320), Image.Resampling.LANCZOS).convert("RGBA"))
                sheet.paste(frame, (320*(i % 8), 320*(i // 8)))
                if i == 0:
                    frame.save(dest / f"{name}.png")
            sheet.save(dest / f"{name}-working.png")
    front = Image.open(dest / "stone-mine.png")
    front = front.crop(front.getchannel("A").getbbox())
    for tier, size, pad, _, _ in TIERS:
        card = alpha_bleed(fitBuilding(front, size, pad))
        card.save(ROOT / f"assets/ui/processed/build-tray/building-10-{tier}.png")


if __name__ == "__main__":
    pack(Path(sys.argv[1]))
