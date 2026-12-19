"""Check actual Blender-evaluated leg/skirt triangles for each walk frame.

Run with Blender and the v01311 study opened. A failure is expected while the
study remains unapproved; this check must not be replaced with visual proxies.
"""
import os
import sys

import bpy
from mathutils.bvhtree import BVHTree

rigs = [o for o in bpy.context.scene.objects if o.type == "ARMATURE"]
meshes = [o for o in bpy.context.scene.objects if o.type == "MESH" and any(m.type == "ARMATURE" for m in o.modifiers)]
if len(rigs) != 1 or len(meshes) != 1:
    raise RuntimeError("Expected one armature and one skinned character mesh")
rig, obj = rigs[0], meshes[0]
action_name = os.environ.get("V01311_ACTION_NAME", "walk_study")
action = bpy.data.actions.get(action_name)
if action is None:
    raise RuntimeError(f"{action_name} is missing")
for track in rig.animation_data.nla_tracks:
    track.mute = True
rig.animation_data.action = action
original = obj.data
heights = [v.co.z for v in original.vertices]
y0, size = min(heights), max(heights) - min(heights)
if size <= 0:
    raise RuntimeError("Invalid rest mesh height")
faces = {0: [], 2: []}
for poly in original.polygons:
    if poly.material_index not in faces:
        continue
    h = (sum(heights[i] for i in poly.vertices) / len(poly.vertices) - y0) / size
    if (poly.material_index == 0 and h < 0.44) or (poly.material_index == 2 and 0.20 < h < 0.57):
        faces[poly.material_index].append(tuple(poly.vertices))
if not all(faces.values()):
    raise RuntimeError("Missing body or skirt triangles")
subframes = int(os.environ.get("V01311_SUBFRAMES", "1"))
if not 1 <= subframes <= 8:
    raise ValueError("V01311_SUBFRAMES must be between 1 and 8")
failures = 0
samples = 24 * subframes + 1
for sample in range(samples):
    frame = 1 + sample // subframes
    subframe = (sample % subframes) / subframes
    bpy.context.scene.frame_set(frame, subframe=subframe)
    evaluated = obj.evaluated_get(bpy.context.evaluated_depsgraph_get())
    mesh = evaluated.to_mesh()
    verts = [v.co.copy() for v in mesh.vertices]
    if len(verts) != len(original.vertices):
        raise RuntimeError("Unexpected evaluated topology change")
    body = BVHTree.FromPolygons(verts, faces[0])
    skirt = BVHTree.FromPolygons(verts, faces[2])
    pairs = body.overlap(skirt)
    if pairs:
        failures += 1
        print("V01311_SKIRT_INTERSECTION", frame + subframe, "pairs", len(pairs))
    evaluated.to_mesh_clear()
print("V01311_STUDY_SKIRT_RESULT samples=", samples, "samples_with_intersections=", failures)
if failures:
    sys.exit(1)
