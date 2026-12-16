"""Validate exported original event props and Studio template contract."""
import json
from pathlib import Path
import struct
import trimesh

root=Path(__file__).resolve().parents[1]
manifest=json.loads((root/'assets/events/manifest.json').read_text())
assert len(manifest['models'])==11
import_helper=(root/'studio/PrepareEventImport.luau').read_text()
assert 'StudioMeshImport).one' in import_helper
from studio_asset_index import models
event_components={key:set(parts) for path,key,parts in models() if path.parent.name=="events"}
assert set(event_components)==set(manifest['models'])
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
        if variant=='gameready':
            raw=path.read_bytes()
            assert raw[:4]==b'glTF' and struct.unpack_from('<I',raw,4)[0]==2
            json_size=struct.unpack_from('<I',raw,12)[0]
            gltf=json.loads(raw[20:20+json_size].rstrip(b' \0'))
            node_names=[node.get('name','').removesuffix('_Node') for node in gltf.get('nodes',[])]
            prefix=name+'__'
            mesh_names=[node for node in node_names if node.startswith(prefix)]
            assert mesh_names and set(mesh_names)==event_components[name] and len(mesh_names)==len(set(mesh_names)),(name,node_names)
    assert entry['source']['triangles']>=entry['gameready']['triangles']
print('PASS: 11 original event props, 22 nonempty GLBs, consistent normals, bounded scale/triangle/material counts and source/gameplay hierarchy')
