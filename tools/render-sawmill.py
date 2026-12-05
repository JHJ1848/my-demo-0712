"""Blender -b --factory-startup -P tools/render-sawmill.py -- STAGE [working]."""
import json
import math
import sys
from pathlib import Path

import bpy
from bpy_extras.object_utils import world_to_camera_view
from mathutils import Vector

root = Path(__file__).resolve().parents[1]
src = root / "assets/source/blender/sawmill"
args = sys.argv[sys.argv.index("--")+1:]
stage = Path(args[0]).resolve()
stage.mkdir(parents=True, exist_ok=True)
working = "working" in args
pivots = dict(saw=(.58,-1.17,1.37), drive=(.58,-1.88,1.37), rear=(.66,2.05,1.04), feed=(-.44,-1.09,1.32))


def empty(name, collection, parent=None, at=(0,0,0)):
    obj = bpy.data.objects.new(name, None)
    collection.objects.link(obj)
    obj.parent = parent
    obj.location = at
    obj.empty_display_size = .16
    return obj


def surface(base, name, axis):
    """Attach local grain/variation to each material family, including moving wood."""
    mat = base.copy()
    mat.name = f"Sawmill_{name}_{axis}"
    nodes = mat.node_tree.nodes
    link = mat.node_tree.links.new
    bs = nodes.get("Principled BSDF")
    color = bs.inputs["Base Color"].default_value[:3]
    coord = nodes.new("ShaderNodeTexCoord")
    scale = nodes.new("ShaderNodeVectorMath")
    scale.operation = "MULTIPLY"
    scale.inputs[1].default_value = tuple(2 if i==axis else 18 for i in range(3)) if axis>=0 else (5,5,5)
    link(coord.outputs["Generated"],scale.inputs[0])
    noise = nodes.new("ShaderNodeTexNoise")
    noise.inputs["Scale"].default_value = 2.4
    noise.inputs["Detail"].default_value = 2.6
    noise.inputs["Distortion"].default_value = .28
    link(scale.outputs[0],noise.inputs["Vector"])
    ramp = nodes.new("ShaderNodeValToRGB")
    for elem,pos,mult in zip(ramp.color_ramp.elements,(.22,.77),(.58,1.32) if axis>=0 else (.80,1.16)):
        elem.position = pos
        elem.color = (*[min(v*mult,1) for v in color],1)
    link(noise.outputs["Fac"],ramp.inputs[0])
    link(ramp.outputs[0],bs.inputs["Base Color"])
    link(ramp.outputs[0],bs.inputs["Emission Color"])
    bs.inputs["Emission Strength"].default_value = .065
    bump = nodes.new("ShaderNodeBump")
    bump.inputs["Strength"].default_value = .15
    bump.inputs["Distance"].default_value = .012
    link(noise.outputs["Fac"],bump.inputs["Height"])
    link(bump.outputs[0],bs.inputs["Normal"])
    return mat


if not working:
    bpy.ops.wm.read_factory_settings(use_empty=True)
    scene = bpy.context.scene
    bpy.ops.import_scene.gltf(filepath=str(src/"sawmill.glb"))
    meshes = [ob for ob in scene.objects if ob.type=="MESH"]
    turn = empty("Sawmill | turntable",scene.collection)
    groups, materials = {}, {}
    for ob in meshes:
        group = ob.name.split("_")[0]
        if group not in groups:
            collection = bpy.data.collections.new(group)
            scene.collection.children.link(collection)
            groups[group] = (collection,empty("rig_"+group,collection,turn,pivots.get(group,(0,0,0))))
        collection, pivot = groups[group]
        world = ob.matrix_world.copy()
        for original in list(ob.users_collection):
            original.objects.unlink(ob)
        collection.objects.link(ob)
        ob.parent = pivot
        # GLB meshes may have their translations baked into vertex positions.
        ob.matrix_basis = world
        ob.location -= pivot.location
        base = ob.active_material
        name = base.name.split(".")[0]
        wood = name in ("oak","beam","honey","trim","bark","bark2","grain","sap","end")
        axis = max(range(3),key=lambda i:ob.dimensions[i]) if wood else -1
        key = (name,axis)
        if key not in materials:
            materials[key] = surface(base,name,axis)
        ob.material_slots[0].link = "OBJECT"
        ob.active_material = materials[key]
    bpy.context.preferences.edit.keyframe_new_interpolation_type = "LINEAR"
    for group,turns in (("saw",1),("drive",1),("rear",2)):
        rotor = groups[group][1]
        for frame in (1,9):
            rotor.rotation_euler.y = (frame-1)/8 * 2*math.pi*turns
            rotor.keyframe_insert(data_path="rotation_euler",index=1,frame=frame)
    feed = groups["feed"][1]
    for frame in range(1,10):
        feed.location.x = pivots["feed"][0] - .38*math.cos((frame-1)*math.tau/8)
        feed.keyframe_insert(data_path="location",index=0,frame=frame)
    mouth = empty("FX | flue opening",scene.collection,turn,(-1.55,1.18,3.925))
    scene.render.engine = "CYCLES"
    scene.cycles.samples = 10
    scene.cycles.max_bounces = 3
    scene.cycles.use_denoising = False
    scene.cycles.use_animated_seed = False
    scene.render.resolution_x,scene.render.resolution_y = 640,544
    scene.render.resolution_percentage = 100
    scene.render.image_settings.color_mode = "RGBA"
    scene.render.film_transparent = True
    scene.render.fps = 8
    scene.frame_start,scene.frame_end=1,8
    scene.view_settings.view_transform="AgX"
    scene.view_settings.look="AgX - Medium High Contrast"
    scene.world = bpy.data.worlds.new("Neutral workshop daylight")
    scene.world.use_nodes=True
    bg=scene.world.node_tree.nodes["Background"]
    bg.inputs["Color"].default_value=(.45,.45,.45,1)
    bg.inputs["Strength"].default_value=1
    bpy.ops.object.light_add(type="SUN",location=(0,-8,8))
    sun=bpy.context.object
    sun.rotation_euler=Vector((0,1,-1)).to_track_quat("-Z","Y").to_euler()
    sun.data.energy=3
    sun.data.angle=math.radians(12)
    target=Vector((0,0,1.36))
    bpy.ops.object.camera_add(location=target+Vector((1,-1,1)).normalized()*16)
    camera=bpy.context.object
    camera.rotation_euler=(target-camera.location).to_track_quat("-Z","Y").to_euler()
    camera.data.type="ORTHO"
    camera.data.ortho_scale=8.96
    scene.camera=camera
    scene.frame_set(1)
    bpy.context.preferences.filepaths.save_version=0
    bpy.ops.wm.save_as_mainfile(filepath=str(src/"sawmill.blend"),compress=True)
else:
    bpy.ops.wm.open_mainfile(filepath=str(src/"sawmill.blend"))
    scene=bpy.context.scene
    turn=scene.objects["Sawmill | turntable"]
    mouth=scene.objects["FX | flue opening"]

# Rotate the entire assembly clockwise under the fixed world sun and camera.
scene.render.use_persistent_data=True
result={}
for angle in (0,90,180,270):
    turn.rotation_euler.z=-math.radians(angle)
    for frame in range(2,9) if working else (1,):
        scene.frame_set(frame)
        bpy.context.view_layer.update()
        scene.render.filepath=str(stage/f"r{angle}-{frame}.png")
        bpy.ops.render.render(write_still=True)
    def uv(world):
        projected=world_to_camera_view(scene,scene.camera,world)
        return [round(projected.x,7),round(1-projected.y,7)]
    result[str(angle)]={"smoke_uv":uv(mouth.matrix_world.translation),"ground_uv":uv(Vector((0,0,0)))}
if not working:
    (stage/"projection.json").write_text(json.dumps(result,indent=2)+"\n")
