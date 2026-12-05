"""Print the rig and mesh dimensions of a Blender asset for worker-art QA."""
import bpy
from mathutils import Vector


for obj in bpy.context.scene.objects:
	if obj.type == "ARMATURE":
		print("ARMATURE", obj.name, "bones", [bone.name for bone in obj.data.bones])
		print("ACTIONS", [action.name for action in bpy.data.actions])
	if obj.type == "MESH":
		corners = [obj.matrix_world @ Vector(corner) for corner in obj.bound_box]
		minimum = tuple(round(min(point[i] for point in corners), 4) for i in range(3))
		maximum = tuple(round(max(point[i] for point in corners), 4) for i in range(3))
		print("MESH", obj.name, "vertices", len(obj.data.vertices), "bounds", minimum, maximum)
