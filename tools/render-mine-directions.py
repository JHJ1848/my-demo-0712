"""Blender -b mine-motion.blend -P tools/render-mine-directions.py -- OUT [preview|resume]."""
import math
import sys
from pathlib import Path

import bpy
from mathutils import Matrix, Vector

args = sys.argv[sys.argv.index("--") + 1:]
out = Path(args[0]).resolve()
out.mkdir(parents=True, exist_ok=True)
scene = bpy.context.scene
scene.frame_set(33)
pivot = bpy.data.objects.new("ground rotation", None)
scene.collection.objects.link(pivot)
for obj in list(scene.objects):
    if obj != pivot and not obj.parent and obj.type in ("MESH", "EMPTY"):
        obj.parent = pivot

# A second end wheel follows the same drive shaft, visible from the opposite bank.
wheel = bpy.data.objects["wheel"]
end = bpy.data.objects.new("return wheel", None)
scene.collection.objects.link(end)
end.parent = pivot
end.location = (-2.60, wheel.location.y, wheel.location.z)
end.scale = (-1, 0.76, 0.76)
end.animation_data_create().action = wheel.animation_data.action
end.animation_data.action_slot = wheel.animation_data.action_slot
for part in wheel.children:
    copy = part.copy()
    scene.collection.objects.link(copy)
    copy.parent = end

# Match the surface stockpile to the moving skip. Imported meshes have arbitrary origins.
cargo = [o for o in bpy.data.objects["lift"].children if o.name.startswith("lift_ore")]
materials = []
for i, rock in enumerate(cargo):
    mat = bpy.data.materials.new("ore %d" % i)
    rock.data = rock.data.copy()
    rock.data.materials.clear()
    rock.data.materials.append(mat)
    materials.append(mat)
    pile = rock.copy()
    pile.animation_data_clear()
    scene.collection.objects.link(pile)
    pile.parent = pivot
    pile.matrix_parent_inverse = Matrix.Identity(4)
    center = rock.matrix_world @ (sum((Vector(v) for v in rock.bound_box), Vector()) / 8)
    pos = Vector((-1.95 + (i % 3 - 1) * .37, -2.45 + (i // 3 - 1) * .35, .27 + (.26 if i == 4 else 0)))
    pile.matrix_world = Matrix.Translation(pos) @ Matrix.Scale(1.9, 4) @ Matrix.Translation(-center) @ rock.matrix_world

scene.render.resolution_x = scene.render.resolution_y = 480
scene.render.resolution_percentage = 100
scene.render.use_persistent_data = True
scene.cycles.samples = 6
scene.cycles.use_animated_seed = False
palette = {"stone": (.53, .56, .58), "iron": (.63, .16, .045), "coal": (.023, .025, .034)}
for ore, color in palette.items():
    for i, mat in enumerate(materials):
        surface = mat.node_tree.nodes.get("Principled BSDF")
        surface.inputs["Base Color"].default_value = (*(v * (.74 + .12 * (i % 5)) for v in color), 1)
        surface.inputs["Roughness"].default_value = .81
    for quarter in range(4):
        if quarter == 2 and ore != "stone":
            continue
        pivot.rotation_euler.z = math.radians(90 - 90 * quarter)
        if ore == "stone" and quarter == 0:
            # Keep the assembled rig editable, including the second wheel and stockpile.
            scene.render.fps = 16
            scene.render.filepath = "//frames/"
            bpy.ops.wm.save_as_mainfile(filepath=str(out / "production-mine.blend"), copy=True)
        for frame in range(1 if "preview" in args else 16):
            # Sample the authored motion twice per output pair. Resume without rerendering finished poses.
            suffix = "-half" if frame % 2 else ""
            target = out / f"{ore}-{quarter}-{frame // 2}{suffix}.png"
            if target.exists() and "resume" in args:
                continue
            scene.frame_set(33 + 2 * frame)
            scene.render.filepath = str(target)
            bpy.ops.render.render(write_still=True)
    if "preview" in args:
        break
