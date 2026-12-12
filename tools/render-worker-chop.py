"""blender -b --factory-startup --python-exit-code 1 -P tools/render-worker-chop.py -- male STAGE chop|mine [--preview]"""
import json
import math
import shutil
import sys
from pathlib import Path

import bpy
from mathutils import Matrix, Vector

args = sys.argv[sys.argv.index("--") + 1:]
actor, stage = args[0], Path(args[1]).resolve()
action = args[2]
assert action in ("chop", "mine")
mining = action == "mine"
stage = stage / action
sources = Path(__file__).resolve().parents[1] / "assets/source/blender/workers"
original = {"male": "miner-humanoid-v1", "female": "female-worker-humanoid-v1"}[actor]
stage.mkdir(parents=True, exist_ok=True)
copy = stage / (original + ".blend")
shutil.copyfile(sources / copy.name, copy)
bpy.ops.wm.open_mainfile(filepath=str(copy), load_ui=False)
scene = bpy.context.scene
rig = bpy.data.objects["Humanoid.v1"]
rig.animation_data_clear()
rig.rotation_euler = (0, 0, 0)
rest = rig.data.bones
rad = math.radians


def material(name, rgb, metallic=0):
    mat = bpy.data.materials.new(name)
    mat.use_nodes = True
    shader = mat.node_tree.nodes.get("Principled BSDF")
    shader.inputs["Base Color"].default_value = (*rgb, 1)
    shader.inputs["Metallic"].default_value = metallic
    mat.diffuse_color = (*rgb, 1)
    return mat


# The tool remains editable as a prop. Its local +Z joins the two hand targets.
prop = bpy.data.objects.new(action.title() + " • two-hand grip", None)
scene.collection.objects.link(prop)
prop.empty_display_size = .065
prop.parent = rig
prop.rotation_mode = "QUATERNION"
wood = material("Ash", (.48, .195, .055))
wrap = material("Hide", (.14, .046, .021))
iron = material("Forged steel", (.125, .17, .23), .28)
edge = material("Polished edge", (.77, .86, .95), .15)
for name, bottom, top, radius, mat in [
    ("Handle", -.177, .485, .021, wood), ("Grip", -.155, .125, .024, wrap),
    ("Knob", -.187, -.154, .029, wood), ("Collar", .344, .384, .027, wrap),
]:
    bpy.ops.mesh.primitive_cylinder_add(vertices=12, radius=radius, depth=top-bottom,
                                       location=(0, 0, (bottom + top) / 2))
    part = bpy.context.object
    part.name, part.parent = name, prop
    part.data.materials.append(mat)

# The two profiles have distinct silhouettes even when seen from behind.
if mining:
    sections = [(.245, .061, .011, .353), (.201, .05, .019, .382),
                (.115, .032, .027, .417), (.044, .041, .04, .43),
                (-.044, .041, .04, .43), (-.14, .027, .029, .409),
                (-.218, .018, .021, .371), (-.278, .005, .005, .316)]
else:
    sections = [(.065, .038, .043, .43), (-.035, .039, .045, .43),
                (-.117, .019, .081, .43), (-.142, .006, .088, .43)]
verts = [(x*w, y, level+z*h) for y, w, h, level in sections for x, z in
         [(-1, -1), (1, -1), (1, 1), (-1, 1)]]
last = len(verts) - 4
faces = [(0, 1, 2, 3)] + [(k+i, k+4+i, k+4+(i+1)%4, k+(i+1)%4)
                           for k in range(0, last, 4) for i in range(4)] + [tuple(range(last+3, last-1, -1))]
blade = bpy.data.meshes.new("Iron pick" if mining else "Axe head")
blade.from_pydata(verts, [], [f[::-1] for f in faces])
blade.materials.append(iron)
blade.materials.append(edge)
for face in blade.polygons:
    if face.index >= last-3 or (mining and face.index < 5):
        face.material_index = 1
head = bpy.data.objects.new(blade.name, blade)
scene.collection.objects.link(head)
head.parent = prop
bevel = head.modifiers.new("Rounded corners", "BEVEL")
bevel.width, bevel.segments = .005, 2


def joint(a, b, pole, first, second, palm=0):
    # Two rigid bones, pinned at the ankle or wrist. Reject unreachable poses.
    axis = b - a
    length = axis.length
    axis.normalize()
    u, v = rest[first].length, rest[second].length + palm
    assert length < u+v, (frame, first, length, u+v)
    along = (u*u - v*v + length*length) / (2 * length)
    normal = (pole - axis * pole.dot(axis)).normalized()
    return a + axis*along + normal * math.sqrt(u*u - along*along)


def aim(name, start, end):
    old = rest[name].tail_local - rest[name].head_local
    return Matrix.Translation(start) @ old.rotation_difference(end-start).to_matrix().to_4x4() @ rotation(name)


def rotation(name):
    return rest[name].matrix_local.to_3x3().to_4x4()


def rot(axis, angle):
    return Matrix.Rotation(rad(angle), 4, axis)


def key(obj, matrix):
    pos, q, _ = matrix.decompose()
    q.make_compatible(obj.rotation_quaternion)
    obj.location, obj.rotation_quaternion = pos, q
    obj.keyframe_insert("location", frame=frame)
    obj.keyframe_insert("rotation_quaternion", frame=frame)


# Make a closed grip on the copied meshes. The base rig has no finger joints.
# Keep the native wrist seam and fold the extended fingertips inside each glove.
for obj in list(scene.objects):
    if obj.type != "MESH" or obj.parent == prop:
        continue
    groups = {g.index: rest[g.name] for g in obj.vertex_groups if g.name in ("hand.L", "hand.R")}
    if not groups:
        continue
    to_rig = rig.matrix_world.inverted() @ obj.matrix_world
    to_mesh = to_rig.inverted()
    for vertex in obj.data.vertices:
        for g in vertex.groups:
            if g.group not in groups or g.weight < .25:
                continue
            hand = groups[g.group]
            palm = hand.head_local.lerp(hand.tail_local, .55)
            delta = to_rig @ vertex.co - palm
            if delta.length > .044:
                amount = min(1, (g.weight-.25) / .48)
                vertex.co = vertex.co.lerp(to_mesh @ (palm+delta.normalized()*.044), amount)

leather = material("Oiled leather", (.155, .065, .023))
stitch = material("Suede", (.32, .134, .045))
span = .071
for side, sign in ((".L", 1), (".R", -1)):
    # Wrist cuffs are children of the actual hand bones, not of the tool.
    bpy.ops.mesh.primitive_cone_add(vertices=12, radius1=.034, radius2=.045, depth=.067)
    cuff = bpy.context.object
    cuff.name, cuff.parent, cuff.parent_type, cuff.parent_bone = "Cuff" + side, rig, "BONE", "hand"+side
    cuff.location = (0, -.105, 0)
    cuff.rotation_euler.x = rad(-90)
    cuff.data.materials.append(leather)
    for name, loc, size, mat in [
        ("Palm", (0, 0, 0), (.044, .044, .044), leather),
        *((f"Finger {i}", (.016*sign, .006, (i-1.5)*.022), (.035, .042, .013), stitch)
          for i in range(4)),
        ("Thumb", (-.030*sign, -.022, .021), (.021, .028, .025), stitch),
    ]:
        bpy.ops.mesh.primitive_cube_add(size=2)
        part = bpy.context.object
        part.name, part.parent = name + side, prop
        part.location = Vector(loc) + Vector((0, 0, -sign*span))
        for v in part.data.vertices:
            v.co = Vector(a*b for a,b in zip(v.co, size))
        rounded = part.modifiers.new("Seams", "BEVEL")
        rounded.width, rounded.segments = min(size) * .86, 3
        part.data.materials.append(mat)

# Tool yaw/elevation, grip relative to shoulders, spine pitch/yaw, pelvis height.
# Hips lead the stroke. Shoulders wind back, head stays trained on the work.
chop = [
    (-48,  3, -.106, -.227, -.100, 12, -13, .443),
    (-65,  7, -.151, -.203, -.086, 10, -22, .449),
    (-83, 10, -.190, -.175, -.072,  8, -32, .455),
    (-99, 13, -.216, -.144, -.061,  7, -40, .459),
    (-111,15, -.228, -.121, -.054,  6, -46, .461),
    (-116,16, -.231, -.112, -.052,  6, -48, .459),
    (-110,15, -.225, -.127, -.056,  7, -44, .453),
    (-92, 11, -.193, -.174, -.068,  9, -32, .445),
    (-60,  4, -.107, -.233, -.093, 12, -11, .436),
    (-25, -5,  .014, -.259, -.119, 15,  12, .429),
    (-19, -7,  .043, -.251, -.126, 16,  18, .426),
    (-24, -6,  .036, -.241, -.119, 16,  16, .428),
    (-28, -5,  .021, -.231, -.112, 15,  11, .430),
    (-29, -5, -.001, -.225, -.111, 15,   6, .432),
    (-31, -4, -.028, -.226, -.112, 14,   1, .435),
    (-37, -1, -.065, -.229, -.108, 13,  -6, .439),
]
mine = [
    (-3,  21, -.031, -.241, -.025, 13, -6, .442),
    (-4,  42, -.048, -.236,  .042,  8, -9, .454),
    (-5,  62, -.061, -.225,  .101,  3,-12, .463),
    (-6,  79, -.071, -.215,  .142, -1,-14, .470),
    (-6,  92, -.078, -.207,  .166, -4,-15, .473),
    (-6,  98, -.080, -.204,  .173, -5,-15, .472),
    (-5,  93, -.075, -.216,  .167, -1,-13, .465),
    (-3,  71, -.056, -.241,  .134,  7, -9, .450),
    (-1,  26, -.026, -.260,  .021, 19, -3, .432),
    ( 0, -29,  .002, -.254, -.142, 29,  4, .416),
    ( 0, -33,  .006, -.248, -.150, 31,  6, .411),
    ( 0, -24,  .006, -.241, -.129, 29,  6, .414),
    ( 0, -21,  .003, -.234, -.123, 27,  5, .419),
    ( 0, -18, -.002, -.229, -.119, 25,  3, .423),
    (-1, -11, -.009, -.231, -.105, 22,  0, .428),
    (-2,   2, -.019, -.238, -.076, 18, -3, .434),
]
poses = mine if mining else chop
for bone in rig.pose.bones:
    bone.rotation_mode = "QUATERNION"
    bone.matrix_basis = Matrix.Identity(4)
for frame, (yaw, angle, x, y, z, bend, twist, height) in enumerate(poses + poses[:1], 1):
    lead = poses[frame % 16][6]
    hips = Vector((lead*.00072, -.0016*bend, height))
    body = rot("Z", twist) @ rot("X", bend)
    pelvis = rot("Z", lead*.37)
    spine = hips + Vector((0, 0, rest["hips"].length))
    deform = Matrix.Translation(spine) @ body @ Matrix.Translation(-rest["spine"].head_local)
    target = {"hips": Matrix.Translation(hips) @ pelvis @ rotation("hips"),
              "spine": deform @ rest["spine"].matrix_local}
    neck = deform @ rest["neck"].head_local
    target["neck"] = Matrix.Translation(neck) @ rot("Z", twist*.22) @ rot("X", (18 if mining else 7)+bend*.35) @ rotation("neck")
    center = deform @ Vector((0, rest["hips"].head_local.y, .897)) + Vector((x, y, z))
    swing = rot("Z", yaw) @ rot("X", 90-angle) @ rot("Z", 0 if mining else 90)
    key(prop, Matrix.Translation(center) @ swing)
    for side, sign in ((".L", 1), (".R", -1)):
        thigh, shin, foot = [n+side for n in ("thigh", "shin", "foot")]
        hip = hips + pelvis @ (rest[thigh].head_local - rest["hips"].head_local)
        ankle = Vector((sign*(abs(rest[foot].head_local.x)+.028), -sign*.055, rest[foot].head_local.z))
        knee = joint(hip, ankle, Vector((sign*.27, -1, 0)), thigh, shin)
        target[thigh], target[shin] = aim(thigh, hip, knee), aim(shin, knee, ankle)
        target[foot] = Matrix.Translation(ankle) @ rot("Z", sign*11) @ rotation(foot)
        upper, lower, hand = [n+side for n in ("upper_arm", "forearm", "hand")]
        shoulder = deform @ rest[upper].head_local
        grip = center + swing @ Vector((0, 0, -sign*span))
        # Solve to the centre of the fist so the wrist continues the forearm.
        palm_length = rest[hand].length * .55
        pole = rot("Z", twist) @ Vector((sign*.9, .24, -.85))
        elbow = joint(shoulder, grip, pole, upper, lower, palm_length)
        wrist = grip + (elbow-grip).normalized()*palm_length
        target[upper], target[lower] = aim(upper, shoulder, elbow), aim(lower, elbow, wrist)
        target[hand] = aim(hand, wrist, grip)
    # Bake local bone channels so both armatures retain editable native actions.
    matrices = {}
    for bone in rig.pose.bones:
        base = bone.bone.matrix_local
        if bone.parent:
            base = matrices[bone.parent.name] @ bone.parent.bone.matrix_local.inverted() @ base
        matrices[bone.name] = target.get(bone.name, base)
        if bone.name in target:
            key(bone, base.inverted() @ matrices[bone.name])
rig.animation_data.action.name = action.title()
prop.animation_data.action.name = action.title() + " • tool"
scene.frame_start, scene.frame_end = 1, 16
scene.render.fps, scene.render.fps_base = 16, 1

# Inspect evaluated, baked poses. Checking intended IK inputs would miss bad
# parenting, missing keys and wrist drift introduced by a transform conversion.
pins, tips, errors = [], [], []
for frame in range(1, 18):
    scene.frame_set(frame)
    bones = rig.pose.bones
    pins.append([bones["foot"+s].tail.copy() for s in (".L", ".R")])
    tips.append(prop.matrix_local @ Vector((0, sections[-1][0], sections[-1][3])))
    for side, sign in ((".L", 1), (".R", -1)):
        palm = bones["hand"+side]
        contact = prop.matrix_local @ Vector((0, 0, -sign*span))
        errors.append((palm.head.lerp(palm.tail, .55) - contact).length)
        assert (bones["forearm"+side].tail - palm.head).length < .00001
audit = {
    "max_grip_error_mm": round(max(errors)*1000, 5),
    "max_foot_drift_mm": round(max((a-b).length for pin in pins for a, b in zip(pin, pins[0]))*1000, 5),
    "closure_mm": round((tips[0]-tips[-1]).length*1000, 5),
    "last_step_mm": round((tips[0]-tips[-2]).length*1000, 2),
    "impact_xyz": [round(v, 4) for v in tips[10]],
}
assert max(audit[k] for k in ("max_grip_error_mm", "max_foot_drift_mm", "closure_mm")) < .01
assert audit["last_step_mm"] > 1
(stage / f"{actor}.json").write_text(json.dumps(audit), encoding="utf-8")
scene.frame_set(1)

# Expand the film gate without changing the approved projection or pixel density.
ray = Vector((1, -1, 1)).normalized()
bpy.ops.object.camera_add(location=Vector((0, 0, .56)) + ray*5)
scene.camera = camera = bpy.context.object
camera.rotation_euler = (-ray).to_track_quat("-Z", "Y").to_euler()
camera.data.type = "ORTHO"
camera.data.ortho_scale = 1.46 * 352 / 192
bpy.ops.object.light_add(type="SUN")
sun = bpy.context.object
sun.rotation_euler = Vector((0, 1, -1)).to_track_quat("-Z", "Y").to_euler()
sun.data.energy, sun.data.angle = 3, rad(12)
scene.world = bpy.data.worlds.new("Neutral fill")
scene.world.use_nodes = True
next(n for n in scene.world.node_tree.nodes if n.type == "BACKGROUND").inputs[0].default_value = (.45, .45, .45, 1)
scene.render.engine = "CYCLES"
scene.cycles.samples, scene.cycles.seed = 12, 0
scene.render.use_persistent_data = True
scene.render.film_transparent = True
scene.view_settings.view_transform = "AgX"
scene.render.resolution_x = scene.render.resolution_y = 352
scene.render.resolution_percentage = 100
scene.render.image_settings.color_mode = "RGBA"
scene.render.filepath = "//frames/"
rig.rotation_euler.z = rad(90)
scene.render.use_file_extension = True
bpy.context.preferences.filepaths.save_version = 0
bpy.ops.wm.save_as_mainfile(filepath=str(stage / f"{actor}-worker-{action}.blend"), compress=True)
for row, yaw in enumerate((45, 90, 135, 180, 225, 270, 315, 0)):
    if "--preview" in args and row not in (0, 1, 2):
        continue
    rig.rotation_euler.z = rad(yaw)
    for frame in ([1, 6, 9, 11] if "--preview" in args else range(1, 17)):
        scene.frame_set(frame)
        scene.render.filepath = str(stage / actor / f"{row}-{frame:02}.png")
        bpy.ops.render.render(write_still=True)
