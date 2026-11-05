"""Optional conversion; requires Blender, unavailable in the build container.

blender --background --python tools/convert_vacuum_blender.py
Exports .blend and FBX from each already-generated GLB, preserving separate groups.
"""
from pathlib import Path
import bpy

root=Path(__file__).resolve().parents[1]/'assets/vacuum_mk1'
for label in ('HighDetail','GameReady'):
    bpy.ops.wm.read_factory_settings(use_empty=True)
    source=root/f'Dustfall_MK1_{label}.glb'
    bpy.ops.import_scene.gltf(filepath=str(source))
    for obj in bpy.context.scene.objects:
        if obj.type=='MESH':
            for face in obj.data.polygons:
                face.use_smooth=True
    bpy.ops.wm.save_as_mainfile(filepath=str(root/f'Dustfall_MK1_{label}.blend'))
    bpy.ops.export_scene.fbx(filepath=str(root/f'Dustfall_MK1_{label}.fbx'),axis_forward='-Z',axis_up='Y',use_mesh_modifiers=True)
    print('Converted',label)
