"""Validate real exported MK1 meshes, material groups and hollow nozzle."""
import json
from pathlib import Path
import numpy as np
import trimesh

from build_vacuum import build

root=Path(__file__).resolve().parents[1]
folder=root/'assets/vacuum_mk1'
manifest=json.loads((folder/'manifest.json').read_text())
assert 40000<=manifest['high_triangles']<=80000
assert 5000<=manifest['game_triangles']<=12000
for label,key in [('HighDetail','high_triangles'),('GameReady','game_triangles')]:
    scene=trimesh.load(folder/f'Dustfall_MK1_{label}.glb',force='scene')
    meshes=list(scene.geometry.values())
    assert sum(len(m.faces) for m in meshes)==manifest[key]
    for m in meshes:
        assert np.isfinite(m.vertices).all() and np.isfinite(m.vertex_normals).all()
        assert np.all(m.area_faces>1e-12),'Degenerate mesh faces'
    if label=='GameReady':
        assert len(meshes)==10
        assert max(len(m.faces) for m in meshes)<20000
        glass=scene.geometry['ChamberGlass']
        assert glass.visual.material.alphaMode=='BLEND'
        label_mesh=scene.geometry['LogoPlate']
        assert label_mesh.visual.material.baseColorTexture is not None
        required={'Turbine','Trigger','DustFill','ChamberGlass','MotorHousing','LogoPlate'}
        assert required.issubset(scene.geometry)
    print(f'PASS: {label} GLB {len(meshes)} meshes, {sum(len(m.faces) for m in meshes)} nondegenerate triangles')

nozzle=next(m for name,_,m in build(False) if name=='WideHollowNozzle')
origin=np.array([0.,-.40,-1.9]);direction=np.array([0.,0.,1.])
tri=nozzle.triangles
e1,e2=tri[:,1]-tri[:,0],tri[:,2]-tri[:,0]
p=np.cross(np.broadcast_to(direction,e2.shape),e2)
det=np.einsum('ij,ij->i',e1,p)
valid=np.abs(det)>1e-10
inv=np.divide(1.,det,out=np.zeros_like(det),where=valid)
s=origin-tri[:,0]
u=np.einsum('ij,ij->i',s,p)*inv
q=np.cross(s,e1)
v=q@direction*inv
t=np.einsum('ij,ij->i',e2,q)*inv
hits=t[valid & (u>=0) & (v>=0) & (u+v<=1) & (t>0)]
assert len(hits)>0 and hits.min()>.4,'Nozzle front opening capped shut'
assert (folder/'Dustfall_MK1_Preview.png').is_file()
assert (folder/'Dustfall_MK1_HighDetail_Preview.png').is_file()
assert (folder/'Dustfall_MK1_Label.png').is_file()
print('PASS: geometric nozzle aperture is open; chamber transparency, logo texture and preview artifacts present')
print('NOT TESTED: Roblox import, native materials, grip, or gameplay')
