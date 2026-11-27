"""Optional conversion; requires Blender, unavailable in the build container.

blender --background --python tools/convert_vacuum_blender.py
Exports .blend and FBX from each already-generated GLB, preserving separate groups.
"""
from pathlib import Path
import bpy

assets=Path(__file__).resolve().parents[1]/'assets'
for tier in range(1,6):
    root=assets/'vacuum_mk1' if tier==1 else assets/'vacuum_equipment'/f'MK{tier}'
    for label in ('HighDetail','GameReady'):
        bpy.ops.wm.read_factory_settings(use_empty=True)
        source=root/f'Dustfall_MK{tier}_{label}.glb'
        bpy.ops.import_scene.gltf(filepath=str(source))
        for obj in bpy.context.scene.objects:
            if obj.type=='MESH':
                for face in obj.data.polygons:
                    face.use_smooth=True
        bpy.ops.wm.save_as_mainfile(filepath=str(source.with_suffix('.blend')))
        bpy.ops.export_scene.fbx(filepath=str(source.with_suffix('.fbx')),axis_forward='-Z',axis_up='Y',use_mesh_modifiers=True)
        print('Converted',tier,label)
for label in ('HighDetail','GameReady'):
    source=assets/'prismatic_cyclone_x'/f'Prismatic_Cyclone_X_{label}.glb'
    if not source.exists(): continue
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.import_scene.gltf(filepath=str(source))
    for obj in bpy.context.scene.objects:
        if obj.type=='MESH':
            for face in obj.data.polygons: face.use_smooth=True
    bpy.ops.wm.save_as_mainfile(filepath=str(source.with_suffix('.blend')))
    bpy.ops.export_scene.fbx(filepath=str(source.with_suffix('.fbx')),axis_forward='-Z',axis_up='Y',use_mesh_modifiers=True)
