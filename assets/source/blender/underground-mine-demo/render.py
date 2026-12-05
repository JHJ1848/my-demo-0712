"""Rebuild the study from Forma's full-scene GLB with Blender 5.3."""
import bpy
import math
import sys
from pathlib import Path
from mathutils import Vector
from bpy_extras.object_utils import world_to_camera_view

root = Path(__file__).resolve().parent
out = Path(sys.argv[sys.argv.index('--')+1]).resolve()
bpy.ops.wm.read_factory_settings(use_empty=True)
s = bpy.context.scene
s.render.engine = 'CYCLES'
s.cycles.samples = 12
s.cycles.use_denoising = True
s.cycles.max_bounces = 3
s.render.resolution_percentage = 100
s.render.image_settings.file_format = 'PNG'
s.render.image_settings.color_mode = 'RGBA'
s.render.film_transparent = True
s.view_settings.view_transform = 'AgX'
s.view_settings.look = 'AgX - Medium High Contrast'
s.view_settings.exposure = 0
s.world = bpy.data.worlds.new('Neutral fill')
s.world.color = (.45,)*3
s.world.use_nodes = True
background = s.world.node_tree.nodes.get('Background')
background.inputs['Color'].default_value = (.45,.45,.45,1)
background.inputs['Strength'].default_value = 1
bpy.ops.import_scene.gltf(filepath=str(out/'mine.glb'))
objects = list(s.objects)
materials = {}
groups = {}
# Assembly origins make the wheel, spindle and suspended load easy to inspect.
pivots = dict(wheel=(2.60,-1.68,3.52), winch=(0,-1.68,3.52), lift=(0,-2.111,1.625))
for o in objects:
    group = o.name.split('_')[0]
    if group not in groups:
        col = bpy.data.collections.new(group)
        s.collection.children.link(col)
        pivot = bpy.data.objects.new(group,None)
        col.objects.link(pivot)
        pivot.location = pivots.get(group,(0,0,0))
        pivot.empty_display_size = .18
        groups[group] = (col,pivot)
    col,pivot = groups[group]
    for c in list(o.users_collection):
        c.objects.unlink(o)
    col.objects.link(o)
    o.parent = pivot
    o.location -= pivot.location
    source = o.active_material
    name = source.name.split('.')[0]
    wood = name in ('oak','wood','light','beam')
    axis = max(range(3),key=lambda i:o.dimensions[i]) if wood else -1
    key = (name,axis)
    if key not in materials:
        m = source.copy()
        m.name = 'Mine_'+name+'_'+str(axis)
        t = m.node_tree
        new,link = t.nodes.new,t.links.new
        bs = next(n for n in t.nodes if n.type=='BSDF_PRINCIPLED')
        rgb = bs.inputs['Base Color'].default_value[:3]
        m.diffuse_color = (*rgb,1)
        # Use local generated coordinates to keep grain attached when parts move.
        coord = new('ShaderNodeTexCoord')
        stretch = new('ShaderNodeVectorMath')
        stretch.operation = 'MULTIPLY'
        stretch.inputs[1].default_value = tuple(2 if i==axis else 15 for i in range(3)) if wood else (4,4,4)
        link(coord.outputs['Generated'],stretch.inputs[0])
        noise = new('ShaderNodeTexNoise')
        link(stretch.outputs[0],noise.inputs['Vector'])
        noise.inputs['Scale'].default_value = 1.5
        noise.inputs['Detail'].default_value = 4
        noise.inputs['Distortion'].default_value = .38
        ramp = new('ShaderNodeValToRGB')
        link(noise.outputs['Fac'],ramp.inputs[0])
        stops = ramp.color_ramp.elements
        stops.remove(stops[1])
        for i,(pos,k) in enumerate([(.23,.43),(.391,.68),(.42,.94),(.55,1.06),(.61,1.31),(.77,1.62)]):
            e = stops[0] if not i else stops.new(pos)
            e.position = pos
            if not wood:
                k = .36+.64*k
            e.color = (*[v*k for v in rgb],1)
        ao = new('ShaderNodeAmbientOcclusion')
        ao.inputs['Distance'].default_value = .245
        ao.samples = 4
        link(ramp.outputs[0],ao.inputs['Color'])
        link(ao.outputs[0],bs.inputs['Base Color'])
        # Keep painted shadow colours readable at 160 px under the shared project sun.
        link(ao.outputs[0],bs.inputs['Emission Color'])
        bs.inputs['Emission Strength'].default_value = .14 if name != 'black' else 0
        bump = new('ShaderNodeBump')
        bump.inputs['Strength'].default_value = .3
        bump.inputs['Distance'].default_value = .012 if wood else .009
        link(noise.outputs['Fac'],bump.inputs['Height'])
        link(bump.outputs[0],bs.inputs['Normal'])
        for node,x,y in [(coord,-1200,0),(stretch,-970,0),(noise,-750,0),(ramp,-490,120),(ao,-180,100),(bump,-230,-240),(bs,70,0)]:
            node.location=(x,y)
        next(n for n in t.nodes if n.type=='OUTPUT_MATERIAL').location=(420,0)
        materials[key]=m
    o.material_slots[0].link='OBJECT'
    o.active_material=materials[key]
assert set(groups)==set('yard track masonry shed roof frame winch wheel lift'.split())
bpy.ops.object.light_add(type='SUN',location=(0,-8,8))
sun=bpy.context.object
sun.rotation_euler=Vector((0,1,-1)).to_track_quat('-Z','Y').to_euler()
sun.data.energy=3
sun.data.angle=math.radians(12)
bpy.context.view_layer.update()
points=[o.matrix_world@Vector(p) for o in objects for p in o.bound_box]
def camera(name,direction):
    bpy.ops.object.camera_add(location=Vector(direction).normalized()*24)
    cam=bpy.context.object
    cam.name=name
    cam.data.type='ORTHO'
    cam.rotation_euler=(-Vector(direction)).to_track_quat('-Z','Y').to_euler()
    bpy.context.view_layer.update()
    # Fit all corners once, then retain the same frame across display sizes.
    pts=[cam.matrix_world.inverted()@p for p in points]
    lo=[min(p[i] for p in pts) for i in range(2)]
    hi=[max(p[i] for p in pts) for i in range(2)]
    cam.data.ortho_scale=max(hi[i]-lo[i] for i in range(2))*1.075
    cam.location+=cam.rotation_euler.to_matrix()@Vector(((hi[0]+lo[0])/2,(hi[1]+lo[1])/2,0))
    return cam
main=camera('Project orthographic',(1,-1,1))
study=camera('Reference inspection only',(.49,-1,.39))
def shot(cam,name,size):
    s.camera=cam
    s.render.resolution_x=s.render.resolution_y=size
    s.render.filepath=str(out/(name+'.png'))
    bpy.ops.render.render(write_still=True)
shot(main,'small',160)
shot(study,'reference-view',1100)
shot(main,'mine',1280)
anchor=world_to_camera_view(s,main,Vector((0,0,0)))
print('CHECK',len(objects),len(groups),'anchor from top left',anchor.x,1-anchor.y)
for area in bpy.context.screen.areas:
    if area.type=='VIEW_3D':
        area.spaces.active.region_3d.view_perspective='CAMERA'
        area.spaces.active.overlay.show_overlays=False
        area.spaces.active.shading.color_type='MATERIAL'
bpy.ops.object.select_all(action='DESELECT')
s.render.filepath='//preview/mine.png'
bpy.ops.wm.save_as_mainfile(filepath=str(root/'mine.blend'))
