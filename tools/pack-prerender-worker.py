"""Pack the 192 px Blender renders into the existing worker animation directories."""
import hashlib
import json
import sys
from pathlib import Path

from PIL import Image, ImageOps

stage, model = map(Path, sys.argv[1:3])
root = Path(__file__).resolve().parents[1]
dest = root / "assets/processed/main/role_anim"
actor = sys.argv[3] if len(sys.argv) > 3 else "worker"
assert actor in ("worker", "female-worker")
if actor == "female-worker":
    dest = dest / actor
actions = {"idle": 8, "idle-left": 8, "front": 9, "front-left": 9, "back": 9, "back-right": 9}
source_hash = hashlib.sha256(model.read_bytes()).hexdigest()
records = []
for action, count in actions.items():
    files = sorted((stage / action).glob("*.png"))
    assert len(files) == count
    (dest / action).mkdir(parents=True, exist_ok=True)
    frames = []
    for file in files:
        source = Image.open(file).convert("RGBA")
        assert source.size == (192, 192)
        # Premultiplied filtering preserves antialiased edges. All poses use one ground pivot.
        frame = source.convert("RGBa").resize((96, 96), Image.Resampling.LANCZOS).convert("RGBA")
        box = (12, 6, 84, 90)
        left, top, right, bottom = frame.getchannel("A").getbbox()
        assert left >= box[0] and top >= box[1] and right <= box[2] and bottom <= box[3]
        frame = frame.crop(box)
        # These three banks are unmirrored by the existing Godot flip_h on display.
        if action in ("idle-left", "front-left", "back-right"):
            frame = ImageOps.mirror(frame)
        output = dest / action / file.name
        frame.save(output)
        digest = hashlib.sha256(output.read_bytes()).hexdigest()
        rel = output.relative_to(root).as_posix()
        frames.append({"index": len(frames)+1, "path": "res://"+rel, "output_sha256": digest})
        records.append({"id": f"main.{actor}.{action}.{file.stem}", "output": rel, "display_px": [36, 42], "sha256": digest})
    if action == "idle":
        info = dict(schema_version=2, actor=actor, action=action, fps=4, loop=True, frame_count=count,
                    source={"file":model.name,"sha256":source_hash}, processing={"output_frame_size":[72,84],"pivot_px":[36,72.07]},frames=frames)
        (dest / action / "idle-animation.json").write_text(json.dumps(info,indent=2)+"\n",encoding="utf-8")
manifest = root / "assets/processed/manifest.json"
content = json.loads(manifest.read_text(encoding="utf-8"))
content["worker_animation_frames"] = [r for r in content.get("worker_animation_frames", []) if not r["id"].startswith(f"main.{actor}.")] + records
manifest.write_text(json.dumps(content,ensure_ascii=False,indent=2)+"\n",encoding="utf-8")
