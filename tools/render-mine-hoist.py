"""blender -b assets/building/underground-mine/mine-hoist.blend -P tools/render-mine-hoist.py -- STAGE"""
from pathlib import Path
import sys

import bpy

out = Path(sys.argv[-1])
out.mkdir(parents=True, exist_ok=True)
scene = bpy.context.scene
rig = next(obj for obj in scene.objects if obj.type == "ARMATURE")
assert rig.animation_data.action.name == "Hoist cycle"
for index in range(16):
    scene.frame_set(index + 1)
    scene.render.filepath = str(out / f"{index:02}.png")
    bpy.ops.render.render(write_still=True)
