"""Run Blender with -b --factory-startup -P this-file -- EMPTY_OUTPUT_DIR."""
import math
import sys
from pathlib import Path

import bpy
from mathutils import Vector

out = Path(sys.argv[sys.argv.index("--") + 1]).resolve()
out.mkdir(exist_ok=True, parents=True)
if any(out.iterdir()):
    raise ValueError("Use an empty sample directory")

bpy.ops.wm.read_factory_settings(use_empty=True)
scene = bpy.context.scene
bpy.ops.object.armature_add(location=(0, 0, 0.55))
rig = bpy.context.object
bone = rig.pose.bones[0]
bone.rotation_mode = "XYZ"
for frame, tilt in [(1, -0.12), (2, 0.12)]:
    bone.rotation_euler.y = tilt
    bone.rotation_euler.x = tilt
    bone.keyframe_insert(data_path="rotation_euler", frame=frame)
rig.animation_data.action.name = "idle-test"


def part(name, center, size, follows_bone):
    bpy.ops.mesh.primitive_cube_add(size=1, location=center)
    obj = bpy.context.object
    obj.name = name
    obj.dimensions = size
    if follows_bone:
        # Rigid pieces isolate action reuse from production skin-weight quality.
        group = obj.vertex_groups.new(name=bone.name)
        group.add(range(len(obj.data.vertices)), 1, "REPLACE")
        modifier = obj.modifiers.new("Shared rig", "ARMATURE")
        modifier.object = rig
    return obj


legs = [part("boot", (x, 0, 0.3), (0.23, 0.35, 0.6), False) for x in (-0.19, 0.19)]
body = part("coat", (0, 0, 0.94), (0.72, 0.45, 0.8), True)
head = part("head", (0, 0, 1.53), (0.47, 0.43, 0.45), True)
hat = part("brim", (0, 0, 1.75), (0.8, 0.65, 0.1), True)
bpy.ops.object.camera_add(location=(3, -5, 3))
camera = bpy.context.object
camera.rotation_euler = (Vector((0, 0, 0.95)) - camera.location).to_track_quat("-Z", "Y").to_euler()
camera.data.type = "ORTHO"
camera.data.ortho_scale = 2.6
scene.camera = camera
scene.render.engine = "CYCLES"
scene.cycles.samples = 2
scene.world = bpy.data.worlds.new("Studio")
scene.world.use_nodes = True
scene.world.node_tree.nodes.get("Background").inputs[0].default_value = (1, 1, 1, 1)
scene.render.film_transparent = True
scene.render.resolution_x = scene.render.resolution_y = 96
scene.render.resolution_percentage = 100
material = bpy.data.materials.new("Work coat")
body.data.materials.append(material)
lines = ['[gd_scene format=3]', '']
for variant, color in [('miner', (0.8, 0.23, 0.04, 1)), ('clerk', (0.05, 0.4, 0.6, 1))]:
    material.diffuse_color = color
    hat.hide_render = variant == "clerk"
    for frame in (1, 2):
        scene.frame_set(frame)
        key = variant + str(frame)
        scene.render.filepath = str(out / (key + ".png"))
        bpy.ops.render.render(write_still=True)
        lines.append(f'[ext_resource type="Texture2D" path="res://{key}.png" id="{key}"]')
for variant in ("miner", "clerk"):
    frames = ", ".join('{"duration": 1.0, "texture": ExtResource("' + variant + str(i) + '")}' for i in (1, 2))
    lines += ['', f'[sub_resource type="SpriteFrames" id="{variant}"]',
              'animations = [{"frames": [' + frames + '], "loop": true, "name": &"idle", "speed": 2.0}]']
lines += ['', '[node name="Preview" type="Node2D"]']
for x, variant in [(60, "miner"), (160, "clerk")]:
    lines += ['', f'[node name="{variant}" type="AnimatedSprite2D" parent="."]',
              f'position = Vector2({x}, 56)', f'sprite_frames = SubResource("{variant}")',
              'animation = &"idle"', 'autoplay = "idle"']
(out / "preview.tscn").write_text("\n".join(lines), encoding="utf-8")
(out / "project.godot").write_text('config_version=5\n[application]\nrun/main_scene="res://preview.tscn"\n[display]\nwindow/size/viewport_width=220\nwindow/size/viewport_height=112\n[rendering]\nrenderer/rendering_method="gl_compatibility"\n', encoding="utf-8")
