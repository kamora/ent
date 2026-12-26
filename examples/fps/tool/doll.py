"""Makes assets/doll.glb from the Scary Doll pack: its rigged doll and its one animation, a walk.

The pack's FBX carries no images of its own: the body takes body.png, the head and eyes Face.png, both scaled down
to 512 by 512 and drawn nearest, as the pixels were painted. The animation is named Walk.

Usage: blender -b --factory-startup --python tool/doll.py -- <unpacked ScaryDoll_Asset> assets/doll.glb
"""

import os
import sys

import bpy

SIZE = 512

source, out = sys.argv[sys.argv.index('--') + 1:]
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

bpy.ops.export_scene.gltf(
    filepath=out,
    export_animations=True,
    export_force_sampling=True,
    export_lights=False,
    export_cameras=False,
)
