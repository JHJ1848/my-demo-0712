"""Normalize spritesheet: align all frames to a common bottom-center anchor.
Each frame's visible content is repositioned so that:
  - center_x aligns to frame_w / 2
  - bottom_y aligns to a consistent target (max bottom_y across all frames)
"""
from PIL import Image
import shutil

SRC = 'assets/processed/main/building/building_anim.png'
BACKUP = 'assets/processed/main/building/building_anim_backup.png'

shutil.copy2(SRC, BACKUP)
print(f"Backup saved to {BACKUP}")

img = Image.open(SRC).convert("RGBA")
w, h = img.size
cols, rows = 4, 2
fw, fh = w // cols, h // rows

# Pass 1: compute each frame's content center_x and bottom_y
frames = []
for r in range(rows):
    for c in range(cols):
        left, upper = c * fw, r * fh
        frame = img.crop((left, upper, left + fw, upper + fh))
        bbox = frame.getbbox()
        cx = (bbox[0] + bbox[2]) / 2.0
        by = bbox[3]
        frames.append({"row": r, "col": c, "frame": frame, "bbox": bbox, "cx": cx, "by": by})
        print(f"  Frame {r*cols+c}: cx={cx:.1f}  by={by}")

# Target anchor: frame center horizontally, maximum bottom_y vertically
target_cx = fw / 2.0
target_by = max(f["by"] for f in frames)
print(f"\nTarget: cx={target_cx:.1f}  by={target_by}")

# Pass 2: rebuild spritesheet with shifted content
out = Image.new("RGBA", (w, h), (0, 0, 0, 0))
for i, f in enumerate(frames):
    dx = int(round(target_cx - f["cx"]))
    dy = int(round(target_by - f["by"]))
    shifted = Image.new("RGBA", (fw, fh), (0, 0, 0, 0))
    # Paste content with offset; PIL clips automatically
    shifted.paste(f["frame"], (dx, dy))
    col, row = f["col"], f["row"]
    out.paste(shifted, (col * fw, row * fh))
    print(f"  Frame {i}: shift dx={dx} dy={dy}")

out.save(SRC)
print(f"\nNormalized spritesheet saved to {SRC}")

# Verify
verify = Image.open(SRC).convert("RGBA")
print("\nVerification:")
for r in range(rows):
    for c in range(cols):
        left, upper = c * fw, r * fh
        frame = verify.crop((left, upper, left + fw, upper + fh))
        bbox = frame.getbbox()
        if bbox:
            cx = (bbox[0] + bbox[2]) / 2.0
            by = bbox[3]
            print(f"  Frame {r*cols+c}: cx={cx:.1f} (off={cx-target_cx:.1f})  by={by} (off={by-target_by})")
