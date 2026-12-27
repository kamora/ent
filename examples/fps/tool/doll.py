"""Makes assets/doll.glb from the Scary Doll pack: its rigged doll and its one animation, a walk, with the zombie
scratch of Quaternius's Universal Animation Library 2 (Standard) moved onto her for her attack.

The pack's FBX carries no images of its own: the body takes body.png, the head and eyes Face.png, both scaled down
to 512 by 512 and drawn nearest, as the pixels were painted. The pack's animation is named Walk. Her skeleton is
Mixamo's: retarget.py, beside this script, bakes the library's scratch onto it.

Usage: blender -b --factory-startup --python tool/doll.py -- <unpacked ScaryDoll_Asset> <UAL2_Standard.glb>
assets/doll.glb
"""

import os
import sys

import bpy

sys.path.insert(0, os.path.dirname(__file__))
import retarget  # noqa: E402, the script's own folder is on the path only from here

SIZE = 512

# Her bones and the library's that match them.
BONES = {f'mixamorig:{mine}': theirs for mine, theirs in (
    ('Hips', 'pelvis'), ('Spine', 'spine_01'), ('Spine1', 'spine_02'), ('Spine2', 'spine_03'), ('Neck', 'neck_01'),
    ('Head', 'Head'),
)}
for side, end in (('Left', 'l'), ('Right', 'r')):
    BONES.update({f'mixamorig:{side}{mine}': f'{theirs}_{end}' for mine, theirs in (
        ('Shoulder', 'clavicle'), ('Arm', 'upperarm'), ('ForeArm', 'lowerarm'), ('Hand', 'hand'), ('UpLeg', 'thigh'),
        ('Leg', 'calf'), ('Foot', 'foot'), ('ToeBase', 'ball'),
    )})
    for finger in ('Index', 'Middle', 'Pinky', 'Ring', 'Thumb'):
        for joint in (1, 2, 3):
            BONES[f'mixamorig:{side}Hand{finger}{joint}'] = f'{finger.lower()}_0{joint}_{end}'

source, library, out = sys.argv[sys.argv.index('--') + 1:]
bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.ops.import_scene.fbx(filepath=os.path.join(source, 'Scary Doll.fbx'))


def image(name):
    picture = bpy.data.images.load(os.path.join(source, name))
    picture.scale(SIZE, SIZE)
    picture.pack()
    return picture


images = {'body': image('body.png'), 'Head': image('Face.png')}
images['eyes'] = images['Head']

for material in bpy.data.materials:
    if material.name not in images:
        continue

    material.use_nodes = True
    nodes = material.node_tree.nodes
    links = material.node_tree.links

    # Whatever the importer made, the eyes' lost image among it, gives way to the pack's own picture.
    for node in [node for node in nodes if node.type == 'TEX_IMAGE']:
        nodes.remove(node)

    shader = nodes.get('Principled BSDF')
    texture = nodes.new('ShaderNodeTexImage')
    texture.image = images[material.name]
    texture.interpolation = 'Closest'
    links.new(texture.outputs['Color'], shader.inputs['Base Color'])
    shader.inputs['Metallic'].default_value = 0
    shader.inputs['Roughness'].default_value = 0.8
    shader.inputs['Specular IOR Level'].default_value = 0.5

for action in bpy.data.actions:
    action.name = 'Walk'

retarget.bake(next(thing for thing in bpy.data.objects if thing.type == 'ARMATURE'), library, ['Zombie_Scratch'], BONES,
              'mixamorig:Hips')

bpy.ops.export_scene.gltf(
    filepath=out,
    export_animations=True,
    export_animation_mode='ACTIONS',
    export_force_sampling=True,
    export_lights=False,
    export_cameras=False,
)
