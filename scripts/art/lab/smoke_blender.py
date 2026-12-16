"""Toolchain acceptance only: original test geometry, not a game character."""
import bpy
import json
import os
from pathlib import Path

out=Path(os.environ["ART_LAB_OUTPUT"])
out.mkdir(parents=True,exist_ok=True)
bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.ops.mesh.primitive_uv_sphere_add(segments=32,ring_count=16)
mesh=bpy.context.object
mesh.name="ToolchainTestMesh"
material=bpy.data.materials.new("ToolchainPBR")
material.use_nodes=True
bsdf=material.node_tree.nodes.get("Principled BSDF")
bsdf.inputs["Base Color"].default_value=(0.32,0.16,0.08,1)
bsdf.inputs["Roughness"].default_value=0.8
mesh.data.materials.append(material)
assert mesh.data.uv_layers
bpy.ops.object.armature_add(enter_editmode=True)
rig=bpy.context.object
rig.name="ToolchainRig"
bone=rig.data.edit_bones[0]
bone.name="Root"
bpy.ops.object.mode_set(mode="OBJECT")
group=mesh.vertex_groups.new(name="Root")
group.add(list(range(len(mesh.data.vertices))),1.0,"REPLACE")
modifier=mesh.modifiers.new("Skin","ARMATURE")
modifier.object=rig
mesh.parent=rig
pose=rig.pose.bones["Root"]
pose.rotation_mode="XYZ"
pose.rotation_euler.z=0.0
pose.keyframe_insert(data_path="rotation_euler",frame=1)
pose.rotation_euler.z=0.2
pose.keyframe_insert(data_path="rotation_euler",frame=24)
bpy.context.scene.frame_set(1)
bpy.context.scene.frame_end=24
bpy.ops.wm.save_as_mainfile(filepath=str(out/"toolchain-test.blend"))
bpy.ops.export_scene.gltf(filepath=str(out/"toolchain-test.glb"),export_format="GLB",export_animations=True)
bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.ops.import_scene.gltf(filepath=str(out/"toolchain-test.glb"))
meshes=[o for o in bpy.context.scene.objects if o.type=="MESH"]
rigs=[o for o in bpy.context.scene.objects if o.type=="ARMATURE"]
assert meshes and rigs and bpy.data.actions
assert any(o.data.uv_layers for o in meshes)
report={"blender":bpy.app.version_string,"mesh_count":len(meshes),"armature_count":len(rigs),"actions":len(bpy.data.actions),"glb_bytes":(out/"toolchain-test.glb").stat().st_size}
(out/"blender-report.json").write_text(json.dumps(report,indent=2))
print("ART_LAB_BLENDER_PASS",report)
