"""Validate actual generated robot meshes, not placeholder asset IDs."""
from pathlib import Path
import json
import numpy as np
import trimesh

root=Path(__file__).resolve().parents[1]
directory=root/'assets/robots'
manifest=json.loads((directory/'manifest.json').read_text())
for label in ('Source','GameReady'):
    for asset,total in (('R1','AssembledR1Total'),('Garage','AssembledGarageTotal'),('RobotModules',None)):
        scene=trimesh.load(directory/f'Dustfall_{asset}_{label}.glb',force='scene')
        assert len(scene.geometry)>0
        for mesh in scene.geometry.values():
            assert np.isfinite(mesh.vertices).all()
            assert (mesh.area_faces>1e-12).all()
            assert len(mesh.faces)<20000, 'Split oversized mesh before importing'
        triangles=sum(len(mesh.faces) for mesh in scene.geometry.values())
        if total:assert triangles==manifest[label][total]
        if asset=='R1':
            wheels=[node for node in scene.graph.nodes_geometry if node.startswith('R1Wheel__Dark')]
            assert len(wheels)==6
            assert 4.2<scene.extents[0]<5 and 2.5<scene.extents[1]<3.5
        if asset=='RobotModules':
            assert any('R1Body__Glass' in node for node in scene.graph.nodes_geometry)
            assert any('R1Fan__' in node for node in scene.graph.nodes_geometry)
        print(f'PASS: {asset} {label}: {triangles:,} triangles, finite/nondegenerate geometry, per-mesh budgets')
assert manifest['GameReady']['AssembledR1Total']<=12000
print('NOT TESTED: Roblox import scale/material fidelity, runtime mesh allocation, rendering or device performance')
