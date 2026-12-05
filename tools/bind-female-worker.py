"""Run in the male rig blend with -- input.glb output.blend."""
import sys
from pathlib import Path
import bpy
from mathutils import Matrix

source, output = map(Path, sys.argv[-2:])
assert not output.exists()
rig = bpy.data.objects["Humanoid.v1"]
bpy.data.objects.remove(bpy.data.objects["Miner.Body"], do_unlink=True)
bpy.ops.import_scene.gltf(filepath=str(source))
parts = list(bpy.context.selected_objects)
assert len(parts) == 37
# The model faces -Y and stands on Z=0. Fit limb pivots to its narrower stance.
bpy.context.view_layer.objects.active = rig
bpy.ops.object.mode_set(mode="EDIT")
for bone in rig.data.edit_bones:
    for endpoint in ("head", "tail"):
        point = getattr(bone, endpoint).copy()
        if bone.name.startswith(("thigh", "shin", "foot")):
            point.x *= 0.69
        point.y += 0.035 if bone.name != "root" else 0
        setattr(bone, endpoint, point)
bpy.ops.object.mode_set(mode="OBJECT")
bones = [b for b in rig.data.bones if b.use_deform and b.name != "root" and not b.name.startswith("grip")]
for obj in parts:
    transform = obj.matrix_world.copy()
    obj.data.transform(transform)
    obj.parent = rig
    obj.matrix_basis = Matrix.Identity(4)
    groups = {b.name: obj.vertex_groups.new(name=b.name) for b in bones}
    for v in obj.data.vertices:
        p = v.co
        ranked = []
        for b in bones:
            if p.z > 0.965 and b.name != "head":
                continue
            if p.z < 0.49 and ((p.x < 0 and b.name.endswith(".L")) or (p.x > 0 and b.name.endswith(".R"))):
                continue
            axis = b.tail_local - b.head_local
            t = min(1, max(0, (p-b.head_local).dot(axis)/axis.length_squared))
            distance = (p-b.head_local-t*axis).length
            ranked.append((1/(0.015+distance)**5, b.name))
        influences = sorted(ranked, reverse=True)[:4]
        total = sum(w for w, _ in influences)
        for w, name in influences:
            groups[name].add([v.index], w/total, "REPLACE")
    obj.modifiers.new("Humanoid skin", "ARMATURE").object = rig
    assert all(abs(sum(g.weight for g in v.groups)-1)<0.00001 for v in obj.data.vertices)
rig.animation_data.action = bpy.data.actions["walk"]
bpy.context.scene.frame_set(1)
bpy.ops.file.pack_all()
bpy.ops.wm.save_as_mainfile(filepath=str(output))
