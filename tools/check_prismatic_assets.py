"""Validate the real Prismatic exports and reproducible source geometry."""
from pathlib import Path
import json
import wave
import numpy as np
import trimesh
from build_prismatic import build

root=Path(__file__).resolve().parents[1]
folder=root/'assets/prismatic_cyclone_x'
manifest=json.loads((folder/'manifest.json').read_text())
assert 40000<=manifest['source_triangles']<=80000
assert 5000<=manifest['game_triangles']<=12000
for label,key in [('HighDetail','source_triangles'),('GameReady','game_triangles')]:
    scene=trimesh.load(folder/f'Prismatic_Cyclone_X_{label}.glb',force='scene')
    assert sum(len(m.faces) for m in scene.geometry.values())==manifest[key]
    for m in scene.geometry.values():
        assert np.isfinite(m.vertices).all() and np.isfinite(m.vertex_normals).all()
        assert (m.area_faces>1e-12).all()
    if label=='GameReady':
        assert max(len(m.faces) for m in scene.geometry.values())<20000
        for name in ('ChamberGlass','Turbine','DustFill','RGBRing','RGBStrips','RGBNozzle','LogoPlate'):assert name in scene.geometry
        assert scene.geometry['ChamberGlass'].visual.material.alphaMode=='BLEND'
        assert scene.geometry['LogoPlate'].visual.material.baseColorTexture is not None
    print(f'PASS: {label}: {manifest[key]} finite, nondegenerate triangles')
a,b=build(False),build(False)
assert len(a)==len(b)
for (name,kind,m),(other,_,n) in zip(a,b):
    assert name==other and np.array_equal(m.vertices,n.vertices) and np.array_equal(m.faces,n.faces)
    if name.startswith('PetalArmor'): assert m.is_watertight and m.is_winding_consistent
nozzle=next(m for name,_,m in a if name=='SuctionDuct')
front=nozzle.triangles[np.all(np.abs(nozzle.triangles[:,:,2]-nozzle.bounds[0,2])<1e-6,axis=1)]
for tri in front:
    xy=tri[:,:2]-[0,-.4]
    signs=[np.linalg.det(np.stack((xy[(i+1)%3]-xy[i],-xy[i]))) for i in range(3)]
    assert not (all(s>1e-10 for s in signs) or all(s<-1e-10 for s in signs))
for path in (root/'src/vacuum/shared').glob('PrismaticGeometry*.luau'): assert path.stat().st_size<190000
for name in ('Label.png','Preview.png'): assert (folder/name).is_file()
for kind in ('Start','Loop','Stop'):
    with wave.open(str(folder/f'Motor_{kind}.wav')) as audio:
        assert audio.getframerate()==22050 and audio.getnchannels()==1 and audio.getsampwidth()==2
        samples=np.frombuffer(audio.readframes(audio.getnframes()),dtype='<i2')
        assert len(samples)>4000 and np.max(np.abs(samples.astype(float)))<32767
print('PASS: deterministic original construction, closed armor, hollow nozzle, compact source modules, three RGB groups, transparent chamber, brand texture and original WAVs')
print('NOT TESTED: Studio import, rendering, uploaded mesh/audio permissions or native animation')
