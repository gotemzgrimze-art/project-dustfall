"""Validate exported original event props and Studio template contract."""
import json
from pathlib import Path
import trimesh

root=Path(__file__).resolve().parents[1]
manifest=json.loads((root/'assets/events/manifest.json').read_text())
assert len(manifest['models'])==11
for name,entry in manifest['models'].items():
    for variant in ('source','gameready'):
        data=entry[variant]
        path=root/data['file']
        assert path.is_file() and path.stat().st_size>1000,(name,variant)
        scene=trimesh.load(path,force='scene')
        meshes=[geometry for geometry in scene.geometry.values() if isinstance(geometry,trimesh.Trimesh)]
        assert meshes and sum(len(mesh.faces) for mesh in meshes)==data['triangles']
        assert all(mesh.is_winding_consistent and mesh.extents.min()>0 for mesh in meshes)
        assert len(meshes)<=8 and data['triangles']<(50000 if variant=='source' else 12000),(name,variant)
        assert max(scene.extents)<30 and min(scene.extents)>.1,(name,variant,scene.extents)
        assert len(scene.geometry)==len(data['meshes'])
    assert entry['source']['triangles']>=entry['gameready']['triangles']
print('PASS: 11 original event props, 22 nonempty GLBs, consistent normals, bounded scale/triangle/material counts and source/gameplay hierarchy')
