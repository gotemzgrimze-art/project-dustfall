"""Reload actual exported station meshes and audit native fallback budgets."""
import json
from pathlib import Path
import numpy as np
import trimesh
import build_base as source

root=Path(__file__).resolve().parents[1]
out=root/'assets/base_station'
manifest=json.loads((out/'manifest.json').read_text())
for label,key in [('Source','source_triangles'),('GameReady','game_triangles')]:
    scene=trimesh.load(out/f'Dustfall_Base_Modules_{label}.glb',force='scene')
    assert sum(len(m.faces) for m in scene.geometry.values())==manifest[key]
    for name,m in scene.geometry.items():
        assert np.isfinite(m.vertices).all() and m.nondegenerate_faces().all(),name
        assert m.is_watertight,name
        assert np.isfinite(m.face_normals).all(),name
        assert len(m.faces)<=20000,name
    print(f'PASS: {label}: {manifest[key]} nondegenerate triangles in {len(scene.geometry)} material groups; finite, closed meshes under per-mesh budget')
scene=trimesh.load(out/'Dustfall_Base_Modules_GameReady.glb',force='scene')
glass=[m for name,m in scene.geometry.items() if name.endswith('__Glass')]
assert glass and all(m.visual.material.alphaMode=='BLEND' for m in glass)
costs={name:sum(12 if p['shape'] in ('Ring','Arch') else 1 for p in recipe)
       for name,recipe in source.components.items()}
count=sum(costs[e['component']] for entries in source.assemblies.values() for e in entries)
assert count<600,(count,'Too many native fallback decorations')
assert len(source.components)==manifest['components']
assert all(e['component'] in source.components for entries in source.assemblies.values() for e in entries)
assert (out/'Dustfall_Base_Preview.png').is_file()
print(f'PASS: all {len(source.components)} reusable components referenced correctly; {count} fallback decoration Parts per completed station, plus simple colliders/supports/pad')
print('NOT TESTED: Roblox import/material appearance, draw calls, collision, native lighting or mobile frame rate')
