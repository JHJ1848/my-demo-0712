"""Run on mine.blend with Blender -b -P animate.py -- <preview directory>."""
import math
import sys
from pathlib import Path
import bpy
from mathutils import Matrix, Vector

out = Path(sys.argv[sys.argv.index('--')+1]).resolve()
out.mkdir(parents=True, exist_ok=True)
s = bpy.context.scene
wheel, drum, lift = [bpy.data.objects[n] for n in ('wheel','winch','lift')]
cable = next(o for o in lift.children if o.name.startswith('lift_cable'))
cargo = [o for o in lift.children if o.name.startswith('lift_ore')]
assert len(cargo)==9
# Rebase the rope at its tangent to the drum. Scale only the rope, never the bucket.
top = Vector((0,-2.111,3.52))
cable.data = cable.data.copy()
cable.data.transform(Matrix.Translation(-top) @ cable.matrix_world)
cable.parent = None
for joint in (cable, lift, wheel, drum):
    joint.rotation_mode = 'XYZ'
cable.matrix_world = Matrix.Translation(top)
# A contrasting wooden spoke makes rotation readable even at small sizes.
spoke = bpy.data.objects['wheel_spoke_694']
spoke.active_material = next(o.active_material for o in wheel.children if o.name=='wheel_boss_712')
s.render.fps=10
s.render.fps_base=1
s.frame_start,s.frame_end=1,64
s.render.resolution_x=s.render.resolution_y=480
s.render.resolution_percentage=100
s.render.image_settings.file_format='PNG'
s.render.image_settings.color_mode='RGBA'
s.render.film_transparent=True
s.render.use_persistent_data=True
s.cycles.samples=6
s.cycles.use_animated_seed=False
s.cycles.use_denoising=True
for start,action in [(1,'idle'),(33,'work')]:
    working=action=='work'
    s.timeline_markers.new(action,frame=start)
    for o in cargo:
        o.hide_render=o.hide_viewport=not working
        for prop in ('hide_render','hide_viewport'):
            o.keyframe_insert(prop,frame=start)
    for i in range(32):
        phase=math.tau*i/32
        # One revolution takes up 2*pi*r of line. Ease through both reversals.
        travel=1.29*(1-math.cos(phase))/2 if working else 0
        swing=math.radians(.8 if working else 4)*math.sin(phase)
        length=2.15-travel
        cable.scale.z=length/1.86
        cable.rotation_euler.y=swing
        lift.location=top+Matrix.Rotation(swing,3,'Y')@Vector((0,0,-length-.035))
        lift.rotation_euler.y=.45*swing
        wheel.rotation_euler.x=drum.rotation_euler.x=-travel/.431
        for o,prop in [(wheel,'rotation_euler'),(drum,'rotation_euler'),(lift,'location'),
                       (lift,'rotation_euler'),(cable,'scale'),(cable,'rotation_euler')]:
            o.keyframe_insert(prop,frame=start+i)
# Preview work by default. Both clips remain on the same editable timeline.
s.use_preview_range=True
s.frame_preview_start,s.frame_preview_end=33,64
s.frame_set(33)
s.render.filepath='//preview/'
bpy.ops.wm.save_as_mainfile(filepath=str(Path(__file__).with_name('mine-motion.blend')))
for i in range(64):
    action='idle' if i<32 else 'work'
    s.frame_set(i+1)
    assert all(o.hide_render==(i<32) for o in cargo)
    end=cable.matrix_world@Vector((0,0,-1.86))
    assert abs((end-lift.location).length-.035)<.0001
    s.render.filepath=str(out/'frames'/f'{action}-{i%32:02}.png')
    bpy.ops.render.render(write_still=True)
