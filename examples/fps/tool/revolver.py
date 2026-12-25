# Converts "revolver animated" by DJMaesen (CC BY 4.0) to glTF for the game: the gloved arms, the revolver and its
# parts, with the whole 321-frame timeline as one animation (the game cuts it: frames 1-15 a shot, 16-321 the reload),
# the textures turned into glTF's (Unity's smoothness into roughness, packed with metalness) and scaled down to 1024,
# and an empty named Eye where the player's eye sits, looking along its -Z (glTF) with its +Y up. Run with Blender,
# after unpacking revolver-animated.zip:
#
#   blender -b --factory-startup --python tool/revolver.py -- <unpacked> assets/revolver.glb
import bpy, math, os, sys
import numpy as np
from mathutils import Vector

ROOT, OUT = sys.argv[-2], sys.argv[-1]
EYE = Vector((0.09, 0.62, 0.17))  # in the pack's space (Blender's axes), above and between the shoulders
LOOK = Vector((0.04, -1.5, 0.0))  # where the eye looks
SIZE = 1024

bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.ops.import_scene.fbx(filepath=os.path.join(ROOT, 'source', 'arms@revolver.fbx'))
for o in list(bpy.data.objects):
    if o.name.endswith('_Pole'):
        bpy.data.objects.remove(o, do_unlink=True)


def load(name):
    image = bpy.data.images.load(os.path.join(ROOT, 'textures', name))
    if image.size[0] > SIZE:
        image.scale(SIZE, SIZE)
    return image


def packed(name, metallic, smoothness):
    # glTF's metallicRoughness: roughness in green, metalness in blue.
    m = load(metallic); s = load(smoothness)
    a = np.empty(SIZE * SIZE * 4, dtype=np.float32); m.pixels.foreach_get(a)
    b = np.empty(SIZE * SIZE * 4, dtype=np.float32); s.pixels.foreach_get(b)
    out = np.ones(SIZE * SIZE * 4, dtype=np.float32)
    out[1::4] = 1.0 - b[0::4]
    out[2::4] = a[0::4]
    image = bpy.data.images.new(name, SIZE, SIZE)
    image.pixels.foreach_set(out)
    image.file_format = 'PNG'
    return image


def material(m, key):
    m.use_nodes = True
    t = m.node_tree
    for n in list(t.nodes):
        if n.type not in ('BSDF_PRINCIPLED', 'OUTPUT_MATERIAL'):
            t.nodes.remove(n)
    p = next(n for n in t.nodes if n.type == 'BSDF_PRINCIPLED')
    # The FBX importer doubles the specular, which glTF keeps as KHR_materials_specular and reads as a wet shine.
    p.inputs['Specular IOR Level'].default_value = 0.5
    p.inputs['Specular Tint'].default_value = (1, 1, 1, 1)
    colour = t.nodes.new('ShaderNodeTexImage'); colour.image = load(key + 'Color.png')
    t.links.new(colour.outputs['Color'], p.inputs['Base Color'])
    mr = t.nodes.new('ShaderNodeTexImage')
    mr.image = packed(key + 'MetallicRoughness', key + 'metallic.png', key + 'smoothness.png')
    mr.image.colorspace_settings.name = 'Non-Color'
    split = t.nodes.new('ShaderNodeSeparateColor')
    t.links.new(mr.outputs['Color'], split.inputs['Color'])
    t.links.new(split.outputs['Green'], p.inputs['Roughness'])
    t.links.new(split.outputs['Blue'], p.inputs['Metallic'])
    normal = t.nodes.new('ShaderNodeTexImage'); normal.image = load(key + 'Normal.png')
    normal.image.colorspace_settings.name = 'Non-Color'
    nm = t.nodes.new('ShaderNodeNormalMap')
    t.links.new(normal.outputs['Color'], nm.inputs['Color'])
    t.links.new(nm.outputs['Normal'], p.inputs['Normal'])


for m in bpy.data.materials:
    material(m, 'arm' if 'arm' in m.name.lower() else 'revolver')

# The eye: an empty whose glTF -Z looks along the view and +Y is up, which in Blender's axes is its +Y along the
# view and +Z up.
eye = bpy.data.objects.new('Eye', None)
bpy.context.scene.collection.objects.link(eye)
eye.location = EYE
eye.rotation_euler = (LOOK - EYE).to_track_quat('Y', 'Z').to_euler()

scene = bpy.context.scene
scene.frame_start, scene.frame_end = 1, 321
scene.render.fps = 30
bpy.ops.export_scene.gltf(filepath=OUT, export_format='GLB', export_animations=True, export_animation_mode='SCENE',
                          export_force_sampling=True, export_lights=False, export_cameras=False,
                          export_image_format='AUTO')
print('EXPORTED', OUT)
