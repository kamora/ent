"""Makes assets/zombie.glb from "The Unvermeidlich Ghost: Darkness of Eclipse": its rigged figure and the one of its
animations the game uses, Stalking 3, with three zombie animations of Quaternius's Universal Animation Library 2
(Standard) moved onto her.

The download's textures share their names across the three materials, so the archive is read entry by entry, in
order: the colour pictures are its 1st (hair, 512 by 512), 4th (dress) and 7th (body), each scaled to 512 by 512. The
materials are drawn plain, not metallic and fairly rough; the other maps are left out. The animations keep their own
names, without the armature's; the A-Pose, Chasing, Stalking 1 and Stalking 2 are left out.

The library's skeleton has other bone names and stands in a T-pose where hers holds the arms down: retarget.py, beside
this script, bakes its animations onto her. Her twist and end bones follow their parents.

Usage: blender -b --factory-startup --python tool/zombie.py -- <the downloaded zip> <UAL2_Standard.glb>
assets/zombie.glb
"""

import os
import sys
import tempfile
import zipfile

import bpy

sys.path.insert(0, os.path.dirname(__file__))
import retarget  # noqa: E402, the script's own folder is on the path only from here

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
    if action.name in ('A-Pose', 'Chasing', 'Stalking 1', 'Stalking 2'):
        bpy.data.actions.remove(action)

retarget.bake(next(thing for thing in bpy.data.objects if thing.type == 'ARMATURE'), library, CLIPS, BONES, 'Hips')

bpy.ops.export_scene.gltf(
    filepath=out,
    export_animations=True,
    export_animation_mode='ACTIONS',
    export_force_sampling=True,
    export_lights=False,
    export_cameras=False,
)
