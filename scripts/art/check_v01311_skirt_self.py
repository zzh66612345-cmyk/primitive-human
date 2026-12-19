"""Diagnostic: non-adjacent skirt triangle overlaps at selected walk frames.

This reports candidate overlaps, not confirmed clipping. Garment seams,
layered surfaces and coplanar triangles can still produce false positives.
Use comparative counts and inspect real rendered footage before acceptance.
"""
import bpy
from mathutils.bvhtree import BVHTree

rigs = [o for o in bpy.context.scene.objects if o.type == "ARMATURE"]
meshes = [o for o in bpy.context.scene.objects if o.type == "MESH" and any(m.type == "ARMATURE" for m in o.modifiers)]
if len(rigs) != 1 or len(meshes) != 1:
    raise RuntimeError("Expected one rig and one skinned mesh")
rig, obj = rigs[0], meshes[0]
for track in rig.animation_data.nla_tracks:
    track.mute = True
rig.animation_data.action = bpy.data.actions.get("walk_ik_study")
if rig.animation_data.action is None:
    raise RuntimeError("walk_ik_study not found")
mesh = obj.data
heights = [v.co.z for v in mesh.vertices]
lo, height = min(heights), max(heights) - min(heights)
faces = []
for poly in mesh.polygons:
    if poly.material_index != 2:
        continue
    h = (sum(heights[i] for i in poly.vertices) / len(poly.vertices) - lo) / height
    if 0.20 < h < 0.57:
        faces.append(tuple(poly.vertices))
if not faces:
    raise RuntimeError("No skirt triangles")
# Filter shared vertices and coincident rest positions at UV seams. This does
# not remove all possible seam, layered-mesh, or coplanar false positives.
keys = [tuple(round(float(c), 5) for c in v.co) for v in mesh.vertices]
face_keys = [set(keys[i] for i in face) for face in faces]
counts = []
for frame in (1, 4, 7, 10, 13, 16, 19, 22, 25):
    bpy.context.scene.frame_set(frame)
    evaluated = obj.evaluated_get(bpy.context.evaluated_depsgraph_get())
    skinned = evaluated.to_mesh()
    vertices = [v.co.copy() for v in skinned.vertices]
    tree = BVHTree.FromPolygons(vertices, faces)
    pairs = tree.overlap(tree)
    distinct = {(a, b) for a, b in pairs if a < b and not (face_keys[a] & face_keys[b])}
    counts.append(len(distinct))
    print("V01311_SKIRT_SELF_SAMPLE", frame, "candidate_pairs", len(distinct))
    evaluated.to_mesh_clear()
print("V01311_SKIRT_SELF_DIAGNOSTIC frames=9 min=", min(counts), "max=", max(counts))
