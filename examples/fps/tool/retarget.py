"""Moves animations of Quaternius's Universal Animation Library 2 onto another skeleton in Blender, for the Blender
scripts beside this one.

The library's skeleton has its own bone names and stands in a T-pose, so each animation is baked onto the other
skeleton frame by frame: every bone of it that has a match turns from its rest as the match turns from its own, after
its rest direction is laid onto the match's; its hips also move as the library's pelvis does, scaled to its height.
Bones without a match follow their parents.
"""

import bpy


def bake(target, library, clips, bones, hips):
    """Bakes [clips], the library's animations by name, from the library's glTF at [library] onto the armature
    [target]: [bones] maps each of its bones to the library's that matches it, [hips] is its hips bone. The baked
    animations keep the library's names; everything the library brought along is removed again.
    """
    scene = bpy.context.scene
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

    align = {
        mine: direction(target, mine).rotation_difference(direction(source, theirs)) for mine, theirs in bones.items()
    }
    pelvis = source.matrix_world @ source.data.bones['pelvis'].head_local
    height = (target.matrix_world @ target.data.bones[hips].head_local).z / pelvis.z
    target.animation_data_create()
    source.animation_data_create()
    baked = []

    for clip in clips:
        action = bpy.data.actions[clip]
        source.animation_data.action = action
        source.animation_data.action_slot = action.slots[0]
        made = bpy.data.actions.new(f'{clip} (baked)')
        target.animation_data.action = made
        start, end = (round(frame) for frame in action.frame_range)

        for frame in range(start, end + 1):
            scene.frame_set(frame)

            # Bones in the armature's order, parents first, so each is placed after what carries it.
            for bone in target.data.bones:
                if bone.name not in bones:
                    continue

                theirs = bones[bone.name]
                turn = (source.matrix_world @ source.pose.bones[theirs].matrix).decompose()[1]
                turn = turn @ rest(source, theirs).inverted()
                pose = target.pose.bones[bone.name]
                matrix = target.matrix_world.decompose()[1].inverted() @ turn
                matrix = (matrix @ align[bone.name] @ rest(target, bone.name)).to_matrix().to_4x4()
                matrix.translation = pose.matrix.translation
                if bone.name == hips:
                    moved = source.matrix_world @ source.pose.bones['pelvis'].head - pelvis
                    matrix.translation = bone.head_local + target.matrix_world.to_3x3().inverted() @ moved * height

                pose.matrix = matrix
                bpy.context.view_layer.update()

            for name in bones:
                target.pose.bones[name].keyframe_insert('rotation_quaternion', frame=frame)

            target.pose.bones[hips].keyframe_insert('location', frame=frame)

        baked.append((made, clip))

    for thing in set(bpy.data.objects) - before:
        bpy.data.objects.remove(thing)

    for action in [action for action in bpy.data.actions if action not in own]:
        if action.name.endswith(' (baked)'):
            continue

        bpy.data.actions.remove(action)

    for made, clip in baked:
        made.name = clip
