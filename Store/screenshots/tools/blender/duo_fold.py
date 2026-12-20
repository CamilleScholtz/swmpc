"""Fold a Duo rig to a frame of the model's "Animation" action and leave it there.

Fold angle per half by frame: 1 flat, 8 = 6.7 deg, 12 = 14.1, 16 = 23.3, 20 = 33.9,
24 = 45, 30 = 61.5, 40 = 83.3, 50+ = 90 (closed).
The root "iPhone Ultra" empty is animated too (it turns the whole device), so it is
put back to its frame-1 transform; only the halves fold.
Usage: exec(bpy.data.texts["duo_fold.py"].as_string()); set_fold(bpy.data.objects["Duo_B"], 12)
"""
import bpy

def _parts(rig):
    out = []
    def walk(o):
        out.append(o)
        for c in o.children: walk(c)
    for c in rig.children: walk(c)
    return out

def set_fold(rig, frame, scene_name="Duo"):
    act = bpy.data.actions["Animation"]
    scene = bpy.data.scenes[scene_name]
    parts = []
    for o in _parts(rig):
        base = o.name.split(".")[0]
        slot = next((s for s in act.slots if s.name_display == base), None)
        if slot is None: continue
        ad = o.animation_data or o.animation_data_create()
        ad.action = act; ad.action_slot = slot
        parts.append((o, base))
    def snap():
        scene.frame_set(scene.frame_current)
        bpy.context.view_layer.update()
    old = scene.frame_current
    scene.frame_set(1)
    root = {o.name: (o.location.copy(), o.rotation_euler.copy(), o.rotation_quaternion.copy(), o.scale.copy())
            for o, b in parts if b == "iPhone Ultra"}
    scene.frame_set(frame)
    keep = {}
    for o, b in parts:
        keep[o.name] = (o.location.copy(), o.rotation_euler.copy(), o.rotation_quaternion.copy(), o.scale.copy())
        if o.type == "ARMATURE":
            keep[o.name + "/bones"] = {pb.name: (pb.location.copy(), pb.rotation_euler.copy(),
                                                  pb.rotation_quaternion.copy(), pb.scale.copy()) for pb in o.pose.bones}
    for o, b in parts:
        o.animation_data.action = None
        loc, eul, quat, scl = root[o.name] if b == "iPhone Ultra" else keep[o.name]
        o.location, o.rotation_euler, o.rotation_quaternion, o.scale = loc, eul, quat, scl
        if o.type == "ARMATURE":
            for pb in o.pose.bones:
                pb.location, pb.rotation_euler, pb.rotation_quaternion, pb.scale = keep[o.name + "/bones"][pb.name]
    scene.frame_set(old)
