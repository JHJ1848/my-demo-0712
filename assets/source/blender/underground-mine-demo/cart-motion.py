"""Blender 5.3: open mine.blend, then pass mine-cart.blend and output directory."""
import bpy, math, sys
from pathlib import Path
from mathutils import Matrix, Vector

cartFile, out = map(lambda x: Path(x).resolve(),sys.argv[sys.argv.index('--')+1:])
s=bpy.context.scene
out.mkdir(parents=True,exist_ok=True)
wheel,drum,oldLift=[bpy.data.objects[n] for n in ('wheel','winch','lift')]
rope=next(o for o in oldLift.children if o.name.startswith('lift_cable'))
top=Vector((0,-2.111,3.52))
rope.data=rope.data.copy()
rope.data.transform(Matrix.Translation(-top) @ rope.matrix_world)
rope.parent=None
rope.rotation_mode='XYZ'
rope.matrix_world=Matrix.Translation(top)
for o in list(oldLift.children):
    bpy.data.objects.remove(o,do_unlink=True)
wheel.rotation_mode=drum.rotation_mode='XYZ'
brass=bpy.data.objects['wheel_boss_712'].active_material
bpy.data.objects['wheel_spoke_694'].active_material=brass
steel=next(o.active_material for o in s.objects if o.name.startswith('frame_bearingcap'))
dark=next(o.active_material for o in s.objects if o.name.startswith('track_rail'))
gold=next(o.active_material for o in s.objects if o.name.startswith('wheel_rim'))

# Extend the original mine rails into the tunnel, keeping the outer ends fixed.
bpy.data.objects['masonry_darkness_212'].location.y+=1.04
for o in list(bpy.data.collections['track'].objects):
    if o.name.startswith(('track_rail','track_head')):
        o.data=o.data.copy()
        for v in o.data.vertices:
            v.co.y+=1.01*(v.co.y+3.38)/4.86
    if o.name.startswith('track_tie') and (o.matrix_world@Vector(o.bound_box[0])).y>1:
        for dy in (.45,.90):
            tie=o.copy()
            bpy.data.collections['track'].objects.link(tie)
            tie.location.y+=dy

rig=bpy.data.collections.new('Haulage')
s.collection.children.link(rig)
def empty(name,parent=None,loc=(0,0,0)):
    o=bpy.data.objects.new(name,None)
    rig.objects.link(o)
    o.parent=parent
    o.location=loc
    o.empty_display_size=.12
    return o

car=empty('Rail carriage')
body=empty('Gauge and direction',car)
body.rotation_euler.z=-math.pi/2
body.scale=(.72,.933,.72)
axles=[empty('Rolling axle',body,(x,0,.24)) for x in (-.65,.65)]
with bpy.data.libraries.load(str(cartFile),link=False) as (src,dst):
    dst.collections=['cart','ore']
for col in dst.collections:
    s.collection.children.link(col)
    col.hide_render=col.hide_viewport=False
# Appended instances share mesh data. Evaluate their individual transforms before parenting.
bpy.context.view_layer.update()
for col in dst.collections:
    for o in col.objects:
        o.hide_render=o.hide_viewport=False
        matrix=o.matrix_world.copy()
        if o.name.split('_')[0] in ('axle','flange','tread','rim','recess','hub','nut'):
            # Newly appended bounds can be stale. Use actual mesh coordinates to choose the axle.
            xs=[(matrix@v.co).x for v in o.data.vertices]
            x=(min(xs)+max(xs))/2
            o.parent=min(axles,key=lambda axle:abs(axle.location.x-x))
            assert abs(o.parent.location.x-x)<.01,(o.name,x)
            o.matrix_basis=Matrix.Translation(-o.parent.location)@matrix
        else:
            o.parent=body
            o.matrix_basis=matrix
        # Anchor procedural grain to the moving part instead of world space.
        m=o.active_material
        if m and m.node_tree:
            t=m.node_tree
            bs=next(n for n in t.nodes if n.type=='BSDF_PRINCIPLED')
            t.links.new(bs.inputs['Base Color'].links[0].from_socket,bs.inputs['Emission Color'])
            bs.inputs['Emission Strength'].default_value=.16
            for node in list(t.nodes):
                if node.type=='NEW_GEOMETRY' and node.outputs['Position'].is_linked:
                    coord=t.nodes.new('ShaderNodeTexCoord')
                    for link in list(node.outputs['Position'].links):
                        t.links.new(coord.outputs['Object'],link.to_socket)

def bar(name,parent,a,b,width,mat,depth=None):
    a,b=Vector(a),Vector(b)
    bpy.ops.mesh.primitive_cube_add(size=1)
    o=bpy.context.object
    o.name=name
    for c in list(o.users_collection):c.objects.unlink(o)
    rig.objects.link(o)
    o.data.transform(Matrix.Diagonal((width,depth or width,(b-a).length,1)))
    o.parent=parent
    o.location=(a+b)/2
    o.rotation_euler=(b-a).to_track_quat('Z','Y').to_euler()
    bevel=o.modifiers.new('Rounded edges','BEVEL')
    bevel.width=min(.012,width*.14)
    o.data.materials.append(mat)
    return o

# Four permanent lifting arms converge above the load. Two moving jaws catch the stud.
for x in (-.53,.53):
    for y in (-.69,.69):
        bar('Lifting arm',car,(x,y,.978),(0,0,1.461),.045,steel)
        bar('Corner lug',car,(x,y,.95),(x,y,1.035),.103,brass)
bar('Neck',car,(0,0,1.43),(0,0,1.535),.075,dark)
bar('Pickup stud',car,(0,0,1.523),(0,0,1.568),.175,gold,.13)
hook=empty('Suspended gripper')
bar('Socket',hook,(0,0,.115),(0,0,.25),.35,brass,.16)
bar('Ferrule',hook,(0,0,.245),(0,0,.34),.115,dark)
jaws=[]
for sign in (-1,1):
    jaw=empty('Sliding jaw',hook)
    jaws.append(jaw)
    bar('Claw',jaw,(0,0,-.026),(0,0,.145),.046,steel,.09)
    bar('Lip',jaw,(0,0,-.021),(-sign*.068,0,-.021),.045,steel,.082)

def ease(t,a,b):
    u=max(0,min(1,(t-a)/(b-a)))
    return .5-.5*math.cos(math.pi*u)
def key(o,prop,f):
    o.keyframe_insert(prop,frame=f)
for start,count,name in [(1,16,'idle'),(17,64,'work')]:
    s.timeline_markers.new(name,frame=start)
    for i in range(count):
        f=start+i
        t=i if name=='work' else 0
        drive=ease(t,0,15)-ease(t,50,64)
        close=ease(t,21,23)-ease(t,44,46)
        rise=.88*(ease(t,23,32)-ease(t,35,44))
        reach=ease(t,15,21)-ease(t,46,50)
        car.location=(0,1.39-3.501*drive,.215+rise)
        key(car,'location',f)
        for axle in axles:
            axle.rotation_euler.y=3.501*drive/(.24*.72)
            key(axle,'rotation_euler',f)
        # Rope payout controls drum angle. Resting gripper clears the approaching stud.
        hookZ=2.67-(2.67-1.74)*reach+rise
        swing=.065*math.sin(math.tau*i/count) if name=='idle' else 0
        length=top.z-hookZ-.315
        rope.scale.z=length/1.86
        rope.rotation_euler.y=swing
        hook.location=top+Matrix.Rotation(swing,3,'Y')@Vector((0,0,-length-.315))
        hook.rotation_euler.y=swing
        for sign,jaw in zip((-1,1),jaws):
            jaw.location.x=sign*(.166-.052*close)
            key(jaw,'location',f)
        drum.rotation_euler.x=wheel.rotation_euler.x=(length-.535)/.431
        for o,prop in [(rope,'scale'),(rope,'rotation_euler'),(hook,'location'),(hook,'rotation_euler'),
                       (drum,'rotation_euler'),(wheel,'rotation_euler')]:
            key(o,prop,f)
        if rise>0:
            assert close==1 and abs(car.location.y-top.y)<1e-5 and abs(hookZ-car.location.z-1.525)<1e-5
for name,f in [('Dock',32),('Grip',40),('Raised',49),('Landed',61),('Return',67)]:
    s.timeline_markers.new(name,frame=f)
s.render.fps=10
s.render.fps_base=1
s.frame_start,s.frame_end=1,80
s.use_preview_range=True
s.frame_preview_start,s.frame_preview_end=17,80
s.render.resolution_x=s.render.resolution_y=480
s.render.resolution_percentage=100
s.render.use_persistent_data=True
s.cycles.samples=5
s.cycles.use_animated_seed=False
s.cycles.use_denoising=True
# Check moving poses too. A wheel on the wrong axle looks correct only at rest.
for f in range(1,81):
    s.frame_set(f)
    centres=[o.matrix_world@(sum((Vector(p) for p in o.bound_box),Vector())/8)
             for o in s.objects if o.name.startswith('tread_')]
    assert len(centres)==4 and len({(round(p.x,3),round(p.y,3)) for p in centres})==4
    for p in centres:
        assert abs(abs(p.y-car.location.y)-.468)<.002 and abs(p.z-car.location.z-.1728)<.002
s.frame_set(17)
s.render.filepath='//preview/'
bpy.ops.wm.save_as_mainfile(filepath=str(Path(__file__).with_name('mine-cart-motion.blend')))
# Render the contact poses first so assembly problems are visible early.
poses=[1,32,40,49,61,80]
for f in poses+[k for k in range(1,81) if k not in poses]:
    s.frame_set(f)
    label='idle' if f<=16 else 'work'
    idx=f-1 if f<=16 else f-17
    s.render.filepath=str(out/'frames'/f'{label}-{idx:02}.png')
    bpy.ops.render.render(write_still=True)
