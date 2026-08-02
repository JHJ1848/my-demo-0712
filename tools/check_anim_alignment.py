"""Analyze each frame's content bounding box relative to its frame cell.
For correct alignment, every frame's content center-x should be at frame_w/2
and content bottom-y should be at the same row-relative position."""
from PIL import Image

img = Image.open('assets/processed/main/building/building_anim.png').convert("RGBA")
w, h = img.size
cols, rows = 4, 2
fw, fh = w // cols, h // rows

print(f"Spritesheet: {w}x{h}  |  Grid: {cols}x{rows}  |  Frame: {fw}x{fh}")
print(f"Frame center-x should be: {fw/2:.0f}  |  Bottom-y anchor should be consistent\n")

for r in range(rows):
    for c in range(cols):
        idx = r * cols + c
        left, upper = c * fw, r * fh
        frame = img.crop((left, upper, left + fw, upper + fh))
        bbox = frame.getbbox()
        if bbox:
            cx = (bbox[0] + bbox[2]) / 2.0
            by = bbox[3]
            print(f"  Frame {idx} (row={r} col={c}):  bbox={bbox}  "
                  f"content_w={bbox[2]-bbox[0]}  content_h={bbox[3]-bbox[1]}  "
                  f"center_x={cx:.1f} (off={cx - fw/2:.1f})  bottom_y={by} (off={by - fh})")
        else:
            print(f"  Frame {idx}: EMPTY")
