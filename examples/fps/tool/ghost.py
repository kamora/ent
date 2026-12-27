"""Makes assets/ghost.glb from "The Unvermeidlich Ghost: Darkness of Eclipse": its rigged ghost and its animations,
with three zombie animations of Quaternius's Universal Animation Library 2 (Standard) moved onto her.

The download's textures share their names across the three materials, so the archive is read entry by entry, in
order: the colour pictures are its 1st (hair, 512 by 512), 4th (dress) and 7th (body), each scaled to 512 by 512. The
materials are drawn plain, not metallic and fairly rough; the other maps are left out. The animations keep their own
names, without the armature's, and the A-Pose is left out.

The library's skeleton has other bone names and stands in a T-pose where hers holds the arms down, so each of its
animations is baked onto her frame by frame: every bone of hers that has a match turns from her rest as the match
turns from its own, after her rest direction is laid onto its; her hips also move as its pelvis does, scaled to her
height. Her twist and end bones follow their parents.

Usage: blender -b --factory-startup --python tool/ghost.py -- <the downloaded zip> <UAL2_Standard.glb> assets/ghost.glb
"""

import os
import sys
import tempfile
import zipfile

import bpy

SIZE = 512

# The library's animations she takes, under their own names.
CLIPS = ['Zombie_Idle_Loop', 'Zombie_Walk_Fwd_Loop', 'Zombie_Scratch']

# Her bones and the library's that match them.
BONES = {'Hips': 'pelvis', 'Spine1': 'spine_01', 'Spine2': 'spine_02', 'Spine3': 'spine_03', 'Neck': 'neck_01',
         'Head': 'Head'}
for side, end in (('L', 'l'), ('R', 'r')):
    BONES.update({f'Shoulder_{side}': f'clavicle_{end}', f'Arm_{side}': f'upperarm_{end}',
                  f'ForeArm_{side}': f'lowerarm_{end}', f'Hand_{side}': f'hand_{end}', f'LegUp_{side}': f'thigh_{end}',
                  f'LegLow_{side}': f'calf_{end}', f'Foot_{side}': f'foot_{end}', f'Toe_{side}': f'ball_{end}'})
    for finger in ('Index', 'Middle', 'Pinky', 'Ring', 'Thumb'):
        for joint in (1, 2, 3):
            BONES[f'{finger}{joint}_{side}'] = f'{finger.lower()}_0{joint}_{end}'

archive, library, out = sys.argv[sys.argv.index('--') + 1:]
folder = tempfile.mkdtemp()
entries = [entry for entry in zipfile.ZipFile(archive).infolist() if not entry.filename.endswith('/')]

with zipfile.ZipFile(archive) as files:
    files.extract('source/DOE Ghost.fbx', folder)

    def image(index):
        path = os.path.join(folder, f'colour{index}.png')
        with open(path, 'wb') as file:
            file.write(files.read(entries[index]))

        picture = bpy.data.images.load(path)
        picture.scale(SIZE, SIZE)
        picture.pack()
        return picture

    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.import_scene.fbx(filepath=os.path.join(folder, 'source', 'DOE Ghost.fbx'))
    images = {'Hair': image(1), 'Dress': image(4), 'Body': image(7)}

for material in bpy.data.materials:
    if material.name not in images:
        continue

    material.use_nodes = True
    nodes = material.node_tree.nodes

    # Whatever the importer made, pointing at the download's lost folders, gives way to the picture alone.
    for node in [node for node in nodes if node.type in ('TEX_IMAGE', 'NORMAL_MAP')]:
        nodes.remove(node)

    shader = nodes.get('Principled BSDF')
    texture = nodes.new('ShaderNodeTexImage')
    texture.image = images[material.name]
    material.node_tree.links.new(texture.outputs['Color'], shader.inputs['Base Color'])
    shader.inputs['Metallic'].default_value = 0
    shader.inputs['Roughness'].default_value = 0.8
    shader.inputs['Specular IOR Level'].default_value = 0.5

for action in list(bpy.data.actions):
    action.name = action.name.split('|')[-1]
    if action.name == 'A-Pose':
        bpy.data.actions.remove(action)

scene = bpy.context.scene
ghost = next(thing for thing in bpy.data.objects if thing.type == 'ARMATURE')
own = set(bpy.data.actions)
before = set(bpy.data.objects)
bpy.ops.import_scene.gltf(filepath=library)
source = next(thing for thing in set(bpy.data.objects) - before if thing.type == 'ARMATURE')


def rest(armature, name):
    """The bone's rest turn in the world."""
    return (armature.matrix_world @ armature.data.bones[name].matrix_local).decompose()[1]


def direction(armature, name):
    """Where the bone points at rest, in the world."""
    bone = armature.data.bones[name]
    return (armature.matrix_world.to_3x3() @ (bone.tail_local - bone.head_local)).normalized()


align = {mine: direction(ghost, mine).rotation_difference(direction(source, theirs)) for mine, theirs in BONES.items()}
pelvis = source.matrix_world @ source.data.bones['pelvis'].head_local
height = (ghost.matrix_world @ ghost.data.bones['Hips'].head_local).z / pelvis.z
ghost.animation_data_create()
source.animation_data_create()
baked = []

for clip in CLIPS:
    action = bpy.data.actions[clip]
    source.animation_data.action = action
    source.animation_data.action_slot = action.slots[0]
    target = bpy.data.actions.new(f'{clip} (baked)')
    ghost.animation_data.action = target
    start, end = (round(frame) for frame in action.frame_range)

    for frame in range(start, end + 1):
        scene.frame_set(frame)

        # Bones in her armature's order, parents first, so each is placed after what carries it.
        for bone in ghost.data.bones:
            if bone.name not in BONES:
                continue

            theirs = BONES[bone.name]
            turn = (source.matrix_world @ source.pose.bones[theirs].matrix).decompose()[1]
            turn = turn @ rest(source, theirs).inverted()
            pose = ghost.pose.bones[bone.name]
            matrix = ghost.matrix_world.decompose()[1].inverted() @ turn @ align[bone.name] @ rest(ghost, bone.name)
            matrix = matrix.to_matrix().to_4x4()
            matrix.translation = pose.matrix.translation
            if bone.name == 'Hips':
                moved = source.matrix_world @ source.pose.bones['pelvis'].head - pelvis
                matrix.translation = bone.head_local + ghost.matrix_world.to_3x3().inverted() @ moved * height

            pose.matrix = matrix
            bpy.context.view_layer.update()

        for name in BONES:
            ghost.pose.bones[name].keyframe_insert('rotation_quaternion', frame=frame)

        ghost.pose.bones['Hips'].keyframe_insert('location', frame=frame)

    baked.append((target, clip))

for thing in set(bpy.data.objects) - before:
    bpy.data.objects.remove(thing)

for action in [action for action in bpy.data.actions if action not in own]:
    if action.name.endswith(' (baked)'):
        continue

    bpy.data.actions.remove(action)

for target, clip in baked:
    target.name = clip

bpy.ops.export_scene.gltf(
    filepath=out,
    export_animations=True,
    export_animation_mode='ACTIONS',
    export_force_sampling=True,
    export_lights=False,
    export_cameras=False,
)
