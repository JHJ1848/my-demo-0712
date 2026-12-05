"""Blender: blender -b miner-humanoid-v1.blend -P render-worker-sprites.py -- STAGING"""
import math
import sys
from pathlib import Path

import bpy
from mathutils import Vector

out = Path(sys.argv[-1])
out.mkdir(parents=True, exist_ok=False)
scene = bpy.context.scene
rig = bpy.data.objects["Humanoid.v1"]
target = Vector((0, 0, 0.56))
camera_ray = Vector((1, -1, 1)).normalized()
bpy.ops.object.camera_add(location=target + camera_ray * 5)
camera = bpy.context.object
camera.rotation_euler = (-camera_ray).to_track_quat("-Z", "Y").to_euler()
camera.data.type = "ORTHO"
camera.data.ortho_scale = 1.46
scene.camera = camera
# World-space sun, 45 degrees above ground, on camera-left. Only the actor turns.
bpy.ops.object.light_add(type="SUN")
sun = bpy.context.object
sun.rotation_euler = Vector((0, 1, -1)).to_track_quat("-Z", "Y").to_euler()
sun.data.energy = 3
sun.data.angle = math.radians(12)
scene.world = bpy.data.worlds.new("Neutral fill")
scene.world.use_nodes = True
next(node for node in scene.world.node_tree.nodes if node.type == "BACKGROUND").inputs[0].default_value = (0.45, 0.45, 0.45, 1)
scene.render.engine = "CYCLES"
scene.cycles.samples = 12
scene.cycles.seed = 0
scene.render.film_transparent = True
scene.view_settings.view_transform = "AgX"
scene.render.resolution_x = scene.render.resolution_y = 192
scene.render.resolution_percentage = 100
actions = [
    ("idle", "idle", 8, 90), ("idle-left", "idle", 8, 0),
    ("front", "walk", 9, 90), ("front-left", "walk", 9, 0),
    ("back", "walk", 9, -90), ("back-right", "walk", 9, 180),
]
if "--idle-eight" in sys.argv:
    # The approved yaw 90 and 0 banks are reused by the packer.
    actions = [(f"idle-{row}", "idle", 8, yaw) for row, yaw in enumerate(
        (45, 90, 135, 180, 225, 270, 315, 0)) if row not in (1, 7)]
for name, action, count, yaw in actions:
    rig.animation_data.action = bpy.data.actions[action]
    rig.rotation_euler.z = math.radians(yaw)
    (out / name).mkdir()
    for i in range(count):
        time = 1 + 24 * i / count
        scene.frame_set(int(time), subframe=time % 1)
        scene.render.filepath = str(out / name / f"{i+1:03}.png")
        bpy.ops.render.render(write_still=True)
